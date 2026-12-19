# ruby-xz

Ruby bindings for the [liblzma](http://tukaani.org/xz/) library, using
[fiddle](https://docs.ruby-lang.org/en/master/Fiddle.html) — no compilation
needed.

This is a hardened, modernized maintenance fork of
[win93/ruby-xz](https://github.com/win93/ruby-xz) (itself forked from
[Quintus/ruby-xz](https://github.com/Quintus/ruby-xz)), based on a security
review that found and fixed a decompression-bomb DoS default, native memory
leaks on error paths, and a Ruby 3.x/4.x compatibility bug.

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

Requires Ruby >= 3.0 and liblzma (`liblzma.so.5` / `liblzma.dylib`).
On Ruby 4.0+, the `fiddle` gem is pulled in automatically (no longer a
default gem).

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

### Security: decompression limits

Decompression of untrusted data is capped by `XZ::DEFAULT_MEMORY_LIMIT`
(256 MiB) by default — previously the limit was `UINT64_MAX` (unlimited),
which allowed a ~300 KB crafted archive to exhaust gigabytes of memory.
Pass an explicit limit to tune it:

```ruby
XZ.decompress(data, memory_limit: 64 * 1024 * 1024)
```

Note: `memory_limit` bounds liblzma's *decoder working memory*; the
non-block API still accumulates the full output in RAM, so prefer the
block/stream form for large archives.

## Development

```bash
bundle install
bundle exec rake          # rubocop + tests
bundle exec rake test     # tests only
bundle exec rubocop       # lint only
```

## License

MIT — see [LICENSE](LICENSE). Originally by Marvin Gülker et al.;
maintained by Alex Gittemeier (2021–2022); maintained by Sander Dijkxhoorn
from 2026. See [AUTHORS](AUTHORS).