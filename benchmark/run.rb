# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'optparse'
require 'stringio'
require 'tempfile'
require 'time'

$LOAD_PATH.unshift(File.expand_path('../lib', __dir__))
require 'xz'

# Benchmark runner, workloads, and reporter for ruby-xz.
module XZBench
  # Formats and persists benchmark results and baseline comparisons.
  module Reporter
    HEADER = 'Benchmark                                Avg (ms)      MiB/s    Allocs/op'
    COMPARE_HEADER = '     Speedup     Allocs Δ'
    ROW_FMT = '%<name>-38s %<avg>10.3f %<mbps>10.2f %<allocs>12d'
    DELTA_FMT = '%<speedup>11.2fx %<alloc_pct>+11.1f%%'

    module_function

    def print_table(results, baseline = nil)
      puts baseline ? "#{HEADER} | #{COMPARE_HEADER}" : HEADER
      puts '-' * (baseline ? 104 : 74)
      results.each do |name, stats|
        puts format_row(name, stats, baseline&.dig('results', name))
      end
    end

    def format_row(name, stats, prev)
      base = format(ROW_FMT, name: name, avg: stats['avg_ms'], mbps: stats['mb_per_s'], allocs: stats['allocs_per_op'])
      return base unless prev

      speedup = prev['avg_ms'].to_f / stats['avg_ms']
      alloc_pct = ((stats['allocs_per_op'] - prev['allocs_per_op']) * 100.0) / prev['allocs_per_op']
      "#{base} | #{format(DELTA_FMT, speedup: speedup, alloc_pct: alloc_pct)}"
    end

    def save(path, results)
      payload = {
        'ruby_version' => RUBY_VERSION, 'xz_version' => XZ::VERSION,
        'chunk_size' => XZ::CHUNK_SIZE, 'timestamp' => Time.now.utc.iso8601,
        'results' => results
      }
      File.write(path, "#{JSON.pretty_generate(payload)}\n")
    end
  end

  # Helper workloads for StreamReader and StreamWriter benchmarks.
  module Workloads
    module_function

    def read_full(comp)
      reader = XZ::StreamReader.new(StringIO.new(comp))
      reader.read
    ensure
      reader&.close
    end

    def read_chunked(comp, size)
      reader = XZ::StreamReader.new(StringIO.new(comp))
      buf = String.new(encoding: Encoding::BINARY)
      nil while reader.read(size, buf)
    ensure
      reader&.close
    end

    def read_enum(comp, method_name)
      reader = XZ::StreamReader.new(StringIO.new(comp))
      reader.public_send(method_name) { |_| nil }
    ensure
      reader&.close
    end

    def write_chunked(data, step)
      writer = XZ::StreamWriter.new(StringIO.new(+''), level: 1)
      pos = 0
      while pos < data.bytesize
        writer.write(data.byteslice(pos, step))
        pos += step
      end
      writer.finish
    end

    def write_lines(lines)
      writer = XZ::StreamWriter.new(StringIO.new(+''), level: 1)
      lines.each { |line| writer.puts(line) }
      writer.finish
    end
  end

  # Executes all benchmark groups and collects throughput + allocation stats.
  class Suite
    MIB = 1024.0 * 1024.0

    def initialize(min_time: 0.4)
      @min_time = min_time
      @results = {}
      prepare_fixtures
    end

    def run_all
      run_memory_benchmarks
      run_stream_and_file_benchmarks
      run_reader_benchmarks
      run_writer_benchmarks
      @results
    ensure
      FileUtils.rm_rf(@tmpdir) if @tmpdir
    end

    private

    def prepare_fixtures
      @tmpdir = Dir.mktmpdir('ruby-xz-bench')
      @small_text = ("The quick brown fox jumps over the lazy dog.\n" * 90).b
      @text_1m = ("The quick brown fox jumps over the lazy dog. 0123456789\n" * 19_000).freeze
      @rand_1m = Random.new(42).bytes(1024 * 1024)
      @lines_20k = Array.new(20_000) { |i| "line #{i}: the quick brown fox jumps over the lazy dog\n" }.join.freeze
      @utf8_100k = ("héllo wörld 🌍 日本語\n" * 4000).freeze
      prepare_compressed_fixtures
    end

    def prepare_compressed_fixtures
      @small_comp = XZ.compress(@small_text, level: 1)
      @text_1m_comp = XZ.compress(@text_1m, level: 1)
      @rand_1m_comp = XZ.compress(@rand_1m, level: 1)
      @lines_20k_comp = XZ.compress(@lines_20k, level: 1)
      @utf8_100k_comp = XZ.compress(@utf8_100k, level: 1)
      @file_in = File.join(@tmpdir, 'input_1m.txt')
      @file_xz = File.join(@tmpdir, 'input_1m.txt.xz')
      @file_out = File.join(@tmpdir, 'output_1m.txt')
      File.binwrite(@file_in, @text_1m)
      File.binwrite(@file_xz, @text_1m_comp)
    end

    def run_memory_benchmarks
      run_text_memory_benchmarks
      measure('XZ.compress (1 MiB rand, lvl 1)', @rand_1m.bytesize) { XZ.compress(@rand_1m, level: 1) }
      measure('XZ.decompress (1 MiB rand)', @rand_1m.bytesize) do
        XZ.decompress(@rand_1m_comp, external_encoding: 'BINARY')
      end
    end

    def run_text_memory_benchmarks
      measure('XZ.compress (4 KiB text, lvl 1)', @small_text.bytesize) { XZ.compress(@small_text, level: 1) }
      measure('XZ.decompress (4 KiB text)', @small_text.bytesize) { XZ.decompress(@small_comp) }
      measure('XZ.compress (1 MiB text, lvl 1)', @text_1m.bytesize) { XZ.compress(@text_1m, level: 1) }
      measure('XZ.decompress (1 MiB text)', @text_1m.bytesize) { XZ.decompress(@text_1m_comp) }
    end

    def run_stream_and_file_benchmarks
      measure('XZ.compress_stream block (1 MiB)', @text_1m.bytesize) do
        XZ.compress_stream(StringIO.new(@text_1m), level: 1) { |_| nil }
      end
      measure('XZ.decompress_stream block (1 MiB)', @text_1m.bytesize) do
        XZ.decompress_stream(StringIO.new(@text_1m_comp)) { |_| nil }
      end
      measure('XZ.compress_file (1 MiB, lvl 1)', @text_1m.bytesize) { XZ.compress_file(@file_in, @file_out, level: 1) }
      measure('XZ.decompress_file (1 MiB)', @text_1m.bytesize) { XZ.decompress_file(@file_xz, @file_out) }
    end

    def run_reader_benchmarks
      measure('StreamReader#read full (1 MiB)', @text_1m.bytesize) { Workloads.read_full(@text_1m_comp) }
      measure('StreamReader#read(4096) (1 MiB)', @text_1m.bytesize) { Workloads.read_chunked(@text_1m_comp, 4096) }
      [
        ['StreamReader#each_line (20k lines)', @lines_20k.bytesize, @lines_20k_comp, :each_line],
        ['StreamReader#each_byte (100 KiB)', @utf8_100k.bytesize, @utf8_100k_comp, :each_byte],
        ['StreamReader#each_char (100 KiB UTF-8)', @utf8_100k.bytesize, @utf8_100k_comp, :each_char]
      ].each { |label, size, comp, meth| measure(label, size) { Workloads.read_enum(comp, meth) } }
    end

    def run_writer_benchmarks
      measure('StreamWriter#write chunks (1 MiB)', @text_1m.bytesize) { Workloads.write_chunked(@text_1m, 8192) }
      lines = @lines_20k.lines(chomp: true)
      measure('StreamWriter#puts (20k lines)', @lines_20k.bytesize) { Workloads.write_lines(lines) }
    end

    def measure(name, payload_bytes, &)
      yield # warmup
      GC.start
      iterations, elapsed, allocs = sample_iterations(&)
      avg_s = elapsed / iterations
      @results[name] = {
        'iterations' => iterations, 'avg_ms' => (avg_s * 1000.0).round(3),
        'mb_per_s' => ((payload_bytes / MIB) / avg_s).round(2), 'allocs_per_op' => (allocs / iterations)
      }
    end

    def sample_iterations
      iterations = 0
      alloc_before = GC.stat(:total_allocated_objects)
      t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      loop do
        yield
        iterations += 1
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
        break [iterations, elapsed, GC.stat(:total_allocated_objects) - alloc_before] if elapsed >= @min_time
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = { min_time: 0.4, save: nil, compare: nil }
  OptionParser.new do |opts|
    opts.banner = 'Usage: ruby benchmark/run.rb [options]'
    opts.on('-t', '--time SECONDS', Float, 'Minimum seconds per benchmark') { |v| options[:min_time] = v }
    opts.on('-s', '--save PATH', String, 'Save results as JSON baseline') { |v| options[:save] = v }
    opts.on('-c', '--compare PATH', String, 'Compare against a saved baseline') { |v| options[:compare] = v }
  end.parse!

  results = XZBench::Suite.new(min_time: options[:min_time]).run_all
  baseline = options[:compare] ? JSON.parse(File.read(options[:compare])) : nil
  XZBench::Reporter.print_table(results, baseline)
  if options[:save]
    XZBench::Reporter.save(options[:save], results)
    puts "\nSaved baseline to #{options[:save]}"
  end
end
