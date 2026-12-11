GEMFILE = File.join(__dir__, "Gemfile")
CACHE_DIR = File.join(__dir__, "test/cache/picoruby")

def picoruby_source
  File.join(CACHE_DIR, Bundler::Picoruby::PICORUBY_REVISION)
end

def picoruby_binary
  source = picoruby_source
  binary = Bundler::Picoruby.built_binary(source)
  unless Rake::Task.task_defined?(binary)
    sources = Dir.glob(File.join(@bundler_picoruby.full_gem_path, "mrbgems/**/*")).select { |path| File.file?(path) }
    file(binary => [Bundler::Picoruby::BUILD_CONFIG, *sources]) do
      Bundler::Picoruby.build(source) or abort("picoruby: build of PicoRuby #{Bundler::Picoruby::PICORUBY_REVISION} failed")
      touch binary
    end
  end
  Rake::Task[binary].invoke
  binary
end

task test: ["test:polyfillability"]

task :bundler_picoruby do
  sh({ "BUNDLE_GEMFILE" => GEMFILE }, "bundle", "install", "--quiet")
  require "bundler"
  ENV["BUNDLE_GEMFILE"] = GEMFILE
  @bundler_picoruby = Bundler.definition.specs["bundler-picoruby"].first
  ENV.delete("BUNDLE_GEMFILE")
  $LOAD_PATH.unshift(*@bundler_picoruby.full_require_paths)
  require "bundler/picoruby"
end

namespace :picoruby do
  task clean: :bundler_picoruby do
    Dir.glob(File.join(CACHE_DIR, "*")).each { |dir| rm_rf dir unless dir == picoruby_source }
  end
end

namespace :test do
  task polyfillability: :bundler_picoruby do
    ENV["PICORUBY"] ||= picoruby_binary
    ruby File.join(__dir__, "test/polyfillability/run.rb")
  end
end
