package exifstrip

import (
	"bytes"
	"encoding/binary"
	"testing"

	"github.com/stretchr/testify/require"
)

// The checks in this file are the contract described in the package
// documentation. They use their own parser and constants on purpose, so a bug
// in the stripper can't hide a matching bug in the check.

// contractImageMarkers are the only segments allowed in the output besides the
// JFIF, Exif and Adobe segments.
var contractImageMarkers = map[byte]string{
	0xC0: "SOF0", 0xC1: "SOF1", 0xC2: "SOF2", 0xC3: "SOF3",
	0xC4: "DHT",
	0xC5: "SOF5", 0xC6: "SOF6", 0xC7: "SOF7",
	0xC9: "SOF9", 0xCA: "SOF10", 0xCB: "SOF11",
	0xCC: "DAC",
	0xCD: "SOF13", 0xCE: "SOF14", 0xCF: "SOF15",
	0xDA: "SOS", 0xDB: "DQT", 0xDC: "DNL", 0xDD: "DRI", 0xDE: "DHP", 0xDF: "EXP",
}

// contractExifTags maps each Exif tag allowed in the output to its type:
// 3 is SHORT and 5 is RATIONAL.
var contractExifTags = map[uint16]uint16{
	0x0112: 3, // Orientation
	0x011A: 5, // XResolution
	0x011B: 5, // YResolution
	0x0128: 3, // ResolutionUnit
	0x0213: 3, // YCbCrPositioning
}

type contractSegment struct {
	marker  byte
	payload []byte
}

// requireStrippedJPEG fails the test unless data meets the guarantee in the
// package documentation.
func requireStrippedJPEG(t *testing.T, data []byte) {
	t.Helper()

	var jfifCount, exifCount, adobeCount int
	for _, s := range walkJPEG(t, data) {
		switch {
		case contractImageMarkers[s.marker] != "":
		case s.marker == 0xE0:
			jfifCount++
			require.Equal(t, []byte("JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"), s.payload, "JFIF segment is not the fixed one")
		case s.marker == 0xE1:
			exifCount++
			requireMinimalExif(t, s.payload)
		case s.marker == 0xEE:
			adobeCount++
			require.Len(t, s.payload, 12, "Adobe segment is not cut to its fixed fields")
			require.True(t, bytes.HasPrefix(s.payload, []byte("Adobe")))
		default:
			require.Failf(t, "segment not allowed in output", "marker 0x%02X", s.marker)
		}
	}

	require.LessOrEqual(t, jfifCount, 1, "more than one JFIF segment")
	require.LessOrEqual(t, exifCount, 1, "more than one Exif segment")
	require.LessOrEqual(t, adobeCount, 1, "more than one Adobe segment")
}

// requireMinimalExif checks that an Exif payload is the big-endian TIFF block
// we write: one IFD with only allowed tags, in order, and nothing else.
func requireMinimalExif(t *testing.T, p []byte) {
	t.Helper()

	header := []byte("Exif\x00\x00MM\x00\x2a\x00\x00\x00\x08")
	require.True(t, bytes.HasPrefix(p, header), "unexpected Exif header")
	require.GreaterOrEqual(t, len(p), len(header)+2)

	bo := binary.BigEndian
	n := int(bo.Uint16(p[len(header):]))
	require.True(t, n >= 1 && n <= len(contractExifTags), "unexpected Exif entry count %d", n)

	entries := len(header) + 2
	require.GreaterOrEqual(t, len(p), entries+n*12+4)

	rationals := 0
	var lastTag uint16
	for i := range n {
		e := p[entries+i*12:]
		tag, typ, count := bo.Uint16(e), bo.Uint16(e[2:]), bo.Uint32(e[4:])

		wantType, ok := contractExifTags[tag]
		require.True(t, ok, "Exif tag 0x%04X not allowed", tag)
		require.Equal(t, wantType, typ, "Exif tag 0x%04X has the wrong type", tag)
		require.Equal(t, uint32(1), count)
		require.Greater(t, tag, lastTag, "Exif tags are not in order")
		lastTag = tag

		if typ == 5 {
			rationals++
		}
	}

	require.Zero(t, bo.Uint32(p[entries+n*12:]), "Exif links to another IFD")
	require.Len(t, p, entries+n*12+4+rationals*8, "Exif segment holds extra bytes")
}

// walkJPEG returns the segments of a well-formed JPEG, including those
// between and after scans. It fails the test on anything after EOI.
func walkJPEG(t *testing.T, data []byte) []contractSegment {
	t.Helper()

	require.GreaterOrEqual(t, len(data), 4)
	require.Equal(t, []byte{0xFF, 0xD8}, data[:2], "missing SOI")

	isRestart := func(m byte) bool { return m >= 0xD0 && m <= 0xD7 }

	var segs []contractSegment
	i := 2
	for {
		require.Less(t, i+1, len(data), "missing EOI")
		require.Equal(t, byte(0xFF), data[i], "expected a marker at offset %d", i)
		m := data[i+1]
		i += 2

		if m == 0xD9 {
			require.Equal(t, len(data), i, "data after EOI")
			return segs
		}

		if m == 0x01 || isRestart(m) {
			continue
		}

		require.LessOrEqual(t, i+2, len(data))
		l := int(binary.BigEndian.Uint16(data[i:]))
		require.GreaterOrEqual(t, l, 2)
		require.LessOrEqual(t, i+l, len(data))
		segs = append(segs, contractSegment{marker: m, payload: data[i+2 : i+l]})
		i += l

		if m != 0xDA {
			continue
		}

		for i < len(data)-1 && (data[i] != 0xFF || data[i+1] == 0x00 || isRestart(data[i+1])) {
			i++
		}
	}
}

// contractTIFFTags are the only tags allowed in a stripped TIFF.
var contractTIFFTags = map[uint16]string{
	254: "NewSubfileType",
	256: "ImageWidth", 257: "ImageLength", 258: "BitsPerSample", 259: "Compression",
	262: "PhotometricInterpretation", 266: "FillOrder", 273: "StripOffsets",
	274: "Orientation", 277: "SamplesPerPixel", 278: "RowsPerStrip",
	279: "StripByteCounts", 282: "XResolution", 283: "YResolution",
	284: "PlanarConfiguration", 292: "T4Options", 293: "T6Options",
	296: "ResolutionUnit", 317: "Predictor", 320: "ColorMap", 322: "TileWidth",
	323: "TileLength", 324: "TileOffsets", 325: "TileByteCounts",
	338: "ExtraSamples", 339: "SampleFormat", 347: "JPEGTables",
	529: "YCbCrCoefficients", 530: "YCbCrSubSampling", 531: "YCbCrPositioning",
	532: "ReferenceBlackWhite",
}

// requireStrippedTIFF fails the test unless data is a TIFF whose pages hold
// only allowed tags, and every byte of the file belongs to the header, an
// IFD, a tag value or an image block. Only 1-byte zero gaps, which align
// values and IFDs, are allowed between them.
func requireStrippedTIFF(t *testing.T, data []byte) {
	t.Helper()

	require.GreaterOrEqual(t, len(data), 8)
	var bo binary.ByteOrder = binary.LittleEndian
	if string(data[:2]) == "MM" {
		bo = binary.BigEndian
	} else {
		require.Equal(t, "II", string(data[:2]))
	}
	require.Equal(t, uint16(42), bo.Uint16(data[2:]))
	require.Equal(t, uint32(8), bo.Uint32(data[4:]), "IFD0 is not right after the header")

	owner := make([]string, len(data))
	claim := func(start, end int, what string) {
		require.LessOrEqual(t, end, len(data), "%s runs past the end of the file", what)
		for i := start; i < end; i++ {
			require.Empty(t, owner[i], "%s overlaps %s at offset %d", what, owner[i], i)
			owner[i] = what
		}
	}
	claim(0, 8, "header")

	// A page that is claimed twice fails, so the chain of IFDs can't loop.
	for ifd, page := 8, 0; ifd != 0; page++ {
		require.Zero(t, ifd%2, "IFD%d is not on a word boundary", page)
		values, next := requireStrippedTIFFPage(t, data, bo, ifd, claim)
		if page > 0 {
			require.Zero(t, append(values[254], 0)[0]&1, "IFD%d is a reduced-resolution copy", page)
		}
		ifd = next
	}

	for i := 0; i < len(data); i++ {
		if owner[i] == "" {
			require.Zero(t, data[i], "TIFF has unclaimed data at offset %d", i)
			require.True(t, i+1 < len(data) && owner[i+1] != "" && owner[i+1] != "image block",
				"TIFF has a gap at offset %d", i)
		}
	}
}

// requireStrippedTIFFPage checks the IFD at offset ifd and claims its bytes,
// its values and its image blocks. It returns the integer values of its tags
// and the offset of the next IFD.
func requireStrippedTIFFPage(t *testing.T, data []byte, bo binary.ByteOrder, ifd int, claim func(start, end int, what string)) (map[uint16][]uint32, int) {
	t.Helper()

	require.LessOrEqual(t, ifd+2, len(data))
	n := int(bo.Uint16(data[ifd:]))
	ifdEnd := ifd + 2 + n*12 + 4
	claim(ifd, ifdEnd, "IFD")

	typeSizes := map[uint16]int{1: 1, 3: 2, 4: 4, 5: 8, 7: 1}
	values := map[uint16][]uint32{}
	var lastTag uint16
	for i := range n {
		e := data[ifd+2+i*12:]
		tag, typ, count := bo.Uint16(e), bo.Uint16(e[2:]), int(bo.Uint32(e[4:]))
		name, ok := contractTIFFTags[tag]
		require.True(t, ok, "TIFF tag %d not allowed", tag)
		require.Greater(t, tag, lastTag, "TIFF tags are not in order")
		lastTag = tag

		size, ok := typeSizes[typ]
		require.True(t, ok, "TIFF tag %s has type %d", name, typ)

		value := e[8:12]
		if l := count * size; l > 4 {
			off := int(bo.Uint32(e[8:]))
			require.Zero(t, off%2, "TIFF tag %s value is not on a word boundary", name)
			claim(off, off+l, name)
			value = data[off : off+l]
		} else {
			require.Equal(t, make([]byte, 4-l), value[l:], "TIFF tag %s has bytes after its value", name)
		}

		for j := range count {
			switch typ {
			case 1:
				values[tag] = append(values[tag], uint32(value[j]))
			case 3:
				values[tag] = append(values[tag], uint32(bo.Uint16(value[2*j:])))
			case 4:
				values[tag] = append(values[tag], bo.Uint32(value[4*j:]))
			}
		}
	}

	offsets, counts := values[273], values[279]
	if _, tiles := values[324]; tiles {
		require.NotContains(t, values, uint16(273), "TIFF has both strips and tiles")
		offsets, counts = values[324], values[325]
	}
	require.NotEmpty(t, offsets, "TIFF has no image data")
	require.Len(t, counts, len(offsets))
	for i := range offsets {
		require.NotZero(t, counts[i], "image block %d is empty", i)
		claim(int(offsets[i]), int(offsets[i])+int(counts[i]), "image block")
	}

	return values, int(bo.Uint32(data[ifdEnd-4:]))
}
