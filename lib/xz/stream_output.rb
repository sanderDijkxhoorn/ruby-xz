# frozen_string_literal: true

require 'English'

module XZ
  # IO-like output and stub methods mixed into XZ::Stream.
  module StreamOutput # :nodoc:
    # Like IO#<<.
    def <<(obj)
      write(obj.to_s)
    end

    # Like IO#advise. No-op, because not meaningful on compressed data.
    def advise
      nil
    end

    # Like IO#printf.
    def printf(*)
      write(sprintf(*))
      nil
    end

    # Like IO#putc.
    def putc(obj)
      if obj.is_a?(Numeric)
        write((obj.to_int & 0xff).chr(Encoding::BINARY))
      elsif obj.respond_to?(:to_str)
        str = obj.to_str
        write(str[0]) unless str.empty?
      else
        raise(TypeError, 'Can only #putc strings and numbers')
      end
      obj
    end

    # Like IO#puts.
    def puts(*objs)
      if objs.empty?
        write("\n")
      else
        objs.each { |obj| puts_single(obj) }
      end
      nil
    end

    # Like IO#print.
    def print(*objs)
      if objs.empty?
        write($LAST_READ_LINE)
      else
        objs.each do |obj|
          write(obj.to_s)
          write($OUTPUT_FIELD_SEPARATOR) if $OUTPUT_FIELD_SEPARATOR
        end
      end

      write($OUTPUT_RECORD_SEPARATOR) if $OUTPUT_RECORD_SEPARATOR
      nil
    end

    # Always raises IOError, because XZ streams can never be duplex.
    def close_read
      raise(IOError, 'Not a duplex I/O stream')
    end

    # Always raises IOError, because XZ streams can never be duplex.
    def close_write
      raise(IOError, 'Not a duplex I/O stream')
    end

    # Overridden in StreamReader to be like IO#read.
    def read(*_args)
      raise(IOError, 'Stream not opened for reading')
    end

    # Overridden in StreamWriter to be like IO#write.
    def write(*_args)
      raise(IOError, 'Stream not opened for writing')
    end

    # It is not possible to reopen an lzma stream.
    def reopen(*_args)
      raise(NotImplementedError, "Can't reopen an lzma stream")
    end

    private

    def puts_single(obj)
      return puts(*obj.to_ary) if obj.respond_to?(:to_ary)

      str = obj.to_s
      newline = str.encoding.ascii_compatible? ? "\n" : "\n".encode(str.encoding)
      if str.end_with?(newline)
        write(str)
      else
        write(str, newline)
      end
    end
  end
end
