require_relative "check"

def enum_case(label, &block)
  observe(label, &block)
end

enum_case("Enumerable#slice_when noblock") { [1].slice_when }
enum_case("Enumerable#slice_when arg") { [1].slice_when(1) { } }
enum_case("Enumerable#slice_before noblock") { [1].slice_before }
enum_case("Enumerable#slice_before both") { [1].slice_before(1) { } }
enum_case("Enumerable#slice_before pattern") { [1, 2, 3, 4].slice_before(Integer).to_a }
enum_case("Enumerable#slice_before pattern eqq") { [1, 2, 3, 4].slice_before(3).to_a }
enum_case("Enumerable#slice_before range pattern") { [1, 2, 3, 4].slice_before(2..3).to_a }
enum_case("Enumerable#slice_after noblock") { [1].slice_after }
enum_case("Enumerable#slice_after both") { [1].slice_after(1) { } }
enum_case("Enumerable#slice_after pattern") { [1, 2, 3, 4].slice_after(2).to_a }
enum_case("Enumerable#slice_after pattern 2") { %w[a b. c d.].slice_after(/\./).to_a }
enum_case("Enumerable#slice_before empty") { [].slice_before { true }.to_a }
enum_case("Enumerable#slice_when empty") { [].slice_when { true }.to_a }
enum_case("Enumerable#slice_after empty") { [].slice_after { true }.to_a }
enum_case("Enumerable#slice_when one") { [1].slice_when { true }.to_a }
enum_case("Enumerable#slice_when class") { [1].slice_when { true }.class }
enum_case("Enumerable#slice_when size") { [1].slice_when { true }.size }
enum_case("Enumerable#slice_when each") { [1, 2].slice_when { |a, b| true }.each { |x| }.class }
enum_case("Enumerable#slice_when next") { e = [1, 2].slice_when { |a, b| true }; [e.next, e.next] }
enum_case("Enumerable#slice_before block with index") { [1, 2, 3].slice_before { |x| x == 2 }.map(&:size) }
enum_case("Enumerable#chain none") { [1].chain.to_a }
enum_case("Enumerable#chain many") { [1].chain([2], [3]).to_a }
enum_case("Enumerator::Chain#inspect") { [1].chain([2]).inspect }
enum_case("Enumerator::Chain#size") { [1].chain([2, 3]).size }
enum_case("Enumerator::Chain#size with an unsized part") { [1].chain(Enumerator.new { |y| y << 1 }).size }
enum_case("Enumerator::Chain#each") { r = []; [1].chain([2]).each { |x| r << x }; r }
enum_case("Enumerator::Chain#each returns itself") { c = [1].chain([2]); c.each { }.equal?(c) }
enum_case("Enumerator::Chain#each without a block") { [1].chain([2]).each.class }
enum_case("Enumerator::Chain superclass") { Enumerator::Chain.superclass }
enum_case("Enumerator#+") { ([1].chain([2]) + [3]).to_a }
enum_case("Enumerator#+ class") { ([1].each + [3]).class }
enum_case("Enumerator#+ inspect") { ([1].each + [3]).inspect }
enum_case("Enumerable#chain map") { [1].chain([2]).map { |x| x * 2 } }
enum_case("Enumerable#chain lazy") { [1].chain([2]).lazy.map { |x| x * 2 }.to_a }
enum_case("Enumerable#chain with_index") { [1].chain([2]).with_index.to_a }
enum_case("Enumerator::Chain.new") { Enumerator::Chain.new([1], [2]).to_a }
enum_case("Enumerable#chain hash") { {a: 1}.chain({b: 2}).to_a }
enum_case("Enumerable#chain multi yield") { o = Object.new; def o.each; yield 1, 2; end; o.extend(Enumerable); o.chain([3]).to_a }
enum_case("Enumerable#compact") { o = Object.new; def o.each; yield 1; yield nil; yield 2; end; o.extend(Enumerable); o.compact }
enum_case("Enumerable#compact range") { (1..3).compact }
enum_case("Enumerable#compact struct") { Struct.new(:a, :b).new(1, nil).compact }
enum_case("Enumerable#compact hash") { {a: nil}.compact }

class HashCollection
  include Enumerable

  def initialize(*items)
    @items = items
  end

  def each(&block)
    @items.each(&block)
    self
  end
end

HashStruct = Struct.new(:a, :b)

observe("Enumerable#hash is not defined") { [Enumerable.instance_methods.include?(:hash), Enumerable.private_instance_methods.include?(:hash)] }
observe("Enumerable#hash falls back to Kernel#hash") { HashCollection.new(1).method(:hash).owner }
observe("Enumerable#hash is not taken from the elements") { HashCollection.new(1, 2).hash == HashCollection.new(1, 2).hash }
observe("Enumerable#hash of one object is stable") { collection = HashCollection.new(1); collection.hash == collection.hash }
observe("Enumerable#hash of an Enumerator") { enumerator = [1].each; enumerator.hash == enumerator.dup.hash }
observe("Enumerable#hash of a Lazy enumerator") { [1].lazy.method(:hash).owner }
observe("Enumerable#hash of an IO") { $stdin.method(:hash).owner }
observe("Enumerable#hash of ENV") { ENV.method(:hash).owner }
observe("Enumerable#hash of an Array") { [1, [2]].hash == [1, [2]].hash }
observe("Enumerable#hash of an Array that differs") { [1].hash == [2].hash }
observe("Enumerable#hash owner of an Array") { [1].method(:hash).owner }
observe("Enumerable#hash of a Hash") { {a: 1}.hash == {a: 1}.hash }
observe("Enumerable#hash of a Hash in another order") { {a: 1, b: 2}.hash == {b: 2, a: 1}.hash }
observe("Enumerable#hash of a Hash that differs") { {a: 1}.hash == {a: 2}.hash }
observe("Enumerable#hash owner of a Hash") { {a: 1}.method(:hash).owner }
observe("Enumerable#hash of a Range") { (1..2).hash == (1..2).hash }
observe("Enumerable#hash of a Range that differs") { (1..2).hash == (1...2).hash }
observe("Enumerable#hash owner of a Range") { (1..2).method(:hash).owner }
observe("Enumerable#hash of a Struct") { HashStruct.new(1, 2).hash == HashStruct.new(1, 2).hash }
observe("Enumerable#hash owner of a Struct") { HashStruct.new(1, 2).method(:hash).owner }
observe("Enumerable#hash of an Array as a Hash key") { {[1] => 2}[[1]] }
observe("Enumerable#hash of a Hash as a Hash key") { {{a: 1} => 3}[{a: 1}] }
observe("Enumerable#hash of a Range as a Hash key") { {(1..2) => 3}[(1..2)] }
observe("Enumerable#hash of a Struct as a Hash key") { {HashStruct.new(1, 2) => 3}[HashStruct.new(1, 2)] }
observe("Enumerable#hash of nested containers") { [{a: [1, (2..3)]}].hash == [{a: [1, (2..3)]}].hash }
observe("Enumerable#hash of an Object") { object = Object.new; [object.hash == object.hash, object.hash == Object.new.hash] }

check_finish
