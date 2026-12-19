# Changelog

## 1.0.5 (unreleased)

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
- Streamlined `README.md` and restored `LICENSE`/`AUTHORS` (required by
  the MIT license text).

### Removed
- Removed unused `XZ.deprecate` and `XZ.disable_deprecation_notices=`.
- Removed deprecated/legacy files from upstream baseline.

## 1.0.3 and earlier

See HISTORY.rdoc in the upstream repository
(https://github.com/win93/ruby-xz/blob/stable/HISTORY.rdoc).
