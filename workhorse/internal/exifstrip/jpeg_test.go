package exifstrip

import (
	"bytes"
	"encoding/binary"
	"errors"
	"image"
	"image/color"
	"image/jpeg"
	"os"
	"reflect"
	"testing"

	"github.com/stretchr/testify/require"
)

const (
	testdataDir = "../upload/exif/testdata/"

	tagMake    = 0x010F
	tagGPSInfo = 0x8825
	typeASCII  = 2
	typeLong   = 4
)

func segment(m byte, payload []byte) []byte {
	out := []byte{markerPrefix, m}
	out = binary.BigEndian.AppendUint16(out, uint16(len(payload)+2))
	return append(out, payload...)
}

func strip(t *testing.T, input []byte) ([]byte, error) {
	t.Helper()

	var out bytes.Buffer
	err := StripJPEG(bytes.NewReader(input), &out)
	return out.Bytes(), err
}

// encodeTestJPEG returns a baseline JPEG produced by image/jpeg, which writes
// no APPn or COM segments.
func encodeTestJPEG(tb testing.TB) []byte {
	tb.Helper()

	img := image.NewRGBA(image.Rect(0, 0, 32, 16))
	for x := range 32 {
		for y := range 16 {
			img.Set(x, y, color.RGBA{R: uint8(x * 8), G: uint8(y * 16), B: 128, A: 255})
		}
	}

	var buf bytes.Buffer
	require.NoError(tb, jpeg.Encode(&buf, img, nil))
	return buf.Bytes()
}

// littleEndianExif builds an APP1 Exif payload with the given IFD0 entries.
// Each rational value is stored after the IFD.
func littleEndianExif(entries [][3]uint32, rationals [][2]uint32) []byte {
	bo := binary.LittleEndian
	t := []byte{'I', 'I', 42, 0}
	t = bo.AppendUint32(t, tiffHeaderSize)
	t = bo.AppendUint16(t, uint16(len(entries)))

	dataOffset := uint32(tiffHeaderSize + 2 + len(entries)*ifdEntrySize + 4)
	var data []byte
	for _, e := range entries {
		t = bo.AppendUint16(t, uint16(e[0]))
		t = bo.AppendUint16(t, uint16(e[1]))
		t = bo.AppendUint32(t, 1)
		if e[1] == typeRational {
			r := rationals[e[2]]
			t = bo.AppendUint32(t, dataOffset+uint32(len(data)))
			data = bo.AppendUint32(data, r[0])
			data = bo.AppendUint32(data, r[1])
		} else {
			t = bo.AppendUint32(t, e[2])
		}
	}
	t = bo.AppendUint32(t, 0)
	t = append(t, data...)

	return append(append([]byte{}, exifHeader...), t...)
}

func decode(t *testing.T, data []byte) image.Image {
	t.Helper()

	img, err := jpeg.Decode(bytes.NewReader(data))
	require.NoError(t, err)
	return img
}

func TestStripJPEGDropsMetadataSegments(t *testing.T) {
	encoded := encodeTestJPEG(t)
	bodyBetweenSOIAndEOI := encoded[2 : len(encoded)-2]

	exif := littleEndianExif([][3]uint32{
		{tagMake, typeASCII, 0x41414141},
		{tagOrientation, typeShort, 6},
		{tagXResolution, typeRational, 0},
		{tagResolutionUnit, typeShort, 2},
		{tagGPSInfo, typeLong, 1234},
	}, [][2]uint32{{72, 1}})
	adobe := []byte("Adobe\x00\x64\x00\x00\x00\x00\x01")

	var input []byte
	input = append(input, markerPrefix, markerSOI)
	input = append(input, segment(markerAPP0, []byte("JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"))...)
	input = append(input, segment(markerAPP14, append(bytes.Clone(adobe), "extra data"...))...)
	input = append(input, segment(markerAPP1, exif)...)
	input = append(input, segment(markerAPP1, []byte("http://ns.adobe.com/xap/1.0/\x00<x:xmpmeta/>"))...)
	input = append(input, segment(0xE2, []byte("ICC_PROFILE\x00\x01\x01"))...)
	input = append(input, segment(0xED, []byte("Photoshop 3.0\x008BIM"))...)
	input = append(input, segment(markerCOM, []byte("a comment"))...)
	input = append(input, segment(0x02, []byte("reserved marker data"))...)
	input = append(input, bodyBetweenSOIAndEOI...)
	input = append(input, segment(markerCOM, []byte("a comment after the scan"))...)
	input = append(input, markerPrefix, markerEOI)
	input = append(input, []byte("trailing data, such as a second image")...)

	out, err := strip(t, input)
	require.NoError(t, err)

	expectedExif := exifTags{
		orientation:    6,
		xResolution:    rational{72, 1},
		resolutionUnit: 2,
	}.encode()

	firstScan := bytes.Index(bodyBetweenSOIAndEOI, []byte{markerPrefix, markerSOS})
	require.Positive(t, firstScan)

	var expected []byte
	expected = append(expected, markerPrefix, markerSOI)
	expected = append(expected, segment(markerAPP1, expectedExif)...)
	expected = append(expected, bodyBetweenSOIAndEOI[:firstScan]...)
	expected = append(expected, segment(markerAPP0, jfifSegment)...)
	expected = append(expected, segment(markerAPP14, adobe)...)
	expected = append(expected, bodyBetweenSOIAndEOI[firstScan:]...)
	expected = append(expected, markerPrefix, markerEOI)

	require.Equal(t, expected, out)
	require.Equal(t, decode(t, encoded).Bounds(), decode(t, out).Bounds())
	requireStrippedJPEG(t, out)
}

func TestStripJPEGKeepsOnlyFirstExifSegment(t *testing.T) {
	encoded := encodeTestJPEG(t)

	input := concat(
		[]byte{markerPrefix, markerSOI},
		segment(markerAPP1, littleEndianExif([][3]uint32{{tagOrientation, typeShort, 6}}, nil)),
		segment(markerAPP1, littleEndianExif([][3]uint32{{tagOrientation, typeShort, 3}}, nil)),
		encoded[2:],
	)

	out, err := strip(t, input)
	require.NoError(t, err)

	expected := concat(
		[]byte{markerPrefix, markerSOI},
		segment(markerAPP1, exifTags{orientation: 6}.encode()),
		encoded[2:],
	)
	require.Equal(t, expected, out)
}

func TestStripJPEGColorSegmentRules(t *testing.T) {
	soi := []byte{markerPrefix, markerSOI}
	eoi := []byte{markerPrefix, markerEOI}
	dqt := segment(0xDB, []byte{0})
	scan := concat(segment(markerSOS, []byte{1, 1, 0, 0, 0x3F, 0}), []byte{0x12, 0x34})
	adobe := []byte("Adobe\x00\x64\x00\x00\x00\x00\x01")
	otherAdobe := []byte("Adobe\x00\x64\x00\x00\x00\x00\x02")
	jfif := []byte("JFIF\x00\x01\x02\x01\x00\x48\x00\x48\x01\x01\xFF\x00\x00")

	tests := []struct {
		name     string
		input    []byte
		expected []byte
	}{
		{
			name:     "cut to 12 bytes and written just before the first scan",
			input:    concat(soi, segment(markerAPP14, concat(adobe, []byte("extra data"))), dqt, scan, eoi),
			expected: concat(soi, dqt, segment(markerAPP14, adobe), scan, eoi),
		},
		{
			name:     "last one before the first scan is kept",
			input:    concat(soi, segment(markerAPP14, adobe), dqt, segment(markerAPP14, otherAdobe), scan, eoi),
			expected: concat(soi, dqt, segment(markerAPP14, otherAdobe), scan, eoi),
		},
		{
			name:     "after the first scan is dropped",
			input:    concat(soi, segment(markerAPP14, adobe), dqt, scan, segment(markerAPP14, otherAdobe), scan, eoi),
			expected: concat(soi, dqt, segment(markerAPP14, adobe), scan, scan, eoi),
		},
		{
			name:     "shorter than 12 bytes is dropped",
			input:    concat(soi, segment(markerAPP14, []byte("Adobe\x00\x64")), dqt, scan, eoi),
			expected: concat(soi, dqt, scan, eoi),
		},
		{
			name:     "dropped when there is no scan",
			input:    concat(soi, segment(markerAPP14, adobe), dqt, eoi),
			expected: concat(soi, dqt, eoi),
		},
		{
			name:     "JFIF replaced by the fixed segment just before the first scan",
			input:    concat(soi, segment(markerAPP0, jfif), segment(markerAPP14, adobe), dqt, scan, eoi),
			expected: concat(soi, dqt, segment(markerAPP0, jfifSegment), segment(markerAPP14, adobe), scan, eoi),
		},
		{
			name:     "JFIF written once",
			input:    concat(soi, segment(markerAPP0, jfif), dqt, segment(markerAPP0, jfif), scan, eoi),
			expected: concat(soi, dqt, segment(markerAPP0, jfifSegment), scan, eoi),
		},
		{
			name:     "JFIF shorter than 14 bytes is dropped",
			input:    concat(soi, segment(markerAPP0, jfif[:jfifMinSize-1]), dqt, scan, eoi),
			expected: concat(soi, dqt, scan, eoi),
		},
		{
			name:     "JFIF after the first scan is dropped",
			input:    concat(soi, dqt, scan, segment(markerAPP0, jfif), scan, eoi),
			expected: concat(soi, dqt, scan, scan, eoi),
		},
		{
			name:     "APP0 that is not JFIF is dropped",
			input:    concat(soi, segment(markerAPP0, []byte("JFXX\x00\x10thumbnail")), dqt, scan, eoi),
			expected: concat(soi, dqt, scan, eoi),
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			out, err := strip(t, tc.input)
			require.NoError(t, err)
			require.Equal(t, tc.expected, out)
			requireStrippedJPEG(t, out)
		})
	}
}

// colorTestJPEGs returns JPEGs whose colors depend on the JFIF segment.
func colorTestJPEGs(tb testing.TB) map[string][]byte {
	tb.Helper()

	enc := encodeTestJPEG(tb)
	jfif := segment(markerAPP0, []byte("JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"))
	adobeRGB := segment(markerAPP14, []byte("Adobe\x00\x64\x00\x00\x00\x00\x00"))

	rgbIDs := withComponentIDs(tb, enc, "RGB")

	return map[string][]byte{
		"JFIF with an Adobe RGB transform": concat(enc[:2], jfif, adobeRGB, enc[2:]),
		"JFIF with RGB component IDs":      concat(rgbIDs[:2], jfif, rgbIDs[2:]),
	}
}

// withComponentIDs returns a copy of a baseline JPEG from encodeTestJPEG with
// its component IDs changed in both the SOF0 and SOS headers.
func withComponentIDs(tb testing.TB, data []byte, ids string) []byte {
	tb.Helper()

	const (
		// Marker, length, precision, height, width and component count.
		sofFirstID = 2 + 2 + 1 + 2 + 2 + 1
		sofEntry   = 3
		// Marker, length and component count.
		sosFirstID = 2 + 2 + 1
		sosEntry   = 2
	)

	out := bytes.Clone(data)
	sof := bytes.Index(out, []byte{markerPrefix, 0xC0})
	sos := bytes.Index(out, []byte{markerPrefix, markerSOS})
	require.Positive(tb, sof)
	require.Positive(tb, sos)

	for i, id := range []byte(ids) {
		out[sof+sofFirstID+i*sofEntry] = id
		out[sos+sosFirstID+i*sosEntry] = id
	}
	return out
}

func TestStripJPEGKeepsColors(t *testing.T) {
	for name, input := range colorTestJPEGs(t) {
		t.Run(name, func(t *testing.T) {
			out, err := strip(t, input)
			require.NoError(t, err)
			require.True(t, reflect.DeepEqual(decode(t, input), decode(t, out)), "image data changed")
		})
	}
}

func TestStripJPEGWithoutMetadataIsUnchanged(t *testing.T) {
	encoded := encodeTestJPEG(t)

	out, err := strip(t, encoded)
	require.NoError(t, err)
	require.Equal(t, encoded, out)
}

func TestStripJPEGTestdata(t *testing.T) {
	tests := []struct {
		file        string
		orientation uint16
		wantErr     error
	}{
		{file: "sample_exif.jpg"},
		{file: "sample_exif_broken_offset.jpg", orientation: 6},
		{file: "sample_exif_corrupted.jpg", wantErr: errors.New("truncated APP1 segment at offset 20: unexpected EOF")},
		{file: "sample_exif_invalid.jpg", wantErr: ErrNotJPEG},
	}

	for _, tc := range tests {
		t.Run(tc.file, func(t *testing.T) {
			input, err := os.ReadFile(testdataDir + tc.file)
			require.NoError(t, err)

			out, err := strip(t, input)
			if tc.wantErr != nil {
				require.EqualError(t, err, tc.wantErr.Error())
				return
			}

			require.NoError(t, err)
			require.Less(t, len(out), len(input))
			requireStrippedJPEG(t, out)
			// The broken-offset sample has no SOF, so only compare images that decode.
			if want, err := jpeg.Decode(bytes.NewReader(input)); err == nil {
				require.True(t, reflect.DeepEqual(want, decode(t, out)), "image data changed")
			}

			segs := walkJPEG(t, out)
			require.Equal(t, byte(markerAPP1), segs[0].marker)
			require.Equal(t, tc.orientation, parseExifTags(segs[0].payload[len(exifHeader):]).orientation)
		})
	}
}

func TestStripJPEGScanData(t *testing.T) {
	sos := segment(markerSOS, []byte{1, 1, 0, 0, 0x3F, 0})
	scan := []byte{0x12, 0xFF, 0x00, 0x34, 0xFF, 0xD3, 0x56}

	tests := []struct {
		name     string
		input    []byte
		expected []byte
	}{
		{
			name:     "stuffed bytes and RST markers are kept",
			input:    concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, markerEOI}),
			expected: concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, markerEOI}),
		},
		{
			name:     "fill bytes before a marker are dropped",
			input:    concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, 0xFF, 0xFF, markerEOI}),
			expected: concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, markerEOI}),
		},
		{
			name:     "metadata between scans is dropped",
			input:    concat([]byte{0xFF, markerSOI}, sos, scan, segment(markerAPP1, exifHeader), sos, scan, []byte{0xFF, markerEOI}),
			expected: concat([]byte{0xFF, markerSOI}, sos, scan, sos, scan, []byte{0xFF, markerEOI}),
		},
		{
			name:     "truncated scan data gets an EOI",
			input:    concat([]byte{0xFF, markerSOI}, sos, scan),
			expected: concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, markerEOI}),
		},
		{
			name:     "truncated segment after a scan gets an EOI",
			input:    concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, 0xC4, 0x00, 0x10}),
			expected: concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, markerEOI}),
		},
		{
			name:     "stray bytes between segments are dropped",
			input:    concat([]byte{0xFF, markerSOI}, []byte{0x00, 0x01}, sos, scan, []byte{0xFF, markerEOI}),
			expected: concat([]byte{0xFF, markerSOI}, sos, scan, []byte{0xFF, markerEOI}),
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			out, err := strip(t, tc.input)
			require.NoError(t, err)
			require.Equal(t, tc.expected, out)
		})
	}
}

func TestStripJPEGErrors(t *testing.T) {
	tests := []struct {
		name    string
		input   []byte
		wantErr string
	}{
		{name: "empty", input: nil, wantErr: "not a JPEG file"},
		{name: "not a JPEG", input: []byte("GIF89a"), wantErr: "not a JPEG file"},
		{
			name:    "file ends before any image data",
			input:   []byte{0xFF, markerSOI, 0x00},
			wantErr: "file ends at offset 3 with no EOI marker: EOF",
		},
		{
			name:    "truncated segment before any scan",
			input:   []byte{0xFF, markerSOI, 0xFF, 0xDB, 0x00, 0x43, 0x00},
			wantErr: "truncated DQT segment at offset 2: unexpected EOF",
		},
		{
			name:    "invalid segment length",
			input:   []byte{0xFF, markerSOI, 0xFF, 0xDB, 0x00, 0x01},
			wantErr: "invalid DQT segment length 1 at offset 2",
		},
		{
			name:    "JPEG-LS frame header",
			input:   concat([]byte{0xFF, markerSOI}, segment(0xF7, []byte("frame header"))),
			wantErr: "unsupported JPEG extension marker JPG7 at offset 2",
		},
		{
			name:    "reserved JPG marker",
			input:   concat([]byte{0xFF, markerSOI}, segment(0xC8, []byte("JPG data"))),
			wantErr: "unsupported JPEG extension marker JPG at offset 2",
		},
		{
			name:    "nested SOI",
			input:   []byte{0xFF, markerSOI, 0xFF, markerSOI},
			wantErr: "unexpected SOI marker at offset 2",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := strip(t, tc.input)
			require.EqualError(t, err, tc.wantErr)
		})
	}
}

func FuzzStripJPEG(f *testing.F) {
	for _, file := range []string{"sample_exif.jpg", "sample_exif_broken_offset.jpg", "sample_exif_corrupted.jpg"} {
		data, err := os.ReadFile(testdataDir + file)
		require.NoError(f, err)
		f.Add(data)
	}
	for _, data := range colorTestJPEGs(f) {
		f.Add(data)
	}

	f.Fuzz(func(t *testing.T, input []byte) {
		out, err := strip(t, input)
		if err != nil {
			return
		}

		requireStrippedJPEG(t, out)

		if want, decodeErr := jpeg.Decode(bytes.NewReader(input)); decodeErr == nil && goDecoderAgreesWithLibjpeg(input) {
			require.True(t, reflect.DeepEqual(want, decode(t, out)), "image data changed")
		}

		again, err := strip(t, out)
		require.NoError(t, err)
		require.Equal(t, out, again, "stripping is not idempotent")
	})
}

// goDecoderAgreesWithLibjpeg reports whether Go's image/jpeg picks the same
// color space as libjpeg and browsers, which the stripper follows. Go reads
// JFIF and Adobe segments after the first scan, lets the last APP0 decide
// JFIF, and accepts a JFIF segment shorter than 14 bytes. This check is rough
// and skips some inputs where the two would agree.
func goDecoderAgreesWithLibjpeg(input []byte) bool {
	sos := bytes.Index(input, []byte{markerPrefix, markerSOS})
	if sos < 0 {
		return true
	}

	app0 := []byte{markerPrefix, markerAPP0}
	if bytes.Contains(input[sos:], app0) || bytes.Contains(input[sos:], []byte{markerPrefix, markerAPP14}) {
		return false
	}

	switch bytes.Count(input[:sos], app0) {
	case 0:
		return true
	case 1:
		i := bytes.Index(input, app0)
		return len(input) >= i+4 && binary.BigEndian.Uint16(input[i+2:]) >= jfifMinSize+2
	default:
		return false
	}
}

func concat(parts ...[]byte) []byte {
	var out []byte
	for _, p := range parts {
		out = append(out, p...)
	}
	return out
}
