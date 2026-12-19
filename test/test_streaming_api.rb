# frozen_string_literal: true

require_relative 'common'

class StreamingApiTest < Minitest::Test
  def test_compress_stream_block_returns_bytes_written
    io = StringIO.new('stream me ' * 200)
    out = String.new(encoding: Encoding::BINARY)
    bytes = XZ.compress_stream(io) { |chunk| out << chunk }

    assert_equal out.bytesize, bytes
    assert_equal io.string, XZ.decompress(out)
  end

  def test_decompress_stream_block_returns_bytes_written
    text = 'decompress me ' * 200
    io = StringIO.new(XZ.compress(text))
    out = +''
    bytes = XZ.decompress_stream(io) { |chunk| out << chunk }

    assert_equal text.bytesize, bytes
    assert_equal text, out
  end

  def test_concatenated_streams
    combined = XZ.compress('part1-') + XZ.compress('part2')

    assert_equal 'part1-part2', XZ.decompress(combined, flags: [:concatenated])
  end

  def test_stream_reader_validation
    io = StringIO.new(XZ.compress('hi'))

    assert_raises(ArgumentError) { XZ::StreamReader.new(io, memory_limit: 0) }
    assert_raises(ArgumentError) { XZ::StreamReader.new(io, internal_encoding: 'UTF-8') }
    assert_raises(ArgumentError) { XZ::StreamReader.new(io, flags: [:nope]) }
  end

  def test_stream_writer_validation
    io = StringIO.new(+'')

    assert_raises(ArgumentError) { XZ::StreamWriter.new(io, level: 10) }
    assert_raises(ArgumentError) { XZ::StreamWriter.new(io, check: :sha1) }
  end

  def test_lzma_error_messages
    assert_nil XZ::LZMAError.raise_if_necessary(XZ::LibLZMA::LZMA_OK)
    assert_raises(XZ::LZMAError) { XZ::LZMAError.raise_if_necessary(XZ::LibLZMA::LZMA_DATA_ERROR) }
    assert_raises(XZ::LZMAError) { XZ::LZMAError.raise_if_necessary(XZ::LibLZMA::LZMA_PROG_ERROR) }
  end

  def test_version_constant
    assert_match(/\A\d+\.\d+\.\d+/, XZ::VERSION)
  end
end
