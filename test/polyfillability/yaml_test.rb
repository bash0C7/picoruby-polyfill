require_relative "check"
require "yaml"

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

check_finish
