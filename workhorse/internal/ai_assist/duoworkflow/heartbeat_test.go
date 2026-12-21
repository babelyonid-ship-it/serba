package duoworkflow

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	pb "gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/clients/gopb/contract"
)

const testHeartbeatInterval = 5 * time.Millisecond

func newHeartbeatTestRunner(wf *mockWorkflowStream) *runner {
	sess := newSession(httptest.NewRequest("GET", "/duo", nil))
	return &runner{
		session:           sess,
		heartbeatInterval: testHeartbeatInterval,
		streamManager:     &streamManager{wf: wf, session: sess},
	}
}

func startHeartbeat(ctx context.Context, r *runner) <-chan struct{} {
	done := make(chan struct{})
	go func() {
		defer close(done)
		r.heartbeatDWS(ctx)
	}()
	return done
}

func countHeartbeats(wf *mockWorkflowStream) int {
	n := 0
	for _, event := range wf.getSendEvents() {
		if event.GetHeartbeat() != nil {
			n++
		}
	}
	return n
}

func requireDone(t *testing.T, done <-chan struct{}) {
	t.Helper()

	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("heartbeatDWS did not return")
	}
}

func TestRunner_heartbeatDWS_defaultInterval(t *testing.T) {
	require.Equal(t, dwsHeartbeatInterval, (&runner{}).dwsHeartbeatInterval())
	require.Equal(t, 20*time.Second, dwsHeartbeatInterval)
}

func TestRunner_heartbeatDWS_waitsForStartRequest(t *testing.T) {
	wf := &mockWorkflowStream{}
	r := newHeartbeatTestRunner(wf)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := startHeartbeat(ctx, r)

	time.Sleep(10 * testHeartbeatInterval)
	require.Zero(t, countHeartbeats(wf), "no heartbeat before the start request was sent")

	r.startSent.Store(true)
	require.Eventually(t, func() bool { return countHeartbeats(wf) >= 2 }, 5*time.Second, testHeartbeatInterval)

	cancel()
	requireDone(t, done)
}

func TestRunner_handleClientEvent_setsStartSent(t *testing.T) {
	wf := &mockWorkflowStream{}
	r := newHeartbeatTestRunner(wf)
	r.lease = newWorkflowLease(nil)
	r.mcpManager = &mockMcpManager{}

	require.False(t, r.startSent.Load())
	require.NoError(t, r.handleClientEvent(&pb.ClientEvent{
		Response: &pb.ClientEvent_StartRequest{StartRequest: &pb.StartWorkflowRequest{WorkflowID: "1", Goal: "goal"}},
	}))
	require.True(t, r.startSent.Load())
}

func TestRunner_heartbeatDWS_stops(t *testing.T) {
	tests := map[string]func(r *runner, cancel context.CancelFunc){
		"the context is canceled": func(_ *runner, cancel context.CancelFunc) { cancel() },
		"the workflow ended":      func(r *runner, _ context.CancelFunc) { r.stop.workflowEnded.Store(true) },
		"a stop was requested":    func(r *runner, _ context.CancelFunc) { r.stop.requested.Store(true) },
	}

	for name, trigger := range tests {
		t.Run(name, func(t *testing.T) {
			wf := &mockWorkflowStream{}
			r := newHeartbeatTestRunner(wf)
			r.startSent.Store(true)
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			done := startHeartbeat(ctx, r)

			require.Eventually(t, func() bool { return countHeartbeats(wf) >= 1 }, 5*time.Second, testHeartbeatInterval)
			trigger(r, cancel)
			requireDone(t, done)

			sent := countHeartbeats(wf)
			time.Sleep(5 * testHeartbeatInterval)
			require.Equal(t, sent, countHeartbeats(wf), "no heartbeat after the goroutine returned")
		})
	}
}

func TestRunner_heartbeatDWS_sendErrorEndsQuietly(t *testing.T) {
	for _, sendErr := range []error{io.EOF, errors.New("boom")} {
		t.Run(sendErr.Error(), func(t *testing.T) {
			r := newHeartbeatTestRunner(&mockWorkflowStream{sendError: sendErr})
			r.startSent.Store(true)

			requireDone(t, startHeartbeat(context.Background(), r))
		})
	}
}

func TestRunner_heartbeatDWS_concurrentWithActionResponses(t *testing.T) {
	wf := &mockWorkflowStream{}
	r := newHeartbeatTestRunner(wf)
	r.startSent.Store(true)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := startHeartbeat(ctx, r)

	const responses = 200
	var wg sync.WaitGroup
	for i := range 4 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := range responses {
				assert.NoError(t, r.streamManager.Send(&pb.ClientEvent{
					Response: &pb.ClientEvent_ActionResponse{ActionResponse: &pb.ActionResponse{RequestID: fmt.Sprintf("%d-%d", i, j)}},
				}))
				time.Sleep(time.Millisecond / 4)
			}
		}()
	}
	wg.Wait()

	require.Eventually(t, func() bool { return countHeartbeats(wf) >= 1 }, 5*time.Second, testHeartbeatInterval)
	cancel()
	requireDone(t, done)
}
