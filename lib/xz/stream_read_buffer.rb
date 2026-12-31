# frozen_string_literal: true

module XZ
  # Offset-indexed read buffer and O(1)/C-speed char & line readers for XZ::StreamReader.
  module StreamReadBuffer # :nodoc:
    UTF8_LEAD_LENGTHS = Array.new(256, 1).tap do |table|
      (0xC2..0xDF).each { |b| table[b] = 2 }
      (0xE0..0xEF).each { |b| table[b] = 3 }
      (0xF0..0xF4).each { |b| table[b] = 4 }
    end.freeze

    private

    def init_reader_buffers
      @readbuf = String.new(encoding: Encoding::BINARY)
      @readbuf_offset = 0
      @io_chunk_buf = String.new(encoding: Encoding::BINARY, capacity: XZ::CHUNK_SIZE)
      @total_decompressed = 0
    end

    def buffered_bytes
      @readbuf.bytesize - @readbuf_offset
    end

    def ensure_buffered(needed)
      decompress_next_chunk until buffered_bytes >= needed || @stream_ended
    end

    def advance_readbuf(count)
      @readbuf_offset += count
      @pos += count
      compact_readbuf
    end

    def compact_readbuf
      if @readbuf_offset >= @readbuf.bytesize
        clear_readbuf
      elsif @readbuf_offset >= XZ::CHUNK_SIZE && (@readbuf_offset * 2) >= @readbuf.bytesize
        @readbuf = @readbuf.byteslice(@readbuf_offset..)
        @readbuf_offset = 0
      end
    end

    def clear_readbuf
      @readbuf.clear.force_encoding(Encoding::BINARY)
      @readbuf_offset = 0
    end

    def push_back(bytes)
      if @readbuf_offset.positive?
        @readbuf = @readbuf.byteslice(@readbuf_offset..)
        @readbuf_offset = 0
      end
      @readbuf.prepend(bytes)
      @pos = [@pos - bytes.bytesize, 0].max
      nil
    end

    def read_next_char
      byte = @readbuf.getbyte(@readbuf_offset)
      return consume_char(1) if byte < 0x80 && @external_encoding.ascii_compatible?
      return read_utf8_char(byte) if @external_encoding == Encoding::UTF_8

      read_multibyte_char
    end

    def read_utf8_char(lead)
      expected = UTF8_LEAD_LENGTHS[lead]
      return consume_char(1) if expected == 1

      ensure_buffered(expected)
      avail = [expected, buffered_bytes].min
      candidate = @readbuf.byteslice(@readbuf_offset, avail).force_encoding(Encoding::UTF_8)
      return consume_char(1) unless candidate.valid_encoding?

      advance_readbuf(avail)
      candidate
    end

    def read_multibyte_char
      ensure_buffered(4)
      (1..[4, buffered_bytes].min).each do |len|
        candidate = @readbuf.byteslice(@readbuf_offset, len).force_encoding(@external_encoding)
        next unless candidate.valid_encoding?

        advance_readbuf(len)
        return candidate
      end
      consume_char(1)
    end

    def consume_char(len)
      ch = @readbuf.byteslice(@readbuf_offset, len).force_encoding(@external_encoding)
      advance_readbuf(len)
      ch
    end

    def read_line_fast(sep)
      sep_bytes = sep.encode(@external_encoding).b
      scan_pos = @readbuf_offset
      loop do
        idx = @readbuf.index(sep_bytes, scan_pos)
        return consume_line((idx - @readbuf_offset) + sep_bytes.bytesize) if idx
        return consume_line(buffered_bytes) if @stream_ended

        scan_pos = [@readbuf.bytesize - sep_bytes.bytesize + 1, @readbuf_offset].max
        decompress_next_chunk
      end
    end

    def consume_line(len)
      line = @readbuf.byteslice(@readbuf_offset, len)
      advance_readbuf(len)
      Coder.apply_encoding(line, @external_encoding, @internal_encoding, **@transcode_options)
    end
  end
end
