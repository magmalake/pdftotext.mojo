"""The zlib wrapper (RFC 1950) that `/FlateDecode` puts around DEFLATE."""

from deflate import Inflater


def _adler32(data: List[UInt8]) -> UInt32:
    """RFC 1950's checksum of the decompressed bytes."""
    var a = UInt32(1)
    var b = UInt32(0)
    for i in range(len(data)):
        a = (a + UInt32(data[i])) % 65521
        b = (b + a) % 65521
    return (b << 16) | a


def zlib_inflate(data: List[UInt8]) raises -> List[UInt8]:
    """Decompress a zlib stream, or raw DEFLATE when there is no zlib header
    (some PDF writers leave it out).

    A stream that is cut short gives what could be decoded, as C zlib does.
    That is not only for broken files: the caller drops a line ending before
    `endstream`, and that byte can be the checksum's last one. Damaged data,
    or a complete checksum that doesn't match, raises. Bytes after the stream
    are ignored."""
    var start = 0
    if (
        len(data) >= 2
        and (data[0] & 0x0F) == 8
        and (Int(data[0]) * 256 + Int(data[1])) % 31 == 0
    ):
        if data[1] & 0x20:
            raise Error("zlib: preset dictionaries are not supported")
        start = 2
    var body = Span(data)[start:]
    var inf = Inflater(len(body) * 3 + 64)
    try:
        _ = inf.run(body, complete=True)
    except e:
        # `deflate` says "truncated" when the input ran out, and only then.
        if "truncated" not in String(e):
            raise e^
        return inf^.finish()
    var end = start + inf.input_used()
    var out = inf^.finish()
    if start == 2 and end + 4 <= len(data):
        var want = UInt32(0)
        for i in range(4):
            want = (want << 8) | UInt32(data[end + i])
        if _adler32(out) != want:
            raise Error("zlib: checksum mismatch")
    return out^
