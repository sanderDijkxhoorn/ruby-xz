# frozen_string_literal: true

require_relative 'common'

class StreamReaderFeaturesTest < Minitest::Test
  def test_gets_paragraph_mode
    with_reader("para1\nline2\n\npara2\n") do |reader|
      assert_equal "para1\nline2\n\n", reader.gets('')
      assert_equal "para2\n", reader.gets('')
      assert_nil reader.gets('')
    end
  end

  def test_gets_with_separator_and_limit
    with_reader("abcdef\nhi\n") do |reader|
      assert_equal 'abc', reader.gets("\n", 3)
      assert_equal "def\n", reader.gets("\n", 20)
      assert_equal "hi\n", reader.gets("\n", 20)
    end
  end

  def test_read_full_into_outbuf
    with_reader('hello') do |reader|
      buf = +'stale'
      res = reader.read(nil, buf)

      assert_same buf, res
      assert_equal 'hello', buf
    end
  end

  def test_read_partial_returns_nil_at_eof
    with_reader('hi') do |reader|
      assert_equal 'hi', reader.read
      assert_nil reader.read(4)
    end
  end

  def test_ungetbyte_integer_and_nil
    with_reader('bc') do |reader|
      reader.ungetbyte(65)
      reader.ungetbyte(nil)

      assert_equal 'Abc', reader.read
    end
  end

  def test_ungetc_integer_and_nil
    with_reader('bc') do |reader|
      reader.ungetc(0x00E4)
      reader.ungetc(nil)

      assert_equal 'äbc', reader.read
    end
  end

  def test_stream_reader_open_invalid_args_raises_and_cleans_up
    Tempfile.create(['badopt', '.xz'], binmode: true) do |file|
      file.write(XZ.compress('hi', level: 0))
      file.flush

      assert_raises(ArgumentError) { XZ::StreamReader.open(file.path, memory_limit: 0) }
      assert_raises(ArgumentError) { XZ::StreamReader.open(file.path, flags: [:bogus]) }
    end
  end

  def test_stream_reader_rewind_resets_pos_lineno_and_max_output
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress("a\nb\n", level: 0)), max_output: 4)
    reader.gets
    reader.rewind

    assert_equal 0, reader.pos
    assert_equal 0, reader.lineno
    assert_equal "a\nb\n", reader.read
  ensure
    reader&.close
  end

  def test_set_encoding_invalid_arg_count_raises
    with_reader('abc') do |reader|
      assert_raises(ArgumentError) { reader.set_encoding }
      assert_raises(ArgumentError) { reader.set_encoding('UTF-8', 'UTF-8', {}, :extra) }
    end
  end

  def test_set_encoding_transcode_options_apply_on_read_and_getc
    comp = XZ.compress("\xFFok\n".b, level: 0)
    reader = XZ::StreamReader.new(StringIO.new(comp))
    reader.set_encoding('UTF-8', 'US-ASCII', { invalid: :replace, replace: '?' })

    assert_equal '?', reader.getc
    assert_equal "ok\n", reader.gets
  ensure
    reader&.close
  end

  private

  def with_reader(text)
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(text, level: 0)))
    yield(reader)
  ensure
    reader&.close
  end
end

class StreamMultibyteEncodingTest < Minitest::Test
  def test_getc_with_shift_jis_reads_multibyte_chars
    sjis = 'あいう'.encode('Shift_JIS')
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(sjis, level: 0)), external_encoding: 'Shift_JIS')

    assert_equal sjis.chars, [reader.getc, reader.getc, reader.getc]
    assert_nil reader.getc
  ensure
    reader&.close
  end

  def test_getc_with_invalid_shift_jis_consumes_single_byte
    payload = "\xFFa".b
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(payload, level: 0)), external_encoding: 'Shift_JIS')
    bad = reader.getc

    assert_equal "\xFF".b, bad.b
    refute_predicate bad, :valid_encoding?
    assert_equal 'a'.encode('Shift_JIS'), reader.getc
  ensure
    reader&.close
  end

  def test_getc_and_gets_with_utf16le
    text = "a\nb".encode('UTF-16LE')
    sep = "\n".encode('UTF-16LE')
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(text, level: 0)), external_encoding: 'UTF-16LE')

    assert_equal "a\n".encode('UTF-16LE'), reader.gets(sep)
    assert_equal 'b'.encode('UTF-16LE'), reader.getc
  ensure
    reader&.close
  end

  def test_getc_valid_multibyte_utf8
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress('ä🌍', level: 0)), external_encoding: Encoding::UTF_8)

    assert_equal %w[ä 🌍], [reader.getc, reader.getc]
    assert_nil reader.getc
  ensure
    reader&.close
  end

  def test_gets_spans_multiple_compressed_chunks_and_duck_typed_io
    body = [Random.new(11).bytes(XZ::CHUNK_SIZE + 5_000)].pack('m0')
    comp = XZ.compress("#{body}\r\ntail\r\n", level: 0)
    reader = XZ::StreamReader.new(build_duck_io(comp))

    assert_equal "#{body}\r\n", reader.gets("\r\n")
    assert_equal "tail\r\n", reader.gets("\r\n")
  ensure
    reader&.close
  end

  private

  def build_duck_io(data)
    pos = 0
    Object.new.tap do |io|
      io.define_singleton_method(:read) do |len|
        slice = data.byteslice(pos, len)
        pos += slice.bytesize if slice
        slice
      end
      io.define_singleton_method(:closed?) { false }
      io.define_singleton_method(:close) { nil }
    end
  end
end

class StreamWriterFeaturesTest < Minitest::Test
  def test_stream_writer_checks_and_extreme
    %i[none crc32 crc64 sha256].each do |check|
      io = StringIO.new(+'')
      writer = XZ::StreamWriter.new(io, level: 1, check: check, extreme: true)
      writer.write("check=#{check}")
      writer.finish

      assert_equal "check=#{check}", XZ.decompress(io.string)
    end
  end

  def test_stream_writer_open_with_external_encoding
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'iso.xz')
      XZ::StreamWriter.open(path, external_encoding: 'ISO-8859-1', level: 0) { |w| w.write('Bär') }
      res = XZ.decompress(File.binread(path), external_encoding: 'ISO-8859-1', internal_encoding: 'UTF-8')

      assert_equal 'Bär', res
    end
  end

  def test_stream_writer_large_single_write_and_chunk_crossing
    big = Random.new(7).bytes(XZ::CHUNK_SIZE + 123)
    part = Random.new(8).bytes(40_000)
    compressed = write_chunks([big, part, part])

    assert_equal big + part + part, XZ.decompress(compressed, external_encoding: Encoding::BINARY)
  end

  def test_stream_writer_puts_non_ascii_compatible_encoding
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, external_encoding: Encoding::BINARY, level: 0)
    writer.puts('hi'.encode('UTF-16LE'))
    writer.finish

    assert_equal "hi\n".encode('UTF-16LE').b, XZ.decompress(io.string, external_encoding: Encoding::BINARY)
  end

  def test_stream_writer_putc_empty_string_is_noop
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, level: 0)

    assert_equal '', writer.putc('')
    writer.finish

    assert_equal '', XZ.decompress(io.string)
  end

  def test_stream_writer_print_with_field_and_record_separators
    io = StringIO.new(+'')
    with_output_separators(',', ';') do
      writer = XZ::StreamWriter.new(io, level: 0)
      writer.print('a', 'b')
      writer.finish
    end

    assert_equal 'a,b,;', XZ.decompress(io.string)
  end

  def test_stream_writer_print_no_args_and_invalid_encoding_cleanup
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, level: 0)
    writer.print
    writer.finish

    assert_equal '', XZ.decompress(io.string)
    assert_raises(ArgumentError) { XZ::StreamWriter.new(StringIO.new(+''), external_encoding: 'NO_SUCH_ENC') }
    assert_raises(ArgumentError) { XZ::StreamReader.new(StringIO.new(io.string), external_encoding: 'NO_SUCH_ENC') }
  end

  private

  def write_chunks(chunks)
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io, level: 0, external_encoding: Encoding::BINARY)
    chunks.each { |chunk| writer.write(chunk) }
    writer.finish
    io.string
  end

  def with_output_separators(ofs, ors)
    saved = [$OUTPUT_FIELD_SEPARATOR, $OUTPUT_RECORD_SEPARATOR, $VERBOSE]
    $VERBOSE = nil
    $OUTPUT_FIELD_SEPARATOR = ofs
    $OUTPUT_RECORD_SEPARATOR = ors
    yield
  ensure
    $OUTPUT_FIELD_SEPARATOR, $OUTPUT_RECORD_SEPARATOR, $VERBOSE = saved
  end
end
