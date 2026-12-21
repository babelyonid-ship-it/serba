package exifstrip

import (
	"testing"

	"github.com/stretchr/testify/require"
)

func TestParseExifTags(t *testing.T) {
	tiff := func(entries [][3]uint32, rationals [][2]uint32) []byte {
		return littleEndianExif(entries, rationals)[len(exifHeader):]
	}

	tests := []struct {
		name     string
		input    []byte
		expected exifTags
	}{
		{
			name: "all preserved tags",
			input: tiff([][3]uint32{
				{tagOrientation, typeShort, 8},
				{tagXResolution, typeRational, 0},
				{tagYResolution, typeRational, 1},
				{tagResolutionUnit, typeShort, 3},
				{tagYCbCrPositioning, typeShort, 2},
			}, [][2]uint32{{300, 1}, {150, 2}}),
			expected: exifTags{
				orientation:      8,
				xResolution:      rational{300, 1},
				yResolution:      rational{150, 2},
				resolutionUnit:   3,
				ycbcrPositioning: 2,
			},
		},
		{
			name:     "big-endian round trip",
			input:    exifTags{orientation: 3, yResolution: rational{72, 1}}.encode()[len(exifHeader):],
			expected: exifTags{orientation: 3, yResolution: rational{72, 1}},
		},
		{
			name:     "first duplicate wins",
			input:    tiff([][3]uint32{{tagOrientation, typeShort, 6}, {tagOrientation, typeShort, 3}}, nil),
			expected: exifTags{orientation: 6},
		},
		{
			name: "out-of-range values are ignored",
			input: tiff([][3]uint32{
				{tagOrientation, typeShort, 9},
				{tagResolutionUnit, typeShort, 0},
				{tagYCbCrPositioning, typeShort, 3},
			}, nil),
		},
		{
			name:  "wrong types are ignored",
			input: tiff([][3]uint32{{tagOrientation, 4, 6}, {tagXResolution, typeShort, 72}}, nil),
		},
		{
			name:  "zero rationals are ignored",
			input: tiff([][3]uint32{{tagXResolution, typeRational, 0}, {tagYResolution, typeRational, 1}}, [][2]uint32{{72, 0}, {0, 1}}),
		},
		{
			name:     "entry count past the end reads the entries that fit",
			input:    tiff([][3]uint32{{tagOrientation, typeShort, 6}}, nil)[:tiffHeaderSize+2+ifdEntrySize],
			expected: exifTags{orientation: 6},
		},
		{
			name:  "rational offset past the end is ignored",
			input: tiff([][3]uint32{{tagXResolution, typeRational, 0}}, [][2]uint32{{72, 1}})[:tiffHeaderSize+2+ifdEntrySize+4],
		},
		{
			name:  "IFD offset past the end",
			input: []byte{'I', 'I', 42, 0, 0xFF, 0xFF, 0xFF, 0xFF},
		},
		{
			name:  "IFD offset inside the header",
			input: []byte{'M', 'M', 0, 42, 0, 0, 0, 0, 0, 1},
		},
		{
			name:  "bad byte order",
			input: []byte{'X', 'X', 42, 0, 8, 0, 0, 0, 0, 0},
		},
		{
			name:  "bad magic",
			input: []byte{'I', 'I', 43, 0, 8, 0, 0, 0, 0, 0},
		},
		{
			name:  "too short",
			input: []byte{'I', 'I'},
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			require.Equal(t, tc.expected, parseExifTags(tc.input))
		})
	}
}

func TestEncodeWithoutTags(t *testing.T) {
	require.Nil(t, exifTags{}.encode())
}
