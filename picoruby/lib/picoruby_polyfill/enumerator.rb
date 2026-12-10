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
    return value unless value.nil?
    Enumerator.instance_variable_get(:@__size_rules).each do |owners, names, size_of|
      return size_of.call(@obj, @args) if names.include?(@meth) && owners.any? { |owner| @obj.is_a?(owner) }
    end
    nil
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

set = Object.const_defined?(:Set) ? Set : Array

Enumerator.instance_variable_set(:@__size_rules, [
  [[Enumerable], %i[each_with_index each_with_object map collect flat_map collect_concat select filter find_all reject partition group_by min_by max_by minmax_by sort_by filter_map each_entry reverse_each chunk], receiver_size],
  [[Enumerable], %i[each_slice], slice_size],
  [[Enumerable], %i[each_cons], cons_size],
  [[Enumerable], %i[cycle], cycle_size],
  [[Enumerator], %i[with_index each_with_index with_object], receiver_size],
  [[Array, Hash, Range, Struct, set], %i[each], ->(receiver, args) { receiver_size.call(receiver, args) if args.empty? }],
  [[Array, Hash, set, Struct], %i[each_index each_pair each_key each_value map! collect! select! filter! keep_if reject! delete_if sort_by! transform_keys transform_keys! transform_values transform_values! classify divide], receiver_size],
  [[Array], %i[combination], ->(receiver, args) { combinations.call(receiver.size, integer_of.call(args[0])) }],
  [[Array], %i[permutation], permutation_size],
  [[Array], %i[repeated_combination], repeated_combination_size],
  [[Array], %i[repeated_permutation], repeated_permutation_size],
  [[String], %i[each_char each_codepoint], receiver_size],
  [[String], %i[each_byte], ->(receiver, _) { receiver.bytesize }],
  [[Integer], %i[times], ->(receiver, _) { receiver < 0 ? 0 : receiver }],
  [[Integer], %i[upto], ->(receiver, args) { interval_size.call(receiver, args[0], 1) }],
  [[Integer], %i[downto], ->(receiver, args) { interval_size.call(receiver, args[0], -1) }],
  [[Integer, Float], %i[step], stepping_size],
  [[Object], %i[then yield_self], ->(_, _) { 1 }],
  [[Object], %i[loop], ->(_, _) { Float::INFINITY }]
])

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

      def each(*args)
        has_block = block_given?
        result = super
        result.instance_variable_set(:@__size_value, nil) if !has_block && !args.empty?
        result
      end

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
