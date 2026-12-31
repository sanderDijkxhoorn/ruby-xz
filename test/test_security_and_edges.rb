# frozen_string_literal: true

require_relative 'common'

class IntegrityAndTruncationTest < Minitest::Test
  def test_empty_input_compresses_to_valid_xz_archive
    comp = XZ.compress('')

    assert_operator comp.bytesize, :>=, 32
    assert_equal "\xFD7zXZ\x00".b, comp.byteslice(0, 6)
    assert_equal '', XZ.decompress(comp)
  end

  def test_empty_input_archive_is_accepted_by_xzcat
    comp = XZ.compress('')
    IO.popen(%w[xzcat], 'r+b') do |io|
      io.write(comp)
      io.close_write

      assert_equal ''.b, io.read
    end
  end

  def test_decompress_rejects_empty_input
    assert_raises(XZ::LZMAError) { XZ.decompress('') }
    assert_raises(XZ::LZMAError) do
      reader = XZ::StreamReader.new(StringIO.new(''.b))
      reader.read
    ensure
      reader&.close
    end
  end

  def test_decompress_rejects_truncated_archives
    comp = XZ.compress('hello world ' * 500)

    [1, 6, 12, comp.bytesize / 2, comp.bytesize - 12, comp.bytesize - 1].each do |cut|
      truncated = comp.byteslice(0, cut)

      assert_raises(XZ::LZMAError, "expected truncation at #{cut} bytes to raise") do
        XZ.decompress(truncated)
      end
    end
  end

  def test_decompress_rejects_archive_truncated_at_chunk_boundary
    comp = XZ.compress(Random.new(42).bytes(XZ::CHUNK_SIZE + 4096), level: 0)

    assert_operator comp.bytesize, :>, XZ::CHUNK_SIZE
    assert_raises(XZ::LZMAError) { XZ.decompress(comp.byteslice(0, XZ::CHUNK_SIZE)) }
  end

  def test_stream_reader_rejects_truncated_archive
    comp = XZ.compress('truncated stream test ' * 200)
    truncated = comp.byteslice(0, comp.bytesize - 8)

    assert_raises(XZ::LZMAError) do
      reader = XZ::StreamReader.new(StringIO.new(truncated))
      reader.read
    ensure
      reader&.close
    end
  end

  def test_unknown_lzma_error_code_raises
    err = assert_raises(XZ::LZMAError) { XZ::LZMAError.raise_if_necessary(99) }

    assert_match(/99/, err.message)
  end
end

class StreamSafetyAndLifecycleTest < Minitest::Test
  def test_stream_writer_double_finish_is_safe
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)
    writer.write('safe')

    assert_same io, writer.finish
    assert_nil writer.finish
    assert_equal 'safe', XZ.decompress(io.string)
  end

  def test_stream_writer_rewind_after_finish_is_safe
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)
    writer.write('first')
    writer.finish
    writer.rewind
    writer.write('second')
    writer.finish

    assert_equal 'second', XZ.decompress(io.string)
  end

  def test_stream_reader_read_and_eof_after_finish_raise
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress("line1\nline2\n")))
    reader.finish

    assert_raises(IOError) { reader.read }
    assert_raises(IOError) { reader.read(4) }
    assert_raises(IOError) { reader.eof? }
  end

  def test_stream_reader_gets_and_getbyte_after_finish_raise
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress("line1\nline2\n")))
    reader.finish

    assert_raises(IOError) { reader.gets }
    assert_raises(IOError) { reader.getbyte }
  end

  def test_stream_writer_open_invalid_args_does_not_create_or_overwrite_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'existing.xz')
      File.binwrite(path, 'keep me')

      assert_raises(ArgumentError) { XZ::StreamWriter.open(path, level: 99) }
      assert_equal 'keep me', File.binread(path)
    end
  end

  def test_stream_writer_frozen_string_under_binary_encoding
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, external_encoding: Encoding::BINARY)
    frozen_str = 'frozen utf8 text'

    assert_equal frozen_str.bytesize, writer.write(frozen_str)
    writer.finish

    assert_equal 'frozen utf8 text', XZ.decompress(io.string)
  end

  def test_stream_writer_transcoding_updates_pos_accurately
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, external_encoding: Encoding::ISO_8859_1)
    written = writer.write('Bär')
    writer.finish

    assert_equal 3, written
    assert_equal 3, writer.pos
    assert_equal 'Bär', XZ.decompress(io.string, external_encoding: 'ISO-8859-1', internal_encoding: 'UTF-8')
  end

  def test_abandoned_streams_release_native_state_on_gc
    states = Array.new(5) do
      reader = XZ::StreamReader.new(StringIO.new(XZ.compress('gc test')))
      reader.instance_variable_get(:@native_state)
    end
    GC.start
    states.each { |s| XZ::StreamNative.release_native_state(s) }

    assert(states.all?(&:last))
  end

  def test_compress_file_preserves_existing_output_on_failure
    Dir.mktmpdir do |dir|
      src = File.join(dir, 'in.txt')
      out = File.join(dir, 'out.xz')
      File.binwrite(src, 'hello')
      File.binwrite(out, 'precious')

      assert_raises(ArgumentError) { XZ.compress_file(src, out, level: 99) }
      assert_equal 'precious', File.binread(out)
    end
  end
end

class DecompressionLimitsAndValidationTest < Minitest::Test
  def test_low_dictionary_bomb_stopped_by_max_output_in_memory_and_stream
    bomb = XZ.compress("\0".b * (4 * 1024 * 1024), level: 0)

    assert_operator bomb.bytesize, :<, 16 * 1024
    assert_raises(XZ::LZMAError) { XZ.decompress(bomb, max_output: 65_536) }
    assert_raises(XZ::LZMAError) { XZ.decompress_stream(StringIO.new(bomb), max_output: 65_536) { |_| nil } }
  end

  def test_low_dictionary_bomb_stopped_by_max_output_in_reader_and_file
    bomb = XZ.compress("\0".b * (4 * 1024 * 1024), level: 0)

    assert_stream_reader_max_output(bomb, 65_536)
    assert_decompress_file_max_output(bomb, 65_536)
  end

  def test_strict_integer_argument_validation_on_module_methods
    comp = XZ.compress('abc')

    assert_raises(ArgumentError) { XZ.compress('abc', level: 1.5) }
    assert_raises(ArgumentError) { XZ.decompress(comp, memory_limit: 1.5) }
    assert_raises(ArgumentError) { XZ.decompress(comp, max_output: '10') }
  end

  def test_strict_integer_argument_validation_on_stream_reader
    comp = XZ.compress('abc')

    assert_raises(ArgumentError) { XZ::StreamReader.new(StringIO.new(comp), max_output: 0) }
    assert_raises(ArgumentError) { XZ::StreamReader.new(StringIO.new(comp), max_output: '10') }
    assert_raises(ArgumentError) { XZ::StreamReader.new(StringIO.new(comp), memory_limit: 1.5) }
  end

  private

  def assert_stream_reader_max_output(bomb, limit)
    reader = XZ::StreamReader.new(StringIO.new(bomb), max_output: limit)

    assert_equal limit, reader.max_output
    assert_raises(XZ::LZMAError) { reader.read }
  ensure
    reader&.close
  end

  def assert_decompress_file_max_output(bomb, limit)
    Dir.mktmpdir do |dir|
      arc = File.join(dir, 'bomb.xz')
      out = File.join(dir, 'out.bin')
      File.binwrite(arc, bomb)
      File.binwrite(out, 'untouched')

      assert_raises(XZ::LZMAError) { XZ.decompress_file(arc, out, max_output: limit) }
      assert_equal 'untouched', File.binread(out)
    end
  end
end

class ChunkBoundariesAndStreamIOEdgeTest < Minitest::Test
  def test_chunk_boundary_payloads
    rng = Random.new(123)
    [0, 1, 4096, XZ::CHUNK_SIZE - 1, XZ::CHUNK_SIZE, XZ::CHUNK_SIZE + 1].each do |size|
      data = rng.bytes(size)
      comp = XZ.compress(data, level: 0)

      assert_equal data, XZ.decompress(comp, external_encoding: Encoding::BINARY)
      assert_reader_roundtrip(comp, data)
    end
  end

  def test_non_seekable_pipe_roundtrip
    payload = Random.new(99).bytes(9_000)

    assert_equal payload, pipe_roundtrip(payload)
  end

  def test_gets_multi_char_and_nil_separators
    with_reader("a\r\nb\r\nc") do |reader|
      assert_equal "a\r\n", reader.gets("\r\n")
      assert_equal "b\r\nc", reader.gets(nil)
      assert_nil reader.gets
    end
  end

  def test_read_zero_reuses_and_clears_outbuf
    with_reader('hello') do |reader|
      buf = +'dirty'
      res = reader.read(0, buf)

      assert_same buf, res
      assert_equal '', buf
      assert_equal Encoding::BINARY, buf.encoding
    end
  end

  def test_read_negative_length_raises
    with_reader('hello') do |reader|
      assert_raises(ArgumentError) { reader.read(-1) }
    end
  end

  def test_ungetbyte_and_ungetc_multibyte_and_pos
    with_reader("\xFF\xFE".b) do |reader|
      assert_equal "\xFF".b, reader.read(1)
      reader.ungetc('ä')

      assert_equal 0, reader.pos
      assert_equal "ä\xFE".b, reader.read(3)
    end
  end

  def test_putc_writes_first_char_and_returns_argument
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)

    assert_equal 'BC', writer.putc('BC')
    assert_equal 65, writer.putc(65)
    writer.finish

    assert_equal 'BA', XZ.decompress(io.string)
  end

  def test_inspect_and_stream_aliases
    comp = XZ.encode_stream(StringIO.new('alias check'))

    assert_equal 'alias check', XZ.decode_stream(StringIO.new(comp))
    with_reader('abc') { |r| assert_includes r.inspect, 'XZ::StreamReader' }

    writer = XZ::StreamWriter.new(StringIO.new(+''))

    assert_includes writer.inspect, 'XZ::StreamWriter'
    writer.close
  end

  private

  def pipe_roundtrip(payload)
    r_in, w_in = IO.pipe(binmode: true)
    r_out, w_out = IO.pipe(binmode: true)
    threads = start_pipe_threads(payload, w_in, r_in, w_out)
    result = XZ.decompress_stream(r_out, external_encoding: Encoding::BINARY)
    threads.each(&:join)
    result
  ensure
    [r_in, w_in, r_out, w_out].each { |io| io&.close unless io&.closed? }
  end

  def start_pipe_threads(payload, w_in, r_in, w_out)
    [
      Thread.new { w_in.write(payload) && w_in.close },
      Thread.new { XZ.compress_stream(r_in, level: 0) { |c| w_out.write(c) } && w_out.close }
    ]
  end

  def assert_reader_roundtrip(comp, expected)
    reader = XZ::StreamReader.new(StringIO.new(comp), external_encoding: Encoding::BINARY)
    chunks = +''.b
    while (part = reader.read(1024))
      chunks << part
    end

    assert_equal expected, chunks
    assert_predicate reader, :eof?
  ensure
    reader&.close
  end

  def with_reader(text)
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(text)))
    yield(reader)
  ensure
    reader&.close
  end
end

class StreamReaderDoSAndBufferingTest < Minitest::Test
  def test_invalid_utf8_getc_does_not_swallow_stream
    payload = "\xFF".b + ('a' * 200_000).b
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(payload, level: 0)), external_encoding: Encoding::UTF_8)

    bad = reader.getc

    assert_equal "\xFF".b, bad.b
    refute_predicate bad, :valid_encoding?
    assert_equal 'a', reader.getc
  ensure
    reader&.close
  end

  def test_invalid_utf8_continuation_getc_consumes_only_one_byte
    payload = "\xE2\x28\xA1ok".b
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(payload, level: 0)), external_encoding: Encoding::UTF_8)

    assert_equal "\xE2".b, reader.getc.b
    assert_equal '(', reader.getc
  ensure
    reader&.close
  end

  def test_gets_across_chunk_boundary_with_crlf
    long_line = "#{'x' * (XZ::CHUNK_SIZE - 1)}\r\nsecond\r\n"
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(long_line, level: 0)))

    assert_equal "#{'x' * (XZ::CHUNK_SIZE - 1)}\r\n", reader.gets("\r\n")
    assert_equal "second\r\n", reader.gets("\r\n")
    assert_nil reader.gets("\r\n")
  ensure
    reader&.close
  end

  def test_stream_writer_buffered_utf8_puts_and_flush
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, level: 0)
    writer.puts('héllo 🌍', '日本語')
    writer.flush
    writer.puts('tail')
    writer.finish

    assert_equal "héllo 🌍\n日本語\ntail\n", XZ.decompress(io.string)
  end
end
