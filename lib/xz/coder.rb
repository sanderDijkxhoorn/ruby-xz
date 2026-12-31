# frozen_string_literal: true

module XZ
  # Internal helpers for streaming compression and decompression.
  module Coder # :nodoc:
    module_function

    def validate_decode_args!(memory_limit, external_encoding, internal_encoding)
      validate_memory_limit!(memory_limit)
      return unless internal_encoding && internal_encoding != '-' && !external_encoding

      raise(ArgumentError, 'external_encoding must be set if internal_encoding transcoding is requested')
    end

    def validate_memory_limit!(memory_limit)
      valid = memory_limit.is_a?(Integer) && memory_limit.positive? && memory_limit <= LibLZMA::UINT64_MAX
      raise(ArgumentError, 'Invalid memory limit set!') unless valid
    end

    def validate_max_output!(max)
      raise(ArgumentError, 'Invalid max_output!') unless max.nil? || (max.is_a?(Integer) && max.positive?)
    end

    def check_max_output!(bytes, max)
      raise(LZMAError, "Output size exceeded max_output (#{max} bytes)") if max && bytes > max
    end

    def validate_encode_args!(level, check)
      raise(ArgumentError, 'Invalid compression level!') unless level.is_a?(Integer) && (0..9).cover?(level)
      raise(ArgumentError, 'Invalid checksum specified!') unless %i[none crc32 crc64 sha256].include?(check)
    end

    def resolve_flags(flags)
      flags.reduce(0) do |val, flag|
        val | (LibLZMA::LZMA_DECODE_FLAGS[flag] || raise(ArgumentError, "Unknown flag #{flag}!"))
      end
    end

    def init_decoder(memory_limit, allflags)
      stream = alloc_stream
      LZMAError.raise_if_necessary(LibLZMA.lzma_stream_decoder(stream.to_ptr, memory_limit, allflags))
      stream
    rescue StandardError
      free_stream(stream) if stream
      raise
    end

    def init_encoder(level, check, extreme)
      validate_encode_args!(level, check)
      preset = extreme ? (level | LibLZMA::LZMA_PRESET_EXTREME) : level
      stream = alloc_stream
      check_val = LibLZMA.const_get(:"LZMA_CHECK_#{check.upcase}")
      LZMAError.raise_if_necessary(LibLZMA.lzma_easy_encoder(stream.to_ptr, preset, check_val))
      stream
    rescue StandardError
      free_stream(stream) if stream
      raise
    end

    def alloc_stream
      LibLZMA.LZMA_STREAM_INIT(LibLZMA::LZMAStream.malloc)
    end

    def free_stream(stream)
      LibLZMA.lzma_end(stream.to_ptr)
      Fiddle.free(stream.to_ptr)
    end

    def resolve_encodings(external_encoding, internal_encoding)
      ext = resolve_encoding(external_encoding) || Encoding.default_external
      [ext, resolve_internal_encoding(ext, internal_encoding)]
    end

    def resolve_encoding(enc)
      return nil if enc.nil? || enc == ''

      enc.is_a?(Encoding) ? enc : Encoding.find(enc)
    end

    def resolve_internal_encoding(ext, internal_encoding)
      return nil if internal_encoding == '-'
      return resolve_encoding(internal_encoding) if internal_encoding && internal_encoding != ''

      ext == Encoding::BINARY ? nil : Encoding.default_internal
    end

    def apply_encoding(str, external_encoding, internal_encoding, **)
      str.force_encoding(external_encoding) if external_encoding
      str.encode!(internal_encoding, **) if internal_encoding
      str
    end

    def lzma_code_string(str, stream, &)
      CoderLoop.code_string(str, stream, &)
    end

    def lzma_code(io, stream, &)
      CoderLoop.code_io(io, stream, &)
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
