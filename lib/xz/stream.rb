# frozen_string_literal: true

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
    include XZ::StreamNative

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

    # Opens +filename+ with +mode+ and wraps it in a new instance of this subclass.
    def self.open_wrapped_file(filename, mode, **args, &) # :nodoc:
      file = File.new(filename, mode)
      stream = new(file, **args)
      return yield_and_close(stream, &) if block_given?

      stream
    rescue StandardError
      file&.close if stream.nil?
      raise
    end

    def self.yield_and_close(stream) # :nodoc:
      yield(stream)
      stream
    ensure
      stream.close unless stream.finished?
    end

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
      raise(IOError, 'Cannot operate on a finished liblzma stream') if @finished

      process_chunks(str, action, &)
    end

    # Partial implementation of +rewind+ abstracting common operations.
    def rewind # :nodoc:
      release_resources unless @finished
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

      release_resources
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
      @stream_ended = false
      alloc_native_buffers
    end

    def target_encoding
      @internal_encoding || @external_encoding
    end
  end
end
