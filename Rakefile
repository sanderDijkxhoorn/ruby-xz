# frozen_string_literal: true

require 'bundler/setup'
require 'rake/testtask'
require 'bundler/gem_tasks'

# Linting
begin
  require 'rubocop/rake_task'

  RuboCop::RakeTask.new(:rubocop) do |task|
    task.options = ['--format', 'simple']
  end
rescue LoadError
  desc 'rubocop (not installed)'
  task :rubocop do
    warn 'rubocop is not installed; run `bundle install`'
  end
end

# Testing
Rake::TestTask.new(:test) do |t|
  t.libs << 'lib' << 'test'
  t.test_files = FileList['test/test_*.rb']
  t.warning = true
  t.verbose = true
end

# Benchmarking
desc 'Run performance benchmarks (SAVE=path COMPARE=path TIME=sec)'
task :bench do
  args = [File.expand_path('benchmark/run.rb', __dir__)]
  args.push('--save', ENV['SAVE']) if ENV['SAVE']
  args.push('--compare', ENV['COMPARE']) if ENV['COMPARE']
  args.push('--time', ENV['TIME']) if ENV['TIME']
  ruby(*args)
end

task default: %i[rubocop test]
