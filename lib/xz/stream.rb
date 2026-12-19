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
  # The base class for XZ::StreamReader and XZ::StreamWriter. This is
  # an abstract class that is not meant to be used directly. You can,
  # however, test against this class in <tt>kind_of?</tt> tests.
  #
  # XZ::StreamReader and XZ::StreamWriter are IO-like classes that allow
  # you to access XZ-compressed data the same way you access an IO object.
  class Stream
    extend Forwardable
    include XZ::StreamIO
    include XZ::StreamOutput

    def_delegators :@delegate_io,
                   :'autoclose=', :autoclose?, :binmode, :binmode?,
                   :'close_on_exec=', :close_on_exec?, :fcntl, :fdatasync,
                   :fileno, :to_i, :flush, :fsync, :ioctl, :isatty, :pid,
                   :sync, :'sync=', :tty?

    # Like IO#lineno and IO#lineno=.
    attr_accessor :lineno

    # Returns the encoding used inside the compressed data stream.
    attr_reader :external_encoding

    # When compressed data is read, the decompressed data is transcoded
    # from the external_encoding to this encoding. If nil, no transcoding happens.
    attr_reader :internal_encoding

    # Returns the position in the *decompressed* data.
    attr_reader :pos
    alias tell pos

    # Private API only for use by subclasses.
    def initialize(delegate_io) # :nodoc:
      @delegate_io = delegate_io
      @external_encoding = Encoding.default_external
      @internal_encoding = Encoding.default_internal
      @transcode_options = {}
      reset_stream_state
    end

    # Pass +str+ into liblzma's lzma_code() function.
    def lzma_code(str, action, &) # :nodoc:
      previous_encoding = str.encoding
      str.force_encoding(Encoding::BINARY)
      process_chunks(str, action, &)
    ensure
      str.force_encoding(previous_encoding)
    end

    # Partial implementation of +rewind+ abstracting common operations.
    def rewind # :nodoc:
      finish
      @delegate_io.rewind
      reset_stream_state
      0 # Mimic IO#rewind's return value
    end

    # Returns the receiver.
    def to_io
      self
    end

    # Overridden in StreamReader to be like IO#eof?.
    def eof?
      raise(IOError, 'Stream not opened for reading')
    end
    alias eof eof?

    # True if the delegate IO has been closed.
    def closed?
      @delegate_io.closed?
    end

    # True if liblzma's internal memory has been freed.
    def finished?
      @finished
    end

    # Free internal liblzma memory. Returns the underlying IO object.
    def finish
      return if @finished

      XZ::LibLZMA.lzma_end(@lzma_stream)
      Fiddle.free(@lzma_stream.to_ptr)
      Fiddle.free(@input_buffer_p)
      Fiddle.free(@output_buffer_p)
      @finished = true
      @delegate_io
    end

    # If not done yet, call #finish. Then close the delegate IO.
    def close
      finish unless @finished
      @delegate_io.close unless @delegate_io.closed?
      nil
    end

    private

    def reset_stream_state
      @pos = @lineno = 0
      @finished = false
      @lzma_stream = XZ::LibLZMA::LZMAStream.malloc
      XZ::LibLZMA.LZMA_STREAM_INIT(@lzma_stream)
      @input_buffer_p  = Fiddle::Pointer.malloc(XZ::CHUNK_SIZE)
      @output_buffer_p = Fiddle::Pointer.malloc(XZ::CHUNK_SIZE)
    end

    def process_chunks(str, action, &)
      pos = 0
      until pos > str.bytesize # Do not use >=, that conflicts with #finish
        substr = str[pos, XZ::CHUNK_SIZE]
        @input_buffer_p[0, substr.bytesize] = substr
        @lzma_stream.next_in  = @input_buffer_p
        @lzma_stream.avail_in = substr.bytesize
        drain_stream_output(action, &)
        pos += XZ::CHUNK_SIZE
      end
    end

    def drain_stream_output(action)
      loop do
        @lzma_stream.next_out  = @output_buffer_p
        @lzma_stream.avail_out = XZ::CHUNK_SIZE
        res = XZ::LibLZMA.lzma_code(@lzma_stream.to_ptr, action)
        XZ.send(:check_lzma_code_retval, res)
        yield(@output_buffer_p[0, XZ::CHUNK_SIZE - @lzma_stream.avail_out])
        break unless @lzma_stream.avail_out.zero?
      end
    end

    def target_encoding
      @internal_encoding || @external_encoding
    end
  end
end
