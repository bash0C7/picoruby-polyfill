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

check_finish
