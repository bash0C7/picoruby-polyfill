class Enumerator
  class Chain < Enumerator
    def initialize(*enums)
      @__enums = enums.dup.freeze
      list = @__enums
      super() do |yielder|
        list.each { |enum| enum.each { |*values| yielder.yield(*values) } }
      end
    end

    def each(*args, &block)
      unless block
        return args.empty? ? enum_for(:each) { size } : enum_for(:each, *args)
      end
      @__enums.each { |enum| enum.each(*args, &block) }
      self
    end

    def size
      total = 0
      @__enums.each do |enum|
        return nil unless enum.respond_to?(:size)
        size = enum.size
        return size if size.nil? || (size.is_a?(Float) && size.infinite?)
        total += size
      end
      total
    end

    def rewind
      @__enums.reverse_each { |enum| enum.rewind if enum.respond_to?(:rewind) }
      self
    end

    def inspect
      "#<Enumerator::Chain: #{@__enums.inspect}>"
    end

    undef_method :feed, :next, :next_values, :peek, :peek_values
  end

  def +(other)
    Chain.new(self, other)
  end
end

module Enumerable
  def chain(*others)
    Enumerator::Chain.new(self, *others)
  end

  def compact
    result = []
    each do |*values|
      item = values.size <= 1 ? values[0] : values
      result << item unless item.nil?
    end
    result
  end

  def slice_when(*args, &block)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0)" unless args.empty?
    raise ArgumentError, "tried to create Proc object without a block" unless block
    chunk_while { |before, after| !block.call(before, after) }
  end

  def slice_before(*args, &block)
    if block
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0)" unless args.empty?
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
      pattern = args[0]
      block = proc { |item| pattern === item }
    end
    source = self
    Enumerator.new do |yielder|
      slice = nil
      source.each do |*values|
        item = values.size <= 1 ? values[0] : values
        if slice && block.call(item)
          yielder << slice
          slice = nil
        end
        (slice ||= []) << item
      end
      yielder << slice if slice
    end
  end

  def slice_after(*args, &block)
    if block
      raise ArgumentError, "both pattern and block are given" unless args.empty?
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
      pattern = args[0]
      block = proc { |item| pattern === item }
    end
    source = self
    Enumerator.new do |yielder|
      slice = nil
      source.each do |*values|
        item = values.size <= 1 ? values[0] : values
        (slice ||= []) << item
        if block.call(item)
          yielder << slice
          slice = nil
        end
      end
      yielder << slice if slice
    end
  end
end

module Enumerable
  alias __hash_of_elements hash
end

[Array, Hash, Range, Struct].each do |klass|
  klass.send(:alias_method, :hash, :__hash_of_elements)
end

class Hash
  def hash
    result = size
    each { |key, value| result ^= [key, value].hash }
    result
  end
end

module Enumerable
  remove_method :hash
  remove_method :__hash_of_elements
end

class IO
  remove_method :hash
end
