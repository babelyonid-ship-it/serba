package exifstrip

import (
	"bufio"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"math"
	"slices"
)

const (
	tiffTypeByte      = 1
	tiffTypeShort     = 3
	tiffTypeLong      = 4
	tiffTypeRational  = 5
	tiffTypeUndefined = 7

	tagNewSubfileType  = 254
	tagCompression     = 259
	tagStripOffsets    = 273
	tagStripByteCounts = 279
	tagTileOffsets     = 324
	tagTileByteCounts  = 325

	compressionOldJPEG = 6

	// subfileReducedResolution is the NewSubfileType bit for a smaller copy
	// of another page, such as a thumbnail.
	subfileReducedResolution = 1

	// maxTIFFPages caps the number of IFDs read, and maxTIFFEntries caps their
	// entries. IFDs may overlap, so a small file could otherwise make us read
	// billions of entries.
	maxTIFFPages   = 1 << 12
	maxTIFFEntries = 1 << 20
	// maxTIFFBlocks caps the number of strips or tiles in all pages, so a
	// crafted count can't make us allocate a lot of memory.
	maxTIFFBlocks = 1 << 20
	// maxTIFFValueSize caps any other value. The largest real one is a 16-bit
	// ColorMap at 384 KiB.
	maxTIFFValueSize = 1 << 20
	// maxTIFFValueTotal caps the values of all pages, which are held in memory.
	maxTIFFValueTotal = 64 << 20
)

// ErrNotTIFF is returned when the input does not start with a TIFF header.
var ErrNotTIFF = errors.New("not a TIFF file")

type tiffValueKind int

const (
	tiffInteger tiffValueKind = iota
	tiffRational
	tiffBytes
)

// tiffTags are the tags kept in each page of the output: the ones decoders
// need to draw the image, plus resolution and orientation. Every other tag is
// dropped.
var tiffTags = map[uint16]struct {
	name string
	kind tiffValueKind
}{
	254: {"NewSubfileType", tiffInteger},
	256: {"ImageWidth", tiffInteger},
	257: {"ImageLength", tiffInteger},
	258: {"BitsPerSample", tiffInteger},
	259: {"Compression", tiffInteger},
	262: {"PhotometricInterpretation", tiffInteger},
	266: {"FillOrder", tiffInteger},
	273: {"StripOffsets", tiffInteger},
	274: {"Orientation", tiffInteger},
	277: {"SamplesPerPixel", tiffInteger},
	278: {"RowsPerStrip", tiffInteger},
	279: {"StripByteCounts", tiffInteger},
	282: {"XResolution", tiffRational},
	283: {"YResolution", tiffRational},
	284: {"PlanarConfiguration", tiffInteger},
	292: {"T4Options", tiffInteger},
	293: {"T6Options", tiffInteger},
	296: {"ResolutionUnit", tiffInteger},
	317: {"Predictor", tiffInteger},
	320: {"ColorMap", tiffInteger},
	322: {"TileWidth", tiffInteger},
	323: {"TileLength", tiffInteger},
	324: {"TileOffsets", tiffInteger},
	325: {"TileByteCounts", tiffInteger},
	338: {"ExtraSamples", tiffInteger},
	339: {"SampleFormat", tiffInteger},
	347: {"JPEGTables", tiffBytes},
	529: {"YCbCrCoefficients", tiffRational},
	530: {"YCbCrSubSampling", tiffInteger},
	531: {"YCbCrPositioning", tiffInteger},
	532: {"ReferenceBlackWhite", tiffRational},
}

var tiffTypeSizes = map[uint16]uint64{
	tiffTypeByte:      1,
	tiffTypeShort:     2,
	tiffTypeLong:      4,
	tiffTypeRational:  8,
	tiffTypeUndefined: 1,
}

func tiffTypeAllowed(kind tiffValueKind, typ uint16) bool {
	switch kind {
	case tiffInteger:
		return typ == tiffTypeByte || typ == tiffTypeShort || typ == tiffTypeLong
	case tiffRational:
		return typ == tiffTypeRational
	default:
		return typ == tiffTypeByte || typ == tiffTypeUndefined
	}
}

type tiffEntry struct {
	tag    uint16
	typ    uint16
	count  uint32
	value  []byte // in the file's byte order
	offset uint32 // where the value is written, if it doesn't fit in the entry
}

// tiffBlock is one strip or tile of image data.
type tiffBlock struct {
	offset, size uint32
}

type byteOrder interface {
	binary.ByteOrder
	binary.AppendByteOrder
}

// tiffPage is one IFD and its image data.
type tiffPage struct {
	entries []tiffEntry // sorted by tag
	blocks  []tiffBlock
	// blocksTag is StripOffsets or TileOffsets, whichever holds the blocks.
	blocksTag uint16
	// offset is where the IFD is written.
	offset uint32
}

type tiffFile struct {
	bo    byteOrder
	order []byte
	pages []*tiffPage

	// Totals for all pages, checked against the caps above.
	entryCount, valueSize, blockCount, blockSize uint64

	copyBuf []byte
}

// StripTIFF copies the pages of a TIFF file from r to w with their metadata
// removed. See the package documentation for what the output contains. The
// image data is copied unchanged.
func StripTIFF(r io.ReaderAt, size int64, w io.Writer) error {
	f, err := readTIFF(r, size)
	if err != nil {
		return err
	}

	bw := bufio.NewWriter(w)
	if err := f.write(bw, r); err != nil {
		return err
	}
	return bw.Flush()
}

func readTIFF(r io.ReaderAt, size int64) (*tiffFile, error) {
	if size < tiffHeaderSize {
		return nil, ErrNotTIFF
	}

	var header [tiffHeaderSize]byte
	if _, err := r.ReadAt(header[:], 0); err != nil {
		return nil, fmt.Errorf("read TIFF header: %w", err)
	}

	f := &tiffFile{order: header[:2]}
	switch string(header[:2]) {
	case "II":
		f.bo = binary.LittleEndian
	case "MM":
		f.bo = binary.BigEndian
	default:
		return nil, ErrNotTIFF
	}

	switch f.bo.Uint16(header[2:]) {
	case 42:
	case 43:
		return nil, errors.New("BigTIFF is not supported")
	default:
		return nil, ErrNotTIFF
	}

	return f, f.readPages(r, uint64(size), uint64(f.bo.Uint32(header[4:])))
}

// readPages follows the chain of IFDs that starts at offset ifd. Each IFD is
// one page. A page that can't be stripped fails the whole file, so no page
// is lost without an error.
func (f *tiffFile) readPages(r io.ReaderAt, size, ifd uint64) error {
	seen := map[uint64]bool{}
	for ifd != 0 || len(seen) == 0 {
		if seen[ifd] {
			return errors.New("TIFF pages form a loop")
		}
		if len(seen) == maxTIFFPages {
			return errors.New("TIFF has too many pages")
		}
		seen[ifd] = true

		page, next, err := f.readIFD(r, size, ifd, len(seen)-1)
		if err != nil {
			return err
		}
		ifd = next

		if len(seen) > 1 && f.isThumbnail(page) {
			continue
		}
		if err := f.readBlocks(page, size); err != nil {
			return err
		}
		f.pages = append(f.pages, page)
	}

	return nil
}

// isThumbnail reports whether a page after the first is a smaller copy of
// another page. An Exif thumbnail has no flag, but uses old-style JPEG
// compression, which we can't keep.
func (f *tiffFile) isThumbnail(p *tiffPage) bool {
	if t := p.find(tagNewSubfileType); t != nil {
		if v := f.integers(t); len(v) > 0 && v[0]&subfileReducedResolution != 0 {
			return true
		}
	}

	c := p.find(tagCompression)
	return c != nil && slices.Contains(f.integers(c), compressionOldJPEG)
}

// readIFD reads the kept entries of IFD number n, at offset ifd, and returns
// the offset of the next IFD.
func (f *tiffFile) readIFD(r io.ReaderAt, size, ifd uint64, n int) (*tiffPage, uint64, error) {
	if ifd < tiffHeaderSize || ifd+2 > size {
		return nil, 0, fmt.Errorf("TIFF IFD%d offset %d is outside the file", n, ifd)
	}

	var countBuf [2]byte
	if _, err := r.ReadAt(countBuf[:], int64(ifd)); err != nil { // #nosec G115 -- ifd < size
		return nil, 0, fmt.Errorf("read TIFF IFD%d: %w", n, err)
	}

	count := uint64(f.bo.Uint16(countBuf[:]))
	if count == 0 {
		return nil, 0, fmt.Errorf("TIFF IFD%d has no entries", n)
	}
	f.entryCount += count
	if f.entryCount > maxTIFFEntries {
		return nil, 0, errors.New("TIFF has too many IFD entries")
	}
	end := ifd + 2 + count*ifdEntrySize
	if end > size {
		return nil, 0, fmt.Errorf("TIFF IFD%d at offset %d runs past the end of the file", n, ifd)
	}

	// The entries are followed by the offset of the next IFD. As in libtiff,
	// a file that ends before it has no next IFD.
	raw := make([]byte, min(count*ifdEntrySize+4, size-ifd-2))
	if _, err := r.ReadAt(raw, int64(ifd+2)); err != nil { // #nosec G115 -- bounded by size
		return nil, 0, fmt.Errorf("read TIFF IFD%d: %w", n, err)
	}

	var next uint64
	if rest := raw[count*ifdEntrySize:]; len(rest) == 4 {
		next = uint64(f.bo.Uint32(rest))
	}

	page := &tiffPage{}
	for i := range count {
		e := raw[i*ifdEntrySize : (i+1)*ifdEntrySize]
		entry, keep, err := f.readEntry(r, size, e)
		if err != nil {
			return nil, 0, err
		}
		if !keep {
			continue
		}

		if page.find(entry.tag) != nil {
			return nil, 0, fmt.Errorf("duplicate TIFF tag %s", tiffTags[entry.tag].name)
		}
		page.entries = append(page.entries, entry)
	}

	slices.SortFunc(page.entries, func(a, b tiffEntry) int { return int(a.tag) - int(b.tag) })
	return page, next, nil
}

func (f *tiffFile) readEntry(r io.ReaderAt, size uint64, e []byte) (tiffEntry, bool, error) {
	entry := tiffEntry{
		tag:   f.bo.Uint16(e),
		typ:   f.bo.Uint16(e[2:]),
		count: f.bo.Uint32(e[4:]),
	}

	rule, ok := tiffTags[entry.tag]
	if !ok {
		return entry, false, nil
	}

	// Decoders need every kept tag except orientation and resolution, so a bad
	// value in any other tag fails instead of changing the image.
	fail := func(err error) (tiffEntry, bool, error) {
		switch entry.tag {
		case tagOrientation, tagXResolution, tagYResolution, tagResolutionUnit:
			return entry, false, nil
		}
		return entry, false, err
	}

	if !tiffTypeAllowed(rule.kind, entry.typ) {
		return fail(fmt.Errorf("TIFF tag %s has unsupported type %d", rule.name, entry.typ))
	}

	n := uint64(entry.count) * tiffTypeSizes[entry.typ]
	limit := uint64(maxTIFFValueSize)
	if isTIFFBlockTag(entry.tag) {
		limit = maxTIFFBlocks * tiffTypeSizes[entry.typ]
	}
	if n > limit {
		return fail(fmt.Errorf("TIFF tag %s has too many values", rule.name))
	}

	if n <= 4 {
		entry.value = slices.Clone(e[8 : 8+n])
		return entry, true, nil
	}

	offset := uint64(f.bo.Uint32(e[8:]))
	if offset+n > size {
		return fail(fmt.Errorf("TIFF tag %s value at offset %d is outside the file", rule.name, offset))
	}

	// Values may overlap, so cap the total to keep the output and the memory
	// used in proportion to the input.
	f.valueSize += n
	if f.valueSize > min(size, maxTIFFValueTotal) {
		return entry, false, errors.New("TIFF tag values are larger than the file")
	}

	entry.value = make([]byte, n)
	if _, err := r.ReadAt(entry.value, int64(offset)); err != nil { // #nosec G115 -- offset < size
		return fail(fmt.Errorf("read TIFF tag %s: %w", rule.name, err))
	}
	return entry, true, nil
}

func isTIFFBlockTag(tag uint16) bool {
	switch tag {
	case tagStripOffsets, tagStripByteCounts, tagTileOffsets, tagTileByteCounts:
		return true
	}
	return false
}

// readBlocks finds the strips or tiles that hold the page's image data.
func (f *tiffFile) readBlocks(p *tiffPage, size uint64) error {
	if c := p.find(tagCompression); c != nil && slices.Contains(f.integers(c), compressionOldJPEG) {
		return errors.New("TIFF old-style JPEG compression is not supported")
	}

	strips, tiles := p.find(tagStripOffsets), p.find(tagTileOffsets)
	var counts *tiffEntry
	switch {
	case strips != nil && tiles != nil:
		return errors.New("TIFF has both strips and tiles")
	case strips != nil:
		p.blocksTag, counts = tagStripOffsets, p.find(tagStripByteCounts)
	case tiles != nil:
		p.blocksTag, counts = tagTileOffsets, p.find(tagTileByteCounts)
	default:
		return errors.New("TIFF has no image data")
	}

	name := tiffTags[p.blocksTag].name
	if counts == nil {
		return fmt.Errorf("TIFF has %s but no byte counts", name)
	}

	offsets, sizes := f.integers(p.find(p.blocksTag)), f.integers(counts)
	if len(offsets) == 0 {
		return errors.New("TIFF has no image data")
	}
	if len(offsets) != len(sizes) {
		return fmt.Errorf("TIFF has %d %s but %d byte counts", len(offsets), name, len(sizes))
	}

	f.blockCount += uint64(len(offsets))
	if f.blockCount > maxTIFFBlocks {
		return errors.New("TIFF has too many strips or tiles")
	}

	p.blocks = make([]tiffBlock, len(offsets))
	for i := range offsets {
		off, n := uint64(offsets[i]), uint64(sizes[i])
		if off+n > size {
			return fmt.Errorf("TIFF %s entry %d at offset %d is outside the file", name, i, off)
		}
		// Decoders guess the size of a block stored with a zero byte count, so
		// copying no bytes would drop its pixels.
		if n == 0 {
			return fmt.Errorf("TIFF %s entry %d has a zero byte count", name, i)
		}

		// Blocks may overlap, so cap the total to keep the output no larger
		// than the input.
		f.blockSize += n
		if f.blockSize > size {
			return errors.New("TIFF image data is larger than the file")
		}

		p.blocks[i] = tiffBlock{offset: offsets[i], size: sizes[i]}
	}

	return nil
}

func (p *tiffPage) find(tag uint16) *tiffEntry {
	for i := range p.entries {
		if p.entries[i].tag == tag {
			return &p.entries[i]
		}
	}
	return nil
}

func (f *tiffFile) integers(e *tiffEntry) []uint32 {
	out := make([]uint32, e.count)
	for i := range out {
		switch e.typ {
		case tiffTypeByte:
			out[i] = uint32(e.value[i])
		case tiffTypeShort:
			out[i] = uint32(f.bo.Uint16(e.value[2*i:]))
		default:
			out[i] = f.bo.Uint32(e.value[4*i:])
		}
	}
	return out
}

// write writes the header, then each page: its IFD, the values that don't fit
// in their entries, in tag order, and its image data blocks in order.
func (f *tiffFile) write(w io.Writer, r io.ReaderAt) error {
	pos := uint64(tiffHeaderSize)
	for _, p := range f.pages {
		pos = f.layout(p, pos+pos%2) // an IFD starts on a word boundary
	}

	if pos > math.MaxUint32 {
		return errors.New("TIFF output would be larger than 4 GiB")
	}

	f.copyBuf = make([]byte, 32<<10)

	out := slices.Clone(f.order)
	out = f.bo.AppendUint16(out, 42)
	out = f.bo.AppendUint32(out, tiffHeaderSize)
	if _, err := w.Write(out); err != nil {
		return err
	}

	pos = tiffHeaderSize
	for i, p := range f.pages {
		var next uint32
		if i+1 < len(f.pages) {
			next = f.pages[i+1].offset
		}

		var err error
		if pos, err = f.writePage(w, r, p, pos, next); err != nil {
			return err
		}
	}

	return nil
}

// layout sets where the page's IFD, values and blocks are written, starting
// at offset pos, and returns the offset that follows them.
func (f *tiffFile) layout(p *tiffPage, pos uint64) uint64 {
	// The block offsets change, so they are rewritten as LONG values.
	blocksEntry := p.find(p.blocksTag)
	blocksEntry.typ = tiffTypeLong
	blocksEntry.value = make([]byte, 4*len(p.blocks))

	p.offset = uint32(pos) // #nosec G115 -- checked in write
	pos += uint64(2 + len(p.entries)*ifdEntrySize + 4)
	for i := range p.entries {
		e := &p.entries[i]
		if len(e.value) > 4 {
			pos += pos % 2         // values start on a word boundary
			e.offset = uint32(pos) // #nosec G115 -- checked in write
			pos += uint64(len(e.value))
		}
	}

	for i, b := range p.blocks {
		f.bo.PutUint32(blocksEntry.value[4*i:], uint32(pos)) // #nosec G115 -- checked in write
		pos += uint64(b.size)
	}

	return pos
}

// writePage writes a page whose IFD links to the one at offset next. pos is
// the number of bytes written so far. It returns the new number.
func (f *tiffFile) writePage(w io.Writer, r io.ReaderAt, p *tiffPage, pos uint64, next uint32) (uint64, error) {
	var out []byte
	padTo := func(offset uint32) {
		out = append(out, make([]byte, uint64(offset)-pos-uint64(len(out)))...)
	}

	padTo(p.offset)
	out = f.bo.AppendUint16(out, uint16(len(p.entries))) // #nosec G115 -- at most len(tiffTags)
	for _, e := range p.entries {
		out = f.bo.AppendUint16(out, e.tag)
		out = f.bo.AppendUint16(out, e.typ)
		out = f.bo.AppendUint32(out, e.count)
		if len(e.value) > 4 {
			out = f.bo.AppendUint32(out, e.offset)
		} else {
			var inline [4]byte
			copy(inline[:], e.value)
			out = append(out, inline[:]...)
		}
	}
	out = f.bo.AppendUint32(out, next)

	for _, e := range p.entries {
		if len(e.value) > 4 {
			padTo(e.offset)
			out = append(out, e.value...)
		}
	}

	if _, err := w.Write(out); err != nil {
		return 0, err
	}
	pos += uint64(len(out))

	// Hide the writer's ReadFrom, which writes each block on its own. A file
	// may hold a million small blocks, so they go through one buffer instead.
	buffered := struct{ io.Writer }{w}
	for i, b := range p.blocks {
		n, err := io.CopyBuffer(buffered, io.NewSectionReader(r, int64(b.offset), int64(b.size)), f.copyBuf)
		if err != nil {
			return 0, fmt.Errorf("copy TIFF block %d: %w", i, err)
		}
		if n != int64(b.size) {
			return 0, fmt.Errorf("copy TIFF block %d: %w", i, io.ErrUnexpectedEOF)
		}
		pos += uint64(b.size)
	}

	return pos, nil
}
