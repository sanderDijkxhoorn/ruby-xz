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
  t.warning = false
  t.verbose = true
end

task default: %i[rubocop test]
