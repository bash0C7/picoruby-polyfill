require "open3"
require "rbconfig"
require "bundler"

ROOT = File.expand_path("..", __dir__)
SETUP_DIR = File.join(ROOT, "test/generated/polyfillability")
picoruby = ENV.fetch("PICORUBY", "picoruby")

ENV["BUNDLE_GEMFILE"] = File.join(ROOT, "Gemfile")
definition = Bundler.definition
specs = definition.specs
ENV.delete("BUNDLE_GEMFILE")
$LOAD_PATH.unshift(*specs["bundler-picoruby"].first.full_require_paths)
require "bundler/picoruby"
Bundler::Picoruby.write(SETUP_DIR, definition.dependencies, specs)

pico_env = {"PICO_LOAD_PATH" => $LOAD_PATH.join(":"), "PICO_SETUP" => File.join(SETUP_DIR, "setup.rb")}

ARGV.each do |script|
  c_out, c_err, = Open3.capture3(RbConfig.ruby, script)
  p_out, p_err, = Open3.capture3(pico_env, picoruby, script)
  c_lines = (c_out + c_err).lines(chomp: true)
  p_lines = (p_out + p_err).lines(chomp: true)
  puts "== #{script}"
  [c_lines.size, p_lines.size].max.times do |i|
    if c_lines[i] == p_lines[i]
      puts "same     #{c_lines[i]}"
    else
      puts "cruby    #{c_lines[i]}"
      puts "picoruby #{p_lines[i]}"
    end
  end
end
