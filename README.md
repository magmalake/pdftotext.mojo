# pdftotext.mojo

[![Mojo Forge](https://img.shields.io/badge/Mojo_Forge-pdftotext-0ea5e9)](https://prefix.dev/channels/mojo-forge/packages/pdftotext) [![CI](https://github.com/magmalake/pdftotext.mojo/actions/workflows/ci.yml/badge.svg)](https://github.com/magmalake/pdftotext.mojo/actions/workflows/ci.yml)

Part of [**magmalake**](https://magmalake.org) — data lake building blocks in Mojo.

A **from-scratch PDF → text** extractor in Mojo. No C PDF engine, no Python — it
parses the PDF itself and decompresses `/FlateDecode` streams with
[deflate.mojo](https://github.com/magmalake/deflate.mojo). Built for headgate's
[document mode](https://github.com/millfolio/headgate/blob/main/DOCUMENT-MODE.md):
extract text from your files locally, so the bytes never leave the machine.

It only extracts text: it doesn't write or edit PDFs, or read images, forms or
metadata. It can't open encrypted PDFs or read scanned ones. Files from PDF 1.5 on
can keep their objects in compressed object streams, which it only partly works
around, so **text can be missing** from those. See [Status](#status).

## Pipeline

```
PDF bytes ─▶ find `stream … endstream` objects
          ─▶ inflate the `/FlateDecode` ones (deflate.mojo)
          ─▶ from content streams (those with `BT`): pull the shown strings
             — literal `(…)` + hex `<…>` — with line breaks on Td/TD/Tm/T*/'/"
          ─▶ text
```

## CLI

```sh
tools/pdftotext file.pdf                 # extract + print text
tools/pdftotext --info file.pdf          # object / page counts
tools/pdftotext a.pdf b.pdf              # multiple files (separated by headers)
tools/pdftotext --help
```

`tools/pdftotext` builds the binary on first use — no `pixi run` needed. Symlink it onto your PATH if you like:

```sh
ln -s "$PWD/tools/pdftotext" ~/.local/bin/pdftotext
```

Equivalents: `pixi run extract -- file.pdf`, and `pixi run test` (the gates).

```mojo
from pdftotext import read_file, extract_text
print(extract_text(read_file("doc.pdf")))
```

It is all Mojo: a compiled program needs no zlib and no environment variables.

## Install

From [Mojo Forge](https://forge.mojolang.org), in a pixi project:

```sh
pixi workspace channel add https://conda.modular.com/max https://forge.mojolang.org
pixi add "mojo==1.3.0" "https://forge.mojolang.org::pdftotext"
```

Keep the channel in the package name: conda-forge's `pdftotext` is a Python library.
An environment can hold only one of the two.

## Status

**Works** (`pixi run test` + verified on real PDFs, e.g. macOS `cupsfilter`
output):

- **Reliable content-stream selection** — an object map (scan `N G obj`, robust
  to a broken/absent xref) → page leaves (`/Type /Page` + `/Contents`) → resolve
  `/Contents` refs → decode + concatenate per page.
- **FlateDecode** streams inflated via [deflate.mojo](https://github.com/magmalake/deflate.mojo).
- **Text operators** — literal `(…)` + hex `<…>` strings, line breaks on Td/TD/Tm/T*/'/".
- **`/ToUnicode` CMaps** — per-font `bfchar`/`bfrange` maps applied (1- or 2-byte
  codes); base-14 WinAnsi fonts fall back to Latin-1.

**Not yet** (next):

1. **PDF 1.5+ compressed objects** — xref *streams* + `/ObjStm` (objects the
   `N G obj` scan can't see). A heuristic stream-scan fallback covers some of
   these meanwhile.
2. **Indirect `/Resources` / `/Font`** (v1 reads an inline `/Font << … >>`),
   `/Differences` encodings, CID/Type0 width handling.
3. **More filters** — LZW, ASCII85, ASCIIHex (v1 is FlateDecode + raw).
4. **Encrypted / scanned-image (OCR) PDFs** — out of scope.

Mojo 1.3.0, on macOS (Apple Silicon) and Linux (x86-64).
