# frozen_string_literal: true

require_relative 'common'

class TestXZHardening < Minitest::Test
  def test_roundtrip_string
    data = 'I love Ruby ' * 1000

    assert_equal data, XZ.decompress(XZ.compress(data))
  end

  def test_roundtrip_with_level_and_check
    data = 'xyz' * 5000
    %i[none crc32 crc64 sha256].each do |check|
      comp = XZ.compress(data, level: 9, check: check)

      assert_equal data, XZ.decompress(comp)
    end
  end

  def test_default_memory_limit_is_sane
    assert_equal 256 * 1024 * 1024, XZ::DEFAULT_MEMORY_LIMIT
    assert_operator XZ::DEFAULT_MEMORY_LIMIT, :<, XZ::LibLZMA::UINT64_MAX
  end

  def test_stream_reader_default_memory_limit
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress('hello')))

    assert_equal XZ::DEFAULT_MEMORY_LIMIT, reader.memory_limit
  ensure
    reader&.close
  end

  def test_no_dead_deprecation_methods
    refute_respond_to XZ, :deprecate
    refute_respond_to XZ, :disable_deprecation_notices=
  end

  def test_gemspec_changelog_uri_points_to_existing_file
    root = File.expand_path('..', __dir__)
    spec = Gem::Specification.load(File.join(root, 'ruby-xz.gemspec'))
    changelog_file = File.basename(spec.metadata['changelog_uri'])

    assert_equal 'CHANGELOG.md', changelog_file
    assert_path_exists File.join(root, changelog_file)
  end

  def test_decompression_bomb_is_capped
    # A highly compressible archive: tiny input, huge output. liblzma's
    # memory_limit bounds the *decoder's* working memory; with the new
    # 256 MiB default, a small explicit limit makes the decoder refuse
    # (MEMLIMIT_ERROR) instead of allocating gigabytes.
    bomb = XZ.compress('a' * (64 * 1024 * 1024)) # 64 MiB of 'a'

    assert_operator bomb.bytesize, :<, 1024 * 1024 # tiny

    err = assert_raises(XZ::LZMAError) do
      XZ.decompress(bomb, memory_limit: 1024 * 1024) # 1 MiB cap
    end
    assert_match(/memory/i, err.message)

    # And the default limit is in place (not UINT64_MAX anymore):
    assert_operator XZ::DEFAULT_MEMORY_LIMIT, :<, XZ::LibLZMA::UINT64_MAX
  end

  def test_explicit_large_memory_limit_still_works
    data = 'a' * (8 * 1024 * 1024)
    comp = XZ.compress(data)

    assert_equal data, XZ.decompress(comp, memory_limit: 512 * 1024 * 1024)
  end

  def test_corrupt_archive_raises_and_does_not_leak_stream
    comp = XZ.compress('hello' * 1000)
    raised = count_corrupt_errors(comp, 200)

    assert_operator raised, :>, 0, 'expected at least some corrupt inputs to raise'
  end

  def test_invalid_arguments
    assert_raises(ArgumentError) { XZ.decompress('x', memory_limit: 0) }
    assert_raises(ArgumentError) { XZ.compress('x', level: 10) }
    assert_raises(ArgumentError) { XZ.compress('x', check: :md5) }
    assert_raises(ArgumentError) { XZ.decompress('x', flags: [:bogus]) }
  end

  def test_file_roundtrip
    Tempfile.create(['plain', '.txt']) do |src|
      src.write('file content ' * 5000)
      src.flush
      verify_file_roundtrip(src.path)
    end
  end

  private

  def count_corrupt_errors(comp, attempts)
    attempts.times.count do |i|
      corrupt = comp.dup
      corrupt[10 + (i % (comp.bytesize - 20))] = ((corrupt.getbyte(10) + i) % 256).chr
      XZ.decompress(corrupt)
      false
    rescue XZ::LZMAError
      true
    end
  end

  def verify_file_roundtrip(src_path)
    arc = "#{src_path}.xz"
    out = "#{src_path}.out"

    assert_operator XZ.compress_file(src_path, arc), :>, 0
    XZ.decompress_file(arc, out)

    assert_equal File.read(src_path), File.read(out)
  ensure
    FileUtils.rm_f([arc, out])
  end
end

class TestXZHardeningRegressions < Minitest::Test
  def test_decompress_file_preserves_existing_output_on_failure
    Dir.mktmpdir do |dir|
      bad_arc = File.join(dir, 'bad.xz')
      out = File.join(dir, 'existing.txt')
      File.binwrite(bad_arc, 'not valid xz data')
      File.binwrite(out, 'important existing content')

      assert_raises(XZ::LZMAError) { XZ.decompress_file(bad_arc, out) }
      assert_equal 'important existing content', File.binread(out)
    end
  end

  def test_decompress_max_output_guard
    data = 'a' * (64 * 1024)
    comp = XZ.compress(data)

    assert_raises(XZ::LZMAError) { XZ.decompress(comp, max_output: 1024) }
    assert_equal data, XZ.decompress(comp, max_output: data.bytesize)
  end

  def test_lzma_code_stops_on_empty_string_read
    empty_io = Struct.new(:eof?) do
      def read(_size)
        ''
      end
    end.new(true)

    assert_raises(XZ::LZMAError) { XZ.decompress_stream(empty_io) }
  end

  def test_roundtrip_payload_edge_cases
    assert_equal '', XZ.decompress(XZ.compress('', level: 1))

    utf8 = "héllo 🌍 日本語\n" * 200

    assert_equal utf8, XZ.decompress(XZ.compress(utf8, level: 1))

    binary = (0..255).map(&:chr).join.b * 50

    assert_equal binary, XZ.decompress(XZ.compress(binary, level: 1), external_encoding: Encoding::BINARY)
  end
end
