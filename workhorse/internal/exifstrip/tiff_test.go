package exifstrip

import (
	"bytes"
	"encoding/binary"
	"image"
	"image/color"
	"image/color/palette"
	"math"
	"os"
	"reflect"
	"slices"
	"testing"

	"github.com/stretchr/testify/require"
	"golang.org/x/image/tiff"
)

type testTIFFEntry struct {
	tag, typ uint16
	count    uint32
	value    []byte
}

func shortEntry(bo byteOrder, tag uint16, values ...uint16) testTIFFEntry {
	var v []byte
	for _, x := range values {
		v = bo.AppendUint16(v, x)
	}
	return testTIFFEntry{tag: tag, typ: tiffTypeShort, count: uint32(len(values)), value: v}
}

func longEntry(bo byteOrder, tag uint16, values ...uint32) testTIFFEntry {
	var v []byte
	for _, x := range values {
		v = bo.AppendUint32(v, x)
	}
	return testTIFFEntry{tag: tag, typ: tiffTypeLong, count: uint32(len(values)), value: v}
}

func rationalEntry(bo byteOrder, tag uint16, num, den uint32) testTIFFEntry {
	v := bo.AppendUint32(bo.AppendUint32(nil, num), den)
	return testTIFFEntry{tag: tag, typ: tiffTypeRational, count: 1, value: v}
}

func bytesEntry(tag, typ uint16, value string) testTIFFEntry {
	return testTIFFEntry{tag: tag, typ: typ, count: uint32(len(value)), value: []byte(value)}
}

// buildTIFF writes the header, then data at offset 8, then IFD0 with the
// entries in the given order, then the values that don't fit in an entry.
func buildTIFF(bo byteOrder, entries []testTIFFEntry, data []byte, nextIFD uint32) []byte {
	out := []byte("II")
	if bo == binary.BigEndian {
		out = []byte("MM")
	}
	out = bo.AppendUint16(out, 42)
	out = bo.AppendUint32(out, uint32(8+len(data)))
	out = append(out, data...)
	return appendTIFFIFD(out, bo, entries, nextIFD)
}

// buildTIFFPages is like buildTIFF, with one linked IFD per list of entries.
func buildTIFFPages(bo byteOrder, data []byte, pages ...[]testTIFFEntry) []byte {
	out := buildTIFF(bo, pages[0], data, 0)
	for i, entries := range pages[1:] {
		// Link the previous IFD to this one.
		previous := pages[i]
		bo.PutUint32(out[len(out)-tiffIFDValueSize(previous)-4:], uint32(len(out)))
		out = appendTIFFIFD(out, bo, entries, 0)
	}
	return out
}

// tiffIFDValueSize returns the size of the values written after an IFD.
func tiffIFDValueSize(entries []testTIFFEntry) int {
	size := 0
	for _, e := range entries {
		if len(e.value) > 4 {
			size += len(e.value)
		}
	}
	return size
}

func appendTIFFIFD(out []byte, bo byteOrder, entries []testTIFFEntry, nextIFD uint32) []byte {
	valuePos := uint32(len(out)) + 2 + uint32(len(entries))*12 + 4
	var values []byte
	out = bo.AppendUint16(out, uint16(len(entries)))
	for _, e := range entries {
		out = bo.AppendUint16(out, e.tag)
		out = bo.AppendUint16(out, e.typ)
		out = bo.AppendUint32(out, e.count)
		if len(e.value) > 4 {
			out = bo.AppendUint32(out, valuePos+uint32(len(values)))
			values = append(values, e.value...)
		} else {
			var inline [4]byte
			copy(inline[:], e.value)
			out = append(out, inline[:]...)
		}
	}
	out = bo.AppendUint32(out, nextIFD)
	return append(out, values...)
}

var testTIFFPixels = []byte{0, 32, 64, 96, 128, 160, 192, 224}

// grayTIFFEntries describe a 4x2 8-bit grayscale image stored as one strip
// at offset 8.
func grayTIFFEntries(bo byteOrder) []testTIFFEntry {
	return []testTIFFEntry{
		shortEntry(bo, 256, 4),
		shortEntry(bo, 257, 2),
		shortEntry(bo, 258, 8),
		shortEntry(bo, 259, 1),
		shortEntry(bo, 262, 1),
		longEntry(bo, 273, 8),
		shortEntry(bo, 274, 6),
		shortEntry(bo, 277, 1),
		shortEntry(bo, 278, 2),
		longEntry(bo, 279, uint32(len(testTIFFPixels))),
		rationalEntry(bo, 282, 72, 1),
		rationalEntry(bo, 283, 72, 1),
		shortEntry(bo, 296, 2),
	}
}

// metadataTIFFEntries are tags that cameras and editors write. Pointer tags
// point at the image data, since the stripper must never follow them.
func metadataTIFFEntries(bo byteOrder) []testTIFFEntry {
	return []testTIFFEntry{
		bytesEntry(270, 2, "secret description\x00"),
		bytesEntry(271, 2, "Canon\x00"),
		bytesEntry(272, 2, "EOS R5\x00"),
		bytesEntry(305, 2, "GIMP 2.10\x00"),
		bytesEntry(306, 2, "2021:04:08 13:59:52\x00"),
		bytesEntry(315, 2, "Jane Doe\x00"),
		bytesEntry(316, 2, "jane-laptop\x00"),
		longEntry(bo, 330, 8),
		bytesEntry(700, tiffTypeByte, "<x:xmpmeta/>"),
		bytesEntry(33432, 2, "(c) Jane Doe\x00"),
		bytesEntry(33723, tiffTypeUndefined, "IPTC data"),
		bytesEntry(34377, tiffTypeByte, "8BIM data"),
		longEntry(bo, 34665, 8),
		bytesEntry(34675, tiffTypeUndefined, "ICC profile data"),
		longEntry(bo, 34853, 8),
	}
}

// sortedTIFFEntries joins entries in tag order, which the Go decoder requires.
func sortedTIFFEntries(lists ...[]testTIFFEntry) []testTIFFEntry {
	out := slices.Concat(lists...)
	slices.SortFunc(out, func(a, b testTIFFEntry) int { return int(a.tag) - int(b.tag) })
	return out
}

func stripTIFF(t *testing.T, input []byte) ([]byte, error) {
	t.Helper()

	var out bytes.Buffer
	err := StripTIFF(bytes.NewReader(input), int64(len(input)), &out)
	return out.Bytes(), err
}

func decodeTIFF(t *testing.T, data []byte) image.Image {
	t.Helper()

	img, err := tiff.Decode(bytes.NewReader(data))
	require.NoError(t, err)
	return img
}

// tiffTagList returns the tags in the IFD at offset 8.
func tiffTagList(data []byte) []uint16 {
	return tiffPageTags(data)[0]
}

// tiffPageTags returns the tags of each IFD in the chain.
func tiffPageTags(data []byte) [][]uint16 {
	bo := binary.ByteOrder(binary.LittleEndian)
	if string(data[:2]) == "MM" {
		bo = binary.BigEndian
	}

	var pages [][]uint16
	for ifd := bo.Uint32(data[4:]); ifd != 0; {
		n := uint32(bo.Uint16(data[ifd:]))
		var tags []uint16
		for i := range n {
			tags = append(tags, bo.Uint16(data[ifd+2+i*12:]))
		}
		pages = append(pages, tags)
		ifd = bo.Uint32(data[ifd+2+n*12:])
	}
	return pages
}

func TestStripTIFFDropsMetadata(t *testing.T) {
	for _, bo := range []byteOrder{binary.LittleEndian, binary.BigEndian} {
		t.Run(bo.String(), func(t *testing.T) {
			input := buildTIFF(bo, sortedTIFFEntries(metadataTIFFEntries(bo), grayTIFFEntries(bo)), testTIFFPixels, 0)

			out, err := stripTIFF(t, input)
			require.NoError(t, err)
			requireStrippedTIFF(t, out)

			require.Equal(t, []uint16{256, 257, 258, 259, 262, 273, 274, 277, 278, 279, 282, 283, 296}, tiffTagList(out))
			require.True(t, reflect.DeepEqual(decodeTIFF(t, input), decodeTIFF(t, out)), "image data changed")
			for _, s := range []string{"secret", "Canon", "Jane", "xmpmeta", "IPTC", "8BIM", "ICC"} {
				require.NotContains(t, string(out), s)
			}
		})
	}
}

// pagedTestTIFF returns a TIFF with four IFDs: a page, a reduced-resolution
// copy of it, a second page, and an Exif thumbnail.
func pagedTestTIFF(bo byteOrder) []byte {
	page := func(offset uint32, more ...testTIFFEntry) []testTIFFEntry {
		entries := grayTIFFEntries(bo)
		entries[slices.IndexFunc(entries, func(e testTIFFEntry) bool { return e.tag == 273 })] = longEntry(bo, 273, offset)
		return sortedTIFFEntries(entries, more)
	}

	return buildTIFFPages(bo, []byte("page one"+"low res!"+"page two"),
		page(8, bytesEntry(315, 2, "Jane Doe\x00")),
		page(16, longEntry(bo, 254, 1)),
		page(24, longEntry(bo, 254, 2), bytesEntry(316, 2, "jane-laptop\x00")),
		[]testTIFFEntry{shortEntry(bo, 259, 6), longEntry(bo, 513, 8), longEntry(bo, 514, 8)},
	)
}

func TestStripTIFFPages(t *testing.T) {
	for _, bo := range []byteOrder{binary.LittleEndian, binary.BigEndian} {
		t.Run(bo.String(), func(t *testing.T) {
			input := pagedTestTIFF(bo)
			require.Len(t, tiffPageTags(input), 4)

			out, err := stripTIFF(t, input)
			require.NoError(t, err)
			requireStrippedTIFF(t, out)

			tags := []uint16{256, 257, 258, 259, 262, 273, 274, 277, 278, 279, 282, 283, 296}
			require.Equal(t, [][]uint16{tags, append([]uint16{254}, tags...)}, tiffPageTags(out))
			require.Contains(t, string(out), "page one")
			require.Contains(t, string(out), "page two")
			for _, s := range []string{"low res!", "Jane", "laptop"} {
				require.NotContains(t, string(out), s)
			}
			require.True(t, reflect.DeepEqual(decodeTIFF(t, input), decodeTIFF(t, out)), "image data changed")

			again, err := stripTIFF(t, out)
			require.NoError(t, err)
			require.Equal(t, out, again, "stripping is not idempotent")
		})
	}
}

func TestStripTIFFTestdata(t *testing.T) {
	input, err := os.ReadFile(testdataDir + "sample_exif.tiff")
	require.NoError(t, err)

	out, err := stripTIFF(t, input)
	require.NoError(t, err)
	requireStrippedTIFF(t, out)

	require.Equal(t, []uint16{256, 257, 258, 259, 262, 273, 274, 277, 278, 279, 282, 283, 284, 296, 339}, tiffTagList(out))
	require.True(t, reflect.DeepEqual(decodeTIFF(t, input), decodeTIFF(t, out)), "image data changed")

	again, err := stripTIFF(t, out)
	require.NoError(t, err)
	require.Equal(t, out, again, "stripping is not idempotent")
}

// encodedTestTIFFs returns TIFFs written by golang.org/x/image/tiff, which
// puts the image data before IFD0.
func encodedTestTIFFs(tb testing.TB) map[string][]byte {
	tb.Helper()

	rect := image.Rect(0, 0, 33, 17)
	rgba, gray16 := image.NewRGBA(rect), image.NewGray16(rect)
	paletted := image.NewPaletted(rect, palette.Plan9)
	for x := range 33 {
		for y := range 17 {
			c := color.RGBA{R: uint8(x * 7), G: uint8(y * 15), B: 99, A: uint8(255 - x)}
			rgba.Set(x, y, c)
			gray16.Set(x, y, color.Gray16{Y: uint16(x * y * 113)})
			paletted.Set(x, y, c)
		}
	}

	out := map[string][]byte{}
	for name, img := range map[string]image.Image{"RGBA": rgba, "Gray16": gray16, "Paletted": paletted} {
		for _, opts := range []*tiff.Options{nil, {Compression: tiff.Deflate, Predictor: true}} {
			var buf bytes.Buffer
			require.NoError(tb, tiff.Encode(&buf, img, opts))
			if opts != nil {
				name += " deflate"
			}
			out[name] = buf.Bytes()
		}
	}
	return out
}

// tiledTestTIFF returns a 16x16 grayscale image stored as one 16x16 tile.
func tiledTestTIFF(bo byteOrder) []byte {
	pixels := make([]byte, 256)
	for i := range pixels {
		pixels[i] = byte(i)
	}
	return buildTIFF(bo, []testTIFFEntry{
		shortEntry(bo, 256, 16),
		shortEntry(bo, 257, 16),
		shortEntry(bo, 258, 8),
		shortEntry(bo, 259, 1),
		shortEntry(bo, 262, 1),
		bytesEntry(305, 2, "tiled editor\x00"),
		shortEntry(bo, 322, 16),
		shortEntry(bo, 323, 16),
		longEntry(bo, 324, 8),
		longEntry(bo, 325, 256),
	}, pixels, 0)
}

func TestStripTIFFLayouts(t *testing.T) {
	inputs := encodedTestTIFFs(t)
	inputs["tiled"] = tiledTestTIFF(binary.BigEndian)

	for name, input := range inputs {
		t.Run(name, func(t *testing.T) {
			out, err := stripTIFF(t, input)
			require.NoError(t, err)
			requireStrippedTIFF(t, out)
			require.True(t, reflect.DeepEqual(decodeTIFF(t, input), decodeTIFF(t, out)), "image data changed")

			again, err := stripTIFF(t, out)
			require.NoError(t, err)
			require.Equal(t, out, again, "stripping is not idempotent")
		})
	}
}

func TestStripTIFFDropsBadOptionalTags(t *testing.T) {
	bo := binary.LittleEndian

	tests := map[string]testTIFFEntry{
		"value outside the file": {tag: 282, typ: tiffTypeRational, count: 1, value: bo.AppendUint32(nil, 1<<20)},
		"unexpected type":        shortEntry(bo, 282, 72),
	}

	for name, xResolution := range tests {
		t.Run(name, func(t *testing.T) {
			entries := grayTIFFEntries(bo)
			entries[slices.IndexFunc(entries, func(e testTIFFEntry) bool { return e.tag == 282 })] = xResolution

			out, err := stripTIFF(t, buildTIFF(bo, entries, testTIFFPixels, 0))
			require.NoError(t, err)
			requireStrippedTIFF(t, out)
			require.NotContains(t, tiffTagList(out), uint16(282))
		})
	}
}

func TestStripTIFFErrors(t *testing.T) {
	bo := binary.LittleEndian
	gray := grayTIFFEntries(bo)
	withEntries := func(change func([]testTIFFEntry) []testTIFFEntry) []byte {
		return buildTIFF(bo, change(slices.Clone(gray)), testTIFFPixels, 0)
	}
	replace := func(tag uint16, e testTIFFEntry) func([]testTIFFEntry) []testTIFFEntry {
		return func(entries []testTIFFEntry) []testTIFFEntry {
			for i := range entries {
				if entries[i].tag == tag {
					entries[i] = e
				}
			}
			return entries
		}
	}
	remove := func(tag uint16) func([]testTIFFEntry) []testTIFFEntry {
		return func(entries []testTIFFEntry) []testTIFFEntry {
			return slices.DeleteFunc(entries, func(e testTIFFEntry) bool { return e.tag == tag })
		}
	}

	// Two strips that each cover the whole file.
	twoStrips := func(n uint32) []byte {
		return withEntries(func(e []testTIFFEntry) []testTIFFEntry {
			e = replace(273, longEntry(bo, 273, 0, 0))(e)
			return replace(279, longEntry(bo, 279, n, n))(e)
		})
	}
	overlappingStrips := twoStrips(uint32(len(twoStrips(0))))

	// Thumbnail pages are skipped without reading image data.
	thumbnail := []testTIFFEntry{shortEntry(bo, 254, 1)}
	bigThumbnail := append(slices.Clone(thumbnail), make([]testTIFFEntry, math.MaxUint16-1)...)
	tooManyPages := buildTIFFPages(bo, testTIFFPixels, append([][]testTIFFEntry{gray}, slices.Repeat([][]testTIFFEntry{thumbnail}, maxTIFFPages)...)...)
	tooManyEntries := buildTIFFPages(bo, testTIFFPixels, append([][]testTIFFEntry{gray}, slices.Repeat([][]testTIFFEntry{bigThumbnail}, maxTIFFEntries/math.MaxUint16+1)...)...)

	tests := []struct {
		name    string
		input   []byte
		wantErr string
	}{
		{name: "not a TIFF", input: []byte("hello world"), wantErr: "not a TIFF file"},
		{name: "short header", input: []byte("II*\x00"), wantErr: "not a TIFF file"},
		{name: "BigTIFF", input: []byte("II+\x00\x08\x00\x00\x00\x00\x00\x00\x00"), wantErr: "BigTIFF is not supported"},
		{name: "IFD0 outside the file", input: []byte("II*\x00\xe8\x03\x00\x00"), wantErr: "TIFF IFD0 offset 1000 is outside the file"},
		{name: "IFD0 with no entries", input: []byte("II*\x00\x08\x00\x00\x00\x00\x00"), wantErr: "TIFF IFD0 has no entries"},
		{name: "IFD0 past the end", input: []byte("II*\x00\x08\x00\x00\x00\x05\x00"), wantErr: "TIFF IFD0 at offset 8 runs past the end of the file"},
		{
			name:    "duplicate tag",
			input:   withEntries(func(e []testTIFFEntry) []testTIFFEntry { return append(e, shortEntry(bo, 256, 4)) }),
			wantErr: "duplicate TIFF tag ImageWidth",
		},
		{
			name:    "next page outside the file",
			input:   buildTIFF(bo, gray, testTIFFPixels, 1<<20),
			wantErr: "TIFF IFD1 offset 1048576 is outside the file",
		},
		{
			name: "values larger than the file",
			input: withEntries(func(e []testTIFFEntry) []testTIFFEntry {
				mostOfTheFile := uint32(150)
				return append(e,
					testTIFFEntry{tag: 320, typ: tiffTypeByte, count: mostOfTheFile, value: bo.AppendUint32(nil, 0)},
					testTIFFEntry{tag: 338, typ: tiffTypeByte, count: mostOfTheFile, value: bo.AppendUint32(nil, 0)})
			}),
			wantErr: "TIFF tag values are larger than the file",
		},
		{name: "too many pages", input: tooManyPages, wantErr: "TIFF has too many pages"},
		{name: "too many IFD entries", input: tooManyEntries, wantErr: "TIFF has too many IFD entries"},
		{
			name:    "pages in a loop",
			input:   buildTIFF(bo, gray, testTIFFPixels, uint32(8+len(testTIFFPixels))),
			wantErr: "TIFF pages form a loop",
		},
		{
			name:    "second page with no byte counts",
			input:   buildTIFFPages(bo, testTIFFPixels, gray, remove(279)(slices.Clone(gray))),
			wantErr: "TIFF has StripOffsets but no byte counts",
		},
		{name: "no image data", input: withEntries(remove(273)), wantErr: "TIFF has no image data"},
		{name: "no strips", input: withEntries(replace(273, testTIFFEntry{tag: 273, typ: tiffTypeLong})), wantErr: "TIFF has no image data"},
		{name: "no byte counts", input: withEntries(remove(279)), wantErr: "TIFF has StripOffsets but no byte counts"},
		{
			name: "strips and tiles",
			input: withEntries(func(e []testTIFFEntry) []testTIFFEntry {
				return append(e, longEntry(bo, 324, 8), longEntry(bo, 325, 8))
			}),
			wantErr: "TIFF has both strips and tiles",
		},
		{
			name:    "byte count mismatch",
			input:   withEntries(replace(273, longEntry(bo, 273, 8, 12))),
			wantErr: "TIFF has 2 StripOffsets but 1 byte counts",
		},
		{
			name:    "strip outside the file",
			input:   withEntries(replace(273, longEntry(bo, 273, 1<<20))),
			wantErr: "TIFF StripOffsets entry 0 at offset 1048576 is outside the file",
		},
		{
			name:    "zero byte count",
			input:   withEntries(replace(279, longEntry(bo, 279, 0))),
			wantErr: "TIFF StripOffsets entry 0 has a zero byte count",
		},
		{
			name:    "strips larger than the file",
			input:   overlappingStrips,
			wantErr: "TIFF image data is larger than the file",
		},
		{
			name:    "strip offsets value outside the file",
			input:   append(withEntries(replace(273, longEntry(bo, 273, 8, 8)))[:8+len(testTIFFPixels)+2+13*12+4], 0),
			wantErr: "TIFF tag StripOffsets value at offset 178 is outside the file",
		},
		{
			name: "BitsPerSample value outside the file",
			input: withEntries(replace(258, testTIFFEntry{
				tag: 258, typ: tiffTypeShort, count: 3, value: bo.AppendUint32(nil, 1<<20),
			})),
			wantErr: "TIFF tag BitsPerSample value at offset 1048576 is outside the file",
		},
		{
			name:    "Compression with an unexpected type",
			input:   withEntries(replace(259, testTIFFEntry{tag: 259, typ: 8, count: 1, value: bo.AppendUint16(nil, 5)})),
			wantErr: "TIFF tag Compression has unsupported type 8",
		},
		{
			name:    "too many strips",
			input:   withEntries(replace(273, testTIFFEntry{tag: 273, typ: tiffTypeLong, count: maxTIFFBlocks + 1})),
			wantErr: "TIFF tag StripOffsets has too many values",
		},
		{
			name:    "old-style JPEG",
			input:   withEntries(replace(259, shortEntry(bo, 259, 6))),
			wantErr: "TIFF old-style JPEG compression is not supported",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := stripTIFF(t, tc.input)
			require.EqualError(t, err, tc.wantErr)
		})
	}
}

func FuzzStripTIFF(f *testing.F) {
	for _, bo := range []byteOrder{binary.LittleEndian, binary.BigEndian} {
		f.Add(buildTIFF(bo, sortedTIFFEntries(metadataTIFFEntries(bo), grayTIFFEntries(bo)), testTIFFPixels, 0))
		f.Add(tiledTestTIFF(bo))
		f.Add(pagedTestTIFF(bo))
	}
	for _, data := range encodedTestTIFFs(f) {
		f.Add(data)
	}
	data, err := os.ReadFile(testdataDir + "takes_lot_of_memory_to_decode.tiff")
	require.NoError(f, err)
	f.Add(data)

	f.Fuzz(func(t *testing.T, input []byte) {
		out, err := stripTIFF(t, input)
		if err != nil {
			return
		}

		requireStrippedTIFF(t, out)

		// Skip large images so the decoder doesn't allocate a lot of memory.
		if cfg, cfgErr := tiff.DecodeConfig(bytes.NewReader(input)); cfgErr == nil && cfg.Width*cfg.Height <= 1<<16 {
			if want, decodeErr := tiff.Decode(bytes.NewReader(input)); decodeErr == nil {
				require.True(t, reflect.DeepEqual(want, decodeTIFF(t, out)), "image data changed")
			}
		}

		again, err := stripTIFF(t, out)
		require.NoError(t, err)
		require.Equal(t, out, again, "stripping is not idempotent")
	})
}
