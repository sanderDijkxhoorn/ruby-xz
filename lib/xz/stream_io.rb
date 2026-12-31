# frozen_string_literal: true

require 'English'

module XZ
  # IO-like reading convenience methods mixed into XZ::Stream.
  module StreamIO # :nodoc:
    # Like IO#set_encoding.
    def set_encoding(*args)
      validate_encoding_args!(args)
      pair = split_encoding_spec(args[0])
      return set_encoding(*pair, *args[1..]) if pair

      @transcode_options = args.pop if args.last.is_a?(Hash)
      @external_encoding = resolve_encoding(args[0])
      @internal_encoding = args[1] ? resolve_encoding(args[1]) : Encoding.default_internal
      self
    end

    # Like IO#getbyte.
    def getbyte
      return nil if eof?

      byte = @readbuf.getbyte(@readbuf_offset)
      advance_readbuf(1)
      byte
    end

    # Like IO#readbyte.
    def readbyte
      getbyte || raise(EOFError, 'End of stream reached')
    end

    # Like IO#getc.
    def getc
      return nil if eof?

      str = read_next_char
      @internal_encoding ? str.encode(@internal_encoding, **@transcode_options) : str
    end

    # Like IO#readchar.
    def readchar
      getc || raise(EOFError, 'End of stream reached')
    end

    # Like IO#gets.
    def gets(separator = $INPUT_RECORD_SEPARATOR, limit = nil)
      return nil if eof?

      @lineno += 1
      separator, limit = normalize_gets_args(separator, limit)
      read_line_buffered(separator, limit)
    end

    # Like IO#readline.
    def readline(*)
      gets(*) || raise(EOFError, 'End of stream reached')
    end

    # Like IO#each.
    def each(*)
      return enum_for(__method__, *) unless block_given?

      while (line = gets(*))
        yield(line)
      end
    end
    alias each_line each

    # Like IO#each_byte.
    def each_byte
      return enum_for(__method__) unless block_given?

      while (byte = getbyte)
        yield(byte)
      end
    end

    # Like IO#each_char.
    def each_char
      return enum_for(__method__) unless block_given?

      while (char = getc)
        yield(char)
      end
    end

    # Like IO#each_codepoint.
    def each_codepoint
      return enum_for(__method__) unless block_given?

      each_char { |c| yield(c.ord) }
    end

    private

    def validate_encoding_args!(args)
      return if (1..3).cover?(args.count)

      raise ArgumentError, "Wrong number of arguments: Expected 1-3, got #{args.count}"
    end

    def split_encoding_spec(arg)
      return unless arg.respond_to?(:to_str)

      arg.to_str.match(/\A([^:]*):(.*)\z/)&.captures
    end

    def resolve_encoding(enc)
      enc.is_a?(Encoding) ? enc : Encoding.find(enc)
    end

    def normalize_gets_args(separator, limit)
      return [$INPUT_RECORD_SEPARATOR, separator.to_int] if separator.respond_to?(:to_int)

      [separator, limit]
    end

    def read_line_buffered(separator, limit)
      return read_all(String.new(encoding: target_encoding)) if separator.nil? && limit.nil?
      return read_line_fast(separator == '' ? "\n\n" : separator) if limit.nil? && @external_encoding.ascii_compatible?

      read_until_separator(separator, limit)
    end

    def read_until_separator(separator, limit)
      sep = separator == '' ? "\n\n" : separator
      buf = String.new(encoding: target_encoding)
      until limit_reached?(buf, limit) || (ch = getc).nil?
        buf << ch
        break if sep && buf.end_with?(sep)
      end
      buf
    end

    def limit_reached?(buf, limit)
      limit && buf.length >= limit
    end
  end
end
