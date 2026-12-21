// Package upload provides functionality for handling file uploads and processing image metadata.
package upload

import (
	"context"
	"io"
	"net/http"
	"os"

	"gitlab.com/gitlab-org/labkit/log"
	"golang.org/x/image/tiff"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/upload/exif"
)

func handleExifUpload(ctx context.Context, r io.Reader, filename string, imageType exif.FileType) (io.ReadCloser, error) {
	tmpfile, err := os.CreateTemp("", "exifremove")
	if err != nil {
		return nil, err
	}

	go func() {
		<-ctx.Done()
		_ = tmpfile.Close()
	}()
	if err = os.Remove(tmpfile.Name()); err != nil {
		return nil, err
	}

	_, err = io.Copy(tmpfile, r)
	if err != nil {
		return nil, err
	}

	if _, err = tmpfile.Seek(0, io.SeekStart); err != nil {
		return nil, err
	}

	isValidType := false
	switch imageType {
	case exif.TypeJPEG:
		isValidType = isJPEG(tmpfile)
	case exif.TypeTIFF:
		if exif.GoStripEnabled() {
			isValidType = hasTIFFHeader(tmpfile)
		} else {
			isValidType = isTIFF(tmpfile)
		}
	}

	if _, err = tmpfile.Seek(0, io.SeekStart); err != nil {
		return nil, err
	}

	if !isValidType {
		log.WithContextFields(ctx, log.Fields{
			"filename":  filename,
			"imageType": imageType,
		}).Info("invalid content type, not stripping metadata")

		return tmpfile, nil
	}

	newCleaner, stripper := exif.NewCleaner, "exiftool"
	if exif.GoStripEnabled() {
		newCleaner, stripper = exif.NewGoCleaner, "gitlab-exif-strip"
	}

	log.WithContextFields(ctx, log.Fields{
		"filename": filename,
		"stripper": stripper,
	}).Info("running " + stripper + " to remove any metadata")

	return newCleaner(ctx, tmpfile)
}

func isTIFF(r io.Reader) bool {
	_, err := tiff.DecodeConfig(r)
	if err == nil {
		return true
	}

	if _, unsupported := err.(tiff.UnsupportedError); unsupported {
		return true
	}

	return false
}

// hasTIFFHeader reports whether r starts with a TIFF or BigTIFF header.
// gitlab-exif-strip checks the rest, so a TIFF it can't strip fails the upload
// instead of being stored with its metadata.
func hasTIFFHeader(r io.Reader) bool {
	var header [4]byte
	if _, err := io.ReadFull(r, header[:]); err != nil {
		return false
	}

	switch string(header[:]) {
	case "II*\x00", "MM\x00*", "II+\x00", "MM\x00+":
		return true
	}
	return false
}

func isJPEG(r io.Reader) bool {
	// Only the first 512 bytes are used to sniff the content type.
	buf, err := io.ReadAll(io.LimitReader(r, 512))
	if err != nil {
		return false
	}

	return http.DetectContentType(buf) == "image/jpeg"
}
