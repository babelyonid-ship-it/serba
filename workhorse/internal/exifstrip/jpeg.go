package exifstrip

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
)

const (
	maxSegmentPayload = 0xFFFF - 2

	// adobeSegmentSize is the size of an Adobe APP14 payload: "Adobe", the
	// version, two flag words and the color transform.
	adobeSegmentSize = 12

	// jfifMinSize is the shortest JFIF APP0 payload libjpeg reads.
	jfifMinSize = 14
)

var (
	// ErrNotJPEG is returned when the input does not start with a JPEG SOI marker.
	ErrNotJPEG = errors.New("not a JPEG file")

	exifHeader  = []byte("Exif\x00\x00")
	adobeHeader = []byte("Adobe")
	jfifHeader  = []byte("JFIF\x00")

	// jfifSegment replaces any JFIF segment: version 1.1, square pixels, no
	// thumbnail. Decoders only check that a JFIF segment is present.
	jfifSegment = []byte("JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00")
)

// StripJPEG copies a JPEG image from r to w with its metadata removed. See the
// package documentation for what the output contains. The image data is
// copied unchanged and memory use does not depend on the input size.
func StripJPEG(r io.Reader, w io.Writer) error {
	cr := &countingReader{r: r}
	s := &jpegStripper{
		input: cr,
		r:     bufio.NewReader(cr),
		w:     bufio.NewWriter(w),
	}

	if err := s.run(); err != nil {
		return err
	}

	return s.w.Flush()
}

type jpegStripper struct {
	input *countingReader
	r     *bufio.Reader
	w     *bufio.Writer
	buf   [maxSegmentPayload]byte

	// headerWritten is set once the Exif segment has been written, just
	// before the first image segment.
	headerWritten bool
	exifSeen      bool
	jfifSeen      bool
	seenSOS       bool
	exif          []byte
	adobe         []byte
}

func (s *jpegStripper) run() error {
	var soi [2]byte
	if _, err := io.ReadFull(s.r, soi[:]); err != nil || soi[0] != markerPrefix || soi[1] != markerSOI {
		return ErrNotJPEG
	}

	if err := s.writeMarker(markerSOI); err != nil {
		return err
	}

	err := s.copySegments()
	// Browsers render truncated JPEGs, so once image data has started, end the
	// output cleanly instead of failing the upload.
	if s.seenSOS && (errors.Is(err, io.EOF) || errors.Is(err, io.ErrUnexpectedEOF)) {
		return s.writeMarker(markerEOI)
	}

	return err
}

func (s *jpegStripper) copySegments() error {
	m, err := s.nextMarker()

	for err == nil {
		switch markerTable[m].action {
		case actionEnd:
			return s.writeEOI()
		case actionStart:
			return fmt.Errorf("unexpected SOI marker at offset %d", s.offset()-2)
		case actionReject:
			return fmt.Errorf("unsupported JPEG extension marker %s at offset %d", markerName(m), s.offset()-2)
		case actionStandalone:
			m, err = s.copyStandalone(m)
		default:
			m, err = s.handleSegment(m)
		}
	}

	return err
}

func (s *jpegStripper) writeEOI() error {
	if err := s.writeHeader(); err != nil {
		return err
	}
	return s.writeMarker(markerEOI)
}

func (s *jpegStripper) copyStandalone(m byte) (byte, error) {
	if err := s.writeMarker(m); err != nil {
		return 0, err
	}
	return s.nextMarker()
}

// handleSegment processes one marker segment and returns the marker that follows it.
func (s *jpegStripper) handleSegment(m byte) (byte, error) {
	payload, err := s.readSegment(m)
	if err != nil {
		return 0, err
	}

	switch markerTable[m].action {
	case actionMetadata:
		s.handleMetadata(m, payload)
		return s.nextMarker()
	case actionKeep:
		// Copied below.
	default:
		return s.nextMarker()
	}

	if err := s.writeHeader(); err != nil {
		return 0, err
	}

	if m == markerSOS && !s.seenSOS {
		if err := s.writeColorSegments(); err != nil {
			return 0, err
		}
	}

	if err := s.writeSegment(m, payload); err != nil {
		return 0, err
	}

	if m != markerSOS {
		return s.nextMarker()
	}

	s.seenSOS = true
	return s.copyScan()
}

// handleMetadata keeps the tags we need from the first Exif segment, and
// notes the JFIF and Adobe segments before the first scan. Every other
// metadata segment is dropped.
func (s *jpegStripper) handleMetadata(m byte, payload []byte) {
	switch {
	case m == markerAPP0 && !s.seenSOS && len(payload) >= jfifMinSize && bytes.HasPrefix(payload, jfifHeader):
		s.jfifSeen = true
	case m == markerAPP1 && !s.exifSeen && !s.headerWritten && bytes.HasPrefix(payload, exifHeader):
		s.exifSeen = true
		s.exif = parseExifTags(payload[len(exifHeader):]).encode()
	case m == markerAPP14 && !s.seenSOS && len(payload) >= adobeSegmentSize && bytes.HasPrefix(payload, adobeHeader):
		// Drop any bytes after the fields decoders read.
		s.adobe = bytes.Clone(payload[:adobeSegmentSize])
	}
}

// writeColorSegments writes the JFIF and Adobe segments just before the first
// scan. See "The guarantee" in doc.go for why.
func (s *jpegStripper) writeColorSegments() error {
	if s.jfifSeen {
		if err := s.writeSegment(markerAPP0, jfifSegment); err != nil {
			return err
		}
	}

	if s.adobe != nil {
		return s.writeSegment(markerAPP14, s.adobe)
	}

	return nil
}

func (s *jpegStripper) writeHeader() error {
	if s.headerWritten {
		return nil
	}
	s.headerWritten = true

	if s.exif != nil {
		return s.writeSegment(markerAPP1, s.exif)
	}

	return nil
}

// nextMarker reads the next marker, skipping fill bytes and any stray bytes
// before it, as libjpeg does.
func (s *jpegStripper) nextMarker() (byte, error) {
	for {
		_, err := s.r.ReadSlice(markerPrefix)
		if errors.Is(err, bufio.ErrBufferFull) {
			continue
		}
		if err != nil {
			return 0, fmt.Errorf("file ends at offset %d with no EOI marker: %w", s.offset(), err)
		}

		m, err := s.skipFill()
		if err != nil {
			return 0, fmt.Errorf("file ends at offset %d with no EOI marker: %w", s.offset(), err)
		}

		if m != 0 {
			return m, nil
		}
	}
}

// skipFill is called after a 0xFF byte and returns the byte that follows any
// further 0xFF fill bytes.
func (s *jpegStripper) skipFill() (byte, error) {
	for {
		b, err := s.r.ReadByte()
		if err != nil || b != markerPrefix {
			return b, err
		}
	}
}

// readSegment reads the length and payload of the segment whose marker was
// just read.
func (s *jpegStripper) readSegment(m byte) ([]byte, error) {
	start := s.offset() - 2

	var l [2]byte
	if _, err := io.ReadFull(s.r, l[:]); err != nil {
		return nil, fmt.Errorf("truncated %s segment at offset %d: %w", markerName(m), start, err)
	}

	length := int(binary.BigEndian.Uint16(l[:]))
	if length < 2 {
		return nil, fmt.Errorf("invalid %s segment length %d at offset %d", markerName(m), length, start)
	}

	payload := s.buf[:length-2]
	if _, err := io.ReadFull(s.r, payload); err != nil {
		return nil, fmt.Errorf("truncated %s segment at offset %d: %w", markerName(m), start, err)
	}

	return payload, nil
}

// copyScan copies entropy-coded data after an SOS segment and returns the
// marker that ends it.
func (s *jpegStripper) copyScan() (byte, error) {
	for {
		chunk, readErr := s.r.ReadSlice(markerPrefix)
		if readErr == nil {
			chunk = chunk[:len(chunk)-1]
		}

		if _, err := s.w.Write(chunk); err != nil {
			return 0, err
		}

		if errors.Is(readErr, bufio.ErrBufferFull) {
			continue
		}
		if readErr != nil {
			return 0, readErr
		}

		m, err := s.copyScanEscape()
		if err != nil || m != 0 {
			return m, err
		}
	}
}

// copyScanEscape handles the bytes after a 0xFF inside scan data. Stuffed
// 0xFF00 bytes and RST markers belong to the scan, so they are copied and 0
// is returned. Any other marker ends the scan and is returned.
func (s *jpegStripper) copyScanEscape() (byte, error) {
	b, err := s.skipFill()
	if err != nil {
		return 0, err
	}

	if b != 0x00 && (b < markerRST0 || b > markerRST7) {
		return b, nil
	}

	_, err = s.w.Write([]byte{markerPrefix, b})
	return 0, err
}

func (s *jpegStripper) writeMarker(m byte) error {
	_, err := s.w.Write([]byte{markerPrefix, m})
	return err
}

func (s *jpegStripper) writeSegment(m byte, payload []byte) error {
	if len(payload) > maxSegmentPayload {
		return fmt.Errorf("%s segment too large: %d bytes", markerName(m), len(payload))
	}

	var header [4]byte
	header[0] = markerPrefix
	header[1] = m
	binary.BigEndian.PutUint16(header[2:], uint16(len(payload)+2)) // #nosec G115 -- bounded by the check above

	if _, err := s.w.Write(header[:]); err != nil {
		return err
	}

	_, err := s.w.Write(payload)
	return err
}

// offset returns the number of input bytes consumed so far.
func (s *jpegStripper) offset() int64 {
	return s.input.n - int64(s.r.Buffered())
}

type countingReader struct {
	r io.Reader
	n int64
}

func (c *countingReader) Read(p []byte) (int, error) {
	n, err := c.r.Read(p)
	c.n += int64(n)
	return n, err
}
