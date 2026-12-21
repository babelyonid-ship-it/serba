package duoworkflow

import (
	"errors"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	pb "gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/clients/gopb/contract"
)

type recordingSendStream struct {
	conn          *mockWebSocketConn
	deadlinesSeen []int
	returnedAt    []time.Time
}

func (s *recordingSendStream) Send(*pb.ClientEvent) error {
	s.deadlinesSeen = append(s.deadlinesSeen, len(s.conn.getReadDeadlines()))
	s.returnedAt = append(s.returnedAt, time.Now())
	return nil
}

func (s *recordingSendStream) Recv() (*pb.Action, error) { return nil, errors.New("not used") }

func (s *recordingSendStream) CloseSend() error { return nil }

// noRearmTransport hides everything but clientTransport, so the wrapped
// transport does not implement readDeadlineRearmer.
type noRearmTransport struct {
	clientTransport
}

func newRearmRunner(t *testing.T, conn *mockWebSocketConn, wrap func(*wsManager) clientTransport, wf workflowStream) *runner {
	t.Helper()
	sess := newSession(httptest.NewRequest("GET", "/duo", nil))
	t.Cleanup(sess.Close)
	return &runner{
		client:        &boundTransport{clientTransport: wrap(newWsManager(conn)), first: heartbeatEvent()},
		session:       sess,
		streamManager: &streamManager{wf: wf, session: sess},
		started:       true,
	}
}

func asWsManager(ws *wsManager) clientTransport { return ws }

func TestRunner_handleClientEvents_rearmsReadDeadlineAfterSend(t *testing.T) {
	conn := &mockWebSocketConn{readMessages: [][]byte{[]byte(`{"heartbeat":{"timestamp":1}}`)}}
	stream := &recordingSendStream{conn: conn}
	r := newRearmRunner(t, conn, asWsManager, stream)
	errCh := make(chan error, 1)

	r.handleClientEvents(errCh, &atomic.Bool{}, make(chan struct{}))

	require.ErrorContains(t, <-errCh, "failed to read a client event")
	require.Equal(t, []int{0, 1}, stream.deadlinesSeen, "only previous sends have set deadlines")
	deadlines := conn.getReadDeadlines()
	require.Len(t, deadlines, 2, "each send sets exactly one deadline")
	for i, deadline := range deadlines {
		assert.False(t, deadline.Before(stream.returnedAt[i].Add(wsPongTimeout)))
		assert.False(t, deadline.After(time.Now().Add(wsPongTimeout)))
	}
}

func TestRunner_handleClientEvents_rearmFailureEndsTheRun(t *testing.T) {
	deadlineErr := errors.New("set read deadline failed")
	conn := &mockWebSocketConn{setDeadlineError: deadlineErr}
	r := newRearmRunner(t, conn, asWsManager, &mockWorkflowStream{})
	errCh := make(chan error, 1)

	r.handleClientEvents(errCh, &atomic.Bool{}, make(chan struct{}))

	err := <-errCh
	require.ErrorIs(t, err, deadlineErr)
	require.ErrorContains(t, err, "handleClientEvents: failed to rearm client read deadline")
	assert.Equal(t, teardownClientReadFailed, r.teardown.load())
	assert.True(t, r.client.(*boundTransport).clientTransport.(*wsManager).closed.Load())
}

func TestRunner_handleClientEvents_transportWithoutRearmIsLeftAlone(t *testing.T) {
	conn := &mockWebSocketConn{}
	r := newRearmRunner(t, conn, func(ws *wsManager) clientTransport { return &noRearmTransport{ws} }, &mockWorkflowStream{})
	errCh := make(chan error, 1)

	r.handleClientEvents(errCh, &atomic.Bool{}, make(chan struct{}))

	require.ErrorContains(t, <-errCh, "failed to read a client event")
	assert.Empty(t, conn.getReadDeadlines())
}
