# ruby-xz

Ruby bindings for the [liblzma](http://tukaani.org/xz/) library, using
[fiddle](https://docs.ruby-lang.org/en/master/Fiddle.html) — no compilation
needed.

## Installation

```ruby
# Gemfile
gem 'ruby-xz', git: 'https://github.com/sanderDijkxhoorn/ruby-xz.git'
```

Or build and install the gem locally:

```bash
gem build ruby-xz.gemspec
gem install ruby-xz-*.gem
```

Requires Ruby >= 4.0 and liblzma (`liblzma.so.5` / `liblzma.dylib`).
The `fiddle` gem is pulled in automatically (no longer a default gem in
Ruby 4.0+).

## Usage

```ruby
require 'xz'

# Compress / decompress strings
comp = XZ.compress('My data')
data = XZ.decompress(comp)

# Compress / decompress files (streaming, safe for large files)
XZ.compress_file('myfile.txt', 'myfile.txt.xz')
XZ.decompress_file('myfile.txt.xz', 'myfile.txt')

# Stream form (memory-friendly)
XZ.compress_stream(io) { |chunk| out.write(chunk) }
XZ.decompress_stream(io) { |chunk| out.write(chunk) }
```

See `examples/basic_usage.rb` for runnable examples.

### Security: decompression limits & untrusted inputs

Decompression of untrusted data is capped by `XZ::DEFAULT_MEMORY_LIMIT`
(256 MiB) by default — previously the limit was `UINT64_MAX` (unlimited),
which allowed a ~300 KB crafted archive to exhaust gigabytes of memory.

Note that `memory_limit` only bounds liblzma's *decoder working memory*,
not the decompressed output size. A tiny level-0 archive can still expand
to gigabytes unless you also pass `max_output:` (supported by
`XZ.decompress`, `XZ.decompress_stream`, `XZ.decompress_file`, and
`XZ::StreamReader`):

```ruby
data = XZ.decompress(
  untrusted_bytes,
  memory_limit: 64 * 1024 * 1024,     # 64 MiB decoder RAM
  max_output: 20 * 1024 * 1024,       # 20 MiB max decompressed bytes
  external_encoding: Encoding::BINARY # avoid tagging raw binary as UTF-8
)
```

Recommendations when accepting archives from untrusted/public users:
- Cap the compressed input size before passing it to `ruby-xz`.
- Always set an explicit `max_output:` and an appropriate `memory_limit:`.
- Prefer streaming (`XZ.decompress_stream` block form, `XZ.decompress_file`,
  or `XZ::StreamReader`) for large outputs so the full result is not
  buffered in RAM.
- Rescue `XZ::LZMAError` for corrupt, truncated, or over-limit archives.
- Passing `external_encoding: Encoding::BINARY` (or `"BINARY"` / `"ASCII-8BIT"`)
  disables `Encoding.default_internal` transcoding (matching Ruby's `IO` rules,
  so binary decompression works safely in Rails apps where
  `Encoding.default_internal` is `UTF-8`). Pass `internal_encoding: '-'`
  (or `set_encoding('UTF-8:-')`) to disable `default_internal` for non-binary
  encodings.
- Module-level methods (`XZ.compress`, `XZ.decompress`, etc.) are
  thread-safe; individual `XZ::StreamReader` / `XZ::StreamWriter` instances
  are not intended to be shared concurrently across threads.

## Development

```bash
bundle install
bundle exec rake                                          # rubocop + tests
bundle exec rake test                                     # tests only
bundle exec rubocop                                       # lint only
bundle exec rake bench                                    # run benchmarks
bundle exec rake bench COMPARE=benchmark/baseline.json    # compare vs baseline
```
