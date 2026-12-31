# frozen_string_literal: true

require_relative '../lib/xz'

require 'tempfile'
require 'minitest/autorun'

# This is the absolute path to the test/ directory.
TEST_DIR = Pathname.new(__FILE__).dirname
