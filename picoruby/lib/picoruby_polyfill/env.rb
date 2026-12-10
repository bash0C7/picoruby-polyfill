module PicorubyPolyfillEnv
  SOURCE = ENV
  HASH = SOURCE.send(:_hash)

  def self.describe(value)
    if value.nil?
      "nil"
    elsif true.equal?(value)
      "true"
    elsif false.equal?(value)
      "false"
    else
      value.class
    end
  end

  def self.to_string(value)
    return value if String === value
    raise TypeError, "no implicit conversion of #{describe(value)} into String" unless value.respond_to?(:to_str)
    converted = value.to_str
    raise TypeError, "can't convert #{value.class} to String (#{value.class}#to_str gives #{converted.class})" unless String === converted
    converted
  end

  def self.name(value)
    text = to_string(value)
    raise ArgumentError, "bad environment variable name: contains null byte" if text.include?("\0")
    text
  end

  def self.text(value)
    text = to_string(value)
    raise ArgumentError, "bad environment variable value: contains null byte" if text.include?("\0")
    text
  end

  def self.to_hash(value)
    return value if Hash === value
    raise TypeError, "no implicit conversion of #{describe(value)} into Hash" unless value.respond_to?(:to_hash)
    converted = value.to_hash
    raise TypeError, "can't convert #{value.class} to Hash (#{value.class}#to_hash gives #{converted.class})" unless Hash === converted
    converted
  end

  def self.set(name, value)
    key = name(name)
    if value.nil?
      SOURCE.delete(key)
      return nil
    end
    content = text(value)
    raise Errno::EINVAL, "setenv(#{key})" if key.empty? || key.include?("=")
    SOURCE[key.dup.freeze] = content.dup.freeze
    value
  end

  HASH.each_value { |value| value.freeze }
end

env = Object.new

class << env
  def [](name)
    PicorubyPolyfillEnv::HASH[PicorubyPolyfillEnv.name(name)]
  end

  def []=(name, value)
    PicorubyPolyfillEnv.set(name, value)
  end

  def store(name, value)
    PicorubyPolyfillEnv.set(name, value)
  end

  def fetch(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)" unless args.size == 1 || args.size == 2
    name = PicorubyPolyfillEnv.name(args[0])
    hash = PicorubyPolyfillEnv::HASH
    return hash[name] if hash.key?(name)
    return yield(name) if block_given?
    return args[1] if args.size == 2
    raise KeyError.new("key not found: #{name.inspect}", receiver: self, key: name)
  end

  def delete(name)
    key = PicorubyPolyfillEnv.name(name)
    return PicorubyPolyfillEnv::SOURCE.delete(key) if PicorubyPolyfillEnv::HASH.key?(key)
    block_given? ? yield(key) : nil
  end

  def key?(name)
    PicorubyPolyfillEnv::HASH.key?(PicorubyPolyfillEnv.name(name))
  end

  alias has_key? key?
  alias include? key?
  alias member? key?

  def value?(value)
    return nil unless String === value || value.respond_to?(:to_str)
    PicorubyPolyfillEnv::HASH.value?(PicorubyPolyfillEnv.to_string(value))
  end

  alias has_value? value?

  def key(value)
    PicorubyPolyfillEnv::HASH.key(PicorubyPolyfillEnv.to_string(value))
  end

  def keys
    PicorubyPolyfillEnv::HASH.keys
  end

  def values
    PicorubyPolyfillEnv::HASH.values
  end

  def values_at(*names)
    names.map { |name| PicorubyPolyfillEnv::HASH[PicorubyPolyfillEnv.name(name)] }
  end

  def slice(*names)
    hash = PicorubyPolyfillEnv::HASH
    result = {}
    names.each do |name|
      key = PicorubyPolyfillEnv.name(name)
      result[key] = hash[key] if hash.key?(key)
    end
    result
  end

  def except(*names)
    result = PicorubyPolyfillEnv::HASH.dup
    names.each { |name| result.delete(name) }
    result
  end

  def assoc(name)
    key = PicorubyPolyfillEnv.name(name)
    hash = PicorubyPolyfillEnv::HASH
    hash.key?(key) ? [key.frozen? ? key : key.dup.freeze, hash[key]] : nil
  end

  def rassoc(value)
    return nil unless String === value || value.respond_to?(:to_str)
    content = PicorubyPolyfillEnv.to_string(value)
    PicorubyPolyfillEnv::HASH.each { |key, current| return [key, current] if current == content }
    nil
  end

  def size
    PicorubyPolyfillEnv::HASH.size
  end

  alias length size

  def empty?
    PicorubyPolyfillEnv::HASH.empty?
  end

  def each
    return enum_for(:each) { size } unless block_given?
    PicorubyPolyfillEnv::HASH.to_a.each { |pair| yield pair }
    self
  end

  alias each_pair each

  def each_key
    return enum_for(:each_key) { size } unless block_given?
    PicorubyPolyfillEnv::HASH.keys.each { |key| yield key }
    self
  end

  def each_value
    return enum_for(:each_value) { size } unless block_given?
    PicorubyPolyfillEnv::HASH.values.each { |value| yield value }
    self
  end

  def select
    return enum_for(:select) { size } unless block_given?
    result = {}
    PicorubyPolyfillEnv::HASH.to_a.each { |key, value| result[key] = value if yield(key, value) }
    result
  end

  alias filter select

  def reject
    return enum_for(:reject) { size } unless block_given?
    result = {}
    PicorubyPolyfillEnv::HASH.to_a.each { |key, value| result[key] = value unless yield(key, value) }
    result
  end

  def select!
    return enum_for(:select!) { size } unless block_given?
    changed = false
    PicorubyPolyfillEnv::HASH.to_a.each do |key, value|
      next if yield(key, value)
      PicorubyPolyfillEnv::SOURCE.delete(key)
      changed = true
    end
    changed ? self : nil
  end

  alias filter! select!

  def keep_if
    return enum_for(:keep_if) { size } unless block_given?
    PicorubyPolyfillEnv::HASH.to_a.each { |key, value| PicorubyPolyfillEnv::SOURCE.delete(key) unless yield(key, value) }
    self
  end

  def reject!
    return enum_for(:reject!) { size } unless block_given?
    changed = false
    PicorubyPolyfillEnv::HASH.to_a.each do |key, value|
      next unless yield(key, value)
      PicorubyPolyfillEnv::SOURCE.delete(key)
      changed = true
    end
    changed ? self : nil
  end

  def delete_if
    return enum_for(:delete_if) { size } unless block_given?
    PicorubyPolyfillEnv::HASH.to_a.each { |key, value| PicorubyPolyfillEnv::SOURCE.delete(key) if yield(key, value) }
    self
  end

  def to_h
    return PicorubyPolyfillEnv::HASH.dup unless block_given?
    result = {}
    PicorubyPolyfillEnv::HASH.to_a.each do |key, value|
      pair = yield(key, value)
      raise TypeError, "wrong element type #{pair.class} (expected array)" unless Array === pair
      raise ArgumentError, "element has wrong array length (expected 2, was #{pair.size})" unless pair.size == 2
      result[pair[0]] = pair[1]
    end
    result
  end

  def to_hash
    PicorubyPolyfillEnv::HASH.dup
  end

  def invert
    result = {}
    PicorubyPolyfillEnv::HASH.each { |key, value| result[value] = key }
    result
  end

  def update(*hashes)
    hashes.each do |argument|
      PicorubyPolyfillEnv.to_hash(argument).to_a.each do |key, value|
        if block_given? && PicorubyPolyfillEnv::HASH.key?(PicorubyPolyfillEnv.name(key))
          value = yield(key, PicorubyPolyfillEnv::HASH[key], value)
        end
        PicorubyPolyfillEnv.set(key, value)
      end
    end
    self
  end

  alias merge! update

  def replace(argument)
    hash = PicorubyPolyfillEnv.to_hash(argument)
    stale = PicorubyPolyfillEnv::HASH.keys
    hash.to_a.each do |key, value|
      PicorubyPolyfillEnv.set(key, value)
      stale.delete(key)
    end
    stale.each { |key| PicorubyPolyfillEnv::SOURCE.delete(key) }
    self
  end

  def clear
    PicorubyPolyfillEnv::HASH.keys.each { |key| PicorubyPolyfillEnv::SOURCE.delete(key) }
    self
  end

  def shift
    pair = PicorubyPolyfillEnv::HASH.first
    return nil unless pair
    PicorubyPolyfillEnv::SOURCE.delete(pair[0])
    pair
  end

  def rehash
    nil
  end

  def inspect
    PicorubyPolyfillEnv::HASH.inspect
  end

  def to_s
    "ENV"
  end

  def freeze
    raise TypeError, "cannot freeze ENV"
  end

  def dup
    raise TypeError, "Cannot dup ENV, use ENV.to_h to get a copy of ENV as a hash"
  end

  def clone(freeze: nil)
    raise TypeError, "Cannot clone ENV, use ENV.to_h to get a copy of ENV as a hash"
  end
end

env.extend(Enumerable)
Object.send(:remove_const, :ENV)
Object.const_set(:ENV, env)
