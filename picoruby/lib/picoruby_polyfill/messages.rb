module PicorubyPolyfillMessages
  def self.describe(object)
    return "nil" if object.nil?
    return "true" if true.equal?(object)
    return "false" if false.equal?(object)
    return "main" if MAIN.equal?(object)
    return "an instance of BasicObject" unless Object === object
    return "class #{object}" if Class === object
    return "module #{object}" if Module === object
    return "#<#{object.class}:0x#{(object.__id__ * 8).to_s(16).rjust(16, "0")}>" unless object.singleton_methods.empty?
    "an instance of #{object.class}"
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
