Gem::Specification.new do |spec|
  spec.name = "picoruby-polyfill"
  spec.version = "0.1.0"
  spec.summary = "Replacements for parts of CRuby's standard library and C extensions, and CRuby's core class behavior, for PicoRuby through bundler-picoruby"
  spec.authors = ["bash0C7"]
  spec.licenses = ["MIT", "MPL-2.0"]
  spec.required_ruby_version = ">= 3.4"
  spec.files = Dir["picoruby/lib/**/*.rb"] + %w[LICENSE LICENSE.MPL-2.0 LICENSE.prism README.md]
  spec.metadata = { "picoruby_load_path" => "picoruby/lib", "picoruby_require" => "picoruby_polyfill" }
end
