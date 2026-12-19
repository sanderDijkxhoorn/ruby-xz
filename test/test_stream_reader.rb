# frozen_string_literal: true

require_relative 'common'

class StreamReaderTest < Minitest::Test
  TEST_DATA_DIR   = TEST_DIR.join('test-data')
  PLAIN_TEXT_FILE = TEST_DATA_DIR.join('lorem_ipsum.txt')
  XZ_TEXT_FILE    = TEST_DATA_DIR.join('lorem_ipsum.txt.xz')

  def test_new_partial_and_full_read
    File.open(XZ_TEXT_FILE, 'rb') do |file|
      reader = XZ::StreamReader.new(file)

      assert_equal('Lorem ipsum', reader.read(11))
      assert_equal(' dolor sit amet', reader.read(15))
      assert_equal("Lorem ipsum dolor sit amet.\n", reader.read[-28..])
      reader.close
    end
  end

  def test_new_eof_after_read
    File.open(XZ_TEXT_FILE, 'rb') do |file|
      reader = XZ::StreamReader.new(file)
      reader.read

      assert_equal('', reader.read)
      assert_predicate(reader, :eof?)
      reader.close
    end
  end

  def test_close_closes_wrapped_file
    File.open(XZ_TEXT_FILE, 'rb') do |file|
      reader = XZ::StreamReader.new(file)
      reader.read
      reader.close

      assert_predicate(file, :closed?)
    end
  end

  def test_finish_keeps_wrapped_file_open
    File.open(XZ_TEXT_FILE, 'rb') do |file|
      r = XZ::StreamReader.new(file)
      r.read

      assert_equal file, r.finish
      assert_predicate r, :finished?
      refute_predicate file, :closed?
    end
  end

  def test_open_block_finishes_and_closes_internal_file
    reader = XZ::StreamReader.open(XZ_TEXT_FILE, &:read)

    assert_predicate(reader, :finished?)
    assert_predicate(reader.instance_variable_get(:@delegate_io), :closed?)
  end

  def test_finish_inside_open_block_returns_open_file
    file = nil
    XZ::StreamReader.open(XZ_TEXT_FILE) do |r|
      r.read
      file = r.finish
    end

    assert_kind_of File, file
    refute_predicate file, :closed?
  ensure
    file&.close
  end

  def test_double_close_does_not_raise
    reader = XZ::StreamReader.open(XZ_TEXT_FILE, &:close)

    assert_predicate(reader, :closed?)
  end

  def test_open
    XZ::StreamReader.open(XZ_TEXT_FILE) do |reader|
      assert_equal(File.read(PLAIN_TEXT_FILE), reader.read)
    end
  end

  def test_pos
    text = File.read(PLAIN_TEXT_FILE)
    XZ::StreamReader.open(XZ_TEXT_FILE) do |reader|
      reader.read

      assert_equal(text.bytesize, reader.pos)
    end
  end

  def test_rewind
    XZ::StreamReader.open(XZ_TEXT_FILE) do |reader|
      text = reader.read(10)
      reader.rewind

      assert_equal(text, reader.read(10))
      refute_predicate(reader.instance_variable_get(:@delegate_io), :closed?)
    end
  end
end

class StreamReaderEncodingTest < Minitest::Test
  XZ_ISO_TEXT_FILE = TEST_DIR.join('test-data/iso88591.txt.xz')

  def test_partial_read_is_always_binary
    XZ::StreamReader.open(XZ_ISO_TEXT_FILE) do |reader|
      assert_equal Encoding::BINARY, reader.read(255).encoding
    end
  end

  def test_external_encoding_and_transcoding
    XZ::StreamReader.open(XZ_ISO_TEXT_FILE, external_encoding: 'ISO-8859-1', internal_encoding: 'UTF-8') do |reader|
      str = reader.read

      assert_equal Encoding::UTF_8, str.encoding
      assert_predicate str, :valid_encoding?
    end
  end

  def test_default_encodings_and_getc
    with_default_encodings(Encoding::ISO_8859_1, Encoding::UTF_8) do
      XZ::StreamReader.open(XZ_ISO_TEXT_FILE) do |reader|
        assert_equal %w[B ä r], [reader.getc, reader.getc, reader.getc]
      end
    end
  end

  def test_set_encoding_string_and_pair
    reader = XZ::StreamReader.open(XZ_ISO_TEXT_FILE)
    reader.set_encoding 'ISO-8859-1:UTF-8'

    assert_equal Encoding::ISO_8859_1, reader.external_encoding
    assert_equal Encoding::UTF_8, reader.internal_encoding
  ensure
    reader&.close
  end

  def test_set_encoding_with_options_hash
    reader = XZ::StreamReader.open(XZ_ISO_TEXT_FILE)
    reader.set_encoding 'ISO-8859-1', 'UTF-8', { invalid: :replace, replace: '?' }

    assert_equal Encoding::ISO_8859_1, reader.external_encoding
    assert_equal Encoding::UTF_8, reader.internal_encoding
  ensure
    reader&.close
  end

  private

  def with_default_encodings(external, internal)
    saved = { ext: Encoding.default_external, int: Encoding.default_internal, verbose: $VERBOSE }
    $VERBOSE = nil
    Encoding.default_external = external
    Encoding.default_internal = internal
    yield
  ensure
    Encoding.default_external = saved[:ext]
    Encoding.default_internal = saved[:int]
    $VERBOSE = saved[:verbose]
  end
end
