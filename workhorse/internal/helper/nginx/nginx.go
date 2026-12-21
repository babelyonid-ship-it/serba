// Package nginx provides helper functions for interacting with NGINX
package nginx

import (
	"bufio"
	"net"
	"net/http"
)

// ResponseBufferHeader is the HTTP header used to control response buffering in NGINX
const ResponseBufferHeader = "X-Accel-Buffering"

// DisableResponseBuffering disables response buffering in NGINX for the provided HTTP response writer
func DisableResponseBuffering(w http.ResponseWriter) {
	w.Header().Set(ResponseBufferHeader, "no")
}

// AllowResponseBuffering enables response buffering in NGINX for the provided HTTP response writer
func AllowResponseBuffering(w http.ResponseWriter) {
	w.Header().Del(ResponseBufferHeader)
}

// StripResponseBufferingHeader returns a ResponseWriter that removes X-Accel-Buffering
// before the response headers are sent, whatever handler or upstream set it.
func StripResponseBufferingHeader(w http.ResponseWriter) http.ResponseWriter {
	return &headerStripper{rw: w}
}

type headerStripper struct {
	rw          http.ResponseWriter
	wroteHeader bool
}

func (s *headerStripper) Header() http.Header {
	return s.rw.Header()
}

func (s *headerStripper) WriteHeader(status int) {
	if s.wroteHeader {
		return
	}

	s.rw.Header().Del(ResponseBufferHeader)

	// Like net/http, treat 1xx responses other than 101 as informational: the
	// final headers, and the header to strip, come with a later WriteHeader.
	if status >= 100 && status <= 199 && status != http.StatusSwitchingProtocols {
		s.rw.WriteHeader(status)
		return
	}

	s.wroteHeader = true
	s.rw.WriteHeader(status)
}

func (s *headerStripper) Write(b []byte) (int, error) {
	if !s.wroteHeader {
		s.WriteHeader(http.StatusOK)
	}

	return s.rw.Write(b)
}

// Flush implements http.Flusher for callers that type-assert it instead of
// using http.ResponseController.
func (s *headerStripper) Flush() {
	_ = s.FlushError()
}

// FlushError lets http.ResponseController to be used to flush the underlying http.ResponseWriter.
func (s *headerStripper) FlushError() error {
	if !s.wroteHeader {
		s.WriteHeader(http.StatusOK)
	}

	return http.NewResponseController(s.rw).Flush()
}

// Hijack implements http.Hijacker, which gorilla/websocket and the labkit
// access logger type-assert directly instead of following Unwrap. Headers
// written onto a hijacked connection, such as a 101 response that
// httputil.ReverseProxy writes, bypass WriteHeader and are not stripped.
func (s *headerStripper) Hijack() (net.Conn, *bufio.ReadWriter, error) {
	return http.NewResponseController(s.rw).Hijack() //nolint:bodyclose
}

// Unwrap lets http.ResponseController get the underlying http.ResponseWriter.
func (s *headerStripper) Unwrap() http.ResponseWriter {
	return s.rw
}
