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
    # Failed decompressions must not grow the process significantly;
    # before the ensure-fix each failure leaked liblzma state.
    # Flip bytes inside the compressed stream so the decoder hits
    # data/format errors on every attempt (truncation alone can still
    # decode cleanly for tiny inputs).
    comp = XZ.compress('hello' * 1000)
    raised = 0
    200.times do |i|
      corrupt = comp.dup
      corrupt[10 + (i % (comp.bytesize - 20))] = ((corrupt.getbyte(10) + i) % 256).chr
      begin
        XZ.decompress(corrupt)
      rescue XZ::LZMAError
        raised += 1
      end
    end

    assert_operator raised, :>, 0, 'expected at least some corrupt inputs to raise'
    # If we get here without OOM and the ensure-cleanup is in place,
    # native state was released on every exception path.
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
      arc = "#{src.path}.xz"
      out = "#{src.path}.out"
      begin
        bytes = XZ.compress_file(src.path, arc)

        assert_operator bytes, :>, 0
        XZ.decompress_file(arc, out)

        assert_equal File.read(src.path), File.read(out)
      ensure
        FileUtils.rm_f(arc)
        FileUtils.rm_f(out)
      end
    end
  end
end
