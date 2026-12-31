# frozen_string_literal: true

module XZ
  # Low-level liblzma coding loops for string and IO inputs.
  module CoderLoop # :nodoc:
    module_function

    def code_string(str, stream, &)
      str = String.try_convert(str) || raise(TypeError, "no implicit conversion of #{str.class} into String")
      with_out_buf { |out_buf| run_string_loop(str, stream, out_buf, &) }
    end

    def code_io(io, stream, &)
      with_out_buf { |out_buf| run_io_loop(io, stream, out_buf, &) }
    end

    def with_out_buf
      out_buf = Fiddle::Pointer.malloc(CHUNK_SIZE)
      yield(out_buf)
    ensure
      Fiddle.free(out_buf) if out_buf
    end

    def run_string_loop(str, stream, out_buf, &)
      total = str.bytesize
      offset = 0
      loop do
        set_input(stream, str, offset, total)
        ret = step_stream(stream, out_buf, LibLZMA::LZMA_FINISH, &)
        offset = total - stream.avail_in
        return true if ret == LibLZMA::LZMA_STREAM_END
      end
    end

    def run_io_loop(io, stream, out_buf, &)
      read_buf = reusable_read_buf(io)
      loop do
        chunk = read_io_chunk(io, read_buf)
        return drain_io_finish(stream, out_buf, &) if chunk.nil? || chunk.empty?
        return true if feed_io_chunk?(chunk, stream, out_buf, &)
      end
    end

    def reusable_read_buf(io)
      String.new(encoding: Encoding::BINARY, capacity: CHUNK_SIZE) if io.is_a?(IO) || io.is_a?(StringIO)
    end

    def read_io_chunk(io, read_buf)
      read_buf ? io.read(CHUNK_SIZE, read_buf) : io.read(CHUNK_SIZE)
    end

    def feed_io_chunk?(chunk, stream, out_buf, &)
      total = chunk.bytesize
      offset = 0
      while offset < total
        set_input(stream, chunk, offset, total)
        ret = step_stream(stream, out_buf, LibLZMA::LZMA_RUN, &)
        return true if ret == LibLZMA::LZMA_STREAM_END

        offset = total - stream.avail_in
      end
      false
    end

    def drain_io_finish(stream, out_buf, &)
      stream.next_in = Fiddle::NULL
      stream.avail_in = 0
      loop do
        return true if step_stream(stream, out_buf, LibLZMA::LZMA_FINISH, &) == LibLZMA::LZMA_STREAM_END
      end
    end

    def set_input(stream, str, offset, total)
      stream.next_in = offset < total ? Fiddle::Pointer[str] + offset : Fiddle::NULL
      stream.avail_in = total - offset
    end

    def step_stream(stream, out_buf, action)
      stream.next_out = out_buf
      stream.avail_out = CHUNK_SIZE
      ret = LibLZMA.lzma_code(stream.to_ptr, action)
      Coder.check_lzma_code_retval(ret)
      written = CHUNK_SIZE - stream.avail_out
      yield(out_buf[0, written]) if written.positive?
      ret
    end
  end
end
