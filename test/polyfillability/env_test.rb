require_relative "check"

def reset_env
  ENV.clear
  ENV["PA"] = "1"
  ENV["PB"] = "2"
  ENV["PC"] = "3"
end

def env_case(label)
  reset_env
  observe(label) { yield }
end

env_case("ENV.class") { ENV.class }
env_case("ENV.to_s") { ENV.to_s }
env_case("ENV.inspect") { ENV.inspect }
env_case("ENV.is_a Enumerable") { ENV.is_a?(Enumerable) }
env_case("ENV.frozen?") { ENV.frozen? }
env_case("ENV.freeze") { ENV.freeze }
env_case("ENV.dup") { ENV.dup }
env_case("ENV.clone") { ENV.clone }
env_case("ENV.clone freeze false") { ENV.clone(freeze: false) }
env_case("ENV.[]") { ENV["PA"] }
env_case("ENV.[] missing") { ENV["NOPE"] }
env_case("ENV.[] frozen value") { ENV["PA"].frozen? }
env_case("ENV.[] name frozen?") { ENV.keys.first.frozen? }
env_case("ENV.[] int") { ENV[1] }
env_case("ENV.[] nil") { ENV[nil] }
env_case("ENV.[] to_str") { o = Object.new; def o.to_str; "PA"; end; ENV[o] }
env_case("ENV.[] symbol") { ENV[:PA] }
env_case("ENV.[] null byte") { ENV["P\0A"] }
env_case("ENV.[]= ") { ENV["PX"] = "9"; ENV["PX"] }
env_case("ENV.[]= returns") { (ENV["PX"] = "9") }
env_case("ENV.[]= nil deletes") { ENV["PA"] = nil; [ENV["PA"], ENV.key?("PA")] }
env_case("ENV.[]= nil missing") { ENV["NOPE"] = nil; ENV.key?("NOPE") }
env_case("ENV.[]= nil returns") { (ENV["PA"] = nil) }
env_case("ENV.[]= int value") { ENV["PX"] = 1 }
env_case("ENV.[]= int name") { ENV[1] = "1" }
env_case("ENV.[]= nil name") { ENV[nil] = "1" }
env_case("ENV.[]= null value") { ENV["PX"] = "a\0b" }
env_case("ENV.[]= null name") { ENV["P\0X"] = "a" }
env_case("ENV.[]= stored copy") { s = "orig".dup; ENV["PX"] = s; s << "mut"; ENV["PX"] }
env_case("ENV.[]= stored value frozen") { s = "orig".dup; ENV["PX"] = s; ENV["PX"].frozen? }
env_case("ENV.[]= to_str") { o = Object.new; def o.to_str; "viastr"; end; ENV["PX"] = o; ENV["PX"] }
env_case("ENV.[]= symbol") { ENV["PX"] = :sym }
env_case("ENV.[]= empty value") { ENV["PX"] = ""; [ENV["PX"], ENV.key?("PX")] }
env_case("ENV.store") { ENV.store("PX", "9") }
env_case("ENV.store nil") { ENV.store("PA", nil) }
env_case("ENV.store nil check") { ENV.store("PA", nil); ENV.key?("PA") }
env_case("ENV.store int") { ENV.store("PX", 1) }
env_case("ENV.delete") { ENV.delete("PA") }
env_case("ENV.delete missing") { ENV.delete("NOPE") }
env_case("ENV.delete missing block") { ENV.delete("NOPE") { |n| "blk #{n}" } }
env_case("ENV.delete present block") { ENV.delete("PA") { |n| "blk #{n}" } }
env_case("ENV.delete int") { ENV.delete(1) }
env_case("ENV.delete nil") { ENV.delete(nil) }
env_case("ENV.delete check") { ENV.delete("PA"); ENV.key?("PA") }
env_case("ENV.fetch") { ENV.fetch("PA") }
env_case("ENV.fetch missing") { ENV.fetch("NOPE") }
env_case("ENV.fetch missing default") { ENV.fetch("NOPE", "dflt") }
env_case("ENV.fetch missing block") { ENV.fetch("NOPE") { |n| "blk #{n}" } }
env_case("ENV.fetch present block") { ENV.fetch("PA") { |n| "blk #{n}" } }
env_case("ENV.fetch present default") { ENV.fetch("PA", "dflt") }
env_case("ENV.fetch int") { ENV.fetch(1) }
env_case("ENV.fetch nil default") { ENV.fetch("NOPE", nil) }
env_case("ENV.fetch keyerror") { begin; ENV.fetch("NOPE"); rescue KeyError => e; [e.key, e.receiver.equal?(ENV)]; end }
env_case("ENV.fetch no args") { ENV.fetch }
env_case("ENV.fetch 3 args") { ENV.fetch("PA", 1, 2) }
env_case("ENV.fetch frozen") { ENV.fetch("PA").frozen? }
env_case("ENV.key?") { [ENV.key?("PA"), ENV.key?("NOPE")] }
env_case("ENV.key? int") { ENV.key?(1) }
env_case("ENV.has_key? include? member?") { [ENV.has_key?("PA"), ENV.include?("PA"), ENV.member?("PA")] }
env_case("ENV.value?") { [ENV.value?("1"), ENV.value?("zz"), ENV.has_value?("2")] }
env_case("ENV.value? int") { ENV.value?(1) }
env_case("ENV.key") { [ENV.key("2"), ENV.key("zz")] }
env_case("ENV.key int") { ENV.key(1) }
env_case("ENV.keys") { ENV.keys }
env_case("ENV.values") { ENV.values }
env_case("ENV.keys frozen") { ENV.keys.map(&:frozen?) }
env_case("ENV.values frozen") { ENV.values.map(&:frozen?) }
env_case("ENV.values_at") { ENV.values_at("PA", "NOPE", "PC") }
env_case("ENV.values_at none") { ENV.values_at }
env_case("ENV.values_at int") { ENV.values_at(1) }
env_case("ENV.slice") { ENV.slice("PA", "NOPE", "PC") }
env_case("ENV.slice none") { ENV.slice }
env_case("ENV.slice int") { ENV.slice(1) }
env_case("ENV.except") { ENV.except("PA") }
env_case("ENV.except missing") { ENV.except("NOPE") }
env_case("ENV.except none") { ENV.except }
env_case("ENV.assoc") { [ENV.assoc("PA"), ENV.assoc("NOPE")] }
env_case("ENV.assoc int") { ENV.assoc(1) }
env_case("ENV.rassoc") { [ENV.rassoc("2"), ENV.rassoc("zz")] }
env_case("ENV.rassoc int") { ENV.rassoc(1) }
env_case("ENV.size length") { [ENV.size, ENV.length] }
env_case("ENV.empty?") { [ENV.empty?, (ENV.clear; ENV.empty?)] }
env_case("ENV.to_a") { ENV.to_a }
env_case("ENV.to_h") { ENV.to_h }
env_case("ENV.to_h block") { ENV.to_h { |k, v| [k.downcase, v.to_i] } }
env_case("ENV.to_h block bad") { ENV.to_h { |k, v| 1 } }
env_case("ENV.to_h new") { h = ENV.to_h; h["ZZ"] = "1"; ENV.key?("ZZ") }
env_case("ENV.to_hash") { ENV.to_hash }
env_case("ENV.each") { r = []; ENV.each { |k, v| r << [k, v] }; r }
env_case("ENV.each return") { ENV.each { }.equal?(ENV) }
env_case("ENV.each noblock") { ENV.each.class }
env_case("ENV.each arity1") { r = []; ENV.each { |pair| r << pair }; r }
env_case("ENV.each_pair") { r = []; ENV.each_pair { |k, v| r << [k, v] }; r }
env_case("ENV.each_pair return") { ENV.each_pair { }.equal?(ENV) }
env_case("ENV.each_pair noblock") { ENV.each_pair.class }
env_case("ENV.each_key") { r = []; ENV.each_key { |k| r << k }; r }
env_case("ENV.each_key return") { ENV.each_key { }.equal?(ENV) }
env_case("ENV.each_key noblock") { ENV.each_key.class }
env_case("ENV.each_value") { r = []; ENV.each_value { |k| r << k }; r }
env_case("ENV.each_value return") { ENV.each_value { }.equal?(ENV) }
env_case("ENV.each_value noblock") { ENV.each_value.class }
env_case("ENV.each modify") { r = []; ENV.each { |k, v| ENV.delete(k) if k == "PA"; r << k }; r }
env_case("ENV.select") { ENV.select { |k, v| v.to_i > 1 } }
env_case("ENV.select noblock") { ENV.select.class }
env_case("ENV.filter") { ENV.filter { |k, v| v.to_i > 1 } }
env_case("ENV.reject") { ENV.reject { |k, v| v.to_i > 1 } }
env_case("ENV.reject noblock") { ENV.reject.class }
env_case("ENV.select!") { [ENV.select! { |k, v| v.to_i > 1 }, ENV.to_h] }
env_case("ENV.select! nochange") { ENV.select! { |k, v| true } }
env_case("ENV.select! noblock") { ENV.select!.class }
env_case("ENV.filter!") { [ENV.filter! { |k, v| v.to_i > 1 }, ENV.to_h] }
env_case("ENV.filter! nochange") { ENV.filter! { |k, v| true } }
env_case("ENV.keep_if") { [ENV.keep_if { |k, v| v.to_i > 1 }.equal?(ENV), ENV.to_h] }
env_case("ENV.keep_if nochange") { ENV.keep_if { |k, v| true }.equal?(ENV) }
env_case("ENV.keep_if noblock") { ENV.keep_if.class }
env_case("ENV.reject!") { [ENV.reject! { |k, v| v.to_i > 1 }, ENV.to_h] }
env_case("ENV.reject! nochange") { ENV.reject! { |k, v| false } }
env_case("ENV.reject! noblock") { ENV.reject!.class }
env_case("ENV.delete_if") { [ENV.delete_if { |k, v| v.to_i > 1 }.equal?(ENV), ENV.to_h] }
env_case("ENV.delete_if nochange") { ENV.delete_if { |k, v| false }.equal?(ENV) }
env_case("ENV.delete_if noblock") { ENV.delete_if.class }
env_case("ENV.invert") { ENV.invert }
env_case("ENV.invert dup values") { ENV["PD"] = "1"; ENV.invert }
env_case("ENV.merge!") { [ENV.merge!("PX" => "9", "PA" => "x").equal?(ENV), ENV.to_h] }
env_case("ENV.merge! none") { ENV.merge!.equal?(ENV) }
env_case("ENV.merge! block") { ENV.merge!({"PA" => "x", "PN" => "n"}) { |k, o, n| "#{o}+#{n}" }; ENV.to_h }
env_case("ENV.merge! multiple") { ENV.merge!({"PX" => "1"}, {"PY" => "2"}); ENV.to_h }
env_case("ENV.merge! nil value") { ENV.merge!("PA" => nil); ENV.to_h }
env_case("ENV.merge! int value") { ENV.merge!("PA" => 1) }
env_case("ENV.merge! non hash") { ENV.merge!(1) }
env_case("ENV.merge! to_hash") { o = Object.new; def o.to_hash; {"PQ" => "q"}; end; ENV.merge!(o); ENV["PQ"] }
env_case("ENV.update") { ENV.update("PX" => "9").equal?(ENV) }
env_case("ENV.update block") { ENV.update({"PA" => "x"}) { |k, o, n| "#{o}+#{n}" }; ENV["PA"] }
env_case("ENV.replace") { [ENV.replace("PX" => "9", "PY" => "8").equal?(ENV), ENV.to_h] }
env_case("ENV.replace empty") { ENV.replace({}); ENV.to_h }
env_case("ENV.replace non hash") { ENV.replace(1) }
env_case("ENV.replace bad value") { ENV.replace("PX" => 1) }
env_case("ENV.replace bad value keeps") { begin; ENV.replace("PX" => 1); rescue TypeError; end; ENV.to_h }
env_case("ENV.replace nil value") { ENV.replace("PX" => nil); ENV.to_h }
env_case("ENV.replace overlap") { ENV.replace("PA" => "z", "PX" => "9"); ENV.to_h }
env_case("ENV.rehash") { ENV.rehash }
env_case("ENV.shift") { [ENV.shift, ENV.size] }
env_case("ENV.shift empty") { ENV.clear; ENV.shift }
env_case("ENV.clear") { ENV.clear.equal?(ENV) }
env_case("ENV.clear check") { ENV.clear; ENV.size }
env_case("ENV.compact") { ENV.compact }
env_case("ENV.chain") { ENV.chain([1]).to_a }
env_case("ENV.chain class") { ENV.chain([1]).class }
env_case("ENV.slice_after") { ENV.slice_after { |k, v| v == "1" }.to_a }
env_case("ENV.slice_before") { ENV.slice_before { |k, v| v == "2" }.to_a }
env_case("ENV.slice_when") { ENV.slice_when { |a, b| true }.to_a }
env_case("ENV.map") { ENV.map { |k, v| k + v } }
env_case("ENV.sort") { ENV.sort }
env_case("ENV.min_by") { ENV.min_by { |k, v| v } }
env_case("ENV.count") { ENV.count }
env_case("ENV.first") { ENV.first }
env_case("ENV.first 2") { ENV.first(2) }
env_case("ENV.find") { ENV.find { |k, v| v == "2" } }
env_case("ENV.each_with_index") { r = []; ENV.each_with_index { |(k, v), i| r << [k, i] }; r }
env_case("ENV.group_by") { ENV.group_by { |k, v| v.to_i.odd? } }
env_case("ENV.any? all?") { [ENV.any? { |k, v| v == "1" }, ENV.all? { |k, v| v == "1" }] }
env_case("ENV.sum") { ENV.sum { |k, v| v.to_i } }
env_case("ENV.to_set") { ENV.to_set.size }
env_case("ENV.zip") { ENV.zip([1, 2, 3]) }
env_case("ENV.lazy") { ENV.lazy.map { |k, v| v }.first(2) }
env_case("ENV.filter_map") { ENV.filter_map { |k, v| k if v.to_i > 1 } }
env_case("ENV.partition") { ENV.partition { |k, v| v.to_i > 1 } }
env_case("ENV.tally") { ENV.tally.size }
env_case("ENV.uniq") { ENV.uniq.size }
env_case("ENV.entries") { ENV.entries }
env_case("ENV.each_slice") { ENV.each_slice(2).to_a }
env_case("ENV.each_cons") { ENV.each_cons(2).to_a }
env_case("ENV.inject") { ENV.inject(0) { |s, (k, v)| s + v.to_i } }
env_case("ENV.TZ") { ENV["TZ"] = "UTC"; ENV["TZ"] }
env_case("ENV.hash methods") { ENV.hash.class }
env_case("ENV.== self") { ENV == ENV }
env_case("ENV.equal to hash") { ENV == ENV.to_h }
env_case("ENV.instance_of Object") { ENV.instance_of?(Object) }
env_case("ENV.kind_of Object") { ENV.kind_of?(Object) }
env_case("ENV.object_id stable") { ENV.object_id == ENV.object_id }
env_case("ENV.arity fetch") { ENV.method(:fetch).arity }
env_case("ENV.arity []=") { ENV.method(:[]=).arity }
env_case("ENV.arity each") { ENV.method(:each).arity }
env_case("ENV.arity select") { ENV.method(:select).arity }
env_case("ENV.arity update") { ENV.method(:update).arity }
env_case("ENV.arity replace") { ENV.method(:replace).arity }
env_case("ENV.arity delete") { ENV.method(:delete).arity }
env_case("ENV.arity slice") { ENV.method(:slice).arity }
env_case("ENV.arity to_h") { ENV.method(:to_h).arity }
env_case("ENV.arity values_at") { ENV.method(:values_at).arity }
env_case("ENV.order after delete add") { ENV.delete("PA"); ENV["PA"] = "1"; ENV.keys }
env_case("ENV.overwrite order") { ENV["PA"] = "z"; ENV.keys }
{
  all?: -> { ENV.all? { |k, v| v.to_i > 0 } },
  any?: -> { ENV.any? { |k, v| v == "2" } },
  chain: -> { ENV.chain([1]).to_a },
  chunk: -> { ENV.chunk { |k, v| v.to_i.odd? }.to_a },
  chunk_while: -> { ENV.chunk_while { |a, b| a[1] < b[1] }.to_a },
  collect: -> { ENV.collect { |k, v| k + v } },
  collect_concat: -> { ENV.collect_concat { |k, v| [k, v] } },
  compact: -> { ENV.compact },
  count: -> { [ENV.count, ENV.count { |k, v| v == "1" }] },
  cycle: -> { ENV.cycle.first(4) },
  detect: -> { ENV.detect { |k, v| v == "2" } },
  drop: -> { ENV.drop(1) },
  drop_while: -> { ENV.drop_while { |k, v| v == "1" } },
  each_cons: -> { ENV.each_cons(2).to_a },
  each_entry: -> { ENV.each_entry.to_a },
  each_slice: -> { ENV.each_slice(2).to_a },
  each_with_index: -> { r = []; ENV.each_with_index { |(k, v), i| r << [k, v, i] }; r },
  each_with_object: -> { ENV.each_with_object([]) { |(k, v), acc| acc << k } },
  entries: -> { ENV.entries },
  filter_map: -> { ENV.filter_map { |k, v| k if v.to_i > 1 } },
  find: -> { ENV.find { |k, v| v == "3" } },
  find_all: -> { ENV.find_all { |k, v| v.to_i > 1 } },
  find_index: -> { ENV.find_index { |k, v| v == "2" } },
  first: -> { [ENV.first, ENV.first(2)] },
  flat_map: -> { ENV.flat_map { |k, v| [k, v] } },
  grep: -> { ENV.grep(Array) },
  grep_v: -> { ENV.grep_v(Array) },
  group_by: -> { ENV.group_by { |k, v| v.to_i.odd? } },
  inject: -> { ENV.inject(0) { |s, (k, v)| s + v.to_i } },
  lazy: -> { ENV.lazy.map { |k, v| v }.first(2) },
  map: -> { ENV.map { |k, v| k + v } },
  max: -> { ENV.max },
  max_by: -> { ENV.max_by { |k, v| v } },
  min: -> { ENV.min },
  min_by: -> { ENV.min_by { |k, v| v } },
  minmax: -> { ENV.minmax },
  minmax_by: -> { ENV.minmax_by { |k, v| v } },
  none?: -> { ENV.none? { |k, v| v == "9" } },
  one?: -> { ENV.one? { |k, v| v == "1" } },
  partition: -> { ENV.partition { |k, v| v.to_i > 1 } },
  reduce: -> { ENV.reduce(0) { |s, (k, v)| s + v.to_i } },
  reverse_each: -> { r = []; ENV.reverse_each { |k, v| r << k }; r },
  slice_after: -> { ENV.slice_after { |k, v| v == "1" }.to_a },
  slice_before: -> { ENV.slice_before { |k, v| v == "2" }.to_a },
  slice_when: -> { ENV.slice_when { |a, b| true }.to_a },
  sort: -> { ENV.sort },
  sort_by: -> { ENV.sort_by { |k, v| -v.to_i } },
  sum: -> { ENV.sum { |k, v| v.to_i } },
  take: -> { ENV.take(2) },
  take_while: -> { ENV.take_while { |k, v| v != "3" } },
  tally: -> { ENV.tally.size },
  to_a: -> { ENV.to_a },
  to_set: -> { ENV.to_set.size },
  uniq: -> { ENV.uniq.size },
  zip: -> { ENV.zip([1, 2, 3]) }
}.each { |name, body| env_case("ENV.#{name}") { body.call } }
env_case("ENV.include?") { [ENV.include?("PA"), ENV.include?("NOPE")] }
env_case("ENV.member?") { [ENV.member?("PA"), ENV.member?("NOPE")] }
env_case("ENV.has_value?") { [ENV.has_value?("1"), ENV.has_value?("zz")] }
env_case("ENV.length") { ENV.length }
env_case("ENV.[]= with a name that holds =") { ENV["P=X"] = "1" }
env_case("ENV.[]= with an empty name") { ENV[""] = "1" }
env_case("ENV.store with a name that holds =") { ENV.store("P=X", "1") }
env_case("ENV.public_methods") { (ENV.public_methods - Object.instance_methods).sort }
env_case("ENV.singleton_class ancestors") { ENV.singleton_class.ancestors.include?(Enumerable) }

env_case("ENV.each noblock size") { ENV.each.size }
env_case("ENV.each_pair noblock size") { ENV.each_pair.size }
env_case("ENV.each_key noblock size") { ENV.each_key.size }
env_case("ENV.each_value noblock size") { ENV.each_value.size }
env_case("ENV.select noblock size") { ENV.select.size }
env_case("ENV.filter noblock size") { ENV.filter.size }
env_case("ENV.reject noblock size") { ENV.reject.size }
env_case("ENV.select! noblock size") { ENV.select!.size }
env_case("ENV.filter! noblock size") { ENV.filter!.size }
env_case("ENV.keep_if noblock size") { ENV.keep_if.size }
env_case("ENV.reject! noblock size") { ENV.reject!.size }
env_case("ENV.delete_if noblock size") { ENV.delete_if.size }

check_finish
