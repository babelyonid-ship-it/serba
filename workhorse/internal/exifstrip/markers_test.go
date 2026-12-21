package exifstrip

import (
	"testing"

	"github.com/stretchr/testify/require"
)

func TestMarkerTable(t *testing.T) {
	tests := []struct {
		marker byte
		name   string
		action markerAction
	}{
		{0x01, "TEM", actionStandalone},
		{0x02, "0x02", actionDrop},
		{0xC0, "SOF0", actionKeep},
		{0xC2, "SOF2", actionKeep},
		{0xC4, "DHT", actionKeep},
		{0xC8, "JPG", actionReject},
		{0xCC, "DAC", actionKeep},
		{0xCF, "SOF15", actionKeep},
		{0xD3, "RST3", actionStandalone},
		{0xD8, "SOI", actionStart},
		{0xD9, "EOI", actionEnd},
		{0xDA, "SOS", actionKeep},
		{0xDB, "DQT", actionKeep},
		{0xDF, "EXP", actionKeep},
		{0xE1, "APP1", actionMetadata},
		{0xEE, "APP14", actionMetadata},
		{0xF7, "JPG7", actionReject},
		{0xFE, "COM", actionMetadata},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			require.Equal(t, tc.name, markerName(tc.marker))
			require.Equal(t, tc.action, markerTable[tc.marker].action)
		})
	}
}

func TestMarkerTableMatchesContract(t *testing.T) {
	for m := range 256 {
		keep := markerTable[m].action == actionKeep
		_, allowed := contractImageMarkers[byte(m)]
		require.Equal(t, allowed, keep, "marker 0x%02X", m)
	}
}
