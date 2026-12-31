# frozen_string_literal: true

require_relative 'common'

class StreamWriterTest < Minitest::Test
  TEST_DATA_DIR   = TEST_DIR.join('test-data')
  PLAIN_TEXT_FILE = TEST_DATA_DIR.join('lorem_ipsum.txt')

  def setup
    @tmpdir = Dir.mktmpdir('ruby-xz-writer')
    @live_test_file = File.join(@tmpdir, 'lorem2.txt.xz')
  end

  def teardown
    FileUtils.rm_rf(@tmpdir)
  end

  def test_stream_writer_new_writes_and_compresses
    text = File.read(PLAIN_TEXT_FILE)
    File.open(@live_test_file, 'wb') do |file|
      writer = XZ::StreamWriter.new(file)

      assert_equal(10, writer.write(text[0...10]))
      assert_equal(text.bytesize - 10, writer.write(text[10..]))
      writer.close
    end

    assert_equal(text, XZ.decompress(File.binread(@live_test_file)))
  end

  def test_stream_writer_new_marks_finished_and_closed
    File.open(@live_test_file, 'wb') do |file|
      writer = XZ::StreamWriter.new(file)
      writer.write('hello world')
      writer.close

      assert_predicate(writer, :finished?)
      assert_predicate(writer, :closed?)
      assert_raises(IOError) { writer.write('foo') }
    end
  end

  def test_finish_keeps_wrapped_file_open
    File.open(@live_test_file, 'wb') do |file|
      w = XZ::StreamWriter.new(file)
      w.write('Foo')

      assert_equal file, w.finish
      refute_predicate(file, :closed?, 'Closed file although not expected!')
    end
  end

  def test_close_finishes_and_closes_wrapped_file
    File.open(@live_test_file, 'wb') do |file|
      w = XZ::StreamWriter.new(file)
      w.write('Foo')
      w.close

      assert_predicate(w, :finished?)
      assert_predicate(file, :closed?)
    end
  end

  def test_open_block_closes_internal_file
    writer = XZ::StreamWriter.open(@live_test_file) { |w| w.write('Foo') }

    assert_predicate(writer, :finished?)
    assert_predicate(writer.instance_variable_get(:@delegate_io), :closed?)
  end

  def test_double_close_does_not_raise
    writer = XZ::StreamWriter.open(@live_test_file) do |w|
      w.write('Foo')
      w.close
    end

    assert_predicate(writer, :closed?)
  end

  def test_finish_inside_open_block_returns_open_file
    file = nil
    XZ::StreamWriter.open(@live_test_file) do |w|
      w.write('Foo')
      file = w.finish
    end

    assert_kind_of File, file
    refute_predicate file, :closed?
  ensure
    file&.close
  end

  def test_finish_without_block_returns_open_file
    writer = XZ::StreamWriter.open(@live_test_file)
    writer.write('Foo')
    file = writer.finish

    assert_kind_of File, file
    refute_predicate file, :closed?
  ensure
    file&.close
  end

  def test_stream_writer_open
    text = File.read(PLAIN_TEXT_FILE)
    XZ::StreamWriter.open(@live_test_file) { |file| file.write(text) }

    assert_equal(text, XZ.decompress(File.binread(@live_test_file)))
  end
end
