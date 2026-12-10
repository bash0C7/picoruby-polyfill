require_relative "check"

class SizedCollection
  include Enumerable

  def initialize(*items)
    @items = items
  end

  def each(&block)
    return to_enum(:each) { @items.size } unless block
    @items.each(&block)
    self
  end

  def each_pair_of(count)
    return enum_for(:each_pair_of, count) { |given| @items.size * given } unless block_given?
    @items.each { |item| count.times { yield item } }
    self
  end

  def unsized
    return to_enum(:unsized) unless block_given?
    yield 1
  end

  def endless
    return to_enum(__method__) { Float::INFINITY } unless block_given?
    loop { yield 1 }
  end

  def nil_sized
    return to_enum(__method__) { nil } unless block_given?
    yield 1
  end
end

collection = SizedCollection.new(1, 2, 3)

observe("Kernel#to_enum size block") { collection.each.size }
observe("Kernel#to_enum size block elements") { collection.each.to_a }
observe("Kernel#enum_for size block with arguments") { collection.each_pair_of(2).size }
observe("Kernel#enum_for size block with arguments elements") { collection.each_pair_of(2).to_a }
observe("Kernel#to_enum without a size block") { collection.unsized.size }
observe("Kernel#to_enum with an infinite size block") { collection.endless.size }
observe("Kernel#to_enum with a nil size block") { collection.nil_sized.size }
observe("Kernel#to_enum size is computed when asked") do
  items = [1, 2]
  enumerator = items.to_enum(:each) { items.size }
  items << 3
  enumerator.size
end
observe("Kernel#to_enum size block sees its own scope") do
  factor = 5
  [1, 2].to_enum(:each) { factor * 2 }.size
end
observe("Kernel#to_enum with a method and a size block") { [1, 2, 3].to_enum(:each_slice, 2) { 2 }.size }
observe("Kernel#to_enum with a method and a size block elements") { [1, 2, 3].to_enum(:each_slice, 2) { 2 }.to_a }
observe("Kernel#to_enum with a keyword") do
  holder = Object.new
  def holder.each_with(name:)
    return to_enum(:each_with, name: name) { 4 } unless block_given?
    yield name
  end
  [holder.each_with(name: :x).size, holder.each_with(name: :x).to_a]
end
observe("Kernel#enum_for is Kernel#to_enum") { [1].method(:enum_for).owner == [1].method(:to_enum).owner }
observe("Kernel#to_enum next") { enumerator = collection.each; [enumerator.next, enumerator.next] }
observe("Kernel#to_enum with_index") { collection.each.with_index.to_a }
observe("Kernel#to_enum rewind") { enumerator = collection.each; enumerator.next; enumerator.rewind.size }
observe("Kernel#to_enum lazy") { collection.each.lazy.map { |value| value * 2 }.to_a }

observe("Enumerator.new with a size") { Enumerator.new(3) { |yielder| yielder << 1 << 2 << 3 }.size }
observe("Enumerator.new with a size elements") { Enumerator.new(3) { |yielder| yielder << 1 << 2 << 3 }.to_a }
observe("Enumerator.new without a size") { Enumerator.new { |yielder| yielder << 1 }.size }
observe("Enumerator.new with nil") { Enumerator.new(nil) { |yielder| yielder << 1 }.size }
observe("Enumerator.new with an infinite size") { Enumerator.new(Float::INFINITY) { |yielder| yielder << 1 }.size }
observe("Enumerator.new with a lambda") do
  count = 2
  enumerator = Enumerator.new(-> { count }) { |yielder| yielder << 1 }
  first = enumerator.size
  count = 5
  [first, enumerator.size]
end
observe("Enumerator.new with a proc") { Enumerator.new(proc { 7 }) { |yielder| yielder << 1 }.size }
observe("Enumerator.new with two sizes") { Enumerator.new(1, 2) { |yielder| yielder << 1 } }
observe("Enumerator.new without a block") { Enumerator.new }
observe("Enumerator.new with an object and a method") { Enumerator.new([1, 2, 3], :each).to_a }
observe("Enumerator#size of an Array enumerator") { [1, 2, 3].each.size }
observe("Enumerator#size of a Range enumerator") { (1..4).each.size }
observe("Enumerator#size of a generator") { Enumerator.new { |yielder| yielder << 1 }.size }
observe("Enumerator#size of a chain") { ([1, 2].each + [3]).size }
observe("Enumerator#size of a Hash enumerator") { {a: 1, b: 2}.each.size }
observe("Enumerator#size of each_with_index") { [1, 2, 3].each_with_index.size }

check_finish
