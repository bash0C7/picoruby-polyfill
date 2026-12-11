require_relative "check"
gem "json", ENV.fetch("JSON_VERSION", "2.18.0") if RUBY_ENGINE == "ruby"
require "rbconfig"

gems = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems")
%w[ostruct bigdecimal].each do |name|
  $LOAD_PATH << File.join(gems, Dir.children(gems).select { |n| n.start_with?("#{name}-") }.sort.last, "lib")
end

require "json"
require "json/add/core"
%w[bigdecimal complex ostruct rational set].each { |name| require "json/add/#{name}" }
require "json/generic_object"

Struct.new("JsonAddPair", :left, :right)

def revive(text)
  JSON.parse(text, create_additions: true)
end

date = Date.new(2026, 12, 11)
check("Date#as_json describes the date", {"json_class" => "Date", "y" => 2026, "m" => 12, "d" => 11, "sg" => 2299161.0}) { date.as_json }
check("Date#to_json writes the description", "{\"json_class\":\"Date\",\"y\":2026,\"m\":12,\"d\":11,\"sg\":2299161.0}") { date.to_json }
check("Date.json_create restores the date", date) { revive(date.to_json) }

date_time = DateTime.new(2026, 12, 11, 1, 2, 3)
check("DateTime#as_json describes the date and time", {"json_class" => "DateTime", "y" => 2026, "m" => 12, "d" => 11, "H" => 1, "M" => 2, "S" => 3, "of" => "0/1", "sg" => 2299161.0}) { date_time.as_json }
check("DateTime#to_json writes the description", "{\"json_class\":\"DateTime\",\"y\":2026,\"m\":12,\"d\":11,\"H\":1,\"M\":2,\"S\":3,\"of\":\"0/1\",\"sg\":2299161.0}") { date_time.to_json }
check("DateTime.json_create restores the date and time", date_time) { revive(date_time.to_json) }

time = Time.at(1_000_000_000, 123456, :usec).utc
check("Time#as_json describes the time", {"json_class" => "Time", "s" => 1_000_000_000, "n" => 123456000}) { time.as_json }
check("Time#to_json writes the description", "{\"json_class\":\"Time\",\"s\":1000000000,\"n\":123456000}") { time.to_json }
check("Time.json_create restores the time", [time.to_i, time.usec]) { r = revive(time.to_json); [r.to_i, r.usec] }
check("Time.json_create reads the old microsecond key", 123456) { Time.json_create({"s" => 1_000_000_000, "u" => 123456}).usec }

check("Range#as_json describes the range", {"json_class" => "Range", "a" => [1, 5, false]}) { (1..5).as_json }
check("Range#to_json writes the description", "{\"json_class\":\"Range\",\"a\":[1,5,true]}") { (1...5).to_json }
check("Range.json_create restores the range", [1..5, 1...5]) { [revive((1..5).to_json), revive((1...5).to_json)] }

check("Regexp#as_json describes the pattern", {"json_class" => "Regexp", "o" => 5, "s" => "ab+c"}) { /ab+c/mi.as_json }
check("Regexp#to_json writes the description", "{\"json_class\":\"Regexp\",\"o\":0,\"s\":\"a.b\"}") { /a.b/.to_json }
check("Regexp.json_create restores the pattern", /ab+c/mi) { revive(/ab+c/mi.to_json) }

check("Rational#as_json describes the fraction", {"json_class" => "Rational", "n" => 3, "d" => 4}) { Rational(3, 4).as_json }
check("Rational#to_json writes the description", "{\"json_class\":\"Rational\",\"n\":3,\"d\":4}") { Rational(3, 4).to_json }
check("Rational.json_create restores the fraction", Rational(3, 4)) { revive(Rational(3, 4).to_json) }

check("Complex#as_json describes the number", {"json_class" => "Complex", "r" => 1, "i" => 2}) { Complex(1, 2).as_json }
check("Complex#to_json writes the description", "{\"json_class\":\"Complex\",\"r\":1,\"i\":2}") { Complex(1, 2).to_json }
check("Complex.json_create restores the number", Complex(1, 2)) { revive(Complex(1, 2).to_json) }

check("Set#as_json describes the set", {"json_class" => "Set", "a" => [1, 2]}) { Set[1, 2].as_json }
check("Set#to_json writes the description", "{\"json_class\":\"Set\",\"a\":[1,2]}") { Set[1, 2].to_json }
check("Set.json_create restores the set", Set[1, 2]) { revive(Set[1, 2].to_json) }

check("Symbol#as_json describes the symbol", {"json_class" => "Symbol", "s" => "abc"}) { :abc.as_json }
check("Symbol#to_json writes the description", "{\"json_class\":\"Symbol\",\"s\":\"abc\"}") { :abc.to_json }
check("Symbol.json_create restores the symbol", :abc) { revive(:abc.to_json) }

check("String#to_json_raw_object describes the bytes", {"json_class" => "String", "raw" => [97, 98, 99]}) { "abc".to_json_raw_object }
check("String#to_json_raw writes the bytes", "{\"json_class\":\"String\",\"raw\":[97,98,99]}") { "abc".to_json_raw }
check("String.json_create restores the string", ["ab", [227, 129, 130]]) { [String.json_create({"raw" => [97, 98]}), String.json_create({"raw" => [227, 129, 130]}).bytes] }

pair = Struct::JsonAddPair.new(1, "x")
check("Struct#as_json describes the struct", {"json_class" => "Struct::JsonAddPair", "v" => [1, "x"]}) { pair.as_json }
check("Struct#to_json writes the description", "{\"json_class\":\"Struct::JsonAddPair\",\"v\":[1,\"x\"]}") { pair.to_json }
check("Struct.json_create restores the struct", pair) { revive(pair.to_json) }

error = RuntimeError.new("boom")
check("Exception#as_json describes the exception", {"json_class" => "RuntimeError", "m" => "boom", "b" => nil}) { error.as_json }
check("Exception#to_json writes the description", "{\"json_class\":\"RuntimeError\",\"m\":\"boom\",\"b\":null}") { error.to_json }
check("Exception.json_create restores the exception", [RuntimeError, "boom"]) { r = revive(error.to_json); [r.class, r.message] }

struct = OpenStruct.new(a: 1, b: [2])
check("OpenStruct#as_json describes the table", {"json_class" => "OpenStruct", "t" => {a: 1, b: [2]}}) { struct.as_json }
check("OpenStruct#to_json writes the description", "{\"json_class\":\"OpenStruct\",\"t\":{\"a\":1,\"b\":[2]}}") { struct.to_json }
check("OpenStruct.json_create restores the table", struct) { revive(struct.to_json) }

decimal = BigDecimal("1.5")
check("BigDecimal#as_json describes the number", {"json_class" => "BigDecimal", "b" => "18:0.15e1"}) { decimal.as_json }
check("BigDecimal#to_json writes the description", "{\"json_class\":\"BigDecimal\",\"b\":\"18:0.15e1\"}") { decimal.to_json }
check("BigDecimal.json_create restores the number", decimal) { revive(decimal.to_json) }

check("JSON::GenericObject.[] builds an object from a hash", [1, 2]) { o = JSON::GenericObject[a: 1, b: 2]; [o.a, o.b] }
check("JSON::GenericObject.from_hash converts nested hashes and arrays", [2, JSON::GenericObject]) do
  o = JSON::GenericObject.from_hash({"a" => {"b" => [1, {"c" => 2}]}})
  [o.a.b[1].c, o.a.class]
end
check("JSON::GenericObject.json_creatable? is false until it is enabled", [false, true, false]) do
  first = JSON::GenericObject.json_creatable?
  JSON::GenericObject.json_creatable = true
  second = JSON::GenericObject.json_creatable?
  JSON::GenericObject.json_creatable = false
  [first, second, JSON::GenericObject.json_creatable?]
end
check("JSON::GenericObject.json_creatable= lets create_additions build objects", [JSON::GenericObject, 1]) do
  JSON::GenericObject.json_creatable = true
  begin
    r = revive('{"json_class":"JSON::GenericObject","a":1}')
    [r.class, r.a]
  ensure
    JSON::GenericObject.json_creatable = false
  end
end
check("JSON::GenericObject.json_create builds an object from a description", 1) { JSON::GenericObject.json_create({"json_class" => "JSON::GenericObject", "a" => 1}).a }
check("JSON::GenericObject.load parses a document", 1) { JSON::GenericObject.load('{"a":1}').a }
check("JSON::GenericObject.load returns an empty object for an empty source", {}) { JSON::GenericObject.load("").to_hash }

check("JSON::GenericObject.dump writes a document", "{\"json_class\":\"JSON::GenericObject\",\"a\":1}") { JSON::GenericObject.dump(JSON::GenericObject[a: 1]) }
check("JSON::GenericObject#to_hash returns a hash", {a: 1}) { JSON::GenericObject[a: 1].to_hash }
check("JSON::GenericObject#as_json describes the object", {"json_class" => "JSON::GenericObject", a: 1}) { JSON::GenericObject[a: 1].as_json }
check("JSON::GenericObject#to_json writes the description", "{\"json_class\":\"JSON::GenericObject\",\"a\":1}") { JSON::GenericObject[a: 1].to_json }
check("JSON::GenericObject#| merges objects", [1, 2]) { o = JSON::GenericObject[a: 1] | JSON::GenericObject[b: 2]; [o.a, o.b] }
check("JSON.parse object_class GenericObject builds objects", [1, 2, JSON::GenericObject]) do
  o = JSON.parse('{"a":1,"b":{"c":2}}', object_class: JSON::GenericObject)
  [o.a, o.b.c, o.class]
end

check_finish
