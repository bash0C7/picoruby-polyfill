module Kernel
  def to_enum(method = :each, *args, **options, &size)
    enumerator = Enumerator.allocate
    enumerator.send(:__initialize_without_size, self, method, *args, **options)
    enumerator.instance_variable_set(:@__size_function, size) if size
    enumerator
  end

  alias enum_for to_enum
end

class Enumerator
  alias __initialize_without_size initialize

  def initialize(*args, **options, &block)
    if block
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)" if args.size > 1
      __initialize_without_size(&block)
      @__size_value = args[0]
    else
      raise ArgumentError, "tried to create Proc object without a block"
    end
  end

  def size
    function = @__size_function
    return function.call(*@args) if function
    value = @__size_value
    return value.call if value.respond_to?(:call)
    value
  end

  class << self
    alias __produce_without_size produce

    def produce(*args, &block)
      enumerator = __produce_without_size(*args, &block)
      enumerator.instance_variable_set(:@__size_value, Float::INFINITY)
      enumerator
    end
  end
end

receiver_size = lambda do |receiver, _|
  receiver.size if receiver.respond_to?(:size)
end

interval_size = lambda do |from, to, step|
  unless to.is_a?(Numeric)
    detail = to.nil? || to == true || to == false || to.is_a?(Symbol) ? to.inspect : to.class
    raise ArgumentError, "comparison of #{from.class} with #{detail} failed"
  end
  if from.is_a?(Float) || to.is_a?(Float) || step.is_a?(Float)
    from = from.to_f
    to = to.to_f
    step = step.to_f
    if step == 0
      Float::INFINITY
    elsif step.infinite?
      (step > 0 ? from <= to : from >= to) ? 1 : 0
    else
      count = (to - from) / step
      error = (from.abs + to.abs + (to - from).abs) / step.abs * Float::EPSILON
      error = 0.5 if error > 0.5
      if count < 0
        0
      elsif count.infinite?
        count
      else
        count = (count + error).floor
        last = (count + 1) * step + from
        count += 1 if from < to && last <= to || from > to && last >= to
        count + 1
      end
    end
  elsif step == 0
    Float::INFINITY
  elsif step > 0 ? from > to : from < to
    0
  else
    ((to - from) / step).floor + 1
  end
end

stepping_size = lambda do |receiver, args|
  limit = args[0]
  step = args[1].nil? ? 1 : args[1]
  limit.nil? ? Float::INFINITY : interval_size.call(receiver, limit, step)
end

integer_of = lambda do |value|
  if value.respond_to?(:to_int)
    value.to_int
  else
    raise TypeError, "no implicit conversion of #{value.class} into Integer"
  end
end

combinations = lambda do |total, count|
  if count < 0 || count > total
    0
  else
    count = total - count if count > total - count
    result = 1
    1.upto(count) { |index| result = result * (total - count + index) / index }
    result
  end
end

slice_size = lambda do |receiver, args|
  count = integer_of.call(args[0])
  size = receiver_size.call(receiver, args)
  if size.nil? || size.is_a?(Float) && size.infinite?
    size
  else
    (size + count - 1) / count
  end
end

cons_size = lambda do |receiver, args|
  width = integer_of.call(args[0])
  size = receiver_size.call(receiver, args)
  if size.nil? || size.is_a?(Float) && size.infinite?
    size
  else
    count = size - width + 1
    count < 0 ? 0 : count
  end
end

cycle_size = lambda do |receiver, args|
  size = receiver_size.call(receiver, args)
  times = args[0].nil? || receiver.is_a?(Array) && size == 0 ? nil : integer_of.call(args[0])
  if size.nil? || size == 0
    size
  elsif times.nil?
    Float::INFINITY
  else
    times <= 0 ? 0 : size * times
  end
end

permutation_size = lambda do |receiver, args|
  total = receiver.size
  count = args[0].nil? ? total : integer_of.call(args[0])
  if count < 0 || count > total
    0
  else
    result = 1
    count.times { |index| result *= total - index }
    result
  end
end

repeated_combination_size = lambda do |receiver, args|
  total = receiver.size
  count = integer_of.call(args[0])
  if count < 0
    0
  elsif count == 0
    1
  elsif total == 0
    0
  else
    combinations.call(total + count - 1, count)
  end
end

repeated_permutation_size = lambda do |receiver, args|
  count = integer_of.call(args[0])
  count < 0 ? 0 : receiver.size**count
end

Enumerator.instance_variable_set(:@__sizers, {
  receiver: receiver_size,
  slice: slice_size,
  cons: cons_size,
  cycle: cycle_size,
  combination: ->(receiver, args) { combinations.call(receiver.size, integer_of.call(args[0])) },
  permutation: permutation_size,
  repeated_combination: repeated_combination_size,
  repeated_permutation: repeated_permutation_size,
  bytesize: ->(receiver, _) { receiver.bytesize },
  times: ->(receiver, _) { receiver < 0 ? 0 : receiver },
  upto: ->(receiver, args) { interval_size.call(receiver, args[0], 1) },
  downto: ->(receiver, args) { interval_size.call(receiver, args[0], -1) },
  step: stepping_size,
  one: ->(_, _) { 1 },
  infinity: ->(_, _) { Float::INFINITY }
})

class Enumerator
  def self.__size(kind, receiver, *args)
    @__sizers[kind].call(receiver, args)
  end
end

module Kernel
  module_function def loop
    return to_enum(:loop) { Enumerator.__size(:infinity, self) } unless block_given?

    while true
      yield
    end
  rescue StopIteration => e
    e.result
  end
end

class Array
  def each
    return to_enum(:each) { Enumerator.__size(:receiver, self) } unless block_given?

    idx = 0
    while idx < length
      yield self[idx]
      idx += 1
    end
    self
  end

  def each_index
    return to_enum(:each_index) { Enumerator.__size(:receiver, self) } unless block_given?

    idx = 0
    while idx < length
      yield idx
      idx += 1
    end
    self
  end

  def collect!
    return to_enum(:collect!) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    idx = 0
    len = size
    while idx < len
      self[idx] = yield(self[idx])
      idx += 1
    end
    self
  end
  alias map! collect!

  def reverse_each
    return to_enum(:reverse_each) { Enumerator.__size(:receiver, self) } unless block_given?

    i = self.size - 1
    while i>=0
      yield(self[i])
      i -= 1
    end
    self
  end

  def delete_if
    return to_enum(:delete_if) { Enumerator.__size(:receiver, self) } unless block_given?

    result = []
    idx = 0
    len = size
    while idx < len
      elem = self[idx]
      result << elem unless yield(elem)
      idx += 1
    end

    self.replace(result)
  end

  def reject!
    return to_enum(:reject!) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    result = []
    idx = 0
    len = size
    while idx < len
      elem = self[idx]
      result << elem unless yield(elem)
      idx += 1
    end

    return nil if len == result.size

    self.replace(result)
  end

  def keep_if
    return to_enum(:keep_if) { Enumerator.__size(:receiver, self) } unless block_given?

    result = []
    idx = 0
    len = size
    while idx < len
      elem = self[idx]
      result << elem if yield(elem)
      idx += 1
    end

    self.replace(result)
  end

  def select!
    return to_enum(:select!) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    result = []
    idx = 0
    len = size
    while idx < len
      elem = self[idx]
      result << elem if yield(elem)
      idx += 1
    end

    return nil if len == result.size

    self.replace(result)
  end
  alias filter! select!

  def __combination(mode, k)
    k = Integer.__ensure(k)
    return to_enum(mode, k) { Enumerator.__size(mode, self, k) } unless block_given?

    case k
    when 0
      yield []
    when 1
      i = 0
      while i < self.size
        yield [self[i]]
        i += 1
      end
    else
      if state = __combination_init(mode, k)
        while tmp = __combination_next(state)
          yield tmp
        end
      end
    end

    self
  end

  def sort_by
    return to_enum(:sort_by) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = []
    self.each_with_index {|e, i|
      ary.push([yield(e), i])
    }
    if ary.size > 1
      ary.sort!
    end
    ary.collect! {|e,i| self[i]}
  end

  def sort_by!
    return to_enum(:sort_by!) { Enumerator.__size(:receiver, self) } unless block_given?
    self.replace(self.sort_by { |e| yield(e) })
  end

end

module Enumerable
  def collect
    return to_enum(:collect) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = []
    self.each {|*val| ary.push(yield(*val))}
    ary
  end
  alias map collect

  def each_with_index(*args)
    return to_enum(:each_with_index, *args) { Enumerator.__size(:receiver, self) } unless block_given?

    i = 0
    self.each(*args) {|*val|
      yield(val.__svalue, i)
      i += 1
    }
    self
  end

  def find_all
    return to_enum(:find_all) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = []
    self.each {|*val|
      ary.push(val.__svalue) if yield(*val)
    }
    ary
  end
  alias select find_all
  alias filter find_all

  def partition
    return to_enum(:partition) { Enumerator.__size(:receiver, self) } unless block_given?

    ary_T = []
    ary_F = []
    self.each {|*val|
      if yield(*val)
        ary_T.push(val.__svalue)
      else
        ary_F.push(val.__svalue)
      end
    }
    [ary_T, ary_F]
  end

  def reject
    return to_enum(:reject) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = []
    self.each {|*val|
      ary.push(val.__svalue) unless yield(*val)
    }
    ary
  end

  def each_cons(n)
    n = Integer.__ensure(n)
    raise ArgumentError, "invalid size" if n <= 0

    return to_enum(:each_cons,n) { Enumerator.__size(:cons, self, n) } unless block_given?
    ary = []
    n = n.to_i
    self.each do |*val|
      ary.shift if ary.size == n
      ary << val.__svalue
      yield(ary.dup) if ary.size == n
    end
    nil
  end

  def each_slice(n)
    n = Integer.__ensure(n)
    raise ArgumentError, "invalid slice size" if n <= 0

    return to_enum(:each_slice,n) { Enumerator.__size(:slice, self, n) } unless block_given?
    ary = []
    n = n.to_i
    self.each do |*val|
      ary << val.__svalue
      if ary.size == n
        yield(ary)
        ary = []
      end
    end
    yield(ary) unless ary.empty?
    nil
  end

  def group_by
    return to_enum(:group_by) { Enumerator.__size(:receiver, self) } unless block_given?

    h = {}
    self.each do |*val|
      key = yield(*val)
      sv = val.__svalue
      h.key?(key) ? (h[key] << sv) : (h[key] = [sv])
    end
    h
  end

  def sort_by
    return to_enum(:sort_by) { Enumerator.__size(:receiver, self) } unless block_given?
    self.to_a.sort_by { |e| yield(e) }
  end

  def flat_map
    return to_enum(:flat_map) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = []
    self.each do |*e|
      e2 = yield(*e)
      if Array === e2
        ary.concat(e2)
      else
        ary.push(e2)
      end
    end
    ary
  end
  alias collect_concat flat_map

  def max_by
    return to_enum(:max_by) { Enumerator.__size(:receiver, self) } unless block_given?

    first = true
    max = nil
    max_cmp = nil

    self.each do |*val|
      if first
        max = val.__svalue
        max_cmp = yield(*val)
        first = false
      else
        value = yield(*val)
        cmp = (value <=> max_cmp)
        raise ArgumentError, "comparison of #{value.class} with #{max_cmp.class} failed" if cmp.nil?
        if cmp > 0
          max = val.__svalue
          max_cmp = value
        end
      end
    end
    max
  end

  def min_by
    return to_enum(:min_by) { Enumerator.__size(:receiver, self) } unless block_given?

    first = true
    min = nil
    min_cmp = nil

    self.each do |*val|
      if first
        min = val.__svalue
        min_cmp = yield(*val)
        first = false
      else
        value = yield(*val)
        cmp = (value <=> min_cmp)
        raise ArgumentError, "comparison of #{value.class} with #{min_cmp.class} failed" if cmp.nil?
        if cmp < 0
          min = val.__svalue
          min_cmp = value
        end
      end
    end
    min
  end

  def minmax_by
    return to_enum(:minmax_by) { Enumerator.__size(:receiver, self) } unless block_given?

    max = nil
    max_cmp = nil
    min = nil
    min_cmp = nil
    first = true

    self.each do |*val|
      if first
        max = min = val.__svalue
        max_cmp = min_cmp = yield(*val)
        first = false
      else
        value = yield(*val)
        cmp = (value <=> max_cmp)
        raise ArgumentError, "comparison of #{value.class} with #{max_cmp.class} failed" if cmp.nil?
        if cmp > 0
          max = val.__svalue
          max_cmp = value
        end
        cmp = (value <=> min_cmp)
        raise ArgumentError, "comparison of #{value.class} with #{min_cmp.class} failed" if cmp.nil?
        if cmp < 0
          min = val.__svalue
          min_cmp = value
        end
      end
    end
    [min, max]
  end

  def each_with_object(obj)
    return to_enum(:each_with_object, obj) { Enumerator.__size(:receiver, self) } unless block_given?

    self.each {|*val| yield(val.__svalue, obj) }
    obj
  end

  def reverse_each
    return to_enum(:reverse_each) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = self.to_a
    i = ary.size - 1
    while i>=0
      yield(ary[i])
      i -= 1
    end
    self
  end

  def cycle(*args)
    nv = args[0]
    return to_enum(:cycle, nv) { Enumerator.__size(:cycle, self, nv) } unless block_given?

    n = nil

    if nv.nil?
      n = -1
    else
      n = Integer.__ensure(nv)
      return nil if n <= 0
    end

    ary = []
    each do |*i|
      ary.push(i)
      yield(*i)
    end
    return nil if ary.empty?

    while n < 0 || 0 < (n -= 1)
      ary.each do |i|
        yield(*i)
      end
    end

    nil
  end

  def filter_map
    return to_enum(:filter_map) { Enumerator.__size(:receiver, self) } unless block_given?

    ary = []
    self.each do |*x|
      x = yield(*x)
      ary.push x if x
    end
    ary
  end

  def each_entry(*args)
    return to_enum(:each_entry) { Enumerator.__size(:receiver, self) } unless block_given?
    self.each do |*a|
      yield a.__svalue
    end
    return self
  end

  def chunk
    return to_enum(:chunk) { Enumerator.__size(:receiver, self) } unless block_given?

    enum = self
    Enumerator.new do |y|
      last_value, arr = nil, []
      enum.each do |element|
        value = yield(element)
        case value
        when :_alone
          y.yield [last_value, arr] if arr.size > 0
          y.yield [value, [element]]
          last_value, arr = nil, []
        when :_separator, nil
          y.yield [last_value, arr] if arr.size > 0
          last_value, arr = nil, []
        when last_value
          arr << element
        else
          raise 'symbols beginning with an underscore are reserved' if Symbol === value && value.to_s[0] == '_'
          y.yield [last_value, arr] if arr.size > 0
          last_value, arr = value, [element]
        end
      end
      y.yield [last_value, arr] if arr.size > 0
    end
  end

end

class Hash
  def each
    return to_enum(:each) { Enumerator.__size(:receiver, self) } unless block_given?

    keys = self.keys
    vals = self.values
    len = self.size
    i = 0
    while i < len
      yield([keys[i], vals[i]])
      i += 1
    end
    self
  end
  alias each_pair each

  def each_key
    return to_enum(:each_key) { Enumerator.__size(:receiver, self) } unless block_given?

    self.keys.each {|k| yield(k)}
    self
  end

  def each_value
    return to_enum(:each_value) { Enumerator.__size(:receiver, self) } unless block_given?

    self.values.each {|v| yield(v)}
    self
  end

  def reject!
    return to_enum(:reject!) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    keys = []
    self.each {|k,v|
      if yield([k, v])
        keys.push(k)
      end
    }
    return nil if keys.size == 0
    keys.each {|k|
      self.delete(k)
    }
    self
  end

  def reject
    return to_enum(:reject) { Enumerator.__size(:receiver, self) } unless block_given?

    h = {}
    h.compare_by_identity if compare_by_identity?
    self.each {|k,v|
      unless yield([k, v])
        h[k] = v
      end
    }
    h
  end

  def select!
    return to_enum(:select!) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    keys = []
    self.each {|k,v|
      unless yield([k, v])
        keys.push(k)
      end
    }
    return nil if keys.size == 0
    keys.each {|k|
      self.delete(k)
    }
    self
  end
  alias filter! select!

  def select
    return to_enum(:select) { Enumerator.__size(:receiver, self) } unless block_given?

    h = {}
    h.compare_by_identity if compare_by_identity?
    self.each {|k,v|
      if yield([k, v])
        h[k] = v
      end
    }
    h
  end
  alias filter select

  def delete_if
    return to_enum(:delete_if) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    self.each do |k, v|
      self.delete(k) if yield(k, v)
    end
    self
  end

  def keep_if
    return to_enum(:keep_if) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?

    self.each do |k, v|
      unless yield([k, v])
        self.delete(k)
      end
    end
    self
  end

  def transform_keys
    return to_enum(:transform_keys) { Enumerator.__size(:receiver, self) } unless block_given?
    hash = {}
    self.keys.each do |k|
      new_key = yield(k)
      hash[new_key] = self[k]
    end
    hash
  end

  def transform_keys!
    return to_enum(:transform_keys!) { Enumerator.__size(:receiver, self) } unless block_given?
    hash = {}
    hash.compare_by_identity if compare_by_identity?
    self.keys.each do |k|
      hash[yield(k)] = self[k]
    end
    self.replace(hash)
    self
  end

  def transform_values
    return to_enum(:transform_values) { Enumerator.__size(:receiver, self) } unless block_given?
    hash = {}
    hash.compare_by_identity if compare_by_identity?
    self.keys.each do |k|
      hash[k] = yield(self[k])
    end
    hash
  end

  def transform_values!
    return to_enum(:transform_values!) { Enumerator.__size(:receiver, self) } unless block_given?
    raise FrozenError, "can't modify frozen #{self.class}" if frozen?
    self.keys.each do |k|
      self[k] = yield(self[k])
    end
    self
  end

end

class Integer
  def downto(num)
    return to_enum(:downto, num) { Enumerator.__size(:downto, self, num) } unless block_given?

    i = self.to_i
    while i >= num
      yield i
      i -= 1
    end
    self
  end

  def times
    return to_enum(:times) { Enumerator.__size(:times, self) } unless block_given?

    i = 0
    while i < self
      yield i
      i += 1
    end
    self
  end

  def upto(num)
    return to_enum(:upto, num) { Enumerator.__size(:upto, self, num) } unless block_given?

    i = self.to_i
    while i <= num
      yield i
      i += 1
    end
    self
  end

  def step(*args)
    num = args[0]
    step = args.length > 1 ? args[1] : 1
    raise ArgumentError, "step can't be 0" if step == 0
    return to_enum(:step, num, step) { Enumerator.__size(:step, self, num, step) } unless block_given?

    i = __coerce_step_counter(step)
    if num == self || step.infinite?
      yield(i) if step > 0 && i <= (num||i) || step < 0 && i >= (num||-i)
    elsif num == nil
      while true
        yield(i)
        i += step
      end
    elsif step > 0
      while i <= num
        yield(i)
        i += step
      end
    else
      while i >= num
        yield(i)
        i += step
      end
    end
    self
  end

end

class Float
  def step(*args)
    num = args[0]
    step = args.length > 1 ? args[1] : 1
    raise ArgumentError, "step can't be 0" if step == 0
    return to_enum(:step, num, step) { Enumerator.__size(:step, self, num, step) } unless block_given?

    i = self
    if num == self || step.infinite?
      yield(i) if step > 0 && i <= (num||i) || step < 0 && i >= (num||-i)
    elsif num == nil
      while true
        yield(i)
        i += step
      end
    elsif step > 0
      while i <= num
        yield(i)
        i += step
      end
    else
      while i >= num
        yield(i)
        i += step
      end
    end
    self
  end

end

class Range
  def each
    return to_enum(:each) { Enumerator.__size(:receiver, self) } unless block_given?

    val = self.begin
    last = self.end

    if Integer === val && last.nil?
      i = val
      while true
        yield(i)
        i += 1
      end
      return self
    end

    if String === val && last.nil?
      if val.respond_to? :__upto_endless
        return val.__upto_endless { |*s| yield(*s) }
      else
        str_each = true
      end
    end

    if Symbol === val && (last.nil? || Symbol === last) && val.respond_to?(:succ)
      name = val.to_s
      if last.nil?
        return name.__upto_endless { |s| yield s.to_sym } if name.respond_to? :__upto_endless
      elsif name.respond_to? :upto
        name.upto(last.to_s, exclude_end?) { |s| yield s.to_sym }
        return self
      end
    end

    if Integer === val && Integer === last
      lim = last
      lim += 1 unless exclude_end?
      i = val
      while i < lim
        yield(i)
        i += 1
      end
      return self
    end

    if String === val && String === last
      if val.respond_to? :upto
        return val.upto(last, exclude_end?) { |s| yield(s) }
      else
        str_each = true
      end
    end

    raise TypeError, "can't iterate" unless val.respond_to? :succ

    return self if (val <=> last) > 0

    while (val <=> last) < 0
      yield(val)
      val = val.succ
      if str_each
        break if val.size > last.size
      end
    end

    yield(val) if !exclude_end? && (val <=> last) == 0
    self
  end

end

class String
  def each_byte
    return to_enum(:each_byte) { Enumerator.__size(:bytesize, self) } unless block_given?
    pos = 0
    while pos < bytesize
      yield(getbyte(pos))
      pos += 1
    end
    self
  end

  def each_char
    return to_enum(:each_char) { Enumerator.__size(:receiver, self) } unless block_given?
    pos = 0
    while pos < self.size
      yield(self[pos])
      pos += 1
    end
    self
  end

end

class Array
  def permutation(*args)
    n = args.empty? ? self.size : args[0]
    return __combination(:permutation, n) unless block_given?
    __combination(:permutation, n) { |value| yield(value) }
  end

  def combination(n)
    return __combination(:combination, n) unless block_given?
    __combination(:combination, n) { |value| yield(value) }
  end

  def repeated_combination(n)
    return __combination(:repeated_combination, n) unless block_given?
    __combination(:repeated_combination, n) { |value| yield(value) }
  end

  def repeated_permutation(n)
    return __combination(:repeated_permutation, n) unless block_given?
    __combination(:repeated_permutation, n) { |value| yield(value) }
  end
end

class Enumerator
  def each(*argv)
    obj = self
    if 0 < argv.length
      obj = self.dup
      args = obj.instance_eval{@args}
      if !args.empty?
        args = args.dup
        args.concat argv
      else
        args = argv.dup
      end
      obj.instance_eval{@args = args}
      obj.instance_variable_set(:@__size_function, nil)
      obj.instance_variable_set(:@__size_value, nil)
    end
    return obj unless block_given?
    __enumerator_block_call { |*values| yield(*values) }
  end
end

class Enumerator
  def with_index(*args)
    offset = args.empty? ? 0 : args[0]
    return to_enum(:with_index, offset) { Enumerator.__size(:receiver, self) } unless block_given?

    if offset.nil?
      offset = 0
    else
      offset = Integer.__ensure(offset)
    end

    n = offset - 1
    __enumerator_block_call do |*i|
      n += 1
      yield(i.__svalue, n)
    end
  end

  def each_with_index
    return with_index(0) unless block_given?
    with_index(0) { |*values| yield(*values) }
  end

  def with_object(object)
    return to_enum(:with_object, object) { Enumerator.__size(:receiver, self) } unless block_given?

    __enumerator_block_call do |i|
      yield([i,object])
    end
    object
  end

end

module Kernel
  def yield_self
    return to_enum(:yield_self) { Enumerator.__size(:one, self) } unless block_given?
    yield(self)
  end
  alias then yield_self

end

class Set
  def each
    return to_enum(:each) { Enumerator.__size(:receiver, self) } unless block_given?
    to_a.each { |e| yield(e) }
    self
  end

  def delete_if
    return to_enum(:delete_if) { Enumerator.__size(:receiver, self) } unless block_given?
    select { yield _1 }.each { delete(_1) }
    self
  end

  def keep_if
    return to_enum(:keep_if) { Enumerator.__size(:receiver, self) } unless block_given?
    reject { yield _1 }.each { delete(_1) }
    self
  end

  def collect!
    return to_enum(:collect!) { Enumerator.__size(:receiver, self) } unless block_given?
    set = self.class.new
    each { set << yield(_1) }
    replace(set)
  end
  alias map! collect!

  def reject!
    return to_enum(:reject!) { Enumerator.__size(:receiver, self) } unless block_given?
    n = size
    delete_if { |e| yield(e) }
    size == n ? nil : self
  end

  def select!
    return to_enum(:select!) { Enumerator.__size(:receiver, self) } unless block_given?
    n = size
    keep_if { |e| yield(e) }
    size == n ? nil : self
  end
  alias filter! select!

  def classify
    return to_enum(:classify) { Enumerator.__size(:receiver, self) } unless block_given?
    h = {}
    each {|i|
      x = yield(i)
      (h[x] ||= self.class.new).add(i)
    }
    h
  end

  def divide(&func)
    return to_enum(:divide) { Enumerator.__size(:receiver, self) } unless block_given?

    if func.arity == 2
      raise NotImplementedError, "Set#divide with 2 arity block is not implemented."
    end

    Set.new(classify(&func).values)
  end

end

class Struct
  def each
    return to_enum(:each) { Enumerator.__size(:receiver, self) } unless block_given?
    self.class.members.each {|field|
      yield(self[field])
    }
    self
  end

  def each_pair
    return to_enum(:each_pair) { Enumerator.__size(:receiver, self) } unless block_given?
    self.class.members.each {|field|
      yield(field.to_sym, self[field])
    }
    self
  end

  def select
    return to_enum(:select) { Enumerator.__size(:receiver, self) } unless block_given?
    ary = []
    self.class.members.each {|field|
      val = self[field]
      ary.push(val) if yield(val)
    }
    ary
  end
  alias filter select

end

module Enumerable
  def lazy
    Enumerator::Lazy.new(self, -> { size if respond_to?(:size) })
  end
end

if Enumerator.const_defined?(:Lazy)
  class Enumerator
    class Lazy
      def initialize(*args)
        obj = args[0]
        has_block = block_given?
        super() { |yielder|
          begin
            obj.each { |x|
              if has_block
                yield(yielder, x)
              else
                yielder << x
              end
            }
          rescue StopIteration
          end
        }
        @__size_value = args[1]
      end

      def lazy
        self
      end

      def to_enum(*args)
        meth = args.empty? ? :each : args.shift
        unless self.respond_to?(meth)
          raise ArgumentError, "undefined method #{meth}"
        end
        size = proc { |*sizing| yield(*sizing) } if block_given?
        lz = Lazy.new(self)
        obj = self
        lz.instance_eval {
          @obj = obj
          @meth = meth
          @args = args
          @__size_function = size
        }
        lz
      end
      alias enum_for to_enum

      def map
        source = self
        Lazy.new(self, -> { source.size }) { |yielder, val|
          yielder << yield(val)
        }
      end
      alias collect map

      def zip(*args)
        has_block = block_given?
        enums = [self] + args
        source = self
        Lazy.new(self, -> { source.size }) { |yielder, val|
          ary = enums.map { |e| e.next }
          if has_block
            yielder << yield(ary)
          else
            yielder << ary
          end
        }
      end

      def drop(n)
        source = self
        dropped = 0
        Lazy.new(self, -> { total = source.size; total.nil? ? nil : (total - n < 0 ? 0 : total - n) }) { |yielder, val|
          if dropped < n
            dropped += 1
          else
            yielder << val
          end
        }
      end

      def take(n)
        if n == 0
          return Lazy.new(self, 0) { raise StopIteration }
        end
        source = self
        taken = 0
        Lazy.new(self, -> { total = source.size; total.nil? || total < n ? total : n }) { |yielder, val|
          yielder << val
          taken += 1
          if taken >= n
            raise StopIteration
          end
        }
      end
    end
  end
end
