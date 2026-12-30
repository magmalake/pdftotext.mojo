"""PDF extraction gate: content-stream text ops + a FlateDecode round-trip
(deflate a content stream via deflate.mojo, assemble a minimal PDF, extract)."""

from pdftotext import extract_text, extract_content, read_file
from pdftotext import _collect_frags, _layout_frags, FontTable
from pdftotext._zlib import _adler32, zlib_inflate
from deflate import deflate


def _b(s: String) -> List[UInt8]:
    var out = List[UInt8]()
    var p = s.unsafe_ptr()
    for i in range(s.byte_length()):
        out.append(p[unsafe_offset=i])
    return out^


def _extend(mut a: List[UInt8], b: List[UInt8]):
    for i in range(len(b)):
        a.append(b[i])


def _zlib(data: List[UInt8]) raises -> List[UInt8]:
    """`data` as a zlib stream: header, raw DEFLATE, checksum."""
    var out: List[UInt8] = [0x78, 0x9C]
    _extend(out, deflate(Span(data)))
    var sum = _adler32(data)
    for shift in [24, 16, 8, 0]:
        out.append(UInt8((sum >> UInt32(shift)) & 0xFF))
    return out^


def _fails(data: List[UInt8]) -> Bool:
    try:
        _ = zlib_inflate(data)
        return False
    except:
        return True


def _flate_pdf(stream: List[UInt8]) -> List[UInt8]:
    var pdf = _b("%PDF-1.4\n1 0 obj << /Filter /FlateDecode >>\nstream\n")
    _extend(pdf, stream)
    _extend(pdf, _b("\nendstream\nendobj\n"))
    return pdf^


def main() raises:
    # 1. Content-stream text operators (uncompressed path): literal strings +
    #    newline on positioning ops.
    var c1 = _b(
        "BT /F1 12 Tf 72 700 Td (Hello, PDF!) Tj 0 -14 Td (Second line) Tj ET"
    )
    var t1 = extract_content(c1)
    if (not t1.find("Hello, PDF!")) or (not t1.find("Second line")):
        raise Error("content extraction failed: [" + t1 + "]")

    # 1b. Glyph-by-glyph positioning must NOT explode into one char per line.
    #     A line laid out as per-glyph `(c) Tj <step> 0 Td` (a kerning/justify
    #     engine, e.g. some bank statements) stays one line; the wide gap with no
    #     glyph becomes a single space; the real vertical move starts a new line;
    #     a TJ array with a large kern opens a word space ("Total due").
    var c1b = _b(
        "BT /F1 12 Tf 72 700 Td (o) Tj 7 0 Td (o) Tj 7 0 Td (n) Tj 7 0 Td "
        "12 0 Td (a) Tj 7 0 Td (s) Tj 7 0 Td 12 0 Td (y) Tj 7 0 Td (o) Tj "
        "7 0 Td (u) Tj 7 0 Td -200 -16 Td "
        "[(T) -40 (o) -20 (t) -15 (a) -10 (l) 250 (d) -20 (u) -15 (e)] TJ ET"
    )
    var t1b = extract_content(c1b)
    if (not t1b.find("oon as you")):
        raise Error("per-glyph line collapsed/garbled: [" + t1b + "]")
    if (not t1b.find("Total due")):
        raise Error("TJ word gap not honored: [" + t1b + "]")
    # the per-glyph line must be a SINGLE line (one newline, before "Total")
    if Bool(t1b.find("o\no")):
        raise Error("char-per-line regression: [" + t1b + "]")

    # 2. Full path through deflate.mojo: a /FlateDecode stream is inflated, then
    #    text extracted.
    var content = _b("BT /F1 12 Tf 72 700 Td (Flate works!) Tj ET")
    var comp = _zlib(content)
    var t2 = extract_text(_flate_pdf(comp))
    if not t2.find("Flate works!"):
        raise Error("FlateDecode extraction failed: [" + t2 + "]")

    # 2b. The zlib wrapper. "Wikipedia" sums to 0x11E60398 (the worked example in
    #     Wikipedia's Adler-32 article). Raw DEFLATE is accepted. A stream that is
    #     cut short gives the text so far, and all of it when only the checksum
    #     is cut. A damaged stream is an error, and yields no text.
    if _adler32(_b("Wikipedia")) != 0x11E60398:
        raise Error("adler32 is wrong")
    if zlib_inflate(comp) != content or zlib_inflate(deflate(Span(content))) != content:
        raise Error("zlib round trip failed")
    var before = 0
    for keep in range(len(comp)):
        var cut = List[UInt8]()
        for i in range(keep):
            cut.append(comp[i])
        var part = zlib_inflate(cut)
        if len(part) < before or (keep >= len(comp) - 4 and part != content):
            raise Error("stream cut at " + String(keep) + " lost text")
        for i in range(len(part)):
            if part[i] != content[i]:
                raise Error("stream cut at " + String(keep) + " is garbled")
        before = len(part)
    var bad = comp.copy()
    bad[len(bad) - 1] ^= 1
    if not _fails(bad):
        raise Error("bad checksum accepted")
    var t2b = extract_text(_flate_pdf(bad))
    if t2b.find("Flate"):
        raise Error("text extracted from a damaged stream: [" + t2b + "]")

    # 2c. A checksum whose last byte is a newline: it looks like the line ending
    #     before `endstream`, and is dropped with it.
    var pad = _b("BT /F1 12 Tf 72 700 Td (Newline sum) Tj ET")
    while (_adler32(pad) & 0xFF) != 10:
        pad.append(32)
    var t2c = extract_text(_flate_pdf(_zlib(pad)))
    if not t2c.find("Newline sum"):
        raise Error("stream with a newline checksum byte dropped: [" + t2c + "]")

    # 3. Real-PDF fixture: full path through the object map + page tree (xref,
    #    catalog/pages/page, FlateDecode content, base-14 Helvetica/WinAnsi).
    var t3 = extract_text(read_file("tests/fixtures/hello.pdf"))
    if (
        (not t3.find("Hello, headgate!"))
        or (not t3.find("PDF parsing in pure Mojo."))
    ):
        raise Error("hello.pdf extraction failed: [" + t3 + "]")

    # 4. /ToUnicode: the content shows hex codes <0102030304>; only the font's
    #    CMap turns them into "Hello".
    var t4 = extract_text(read_file("tests/fixtures/cmap.pdf"))
    if (not t4.find("Hello")):
        raise Error("cmap.pdf /ToUnicode extraction failed: [" + t4 + "]")

    # 5. LAYOUT-PRESERVING extraction: a 2-row × 3-column table drawn with each
    #    cell ABSOLUTELY positioned (Tm), and — critically — the amount column
    #    drawn FIRST (out of visual order) to prove rows are regrouped by y, not by
    #    draw order. Each row must come back on ONE line, columns left-to-right,
    #    top row (higher y) first, with the date adjacent to its own description.
    var lay = _b(
        "BT /F1 8 Tf "
        "1 0 0 1 400 700 Tm (4.50) Tj "  # amount col drawn first (row 1)
        "1 0 0 1 360 688 Tm (89.99) Tj "  # amount col drawn first (row 2)
        "1 0 0 1 72 700 Tm (4/20) Tj "  # date col (row 1)
        "1 0 0 1 150 700 Tm (Coffee Shop) Tj "
        "1 0 0 1 72 688 Tm (4/21) Tj "  # date col (row 2)
        "1 0 0 1 150 688 Tm (Hardware Store) Tj ET"
    )
    var tl = _layout_frags(_collect_frags(lay, FontTable()))
    var lines = tl.split("\n")
    var row1 = String("")
    var row2 = String("")
    for li in range(len(lines)):
        var s = String(lines[li])
        if Bool(s.find("4/20")):
            row1 = s
        elif Bool(s.find("4/21")):
            row2 = s
    # row 1: date, description, amount all on ONE line, in column order.
    if (
        (not row1.find("4/20"))
        or (not row1.find("Coffee Shop"))
        or (not row1.find("4.50"))
    ):
        raise Error("layout row 1 not regrouped onto one line: [" + row1 + "]")
    if not (row1.find("4/20").value() < row1.find("Coffee Shop").value() < row1.find("4.50").value()):
        raise Error("layout row 1 columns out of x-order: [" + row1 + "]")
    if (
        (not row2.find("4/21"))
        or (not row2.find("Hardware Store"))
        or (not row2.find("89.99"))
    ):
        raise Error("layout row 2 not regrouped onto one line: [" + row2 + "]")
    # top row (y=700) must precede the lower row (y=688) despite draw order.
    if tl.find("4/20").value() > tl.find("4/21").value():
        raise Error("layout rows not top-to-bottom: [" + tl + "]")
    # column gap → multiple spaces between description and amount (alignment).
    if (not row1.find("Shop  ")):
        raise Error("layout did not pad the column gap: [" + row1 + "]")

    print("pdf extraction OK")
    print("  text ops  -> Hello, PDF! / Second line")
    print("  per-glyph -> 'oon as you' / 'Total due' (no char-per-line)")
    print("  flate     -> ", t2)
    print("  hello.pdf -> both lines via page tree")
    print("  cmap.pdf  -> 'Hello' via /ToUnicode")
