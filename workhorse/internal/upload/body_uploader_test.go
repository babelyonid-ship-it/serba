package upload

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"strconv"
	"strings"
	"testing"

	jwt "github.com/golang-jwt/jwt/v5"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/api"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/config"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/testhelper"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/upload/destination"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/upload/destination/objectstore/test"
)

const (
	fileContent = "A test file content"
	fileLen     = len(fileContent)
)

func TestRequestBody(t *testing.T) {
	testhelper.ConfigureSecret()

	body := strings.NewReader(fileContent)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	resp := testUpload(ctx, &rails{}, &alwaysLocalPreparer{}, echoProxy(t, fileLen), body)
	defer resp.Body.Close()
	require.Equal(t, http.StatusOK, resp.StatusCode)

	uploadEcho, err := io.ReadAll(resp.Body)

	require.NoError(t, err, "Can't read response body")
	require.Equal(t, fileContent, string(uploadEcho))
}

func TestRequestBodyWithAPIResponse(t *testing.T) {
	testhelper.ConfigureSecret()

	body := strings.NewReader(fileContent)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	resp := testUploadWithAPIResponse(ctx, &rails{}, &alwaysLocalPreparer{}, echoProxy(t, fileLen), body, &api.Response{TempPath: os.TempDir()})
	defer resp.Body.Close()
	require.Equal(t, http.StatusOK, resp.StatusCode)

	uploadEcho, err := io.ReadAll(resp.Body)

	require.NoError(t, err, "Can't read response body")
	require.Equal(t, fileContent, string(uploadEcho))
}

func TestRequestBodyCustomPreparer(t *testing.T) {
	body := strings.NewReader(fileContent)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	resp := testUpload(ctx, &rails{}, &alwaysLocalPreparer{}, echoProxy(t, fileLen), body)
	defer resp.Body.Close()
	require.Equal(t, http.StatusOK, resp.StatusCode)

	uploadEcho, err := io.ReadAll(resp.Body)
	require.NoError(t, err, "Can't read response body")
	require.Equal(t, fileContent, string(uploadEcho))
}

func TestRequestBodyAuthorizationFailure(t *testing.T) {
	testNoProxyInvocation(t, http.StatusUnauthorized, &rails{unauthorized: true}, &alwaysLocalPreparer{})
}

func TestRequestBodyErrors(t *testing.T) {
	tests := []struct {
		name     string
		preparer *alwaysLocalPreparer
	}{
		{name: "Prepare failure", preparer: &alwaysLocalPreparer{prepareError: fmt.Errorf("")}},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			testNoProxyInvocation(t, http.StatusInternalServerError, &rails{}, test.preparer)
		})
	}
}

func TestRequestBodyUploadFailedErrorMessage(t *testing.T) {
	testhelper.ConfigureSecret()

	tests := []struct {
		name           string
		preparer       Preparer
		expectedStatus int
		description    string
	}{
		{
			name:           "Size limit exceeded triggers RequestBody upload failed error",
			preparer:       &sizeErrorPreparer{},
			expectedStatus: http.StatusRequestEntityTooLarge,
			description:    "Should return 413 status when upload size exceeds limit",
		},
		{
			name:           "Invalid temp path triggers RequestBody upload failed error",
			preparer:       &uploadErrorPreparer{},
			expectedStatus: http.StatusInternalServerError,
			description:    "Should return 500 status when upload destination is invalid",
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			body := strings.NewReader(fileContent)

			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()

			proxy := http.HandlerFunc(func(_ http.ResponseWriter, _ *http.Request) {
				assert.Fail(t, "request should not be proxied when upload fails")
			})

			resp := testUpload(ctx, &rails{}, test.preparer, proxy, body)
			defer resp.Body.Close()

			require.Equal(t, test.expectedStatus, resp.StatusCode, test.description)

			responseBody, err := io.ReadAll(resp.Body)
			require.NoError(t, err)
			require.NotEmpty(t, responseBody, "Error response should have a body")
		})
	}
}

func TestRequestBodyMaximumSizeResponse(t *testing.T) {
	testhelper.ConfigureSecret()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	proxy := http.HandlerFunc(func(_ http.ResponseWriter, _ *http.Request) {
		assert.Fail(t, "request should not be proxied when upload fails")
	})

	apiResponse := &api.Response{
		MaximumSizeResponse: &api.MaximumSizeResponse{
			StatusCode:  http.StatusBadRequest,
			ContentType: "application/json",
			Body:        `{"message":"400 Bad request - File is too large"}`,
		},
	}

	resp := testUploadWithAPIResponse(ctx, &rails{}, &sizeErrorPreparer{}, proxy, strings.NewReader(fileContent), apiResponse)
	defer resp.Body.Close()

	require.Equal(t, http.StatusBadRequest, resp.StatusCode)
	require.Equal(t, "application/json", resp.Header.Get("Content-Type"))

	responseBody, err := io.ReadAll(resp.Body)
	require.NoError(t, err)
	require.JSONEq(t, apiResponse.MaximumSizeResponse.Body, string(responseBody))
}

func TestRequestBodyUnknownLengthPresignedPut(t *testing.T) {
	testhelper.ConfigureSecret()

	tests := []struct {
		name           string
		provider       string
		maximumSize    int64
		maxSpoolSize   int64
		expectedStatus int
		expectedPuts   int
	}{
		{name: "uploads a body of unknown length", maximumSize: int64(fileLen), expectedStatus: http.StatusOK, expectedPuts: 1},
		{name: "rejects a body over the maximum size", maximumSize: int64(fileLen - 1), expectedStatus: http.StatusRequestEntityTooLarge},
		{name: "does not spool a body of unknown length without a size limit", expectedStatus: http.StatusInternalServerError},
		{name: "rejects a body over the spool limit", maximumSize: int64(fileLen), maxSpoolSize: int64(fileLen - 1), expectedStatus: http.StatusLengthRequired},
		{name: "streams a body over the spool limit to Google", provider: "Google", maximumSize: int64(fileLen), maxSpoolSize: int64(fileLen - 1), expectedStatus: http.StatusOK, expectedPuts: 1},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if tc.maxSpoolSize > 0 {
				defer func(size int64) { maxSpoolSize = size }(maxSpoolSize)
				maxSpoolSize = tc.maxSpoolSize
			}

			osStub, stubServer := test.StartObjectStore()
			stubServer.Close()

			// S3 rejects presigned PUTs without Content-Length, Google Cloud Storage accepts them
			ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.ContentLength < 0 && tc.provider != "Google" {
					w.WriteHeader(http.StatusLengthRequired)
					return
				}
				osStub.ServeHTTP(w, r)
			}))
			defer ts.Close()

			apiResponse := &api.Response{
				MaximumSize: tc.maximumSize,
				RemoteObject: api.RemoteObject{
					ID:            "test-file",
					StoreURL:      ts.URL + test.ObjectPath,
					ObjectStorage: &api.ObjectStorageParams{Provider: tc.provider},
				},
			}

			proxy := http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
				assert.NoError(t, r.ParseForm())
				assert.Equal(t, strconv.Itoa(fileLen), r.PostFormValue("file.size"))
			})

			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()

			body := io.MultiReader(strings.NewReader(fileContent))
			resp := testUploadWithAPIResponse(ctx, &rails{}, &DefaultPreparer{}, proxy, body, apiResponse)
			defer resp.Body.Close()

			require.Equal(t, tc.expectedStatus, resp.StatusCode)
			require.Equal(t, tc.expectedPuts, osStub.PutsCnt())
			if tc.expectedPuts > 0 {
				require.Equal(t, fileContent, string(osStub.GetObject(test.ObjectPath)))
			}
		})
	}
}

func TestUploadSourceDoesNotSpool(t *testing.T) {
	goCloud := destination.ObjectStorageConfig{GoCloudConfig: config.GoCloudConfig{URL: "azblob://bucket"}}

	tests := []struct {
		name          string
		opts          destination.UploadOpts
		contentLength int64
	}{
		{name: "body of known length", contentLength: int64(fileLen)},
		{name: "local temp file", opts: destination.UploadOpts{LocalTempPath: t.TempDir()}, contentLength: -1},
		{name: "workhorse client", opts: destination.UploadOpts{UseWorkhorseClient: true, RemoteTempObjectID: "test-object", ObjectStorageConfig: goCloud}, contentLength: -1},
		{name: "multipart", opts: destination.UploadOpts{PartSize: int64(fileLen)}, contentLength: -1},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			r := httptest.NewRequest(http.MethodPut, "/", io.MultiReader(strings.NewReader(fileContent)))
			r.ContentLength = tc.contentLength
			tc.opts.MaximumSize = int64(fileLen)

			src, size, err := uploadSource(r, &tc.opts)
			require.NoError(t, err)
			require.Equal(t, r.Body, src)
			require.Equal(t, tc.contentLength, size)
		})
	}
}

func testNoProxyInvocation(t *testing.T, expectedStatus int, auth api.PreAuthorizer, preparer Preparer) {
	proxy := http.HandlerFunc(func(_ http.ResponseWriter, _ *http.Request) {
		assert.Fail(t, "request proxied upstream")
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	resp := testUpload(ctx, auth, preparer, proxy, nil)
	defer resp.Body.Close()
	require.Equal(t, expectedStatus, resp.StatusCode)
}

func testUpload(ctx context.Context, auth api.PreAuthorizer, preparer Preparer, proxy http.Handler, body io.Reader) *http.Response {
	req := httptest.NewRequest("POST", "http://example.com/upload", body).WithContext(ctx)
	w := httptest.NewRecorder()

	RequestBody(auth, proxy, preparer).ServeHTTP(w, req)

	return w.Result()
}

func testUploadWithAPIResponse(ctx context.Context, auth api.PreAuthorizer, preparer Preparer, proxy http.Handler, body io.Reader, api *api.Response) *http.Response {
	req := httptest.NewRequest("POST", "http://example.com/upload", body).WithContext(ctx)
	w := httptest.NewRecorder()

	RequestBody(auth, proxy, preparer).ServeHTTPWithAPIResponse(w, req, api)

	return w.Result()
}

func echoProxy(t *testing.T, expectedBodyLength int) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		err := r.ParseForm()
		assert.NoError(t, err)

		assert.Equal(t, "application/x-www-form-urlencoded", r.Header.Get("Content-Type"), "Wrong Content-Type header")

		assert.Contains(t, r.PostForm, "file.md5")
		assert.Contains(t, r.PostForm, "file.sha1")
		assert.Contains(t, r.PostForm, "file.sha256")
		assert.Contains(t, r.PostForm, "file.sha512")

		assert.Contains(t, r.PostForm, "file.path")
		assert.Contains(t, r.PostForm, "file.size")
		assert.Contains(t, r.PostForm, "file.gitlab-workhorse-upload")
		assert.Equal(t, strconv.Itoa(expectedBodyLength), r.PostFormValue("file.size"))

		token, err := jwt.ParseWithClaims(r.Header.Get(RewrittenFieldsHeader), &MultipartClaims{}, testhelper.ParseJWT)
		assert.NoError(t, err, "Wrong JWT header")

		rewrittenFields := token.Claims.(*MultipartClaims).RewrittenFields
		if len(rewrittenFields) != 1 || len(rewrittenFields["file"]) == 0 {
			t.Fatalf("Unexpected rewritten_fields value: %v", rewrittenFields)
		}

		token, jwtErr := jwt.ParseWithClaims(r.PostFormValue("file.gitlab-workhorse-upload"), &testhelper.UploadClaims{}, testhelper.ParseJWT)
		assert.NoError(t, jwtErr, "Wrong signed upload fields")

		uploadFields := token.Claims.(*testhelper.UploadClaims).Upload
		assert.Contains(t, uploadFields, "name")
		assert.Contains(t, uploadFields, "path")
		assert.Contains(t, uploadFields, "remote_url")
		assert.Contains(t, uploadFields, "remote_id")
		assert.Contains(t, uploadFields, "size")
		assert.Contains(t, uploadFields, "md5")
		assert.Contains(t, uploadFields, "sha1")
		assert.Contains(t, uploadFields, "sha256")
		assert.Contains(t, uploadFields, "sha512")

		path := r.PostFormValue("file.path")
		uploaded, err := os.Open(path)
		assert.NoError(t, err, "File not uploaded")

		// sending back the file for testing purpose
		io.Copy(w, uploaded)
	})
}

type rails struct {
	unauthorized bool
}

func (r *rails) PreAuthorizeHandler(next api.HandleFunc, _ string) http.Handler {
	if r.unauthorized {
		return http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
			w.WriteHeader(http.StatusUnauthorized)
		})
	}

	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		next(w, r, &api.Response{TempPath: os.TempDir()})
	})
}

type alwaysLocalPreparer struct {
	prepareError error
}

func (a *alwaysLocalPreparer) Prepare(_ *api.Response) (*destination.UploadOpts, error) {
	opts, err := destination.GetOpts(&api.Response{TempPath: os.TempDir()})
	if err != nil {
		return nil, err
	}

	return opts, a.prepareError
}

type sizeErrorPreparer struct{}

func (s *sizeErrorPreparer) Prepare(_ *api.Response) (*destination.UploadOpts, error) {
	opts, err := destination.GetOpts(&api.Response{TempPath: os.TempDir()})
	if err != nil {
		return nil, err
	}

	// Set a very small size limit to trigger a size error
	opts.MaximumSize = 1
	return opts, nil
}

type uploadErrorPreparer struct{}

func (u *uploadErrorPreparer) Prepare(_ *api.Response) (*destination.UploadOpts, error) {
	// Create opts that will cause upload to fail by using a device file as temp path
	// Device files like /dev/null cannot be used as directories, so mkdir will fail
	// This is more reliable than depending on filesystem permissions
	return &destination.UploadOpts{
		LocalTempPath: "/dev/null", // This will cause mkdir to fail reliably
		MaximumSize:   1024 * 1024, // 1MB
	}, nil
}
