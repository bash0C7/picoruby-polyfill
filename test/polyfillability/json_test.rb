require_relative "check"
gem "json", ENV.fetch("JSON_VERSION", "2.18.0") if RUBY_ENGINE == "ruby"
require "json"
require "stringio"

DEFAULT_VERSION = JSON::VERSION == "2.18.0"
VERSION_NUMBERS = JSON::VERSION.split(".").map(&:to_i)

def since(*numbers)
  (VERSION_NUMBERS <=> numbers) >= 0
end

def verify(label, expected, &block)
  DEFAULT_VERSION ? check(label, expected, &block) : observe(label, &block)
end

def verify_raises(label, klass, message, &block)
  DEFAULT_VERSION ? check_raises(label, klass, message, &block) : observe(label, &block)
end

def verify_hex(label, expected, &block)
  DEFAULT_VERSION ? check(label, expected, &block) : observe(label) { block.call.unpack1("H*") }
end

LS = [0x2028].pack("U")
PS = [0x2029].pack("U")

class TestPoint
  attr_reader :x, :y

  def initialize(x, y)
    @x = x
    @y = y
  end

  def to_json(*args)
    {"x" => @x, "y" => @y}.to_json(*args)
  end

  def self.json_create(hash)
    new(hash["x"], hash["y"])
  end
end

class TestDecimal
  attr_reader :text

  def initialize(text)
    @text = text
  end
end

class TestHash < Hash
end

class TestArray < Array
end

class TestString < String
end

class TestObject
  def to_s
    "test-object"
  end
end

check("JSON.parse reads scalars", [nil, true, false, 0, -1, 12, 1.5, "a"]) do
  ["null", "true", "false", "0", "-1", "12", "1.5", "\"a\""].map { |s| JSON.parse(s) }
end
check("JSON.parse reads numbers", [0, 0, 123, -456, 1000.0, 1000.0, 0.0125, 1.0e+22, 5.0e-324, 12345678901234567890, -99999999999999999999, 1.5e+300]) do
  ["0", "-0", "123", "-456", "1E3", "1e+3", "1.25e-2", "1e22", "5e-324", "12345678901234567890", "-99999999999999999999", "1.5e300"].map { |s| JSON.parse(s) }
end
check("JSON.parse reads float edge cases", [-0.0, 0.1, 123456789.12345679, 0.30000000000000004, Float::INFINITY, -Float::INFINITY, 0.0]) do
  ["-0.0", "0.1", "123456789.123456789", "0.30000000000000004", "1e400", "-1e400", "1e-400"].map { |s| JSON.parse(s) }
end
check("JSON.parse reads strings with escapes", [34, 92, 47, 8, 12, 10, 13, 9]) { JSON.parse('"\\"\\\\\\/\\b\\f\\n\\r\\t"').bytes }
check("JSON.parse reads unicode escapes", "A\u{e9}\u{3042}\u{1F600}\u{1F600}") { JSON.parse('"\\u0041\\u00e9\\u3042\\ud83d\\ude00\\uD83D\\uDE00"') }
verify("JSON.parse reads a lone low surrogate as three bytes", [237, 176, 128, 120]) { JSON.parse('"\\udc00x"').bytes }
check("JSON.parse reads a NUL escape", [0]) { JSON.parse('"\\u0000"').bytes }
check("JSON.parse reads multibyte strings", ["あい😀", "é"]) { JSON.parse('["あい😀","é"]') }
check("JSON.parse reads arrays and objects", [[], {}, [1, [2, [3]]], {"a" => {"b" => [nil]}}]) do
  ["[]", "{}", "[1,[2,[3]]]", '{"a":{"b":[null]}}'].map { |s| JSON.parse(s) }
end
check("JSON.parse skips whitespace", [1, 2]) { JSON.parse(" \t\r\n[ 1 ,\n2 ] \n") }
verify("JSON.parse skips comments", [1, 2, 3]) { JSON.parse("[1, /* c */ 2, // x\n 3]") }
verify("JSON.parse reads a duplicated key as the last value", {"a" => 2}) { JSON.parse('{"a":1,"a":2}') }
check("JSON.parse returns frozen keys", true) { JSON.parse('{"a":1}').keys[0].frozen? }
check("JSON.parse returns unfrozen values by default", [false, false, false]) do
  r = JSON.parse('{"a":["b"]}')
  [r.frozen?, r["a"].frozen?, r["a"][0].frozen?]
end
check("JSON.parse returns UTF-8 strings from a binary source", ["あ", "UTF-8"]) do
  r = JSON.parse('["あ"]'.b)
  [r[0], r[0].encoding.to_s]
end
check("JSON.parse takes a source that answers to_str", [1]) do
  source = Object.new
  def source.to_str
    "[1]"
  end
  JSON.parse(source)
end
verify("JSON.parse takes nil options", [1]) { JSON.parse("[1]", nil) }
verify("JSON.parse ignores unknown and string-keyed options", [[1], [1]]) { [JSON.parse("[1]", foo: 1), JSON.parse("[1]", "max_nesting" => 0)] }
check_raises("JSON.parse raises TypeError for nil", TypeError, "no implicit conversion of nil into String") { JSON.parse(nil) }
check_raises("JSON.parse raises TypeError for an Integer", TypeError, "no implicit conversion of Integer into String") { JSON.parse(1) }
check_raises("JSON.parse raises TypeError for a Symbol", TypeError, "no implicit conversion of Symbol into String") { JSON.parse(:a) }

check("JSON.parse symbolize_names returns symbol keys", {a: {b: [{c: 1}]}}) { JSON.parse('{"a":{"b":[{"c":1}]}}', symbolize_names: true) }
check("JSON.parse freeze freezes every value", [true, true, true, true, true, true]) do
  r = JSON.parse('{"a":["b",{"c":"d"}]}', freeze: true)
  [r.frozen?, r["a"].frozen?, r["a"][0].frozen?, r["a"][1].frozen?, r["a"][1]["c"].frozen?, r.keys[0].frozen?]
end
check("JSON.parse allow_nan reads NaN and Infinity", ["NaN", "Infinity", "-Infinity"]) do
  JSON.parse("[NaN, Infinity, -Infinity]", allow_nan: true).map(&:to_s)
end
check_raises("JSON.parse raises for NaN by default", JSON::ParserError, "unexpected token 'NaN]' at line 1 column 2") { JSON.parse("[NaN]") }
check_raises("JSON.parse raises for Infinity by default", JSON::ParserError, "unexpected token 'Infinity' at line 1 column 1") { JSON.parse("Infinity") }
verify_raises("JSON.parse raises for -Infinity by default", JSON::ParserError, "unexpected token '-Infinity' at line 1 column 1") { JSON.parse("-Infinity") }
check("JSON.parse allow_trailing_comma reads trailing commas", [[1, 2], {"a" => 1}, [1], {"a" => 1}]) do
  [JSON.parse("[1,2,]", allow_trailing_comma: true), JSON.parse('{"a":1,}', allow_trailing_comma: true),
   JSON.parse("[1,\n]", allow_trailing_comma: true), JSON.parse('{"a":1 , }', allow_trailing_comma: true)]
end
check_raises("JSON.parse raises for a trailing comma by default", JSON::ParserError, "unexpected character: ']' at line 1 column 4") { JSON.parse("[1,]") }
check_raises("JSON.parse allow_trailing_comma still rejects a lone comma", JSON::ParserError, "unexpected character: ',]' at line 1 column 2") { JSON.parse("[,]", allow_trailing_comma: true) }
check("JSON.parse max_nesting allows the limit", [1]) { JSON.parse("[" * 100 + "1" + "]" * 100).flatten }
check_raises("JSON.parse max_nesting raises past the limit", JSON::NestingError, "nesting of 101 is too deep") { JSON.parse("[" * 101 + "1" + "]" * 101) }
check_raises("JSON.parse max_nesting raises for objects", JSON::NestingError, "nesting of 3 is too deep") { JSON.parse('{"a":{"a":{"a":1}}}', max_nesting: 2) }
check("JSON.parse max_nesting does not count empty containers", []) { JSON.parse("[" * 100 + "[]" + "]" * 100).flatten }
check("JSON.parse max_nesting false lifts the limit", [1]) { JSON.parse("[" * 150 + "1" + "]" * 150, max_nesting: false).flatten }
check("JSON.parse max_nesting 0 lifts the limit", [1]) { JSON.parse("[" * 150 + "1" + "]" * 150, max_nesting: 0).flatten }
check("JSON.parse allow_duplicate_key true keeps the last value", {"a" => 2}) { JSON.parse('{"a":1,"a":2}', allow_duplicate_key: true) }
check_raises("JSON.parse allow_duplicate_key false raises", JSON::ParserError, "duplicate key \"a\" at line 1 column 1") { JSON.parse('{"a":1,"a":2}', allow_duplicate_key: false) }
verify_raises("JSON.parse allow_duplicate_key false reports the object position", JSON::ParserError, "duplicate key \"a\" at line 1 column 2") do
  JSON.parse(%({"x":[1,\n {"a":1,"b":2,"a":2}]}), allow_duplicate_key: false)
end
check("JSON.parse allow_control_characters reads raw control characters", "a\nb\tc") { JSON.parse("\"a\nb\tc\"", allow_control_characters: true) }
check_raises("JSON.parse raises for raw control characters by default", JSON::ParserError, "invalid ASCII control character in string: \t\" at line 1 column 3") { JSON.parse("\"a\t\"") }
check("JSON.parse decimal_class builds floats through new", ["1.5", "3e2"]) do
  JSON.parse("[1.5, 2, 3e2]", decimal_class: TestDecimal).select { |v| TestDecimal === v }.map(&:text)
end
check("JSON.parse decimal_class keeps integers", 2) { JSON.parse("[1.5, 2]", decimal_class: TestDecimal)[1] }
check("JSON.parse decimal_class builds floats through try_convert", ["TC:1.5"]) do
  klass = Class.new { def self.try_convert(text); "TC:#{text}"; end }
  JSON.parse("[1.5]", decimal_class: klass)
end
check("JSON.parse decimal_class Float returns floats", [1.5]) { JSON.parse("[1.5]", decimal_class: Float) }
check("JSON.parse object_class builds objects", [TestHash, TestHash, {"b" => 1}]) do
  r = JSON.parse('{"a":{"b":1}}', object_class: TestHash)
  [r.class, r["a"].class, r["a"].to_h]
end
check("JSON.parse array_class builds arrays", [TestArray, TestArray, [1, [2]]]) do
  r = JSON.parse("[1,[2]]", array_class: TestArray)
  [r.class, r[1].class, r.to_a.map { |v| v.is_a?(Array) ? v.to_a : v }]
end
verify("JSON.parse create_additions calls json_create", [TestPoint, 1, 2]) do
  r = JSON.parse('{"json_class":"TestPoint","x":1,"y":2}', create_additions: true)
  [r.class, r.x, r.y]
end
check("JSON.parse create_additions false keeps the hash", {"json_class" => "TestPoint", "x" => 1, "y" => 2}) do
  JSON.parse('{"json_class":"TestPoint","x":1,"y":2}')
end
verify_raises("JSON.parse create_additions raises for an unknown class", ArgumentError, "can't get const NoSuchClass: uninitialized constant NoSuchClass") do
  JSON.parse('{"json_class":"NoSuchClass"}', create_additions: true)
end
verify_raises("JSON.parse create_additions raises with symbolize_names", ArgumentError, "options :symbolize_names and :create_additions cannot be  used in conjunction") do
  JSON.parse("{}", create_additions: true, symbolize_names: true)
end
check("JSON.parse on_load sees every value in order", ["a", 1, "b", [1, "b"], {"a" => [1, "b"]}]) do
  seen = []
  JSON.parse('{"a":[1,"b"]}', on_load: ->(v) { seen << v; v })
  seen
end
check("JSON.parse on_load replaces values", [2, 4, {"a" => 6}]) { JSON.parse('[1,2,{"a":3}]', on_load: ->(v) { v.is_a?(Integer) ? v * 2 : v }) }

check_raises("JSON.parse raises for an empty source", JSON::ParserError, "unexpected end of input at line 1 column 1") { JSON.parse("") }
check_raises("JSON.parse raises for a blank source", JSON::ParserError, "unexpected end of input at line 1 column 2") { JSON.parse(" ") }
check_raises("JSON.parse raises for a truncated literal", JSON::ParserError, "unexpected token 'nul' at line 1 column 1") { JSON.parse("nul") }
check_raises("JSON.parse raises for a bad literal", JSON::ParserError, "unexpected token 'tru]' at line 1 column 7") { JSON.parse("[\"a\", tru]") }
check_raises("JSON.parse raises for an unexpected character", JSON::ParserError, "unexpected character: 'x' at line 1 column 1") { JSON.parse("x") }
check_raises("JSON.parse raises for a single-quoted string", JSON::ParserError, "unexpected character: ''a'' at line 1 column 1") { JSON.parse("'a'") }
check_raises("JSON.parse raises for an unclosed array", JSON::ParserError, "unexpected end of input at line 1 column 2") { JSON.parse("[") }
check_raises("JSON.parse raises for a missing comma in an array", JSON::ParserError, "expected ',' or ']' after array value at line 1 column 4") { JSON.parse("[1 2]") }
check_raises("JSON.parse raises for an unclosed object", JSON::ParserError, "expected object key, got EOF at line 1 column 2") { JSON.parse("{") }
check_raises("JSON.parse raises for an unquoted key", JSON::ParserError, "expected object key, got 'a:1}' at line 1 column 2") { JSON.parse("{a:1}") }
check_raises("JSON.parse raises for a missing colon", JSON::ParserError, "expected ':' after object key at line 1 column 5") { JSON.parse('{"a"') }
check_raises("JSON.parse raises for a missing comma in an object", JSON::ParserError, "expected ',' or '}' after object value, got: '\"b\":2}' at line 1 column 8") { JSON.parse('{"a":1 "b":2}') }
check_raises("JSON.parse raises for a trailing comma in an object", JSON::ParserError, "expected object key, got: '}' at line 1 column 8") { JSON.parse('{"a":1,}') }
check_raises("JSON.parse raises for a missing colon after a later key", JSON::ParserError, "expected ':' after object key, got: '1}' at line 1 column 12") { JSON.parse('{"a":1,"b" 1}') }
check_raises("JSON.parse raises for an unterminated string", JSON::ParserError, "unexpected end of input, expected closing \" at line 1 column 5") { JSON.parse("\"abc") }
check_raises("JSON.parse raises for an invalid escape", JSON::ParserError, "invalid escape character in string: '\\x\"' at line 1 column 3") { JSON.parse("\"a\\x\"") }
check_raises("JSON.parse raises for a short unicode escape", JSON::ParserError, "incomplete unicode character escape sequence at '\\u12\"' at line 1 column 2") { JSON.parse("\"\\u12\"") }
check_raises("JSON.parse raises for a non-hex unicode escape", JSON::ParserError, "incomplete unicode character escape sequence at '\\u0/041\":1}' at line 1 column 7") { JSON.parse('{"k":"\\u0/041":1}') }
check_raises("JSON.parse raises for a lone high surrogate", JSON::ParserError, "incomplete surrogate pair at '\\ud800\"' at line 1 column 2") { JSON.parse("\"\\ud800\"") }
check_raises("JSON.parse raises for a bad surrogate pair", JSON::ParserError, "invalid surrogate pair at '\\ud800\\u0041\"' at line 1 column 2") { JSON.parse("\"\\ud800\\u0041\"") }
check_raises("JSON.parse raises for a leading zero", JSON::ParserError, "invalid number: '01' at line 1 column 1") { JSON.parse("01") }
check_raises("JSON.parse raises for a lone minus", JSON::ParserError, "invalid number: '-' at line 1 column 1") { JSON.parse("-") }
check_raises("JSON.parse raises for a fraction without digits", JSON::ParserError, "invalid number: '1.' at line 1 column 1") { JSON.parse("1.") }
check_raises("JSON.parse raises for an exponent without digits", JSON::ParserError, "invalid number: '1e+' at line 1 column 1") { JSON.parse("1e+") }
check_raises("JSON.parse raises for a leading dot", JSON::ParserError, "unexpected character: '.5' at line 1 column 1") { JSON.parse(".5") }
check_raises("JSON.parse raises for a leading plus", JSON::ParserError, "unexpected character: '+1' at line 1 column 1") { JSON.parse("+1") }
check_raises("JSON.parse raises for trailing tokens", JSON::ParserError, "unexpected token at end of stream '2' at line 1 column 3") { JSON.parse("1 2") }
verify_raises("JSON.parse raises for an unterminated comment", JSON::ParserError, "unterminated comment, expected closing '*/' at line 1 column 5") { JSON.parse("[1, /* abc") }
check_raises("JSON.parse raises for a lone slash", JSON::ParserError, "unexpected token '/x]' at line 1 column 4") { JSON.parse("[1 /x]") }
verify_raises("JSON.parse raises for a NUL byte", JSON::ParserError, "unexpected end of input at line 1 column 1") { JSON.parse("\x00") }
check_raises("JSON.parse cuts the error fragment at 32 bytes", JSON::ParserError, "unexpected character: 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx' at line 1 column 2") { JSON.parse("[" + "x" * 40 + "]") }
check_raises("JSON.parse cuts the error fragment before a split multibyte character", JSON::ParserError, "unexpected character: 'ああああああああああ' at line 1 column 2") { JSON.parse("[" + "あ" * 12 + "]") }
verify_raises("JSON.parse drops a trailing multibyte character from the fragment", JSON::ParserError, "unexpected character: '' at line 1 column 1") { JSON.parse("あ") }
verify_raises("JSON.parse counts lines before the previous newline", JSON::ParserError, "unexpected character: 'x]' at line 2 column 2") { JSON.parse("[1,\n 2,\n x]") }
verify("JSON::ParserError#line gives the line", 1) do
  begin
    JSON.parse("[1,\n x]")
  rescue JSON::ParserError => e
    e.line
  end
end
check("JSON::ParserError#column gives the column", 2) do
  begin
    JSON.parse("[1,\n x]")
  rescue JSON::ParserError => e
    e.column
  end
end
check("JSON::ParserError#line is nil for a NestingError", [nil, nil]) do
  begin
    JSON.parse("[[[1]]]", max_nesting: 2)
  rescue JSON::NestingError => e
    [e.line, e.column]
  end
end
check("JSON::ParserError#line is nil when built by hand", [nil, nil]) do
  e = JSON::ParserError.new("m")
  [e.line, e.column]
end
check("JSON::ParserError is a JSONError and NestingError is a ParserError", [JSON::JSONError, JSON::ParserError, StandardError]) do
  [JSON::ParserError.superclass, JSON::NestingError.superclass, JSON::JSONError.superclass]
end

check("JSON::Ext::ParserConfig#parse parses with the options it was built with", {a: 1}) { JSON::Ext::ParserConfig.new({symbolize_names: true}).parse('{"a":1}') }
check("JSON::Ext::ParserConfig#parse parses with a frozen config", {a: 1}) { JSON::Ext::ParserConfig.new({symbolize_names: true}).freeze.parse('{"a":1}') }
check("JSON::Ext::ParserConfig#parse takes nil options", [1]) { JSON::Ext::ParserConfig.new(nil).parse("[1]") }
check_raises("JSON::Ext::ParserConfig#parse raises TypeError for nil", TypeError, "no implicit conversion of nil into String") { JSON::Ext::ParserConfig.new({}).parse(nil) }
check_raises("JSON::Ext::ParserConfig#parse raises TypeError for a bad options object", TypeError, "wrong argument type Integer (expected Hash)") { JSON::Ext::ParserConfig.new(5) }
check_raises("JSON::Ext::ParserConfig#parse raises ArgumentError without a source", ArgumentError, "wrong number of arguments (given 0, expected 1)") { JSON::Ext::ParserConfig.new({}).parse }
check("JSON::Ext::Parser.parse parses a source with options", {a: 1}) { JSON::Ext::Parser.parse('{"a":1}', {symbolize_names: true}) }
check("JSON::Ext::Parser#parse parses its source", [1]) { JSON::Ext::Parser.new("[1]").parse }
check("JSON::Ext::Parser#source returns a copy of its source", ["[1]", false]) do
  source = "[1]"
  parser = JSON::Ext::Parser.new(source)
  [parser.source, parser.source.equal?(source)]
end
verify("JSON::ParserOptions.prepare wraps object_class and array_class in on_load", [true, true]) do
  opts = JSON::ParserOptions.prepare({object_class: TestHash, array_class: TestArray})
  [opts[:on_load].respond_to?(:call), opts.key?(:object_class)]
end
check("JSON.parser is JSON::Ext::Parser", JSON::Ext::Parser) { JSON.parser }
check("JSON.parser= replaces the parser constant", [JSON::Ext::Parser, JSON::Ext::Parser]) do
  original = JSON.parser
  JSON.parser = original
  [JSON.parser, JSON::Parser]
end

check("JSON.parse! reads NaN and deeply nested arrays", ["NaN", []]) { [JSON.parse!("[NaN, 1]").first.to_s, JSON.parse!("[" * 150 + "]" * 150).flatten] }
check("JSON.load reads a document", [[1], nil, nil, nil, ["NaN"]]) do
  [JSON.load("[1]"), JSON.load(nil), JSON.load(""), JSON.load("null"), JSON.load("[NaN]").map(&:to_s)]
end
check("JSON.load takes an IO", [1]) { JSON.load(StringIO.new("[1]")) }
check("JSON.load calls a proc for every value", [1, 2, [2], [1, [2]]]) do
  seen = []
  JSON.load("[1,[2]]", ->(v) { seen << v; v })
  seen
end
verify("JSON.load creates objects from json_class by default", [TestPoint, 1, 2]) do
  r = JSON.load('{"json_class":"TestPoint","x":1,"y":2}')
  [r.class, r.x, r.y]
end
verify("JSON.unsafe_load creates objects from json_class", [TestPoint, 1, 2]) do
  r = JSON.unsafe_load('{"json_class":"TestPoint","x":1,"y":2}')
  [r.class, r.x, r.y]
end
verify("JSON.load_default_options is a hash", {allow_nan: true, allow_blank: true, create_additions: nil}) { JSON.load_default_options }
verify("JSON.load_default_options= replaces the defaults", [{allow_nan: false}, {allow_nan: true, allow_blank: true, create_additions: nil}]) do
  original = JSON.load_default_options
  JSON.load_default_options = {allow_nan: false}
  replaced = JSON.load_default_options
  JSON.load_default_options = original
  [replaced, JSON.load_default_options]
end
verify("JSON.unsafe_load_default_options is a hash", {max_nesting: false, allow_nan: true, allow_blank: true, create_additions: true}) { JSON.unsafe_load_default_options }
verify("JSON.unsafe_load_default_options= replaces the defaults", [{allow_nan: false}, true]) do
  original = JSON.unsafe_load_default_options
  JSON.unsafe_load_default_options = {allow_nan: false}
  replaced = JSON.unsafe_load_default_options
  JSON.unsafe_load_default_options = original
  [replaced, JSON.unsafe_load_default_options == original]
end
verify("JSON.restore reads a document", [1]) { JSON.restore("[1]") }
check("JSON.[] parses a string and generates anything else", [[1], "[1]", "{\"a\":1}"]) { [JSON["[1]"], JSON[[1]], JSON[{"a" => 1}]] }
check("Kernel#JSON parses a string and generates anything else", [[1], "[1]", 1]) { [JSON("[1]"), JSON([1]), JSON("1", symbolize_names: true)] }
check("JSON.load_file reads a file", {"a" => 1}) do
  path = File.join(ENV["TMPDIR"] || "/tmp", "picoruby_polyfill_json_#{$$}.json")
  File.write(path, '{"a":1}')
  begin
    JSON.load_file(path)
  ensure
    File.delete(path)
  end
end
check("JSON.load_file! reads a file with options", {a: 1}) do
  path = File.join(ENV["TMPDIR"] || "/tmp", "picoruby_polyfill_json_#{$$}.json")
  File.write(path, '{"a":1}')
  begin
    JSON.load_file!(path, symbolize_names: true)
  ensure
    File.delete(path)
  end
end
verify("JSON.create_id defaults to json_class", "json_class") { JSON.create_id }
verify("JSON.create_id= sets the id for the current thread", ["x", "json_class"]) do
  JSON.create_id = "x"
  second = JSON.create_id
  JSON.create_id = "json_class"
  [second, JSON.create_id]
end

verify("JSON.deprecation_warning is silent unless deprecation warnings are on", nil) { JSON.deprecation_warning("test message") }
check("Kernel#require does not load json features a second time", [false, false, false, false]) { [require("json"), require("json/common"), require("json/version"), require("json/ext")] }

check("JSON.generate writes scalars", ["null", "true", "false", "\"s\"", "1"]) { [nil, true, false, "s", 1].map { |v| JSON.generate(v) } }
check("JSON.generate writes integers", "[0,-1,123,4611686018427387904,18446744073709551616,-1180591620717411303424]") do
  JSON.generate([0, -1, 123, 2**62, 2**64, -(2**70)])
end
check("JSON.generate writes floats the way fpconv does", ["1.0", "0.1", "1e+15", "1e+16", "1e+20", "1e+22", "9.999999999999999e+22", "1.2345678901234568e+17", "1.5e+300", "0.0001", "0.00001", "0.0000001", "1e-10", "0.0000123", "5e-324", "2.2250738585072014e-308", "1.7976931348623157e+308", "-0.0", "0.0", "100.0", "12345.678", "9.007199254740992e+15", "0.30000000000000004", "123456789.12345679", "100000.0", "1.2345678901234567e+19", "0.000025", "123456789012345.0"]) do
  [1.0, 0.1, 1e15, 1e16, 1e20, 1e22, 1e23, 123456789012345680.0, 1.5e300, 1e-4, 1e-5, 1e-7, 1e-10, 1.23e-5, 5e-324, 2.2250738585072014e-308, 1.7976931348623157e308, -0.0, 0.0, 100.0, 12345.678, 9007199254740993.0, 0.1 + 0.2, 123456789.123456789, 1.0e5, 12345678901234567890.0, 2.5e-5, 123456789012345.0].map { |f| JSON.generate(f) }
end
check_raises("JSON.generate raises for NaN", JSON::GeneratorError, "NaN not allowed in JSON") { JSON.generate(Float::NAN) }
check_raises("JSON.generate raises for Infinity", JSON::GeneratorError, "Infinity not allowed in JSON") { JSON.generate(Float::INFINITY) }
check_raises("JSON.generate raises for -Infinity", JSON::GeneratorError, "-Infinity not allowed in JSON") { JSON.generate([-Float::INFINITY]) }
check("JSON.generate allow_nan writes NaN and Infinity", ["NaN", "Infinity", "-Infinity"]) do
  [Float::NAN, Float::INFINITY, -Float::INFINITY].map { |f| JSON.generate(f, allow_nan: true) }
end
check("JSON.generate escapes strings", "[\"a\\\"b\\\\c/d\\b\\f\\n\\r\\t\\u0001\\u001f\x7f\",\"あ😀\",\"#{LS}#{PS}\",\"</script>\"]") do
  JSON.generate(["a\"b\\c/d\b\f\n\r\t\x01\x1f\x7f", "あ😀", "#{LS}#{PS}", "</script>"])
end
verify_hex("JSON.generate script_safe escapes slashes and line separators", "[\"a\\\"b\\\\c\\/d\\u2028\\u2029あ<\\/script>\"]") do
  JSON.generate(["a\"b\\c/d#{LS}#{PS}あ</script>"], script_safe: true)
end
verify("JSON.generate escape_slash is script_safe", "[\"a\\/b\"]") { JSON.generate(["a/b"], escape_slash: true) }
check("JSON.generate ascii_only escapes non-ASCII characters", "[\"\\u3042\\ud83d\\ude00\\u00e9\x7f\\u00ff\\u0100\\uffff\\ud800\\udc00\\udbff\\udfff\"]") do
  JSON.generate(["あ😀é\x7f\u{ff}\u{100}\u{ffff}\u{10000}\u{10ffff}"], ascii_only: true)
end
verify("JSON.generate ascii_only and script_safe combine", "[\"\\u3042\\/\\u2028\"]") { JSON.generate(["あ/#{LS}"], ascii_only: true, script_safe: true) }
check_raises("JSON.generate raises for invalid UTF-8", JSON::GeneratorError, "source sequence is illegal/malformed utf-8") { JSON.generate("a\xffb") }
check("JSON::GeneratorError#invalid_object is the offending string", "a\xffb".b) do
  begin
    JSON.generate("a\xffb")
  rescue JSON::GeneratorError => e
    e.invalid_object.b
  end
end
check("JSON::GeneratorError#detailed_message appends the invalid object", "NaN not allowed in JSON (JSON::GeneratorError)\nInvalid object: NaN") do
  begin
    JSON.generate(Float::NAN)
  rescue JSON::GeneratorError => e
    e.detailed_message
  end
end
check("JSON::GeneratorError#detailed_message is the message without an object", "m (JSON::GeneratorError)") { JSON::GeneratorError.new("m").detailed_message }
check("JSON::GeneratorError#invalid_object is set by the constructor", 5) { JSON::GeneratorError.new("m", 5).invalid_object }
check("JSON.generate writes ASCII-only binary strings", "\"abc\"") { JSON.generate("abc".b) }
check("JSON.generate writes symbols as strings", "[\"a\",\"b c\"]") { JSON.generate([:a, :"b c"]) }
check("JSON.generate writes hash keys through to_s", "{\"1\":2,\"a\":3,\"b\":4,\"\":5,\"1.5\":6,\"[1]\":7,\"test-object\":8}") do
  JSON.generate({1 => 2, :a => 3, "b" => 4, nil => 5, 1.5 => 6, [1] => 7, TestObject.new => 8})
end
check("JSON.generate writes string subclasses", "[\"x\",{\"k\":1}]") { JSON.generate([TestString.new("x"), {TestString.new("k") => 1}]) }
check("JSON.generate writes hash and array subclasses", "{\"a\":1}[1]") { JSON.generate(TestHash[{"a" => 1}.to_a].tap { |h| h["a"] = 1 }.merge("a" => 1)) + JSON.generate(TestArray.new([1])) }
check_raises("JSON.generate raises for a key whose to_s is not a String", TypeError, "can't convert Object to String (Object#to_s gives Integer)") do
  key = Object.new
  def key.to_s
    1
  end
  JSON.generate({key => 1})
end
verify("JSON.generate writes duplicate mixed keys by default", "{\"a\":1,\"a\":2}") { JSON.generate({"a" => 1, :a => 2}) }
check("JSON.generate allow_duplicate_key true writes duplicate mixed keys", "{\"a\":1,\"a\":2}") { JSON.generate({"a" => 1, :a => 2}, allow_duplicate_key: true) }
check_raises("JSON.generate allow_duplicate_key false raises", JSON::GeneratorError, "detected duplicate key \"a\" in {\"a\" => 1, a: 2}") { JSON.generate({"a" => 1, :a => 2}, allow_duplicate_key: false) }
check("JSON.generate writes mixed keys that do not collide", "{\"a\":1,\"b\":2}") { JSON.generate({"a" => 1, :b => 2}, allow_duplicate_key: false) }
check("JSON.generate writes nested structures", "{\"a\":[1,2,{\"b\":null}],\"c\":{},\"d\":[],\"e\":[[]]}") do
  JSON.generate({"a" => [1, 2, {"b" => nil}], "c" => {}, "d" => [], "e" => [[]]})
end
check("JSON.generate indent writes indents without newlines", "{  \"a\":[    1,    2]}") { JSON.generate({"a" => [1, 2]}, indent: "  ") }
check("JSON.generate object_nl writes newlines in objects", "{\n\"a\":[1,2],\n\"b\":1\n}") { JSON.generate({"a" => [1, 2], "b" => 1}, object_nl: "\n") }
check("JSON.generate array_nl writes newlines in arrays", "{\"a\":[\n1,\n2\n],\"b\":1}") { JSON.generate({"a" => [1, 2], "b" => 1}, array_nl: "\n") }
check("JSON.generate space writes a space after the colon", "{\"a\": [1,2],\"b\": 1}") { JSON.generate({"a" => [1, 2], "b" => 1}, space: " ") }
check("JSON.generate space_before writes a space before the colon", "{\"a\" :  [1,2],\"b\" :  1}") { JSON.generate({"a" => [1, 2], "b" => 1}, space_before: " ", space: "  ") }
check("JSON.generate takes all the layout options", "{\n\t\"a\"~: [\n\n\t\t1,\n\n\t\t2,\n\n\t\t{\n\t\t\t\"c\"~: []\n\t\t}\n\n\t],\n\t\"b\"~: 1\n}") do
  JSON.generate({"a" => [1, 2, {"c" => []}], "b" => 1}, indent: "\t", space: " ", space_before: "~", object_nl: "\n", array_nl: "\n\n")
end
check("JSON.generate ignores a nil indent", "[1]") { JSON.generate([1], indent: nil) }
check_raises("JSON.generate raises for a non-String indent", TypeError, "wrong argument type Integer (expected String)") { JSON.generate([1], indent: 1) }
verify_raises("JSON.generate max_nesting raises past the limit", JSON::NestingError, "nesting of 2 is too deep. Did you try to serialize objects with circular references?") { JSON.generate([[[1]]], max_nesting: 2) }
verify_raises("JSON.generate max_nesting raises for objects", JSON::NestingError, "nesting of 2 is too deep. Did you try to serialize objects with circular references?") { JSON.generate({"a" => {"b" => {"c" => 1}}}, max_nesting: 2) }
verify_raises("JSON.generate max_nesting counts empty containers", JSON::NestingError, "nesting of 2 is too deep. Did you try to serialize objects with circular references?") { JSON.generate([[[]]], max_nesting: 2) }
check("JSON.generate max_nesting allows the limit and lifts it with 0, false and nil", ["[[[1]]]", "[[[1]]]", "[[[1]]]", "[[[1]]]"]) do
  [JSON.generate([[[1]]], max_nesting: 3), JSON.generate([[[1]]], max_nesting: 0), JSON.generate([[[1]]], max_nesting: false), JSON.generate([[[1]]], max_nesting: nil)]
end
check("JSON.generate defaults to 100 levels of nesting", 200) do
  a = []
  99.times { a = [a] }
  JSON.generate(a).size
end
verify_raises("JSON.generate raises for 101 levels of nesting", JSON::NestingError, "nesting of 100 is too deep. Did you try to serialize objects with circular references?") do
  a = []
  100.times { a = [a] }
  JSON.generate(a)
end
verify_raises("JSON.generate raises for a circular array", JSON::NestingError, "nesting of 100 is too deep. Did you try to serialize objects with circular references?") do
  a = []
  a << a
  JSON.generate(a)
end
check("JSON.generate depth starts the indentation deeper", "[\n   1\n  ]") { JSON.generate([1], depth: 2, indent: " ", array_nl: "\n") }
check("JSON.generate calls to_json on other objects", "[\"custom\"]") do
  object = Object.new
  def object.to_json(*)
    "\"custom\""
  end
  JSON.generate([object])
end
check("JSON.generate passes a State to to_json", "[\"JSON::Ext::Generator::State\"]") do
  object = Object.new
  def object.to_json(*args)
    args.map { |a| a.class.name }.first.to_json
  end
  JSON.generate([object])
end
check("JSON.generate hands the depth to to_json", "[\n  {\n    \"x\": 1,\n    \"y\": 2\n  }\n]") { JSON.pretty_generate([TestPoint.new(1, 2)]) }
check_raises("JSON.generate raises when to_json takes no argument", ArgumentError, "wrong number of arguments (given 1, expected 0)") do
  object = Object.new
  def object.to_json
    "\"x\""
  end
  JSON.generate([object])
end
check_raises("JSON.generate raises when to_json returns a non-String", TypeError, "wrong argument type Integer (expected String)") do
  object = Object.new
  def object.to_json(*)
    1
  end
  JSON.generate([object])
end
check("JSON.generate writes other objects through to_s", ["\"test-object\"", "\"1970-01-01 00:00:00 UTC\"", "\"1..2\""]) do
  [JSON.generate(TestObject.new), JSON.generate(Time.at(0).utc), JSON.generate(1..2)]
end
check("JSON.generate writes to an IO", [true, "[1]"]) do
  io = StringIO.new
  r = JSON::State.new.generate([1], io)
  [r.equal?(io), io.string]
end
check_raises("JSON.generate raises TypeError for an IO in place of options", TypeError, "wrong argument type StringIO (expected Hash)") { JSON.generate({"a" => 1}, StringIO.new) }
check_raises("JSON.generate raises TypeError for non-Hash options", TypeError, "wrong argument type Integer (expected Hash)") { JSON.generate([1], 5) }
verify("JSON.generate ignores string-keyed and unknown options", ["[1]", "[1]"]) { [JSON.generate([1], "indent" => " "), JSON.generate([1], foo: 1)] }
check("JSON.generate takes a State as options", "{\n \"a\":1\n}") { JSON.generate({"a" => 1}, JSON::State.new(indent: " ", object_nl: "\n")) }
check("JSON.generate writes a Fragment as given", "[[1,2]]") { JSON.generate([JSON::Fragment.new("[1,2]")]) }
check("JSON.generate strict writes core types and symbols", "[1,\"a\",null,1.5,true,{\"a\":1},\"s\"]") { JSON.generate([1, "a", nil, 1.5, true, {"a" => 1}, :s], strict: true) }
check_raises("JSON.generate strict raises for other objects", JSON::GeneratorError, "Object not allowed in JSON") { JSON.generate([Object.new], strict: true) }
check_raises("JSON.generate strict raises for non-String keys", JSON::GeneratorError, "Integer not allowed as object key in JSON") { JSON.generate({1 => 2}, strict: true) }
check_raises("JSON.generate strict raises for a Time", JSON::GeneratorError, "Time not allowed in JSON") { JSON.generate(Time.at(0), strict: true) }
check("JSON.generate strict calls as_json with the object and a key flag", "[\"1970-01-01 00:00:00 UTC\"]") do
  JSON.generate([Time.at(0).utc], strict: true, as_json: ->(o, k) { o.to_s })
end
check("JSON.generate strict calls as_json for keys", "{\"[1, true]\":2}") { JSON.generate({1 => 2}, strict: true, as_json: ->(o, k) { [o, k].inspect }) }
check("JSON.generate strict calls as_json for NaN", "[\"nan\"]") { JSON.generate([Float::NAN], strict: true, as_json: ->(o, k) { "nan" }) }
check_raises("JSON.generate strict as_json arity", ArgumentError, "wrong number of arguments (given 2, expected 1)") { JSON.generate([Time.at(0).utc], strict: true, as_json: ->(o) { o.to_s }) }
check("JSON.pretty_generate writes nested layouts", "{\n  \"a\": [\n    1,\n    2,\n    {\n      \"b\": null\n    }\n  ],\n  \"c\": {},\n  \"d\": [],\n  \"e\": [\n    []\n  ],\n  \"f\": {\n    \"g\": {}\n  }\n}") do
  JSON.pretty_generate({"a" => [1, 2, {"b" => nil}], "c" => {}, "d" => [], "e" => [[]], "f" => {"g" => {}}})
end
check("JSON.pretty_generate writes scalars and empty containers", ["{}", "[]", "[\n  [],\n  {}\n]", "1", "\"a\"", "null"]) do
  [JSON.pretty_generate({}), JSON.pretty_generate([]), JSON.pretty_generate([[], {}]), JSON.pretty_generate(1), JSON.pretty_generate("a"), JSON.pretty_generate(nil)]
end
check("JSON.pretty_generate takes options that override the layout", "{\n\t\"a\": [\n\t\t1\n\t]\n}") { JSON.pretty_generate({"a" => [1]}, indent: "\t") }
check("JSON.pretty_generate takes a State", "{x\"a\":[xx1]}") { JSON.pretty_generate({"a" => [1]}, JSON::State.new(indent: "x")) }
check("JSON.pretty_generate takes an object that answers to_hash", "[\n 1\n]") do
  options = Object.new
  def options.to_hash
    {indent: " "}
  end
  JSON.pretty_generate([1], options)
end
check_raises("JSON.pretty_generate raises TypeError for non-Hash options", TypeError, "can't convert Integer into Hash") { JSON.pretty_generate([1], 5) }
verify("JSON.fast_generate generates like generate", "[1]") { JSON.fast_generate([1]) }
verify("JSON.unparse generates like generate", "[1]") { JSON.unparse([1]) }
verify("JSON.fast_unparse generates like generate", "[1]") { JSON.fast_unparse([1]) }
verify("JSON.pretty_unparse generates like pretty_generate", "[\n  1\n]") { JSON.pretty_unparse([1]) }
check("JSON.dump writes with allow_nan and no nesting limit", ["{\"a\":1}", "null", "\"x\"", "NaN", "[[[]]]"]) do
  [JSON.dump({"a" => 1}), JSON.dump(nil), JSON.dump("x"), JSON.dump(Float::NAN), JSON.dump([[[]]], 5)]
end
check("JSON.dump writes to an IO and returns it", [true, "{\"a\":1}"]) do
  io = StringIO.new
  r = JSON.dump({"a" => 1}, io)
  [r.equal?(io), io.string]
end
verify_raises("JSON.dump raises ArgumentError past the depth limit", ArgumentError, "exceed depth limit") { JSON.dump([[[1]]], 2) }
check("JSON.dump takes generate options", "{  \"a\":[\n    1\n  ]}") { JSON.dump({"a" => [1]}, indent: "  ", array_nl: "\n") }
check("JSON.dump takes options after an IO", "[\n 1,\n 2\n]") do
  io = StringIO.new
  JSON.dump([1, 2], io, indent: " ", array_nl: "\n")
  io.string
end
verify("JSON.dump_default_options is a hash", {max_nesting: false, allow_nan: true}) { JSON.dump_default_options }
verify("JSON.dump_default_options= replaces the defaults", [{allow_nan: false}, true]) do
  original = JSON.dump_default_options
  JSON.dump_default_options = {allow_nan: false}
  replaced = JSON.dump_default_options
  JSON.dump_default_options = original
  [replaced, JSON.dump_default_options == original]
end
check("JSON.generator is JSON::Ext::Generator", JSON::Ext::Generator) { JSON.generator }
check("JSON.generator= installs to_json on the core classes", ["[1]", "{\"a\":1}", "1", "1.5", "\"a\"", "true", "false", "null", "\"s\""]) do
  JSON.generator = JSON::Ext::Generator
  [[1].to_json, {"a" => 1}.to_json, 1.to_json, 1.5.to_json, "a".to_json, true.to_json, false.to_json, nil.to_json, :s.to_json]
end
check("JSON.state is JSON::Ext::Generator::State", [JSON::Ext::Generator::State, true]) { [JSON.state, JSON::State.equal?(JSON.state)] }
check("JSON.state= sets the state class", JSON::Ext::Generator::State) do
  original = JSON.state
  JSON.state = original
  JSON.state
end
verify("Kernel#j prints the generated JSON", "[1,{\"a\":NaN}]\n") do
  out = StringIO.new
  saved = $stdout
  $stdout = out
  begin
    j([1, {"a" => Float::NAN}])
  ensure
    $stdout = saved
  end
  out.string
end
verify("Kernel#jj prints the pretty JSON", "[\n  1,\n  NaN\n]\n") do
  out = StringIO.new
  saved = $stdout
  $stdout = out
  begin
    jj([1, Float::NAN])
  ensure
    $stdout = saved
  end
  out.string
end

check("JSON::Ext::Generator::GeneratorMethods::Object#to_json writes to_s as a string", ["\"test-object\"", "\"sym\""]) { [TestObject.new.to_json, :sym.to_json] }
check("JSON::Ext::Generator::GeneratorMethods::Hash#to_json writes a hash", ["{\"a\":1}", "{\n \"a\": 1\n}"]) do
  [{"a" => 1}.to_json, {"a" => 1}.to_json(indent: " ", space: " ", object_nl: "\n")]
end
check("JSON::Ext::Generator::GeneratorMethods::Array#to_json writes an array", ["[1,2]", "[\n 1,\n 2\n]"]) do
  [[1, 2].to_json, [1, 2].to_json(indent: " ", array_nl: "\n")]
end
check("JSON::Ext::Generator::GeneratorMethods::Integer#to_json writes an integer", ["1", "1180591620717411303424"]) { [1.to_json, (2**70).to_json] }
check("JSON::Ext::Generator::GeneratorMethods::Float#to_json writes a float", ["1.5", "9.999999999999999e+22", "NaN"]) { [1.5.to_json, 1e23.to_json, Float::NAN.to_json(allow_nan: true)] }
check_raises("JSON::Ext::Generator::GeneratorMethods::Float#to_json raises for NaN", JSON::GeneratorError, "NaN not allowed in JSON") { Float::NAN.to_json }
check("JSON::Ext::Generator::GeneratorMethods::String#to_json writes a string", ["\"a\\nb\"", "\"\\u3042\""]) { ["a\nb".to_json, "あ".to_json(ascii_only: true)] }
check("JSON::Ext::Generator::GeneratorMethods::TrueClass#to_json writes true", "true") { true.to_json }
check("JSON::Ext::Generator::GeneratorMethods::FalseClass#to_json writes false", "false") { false.to_json }
check("JSON::Ext::Generator::GeneratorMethods::NilClass#to_json writes null", "null") { nil.to_json }
check("JSON::Ext::Generator::GeneratorMethods::Hash#to_json takes a State or options", ["[\n 1,\n 2\n]", "[\n 1,\n 2\n]", "[1]", "[1]"]) do
  [[1, 2].to_json(JSON::State.new(indent: " ", array_nl: "\n")), [1, 2].to_json({indent: " ", array_nl: "\n"}), [1].to_json(5), [1].to_json(nil)]
end
check("JSON::Ext::Generator::GeneratorMethods::Array#to_json continues at the depth of the State", "[\n  1\n ]") { [1].to_json(JSON::State.new(indent: " ", array_nl: "\n", depth: 1)) }
verify_raises("JSON::Ext::Generator::GeneratorMethods::Object#to_json raises for two arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { 1.to_json(1, 2) }
verify_raises("JSON::Ext::Generator::GeneratorMethods::Hash#to_json raises for two arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { {}.to_json(1, 2) }

state = JSON::State.new
check("JSON::Ext::Generator::State#indent defaults to an empty frozen string", ["", true, "UTF-8"]) { [state.indent, state.indent.frozen?, state.indent.encoding.to_s] }
check("JSON::Ext::Generator::State#space defaults to an empty string", "") { state.space }
check("JSON::Ext::Generator::State#space_before defaults to an empty string", "") { state.space_before }
check("JSON::Ext::Generator::State#object_nl defaults to an empty string", "") { state.object_nl }
check("JSON::Ext::Generator::State#array_nl defaults to an empty string", "") { state.array_nl }
check("JSON::Ext::Generator::State#max_nesting defaults to 100", 100) { state.max_nesting }
check("JSON::Ext::Generator::State#depth defaults to 0", 0) { state.depth }
check("JSON::Ext::Generator::State#buffer_initial_length defaults to 1024", 1024) { state.buffer_initial_length }
check("JSON::Ext::Generator::State#allow_nan? defaults to false", false) { state.allow_nan? }
check("JSON::Ext::Generator::State#ascii_only? defaults to false", false) { state.ascii_only? }
check("JSON::Ext::Generator::State#script_safe defaults to false", false) { state.script_safe }
check("JSON::Ext::Generator::State#script_safe? defaults to false", false) { state.script_safe? }
verify("JSON::Ext::Generator::State#escape_slash defaults to false", false) { state.escape_slash }
verify("JSON::Ext::Generator::State#escape_slash? defaults to false", false) { state.escape_slash? }
check("JSON::Ext::Generator::State#strict defaults to false", false) { state.strict }
check("JSON::Ext::Generator::State#strict? defaults to false", false) { state.strict? }
check("JSON::Ext::Generator::State#check_circular? is true while max_nesting is set", [true, false]) { [state.check_circular?, JSON::State.new(max_nesting: 0).check_circular?] }
check("JSON::Ext::Generator::State#as_json defaults to false", false) { state.as_json }
verify("JSON::Ext::Generator::State#to_h lists the configuration", {indent: "", space: "", space_before: "", object_nl: "", array_nl: "", as_json: false, allow_nan: false, ascii_only: false, max_nesting: 100, script_safe: false, strict: false, depth: 0, buffer_initial_length: 1024}) { state.to_h }
verify("JSON::Ext::Generator::State#to_h reflects options", {indent: "  ", space: "", space_before: "", object_nl: "", array_nl: "", as_json: false, allow_nan: true, ascii_only: false, max_nesting: 5, script_safe: false, strict: false, depth: 0, buffer_initial_length: 1024}) do
  JSON::State.new(indent: "  ", max_nesting: 5, allow_nan: true).to_h
end
check("JSON::Ext::Generator::State#to_h includes allow_duplicate_key once set", true) { JSON::State.new(allow_duplicate_key: true).to_h[:allow_duplicate_key] }
check("JSON::Ext::Generator::State#to_hash is to_h", true) { state.to_hash == state.to_h }
check("JSON::Ext::Generator::State#indent= sets a frozen copy", ["x", true, "", ""]) do
  s = JSON::State.new
  text = +"x"
  s.indent = text
  r = [s.indent, s.indent.frozen?]
  s.indent = ""
  s.indent = nil
  r + [s.indent, JSON::State.new(indent: "").indent]
end
check("JSON::Ext::Generator::State#space= sets the space", "s") { s = JSON::State.new; s.space = "s"; s.space }
check("JSON::Ext::Generator::State#space_before= sets the space before", "s") { s = JSON::State.new; s.space_before = "s"; s.space_before }
check("JSON::Ext::Generator::State#object_nl= sets the object newline", "n") { s = JSON::State.new; s.object_nl = "n"; s.object_nl }
check("JSON::Ext::Generator::State#array_nl= sets the array newline", "n") { s = JSON::State.new; s.array_nl = "n"; s.array_nl }
check_raises("JSON::Ext::Generator::State#indent= raises for an Integer", TypeError, "wrong argument type Integer (expected String)") { JSON::State.new.indent = 1 }
check_raises("JSON::Ext::Generator::State#indent= raises for a Symbol", TypeError, "wrong argument type Symbol (expected String)") { JSON::State.new.indent = :a }
check("JSON::Ext::Generator::State#max_nesting= sets the nesting limit", [7, 0, 0]) do
  s = JSON::State.new
  s.max_nesting = 7
  r = [s.max_nesting]
  s.max_nesting = nil
  r << s.max_nesting
  s.max_nesting = false
  r << s.max_nesting
end
check("JSON::Ext::Generator::State#allow_nan= sets allow_nan", [true, true, false]) do
  s = JSON::State.new
  s.allow_nan = 1
  r = [s.allow_nan?]
  s.allow_nan = true
  r << s.allow_nan?
  s.allow_nan = nil
  r << s.allow_nan?
end
check("JSON::Ext::Generator::State#ascii_only= sets ascii_only", [true, false]) do
  s = JSON::State.new
  s.ascii_only = true
  r = [s.ascii_only?]
  s.ascii_only = false
  r << s.ascii_only?
end
verify("JSON::Ext::Generator::State#script_safe= sets script_safe and its aliases", [true, true, true, true, false]) do
  s = JSON::State.new
  s.script_safe = true
  r = [s.script_safe, s.script_safe?, s.escape_slash, s.escape_slash?]
  s.escape_slash = false
  r << s.script_safe
end
verify("JSON::Ext::Generator::State#escape_slash= sets script_safe", [true, true]) { s = JSON::State.new; s.escape_slash = true; [s.script_safe, s.escape_slash] }
check("JSON::Ext::Generator::State#strict= sets strict", [true, true, false]) do
  s = JSON::State.new
  s.strict = true
  r = [s.strict, s.strict?]
  s.strict = false
  r << s.strict
end
check("JSON::Ext::Generator::State#depth= sets the depth", [3, 0]) { s = JSON::State.new; s.depth = 3; r = [s.depth]; s.depth = nil; r << s.depth }
check("JSON::Ext::Generator::State#buffer_initial_length= sets the length and ignores zero", [10, 10]) do
  s = JSON::State.new
  s.buffer_initial_length = 10
  r = [s.buffer_initial_length]
  s.buffer_initial_length = 0
  r << s.buffer_initial_length
end
check_raises("JSON::Ext::Generator::State#buffer_initial_length= raises for a String", TypeError, "wrong argument type String (expected Integer)") { JSON::State.new(buffer_initial_length: "x") }
check("JSON::Ext::Generator::State#as_json= takes a Proc or an object with to_proc", [Proc, Proc]) do
  s = JSON::State.new
  s.as_json = ->(o, k) { o }
  r = [s.as_json.class]
  s.as_json = :to_s
  r << s.as_json.class
end
verify_raises("JSON::Ext::Generator::State#as_json= raises for nil", TypeError, "no implicit conversion of nil into Proc") { JSON::State.new.as_json = nil }

verify_raises("JSON::Ext::Generator::State#as_json= raises for an Integer", TypeError, "no implicit conversion of Integer into Proc") { JSON::State.new.as_json = 1 }
check("JSON::Ext::Generator::State#configure sets options and returns the state", [true, "z"]) do
  s = JSON::State.new
  [s.configure(indent: "z").equal?(s), s.indent]
end
check("JSON::Ext::Generator::State#merge is configure", [true, "q"]) do
  s = JSON::State.new
  [s.merge(space: "q").equal?(s), s.space]
end
check("JSON::Ext::Generator::State#configure takes an object with to_h", "w") do
  options = Object.new
  def options.to_h
    {indent: "w"}
  end
  JSON::State.new.configure(options).indent
end
check_raises("JSON::Ext::Generator::State#configure raises for an Integer", TypeError, "can't convert Integer into Hash") { JSON::State.new.configure(1) }
verify("JSON::Ext::Generator::State#[] reads a setting", ["x", "x", nil]) { s = JSON::State.new(indent: "x"); [s[:indent], s["indent"], s[:nope]] }
verify("JSON::Ext::Generator::State#[]= writes a setting or an instance variable", [1, "i", 1, [:@foo]]) do
  s = JSON::State.new
  s[:foo] = 1
  s[:indent] = "i"
  [s[:foo], s.indent, s.to_h[:foo], s.instance_variables]
end
check("JSON::Ext::Generator::State#generate generates with the state", ["{\n \"a\":1\n}", "{\n \"a\":1\n}"]) do
  s = JSON::State.new(indent: " ", object_nl: "\n")
  [s.generate({"a" => 1}), s.freeze.generate({"a" => 1})]
end
check_raises("JSON::Ext::Generator::State#generate raises without an object", ArgumentError, "wrong number of arguments (given 0, expected 1..2)") { JSON::State.new.generate }
check("JSON::Ext::Generator::State#dup copies the settings", ["x", "y", 7]) do
  s = JSON::State.new(indent: "x", max_nesting: 7)
  d = s.dup
  d.indent = "y"
  [s.indent, d.indent, d.max_nesting]
end
check("JSON::Ext::Generator::State#configure raises FrozenError on a frozen state", FrozenError) do
  begin
    JSON::State.new.freeze.indent = "x"
  rescue FrozenError => e
    e.class
  end
end
check("JSON::Ext::Generator::State.from_state returns a State, builds one from a Hash, and defaults otherwise", [true, "a", JSON::Ext::Generator::State, JSON::Ext::Generator::State]) do
  s = JSON::State.new
  [JSON::State.from_state(s).equal?(s), JSON::State.from_state({indent: "a"}).indent, JSON::State.from_state(nil).class, JSON::State.from_state(1).class]
end
check("JSON::Ext::Generator::State.generate generates with options", "[\n 1\n]") { JSON::State.generate([1], {indent: " ", array_nl: "\n"}, nil) }
check_raises("JSON::Ext::Generator::State.generate raises for non-Hash options", TypeError, "wrong argument type Integer (expected Hash)") { JSON::State.generate([1], 5, nil) }
check_raises("JSON::Ext::Generator::State.generate raises for the wrong arity", ArgumentError, "wrong number of arguments (given 1, expected 3)") { JSON::State.generate([1]) }

check("JSON::Fragment#json returns the text", "[1]") { JSON::Fragment.new("[1]").json }
check("JSON::Fragment#json= replaces the text", "2") { f = JSON::Fragment.new("1"); f.json = "2"; f.json }
check("JSON::Fragment#to_json returns the text as is", "x") { JSON::Fragment.new("x").to_json }
verify_raises("JSON::Fragment.new raises TypeError for a non-String", TypeError, " no implicit conversion of Integer into String") { JSON::Fragment.new(1) }

coder = JSON::Coder.new
check("JSON::Coder#dump generates JSON for core types", "[1,\"a\",null]") { coder.dump([1, "a", nil]) }
check("JSON::Coder#generate is dump", "[1]") { coder.generate([1]) }
check_raises("JSON::Coder#dump raises for other objects", JSON::GeneratorError, "Time not allowed in JSON") { coder.dump([Time.at(0)]) }
check("JSON::Coder#dump calls the block for other objects", "[1,\"1970-01-01 00:00:00 UTC\",\"a\",\"1..2\"]") do
  JSON::Coder.new { |o| o.to_s }.dump([1, Time.at(0).utc, :a, 1..2])
end
check("JSON::Coder#dump calls the block for keys with a key flag", "{\"[1, true]\":2}") { JSON::Coder.new { |o, k| [o, k].inspect }.dump({1 => 2}) }
check("JSON::Coder#dump writes to an IO", "[1]") { io = StringIO.new; coder.dump([1], io); io.string }
check("JSON::Coder#dump takes generate options", "[\n 1\n]") { JSON::Coder.new(indent: " ", array_nl: "\n").dump([1]) }
check("JSON::Coder#load parses a document", {"a" => [1, 2.5, "x", nil, true]}) { coder.load('{"a":[1,2.5,"x",null,true]}') }
check("JSON::Coder#parse is load", [1]) { coder.parse("[1]") }
check("JSON::Coder#load takes parse options", {a: 1}) { JSON::Coder.new(symbolize_names: true).load('{"a":1}') }
check("JSON::Coder#load_file reads a file", {"a" => 1}) do
  path = File.join(ENV["TMPDIR"] || "/tmp", "picoruby_polyfill_json_coder_#{$$}.json")
  File.write(path, '{"a":1}')
  begin
    coder.load_file(path)
  ensure
    File.delete(path)
  end
end

check("JSON.parse round trips what generate writes", true) do
  value = {"a" => [1, 2.5, "x\ny", nil, true, false, {"b" => "あ😀"}], "c" => {}, "d" => [], "e" => -1.5e-7, "f" => 12345678901234567890}
  JSON.parse(JSON.generate(value)) == value && JSON.parse(JSON.pretty_generate(value)) == value
end

if since(2, 19)
  observe("JSON::GeneratorMethods#to_json writes core types and falls back to to_s") do
    [[1, "a", nil, true, false, 1.5, [1], {"a" => 1}, :s].map(&:to_json), TestObject.new.to_json, [1, 2].to_json(indent: " ", array_nl: "\n"), 1.to_json(1, 2)]
  end
  observe("JSON::Ext::Generator::State#_generate_no_fallback generates without calling to_json on subclasses") do
    s = JSON::State.new(indent: " ", array_nl: "\n")
    [s._generate_no_fallback([1, TestString.new("x")]), s._generate_no_fallback(TestHash[[["a", 1]]])]
  end
  observe("JSON::Ext::Generator::State._generate_no_fallback generates from options") do
    [JSON::State._generate_no_fallback([1], {indent: " ", array_nl: "\n"}, nil), JSON::State._generate_no_fallback("a", nil, nil)]
  end
end

if since(3, 0)
  observe("JSON::ParserError#json_path locates the error in the document") do
    ['{"a":[1,{"b":x}]}', '[1,[2,3 4]]', '{"a":1,"a":2}', '{"a":{"b":1,"b":2}}', "[1, ", '{"a":', '{"a":1 "b":2}'].map do |source|
      begin
        JSON.parse(source)
      rescue JSON::ParserError => e
        [e.message, e.json_path]
      end
    end
  end
  observe("JSON::ParserError#json_path follows symbolized keys") do
    begin
      JSON.parse('{"a":{"b":x}}', symbolize_names: true)
    rescue JSON::ParserError => e
      e.json_path
    end
  end
  observe("JSON.parse allow_comments reads comments only when it is set") do
    [JSON.parse("[1, /* c */ 2, // x\n 3]", allow_comments: true), (JSON.parse("[1, /* c */ 2]") rescue [$!.class, $!.message]), (JSON.parse("[1] // c", allow_comments: false) rescue [$!.class, $!.message])]
  end
  observe("JSON.parse raises for unknown options") do
    [(JSON.parse("[1]", foo: 1) rescue [$!.class, $!.message]), (JSON.parse("[1]", foo: 1, bar: 2) rescue [$!.class, $!.message])]
  end
  observe("JSON.generate raises for unknown options") do
    [(JSON.generate([1], foo: 1) rescue [$!.class, $!.message]), (JSON.generate([1], foo: 1, bar: 2) rescue [$!.class, $!.message])]
  end
  observe("JSON::Ext::Generator::State#sort_keys defaults to false and takes true or a Proc") do
    s = JSON::State.new
    first = s.sort_keys
    s.sort_keys = true
    second = s.sort_keys.class
    s.sort_keys = ->(h) { h.sort.reverse.to_h }
    [first, second, JSON.generate({"b" => 1, "a" => 2, "c" => 3}, sort_keys: true), s.generate({"b" => 1, "a" => 2, "c" => 3}), (s.sort_keys = 1 rescue [$!.class, $!.message])]
  end
  observe("JSON::Ext::Generator::State#sort_keys= sorts keys of nested objects") do
    s = JSON::State.new(sort_keys: true)
    s.generate({"b" => {"z" => 1, "y" => 2}, "a" => [{"d" => 1, "c" => 2}]})
  end
  observe("JSON::Ext::Generator::State.default_sort_keys_proc= takes only a Proc") do
    [(JSON::State.default_sort_keys_proc = 1 rescue [$!.class, $!.message]), (JSON::State.default_sort_keys_proc = ->(h) { h.sort.to_h } rescue [$!.class, $!.message])]
  end
  observe("JSON.generate raises for mixed key types that collide unless allow_duplicate_key is set") do
    [(JSON.generate({"a" => 1, :a => 2}) rescue [$!.class, $!.message]), JSON.generate({"a" => 1, :a => 2}, allow_duplicate_key: true)]
  end
end

if since(3, 1)
  observe("JSON::Ext::Generator::State#rfc8785? is false by default") { JSON::State.new.rfc8785? }
  observe("JSON::Ext::Generator::State#rfc8785= writes numbers and sorts keys as RFC 8785 says") do
    s = JSON::State.new
    s.rfc8785 = true
    [s.rfc8785?, s.generate([1, 1.5, 1e21, 1e-7, -0.0, 100.0, 2**60, [0.1, 1e30]]), JSON.generate([0.1, 1e30, 123456789.125], rfc8785: true)]
  end
  observe("JSON::Ext::Generator::State#rfc8785= refuses layout options") do
    [(JSON::State.new(rfc8785: true, indent: " ") rescue [$!.class, $!.message]), (JSON.generate([1], rfc8785: true, allow_nan: true) rescue [$!.class, $!.message]), (s = JSON::State.new(indent: " "); s.rfc8785 = true; s.generate([1]) rescue [$!.class, $!.message])]
  end
  observe("JSON::Ext::Generator::State.rfc8785_number_formatter_proc= can be set once") do
    [(JSON::State.rfc8785_number_formatter_proc = 1 rescue [$!.class, $!.message]), (JSON::State.rfc8785_number_formatter_proc = ->(n) { n.to_s } rescue [$!.class, $!.message])]
  end
  observe("JSON::Ext::Generator::State.rfc8785_sort_keys_proc= can be set once") do
    [(JSON::State.rfc8785_sort_keys_proc = 1 rescue [$!.class, $!.message]), (JSON::State.rfc8785_sort_keys_proc = ->(h, a) { h } rescue [$!.class, $!.message])]
  end
end

check_finish
