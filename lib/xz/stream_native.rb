# frozen_string_literal: true

module XZ
  # Native Fiddle/liblzma resource lifecycle & chunk coding helpers for XZ::Stream.
  module StreamNative # :nodoc:
    # Frees native pointers stored in +state+ exactly once.
    # Used by both #finish and the GC finalizer.
    def self.release_native_state(state)
      return if state.nil? || state[2]

      state[2] = true
      XZ::LibLZMA.lzma_end(state[0]) if state[0]
      Fiddle.free(state[0]) if state[0]
      Fiddle.free(state[1]) if state[1]
      state[0] = state[1] = nil
    end

    def self.build_finalizer(state)
      proc { release_native_state(state) }
    end

    private

    def release_resources
      StreamNative.release_native_state(@native_state)
      ObjectSpace.undefine_finalizer(self)
      @lzma_stream = @output_buffer_p = @native_state = nil
      @finished = true
    end

    def alloc_native_buffers
      stream = XZ::LibLZMA.LZMA_STREAM_INIT(XZ::LibLZMA::LZMAStream.malloc)
      out_buf = Fiddle::Pointer.malloc(XZ::CHUNK_SIZE)
      @lzma_stream = stream
      @output_buffer_p = out_buf
      @native_state = [stream.to_ptr, out_buf, false]
      ObjectSpace.define_finalizer(self, StreamNative.build_finalizer(@native_state))
    rescue Exception # rubocop:disable Lint/RescueException
      Fiddle.free(out_buf) if out_buf
      Fiddle.free(stream.to_ptr) if stream
      raise
    end

    def process_chunks(str, action, &)
      if str.empty?
        drain_stream_output(action, &) if action == XZ::LibLZMA::LZMA_FINISH
        return
      end

      feed_and_drain_chunks(str, action, &)
    end

    def feed_and_drain_chunks(str, action, &)
      total = str.bytesize
      offset = 0
      loop do
        @lzma_stream.next_in = offset < total ? Fiddle::Pointer[str] + offset : Fiddle::NULL
        @lzma_stream.avail_in = total - offset
        res = step_stream_output(action, &)
        offset = total - @lzma_stream.avail_in
        break if drain_done?(res, action, offset >= total)
      end
    end

    def drain_stream_output(action, &)
      @lzma_stream.next_in = Fiddle::NULL
      @lzma_stream.avail_in = 0
      loop do
        res = step_stream_output(action, &)
        break if drain_done?(res, action, true)
      end
    end

    def step_stream_output(action)
      @lzma_stream.next_out = @output_buffer_p
      @lzma_stream.avail_out = XZ::CHUNK_SIZE
      res = XZ::LibLZMA.lzma_code(@lzma_stream.to_ptr, action)
      Coder.check_lzma_code_retval(res)
      written = XZ::CHUNK_SIZE - @lzma_stream.avail_out
      yield(@output_buffer_p[0, written]) if written.positive?
      res
    end

    def drain_done?(res, action, input_consumed)
      if res == XZ::LibLZMA::LZMA_STREAM_END
        @stream_ended = true
        return true
      end

      action != XZ::LibLZMA::LZMA_FINISH && input_consumed && !@lzma_stream.avail_out.zero?
    end
  end
end
