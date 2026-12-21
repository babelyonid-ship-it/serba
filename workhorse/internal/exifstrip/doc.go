// Package exifstrip removes metadata from uploaded JPEG and TIFF images
// without decoding the image data. The gitlab-exif-strip binary runs it in a
// child process.
//
// # The guarantee
//
// For any input that StripJPEG accepts, the output contains only:
//
//   - The segments a decoder needs to draw the image (see "JPEG layout").
//   - At most one Exif segment, written by us, holding only Orientation,
//     XResolution, YResolution, ResolutionUnit and YCbCrPositioning.
//   - At most one JFIF APP0 segment, always the same fixed 14 bytes.
//   - At most one Adobe APP14 segment, cut to its fixed 12 bytes.
//
// Decoders pick the color space from the JFIF and Adobe segments before the
// first scan: any JFIF segment, then the last Adobe one. We write the ones
// that matter just before the first scan, so the colors don't change.
//
// Nothing follows the end-of-image marker. The guarantee is about which
// segments are kept. Kept segments and scan data are copied byte for byte, so
// it removes the metadata that cameras and editors write, but it can't stop
// someone from hiding data inside a kept segment on purpose.
//
// For any input that StripTIFF accepts, the output is a TIFF in the input's
// byte order with only:
//
//   - One IFD for each page, with IFD0 right after the header. A later page
//     that is a thumbnail is dropped.
//   - In each IFD, the tags listed in tiffTags in tiff.go: the ones decoders
//     need to draw the image, plus resolution and orientation.
//   - After each IFD, the values of its tags, then its strips or tiles of
//     image data.
//
// Every other byte in the output is a zero that aligns a value or an IFD. As
// with JPEG, tag values and image data are copied byte for byte. A strip that
// holds more than pixels, such as a whole JPEG file with its own Exif
// segment, keeps it.
//
// requireStrippedJPEG and requireStrippedTIFF in contract_test.go check this
// with their own parsers, and the fuzz tests run them on every input. To
// review a change here, check that the guarantee above still holds and that
// the test still enforces it. You don't need to follow every parsing step.
//
// # JPEG layout
//
// A JPEG file is a list of segments. Each segment starts with a 2-byte marker:
// 0xFF, then a byte that says what the segment is. Most markers are followed
// by a 2-byte big-endian length, which counts itself, and then the payload:
//
//	FF D8                              SOI   start of image, no length
//	FF E0 <len> "JFIF\0..."            APP0  JFIF header: replaced by a fixed one
//	FF E1 <len> "Exif\0\0" <TIFF data> APP1  Exif metadata: dropped, 5 tags rewritten
//	FF E1 <len> "http://ns.adobe..."   APP1  XMP metadata: dropped
//	FF E2 <len> "ICC_PROFILE..."       APP2  color profile: dropped
//	FF EE <len> "Adobe..."             APP14 Adobe color transform: last one kept, cut to 12 bytes
//	FF FE <len> <text>                 COM   comment: dropped
//	FF DB <len> ...                    DQT   quantization tables: kept
//	FF C0 <len> ...                    SOF0  frame size and components: kept
//	FF C4 <len> ...                    DHT   Huffman tables: kept
//	FF DA <len> ... <scan data>        SOS   start of scan, then the pixels: kept
//	FF D9                              EOI   end of image, no length
//
// Every marker and what we do with it is listed in markerTable in markers.go.
// Anything that is not needed to decode the image is dropped, including the
// APPn and COM segments where cameras and editors put metadata.
//
// Scan data, the compressed pixels after SOS, has no length. It runs until
// the next marker. Inside it, 0xFF 0x00 means a literal 0xFF byte and
// 0xFF 0xD0 to 0xFF 0xD7 are restart markers that belong to the scan. Any
// other 0xFF byte pair ends the scan. Progressive JPEGs have several scans,
// with more segments between them.
//
// # Exif layout
//
// The Exif payload is a small TIFF file. It starts with "II" (little-endian)
// or "MM" (big-endian), the number 42, and the offset of the first image file
// directory (IFD0). An IFD is a 2-byte entry count, then 12-byte entries of
// tag, type, count and value. Values that don't fit in 4 bytes, such as the
// two-number resolution values, are stored elsewhere and the entry holds
// their offset. We read IFD0 only, never follow other offsets except for the
// two resolution values, and write a new big-endian Exif with just our 5 tags.
//
// # TIFF layout
//
// A TIFF file is an 8-byte header, then IFDs laid out as in the Exif payload
// above. Each IFD is one page. Its StripOffsets and StripByteCounts tags, or
// TileOffsets and TileByteCounts, say where the image data is. Metadata lives
// in other IFD0 tags, such as Artist and Make, and in blocks that IFD0 tags
// point to, such as the Exif and GPS IFDs, SubIFDs with thumbnails, and XMP.
//
// We write IFD0 at offset 8 with only the kept tags, sorted by tag, then
// their values, then the image data in order. Each later page follows in the
// same way. The data is copied byte for byte, so the output keeps the input's
// byte order. Offsets are rewritten.
//
// Every page must strip, or the whole file is rejected, so no page is lost
// without an error. The exception is a thumbnail after the first page: a
// page flagged as a reduced-resolution copy, or one with old-style JPEG
// compression, which is how Exif stores a thumbnail in IFD1.
//
// # Out of scope
//
// Each of these would add format knowledge someone has to keep up, so they
// are left out on purpose: keeping ICC color profiles, keeping any other Exif
// tag, JPEG-LS and other JPEG extensions that browsers can't display, Exif
// segments that appear after the first image segment, BigTIFF, and TIFF
// old-style JPEG compression.
//
// A TIFF with old-style JPEG compression is rejected, because its image data
// is found through tags we would drop. So is a strip or tile with a zero byte
// count: decoders guess its size, so copying no bytes would drop its pixels.
//
// A file that uses a JPEG extension is rejected. Its JPG and JPGn segments
// are needed to decode it, so dropping them would store a broken image.
//
// # Specifications
//
//   - JPEG: ITU T.81, Annex B, https://www.w3.org/Graphics/JPEG/itu-t81.pdf
//   - JFIF: https://www.w3.org/Graphics/JPEG/jfif3.pdf
//   - Exif 2.3: https://www.cipa.jp/std/documents/e/DC-008-2012_E.pdf
//   - TIFF 6.0: https://www.itu.int/itudoc/itu-t/com16/tiff-fx/docs/tiff6.pdf
package exifstrip
