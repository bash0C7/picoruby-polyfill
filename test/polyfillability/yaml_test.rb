require_relative "check"
require "yaml"
require "stringio"
require "set"

class YamlProbe
end

DOC = "a:\n  b: 1\n  c:\n    - x\n    - y\nd: text\n"
PLAIN = { "a" => { "b" => 1, "c" => ["x", "y"] }, "d" => "text" }
SYMBOLIZED = { a: { b: 1, c: ["x", "y"] }, d: "text" }

check("Psych is YAML", true) { Psych.equal?(YAML) }
check("Psych.unsafe_load reads a document", PLAIN) { Psych.unsafe_load(DOC) }
check("Psych.safe_load reads a document", PLAIN) { Psych.safe_load(DOC) }
check("Psych.safe_load with symbolize_names", SYMBOLIZED) { Psych.safe_load(DOC, symbolize_names: true) }
check("Psych.unsafe_load with symbolize_names", SYMBOLIZED) { Psych.unsafe_load(DOC, symbolize_names: true) }
check("Psych.safe_load with freeze", [true, true, true]) do
  loaded = Psych.safe_load(DOC, freeze: true)
  [loaded.frozen?, loaded["a"].frozen?, loaded["a"]["c"].frozen?]
end
check("Psych.safe_load of an empty document", [nil, :none]) { [Psych.safe_load(""), Psych.safe_load("  \n", fallback: :none)] }
check("Psych.unsafe_load of an empty document", false) { Psych.unsafe_load("") }
check("Psych.safe_dump round trips", { "a" => 1, "b" => [1, "x"] }) { Psych.safe_load(Psych.safe_dump({ "a" => 1, "b" => [1, "x"] })) }

TOP_LEVEL = ["1", "foo", "1.5", "true", "null", "~", "\"q\"", "'q'", "[1, 2]", "{a: 1}", "- x", "a: 1", "foo:bar", "--- foo\n", "---\na: 1\n", "--- 1\n...\n"]
TOP_LEVEL_VALUES = [1, "foo", 1.5, true, nil, nil, "q", "q", [1, 2], { "a" => 1 }, ["x"], { "a" => 1 }, "foo:bar", "foo", { "a" => 1 }, 1]
check("Psych.safe_load reads top-level scalars, flow collections and document markers", TOP_LEVEL_VALUES) { TOP_LEVEL.map { |doc| Psych.safe_load(doc) } }
check("Psych.load reads top-level scalars, flow collections and document markers", TOP_LEVEL_VALUES) { TOP_LEVEL.map { |doc| Psych.load(doc) } }
check("Psych.load with symbolize_names and freeze", [SYMBOLIZED, true]) do
  loaded = Psych.load(DOC, symbolize_names: true, freeze: true)
  [loaded, loaded.frozen?]
end
check("Psych.load of an empty document", [nil, :none]) { [Psych.load(""), Psych.load("", fallback: :none)] }

NESTED = [
  ["- a:\n  - b\n- c\n", [{ "a" => ["b"] }, "c"]],
  ["CHAPS:\n  - pa01.re:\n    - ch01.re\n    - ch02.re\n\nAPPENDIX:\n", { "CHAPS" => [{ "pa01.re" => ["ch01.re", "ch02.re"] }], "APPENDIX" => nil }],
  ["- a: 1\n  b: 2\n- c: 3\n", [{ "a" => 1, "b" => 2 }, { "c" => 3 }]],
  ["-   a: 1\n    b: 2\n", [{ "a" => 1, "b" => 2 }]],
  ["- a:\n    - b\n    - c\n  d: 1\n", [{ "a" => ["b", "c"], "d" => 1 }]],
  ["- a:\n  - b\n  d: 1\n", [{ "a" => ["b"], "d" => 1 }]],
  ["- a:\n    b:\n      - c\n- d\n", [{ "a" => { "b" => ["c"] } }, "d"]],
  ["a:\n- x\n- y\nb: 1\n", { "a" => ["x", "y"], "b" => 1 }],
  ["a: 1\nb:\n  - x\nc:\n  d:\n  - y\n", { "a" => 1, "b" => ["x"], "c" => { "d" => ["y"] } }],
  ["a:\n- b:\n  - c\n- d\n", { "a" => [{ "b" => ["c"] }, "d"] }],
  ["- - a\n  - b\n- - c\n", [["a", "b"], ["c"]]],
  ["- - - a\n    - b\n  - c\n- d\n", [[["a", "b"], "c"], "d"]],
  ["- - a:\n      - b\n", [[{ "a" => ["b"] }]]],
  ["k:\n  - a: 1\n    b: 2\n  - c: 3\n", { "k" => [{ "a" => 1, "b" => 2 }, { "c" => 3 }] }],
  ["k:\n  - - 1\n    - 2\n  - - 3\n", { "k" => [[1, 2], [3]] }],
  ["a:\n  b:\n    c:\n      d: 1\n    e: 2\n  f: 3\ng: 4\n", { "a" => { "b" => { "c" => { "d" => 1 }, "e" => 2 }, "f" => 3 }, "g" => 4 }],
  ["- {a: 1}\n- [x, y]\n- {}\n- []\n", [{ "a" => 1 }, ["x", "y"], {}, []]],
  ["\"a b\":\n  - 1\n'c':\n  - 2\n", { "a b" => [1], "c" => [2] }],
  ["- \"a\": 1\n  'b': 2\n", [{ "a" => 1, "b" => 2 }]],
  ["a:\n  -\n    b: 1\n  -\n    - 2\n", { "a" => [{ "b" => 1 }, [2]] }],
  ["x: &a\n  - 1\n  - 2\ny: *a\n", { "x" => [1, 2], "y" => [1, 2] }],
  ["base: &b\n  k: 1\nd:\n  <<: *b\n  j: 2\n", { "base" => { "k" => 1 }, "d" => { "k" => 1, "j" => 2 } }],
  ["- &a\n  k: 1\n- *a\n", [{ "k" => 1 }, { "k" => 1 }]]
]
NULLS = [
  ["PREDEF:\nCHAPS:\n  - ch01.re\n", { "PREDEF" => nil, "CHAPS" => ["ch01.re"] }],
  ["a: ~\nb: null\nc:\nd: \ne: # comment\n", { "a" => nil, "b" => nil, "c" => nil, "d" => nil, "e" => nil }],
  ["- \n- x\n-\n", [nil, "x", nil]],
  ["- ~\n- null\n- Null\n- NULL\n-\n", [nil, nil, nil, nil, nil]],
  ["- a:\n  b:\n  c:\n", [{ "a" => nil, "b" => nil, "c" => nil }]],
  ["- a:\n- b:\n", [{ "a" => nil }, { "b" => nil }]],
  ["a:\n  - x\n  -\n  - z\n", { "a" => ["x", nil, "z"] }],
  ["- a\n- b: \n  - c\n", ["a", { "b" => ["c"] }]]
]
SPACED = [
  ["a:\n\n  # c\n  b: 1\n\n  # d\n\n  c:\n\n    - x\n\n    # e\n    - y\n", { "a" => { "b" => 1, "c" => ["x", "y"] } }],
  ["- a: 1\n\n  # c\n  b: 2\n\n# d\n- c: 3\n", [{ "a" => 1, "b" => 2 }, { "c" => 3 }]],
  ["- a: 1 # c\n  b: 2 # d\n", [{ "a" => 1, "b" => 2 }]],
  ["# top\n- a # c\n# mid\n- b\n", ["a", "b"]]
]

check("Psych.safe_load reads block collections nested in sequences and mappings", NESTED.map { |_, value| value }) { NESTED.map { |doc, _| Psych.safe_load(doc, aliases: true) } }
check("Psych.safe_load reads empty values as nil", NULLS.map { |_, value| value }) { NULLS.map { |doc, _| Psych.safe_load(doc) } }
check("Psych.safe_load skips blank lines and comments between entries", SPACED.map { |_, value| value }) { SPACED.map { |doc, _| Psych.safe_load(doc) } }
check("Psych.unsafe_load reads nested block collections and empty values", (NESTED + NULLS).map { |_, value| value }) { (NESTED + NULLS).map { |doc, _| Psych.unsafe_load(doc) } }
check("Psych.load_stream reads nested block collections and empty values", [[{ "a" => ["b"] }, "c"], { "k" => nil }]) { Psych.load_stream("- a:\n  - b\n- c\n---\nk:\n") }

BLOCK_SCALARS = [
  ["a: |\n  x\n  y\n", { "a" => "x\ny\n" }],
  ["a: >\n  x\n  y\n\n  z\n", { "a" => "x y\nz\n" }],
  ["a: |-\n  x\n\n", { "a" => "x" }],
  ["a: |+\n  x\n\n\nb: 1\n", { "a" => "x\n\n\n", "b" => 1 }],
  ["a: >-\n  x\n  y\n", { "a" => "x y" }],
  ["a: >+\n  x\n\n", { "a" => "x\n\n" }],
  ["a: |2\n    x\n  y\n", { "a" => "  x\ny\n" }],
  ["a: |-2\n    x\n  y\n", { "a" => "  x\ny" }],
  ["a: >2-\n   x\n  y\n", { "a" => " x\ny" }],
  ["a: >\n  x\n    y\n  z\n", { "a" => "x\n  y\nz\n" }],
  ["a: >\n  x\n\n    y\n\n  z\n", { "a" => "x\n\n  y\n\nz\n" }],
  ["a: >\n  x\n\n\n  y\n", { "a" => "x\n\ny\n" }],
  ["a: >\n  x \n  y\n", { "a" => "x  y\n" }],
  ["a: |\n  # not a comment\n  x\n# a comment\nb: 1\n", { "a" => "# not a comment\nx\n", "b" => 1 }],
  ["- |\n  x\n- >-\n  y\n  z\n", ["x\n", "y z"]],
  ["- a: |\n    x\n  b: 1\n", [{ "a" => "x\n", "b" => 1 }]],
  ["- - |\n    x\n  - y\n", [["x\n", "y"]]],
  ["- |+\n  x\n\n- y\n", ["x\n\n", "y"]],
  ["--- |\n  x\n", "x\n"],
  ["|\n x\n", "x\n"],
  ["--- >\n  a\n  b\n", "a b\n"],
  ["|", ""],
  ["--- |-\n", ""],
  ["a: |\nb: 1\n", { "a" => "", "b" => 1 }],
  ["a: |+\n\nb: 1\n", { "a" => "\n", "b" => 1 }],
  ["a: >\n\n  x\n", { "a" => "\nx\n" }],
  ["a: |\n\n  x\n", { "a" => "\nx\n" }],
  ["a: | # c\n  x\n", { "a" => "x\n" }],
  ["a: |#c\n  x\n", { "a" => "x\n" }],
  ["a: |+# c\n  x\n", { "a" => "x\n" }],
  ["a: |#\n", { "a" => "" }],
  ["a:\n|\n x\n", { "a" => "x\n" }],
  ["-\n|\n x\n", ["x\n"]],
  ["a: |\n  x\n  \ty\n", { "a" => "x\n\ty\n" }],
  ["a: |\n  x", { "a" => "x" }],
  ["a: |\n  x\n     \n  y\n", { "a" => "x\n   \ny\n" }],
  ["a: |\n    x\n  \n    y\n", { "a" => "x\n\ny\n" }],
  ["a: |\n  x\ty\n", { "a" => "x\ty\n" }],
  ["a: |\r\n  x\r\n  y\r\n", { "a" => "x\ny\n" }],
  ["a: |\n  x\n\n\n", { "a" => "x\n" }],
  ["a: >\n  x\n  y\n\n\n", { "a" => "x y\n" }],
  ["a:\n  b: >\n    one\n    two\n  c: d\n", { "a" => { "b" => "one two\n", "c" => "d" } }],
  ["a:\n  b: |\n    x\n  c: 1\nd: 2\n", { "a" => { "b" => "x\n", "c" => 1 }, "d" => 2 }],
  ["key:\n  |\n   x\n", { "key" => "x\n" }],
  ["a: |\n  日本語\n  テキスト\n", { "a" => "日本語\nテキスト\n" }],
  ["a: &x |\n  t\nb: *x\n", { "a" => "t\n", "b" => "t\n" }]
]

check("Psych.safe_load reads literal and folded block scalars", BLOCK_SCALARS.map { |_, value| value }) { BLOCK_SCALARS.map { |doc, _| Psych.safe_load(doc, aliases: true) } }
check("Psych.unsafe_load reads literal and folded block scalars", BLOCK_SCALARS.map { |_, value| value }) { BLOCK_SCALARS.map { |doc, _| Psych.unsafe_load(doc) } }
check("Psych.load reads literal and folded block scalars", BLOCK_SCALARS.map { |_, value| value }) { BLOCK_SCALARS.map { |doc, _| Psych.load(doc, aliases: true) } }
check("Psych.safe_load raises SyntaxError for a tab where a block scalar expects indentation", Array.new(4, "Psych::SyntaxError")) do
  ["a: |\n\t\n", "a: |\n  x\n\t\n", "a: >\n  \tx\n  y\n", "a: |\n \t\n  x\n"].map do |doc|
    begin
      Psych.safe_load(doc)
      "no error"
    rescue StandardError => e
      e.class.name.sub("YAML::", "Psych::")
    end
  end
end
check("Psych.load_stream reads block scalars in each document", ["a\n", "b c\n"]) { Psych.load_stream("--- |\n  a\n--- >\n  b\n  c\n") }
check("Psych.load reads back the block scalars Psych.dump writes", [["x\ny", "x\ny\n", "x\ny\n\n", "  lead\nb", ("word " * 30).strip]]) do
  values = ["x\ny", "x\ny\n", "x\ny\n\n", "  lead\nb", ("word " * 30).strip]
  [Psych.load(Psych.dump(values, line_width: 30))]
end

check("Psych.load_stream splits on document markers", [[1, 2], ["foo", "bar"], [{ "a" => 1 }, { "b" => ["x"] }]]) do
  [Psych.load_stream("--- 1\n--- 2\n"), Psych.load_stream("--- foo\n...\n--- bar\n..."), Psych.load_stream("a: 1\n---\nb:\n  - x\n")]
end
check("Psych.load_stream of an empty stream", [[], :none]) { [Psych.load_stream(""), Psych.load_stream("", fallback: :none)] }
check("Psych.load_stream yields each document", [1, 2]) do
  list = []
  Psych.load_stream("--- 1\n--- 2\n") { |doc| list << doc }
  list
end
check("Psych.safe_load_stream splits on document markers", [[1, 2], []]) { [Psych.safe_load_stream("--- 1\n--- 2\n"), Psych.safe_load_stream("")] }
check("Psych.safe_load_stream yields each document and returns nil", [nil, [1, 2]]) do
  list = []
  [Psych.safe_load_stream("--- 1\n--- 2\n") { |doc| list << doc }, list]
end

check("Psych.to_json writes JSON", ["{\"a\": {\"b\": 1, \"c\": [\"x\", \"y\"]}, \"d\": \"text\"}\n", "[1, [2, {\"k\": false}]]\n", "{}\n", "[]\n"]) do
  [Psych.to_json(PLAIN), Psych.to_json([1, [2, { "k" => false }]]), Psych.to_json({}), Psych.to_json([])]
end
check("Psych.to_json writes scalars", ["1\n", "1.5\n", "true\n", "null\n", "\"q\\\"\\n\"\n"]) do
  [Psych.to_json(1), Psych.to_json(1.5), Psych.to_json(true), Psych.to_json(nil), Psych.to_json("q\"\n")]
end

path = File.join(Dir.pwd, "yaml_test_probe.tmp")
File.write(path, DOC)
check("Psych.load_file", PLAIN) { Psych.load_file(path) }
check("Psych.safe_load_file", ["text", SYMBOLIZED]) { [Psych.safe_load_file(path)["d"], Psych.safe_load_file(path, symbolize_names: true)] }
check("Psych.unsafe_load_file", SYMBOLIZED) { Psych.unsafe_load_file(path, symbolize_names: true, freeze: true) }
File.delete(path)

check("Psych.load_tags", {}) { Psych.load_tags }
check("Psych.dump_tags", {}) { Psych.dump_tags }
check("Psych.domain_types", {}) { Psych.domain_types }
check("Psych.add_tag", [{ "!probe" => "YamlProbe" }, { YamlProbe => "!probe" }]) do
  Psych.add_tag("!probe", YamlProbe)
  [Psych.load_tags, Psych.dump_tags]
end
check("Psych.load_tags=", { "!x" => "X" }) do
  Psych.load_tags = { "!x" => "X" }
  Psych.load_tags
end
check("Psych.dump_tags=", { YamlProbe => "!y" }) do
  Psych.dump_tags = { YamlProbe => "!y" }
  Psych.dump_tags
end
check("Psych.domain_types=", ["tag:z"]) do
  Psych.domain_types = { "tag:z" => [] }
  Psych.domain_types.keys
end
Psych.domain_types = {}
check("Psych.add_builtin_type", [["tag:yaml.org,2002:probe"], ["tag:yaml.org,2002:probe"]]) do
  Psych.add_builtin_type("probe") { |tag, value| value }
  [Psych.domain_types.keys, Psych.domain_types.values.map(&:first)]
end
check("Psych.add_domain_type", [["tag:yaml.org,2002:probe", "tag:example.com,2002:probe2", "tag:probe2"], ["tag:yaml.org,2002:probe", "tag:example.com,2002:probe2", "tag:example.com,2002:probe2"]]) do
  Psych.add_domain_type("example.com,2002", "probe2") { |tag, value| value }
  [Psych.domain_types.keys, Psych.domain_types.values.map(&:first)]
end
check("Psych.remove_type", ["tag:yaml.org,2002:probe", "tag:example.com,2002:probe2"]) do
  Psych.remove_type("tag:probe2")
  Psych.domain_types.keys
end
check("Psych.config holds the tag tables", [true, true, true]) do
  config = Psych.config
  [config.load_tags.equal?(Psych.load_tags), config.dump_tags.equal?(Psych.dump_tags), config.domain_types.equal?(Psych.domain_types)]
end
check("Psych.config setters change the tag tables", { "!c" => "C" }) do
  saved = Psych.load_tags
  Psych.config.load_tags = { "!c" => "C" }
  value = Psych.load_tags
  Psych.load_tags = saved
  value
end

class DumpPlain
  def initialize
    @a = 1
    @b = [1, 2]
    @c = {x: nil}
  end
end

class DumpChild < DumpPlain
end

DumpStruct = Struct.new(:a, :b)

class DumpString < String
end

class DumpArray < Array
end

class DumpHash < Hash
end

class DumpCoderMap
  def encode_with(coder)
    coder["k"] = 1
    coder["v"] = [self.class.name]
  end
end

class DumpCoderScalar
  def encode_with(coder)
    coder.represent_scalar("!x", "val")
  end
end

class DumpCoderSeq
  def encode_with(coder)
    coder.represent_seq("!s", [1, 2])
  end
end

class DumpCoderObject
  def encode_with(coder)
    coder.represent_object(nil, [1, 2])
  end
end

class DumpTagged
  yaml_tag "!dump_tagged"

  def initialize
    @v = 1
  end
end

dump_string = DumpString.new("iv")
dump_string.instance_variable_set(:@z, 1)
dump_array = DumpArray.new([1])
dump_array.instance_variable_set(:@q, 2)
dump_hash = DumpHash.new
dump_hash["a"] = 1
dump_hash_ivars = DumpHash.new
dump_hash_ivars["a"] = 1
dump_hash_ivars.instance_variable_set(:@w, 3)
shared_object = DumpPlain.new
shared_array = [1]
recursive = []
recursive << recursive

DUMP_OBJECT_CASES = [
  ["an object", -> { (DumpPlain.new).to_yaml }, "--- !ruby/object:DumpPlain\na: 1\nb:\n- 1\n- 2\nc:\n  :x:\n"],
  ["an object of a subclass", -> { (DumpChild.new).to_yaml }, "--- !ruby/object:DumpChild\na: 1\nb:\n- 1\n- 2\nc:\n  :x:\n"],
  ["a Struct", -> { (DumpStruct.new(1, 'x')).to_yaml }, "--- !ruby/struct:DumpStruct\na: 1\nb: x\n"],
  ["an anonymous Struct", -> { (Struct.new(:a).new(1)).to_yaml }, "--- !ruby/struct\na: 1\n"],
  ["a String subclass", -> { (DumpString.new('hello')).to_yaml }, "--- !ruby/string:DumpString hello\n"],
  ["a String subclass with instance variables", -> { (dump_string).to_yaml }, "--- !ruby/string:DumpString\nstr: iv\nz: 1\n"],
  ["an Array subclass", -> { (DumpArray.new([1, 2])).to_yaml }, "--- !ruby/array:DumpArray\n- 1\n- 2\n"],
  ["an Array subclass with instance variables", -> { (dump_array).to_yaml }, "--- !ruby/array:DumpArray\ninternal:\n- 1\nivars:\n  :@q: 2\n"],
  ["a Hash subclass", -> { (dump_hash).to_yaml }, "--- !ruby/hash:DumpHash\na: 1\n"],
  ["a Hash subclass with instance variables", -> { (dump_hash_ivars).to_yaml }, "--- !ruby/hash-with-ivars:DumpHash\nivars:\n  :@w: 3\nelements:\n  a: 1\n"],
  ["an object with encode_with writing a map", -> { (DumpCoderMap.new).to_yaml }, "--- !ruby/object:DumpCoderMap\nk: 1\nv:\n- DumpCoderMap\n"],
  ["an object with encode_with writing a scalar", -> { (DumpCoderScalar.new).to_yaml }, "--- !x val\n"],
  ["an object with encode_with writing a sequence", -> { (DumpCoderSeq.new).to_yaml }, "--- !s\n- 1\n- 2\n"],
  ["an object with encode_with writing an object", -> { (DumpCoderObject.new).to_yaml }, "---\n- 1\n- 2\n"],
  ["an object with a yaml_tag", -> { (DumpTagged.new).to_yaml }, "--- !dump_tagged\nv: 1\n"],
  ["a Class", -> { (DumpPlain).to_yaml }, "--- !ruby/class 'DumpPlain'\n"],
  ["a Module", -> { (Kernel).to_yaml }, "--- !ruby/module 'Kernel'\n"],
  ["an Array holding one object twice", -> { ([shared_object, shared_object]).to_yaml }, "---\n- &1 !ruby/object:DumpPlain\n  a: 1\n  b:\n  - 1\n  - 2\n  c:\n    :x:\n- *1\n"],
  ["a Hash holding one object twice", -> { ({a: shared_object, b: shared_object}).to_yaml }, "---\n:a: &1 !ruby/object:DumpPlain\n  a: 1\n  b:\n  - 1\n  - 2\n  c:\n    :x:\n:b: *1\n"],
  ["an Array holding one Array twice", -> { ([shared_array, shared_array, {a: shared_array}]).to_yaml }, "---\n- &1\n  - 1\n- *1\n- :a: *1\n"],
  ["an Array holding itself", -> { (recursive).to_yaml }, "--- &1\n- *1\n"],
  ["an Array of equal Strings", -> { (['str', 'str']).to_yaml }, "---\n- str\n- str\n"],
  ["a Time inside a Hash", -> { ({'a' => Time.utc(2020, 1, 1)}).to_yaml }, "---\na: 2020-01-01 00:00:00.000000000 Z\n"],
  ["a Date twice", -> { ([Date.new(2020, 1, 2), Date.new(2020, 1, 2)]).to_yaml }, "---\n- 2020-01-02\n- 2020-01-02\n"],
  ["an Exception", -> { (ArgumentError.new('x')).to_yaml }, "--- !ruby/exception:ArgumentError\nmessage: x\nbacktrace:\n"],
  ["a binary String", -> { ("abc".b).to_yaml }, "--- abc\n"],
  ["a binary String with high bytes", -> { ("\xff\xfe".b).to_yaml }, "--- !binary |-\n  //4=\n"],
  ["an Array with indentation 4", -> { ([[1, [2, {'a' => 3}]]]).to_yaml(indentation: 4) }, "---\n-   - 1\n    -   - 2\n        -   a: 3\n"],
  ["an Array with indentation 3", -> { ([[1, [2]]]).to_yaml(indentation: 3) }, "---\n-  - 1\n   -  - 2\n"],
  ["a Hash with indentation 4", -> { ({'a' => {'b' => [1, {'c' => 2}]}}).to_yaml(indentation: 4) }, "---\na:\n    b:\n    - 1\n    -   c: 2\n"],
  ["a multi-line string with indentation 4", -> { ({'a' => "x\ny"}).to_yaml(indentation: 4) }, "---\na: |-\n    x\n    y\n"],
  ["a root multi-line string with indentation 4", -> { ("x\ny").to_yaml(indentation: 4) }, "--- |-\n    x\n    y\n"],
  ["a long string with line_width 30", -> { (('word ' * 30).strip).to_yaml(line_width: 30) }, "--- >-\n  word word word word word word\n  word word word word word word\n  word word word word word word\n  word word word word word word\n  word word word word word word\n"],
  ["a long string with line_width -1", -> { (('word ' * 30).strip).to_yaml(line_width: -1) }, "--- word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word\n"],
  ["a Hash of a long string with line_width 30", -> { ({'k' => ('word ' * 30).strip}).to_yaml(line_width: 30) }, "---\nk: >-\n  word word word word word word\n  word word word word word word\n  word word word word word word\n  word word word word word word\n  word word word word word word\n"],
  ["a Hash with header", -> { ({'a' => 1}).to_yaml(header: true) }, "%YAML 1.1\n---\na: 1\n"],
  ["a Hash with Symbol keys and stringify_names", -> { ({a: {b: 1}}).to_yaml(stringify_names: true) }, "---\na:\n  b: 1\n"],
  ["a Hash with indentation 5 and line_width 30", -> { ({'a' => [{'b' => ('word ' * 10).strip}]}).to_yaml(indentation: 5, line_width: 30) }, "---\na:\n-    b: >-\n          word word word word word\n          word word word word word\n"],
]

DUMP_SCALARS = [
  ["nil", nil, "---\n"],
  ["an empty string", "", "--- ''\n"],
  ["true", true, "--- true\n"],
  ["false", false, "--- false\n"],
  ["an Integer", 42, "--- 42\n"],
  ["a negative Integer", -7, "--- -7\n"],
  ["a big Integer", 1000000000000000000000000000000, "--- 1000000000000000000000000000000\n"],
  ["a Float", 1.5, "--- 1.5\n"],
  ["a Float with an exponent", 1.0e+20, "--- 1.0e+20\n"],
  ["a small Float", 1.0e-05, "--- 1.0e-05\n"],
  ["NaN", Float::NAN, "--- .nan\n"],
  ["infinity", Float::INFINITY, "--- .inf\n"],
  ["negative infinity", -Float::INFINITY, "--- -.inf\n"],
  ["a plain string", "hello world", "--- hello world\n"],
  ["a string with a colon and a space", "a: b", "--- 'a: b'\n"],
  ["a string with a colon", "a:b", "--- a:b\n"],
  ["a string ending in a colon", "a:", "--- 'a:'\n"],
  ["a string with a space and a hash", "a #b", "--- 'a #b'\n"],
  ["a string starting with a hash", "#a", "--- \"#a\"\n"],
  ["a string with a leading space", " lead", "--- \" lead\"\n"],
  ["a string with a trailing space", "trail ", "--- 'trail '\n"],
  ["a string with a tab", "tab\there", "--- \"tab\\there\"\n"],
  ["a string with a newline at the end", "x\n", "--- 'x\n\n  '\n"],
  ["a string with two newlines at the end", "x\n\n", "--- \"x\\n\\n\"\n"],
  ["a string with a newline inside", "a\nb", "--- |-\n  a\n  b\n"],
  ["a string with a newline and a trailing newline", "a\nb\n", "--- |\n  a\n  b\n"],
  ["a string with blank lines at the end", "a\nb\n\n", "--- |+\n  a\n  b\n\n...\n"],
  ["a string with an indented second line", "a\n b", "--- |-\n  a\n   b\n"],
  ["a string with a leading space and a newline", "  lead\nb", "--- |2-\n    lead\n  b\n"],
  ["a string with carriage returns", "a\r\nb", "--- \"a\\r\\nb\"\n"],
  ["the string yes", "yes", "--- 'yes'\n"],
  ["the string no", "no", "--- 'no'\n"],
  ["the string true", "true", "--- 'true'\n"],
  ["the string null", "null", "--- 'null'\n"],
  ["the string tilde", "~", "--- \"~\"\n"],
  ["the string y", "y", "--- \"y\"\n"],
  ["the string n", "n", "--- \"n\"\n"],
  ["the string 1", "1", "--- '1'\n"],
  ["the string 1.5", "1.5", "--- '1.5'\n"],
  ["the string 1e3", "1e3", "--- 1e3\n"],
  ["the string 0x1f", "0x1f", "--- '0x1f'\n"],
  ["the string 017", "017", "--- '017'\n"],
  ["the string 09", "09", "--- '09'\n"],
  ["the string 1,000", "1,000", "--- '1,000'\n"],
  ["the string 1:30", "1:30", "--- '1:30'\n"],
  ["the string with a plus sign", "+1", "--- \"+1\"\n"],
  ["the string .5", ".5", "--- \".5\"\n"],
  ["the string .inf", ".inf", "--- \".inf\"\n"],
  ["the string .nan", ".nan", "--- \".nan\"\n"],
  ["a date string", "2020-01-02", "--- '2020-01-02'\n"],
  ["an invalid date string", "2020-02-30", "--- 2020-02-30\n"],
  ["a timestamp string", "2020-01-02 03:04:05", "--- '2020-01-02 03:04:05'\n"],
  ["an ISO timestamp string", "2020-01-02T03:04:05Z", "--- '2020-01-02T03:04:05Z'\n"],
  ["an invalid timestamp string", "2020-13-02T03:04:05Z", "--- 2020-13-02T03:04:05Z\n"],
  ["a string like a symbol", ":a", "--- \":a\"\n"],
  ["a string like a symbol with a quote", ":a\"", "--- ':a\"'\n"],
  ["the string <<", "<<", "--- !!str '<<'\n"],
  ["a string starting with a dash and a space", "- a", "--- \"- a\"\n"],
  ["a string starting with a question mark", "? a", "--- \"? a\"\n"],
  ["a string starting with a bang", "!a", "--- \"!a\"\n"],
  ["a string starting with an ampersand", "&a", "--- \"&a\"\n"],
  ["a string starting with an asterisk", "*a", "--- \"*a\"\n"],
  ["a string starting with a bracket", "[a]", "--- \"[a]\"\n"],
  ["a string starting with a brace", "{a}", "--- \"{a}\"\n"],
  ["a string starting with a pipe", "|", "--- \"|\"\n"],
  ["a string starting with a percent", "%a", "--- \"%a\"\n"],
  ["a string starting with an at sign", "@a", "--- \"@a\"\n"],
  ["a string with a quote inside", "a'b", "--- a'b\n"],
  ["a string with a double quote inside", "a\"b", "--- a\"b\n"],
  ["a string with a backslash", "a\\b", "--- a\\b\n"],
  ["a string of quotes", "'a'", "--- \"'a'\"\n"],
  ["the string ---", "---", "--- \"---\"\n"],
  ["the string ...", "...", "--- \"...\"\n"],
  ["a string with a comma", "a, b", "--- a, b\n"],
  ["a string with a control character", "a\u0000b", "--- \"a\\0b\"\n"],
  ["a string with a delete character", "a\u007Fb", "--- \"a\\x7Fb\"\n"],
  ["a string with a line separator", "a\u2028b", "--- 'a\u2028  b'\n"],
  ["a string with a no-break space", " x", "--- \" x\"\n"],
  ["a Japanese string", "日本語のテキスト", "--- 日本語のテキスト\n"],
  ["a Japanese string starting with a bracket", "「日本語」", "--- \"「日本語」\"\n"],
  ["a Japanese string starting with a mark", "※注意", "--- \"※注意\"\n"],
  ["a string with an accent", "é", "--- é\n"],
  ["a string with an emoji", "😀", "--- \"\\U0001F600\"\n"],
  ["a long plain string", "word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word", "--- word word word word word word word word word word word word word word word word\n  word word word word word word word word word word word word word word\n"],
  ["a long string with a trailing space", "word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word ", "--- 'word word word word word word word word word word word word word word word word\n  word word word word word word word word word word word word word word '\n"],
  ["a long Japanese string", "日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語", "--- 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語 日本語\n"],
  ["a long string without spaces", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "--- aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n"],
  ["a Symbol", :sym, "--- :sym\n"],
  ["a Symbol with a space", :"a b", "--- :a b\n"],
  ["an empty Symbol", :"", "--- !ruby/symbol\n"],
  ["a Symbol like a number", :"1", "--- :1\n"],
  ["a Date", Date.new(2020, 1, 2), "--- 2020-01-02\n"],
  ["a Time in UTC", Time.utc(2020, 1, 2, 3, 4, 5), "--- 2020-01-02 03:04:05.000000000 Z\n"],
  ["a Time with fractional seconds", Time.utc(2020, 1, 2, 3, 4, 5, 123456), "--- 2020-01-02 03:04:05.123456000 Z\n"],
  ["a Time with an offset", Time.new(2020, 1, 2, 3, 4, 5, "+09:00"), "--- 2020-01-02 03:04:05.000000000 +09:00\n"],
  ["a Range", (1..3), "--- !ruby/range\nbegin: 1\nend: 3\nexcl: false\n"],
  ["an exclusive Range", (1...3), "--- !ruby/range\nbegin: 1\nend: 3\nexcl: true\n"],
  ["a Regexp", /ab+c/i, "--- !ruby/regexp /ab+c/i\n"],
  ["a Rational", Rational(1, 3), "--- !ruby/object:Rational\ndenominator: 3\nnumerator: 1\n"],
  ["a Complex", Complex(1, 2), "--- !ruby/object:Complex\nreal: 1\nimage: 2\n"],
]
DUMP_CONTAINERS = [
  ["an empty Array", [], "--- []\n"],
  ["an empty Hash", {}, "--- {}\n"],
  ["an Array", [1, "a", nil], "---\n- 1\n- a\n-\n"],
  ["a nested Array", [[1, [2, 3]], [4]], "---\n- - 1\n  - - 2\n    - 3\n- - 4\n"],
  ["an Array with empty collections", [[], {}, [[]], {"a" => []}], "---\n- []\n- {}\n- - []\n- a: []\n"],
  ["a Hash", {"a" => 1, "b" => "x"}, "---\na: 1\nb: x\n"],
  ["a Hash with Symbol keys", {:a => 1, :b => {:c => [1, {:d => 2}]}}, "---\n:a: 1\n:b:\n  :c:\n  - 1\n  - :d: 2\n"],
  ["a Hash with a nil key", {nil => 1}, "---\n! '': 1\n"],
  ["a Hash with a nil value", {"a" => nil}, "---\na:\n"],
  ["a Hash with non-String keys", {true => false, 1 => 2, 1.5 => 2.5, :s => :t}, "---\ntrue: false\n1: 2\n1.5: 2.5\n:s: :t\n"],
  ["a Hash with an Array key", {[1, 2] => 3}, "---\n? - 1\n  - 2\n: 3\n"],
  ["a Hash with a Hash key", {{"a" => 1} => 3}, "---\n? a: 1\n: 3\n"],
  ["a Hash with empty collections as keys", {[] => 2, {} => 3}, "---\n[]: 2\n{}: 3\n"],
  ["a Hash with a multi-line key", {"a\nb" => 1}, "---\n? |-\n  a\n  b\n: 1\n"],
  ["a Hash with a long key", {"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" => 1}, "---\n? xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\n: 1\n"],
  ["a Hash with a key of 102 characters", {"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx y" => 1}, "---\nxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx y: 1\n"],
  ["a Hash with a string value", {"x" => "y"}, "---\nx: \"y\"\n"],
  ["a Hash with a multi-line value", {"a" => "x\ny\n"}, "---\na: |\n  x\n  y\n"],
  ["a Hash with a literal that keeps blank lines", {"a" => "x\ny\n\n"}, "---\na: |+\n  x\n  y\n\n...\n"],
  ["an Array with a literal that keeps blank lines", ["x\ny\n\n", "z"], "---\n- |+\n  x\n  y\n\n- z\n...\n"],
  ["a Hash with a long value", {"k" => "word word word word word word word word word word word word word word word word word word word word word word word word word word word word word word"}, "---\nk: word word word word word word word word word word word word word word word word\n  word word word word word word word word word word word word word word\n"],
  ["an Array of Hashes", [{"a" => 1, "b" => 2}, {"c" => 3}], "---\n- a: 1\n  b: 2\n- c: 3\n"],
  ["a Hash of Arrays", {"a" => [1, 2], "b" => [[3]]}, "---\na:\n- 1\n- 2\nb:\n- - 3\n"],
  ["a Hash with a Japanese value", {"title" => "日本語", "body" => "「引用」\n二行目"}, "---\ntitle: 日本語\nbody: |-\n  「引用」\n  二行目\n"],
  ["a Set", Set.new([1, "a"]), "--- !ruby/object:Set\nhash:\n  1: true\n  a: true\n"],
  ["an empty Set", Set.new([]), "--- !ruby/object:Set\nhash: {}\n"],
]

DUMP_SCALARS.each do |label, value, expected|
  check("Object#to_yaml of #{label}", expected) { value.to_yaml }
end
DUMP_CONTAINERS.each do |label, value, expected|
  check("Object#to_yaml of #{label}", expected) { value.to_yaml }
end
DUMP_OBJECT_CASES.each do |label, code, expected|
  check("Object#to_yaml of #{label}", expected) { code.call }
end
check("Object#to_yaml is a public method of every object", [true, true, true]) { [nil.respond_to?(:to_yaml), 1.respond_to?(:to_yaml), Object.new.respond_to?(:to_yaml)] }
check("Object#to_yaml is the same as Psych.dump", true) { { "a" => [1, nil] }.to_yaml == Psych.dump({ "a" => [1, nil] }) }
check("Object#to_yaml of a Hash with Symbol keys written by ruby-knowledge-db", "---\n:a: 1\n:b:\n- x\n- z\n") { { a: 1, b: ["x", "z"] }.to_yaml }
check("Object#to_yaml loads back through Psych.unsafe_load", [{ "a" => ["x", { "b" => 1 }], "c" => "d: e" }]) { [Psych.unsafe_load({ "a" => ["x", { "b" => 1 }], "c" => "d: e" }.to_yaml)] }

check("Psych.dump of a Hash", "---\na: 1\nb:\n- x\n- z\n") { Psych.dump({ "a" => 1, "b" => ["x", "z"] }) }
check("Psych.dump with an options Hash as the second argument", "---\na:\n    b: 1\n") { Psych.dump({ "a" => { "b" => 1 } }, indentation: 4) }
check("Psych.dump with an IO", ["---\na: 1\n", true]) do
  io = StringIO.new
  result = Psych.dump({ "a" => 1 }, io)
  [io.string, result.equal?(io)]
end
check("Psych.dump with an IO and options", ["--- >-\n  word word word word word word\n  word word word word word word\n  word word word word word word\n  word word word word word word\n  word word word word word word\n", true]) do
  io = StringIO.new
  result = Psych.dump(("word " * 30).strip, io, line_width: 30)
  [io.string, result.equal?(io)]
end
check("Psych.dump with a negative line_width other than -1", [ArgumentError, "Invalid line_width -2, must be non-negative or -1 for unlimited."]) do
  begin
    Psych.dump("x", line_width: -2)
  rescue ArgumentError => e
    [e.class, e.message]
  end
end
check("Psych.dump of an anonymous Class", [TypeError, true]) do
  begin
    Psych.dump(Class.new)
  rescue TypeError => e
    [e.class, e.message.start_with?("can't dump anonymous class: ")]
  end
end
check("Psych.dump returns what loads back", [[1, "a", nil, 1.5, true, :s, [2], { "k" => "v" }]]) do
  data = [1, "a", nil, 1.5, true, :s, [2], { "k" => "v" }]
  [Psych.unsafe_load(Psych.dump(data))]
end

check("Psych.safe_dump of plain data", "---\na: 1\nb:\n-\n- true\n- x\n") { Psych.safe_dump({ "a" => 1, "b" => [nil, true, "x"] }) }
check("Psych.safe_dump of a Symbol", ["Psych::DisallowedClass", "Tried to dump unspecified class: Symbol(:a)"]) do
  begin
    Psych.safe_dump(:a)
  rescue StandardError => e
    [e.class.name.sub("YAML::", "Psych::"), e.message]
  end
end
check("Psych.safe_dump of an object", ["Psych::DisallowedClass", "Tried to dump unspecified class: DumpPlain"]) do
  begin
    Psych.safe_dump(DumpPlain.new)
  rescue StandardError => e
    [e.class.name.sub("YAML::", "Psych::"), e.message]
  end
end
check("Psych.safe_dump with permitted_classes", "---\n:a: 1\n") { Psych.safe_dump({ a: 1 }, permitted_classes: [Symbol]) }
check("Psych.safe_dump with permitted_symbols", "---\n:a: 1\n") { Psych.safe_dump({ a: 1 }, permitted_symbols: [:a], permitted_classes: [Symbol]) }
check("Psych.safe_dump with stringify_names", "---\na: 1\n") { Psych.safe_dump({ a: 1 }, stringify_names: true) }
check("Psych.safe_dump of an aliased object", ["Psych::BadAlias", "Tried to dump an aliased object"]) do
  shared = [1]
  begin
    Psych.safe_dump([shared, shared])
  rescue StandardError => e
    [e.class.name.sub("YAML::", "Psych::"), e.message]
  end
end
check("Psych.safe_dump with aliases", "---\n- &1\n  - 1\n- *1\n") do
  shared = [1]
  Psych.safe_dump([shared, shared], aliases: true)
end
check("Psych.safe_dump with an IO", ["---\na: 1\n", true]) do
  io = StringIO.new
  result = Psych.safe_dump({ "a" => 1 }, io)
  [io.string, result.equal?(io)]
end

check("Psych.dump_stream writes one document for each object", "--- 1\n--- a\n---\n- 1\n---\n") { Psych.dump_stream(1, "a", [1], nil) }
check("Psych.dump_stream round trips through Psych.load_stream", [[1, "a", [1]]]) { [Psych.load_stream(Psych.dump_stream(1, "a", [1]))] }

check("Object.yaml_tag registers the tag", [{ DumpTagged => "!dump_tagged" }, "--- !dump_tagged\nv: 1\n"]) { [Psych.dump_tags.select { |klass, _| klass == DumpTagged }, DumpTagged.new.to_yaml] }
check("Object.yaml_tag is the same as Psych.add_tag", { Struct => "!yaml_tag_probe" }) do
  Struct.yaml_tag("!yaml_tag_probe")
  Psych.dump_tags.select { |klass, _| klass == Struct }
end
Psych.dump_tags.delete(Struct)

check("Set#encode_with writes the members as a hash", [{ "hash" => { 1 => true, "a" => true } }]) do
  coder = Psych::Coder.new("!ruby/object:Set")
  Set.new([1, "a"]).encode_with(coder)
  [coder.map]
end
check("Set#init_with fills the Set from a coder", [[1, 2]]) do
  set = Set.new
  set.init_with({ "hash" => { 1 => true, 2 => true } })
  [set.to_a.sort]
end

check("Kernel#require psych loads yaml", [false, true]) { [require("psych"), defined?(Psych) ? true : false] }
check("Kernel#require yaml defines Date", [true, true]) { [defined?(Date) ? true : false, defined?(DateTime) ? true : false] }

class DumpFlowSeq
  def encode_with(coder)
    coder.represent_seq("!s", [1, [2, { "a" => "x" * 60 }], "y" * 50])
    coder.style = Psych::Nodes::Sequence::FLOW
  end
end

class DumpFlowMap
  def encode_with(coder)
    coder["a"] = [1, 2]
    coder["b"] = { "k" => "v" }
    coder["c"] = "z " * 50
    coder.style = Psych::Nodes::Mapping::FLOW
  end
end

class DumpScalarStyle
  def initialize(style)
    @style = style
  end

  def encode_with(coder)
    coder.scalar = "a: b"
    coder.tag = nil
    coder.style = @style
  end
end

DUMP_STYLE_CASES = [
  ["an Array with canonical", -> { ([[1, 2], {}]).to_yaml(canonical: true) }, "---\n[\n  [\n    ! \"1\",\n    ! \"2\",\n  ],\n  {},\n]\n"],
  ["a Hash with canonical", -> { ({'a' => [1, 'x', nil, {'b' => 2}], 'k' => 'v'}).to_yaml(canonical: true) }, "---\n{\n  ? \"a\"\n  : [\n    ! \"1\",\n    \"x\",\n    !!null \"\",\n    {\n      ? \"b\"\n      : ! \"2\",\n    },\n  ],\n  ? \"k\"\n  : \"v\",\n}\n"],
  ["a Hash with canonical and indentation 4", -> { ({'a' => [1, 'x']}).to_yaml(canonical: true, indentation: 4) }, "---\n{\n    ? \"a\"\n    : [\n        ! \"1\",\n        \"x\",\n    ],\n}\n"],
  ["a String with canonical", -> { ('x').to_yaml(canonical: true) }, "---\n\"x\"\n"],
  ["an object with encode_with writing a flow sequence", -> { (DumpFlowSeq.new).to_yaml }, "--- !s [1, [2, {a: xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx}],\n  yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy]\n"],
  ["an object with encode_with writing a flow mapping", -> { (DumpFlowMap.new).to_yaml }, "--- !ruby/object:DumpFlowMap {a: [1, 2], b: {k: v}, c: 'z z z z z z z z z z z z z\n    z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z z '}\n"],
  ["an object with encode_with writing a flow mapping and line_width 20", -> { (DumpFlowMap.new).to_yaml(line_width: 20) }, "--- !ruby/object:DumpFlowMap {\n  a: [1, 2], b: {k: v},\n  c: \"z z z z z z z z\n    z z z z z z z z z\n    z z z z z z z z z\n    z z z z z z z z z\n    z z z z z z z z z\n    z z z z z z \"}\n"],
  ["an object with encode_with writing a plain scalar", -> { (DumpScalarStyle.new(Psych::Nodes::Scalar::PLAIN)).to_yaml }, "--- ! 'a: b'\n"],
  ["an object with encode_with writing a single quoted scalar", -> { (DumpScalarStyle.new(Psych::Nodes::Scalar::SINGLE_QUOTED)).to_yaml }, "--- ! 'a: b'\n"],
  ["an object with encode_with writing a double quoted scalar", -> { (DumpScalarStyle.new(Psych::Nodes::Scalar::DOUBLE_QUOTED)).to_yaml }, "--- ! \"a: b\"\n"],
  ["an object with encode_with writing a literal scalar", -> { (DumpScalarStyle.new(Psych::Nodes::Scalar::LITERAL)).to_yaml }, "--- ! |-\n  a: b\n"],
  ["an object with encode_with writing a folded scalar", -> { (DumpScalarStyle.new(Psych::Nodes::Scalar::FOLDED)).to_yaml }, "--- ! >-\n  a: b\n"],
]

DUMP_STYLE_CASES.each do |label, code, expected|
  check("Object#to_yaml of #{label}", expected) { code.call }
end

require "date"
PLAIN_SCALARS = %w[yes Yes NO on Off y n null Null ~ 0x1F 017 0b101 1_000 +12 -12 012 08 1:30 -1:30 190:20:30 12:30 1e3 1_000.5 .5 1. +1.5 1:30.5 .inf -.inf +.Inf 2004-13-01 2004-02-30 0o17 1.2.3 :8080]
PLAIN_VALUES = [true, true, false, true, false, "y", "n", nil, nil, nil, 31, 15, 5, 1000, 12, -12, 10, "08", 5400, -1800, 685230, 45000, "1e3", 1000.5, 0.5, 1.0, 1.5, 5430.0, Float::INFINITY, -Float::INFINITY, Float::INFINITY, "2004-13-01", "2004-02-30", "0o17", "1.2.3", :"8080"]
check("Psych.unsafe_load resolves plain scalars as Psych's ScalarScanner does", PLAIN_VALUES) do
  PLAIN_SCALARS.map { |text| Psych.unsafe_load("v: #{text}\n")["v"] }
end
check("Psych.unsafe_load of .nan", true) { Psych.unsafe_load("v: .nan\n")["v"].nan? }
check("Psych.unsafe_load of dates", [Date.new(2004, 2, 1, Date::GREGORIAN), Date.new(2004, 2, 1, Date::GREGORIAN)]) do
  [Psych.unsafe_load("v: 2004-02-01\n")["v"], Psych.unsafe_load("v: 2004-2-1\n")["v"]]
end
check("Psych.unsafe_load of times", [Time.utc(2001, 12, 15, 2, 59, 43, 100000), Time.new(2001, 12, 14, 21, 59, 43 + Rational(1, 10), -18000), Time.at(Time.utc(2001, 12, 14, 21, 59, 43).to_i)]) do
  ["2001-12-15T02:59:43.1Z", "2001-12-14t21:59:43.10-05:00", "2001-12-14 21:59:43"].map { |text| Psych.unsafe_load("v: #{text}\n")["v"] }
end
check("Psych.unsafe_load of quoted symbols", [:sym, :"sym x"]) do
  [Psych.unsafe_load("v: :\"sym\"\n")["v"], Psych.unsafe_load("v: :sym x\n")["v"]]
end
check("Psych.unsafe_load resolves plain keys", { 1 => "a", Date.new(2004, 2, 1, Date::GREGORIAN) => "b", true => "c", nil => "d", "2" => "e", k: "f" }) do
  Psych.unsafe_load("1: a\n2004-02-01: b\ntrue: c\n~: d\n\"2\": e\n:k: f\n")
end
check_raises("Psych.load of a date without Date permitted", Psych::DisallowedClass, "Tried to load unspecified class: Date") { Psych.load("v: 2004-02-01\n") }
check("Psych.load of a date with Date permitted", Date.new(2004, 2, 1, Date::GREGORIAN)) { Psych.load("v: 2004-02-01\n", permitted_classes: [Date])["v"] }
check_raises("Psych.load of a time with only Date permitted", Psych::DisallowedClass, "Tried to load unspecified class: Time") { Psych.load("v: 2001-12-14 21:59:43\n", permitted_classes: [Date]) }
check_raises("Psych.load of a symbol when Symbol is not permitted", Psych::DisallowedClass, "Tried to load unspecified class: Symbol") { Psych.load("v: :sym\n", permitted_classes: [Date]) }
check_raises("Psych.safe_load of a symbol", Psych::DisallowedClass, "Tried to load unspecified class: Symbol") { Psych.safe_load("v: :sym\n") }
check("Psych.safe_load of a symbol with Symbol permitted", :sym) { Psych.safe_load("v: :sym\n", permitted_classes: [Symbol])["v"] }
check_raises("Psych.safe_load of a symbol with only permitted_symbols", Psych::DisallowedClass, "Tried to load unspecified class: Symbol") { Psych.safe_load("v: :sym\n", permitted_symbols: [:sym]) }
check("Psych.load with strict_integer", [1000, "1,000"]) { [Psych.load("v: 1,000\n")["v"], Psych.load("v: 1,000\n", strict_integer: true)["v"]] }
check("Psych.load with parse_symbols: false", ":sym") { Psych.load("v: :sym\n", parse_symbols: false)["v"] }
check("Psych.load_file permits Symbol as Psych.load does", { "a" => :sym }) do
  path = File.join(Dir.pwd, "yaml_load_file_probe.yml")
  File.write(path, "a: :sym\n")
  begin
    Psych.load_file(path)
  ensure
    File.delete(path)
  end
end

check_finish
