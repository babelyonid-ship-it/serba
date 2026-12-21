package exifstrip

import (
	"bufio"
	"bytes"
	"io"
	"os"
)

// Strip removes metadata from the JPEG or TIFF file in in and writes the
// result to w. A TIFF file is read at random offsets, so if in is not a
// regular file, such as a pipe, a TIFF is first copied to a temporary file.
func Strip(in *os.File, w io.Writer) error {
	if info, err := in.Stat(); err == nil && info.Mode().IsRegular() {
		start, err := in.Seek(0, io.SeekCurrent)
		if err != nil {
			return err
		}
		return stripSeekable(io.NewSectionReader(in, start, info.Size()-start), w)
	}

	br := bufio.NewReader(in)
	if !isTIFFHeader(br) {
		return StripJPEG(br, w)
	}

	tmp, err := os.CreateTemp("", "gitlab-exif-strip")
	if err != nil {
		return err
	}
	defer func() {
		_ = tmp.Close()
		_ = os.Remove(tmp.Name())
	}()

	size, err := io.Copy(tmp, br)
	if err != nil {
		return err
	}
	return StripTIFF(tmp, size, w)
}

func stripSeekable(r *io.SectionReader, w io.Writer) error {
	br := bufio.NewReader(r)
	if isTIFFHeader(br) {
		return StripTIFF(r, r.Size(), w)
	}
	return StripJPEG(br, w)
}

func isTIFFHeader(br *bufio.Reader) bool {
	magic, _ := br.Peek(2)
	return bytes.Equal(magic, []byte("II")) || bytes.Equal(magic, []byte("MM"))
}
