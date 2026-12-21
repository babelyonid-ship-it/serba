package exifstrip

import (
	"bytes"
	"io"
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/require"
)

func TestStrip(t *testing.T) {
	jpegInput, err := os.ReadFile(testdataDir + "sample_exif.jpg")
	require.NoError(t, err)
	tiffInput, err := os.ReadFile(testdataDir + "sample_exif.tiff")
	require.NoError(t, err)

	wantJPEG, err := strip(t, jpegInput)
	require.NoError(t, err)
	wantTIFF, err := stripTIFF(t, tiffInput)
	require.NoError(t, err)

	tests := []struct {
		name  string
		input []byte
		want  []byte
	}{
		{name: "JPEG", input: jpegInput, want: wantJPEG},
		{name: "TIFF", input: tiffInput, want: wantTIFF},
	}

	for _, tc := range tests {
		t.Run(tc.name+" from a file", func(t *testing.T) {
			// The file position is not at the start, as with a shell redirect
			// after something else read part of the file.
			path := filepath.Join(t.TempDir(), "input")
			require.NoError(t, os.WriteFile(path, append([]byte("prefix"), tc.input...), 0o600))
			f, err := os.Open(path)
			require.NoError(t, err)
			defer f.Close()
			_, err = f.Seek(int64(len("prefix")), io.SeekStart)
			require.NoError(t, err)

			var out bytes.Buffer
			require.NoError(t, Strip(f, &out))
			require.Equal(t, tc.want, out.Bytes())
		})

		t.Run(tc.name+" from a pipe", func(t *testing.T) {
			r, w, err := os.Pipe()
			require.NoError(t, err)
			defer r.Close()
			go func() {
				_, _ = w.Write(tc.input)
				_ = w.Close()
			}()

			var out bytes.Buffer
			require.NoError(t, Strip(r, &out))
			require.Equal(t, tc.want, out.Bytes())
		})
	}
}

func TestStripRejectsOtherFormats(t *testing.T) {
	path := filepath.Join(t.TempDir(), "input")
	require.NoError(t, os.WriteFile(path, []byte("GIF89a"), 0o600))
	f, err := os.Open(path)
	require.NoError(t, err)
	defer f.Close()

	require.ErrorIs(t, Strip(f, io.Discard), ErrNotJPEG)
}
