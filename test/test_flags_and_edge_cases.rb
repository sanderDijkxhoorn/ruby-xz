# frozen_string_literal: true

require 'zlib'
require_relative 'common'

class DecoderFlagsTest < Minitest::Test
  def test_tell_no_check_warns_on_archive_without_checksum
    comp = XZ.compress('no check payload', check: :none, level: 0)
    result = nil
    _out, err = capture_io do
      result = XZ.decompress(comp, flags: [:tell_no_check])
    end

    assert_equal 'no check payload', result
    assert_match(/no integrity checksum/i, err)
  end

  def test_tell_unsupported_check_warns_on_reserved_check_id
    comp = build_unsupported_check_empty_xz
    result = nil
    _out, err = capture_io do
      result = XZ.decompress(comp, flags: [:tell_unsupported_check])
    end

    assert_equal '', result
    assert_match(/unsupported integrity checksum/i, err)
  end

  def test_tell_any_check_flag_succeeds
    comp = XZ.compress('any check', check: :crc32, level: 0)

    assert_equal 'any check', XZ.decompress(comp, flags: [:tell_any_check])
  end

  def test_ignore_check_flag_allows_corrupted_crc32
    corrupt = corrupt_crc32_check(XZ.compress('ignore check test', check: :crc32, level: 0))

    assert_raises(XZ::LZMAError) { XZ.decompress(corrupt) }
    assert_equal 'ignore check test', XZ.decompress(corrupt, flags: [:ignore_check])
  end

  def test_concatenated_streams_in_decompress_stream_and_reader
    combined = XZ.compress('part1-', level: 0) + XZ.compress('part2', level: 0)

    assert_equal 'part1-part2', XZ.decompress_stream(StringIO.new(combined), flags: [:concatenated])

    reader = XZ::StreamReader.new(StringIO.new(combined), flags: [:concatenated])

    assert_equal 'part1-part2', reader.read
  ensure
    reader&.close
  end

  def test_concatenated_streams_in_decompress_stream_block_and_file
    combined = XZ.compress('a-', level: 0) + XZ.compress('b', level: 0)
    chunks = +''
    XZ.decompress_stream(StringIO.new(combined), flags: [:concatenated]) { |c| chunks << c }

    assert_equal 'a-b', chunks
    assert_concatenated_file(combined, 'a-b')
  end

  private

  def build_unsupported_check_empty_xz
    bytes = XZ.compress('', check: :none, level: 0).dup
    len = bytes.bytesize
    bytes.setbyte(7, 0x02)
    bytes[8, 4] = crc32_le(bytes.byteslice(6, 2))
    bytes.setbyte(len - 3, 0x02)
    bytes[len - 12, 4] = crc32_le(bytes.byteslice(len - 8, 6))
    bytes
  end

  def crc32_le(slice)
    [Zlib.crc32(slice)].pack('V')
  end

  def corrupt_crc32_check(comp)
    corrupt = comp.dup
    # Empty-index (8 bytes) + stream footer (12 bytes) precede the 4-byte CRC32 check.
    pos = corrupt.bytesize - 24
    corrupt.setbyte(pos, corrupt.getbyte(pos) ^ 0xFF)
    corrupt
  end

  def assert_concatenated_file(combined, expected)
    Dir.mktmpdir do |dir|
      arc = File.join(dir, 'cat.xz')
      out = File.join(dir, 'cat.txt')
      File.binwrite(arc, combined)
      XZ.decompress_file(arc, out, flags: [:concatenated])

      assert_equal expected, File.binread(out)
    end
  end
end

class ModuleApiEdgeCasesTest < Minitest::Test
  def test_compress_and_decompress_reject_non_strings
    assert_raises(TypeError) { XZ.compress(123) }
    assert_raises(TypeError) { XZ.decompress(123) }
  end

  def test_argument_bounds_validation
    comp = XZ.compress('x', level: 0)

    assert_raises(ArgumentError) { XZ.compress('x', level: -1) }
    assert_raises(ArgumentError) { XZ.decompress(comp, memory_limit: -1) }
    assert_raises(ArgumentError) { XZ.decompress(comp, memory_limit: XZ::LibLZMA::UINT64_MAX + 1) }
  end

  def test_max_output_negative_raises
    comp = XZ.compress('x', level: 0)

    assert_raises(ArgumentError) { XZ.decompress(comp, max_output: -1) }
    assert_raises(ArgumentError) { XZ.decompress_stream(StringIO.new(comp), max_output: -1) }
  end

  def test_compress_stream_return_form_with_options
    comp = XZ.compress_stream(StringIO.new('stream opts'), level: 1, check: :crc32, extreme: true)

    assert_equal Encoding::BINARY, comp.encoding
    assert_equal 'stream opts', XZ.decompress(comp)
  end

  def test_decompress_stream_encoding_and_memory_limit
    comp = XZ.compress("B\xE4r".b, level: 0)
    res = XZ.decompress_stream(StringIO.new(comp), memory_limit: 64 * 1024 * 1024,
                                                   external_encoding: 'ISO-8859-1', internal_encoding: 'UTF-8')

    assert_equal Encoding::UTF_8, res.encoding
    assert_equal 'Bär', res
  end

  def test_decompress_file_with_explicit_options
    Dir.mktmpdir do |dir|
      arc = File.join(dir, 'iso.xz')
      out = File.join(dir, 'utf8.txt')
      File.binwrite(arc, XZ.compress("B\xE4r".b, level: 0))
      XZ.decompress_file(arc, out, memory_limit: 64 * 1024 * 1024,
                                   external_encoding: 'ISO-8859-1', internal_encoding: 'UTF-8')

      assert_equal 'Bär'.b, File.binread(out)
    end
  end
end
