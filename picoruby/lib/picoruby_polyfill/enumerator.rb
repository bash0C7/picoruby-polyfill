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

  alias __size_without_function size

  def size
    function = @__size_function
    return function.call(*@args) if function
    value = @__size_value
    return value.call if value.respond_to?(:call)
    return value unless value.nil?
    __size_without_function
  end
end
