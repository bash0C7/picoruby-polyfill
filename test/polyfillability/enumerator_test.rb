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

class CountedCollection
  include Enumerable

  def size
    3
  end

  def each
    return to_enum(:each) { 3 } unless block_given?
    yield 1
    yield 2
    yield 3
    self
  end
end

class UncountedCollection
  include Enumerable

  def each
    return to_enum(:each) unless block_given?
    yield 1
    yield 2
    yield 3
    self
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

observe("Array#each size") { [1, 2, 3].each.size }
observe("Array#each_index size") { [1, 2, 3].each_index.size }
observe("Array#reverse_each size") { [1, 2, 3].reverse_each.size }
observe("Array#map! size") { [1, 2, 3].map!.size }
observe("Array#collect! size") { [1, 2, 3].collect!.size }
observe("Array#select! size") { [1, 2, 3].select!.size }
observe("Array#filter! size") { [1, 2, 3].filter!.size }
observe("Array#keep_if size") { [1, 2, 3].keep_if.size }
observe("Array#reject! size") { [1, 2, 3].reject!.size }
observe("Array#delete_if size") { [1, 2, 3].delete_if.size }
observe("Array#sort_by! size") { [1, 2, 3].sort_by!.size }
observe("Array#sort_by size") { [1, 2, 3].sort_by.size }
observe("Array#each_with_index size") { [1, 2, 3].each_with_index.size }
observe("Array#map size") { [1, 2, 3].map.size }
observe("Array#collect size") { [1, 2, 3].collect.size }
observe("Array#flat_map size") { [1, 2, 3].flat_map.size }
observe("Array#collect_concat size") { [1, 2, 3].collect_concat.size }
observe("Array#select size") { [1, 2, 3].select.size }
observe("Array#filter size") { [1, 2, 3].filter.size }
observe("Array#find_all size") { [1, 2, 3].find_all.size }
observe("Array#reject size") { [1, 2, 3].reject.size }
observe("Array#partition size") { [1, 2, 3].partition.size }
observe("Array#group_by size") { [1, 2, 3].group_by.size }
observe("Array#min_by size") { [1, 2, 3].min_by.size }
observe("Array#max_by size") { [1, 2, 3].max_by.size }
observe("Array#minmax_by size") { [1, 2, 3].minmax_by.size }
observe("Array#filter_map size") { [1, 2, 3].filter_map.size }
observe("Array#each_entry size") { [1, 2, 3].each_entry.size }
observe("Array#chunk size") { [1, 2, 3].chunk.size }
observe("Array#each_with_object size") { [1, 2, 3].each_with_object([]).size }
observe("Array#each size of an empty array") { [].each.size }
observe("Array#map size of an empty array") { [].map.size }
observe("Array#find size") { [1, 2, 3].find.size }
observe("Array#detect size") { [1, 2, 3].detect.size }
observe("Array#find_index size") { [1, 2, 3].find_index.size }
observe("Array#index size") { [1, 2, 3].index.size }
observe("Array#rindex size") { [1, 2, 3].rindex.size }
observe("Array#bsearch size") { [1, 2, 3].bsearch.size }
observe("Array#bsearch_index size") { [1, 2, 3].bsearch_index.size }
observe("Array#take_while size") { [1, 2, 3].take_while.size }
observe("Array#drop_while size") { [1, 2, 3].drop_while.size }
observe("Array#rfind size") { [1, 2, 3].rfind.size }
observe("Array#each_slice size of 2") { [1, 2, 3].each_slice(2).size }
observe("Array#each_slice size of 3") { [1, 2, 3].each_slice(3).size }
observe("Array#each_slice size past the end") { [1, 2, 3].each_slice(5).size }
observe("Array#each_slice size of an empty array") { [].each_slice(2).size }
observe("Array#each_slice size follows the receiver") { array = [1, 2, 3]; enumerator = array.each_slice(2); array << 4 << 5; enumerator.size }
observe("Array#each_slice elements") { [1, 2, 3].each_slice(2).to_a }
observe("Array#each_cons size of 2") { [1, 2, 3].each_cons(2).size }
observe("Array#each_cons size of 1") { [1, 2, 3].each_cons(1).size }
observe("Array#each_cons size past the end") { [1, 2, 3].each_cons(5).size }
observe("Array#each_cons size of an empty array") { [].each_cons(2).size }
observe("Array#each_cons elements") { [1, 2, 3].each_cons(2).to_a }
observe("Array#cycle size") { [1, 2, 3].cycle.size }
observe("Array#cycle size of 2") { [1, 2, 3].cycle(2).size }
observe("Array#cycle size of 0") { [1, 2, 3].cycle(0).size }
observe("Array#cycle size of -1") { [1, 2, 3].cycle(-1).size }
observe("Array#cycle size of nil") { [1, 2, 3].cycle(nil).size }
observe("Array#cycle size of 2.5") { [1, 2, 3].cycle(2.5).size }
observe("Array#cycle size of an empty array") { [].cycle.size }
observe("Array#cycle size of an empty array with a count") { [].cycle(3).size }
observe("Array#cycle size with a string") { [1, 2, 3].cycle('a').size }
observe("Array#cycle elements") { [1, 2].cycle(2).to_a }
observe("Array#combination size of 0") { [1, 2, 3].combination(0).size }
observe("Array#combination size of 2") { [1, 2, 3].combination(2).size }
observe("Array#combination size of 3") { [1, 2, 3].combination(3).size }
observe("Array#combination size of 4") { [1, 2, 3].combination(4).size }
observe("Array#combination size of -1") { [1, 2, 3].combination(-1).size }
observe("Array#combination size of ten elements") { (1..10).to_a.combination(4).size }
observe("Array#combination elements") { [1, 2, 3].combination(2).to_a }
observe("Array#permutation size") { [1, 2, 3].permutation.size }
observe("Array#permutation size of 2") { [1, 2, 3].permutation(2).size }
observe("Array#permutation size of 0") { [1, 2, 3].permutation(0).size }
observe("Array#permutation size of 4") { [1, 2, 3].permutation(4).size }
observe("Array#permutation size of an empty array") { [].permutation.size }
observe("Array#permutation elements") { [1, 2, 3].permutation(2).to_a }
observe("Array#repeated_combination size of 0") { [1, 2, 3].repeated_combination(0).size }
observe("Array#repeated_combination size of 2") { [1, 2, 3].repeated_combination(2).size }
observe("Array#repeated_combination size of 4") { [1, 2, 3].repeated_combination(4).size }
observe("Array#repeated_combination size of -1") { [1, 2, 3].repeated_combination(-1).size }
observe("Array#repeated_combination size of an empty array") { [].repeated_combination(2).size }
observe("Array#repeated_permutation size of 0") { [1, 2, 3].repeated_permutation(0).size }
observe("Array#repeated_permutation size of 2") { [1, 2, 3].repeated_permutation(2).size }
observe("Array#repeated_permutation size of 4") { [1, 2, 3].repeated_permutation(4).size }
observe("Array#repeated_permutation size of -1") { [1, 2, 3].repeated_permutation(-1).size }
observe("Array#repeated_permutation size of an empty array") { [].repeated_permutation(2).size }
observe("Hash#each size") { {a: 1, b: 2}.each.size }
observe("Hash#each_pair size") { {a: 1, b: 2}.each_pair.size }
observe("Hash#each_key size") { {a: 1, b: 2}.each_key.size }
observe("Hash#each_value size") { {a: 1, b: 2}.each_value.size }
observe("Hash#select size") { {a: 1, b: 2}.select.size }
observe("Hash#filter size") { {a: 1, b: 2}.filter.size }
observe("Hash#reject size") { {a: 1, b: 2}.reject.size }
observe("Hash#select! size") { {a: 1, b: 2}.select!.size }
observe("Hash#filter! size") { {a: 1, b: 2}.filter!.size }
observe("Hash#keep_if size") { {a: 1, b: 2}.keep_if.size }
observe("Hash#reject! size") { {a: 1, b: 2}.reject!.size }
observe("Hash#delete_if size") { {a: 1, b: 2}.delete_if.size }
observe("Hash#transform_keys size") { {a: 1, b: 2}.transform_keys.size }
observe("Hash#transform_keys! size") { {a: 1, b: 2}.transform_keys!.size }
observe("Hash#transform_values size") { {a: 1, b: 2}.transform_values.size }
observe("Hash#transform_values! size") { {a: 1, b: 2}.transform_values!.size }
observe("Hash#map size") { {a: 1, b: 2}.map.size }
observe("Hash#each_with_index size") { {a: 1, b: 2}.each_with_index.size }
observe("Hash#flat_map size") { {a: 1, b: 2}.flat_map.size }
observe("Hash#group_by size") { {a: 1, b: 2}.group_by.size }
observe("Hash#partition size") { {a: 1, b: 2}.partition.size }
observe("Hash#min_by size") { {a: 1, b: 2}.min_by.size }
observe("Hash#filter_map size") { {a: 1, b: 2}.filter_map.size }
observe("Hash#each_with_object size") { {a: 1, b: 2}.each_with_object([]).size }
observe("Hash#each size follows the receiver") { hash = {a: 1}; enumerator = hash.each; hash[:b] = 2; enumerator.size }
observe("Hash#find size") { {a: 1, b: 2}.find.size }
observe("Hash#detect size") { {a: 1, b: 2}.detect.size }
observe("Hash#find_index size") { {a: 1, b: 2}.find_index.size }
observe("Hash#take_while size") { {a: 1, b: 2}.take_while.size }
observe("Hash#drop_while size") { {a: 1, b: 2}.drop_while.size }
observe("Hash#each_slice size") { {a: 1, b: 2, c: 3}.each_slice(2).size }
observe("Hash#each_cons size") { {a: 1, b: 2, c: 3}.each_cons(2).size }
observe("Hash#cycle size") { {a: 1, b: 2}.cycle.size }
observe("Hash#cycle size of 2") { {a: 1, b: 2}.cycle(2).size }
observe("Range#each size") { (1..3).each.size }
observe("Range#reverse_each size") { (1..3).reverse_each.size }
observe("Range#map size") { (1..3).map.size }
observe("Range#each_with_index size") { (1..3).each_with_index.size }
observe("Range#select size") { (1..3).select.size }
observe("Range#group_by size") { (1..3).group_by.size }
observe("Range#each_entry size") { (1..3).each_entry.size }
observe("Range#each size of an endless range") { (1..).each.size }
observe("Range#each size of an exclusive range") { (1...3).each.size }
observe("Range#each size of a string range") { ('a'..'e').each.size }
observe("Range#each size of an empty range") { (3..1).each.size }
observe("Range#each_slice size") { (1..10).each_slice(3).size }
observe("Range#each_slice size of an endless range") { (1..).each_slice(2).size }
observe("Range#each_cons size") { (1..10).each_cons(3).size }
observe("Range#cycle size") { (1..3).cycle.size }
observe("Range#cycle size of 2") { (1..3).cycle(2).size }
observe("Range#find size") { (1..3).find.size }
observe("Range#find_index size") { (1..3).find_index.size }
observe("Range#take_while size") { (1..3).take_while.size }
observe("Struct#each size") { Struct.new(:a, :b).new(1, 2).each.size }
observe("Struct#each_pair size") { Struct.new(:a, :b).new(1, 2).each_pair.size }
observe("Struct#select size") { Struct.new(:a, :b).new(1, 2).select.size }
observe("Struct#filter size") { Struct.new(:a, :b).new(1, 2).filter.size }
observe("Struct#map size") { Struct.new(:a, :b).new(1, 2).map.size }
observe("Struct#each_with_index size") { Struct.new(:a, :b).new(1, 2).each_with_index.size }
observe("Struct#find size") { Struct.new(:a, :b).new(1, 2).find.size }
observe("Struct#each_slice size") { Struct.new(:a, :b).new(1, 2).each_slice(2).size }
observe("Set#each size") { Set[1, 2, 3].each.size }
observe("Set#map! size") { Set[1, 2, 3].map!.size }
observe("Set#collect! size") { Set[1, 2, 3].collect!.size }
observe("Set#select! size") { Set[1, 2, 3].select!.size }
observe("Set#filter! size") { Set[1, 2, 3].filter!.size }
observe("Set#keep_if size") { Set[1, 2, 3].keep_if.size }
observe("Set#reject! size") { Set[1, 2, 3].reject!.size }
observe("Set#delete_if size") { Set[1, 2, 3].delete_if.size }
observe("Set#classify size") { Set[1, 2, 3].classify.size }
observe("Set#divide size") { Set[1, 2, 3].divide.size }
observe("Set#map size") { Set[1, 2, 3].map.size }
observe("Set#each_with_index size") { Set[1, 2, 3].each_with_index.size }
observe("Set#group_by size") { Set[1, 2, 3].group_by.size }
observe("Set#find size") { Set[1, 2, 3].find.size }
observe("Set#each_slice size") { Set[1, 2, 3].each_slice(2).size }
observe("Set#cycle size of 2") { Set[1, 2, 3].cycle(2).size }
observe("String#each_char size") { 'abc'.each_char.size }
observe("String#each_char size of a multibyte string") { 'あい'.each_char.size }
observe("String#each_byte size") { 'abc'.each_byte.size }
observe("String#each_byte size of a multibyte string") { 'あい'.each_byte.size }
observe("String#each_line size") { "ab\ncd".each_line.size }
observe("String#upto size") { 'a'.upto('e').size }
observe("Integer#times size") { 3.times.size }
observe("Integer#times size of 0") { 0.times.size }
observe("Integer#times size of -3") { (-3).times.size }
observe("Integer#times size of a bignum") { (2**70).times.size }
observe("Integer#times elements") { 3.times.to_a }
observe("Integer#upto size") { 1.upto(3).size }
observe("Integer#upto size of an empty range") { 5.upto(1).size }
observe("Integer#upto size of a single element") { 3.upto(3).size }
observe("Integer#upto size with a float limit") { 1.upto(3.5).size }
observe("Integer#upto size with a string") { 1.upto('a').size }
observe("Integer#upto size with nil") { 1.upto(nil).size }
observe("Integer#upto size of a bignum") { 1.upto(2**70).size }
observe("Integer#upto elements") { 1.upto(3).to_a }
observe("Integer#downto size") { 3.downto(1).size }
observe("Integer#downto size of an empty range") { 1.downto(5).size }
observe("Integer#downto size with a float limit") { 3.downto(0.5).size }
observe("Integer#downto size with a string") { 3.downto('a').size }
observe("Integer#downto elements") { 3.downto(1).to_a }
observe("Integer#step size") { 1.step(10, 3).size }
observe("Integer#step size without a step") { 1.step(5).size }
observe("Integer#step size without a limit") { 1.step.size }
observe("Integer#step size with a nil limit and a negative step") { 1.step(nil, -2).size }
observe("Integer#step size with a negative step") { 10.step(1, -3).size }
observe("Integer#step size with a wrong direction") { 1.step(10, -3).size }
observe("Integer#step size with an empty range") { 5.step(1).size }
observe("Integer#step size with a float step") { 1.step(10, 3.0).size }
observe("Integer#step size with a fractional step") { 1.step(2, 0.1).size }
observe("Integer#step size with an infinite limit") { 1.step(Float::INFINITY).size }
observe("Integer#step size with an infinite step") { 1.step(10, Float::INFINITY).size }
observe("Integer#step size with a rational step") { 1.step(10, 1r).size }
observe("Integer#step size with a zero step") { 1.step(10, 0).size }
observe("Integer#step size with a string") { 1.step('a').size }
observe("Integer#step elements") { 1.step(10, 3).to_a }
observe("Float#step size") { 1.0.step(2.0, 0.5).size }
observe("Float#step size of a long run") { 1.0.step(2.0, 0.1).size }
observe("Float#step size with a negative step") { 2.0.step(1.0, -0.25).size }
observe("Float#step size without a limit") { 1.0.step.size }
observe("Float#step size with an empty range") { 2.0.step(1.0).size }
observe("Float#step elements") { 1.0.step(2.0, 0.5).to_a }
observe("Kernel#loop size") { loop.size }
observe("Kernel#loop size through Kernel") { Kernel.loop.size }
observe("Kernel#loop stays private") { Object.new.respond_to?(:loop) }
observe("Kernel#loop stops on break") { loop { break 5 } }
observe("Kernel#then size") { 1.then.size }
observe("Kernel#yield_self size") { 1.yield_self.size }
observe("Kernel#then size of an array") { [1, 2, 3].then.size }
observe("Kernel#then result") { 1.then { |value| value + 1 } }
observe("Enumerator.produce size") { Enumerator.produce(1) { |value| value + 1 }.size }
observe("Enumerator.produce elements") { Enumerator.produce(1) { |value| value + 1 }.take(3) }
observe("Enumerator#with_index size") { [1, 2, 3].each.with_index.size }
observe("Enumerator#with_index size with an offset") { [1, 2, 3].each.with_index(1).size }
observe("Enumerator#with_index size of a sized enumerator") { [1, 2, 3].each_slice(2).with_index.size }
observe("Enumerator#with_index size of an unsized enumerator") { [1, 2, 3].find.with_index.size }
observe("Enumerator#with_index elements") { [5, 6].each.with_index(1).to_a }
observe("Enumerator#each_with_index size") { [1, 2, 3].each.each_with_index.size }
observe("Enumerator#with_object size") { [1, 2, 3].each.with_object([]).size }
observe("Enumerator#each_with_object size") { [1, 2, 3].each.each_with_object([]).size }
observe("Enumerator#each size without arguments") { [1, 2, 3].each_slice(2).each.size }
observe("Enumerator#each size with arguments") { [1, 2, 3].each.each(1).size }
observe("Enumerator#size of a duplicate") { enumerator = [1, 2, 3].each_slice(2); [enumerator.dup.size, enumerator.clone.size] }
observe("Enumerator#size after next") { enumerator = [1, 2, 3].each; enumerator.next; enumerator.size }
observe("Enumerator::Chain#each size") { [1, 2].chain([3]).each(1).size }
observe("Enumerable#map size of a collection with a size") { CountedCollection.new.map.size }
observe("Enumerable#each_with_index size of a collection with a size") { CountedCollection.new.each_with_index.size }
observe("Enumerable#each_slice size of a collection with a size") { CountedCollection.new.each_slice(2).size }
observe("Enumerable#each_cons size of a collection with a size") { CountedCollection.new.each_cons(2).size }
observe("Enumerable#cycle size of a collection with a size") { CountedCollection.new.cycle(2).size }
observe("Enumerable#find size of a collection with a size") { CountedCollection.new.find.size }
observe("Enumerable#map size of a collection without a size") { UncountedCollection.new.map.size }
observe("Enumerable#each_with_index size of a collection without a size") { UncountedCollection.new.each_with_index.size }
observe("Enumerable#each_slice size of a collection without a size") { UncountedCollection.new.each_slice(2).size }
observe("Enumerable#each_cons size of a collection without a size") { UncountedCollection.new.each_cons(2).size }
observe("Enumerable#cycle size of a collection without a size") { UncountedCollection.new.cycle.size }
observe("Enumerable#cycle size of a collection without a size with a count") { UncountedCollection.new.cycle(2).size }
observe("Enumerable#each_entry size of a collection without a size") { UncountedCollection.new.each_entry.size }

observe("Enumerable#lazy size") { [1, 2, 3].lazy.size }
observe("Enumerable#lazy size of an empty array") { [].lazy.size }
observe("Enumerable#lazy size of a collection without a size") { UncountedCollection.new.lazy.size }
observe("Enumerable#lazy size of an endless range") { (1..).lazy.size }
observe("Enumerator::Lazy#map size") { [1, 2, 3].lazy.map { |value| value }.size }
observe("Enumerator::Lazy#collect size") { [1, 2, 3].lazy.collect { |value| value }.size }
observe("Enumerator::Lazy#select size") { [1, 2, 3].lazy.select { |value| value }.size }
observe("Enumerator::Lazy#reject size") { [1, 2, 3].lazy.reject { |value| value }.size }
observe("Enumerator::Lazy#take_while size") { [1, 2, 3].lazy.take_while { |value| value }.size }
observe("Enumerator::Lazy#drop_while size") { [1, 2, 3].lazy.drop_while { |value| value }.size }
observe("Enumerator::Lazy#flat_map size") { [1, 2, 3].lazy.flat_map { |value| [value] }.size }
observe("Enumerator::Lazy#uniq size") { [1, 2, 3].lazy.uniq.size }
observe("Enumerator::Lazy#zip size") { [1, 2, 3].lazy.zip([1]).size }
observe("Enumerator::Lazy#take size") { [1, 2, 3].lazy.take(2).size }
observe("Enumerator::Lazy#take size past the end") { [1, 2, 3].lazy.take(5).size }
observe("Enumerator::Lazy#take size of 0") { [1, 2, 3].lazy.take(0).size }
observe("Enumerator::Lazy#take size of an endless range") { (1..).lazy.take(4).size }
observe("Enumerator::Lazy#drop size") { [1, 2, 3].lazy.drop(1).size }
observe("Enumerator::Lazy#drop size past the end") { [1, 2, 3].lazy.drop(5).size }
observe("Enumerator::Lazy#drop size of an endless range") { (1..).lazy.drop(4).size }
observe("Enumerator::Lazy#with_index size") { [1, 2, 3].lazy.with_index.size }
observe("Enumerator::Lazy#each_with_index size") { [1, 2, 3].lazy.each_with_index.size }
observe("Enumerator::Lazy#each_slice size") { [1, 2, 3].lazy.each_slice(2).size }
observe("Enumerator::Lazy#each_cons size") { [1, 2, 3].lazy.each_cons(2).size }
observe("Enumerator::Lazy#lazy size") { [1, 2, 3].lazy.lazy.size }
observe("Enumerator::Lazy#each size") { [1, 2, 3].lazy.each.size }
observe("Enumerator::Lazy#map size chained with take") { (1..Float::INFINITY).lazy.map { |value| value * 2 }.take(3).size }
observe("Enumerator::Lazy#map elements chained with take") { (1..Float::INFINITY).lazy.map { |value| value * 2 }.take(3).to_a }
observe("Enumerator::Lazy#each size with arguments") { [1, 2, 3].lazy.each(1).size }
observe("Enumerator::Lazy#new size") { Enumerator::Lazy.new([1, 2, 3], 3) { |yielder, value| yielder << value }.size }
observe("Enumerator::Lazy#new without a size") { Enumerator::Lazy.new([1, 2, 3]) { |yielder, value| yielder << value }.size }
observe("Enumerator::Lazy#new elements") { Enumerator::Lazy.new([1, 2, 3], 3) { |yielder, value| yielder << value * 2 }.to_a }
observe("Enumerator::Lazy#take elements") { (1..Float::INFINITY).lazy.take(3).to_a }
observe("Enumerator::Lazy#drop elements") { (1..5).lazy.drop(2).to_a }
observe("Enumerator::Lazy#lazy identity") { lazy = [1, 2, 3].lazy; lazy.lazy.equal?(lazy) }

observe("Enumerator#size of an unsized to_enum on a sized receiver") { [1, 2, 3].to_enum(:each).size }
observe("Enumerator#size of an unsized to_enum with arguments") { [1, 2, 3].enum_for(:each_slice, 2).size }
observe("Enumerator#size of an unsized to_enum on a hash") { {a: 1, b: 2}.to_enum(:each).size }
observe("Enumerator#size of an unsized to_enum on a string") { 'abc'.to_enum(:each_char).size }
observe("Enumerator#size of an unsized to_enum on a range") { (1..3).to_enum(:each).size }
observe("Enumerator#size of an unsized to_enum on an integer") { 3.to_enum(:times).size }
observe("Kernel#to_enum of a collection with a size, map") { CountedCollection.new.to_enum(:map).size }
observe("Kernel#to_enum of a collection with a size, each_slice") { CountedCollection.new.to_enum(:each_slice, 2).size }
observe("Kernel#to_enum of a collection with a size, each") { CountedCollection.new.to_enum(:each).size }
observe("Kernel#enum_for of a lazy enumerator without a size block") { [1, 2, 3].lazy.enum_for(:each_slice, 2).size }
observe("Kernel#to_enum of a lazy enumerator with a size block") { [1, 2, 3].lazy.to_enum(:each_slice, 2) { 7 }.size }

check_finish
