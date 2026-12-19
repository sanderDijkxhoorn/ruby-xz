require 'bundler/setup'
require "rake/testtask"
require 'bundler/gem_tasks'

# Testing
Rake::TestTask.new do |t|
  t.test_files = FileList["test/test_*.rb"]
  t.warning = true
end

task default: [:test]
