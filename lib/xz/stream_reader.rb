# frozen_string_literal: true

module XZ
  # An IO-like reader class for XZ-compressed data, allowing you to
  # access XZ-compressed data as if it was a normal IO object (without seeking).
  class StreamReader < XZ::Stream
    include XZ::StreamReadBuffer

    # The memory limit configured for this lzma decoder.
    attr_reader :memory_limit
    # Optional upper bound (in bytes) on decompressed output.
    attr_reader :max_output

    # Open the given file and wrap a new instance around it with ::new.
    def self.open(filename, **args, &)
      open_wrapped_file(filename, 'rb', **args, &)
    end

    # Creates a new instance that is wrapped around the given IO object.
    # rubocop:disable Metrics/ParameterLists
    def initialize(delegate_io, memory_limit: XZ::DEFAULT_MEMORY_LIMIT, flags: [:tell_unsupported_check],
                   external_encoding: nil, internal_encoding: nil, max_output: nil)
      # rubocop:enable Metrics/ParameterLists
      Coder.validate_decode_args!(memory_limit, external_encoding, internal_encoding)
      Coder.validate_max_output!(max_output)
      @allflags = Coder.resolve_flags(flags)
      @memory_limit = memory_limit
      @max_output = max_output
      init_reader_buffers
      super(delegate_io)
      setup_decoder(external_encoding, internal_encoding)
    end

    # Mostly like IO#read. +length+ refers to the amount of decompressed bytes.
    def read(length = nil, outbuf = nil)
      raise(IOError, 'Cannot read from a finished liblzma stream') if @finished

      buf = outbuf || String.new(encoding: Encoding::BINARY)
      return buf.clear.force_encoding(Encoding::BINARY) if length&.zero?

      length ? read_partial(length, buf) : read_all(buf)
    end

    # Abort the current decompression process and reset everything to the start.
    def rewind
      super
      clear_readbuf
      @total_decompressed = 0
      init_decoder
      0
    end

    # Like IO#ungetbyte.
    def ungetbyte(obj)
      push_back(obj.is_a?(Integer) ? (obj & 0xff).chr(Encoding::BINARY) : obj.to_s.b) unless obj.nil?
    end

    # Like IO#ungetc.
    def ungetc(str)
      push_back(str.is_a?(Integer) ? str.chr(@external_encoding).b : str.to_s.b) unless str.nil?
    end

    # Returns true if the stream has reached EOF and has no buffered output.
    def eof?
      raise(IOError, 'Cannot read from a finished liblzma stream') if @finished
      return false if buffered_bytes.positive?
      return true if @stream_ended

      decompress_next_chunk until buffered_bytes.positive? || @stream_ended
      buffered_bytes.zero?
    end
    alias eof eof?

    # Human-readable description.
    def inspect
      "<#{self.class} pos=#{@pos} bufsize=#{buffered_bytes} " \
        "finished=#{@finished} closed=#{closed?} io=#{@delegate_io.inspect}>"
    end

    private

    def setup_decoder(external_encoding, internal_encoding)
      set_encoding(external_encoding, internal_encoding) if external_encoding || internal_encoding
      init_decoder
    rescue StandardError
      release_resources unless @finished
      raise
    end

    def init_decoder
      LZMAError.raise_if_necessary(LibLZMA.lzma_stream_decoder(@lzma_stream.to_ptr, @memory_limit, @allflags))
    end

    def read_partial(length, outbuf)
      raise(ArgumentError, "Negative length #{length} given") if length.negative?
      return nil if eof?

      outbuf.force_encoding(Encoding::BINARY)
      ensure_buffered(length)
      return nil if buffered_bytes.zero?

      count = [length, buffered_bytes].min
      outbuf.replace(@readbuf.byteslice(@readbuf_offset, count))
      advance_readbuf(count)
      outbuf
    end

    def decompress_next_chunk
      return if @stream_ended

      chunk = read_delegate_chunk
      empty = chunk.nil? || chunk.empty?
      lzma_code(empty ? String.new(encoding: Encoding::BINARY) : chunk,
                empty ? LibLZMA::LZMA_FINISH : LibLZMA::LZMA_RUN) do |decompressed|
        @total_decompressed += decompressed.bytesize
        Coder.check_max_output!(@total_decompressed, @max_output)
        @readbuf << decompressed
      end
    end

    def read_delegate_chunk
      return @delegate_io.read(XZ::CHUNK_SIZE, @io_chunk_buf) if @delegate_io.is_a?(IO) || @delegate_io.is_a?(StringIO)

      @delegate_io.read(XZ::CHUNK_SIZE)
    end

    def read_all(outbuf)
      decompress_next_chunk until @stream_ended
      data = @readbuf_offset.zero? ? @readbuf : @readbuf.byteslice(@readbuf_offset..)
      @pos += data.bytesize
      Coder.apply_encoding(data, @external_encoding, @internal_encoding, **@transcode_options)
      outbuf.force_encoding(target_encoding).replace(data)
      clear_readbuf
      outbuf
    end
  end
end
