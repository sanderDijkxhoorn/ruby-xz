# frozen_string_literal: true

# Examples for the ruby-xz gem. Run with:
#   ruby -Ilib examples/basic_usage.rb
#
# These double as living documentation; keep them runnable.

require 'xz'

# --- Compress and decompress a string ---------------------------------------
compressed = XZ.compress('The quick brown fox jumps over the lazy dog.')
puts "compressed #{'The quick brown fox'.bytesize} bytes -> #{compressed.bytesize}"
puts "roundtrip ok: #{XZ.decompress(compressed) == 'The quick brown fox jumps over the lazy dog.'}"

# --- Choose a compression level / checksum ------------------------------------
small = XZ.compress('data' * 100, level: 9, check: :sha256)
puts "level 9 + sha256 check: #{small.bytesize} bytes"

# --- Stream form (memory-friendly for large data) ------------------------------
require 'stringio'
input = StringIO.new('stream me ' * 10_000)
output = String.new(encoding: Encoding::BINARY)
XZ.compress_stream(input) { |chunk| output << chunk }
input.rewind
puts "stream roundtrip ok: #{XZ.decompress_stream(StringIO.new(output)) == 'stream me ' * 10_000}"

# --- File form ------------------------------------------------------------------
require 'tempfile'
Tempfile.create(['example', '.txt']) do |f|
  f.write("hello file form\n" * 1000)
  f.flush
  arc = "#{f.path}.xz"
  out = "#{f.path}.out"
  XZ.compress_file(f.path, arc)
  XZ.decompress_file(arc, out)
  puts "file roundtrip ok: #{File.read(out) == File.read(f.path)}"
  File.unlink(arc)
  File.unlink(out)
end

# --- Security note ---------------------------------------------------------------
# Decompression of untrusted data is capped by XZ::DEFAULT_MEMORY_LIMIT
# (256 MiB). Pass an explicit +memory_limit: to raise or lower it, e.g.
#   XZ.decompress(data, memory_limit: 64 * 1024 * 1024)
puts 'all examples ran ok'
