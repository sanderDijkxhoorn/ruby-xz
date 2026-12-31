# frozen_string_literal: true

require_relative 'common'

class StreamAliasesAndAccessorsTest < Minitest::Test
  def test_lineno_setter_and_increment
    with_reader("one\ntwo\n") do |reader|
      reader.lineno = 42

      assert_equal 42, reader.lineno
      reader.gets

      assert_equal 43, reader.lineno
    end
  end

  def test_tell_alias_matches_pos
    with_reader('abcdef') do |reader|
      reader.read(3)

      assert_equal 3, reader.tell
      assert_equal reader.pos, reader.tell
    end
  end

  def test_eof_alias_matches_eof_predicate
    with_reader('ab') do |reader|
      refute reader.eof
      reader.read

      assert reader.eof
    end
  end

  def test_readchar_reads_and_raises_at_eof
    with_reader('AB') do |reader|
      assert_equal 'A', reader.readchar
      assert_equal 'B', reader.readchar
      assert_raises(EOFError) { reader.readchar }
    end
  end

  def test_each_line_alias_enumerator_and_block
    with_reader("a\nb\n") do |reader|
      assert_equal %W[a\n b\n], reader.each_line.to_a
    end
    with_reader("a\nb\n") do |reader|
      lines = []
      reader.each_line { |line| lines << line }

      assert_equal %W[a\n b\n], lines
    end
  end

  def test_stream_writer_level_and_check_readers
    writer = XZ::StreamWriter.new(StringIO.new(+''), level: 3, check: :sha256)

    assert_equal 3, writer.level
    assert_equal :sha256, writer.check
  ensure
    writer&.close
  end

  def test_stream_writer_extreme_sets_level_bit
    writer = XZ::StreamWriter.new(StringIO.new(+''), level: 2, extreme: true)

    assert_equal(2 | XZ::LibLZMA::LZMA_PRESET_EXTREME, writer.level)
  ensure
    writer&.close
  end

  private

  def with_reader(text)
    reader = XZ::StreamReader.new(StringIO.new(XZ.compress(text, level: 0)))
    yield(reader)
  ensure
    reader&.close
  end
end

class StreamDelegatorsTest < Minitest::Test
  def test_autoclose_and_binmode_delegation
    with_file_reader do |reader, file|
      reader.autoclose = false

      refute_predicate reader, :autoclose?
      reader.autoclose = true

      assert_predicate reader, :binmode?
      assert_same file, reader.binmode
    end
  end

  def test_close_on_exec_and_sync_delegation
    with_file_reader do |reader, _file|
      reader.close_on_exec = true

      assert_predicate reader, :close_on_exec?
      reader.sync = true

      assert reader.sync
    end
  end

  def test_fileno_to_i_tty_and_pid_delegation
    with_file_reader do |reader, file|
      assert_equal file.fileno, reader.fileno
      assert_equal file.to_i, reader.to_i
      refute reader.isatty
    end
  end

  def test_tty_predicate_and_pid_delegation
    with_file_reader do |reader, _file|
      refute_predicate reader, :tty?
      assert_nil reader.pid
    end
  end

  def test_flush_fsync_and_fdatasync_delegation
    with_file_reader do |reader, file|
      assert_same file, reader.flush
      assert_equal 0, reader.fsync
      assert_equal 0, reader.fdatasync
    end
  end

  def test_fcntl_and_ioctl_delegation
    stub_io = build_stub_io
    writer = XZ::StreamWriter.new(stub_io)

    assert_equal [:fcntl, 1, 2], writer.fcntl(1, 2)
    assert_equal [:ioctl, 3, 4], writer.ioctl(3, 4)
  ensure
    writer&.close
  end

  private

  def with_file_reader
    Tempfile.create(['delegator', '.xz'], binmode: true) do |file|
      file.write(XZ.compress('hello', level: 0))
      file.rewind
      reader = XZ::StreamReader.new(file)
      yield(reader, file)
    ensure
      reader&.finish
    end
  end

  def build_stub_io
    Object.new.tap do |io|
      io.define_singleton_method(:fcntl) { |cmd, arg| [:fcntl, cmd, arg] }
      io.define_singleton_method(:ioctl) { |cmd, arg| [:ioctl, cmd, arg] }
      io.define_singleton_method(:write, &:bytesize)
      io.define_singleton_method(:closed?) { false }
      io.define_singleton_method(:close) { nil }
    end
  end
end
