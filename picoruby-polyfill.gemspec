Gem::Specification.new do |spec|
  spec.name = "picoruby-polyfill"
  spec.version = "0.1.0"
  spec.summary = "CRuby's standard library, C extensions and core behavior for PicoRuby, loaded by bundler-picoruby"
  spec.authors = ["bash0C7"]
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.4"
  spec.files = Dir["picoruby/lib/**/*.rb"]
  spec.metadata = { "picoruby_load_path" => "picoruby/lib", "picoruby_require" => "picoruby_polyfill" }
end
