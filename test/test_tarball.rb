# frozen_string_literal: true

require 'minitar'
require_relative 'common'

# Create XZ-compressed tarballs and unpack them with the system's
# tar(1) utility, and vice-versa.
class TarballTest < Minitest::Test
  def test_pack_tarball
    with_tarball_path do |filename, content|
      XZ::StreamWriter.open(filename) do |txz|
        Dir.chdir(TEST_DIR) { Minitar.pack('test-data/lorem_ipsum.txt', txz) }
      end
      assert_extracted_matches(content) { system('tar', '-xJf', filename) }
    end
  end

  def test_unpack_tarball
    with_tarball_path do |filename, content|
      Dir.chdir(TEST_DIR) { system('tar', '-cJf', filename, 'test-data/lorem_ipsum.txt') }
      assert_extracted_matches(content) do
        XZ::StreamReader.open(filename) { |txz| Minitar.unpack(txz, '.') }
      end
    end
  end

  private

  def with_tarball_path
    filename = TEST_DIR.join('testtarball.tar.xz').to_s
    content  = File.read(TEST_DIR.join('test-data/lorem_ipsum.txt'))
    yield(filename, content)
  ensure
    FileUtils.rm_f(filename)
  end

  def assert_extracted_matches(content)
    Dir.mktmpdir('testtarball') do |dir|
      Dir.chdir(dir) do
        yield

        assert_path_exists 'test-data/lorem_ipsum.txt', 'compressed file missing!'
        assert_equal content, File.read('test-data/lorem_ipsum.txt')
      end
    end
  end
end
