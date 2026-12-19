require_relative 'lib/xz/version'

GEMSPEC = Gem::Specification.new do |spec|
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
  spec.authors     = ['Sander Dijkxhoorn']

  spec.files = Dir['lib/**/*.rb'] + %w[README.md LICENSE AUTHORS]

  spec.required_ruby_version = '>= 4.0.10'
  spec.platform              = Gem::Platform::RUBY

  spec.add_development_dependency 'minitar', '~> 0.6'
  spec.add_dependency 'fiddle', '~> 1.1' # not bundled with Ruby 4
  spec.add_development_dependency 'minitest', '~> 5.14'
  spec.add_development_dependency 'rake', '~> 13.0'
end
