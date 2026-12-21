package git

import (
	"compress/gzip"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/require"
	grpccodes "google.golang.org/grpc/codes"
	grpcstatus "google.golang.org/grpc/status"

	"gitlab.com/gitlab-org/gitaly/v19/proto/go/gitalypb"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/api"
)

type smartHTTPServiceServerWithInfoRefs struct {
	gitalypb.UnimplementedSmartHTTPServiceServer
	InfoRefsUploadPackFunc func(*gitalypb.InfoRefsRequest, gitalypb.SmartHTTPService_InfoRefsUploadPackServer) error
}

func (srv *smartHTTPServiceServerWithInfoRefs) InfoRefsUploadPack(r *gitalypb.InfoRefsRequest, s gitalypb.SmartHTTPService_InfoRefsUploadPackServer) error {
	return srv.InfoRefsUploadPackFunc(r, s)
}

func TestGetInfoRefsHandler_Unavailable(t *testing.T) {
	addr := startSmartHTTPServer(t, &smartHTTPServiceServerWithInfoRefs{
		InfoRefsUploadPackFunc: func(_ *gitalypb.InfoRefsRequest, _ gitalypb.SmartHTTPService_InfoRefsUploadPackServer) error {
			return grpcstatus.Error(grpccodes.Unavailable, "error")
		},
	})

	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/?service=git-upload-pack", nil)
	a := &api.Response{GitalyServer: api.GitalyServer{Address: addr}}

	handleGetInfoRefs(NewHTTPResponseWriter(w), r, a)
	require.Equal(t, http.StatusServiceUnavailable, w.Code)

	msg := "The git server, Gitaly, is not available at this time. Please contact your administrator.\n"
	require.Equal(t, msg, w.Body.String())
}

func TestGetInfoRefsHandler_NotFound(t *testing.T) {
	addr := startSmartHTTPServer(t, &smartHTTPServiceServerWithInfoRefs{
		InfoRefsUploadPackFunc: func(_ *gitalypb.InfoRefsRequest, _ gitalypb.SmartHTTPService_InfoRefsUploadPackServer) error {
			return grpcstatus.Error(grpccodes.NotFound, "error")
		},
	})

	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/?service=git-upload-pack", nil)
	a := &api.Response{GitalyServer: api.GitalyServer{Address: addr}}

	handleGetInfoRefs(NewHTTPResponseWriter(w), r, a)
	require.Equal(t, http.StatusNotFound, w.Code)

	msg := "Not Found.\n"
	require.Equal(t, msg, w.Body.String())
}

func TestGetInfoRefsHandler_GzipErrorClearsContentEncoding(t *testing.T) {
	tests := []struct {
		name     string
		code     grpccodes.Code
		wantCode int
		wantBody string
	}{
		{name: "NotFound", code: grpccodes.NotFound, wantCode: http.StatusNotFound, wantBody: "Not Found.\n"},
		{name: "Unavailable", code: grpccodes.Unavailable, wantCode: http.StatusServiceUnavailable, wantBody: "The git server, Gitaly, is not available at this time. Please contact your administrator.\n"},
		{name: "Internal", code: grpccodes.Internal, wantCode: http.StatusInternalServerError, wantBody: "Internal Server Error\n"},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			addr := startSmartHTTPServer(t, &smartHTTPServiceServerWithInfoRefs{
				InfoRefsUploadPackFunc: func(_ *gitalypb.InfoRefsRequest, _ gitalypb.SmartHTTPService_InfoRefsUploadPackServer) error {
					return grpcstatus.Error(tt.code, "error")
				},
			})

			w := httptest.NewRecorder()
			r := httptest.NewRequest("GET", "/?service=git-upload-pack", nil)
			r.Header.Set("Accept-Encoding", "gzip")
			a := &api.Response{GitalyServer: api.GitalyServer{Address: addr}}

			handleGetInfoRefs(NewHTTPResponseWriter(w), r, a)

			res := w.Result()
			defer res.Body.Close()
			require.Equal(t, tt.wantCode, res.StatusCode)
			require.Empty(t, res.Header.Get("Content-Encoding"))
			require.Equal(t, tt.wantBody, w.Body.String())
		})
	}
}

func TestGetInfoRefsHandler_GzipSuccess(t *testing.T) {
	addr := startSmartHTTPServer(t, &smartHTTPServiceServerWithInfoRefs{
		InfoRefsUploadPackFunc: func(_ *gitalypb.InfoRefsRequest, s gitalypb.SmartHTTPService_InfoRefsUploadPackServer) error {
			return s.Send(&gitalypb.InfoRefsResponse{Data: []byte("refs")})
		},
	})

	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/?service=git-upload-pack", nil)
	r.Header.Set("Accept-Encoding", "gzip")
	a := &api.Response{GitalyServer: api.GitalyServer{Address: addr}}

	handleGetInfoRefs(NewHTTPResponseWriter(w), r, a)

	res := w.Result()
	defer res.Body.Close()
	require.Equal(t, http.StatusOK, res.StatusCode)
	require.Equal(t, "gzip", res.Header.Get("Content-Encoding"))

	zr, err := gzip.NewReader(res.Body)
	require.NoError(t, err)
	body, err := io.ReadAll(zr)
	require.NoError(t, err)
	require.Equal(t, "refs", string(body))
}
