# frozen_string_literal: true

require_relative 'lib/xz/version'

Gem::Specification.new do |spec|
  spec.name        = 'ruby-xz'
  spec.version     = XZ::VERSION
  spec.summary     = 'XZ compression via liblzma for Ruby, using fiddle.'
  spec.description = <<~DESCRIPTION
    These are simple Ruby bindings for the liblzma library
    (http://tukaani.org/xz/), which is best known for the
    extreme compression ratio its native XZ format achieves.
    Since fiddle is used to implement the bindings, no compilation
    is needed.
  DESCRIPTION
  spec.authors  = ['Sander Dijkxhoorn']
  spec.license  = 'MIT'
  spec.homepage = 'https://github.com/sanderDijkxhoorn/ruby-xz'

  spec.metadata['homepage_uri']          = spec.homepage
  spec.metadata['source_code_uri']       = spec.homepage
  spec.metadata['bug_tracker_uri']       = "#{spec.homepage}/issues"
  spec.metadata['changelog_uri']         = "#{spec.homepage}/blob/main/HISTORY.md"
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir['lib/**/*.rb'] + %w[README.md LICENSE AUTHORS CHANGELOG.md]

  spec.required_ruby_version = '>= 3.0'

  # Runtime dependency: fiddle is no longer a default gem since Ruby 4.0.
  spec.add_dependency 'fiddle', '>= 1.0'

  spec.add_development_dependency 'minitar', '~> 0.6'
  spec.add_development_dependency 'minitest', '~> 5.18'
  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rubocop', '~> 1.60'
  spec.add_development_dependency 'rubocop-minitest', '~> 0.35'
  spec.add_development_dependency 'rubocop-performance', '~> 1.21'
  spec.add_development_dependency 'rubocop-rake', '~> 0.6'
end
