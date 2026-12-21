package exifstrip

import (
	"encoding/binary"
)

const (
	tagOrientation      = 0x0112
	tagXResolution      = 0x011A
	tagYResolution      = 0x011B
	tagResolutionUnit   = 0x0128
	tagYCbCrPositioning = 0x0213

	typeShort    = 3
	typeRational = 5

	tiffHeaderSize = 8
	ifdEntrySize   = 12
)

type rational struct {
	num, den uint32
}

// exifTags holds the IFD0 tags we preserve. A zero value means the tag is absent.
type exifTags struct {
	orientation      uint16
	xResolution      rational
	yResolution      rational
	resolutionUnit   uint16
	ycbcrPositioning uint16
}

// parseExifTags reads the preserved tags from IFD0 only, following no offsets
// except the values of the two resolution tags. Malformed data or out-of-range
// values are ignored, so the worst case is that a tag is not preserved.
func parseExifTags(t []byte) exifTags {
	var tags exifTags

	if len(t) < tiffHeaderSize {
		return tags
	}

	var bo binary.ByteOrder
	switch string(t[:2]) {
	case "II":
		bo = binary.LittleEndian
	case "MM":
		bo = binary.BigEndian
	default:
		return tags
	}

	if bo.Uint16(t[2:]) != 42 {
		return tags
	}

	ifd := uint64(bo.Uint32(t[4:]))
	if ifd < tiffHeaderSize || ifd+2 > uint64(len(t)) {
		return tags
	}

	count := uint64(bo.Uint16(t[ifd:]))
	entries := t[ifd+2:]
	if count*ifdEntrySize > uint64(len(entries)) {
		count = uint64(len(entries)) / ifdEntrySize
	}

	for i := uint64(0); i < count; i++ {
		e := entries[i*ifdEntrySize : (i+1)*ifdEntrySize]
		tag, typ, n := bo.Uint16(e), bo.Uint16(e[2:]), bo.Uint32(e[4:])

		switch tag {
		case tagOrientation:
			setShort(&tags.orientation, bo, typ, n, e[8:], 1, 8)
		case tagResolutionUnit:
			setShort(&tags.resolutionUnit, bo, typ, n, e[8:], 1, 3)
		case tagYCbCrPositioning:
			setShort(&tags.ycbcrPositioning, bo, typ, n, e[8:], 1, 2)
		case tagXResolution:
			setRational(&tags.xResolution, bo, typ, n, e[8:], t)
		case tagYResolution:
			setRational(&tags.yResolution, bo, typ, n, e[8:], t)
		}
	}

	return tags
}

func setShort(dst *uint16, bo binary.ByteOrder, typ uint16, n uint32, value []byte, minValue, maxValue uint16) {
	if *dst != 0 || typ != typeShort || n != 1 {
		return
	}

	if v := bo.Uint16(value); v >= minValue && v <= maxValue {
		*dst = v
	}
}

func setRational(dst *rational, bo binary.ByteOrder, typ uint16, n uint32, value []byte, t []byte) {
	if dst.den != 0 || typ != typeRational || n != 1 {
		return
	}

	off := uint64(bo.Uint32(value))
	if off < tiffHeaderSize || off+8 > uint64(len(t)) {
		return
	}

	r := rational{num: bo.Uint32(t[off:]), den: bo.Uint32(t[off+4:])}
	if r.num != 0 && r.den != 0 {
		*dst = r
	}
}

// encode returns an APP1 Exif payload holding the preserved tags, or nil if
// there are none. The output is always big-endian.
func (tags exifTags) encode() []byte {
	type entry struct {
		tag   uint16
		short uint16
		rat   rational
	}

	// Entries must be sorted by tag.
	var entries []entry
	if tags.orientation != 0 {
		entries = append(entries, entry{tag: tagOrientation, short: tags.orientation})
	}
	if tags.xResolution.den != 0 {
		entries = append(entries, entry{tag: tagXResolution, rat: tags.xResolution})
	}
	if tags.yResolution.den != 0 {
		entries = append(entries, entry{tag: tagYResolution, rat: tags.yResolution})
	}
	if tags.resolutionUnit != 0 {
		entries = append(entries, entry{tag: tagResolutionUnit, short: tags.resolutionUnit})
	}
	if tags.ycbcrPositioning != 0 {
		entries = append(entries, entry{tag: tagYCbCrPositioning, short: tags.ycbcrPositioning})
	}

	if len(entries) == 0 {
		return nil
	}

	bo := binary.BigEndian
	out := append([]byte{}, exifHeader...)
	out = append(out, 'M', 'M', 0, 42)
	out = bo.AppendUint32(out, tiffHeaderSize)
	out = bo.AppendUint16(out, uint16(len(entries))) // #nosec G115 -- at most 5 entries

	// Rational values go after the entries and the 4-byte next-IFD offset.
	dataOffset := uint32(tiffHeaderSize + 2 + len(entries)*ifdEntrySize + 4) // #nosec G115 -- at most 5 entries
	var data []byte

	for _, e := range entries {
		out = bo.AppendUint16(out, e.tag)
		if e.rat.den != 0 {
			out = bo.AppendUint16(out, typeRational)
			out = bo.AppendUint32(out, 1)
			out = bo.AppendUint32(out, dataOffset)
			data = bo.AppendUint32(data, e.rat.num)
			data = bo.AppendUint32(data, e.rat.den)
			dataOffset += 8
		} else {
			out = bo.AppendUint16(out, typeShort)
			out = bo.AppendUint32(out, 1)
			out = bo.AppendUint16(out, e.short)
			out = append(out, 0, 0)
		}
	}

	out = bo.AppendUint32(out, 0)
	return append(out, data...)
}
