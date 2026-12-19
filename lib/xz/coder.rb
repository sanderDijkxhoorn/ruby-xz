# frozen_string_literal: true

module XZ
  # Internal helpers for streaming compression and decompression.
  module Coder # :nodoc:
    module_function

    def validate_decode_args!(memory_limit, external_encoding, internal_encoding)
      unless memory_limit.positive? && memory_limit <= LibLZMA::UINT64_MAX
        raise(ArgumentError, 'Invalid memory limit set!')
      end
      return unless internal_encoding && !external_encoding

      raise(ArgumentError, 'external_encoding must be set if internal_encoding transcoding is requested')
    end

    def resolve_flags(flags)
      flags.reduce(0) do |val, flag|
        flag_val = LibLZMA::LZMA_DECODE_FLAGS[flag] || raise(ArgumentError, "Unknown flag #{flag}!")
        val | flag_val
      end
    end

    def init_decoder(memory_limit, allflags)
      stream = alloc_stream
      res = LibLZMA.lzma_stream_decoder(stream.to_ptr, memory_limit, allflags)
      LZMAError.raise_if_necessary(res)
      stream
    rescue StandardError
      free_stream(stream) if stream
      raise
    end

    def init_encoder(level, check, extreme)
      raise(ArgumentError, 'Invalid compression level!') unless (0..9).cover?(level)
      raise(ArgumentError, 'Invalid checksum specified!') unless %i[none crc32 crc64 sha256].include?(check)

      preset = extreme ? (level | LibLZMA::LZMA_PRESET_EXTREME) : level
      stream = alloc_stream
      res = LibLZMA.lzma_easy_encoder(stream.to_ptr, preset, LibLZMA.const_get(:"LZMA_CHECK_#{check.upcase}"))
      LZMAError.raise_if_necessary(res)
      stream
    rescue StandardError
      Fiddle.free(stream.to_ptr) if stream
      raise
    end

    def alloc_stream
      stream = LibLZMA::LZMAStream.malloc
      LibLZMA.LZMA_STREAM_INIT(stream)
    end

    def free_stream(stream)
      LibLZMA.lzma_end(stream.to_ptr)
      Fiddle.free(stream.to_ptr)
    end

    def apply_encoding(str, external_encoding, internal_encoding)
      str.force_encoding(external_encoding) if external_encoding
      str.encode!(internal_encoding) if internal_encoding
      str
    end

    def lzma_code(io, stream, &)
      in_buf = Fiddle::Pointer.malloc(CHUNK_SIZE)
      out_buf = Fiddle::Pointer.malloc(CHUNK_SIZE)
      while (str = io.read(CHUNK_SIZE)) && !str.empty?
        feed_chunk(in_buf, stream, str)
        drain_output(io, stream, out_buf, &)
      end
      true
    ensure
      Fiddle.free(in_buf) if in_buf
      Fiddle.free(out_buf) if out_buf
    end

    def feed_chunk(in_buf, stream, str)
      in_buf[0, str.bytesize] = str
      stream.next_in = in_buf
      stream.avail_in = str.bytesize
    end

    def drain_output(io, stream, out_buf)
      action = io.eof? ? LibLZMA::LZMA_FINISH : LibLZMA::LZMA_RUN
      loop do
        stream.next_out = out_buf
        stream.avail_out = CHUNK_SIZE
        check_lzma_code_retval(LibLZMA.lzma_code(stream.to_ptr, action))
        yield(out_buf[0, CHUNK_SIZE - stream.avail_out])
        break unless stream.avail_out.zero?
      end
    end

    def check_lzma_code_retval(code)
      case code
      when LibLZMA::LZMA_NO_CHECK
        warn("Couldn't verify archive integrity--archive has no integrity checksum.")
      when LibLZMA::LZMA_UNSUPPORTED_CHECK
        warn("Couldn't verify archive integrity--archive has an unsupported integrity checksum.")
      when LibLZMA::LZMA_GET_CHECK
        nil
      else
        LZMAError.raise_if_necessary(code)
      end
    end
  end
end
