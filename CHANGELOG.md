# Changelog

## 1.0.7 (2026-12-31)

### Fixed
- Fixed `XZ::StreamReader#eof` alias (previously inherited `XZ::Stream#eof`
  and raised `IOError` instead of calling `StreamReader#eof?`).

### Changed
- Added full API, delegation, decoder-flag, multibyte-encoding, and
  edge-case test suites (`test/test_stream_delegation.rb`,
  `test/test_stream_features.rb`, `test/test_flags_and_edge_cases.rb`).
- Expanded `benchmark/run.rb` and updated `benchmark/baseline.json` to
  cover all callable module, `StreamReader`, and `StreamWriter` methods.

## 1.0.6 (2026-12-31)

### Fixed
- **Binary encoding with `Encoding.default_internal` set (e.g., Rails):**
  When `Encoding.default_internal` was set (such as `Encoding::UTF_8` in
  Rails), `XZ.decompress`, `XZ.decompress_stream`, `XZ.decompress_file`,
  `XZ::StreamReader`, `XZ::StreamWriter`, and `StreamIO#set_encoding` fell
  back to `Encoding.default_internal` even when `external_encoding` was
  `Encoding::BINARY` (or `"BINARY"` / `"ASCII-8BIT"`), raising
  `Encoding::UndefinedConversionError` on bytes `>= 0x80`. Binary streams
  now match Ruby's `IO` encoding rules and skip `Encoding.default_internal`
  unless an `internal_encoding` is explicitly requested.
- Added support for `internal_encoding: '-'` and `"EXT:-"` in
  `set_encoding` to explicitly disable `Encoding.default_internal`
  transcoding, and reset stale `@transcode_options` on `set_encoding`.
- Added regression test suite in `test/test_encoding_defaults.rb`.

## 1.0.5 (2026-12-31)

### Security
- **Decompression-bomb DoS fixed:** `decompress_stream`/`decompress`/
  `StreamReader` defaulted `memory_limit` to `UINT64_MAX` (unlimited).
  A ~300 KB crafted archive could expand to gigabytes and OOM the process.
  Default is now `XZ::DEFAULT_MEMORY_LIMIT` (256 MiB).
- **Native memory leaks fixed:** `lzma_end()`/`Fiddle.free` now run in
  `ensure` blocks, so corrupt archives or raising user blocks no longer
  leak liblzma state. Previously confirmed leaking ~2 MB per failed
  decompression and ~1 MB per abandoned stream.
- **File-descriptor leaks fixed:** `StreamReader.open`/`StreamWriter.open`
  now close the underlying file (and clean up) when construction raises.
- **Optional `max_output:` guard added:** `decompress_stream`/`decompress`/
  `decompress_file`/`StreamReader` now accept `max_output:` (bytes) and
  raise `XZ::LZMAError` if decompressed output exceeds the limit.
- **Truncated-archive integrity check bypass fixed:** streaming decode
  loops now run to `LZMA_STREAM_END`, rejecting truncated and empty
  archives instead of returning unverified partial output.
- **Use-after-free & native-resource safety fixed:** guarded
  `StreamWriter#finish` (idempotent + `ensure` cleanup), `StreamReader#read`/
  `eof?` after `finish`, partial `malloc` failures, and added an
  `ObjectSpace.define_finalizer` fallback for abandoned `Stream` instances.
- **Invalid-UTF-8 O(n²) CPU DoS fixed:** `StreamReader#getc` now decodes
  UTF-8 lead bytes in O(1) (consuming a single byte on invalid sequences)
  and bounds multibyte probes to 4 bytes.
- **Atomic `compress_file`:** `XZ.compress_file` now writes via a sibling
  temp file and renames atomically, preserving existing output on failure.
- **Strict argument & error validation:** enforced `Integer` checks for
  `level`, `memory_limit`, and `max_output`; `LZMAError.raise_if_necessary`
  now raises on unrecognized liblzma error codes.

### Fixed
- `TypeError: no implicit conversion of Hash into String` in
  `StreamReader` encoding transcoding on Ruby >= 3.x (`set_encoding`
  now extracts the trailing options Hash correctly instead of splatting
  a Hash into `String#encode`).
- Ruby 4.0 compatibility: `fiddle` declared as an explicit dependency
  (no longer a default gem); frozen-string-literal warnings fixed
  (`String.new` instead of mutable `""` literals).
- Fixed `changelog_uri` in `ruby-xz.gemspec` (pointed to `HISTORY.md`
  instead of `CHANGELOG.md`) and updated `decompress_stream` docs for
  `DEFAULT_MEMORY_LIMIT`.
- `decompress_file` now writes to a sibling temp file and atomically
  renames it into place, preventing truncation/data loss of `out_file` on
  decompression failure.
- Converted `StreamReader#read_partial` from unbounded recursion to a
  loop.
- Guarded `Coder.lzma_code` against non-standard IOs returning `""`
  instead of `nil` at EOF.
- Replaced shell-interpolated `tar` calls in `test/test_tarball.rb` with
  array-form `system`.
- Fixed `XZ.compress('')` to emit a valid empty XZ stream (verified by
  `xzcat`) instead of an empty 0-byte string.
- Fixed `Stream#lzma_code` frozen-string `FrozenError`, `StreamReader#eof?`
  when only the XZ footer remains unread, `StreamReader#read(0, outbuf)`,
  `StreamReader#ungetbyte`/`ungetc` binary compatibility and `@pos`
  tracking, `StreamWriter#write` transcoded `@pos`, multi-character
  separators and `@transcode_options` in `StreamIO#gets`/`getc`, and
  `StreamOutput#putc` semantics.
- Performance optimizations: raised `CHUNK_SIZE` to 64 KiB, replaced
  `StreamReader` front-`slice!` with an offset-indexed buffer and C-level
  `String#index` line scanning, buffered `StreamWriter` writes, added
  compaction-safe direct `Fiddle::Pointer[str]` input and reusable IO read
  buffers, removed redundant `chunk.dup`, and simplified `LZMA_STREAM_INIT`
  to a single zero-copy.
- Added standalone benchmark suite (`benchmark/run.rb`, `rake bench`, and
  `benchmark/baseline.json`) and expanded security/edge-case tests in
  `test/test_security_and_edges.rb`.
- Enabled Ruby warnings (`-w`) in `rake test` and isolated
  `test/test_stream_writer.rb` into a temporary directory.

### Changed
- `required_ruby_version` set to `>= 4.0`.
- Refactored streaming internals into `XZ::Coder`, `XZ::StreamIO`,
  `XZ::StreamOutput`, and `XZ::FiddleHelper`.
- RuboCop (with `rubocop-minitest`, `rubocop-performance`, `rubocop-rake`)
  added; codebase auto-corrected and lint-clean.
- Gemspec declares runtime dependencies (`fiddle`); `Gemfile` manages
  development dependencies.
- Added `test/test_hardening.rb` (bomb cap, leak regression, arg
  validation, file roundtrip, default memory limit, gemspec checks) and
  `examples/basic_usage.rb`.
- Streamlined `README.md` and updated `LICENSE`.
- Added GitHub Actions CI workflow (`.github/workflows/ci.yml`) running
  RuboCop and the test suite on Ruby 4.0.

### Removed
- Removed unused `XZ.deprecate` and `XZ.disable_deprecation_notices=`.
- Removed deprecated/legacy files from upstream baseline.

## 1.0.3 and earlier

See HISTORY.rdoc in the upstream repository
(https://github.com/win93/ruby-xz/blob/stable/HISTORY.rdoc).
