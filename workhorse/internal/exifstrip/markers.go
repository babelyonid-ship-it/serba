package exifstrip

import "fmt"

// Markers referred to by name in the stripper. The full list is markerTable.
const (
	markerPrefix = 0xFF
	markerRST0   = 0xD0
	markerRST7   = 0xD7
	markerSOI    = 0xD8
	markerEOI    = 0xD9
	markerSOS    = 0xDA
	markerAPP0   = 0xE0
	markerAPP1   = 0xE1
	markerAPP14  = 0xEE
	markerCOM    = 0xFE
)

// markerAction is what the stripper does with a segment.
type markerAction int

const (
	// actionDrop removes the segment. It is the default for any marker not in
	// markerTable, because unknown segments can hold arbitrary data.
	actionDrop markerAction = iota
	// actionKeep copies the segment, because a decoder needs it to draw the image.
	actionKeep
	// actionMetadata reads the segment for the tags we keep, then drops it.
	actionMetadata
	// actionStandalone copies a marker that has no length or payload.
	actionStandalone
	// actionReject fails the strip. The segment belongs to a JPEG extension,
	// such as JPEG-LS, so dropping it would leave an image that can't be decoded.
	actionReject
	// actionStart and actionEnd are the start-of-image and end-of-image markers.
	actionStart
	actionEnd
)

type markerInfo struct {
	name   string
	action markerAction
}

// markerTable lists every marker from ITU T.81 Table B.1 and what the
// stripper does with it. The reserved markers 0x02 to 0xBF are left out, so
// they are dropped.
var markerTable = buildMarkerTable([]struct {
	first, last byte
	name        string
	action      markerAction
}{
	{0x01, 0x01, "TEM", actionStandalone},
	{0xC0, 0xCF, "SOF", actionKeep}, // DHT, JPG and DAC are set below.
	{0xC4, 0xC4, "DHT", actionKeep},
	{0xC8, 0xC8, "JPG", actionReject},
	{0xCC, 0xCC, "DAC", actionKeep},
	{0xD0, 0xD7, "RST", actionStandalone},
	{0xD8, 0xD8, "SOI", actionStart},
	{0xD9, 0xD9, "EOI", actionEnd},
	{0xDA, 0xDA, "SOS", actionKeep},
	{0xDB, 0xDB, "DQT", actionKeep},
	{0xDC, 0xDC, "DNL", actionKeep},
	{0xDD, 0xDD, "DRI", actionKeep},
	{0xDE, 0xDE, "DHP", actionKeep},
	{0xDF, 0xDF, "EXP", actionKeep},
	{0xE0, 0xEF, "APP", actionMetadata},
	{0xF0, 0xFD, "JPG", actionReject},
	{0xFE, 0xFE, "COM", actionMetadata},
})

// buildMarkerTable expands marker ranges into a lookup table. Later entries
// override earlier ones. A range gets numbered names, such as APP0 to APP15.
func buildMarkerTable(ranges []struct {
	first, last byte
	name        string
	action      markerAction
}) (table [256]markerInfo) {
	for _, r := range ranges {
		for m := int(r.first); m <= int(r.last); m++ {
			name := r.name
			if r.first != r.last {
				name = fmt.Sprintf("%s%d", r.name, m-int(r.first))
			}
			table[m] = markerInfo{name: name, action: r.action}
		}
	}

	return table
}

func markerName(m byte) string {
	if name := markerTable[m].name; name != "" {
		return name
	}
	return fmt.Sprintf("0x%02X", m)
}
