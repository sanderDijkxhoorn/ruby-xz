# frozen_string_literal: true

require_relative 'common'

module DefaultEncodingTestHelper
  PAYLOAD = "Name: Café 美化\n\xFF\xFE\x00".b

  def setup
    @compressed = XZ.compress(PAYLOAD, level: 0)
  end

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

class DefaultInternalEncodingTest < Minitest::Test
  include DefaultEncodingTestHelper

  def test_decompress_binary_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      res = XZ.decompress(@compressed, external_encoding: Encoding::BINARY)

      assert_equal Encoding::BINARY, res.encoding
      assert_equal PAYLOAD, res
    end
  end

  def test_decompress_binary_string_names_ignore_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      %w[BINARY ASCII-8BIT].each do |enc_name|
        res = XZ.decompress(@compressed, external_encoding: enc_name)

        assert_equal Encoding::BINARY, res.encoding
        assert_equal PAYLOAD, res
      end
    end
  end

  def test_decompress_stream_return_form_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      res = XZ.decompress_stream(StringIO.new(@compressed), external_encoding: Encoding::BINARY)

      assert_equal Encoding::BINARY, res.encoding
      assert_equal PAYLOAD, res
    end
  end

  def test_decompress_stream_block_form_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      chunks = []
      XZ.decompress_stream(StringIO.new(@compressed), external_encoding: Encoding::BINARY) { |c| chunks << c }

      assert(chunks.all? { |c| c.encoding == Encoding::BINARY })
      assert_equal PAYLOAD, chunks.join
    end
  end

  def test_decompress_file_default_args_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      Dir.mktmpdir do |dir|
        in_path = File.join(dir, 'in.xz')
        out_path = File.join(dir, 'out.bin')
        File.binwrite(in_path, @compressed)
        XZ.decompress_file(in_path, out_path)

        assert_equal PAYLOAD, File.binread(out_path)
      end
    end
  end

  def test_dash_internal_encoding_without_external_disables_default_internal
    with_default_encodings(Encoding::ISO_8859_1, Encoding::UTF_8) do
      iso_comp = XZ.compress("B\xE4r".b, level: 0)
      res = XZ.decompress(iso_comp, internal_encoding: '-')

      assert_equal Encoding::ISO_8859_1, res.encoding
      assert_equal "B\xE4r".b, res.b
    end
  end

  def test_explicit_binary_to_utf8_transcoding_is_still_honored
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      ascii_comp = XZ.compress('plain ascii', level: 0)
      res = XZ.decompress(ascii_comp, external_encoding: Encoding::BINARY, internal_encoding: Encoding::UTF_8)

      assert_equal Encoding::UTF_8, res.encoding
      assert_raises(Encoding::UndefinedConversionError) do
        XZ.decompress(@compressed, external_encoding: Encoding::BINARY, internal_encoding: Encoding::UTF_8)
      end
    end
  end
end

class StreamDefaultInternalEncodingTest < Minitest::Test
  include DefaultEncodingTestHelper

  def test_stream_reader_binary_option_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      reader = XZ::StreamReader.new(StringIO.new(@compressed), external_encoding: Encoding::BINARY)

      assert_nil reader.internal_encoding
      assert_equal PAYLOAD, reader.read
    ensure
      reader&.close
    end
  end

  def test_stream_reader_set_encoding_binary_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      [Encoding::BINARY, 'BINARY', 'ASCII-8BIT'].each do |enc|
        assert_set_encoding_binary(enc)
      end
    end
  end

  def test_inherited_binary_default_external_ignores_default_internal
    with_default_encodings(Encoding::BINARY, Encoding::UTF_8) do
      assert_equal PAYLOAD, XZ.decompress(@compressed)

      reader = XZ::StreamReader.new(StringIO.new(@compressed))

      assert_nil reader.internal_encoding
      assert_equal PAYLOAD, reader.read
    ensure
      reader&.close
    end
  end

  def test_dash_internal_encoding_disables_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      iso_comp = XZ.compress("B\xE4r".b, level: 0)
      res = XZ.decompress(iso_comp, external_encoding: 'ISO-8859-1', internal_encoding: '-')

      assert_equal Encoding::ISO_8859_1, res.encoding
      assert_set_encoding_dash(iso_comp)
    end
  end

  def test_stream_reader_gets_and_getc_binary_ignore_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      reader = XZ::StreamReader.new(StringIO.new(@compressed), external_encoding: Encoding::BINARY)
      line = reader.gets

      assert_equal Encoding::BINARY, line.encoding
      assert_equal "Name: Café 美化\n".b, line
      assert_equal "\xFF".b, reader.getc
    ensure
      reader&.close
    end
  end

  def test_stream_writer_binary_ignores_default_internal
    with_default_encodings(Encoding::UTF_8, Encoding::UTF_8) do
      io = StringIO.new(+'')
      writer = XZ::StreamWriter.new(io, external_encoding: Encoding::BINARY, level: 0)

      assert_nil writer.internal_encoding
      writer.write(PAYLOAD)
      writer.finish

      assert_equal PAYLOAD, XZ.decompress(io.string, external_encoding: Encoding::BINARY)
    end
  end

  private

  def assert_set_encoding_binary(enc)
    reader = XZ::StreamReader.new(StringIO.new(@compressed))
    reader.set_encoding(enc)

    assert_equal Encoding::BINARY, reader.external_encoding
    assert_nil reader.internal_encoding
    assert_equal PAYLOAD, reader.read
  ensure
    reader&.close
  end

  def assert_set_encoding_dash(iso_comp)
    reader = XZ::StreamReader.new(StringIO.new(iso_comp))
    reader.set_encoding('ISO-8859-1:-')

    assert_equal Encoding::ISO_8859_1, reader.external_encoding
    assert_nil reader.internal_encoding
    assert_equal Encoding::ISO_8859_1, reader.read.encoding
  ensure
    reader&.close
  end
end
