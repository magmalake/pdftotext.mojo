# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - Unreleased

The first version on [Mojo Forge](https://forge.mojolang.org).

### Changed

- **Breaking:** the Mojo module is `pdftotext`, no longer `pdf`: use
  `from pdftotext import extract_text`.
- Moved from the millfolio organization to [magmalake](https://magmalake.org).
- Builds with Mojo 1.3.0; earlier compilers can't load the package.
- Decompresses with [deflate.mojo](https://github.com/magmalake/deflate.mojo), in
  pure Mojo, instead of a C shim over zlib. Programs no longer load
  `libzlibmojo.so`, so they run without `CONDA_PREFIX`.
- No longer lists linux-aarch64, which deflate.mojo doesn't.
