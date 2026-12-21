package nginx

import (
	"bufio"
	"context"
	"net"
	"net/http"
	"net/http/httptest"
	"net/http/httptrace"
	"net/http/httputil"
	"net/textproto"
	"net/url"
	"testing"

	"github.com/stretchr/testify/require"
)

func TestDisableResponseBuffering(t *testing.T) {
	rw := httptest.NewRecorder()

	DisableResponseBuffering(rw)

	require.Equal(t, "no", rw.Header().Get(ResponseBufferHeader))
}

func TestAllowResponseBuffering(t *testing.T) {
	rw := httptest.NewRecorder()

	rw.Header().Set(ResponseBufferHeader, "no")

	require.Equal(t, "no", rw.Header().Get(ResponseBufferHeader))

	AllowResponseBuffering(rw)

	require.Empty(t, rw.Header().Get(ResponseBufferHeader))
}

func TestStripResponseBufferingHeader(t *testing.T) {
	tests := []struct {
		name       string
		send       func(w http.ResponseWriter)
		wantStatus int
		wantBody   string
	}{
		{
			name:       "WriteHeader",
			send:       func(w http.ResponseWriter) { w.WriteHeader(http.StatusAccepted) },
			wantStatus: http.StatusAccepted,
		},
		{
			name: "Write only",
			send: func(w http.ResponseWriter) {
				_, err := w.Write([]byte("body"))
				require.NoError(t, err)
			},
			wantStatus: http.StatusOK,
			wantBody:   "body",
		},
		{
			name: "Flush before any write",
			send: func(w http.ResponseWriter) {
				require.NoError(t, http.NewResponseController(w).Flush())
			},
			wantStatus: http.StatusOK,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			rec := httptest.NewRecorder()
			w := StripResponseBufferingHeader(rec)

			DisableResponseBuffering(w)
			w.Header().Set("X-Other", "kept")
			require.Equal(t, "no", w.Header().Get(ResponseBufferHeader))

			tt.send(w)

			resp := rec.Result()
			defer resp.Body.Close()

			require.Equal(t, tt.wantStatus, resp.StatusCode)
			require.Empty(t, resp.Header.Get(ResponseBufferHeader))
			require.Equal(t, "kept", resp.Header.Get("X-Other"))
			require.Equal(t, tt.wantBody, rec.Body.String())
		})
	}
}

func TestStripResponseBufferingHeaderFlushes(t *testing.T) {
	rec := httptest.NewRecorder()
	w := StripResponseBufferingHeader(rec)

	require.NoError(t, http.NewResponseController(w).Flush())

	require.True(t, rec.Flushed)
}

func TestStripResponseBufferingHeaderUnwrap(t *testing.T) {
	rec := httptest.NewRecorder()
	w := StripResponseBufferingHeader(rec)

	unwrapper, ok := w.(interface{ Unwrap() http.ResponseWriter })
	require.True(t, ok)
	require.Same(t, rec, unwrapper.Unwrap())
}

func TestStripResponseBufferingHeaderImplementsFlusher(t *testing.T) {
	rec := httptest.NewRecorder()
	w := StripResponseBufferingHeader(rec)

	flusher, ok := w.(http.Flusher)
	require.True(t, ok)

	DisableResponseBuffering(w)
	flusher.Flush()

	require.True(t, rec.Flushed)
	require.Empty(t, rec.Header().Get(ResponseBufferHeader))
}

type hijackableRecorder struct {
	*httptest.ResponseRecorder
	hijacked bool
}

func (h *hijackableRecorder) Hijack() (net.Conn, *bufio.ReadWriter, error) {
	h.hijacked = true
	return nil, nil, nil
}

func TestStripResponseBufferingHeaderHijacks(t *testing.T) {
	rec := &hijackableRecorder{ResponseRecorder: httptest.NewRecorder()}
	w := StripResponseBufferingHeader(rec)

	// gorilla/websocket and the labkit access logger assert http.Hijacker
	// directly rather than going through http.ResponseController.
	hijacker, ok := w.(http.Hijacker)
	require.True(t, ok)

	_, _, err := hijacker.Hijack()
	require.NoError(t, err)
	require.True(t, rec.hijacked)
}

func TestStripResponseBufferingHeaderAfterInformationalResponse(t *testing.T) {
	for _, final := range []int{http.StatusOK, http.StatusNotFound, http.StatusUnprocessableEntity} {
		t.Run(http.StatusText(final), func(t *testing.T) {
			backend := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				w.WriteHeader(http.StatusEarlyHints)
				DisableResponseBuffering(w)
				w.WriteHeader(final)
				_, _ = w.Write([]byte("body"))
			}))
			defer backend.Close()

			backendURL, err := url.Parse(backend.URL)
			require.NoError(t, err)
			proxy := httputil.NewSingleHostReverseProxy(backendURL)

			front := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				proxy.ServeHTTP(StripResponseBufferingHeader(w), r)
			}))
			defer front.Close()

			var informational []int
			trace := &httptrace.ClientTrace{
				Got1xxResponse: func(code int, _ textproto.MIMEHeader) error {
					informational = append(informational, code)
					return nil
				},
			}
			req, err := http.NewRequestWithContext(httptrace.WithClientTrace(context.Background(), trace), http.MethodGet, front.URL, nil)
			require.NoError(t, err)

			resp, err := http.DefaultClient.Do(req)
			require.NoError(t, err)
			defer resp.Body.Close()

			require.Equal(t, []int{http.StatusEarlyHints}, informational)
			require.Equal(t, final, resp.StatusCode)
			require.Empty(t, resp.Header.Get(ResponseBufferHeader))
		})
	}
}
