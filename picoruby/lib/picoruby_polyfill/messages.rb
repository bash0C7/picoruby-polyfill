module PicorubyPolyfillMessages
  CLASS_OF = Kernel.instance_method(:class)
  SINGLETON_METHODS_OF = Kernel.instance_method(:singleton_methods)

  def self.describe(object)
    return "nil" if nil.equal?(object)
    return "true" if true.equal?(object)
    return "false" if false.equal?(object)
    return "main" if MAIN.equal?(object)
    return "class #{object}" if Class === object
    return "module #{object}" if Module === object
    real_class = CLASS_OF.bind_call(object)
    return "#<#{real_class}:0x#{(object.__id__ * 8).to_s(16).rjust(16, "0")}>" unless SINGLETON_METHODS_OF.bind_call(object).empty?
    "an instance of #{real_class}"
  end

  def self.defined_for?(object, name)
    klass = begin
      class << object; self; end
    rescue ::TypeError
      object.class
    end
    klass.method_defined?(name) || klass.private_method_defined?(name) || klass.protected_method_defined?(name)
  end
end

PicorubyPolyfillMessages.const_set(:MAIN, self)

class BasicObject
  private def method_missing(name, *args, &block)
    description = ::PicorubyPolyfillMessages.describe(self)
    text = ::PicorubyPolyfillMessages.defined_for?(self, name) ? "super: no superclass method '#{name}' for #{description}" : "undefined method '#{name}' for #{description}"
    error = ::NoMethodError.new(text, name, args, receiver: self)
    error.set_backtrace(::Kernel.caller)
    ::Kernel.raise error
  end
end

module Kernel
  alias __sleep_without_check sleep

  def sleep(*args)
    interval = args[0]
    if args.size == 1 && Numeric === interval && interval < 0
      error = ArgumentError.new("time interval must not be negative")
      error.set_backtrace(caller)
      raise error
    end
    __sleep_without_check(*args)
  end

  module_function :sleep
end

class Hash
  def fetch(*args)
    unless args.size == 1 || args.size == 2
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)"
    end
    key = args[0]
    return self[key] if key?(key)
    if block_given?
      warn("#{caller.first.to_s[/\A.*?:\d+/]}: warning: block supersedes default value argument") if args.size == 2
      return yield(key)
    end
    return args[1] if args.size == 2
    error = KeyError.new("key not found: #{key.inspect}", receiver: self, key: key)
    error.set_backtrace(caller)
    raise error
  end

  def fetch_values(*keys, &block)
    keys.map { |key| fetch(key, &block) }
  end
end
