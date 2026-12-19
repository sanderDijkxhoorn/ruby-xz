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

### Changed
- RuboCop (with rubocop-minitest, -performance, -rake) added; codebase
  auto-corrected and lint-clean.
- Gemfile keeps dev tools; gemspec carries runtime + dev dependencies
  for standalone `gem install` consumers.
- `required_ruby_version` lowered to `>= 3.0` (the code runs on 3.x and 4.x).
- Added `test/test_hardening.rb` (bomb cap, leak regression, arg
  validation, file roundtrip) and `examples/basic_usage.rb`.
- Restored LICENSE/AUTHORS (required by the MIT license text).

## 1.0.3 and earlier

See HISTORY.rdoc in the upstream repository
(https://github.com/win93/ruby-xz/blob/stable/HISTORY.rdoc).