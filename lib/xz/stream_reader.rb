# frozen_string_literal: true

#--
# Basic liblzma-bindings for Ruby.
#
# Copyright © 2011-2018 Marvin Gülker et al.
#
# See AUTHORS for the full list of contributors.
#
# Permission is hereby granted, free of charge, to any person obtaining a
# copy of this software and associated documentation files (the ‘Software’),
# to deal in the Software without restriction, including without limitation
# the rights to use, copy, modify, merge, publish, distribute, sublicense,
# and/or sell copies of the Software, and to permit persons to whom the Software
# is furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED ‘AS IS’, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
# THE SOFTWARE.
#++

module XZ
  # An IO-like reader class for XZ-compressed data, allowing you to
  # access XZ-compressed data as if it was a normal IO object (without seeking).
  class StreamReader < XZ::Stream
    # The memory limit configured for this lzma decoder.
    attr_reader :memory_limit

    # Open the given file and wrap a new instance around it with ::new.
    # If you use the block form, both the internally created File instance
    # and the liblzma stream will be closed automatically for you.
    def self.open(filename, **args)
      reader = build_for_file(filename, **args)
      return reader unless block_given?

      begin
        yield(reader)
      ensure
        reader.close unless reader.finished?
      end
      reader
    end

    def self.build_for_file(filename, **args)
      file = File.new(filename, 'rb')
      new(file, **args)
    rescue StandardError
      file&.close
      raise
    end
    private_class_method :build_for_file

    # Creates a new instance that is wrapped around the given IO object.
    def initialize(delegate_io, memory_limit: XZ::DEFAULT_MEMORY_LIMIT, flags: [:tell_unsupported_check],
                   external_encoding: nil, internal_encoding: nil)
      super(delegate_io)
      validate_options!(memory_limit, external_encoding, internal_encoding)

      @memory_limit = memory_limit
      @readbuf = String.new(encoding: Encoding::BINARY)
      set_encoding(*[external_encoding, internal_encoding].compact) if external_encoding
      @allflags = Coder.resolve_flags(flags)
      init_decoder
    end

    # Mostly like IO#read. +length+ refers to the amount of decompressed bytes.
    def read(length = nil, outbuf = +'')
      return String.new(encoding: Encoding::BINARY) if length&.zero?

      length ? read_partial(length, outbuf) : read_all(outbuf)
    end

    # Abort the current decompression process and reset everything to the start.
    def rewind
      super
      @readbuf.clear
      init_decoder
      0 # Mimic IO#rewind's return value
    end

    # Like IO#ungetbyte.
    def ungetbyte(obj)
      @readbuf.prepend(obj.respond_to?(:chr) ? obj.chr : obj.to_s)
    end

    # Like IO#ungetc.
    def ungetc(str)
      @readbuf.prepend(str)
    end

    # Returns true if the underlying IO has reached EOF and liblzma has no buffered output.
    def eof?
      @delegate_io.eof? && @readbuf.empty?
    end

    # Human-readable description.
    def inspect
      "<#{self.class} pos=#{@pos} bufsize=#{@readbuf.bytesize} " \
        "finished=#{@finished} closed=#{closed?} io=#{@delegate_io.inspect}>"
    end

    private

    def validate_options!(memory_limit, external_encoding, internal_encoding)
      if internal_encoding && !external_encoding
        raise(ArgumentError, 'When specifying the internal encoding, the external encoding must also be specified')
      end
      return if memory_limit.positive? && memory_limit <= XZ::LibLZMA::UINT64_MAX

      raise(ArgumentError, 'Memory limit out of range')
    end

    def init_decoder
      res = XZ::LibLZMA.lzma_stream_decoder(@lzma_stream.to_ptr, @memory_limit, @allflags)
      XZ::LZMAError.raise_if_necessary(res)
    end

    def read_partial(length, outbuf)
      return nil if eof?

      outbuf.force_encoding(Encoding::BINARY)
      decompress_next_chunk
      return read_partial(length, outbuf) unless @readbuf.bytesize >= length || @delegate_io.eof?

      result = @readbuf.slice!(0, length)
      @pos += result.bytesize
      outbuf.replace(result)
    end

    def decompress_next_chunk
      data, action = next_chunk_and_action
      lzma_code(data, action) { |decompressed| @readbuf << decompressed }
    end

    def next_chunk_and_action
      return [String.new(encoding: Encoding::BINARY), XZ::LibLZMA::LZMA_FINISH] if @delegate_io.eof?

      chunk = @delegate_io.read(XZ::CHUNK_SIZE)
      [chunk, @delegate_io.eof? ? XZ::LibLZMA::LZMA_FINISH : XZ::LibLZMA::LZMA_RUN]
    end

    def read_all(outbuf)
      while (chunk = @delegate_io.read(XZ::CHUNK_SIZE))
        action = @delegate_io.eof? ? XZ::LibLZMA::LZMA_FINISH : XZ::LibLZMA::LZMA_RUN
        lzma_code(chunk, action) { |decompressed| @readbuf << decompressed }
      end
      @pos += @readbuf.bytesize
      finalize_read_all(outbuf)
    end

    def finalize_read_all(outbuf)
      @readbuf.force_encoding(@external_encoding)
      @readbuf.encode!(@internal_encoding, **@transcode_options) if @internal_encoding
      outbuf.force_encoding(target_encoding).replace(@readbuf)
      @readbuf.clear.force_encoding(Encoding::BINARY)
      outbuf
    end
  end
end
