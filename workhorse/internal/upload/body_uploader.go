// Package upload provides middleware for handling request bodies and uploading them to a destination.
package upload

import (
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/api"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/helper/fail"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/log"
	"gitlab.com/gitlab-org/gitlab/workhorse/internal/upload/destination"
)

// BodyUploadHandler conforms to the http.Handler interface.
// It also provides an addition function to pass an api.Response.
type BodyUploadHandler interface {
	http.Handler
	ServeHTTPWithAPIResponse(http.ResponseWriter, *http.Request, *api.Response)
}

// RequestBody is a request middleware. It will store the request body to
// a location by determined an api.Response value. It then forwards the
// request to gitlab-rails without the original request body.
func RequestBody(rails api.PreAuthorizer, h http.Handler, p Preparer) BodyUploadHandler {
	preAuthorizeHandler := rails.PreAuthorizeHandler(func(w http.ResponseWriter, r *http.Request, a *api.Response) {
		processRequestBody(h, p, w, r, a)
	}, "/authorize")
	return &bodyUploadHandlerImpl{preAuthorizeHandler, h, p}
}

type bodyUploadHandlerImpl struct {
	preAuthorizeHandler http.Handler
	httpHandler         http.Handler
	preparer            Preparer
}

func (handler *bodyUploadHandlerImpl) ServeHTTPWithAPIResponse(w http.ResponseWriter, r *http.Request, a *api.Response) {
	processRequestBody(handler.httpHandler, handler.preparer, w, r, a)
}

func (handler *bodyUploadHandlerImpl) ServeHTTP(h http.ResponseWriter, r *http.Request) {
	handler.preAuthorizeHandler.ServeHTTP(h, r)
}

// writeMaximumSizeResponse answers with the status and body Rails chose, so clients see the same
// response as when Rails refuses the stored file.
func writeMaximumSizeResponse(w http.ResponseWriter, r *http.Request, err error, resp *api.MaximumSizeResponse) {
	w.Header().Set("Content-Type", resp.ContentType)
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(resp.StatusCode)
	_, _ = io.WriteString(w, resp.Body)
	log.WithRequest(r).WithError(err).Warn()
}

// maxSpoolSize bounds the disk used per upload, in line with the part buffer of multipart uploads.
var maxSpoolSize int64 = 100 << 20

var errLengthRequired = fmt.Errorf("request body without Content-Length exceeds %d MiB, retry with a Content-Length header", maxSpoolSize>>20)

// uploadSource returns the request body and its size. A body of unknown length that goes to a
// single presigned PUT is spooled to disk first, because S3-compatible storage rejects chunked
// PUTs with 411 Length Required. Google Cloud Storage and the other destinations accept a stream.
// Without a size limit the body is not spooled, and a body over maxSpoolSize is rejected, so it
// cannot fill the disk.
func uploadSource(r *http.Request, opts *destination.UploadOpts) (io.ReadCloser, int64, error) {
	if r.ContentLength >= 0 || opts.MaximumSize <= 0 || opts.IsLocalTempFile() || opts.UseWorkhorseClientEnabled() || opts.IsMultipart() || opts.ObjectStorageConfig.IsGoogle() {
		return r.Body, r.ContentLength, nil
	}

	file, err := os.CreateTemp("", "body-buffer")
	if err != nil {
		return nil, 0, err
	}

	if err = os.Remove(file.Name()); err != nil {
		_ = file.Close()
		return nil, 0, err
	}

	// One byte over the limit is enough for destination.Upload to reject the body.
	limit := min(opts.MaximumSize, maxSpoolSize)
	n, err := io.Copy(file, io.LimitReader(r.Body, limit+1))
	if err == nil && n > limit && limit < opts.MaximumSize {
		err = errLengthRequired
	}
	if err == nil {
		_, err = file.Seek(0, io.SeekStart)
	}
	if err != nil {
		_ = file.Close()
		return nil, 0, err
	}

	return file, n, nil
}

func writeSpoolFailure(w http.ResponseWriter, r *http.Request, err error) {
	if errors.Is(err, errLengthRequired) {
		fail.Request(w, r, err, fail.WithStatus(http.StatusLengthRequired), fail.WithBody(err.Error()))
		return
	}
	fail.Request(w, r, fmt.Errorf("RequestBody: spool failed: %w", err))
}

func processRequestBody(h http.Handler, p Preparer, w http.ResponseWriter, r *http.Request, a *api.Response) {
	opts, err := p.Prepare(a)
	if err != nil {
		fail.Request(w, r, fmt.Errorf("RequestBody: preparation failed: %v", err))
		return
	}

	src, size, err := uploadSource(r, opts)
	if err != nil {
		writeSpoolFailure(w, r, err)
		return
	}

	fh, err := destination.Upload(r.Context(), src, size, "upload", opts)
	_ = src.Close()
	if err != nil {
		wrappedErr := fmt.Errorf("RequestBody: upload failed: %w", err)
		switch {
		case errors.Is(err, destination.ErrEntityTooLarge) && a.MaximumSizeResponse != nil:
			writeMaximumSizeResponse(w, r, wrappedErr, a.MaximumSizeResponse)
		case errors.Is(err, destination.ErrEntityTooLarge):
			fail.Request(w, r, wrappedErr, fail.WithStatus(http.StatusRequestEntityTooLarge), fail.WithBody(wrappedErr.Error()))
		default:
			fail.Request(w, r, wrappedErr, fail.WithStatus(http.StatusInternalServerError))
		}
		return
	}

	data := url.Values{}
	fields, err := fh.GitLabFinalizeFields("file")
	if err != nil {
		fail.Request(w, r, fmt.Errorf("RequestBody: finalize fields failed: %v", err))
		return
	}

	for k, v := range fields {
		data.Set(k, v)
	}
	data.Set("Content-Type", r.Header.Get("Content-Type"))

	// Hijack body
	body := data.Encode()
	r.Body = io.NopCloser(strings.NewReader(body))
	r.ContentLength = int64(len(body))
	r.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	sft := SavedFileTracker{Request: r}
	sft.Track("file", fh.LocalPath)
	if err := sft.Finalize(r.Context()); err != nil {
		fail.Request(w, r, fmt.Errorf("RequestBody: finalize failed: %v", err))
		return
	}

	// And proxy the request
	h.ServeHTTP(w, r)
}
