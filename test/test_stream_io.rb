# frozen_string_literal: true

require_relative 'common'

class StreamIOReadingTest < Minitest::Test
  def test_read_zero_returns_empty_binary_string
    with_reader("hello\nworld\n") do |reader|
      res = reader.read(0)

      assert_equal '', res
      assert_equal Encoding::BINARY, res.encoding
    end
  end

  def test_read_into_outbuf
    with_reader('abcdef') do |reader|
      buf = +''
      res = reader.read(3, buf)

      assert_same buf, res
      assert_equal 'abc', buf
    end
  end

  def test_getbyte_and_readbyte
    with_reader('AB') do |reader|
      assert_equal 65, reader.getbyte
      assert_equal 66, reader.readbyte
      assert_raises(EOFError) { reader.readbyte }
    end
  end

  def test_ungetbyte_and_ungetc
    with_reader('cd') do |reader|
      reader.ungetbyte('b')
      reader.ungetc('a')

      assert_equal 'abcd', reader.read
    end
  end

  def test_gets_and_lineno
    with_reader("line1\nline2\n") do |reader|
      assert_equal "line1\n", reader.gets
      assert_equal 1, reader.lineno
      assert_equal 'li', reader.gets(2)
    end
  end

  def test_readline_and_eof
    with_reader("only\n") do |reader|
      assert_equal "only\n", reader.readline
      assert_raises(EOFError) { reader.readline }
    end
  end

  def test_each_enumerators
    with_reader("a\nb\n") do |reader|
      assert_equal %W[a\n b\n], reader.each.to_a
    end
    with_reader('hi') do |reader|
      assert_equal [104, 105], reader.each_byte.to_a
    end
  end

  def test_each_char_and_codepoint
    with_reader('AB') do |reader|
      assert_equal %w[A B], reader.each_char.to_a
    end
    with_reader('AB') do |reader|
      assert_equal [65, 66], reader.each_codepoint.to_a
    end
  end

  def test_stream_metadata_and_unsupported_ops
    with_reader('x') do |reader|
      assert_same reader, reader.to_io
      assert_nil reader.advise
      assert_raises(IOError) { reader.write('a') }
    end
  end

  def test_duplex_and_reopen_errors
    with_reader('x') do |reader|
      assert_raises(IOError) { reader.close_read }
      assert_raises(IOError) { reader.close_write }
      assert_raises(NotImplementedError) { reader.reopen }
    end
  end

  private

  def with_reader(text)
    io = StringIO.new(XZ.compress(text))
    reader = XZ::StreamReader.new(io)
    yield(reader)
  ensure
    reader&.close
  end
end

class StreamOutputWritingTest < Minitest::Test
  def test_puts_and_shovel
    data = compress_with_writer do |w|
      w << 'hello '
      w.puts('world', %W[a b\n])
      w.puts
    end

    assert_equal "hello world\na\nb\n\n", XZ.decompress(data)
  end

  def test_print_printf_and_putc
    data = compress_with_writer do |w|
      w.print('val=', 1)
      w.printf(' %02d ', 7)
      w.putc(65)
      w.putc('B')
    end

    assert_equal 'val=1 07 AB', XZ.decompress(data)
  end

  def test_putc_invalid_type_raises
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)

    assert_raises(TypeError) { writer.putc(Object.new) }
  ensure
    writer&.close
  end

  def test_writer_rewind
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)
    writer.write('first')
    writer.rewind
    writer.write('second')
    writer.finish

    assert_equal 'second', XZ.decompress(io.string)
  end

  def test_writer_read_and_eof_raise
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)

    assert_raises(IOError) { writer.read }
    assert_raises(IOError) { writer.eof? }
  ensure
    writer&.close
  end

  private

  def compress_with_writer
    io = StringIO.new(+'')
    writer = XZ::StreamWriter.new(io)
    yield(writer)
    writer.finish
    io.string
  end
end
