require_relative "check"
require "open3"
require "rbconfig"

JSON_VERSION = ENV.fetch("JSON_VERSION", "2.18.0")
CRUBY_PRELUDE = "gem \"json\", \"#{JSON_VERSION}\""
PICORUBY_PRELUDE = <<~'RUBY'
  setup = File.read(ENV["PICO_SETUP"]).lines.reject { |line| line.include?('require "rubygems"') }.join
  eval(setup)
RUBY

CHILD = <<~'RUBY'
  def show(label)
    puts "#{label}: #{yield.inspect}"
  rescue Exception => e
    puts "#{label}: #{e.class}: #{e.message}"
  end

  show("require json/common") { require "json/common" }
  show("require json/common again") { require "json/common" }
  show("require json/version") { require "json/version" }
  show("JSON::VERSION") { JSON::VERSION }
  show("JSON.parser") { JSON.parser }
  show("JSON.generator") { JSON.generator }
  show("JSON.state") { JSON.state }
  show("JSON::Parser") { JSON::Parser }
  show("JSON::State") { JSON::State }
  show("JSON.parse") { JSON.parse("[1]") }
  show("JSON.generate") { JSON.generate([1]) }
  show("JSON.create_id") { JSON.create_id }
  show("JSON::ParserError") { [JSON::ParserError.superclass, JSON::NestingError.superclass, JSON::GeneratorError.superclass] }
  show("JSON::Fragment") { JSON::Fragment.new("[1]").to_json }
  show("JSON::Coder") { JSON::Coder.name }
  show("JSON.dump") { JSON.dump([1]) }
  show("JSON.load") { JSON.load("[1]") }
  show("Kernel#JSON") { JSON("[1]") }
  show("require json/ext") { require "json/ext" }
  show("JSON.parser after json/ext") { JSON.parser }
  show("JSON.generator after json/ext") { JSON.generator }
  show("JSON.state after json/ext") { JSON.state }
  show("JSON.parse after json/ext") { JSON.parse('{"a":[1,2.5,null]}') }
  show("JSON.generate after json/ext") { JSON.generate({"a" => [1, 2.5, nil]}) }
  show("to_json after json/ext") { [1, "a", nil, [1]].map(&:to_json) }
  show("require json") { require "json" }
  show("require json again") { require "json" }
  show("JSON.pretty_generate after json") { JSON.pretty_generate([1]) }
RUBY

EXPECTED = [
  'require json/common: true',
  'require json/common again: false',
  'require json/version: false',
  'JSON::VERSION: "2.18.0"',
  'JSON.parser: nil',
  'JSON.generator: nil',
  'JSON.state: nil',
  'JSON::Parser: NameError: uninitialized constant JSON::Parser',
  'JSON::State: NameError: uninitialized constant JSON::State',
  'JSON.parse: NameError: uninitialized constant JSON::Parser',
  'JSON.generate: NameError: uninitialized constant JSON::State',
  'JSON.create_id: "json_class"',
  'JSON::ParserError: [JSON::JSONError, JSON::ParserError, JSON::JSONError]',
  'JSON::Fragment: "[1]"',
  'JSON::Coder: "JSON::Coder"',
  'JSON.dump: NameError: uninitialized constant JSON::State',
  'JSON.load: NameError: uninitialized constant JSON::Parser',
  'Kernel#JSON: NameError: uninitialized constant JSON::Parser',
  'require json/ext: true',
  'JSON.parser after json/ext: JSON::Ext::Parser',
  'JSON.generator after json/ext: JSON::Ext::Generator',
  'JSON.state after json/ext: JSON::Ext::Generator::State',
  'JSON.parse after json/ext: {"a" => [1, 2.5, nil]}',
  'JSON.generate after json/ext: "{\"a\":[1,2.5,null]}"',
  'to_json after json/ext: ["1", "\"a\"", "null", "[1]"]',
  'require json: true',
  'require json again: false',
  'JSON.pretty_generate after json: "[\n  1\n]"'
]

interpreter = RUBY_ENGINE == "ruby" ? RbConfig.ruby : ENV.fetch("PICORUBY", "picoruby")
prelude = RUBY_ENGINE == "ruby" ? CRUBY_PRELUDE : PICORUBY_PRELUDE
path = File.join(ENV["TMPDIR"] || "/tmp", "picoruby_polyfill_json_common_#{$$}.rb")
File.write(path, prelude + "\n" + CHILD)
begin
  out, status = Open3.capture2e(interpreter, path)
ensure
  File.delete(path)
end

lines = out.lines.map(&:chomp)
check("Kernel#require json/common alone runs the script to the end", true) { status.success? }
EXPECTED.each_with_index do |expected, i|
  label = "Kernel#require json/common alone prints #{expected[/\A[^:]+/]}"
  if JSON_VERSION == "2.18.0"
    check(label, expected) { lines[i] }
  else
    observe(label) { lines[i] }
  end
end
check("Kernel#require json/common alone prints nothing else", EXPECTED.size) { lines.size }

check_finish
