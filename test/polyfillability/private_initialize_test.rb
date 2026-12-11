require_relative "check"
require "rbconfig"

gems = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems")
$LOAD_PATH << File.join(gems, Dir.children(gems).select { |n| n.start_with?("ostruct-") }.sort.last, "lib")

INITIALIZE_FAMILY = [:initialize, :initialize_copy, :initialize_dup, :initialize_clone, :respond_to_missing?]

def public_initialize_family(mod, seen, found)
  return if seen[mod.object_id]
  seen[mod.object_id] = true
  public_names = mod.public_instance_methods(false)
  INITIALIZE_FAMILY.each { |name| found << "#{mod}##{name}" if public_names.include?(name) }
  mod.constants.each do |const|
    value = mod.const_get(const)
    public_initialize_family(value, seen, found) if value.is_a?(Module)
  end
end

check("IO#initialize is not public", false) { IO.public_instance_methods(false).include?(:initialize) }
check("IO#initialize is private", true) { IO.private_instance_methods(false).include?(:initialize) }
check("IO#initialize is not in instance_methods", false) { IO.instance_methods(false).include?(:initialize) }
check("IO#initialize cannot be called from outside", :NoMethodError) do
  begin
    IO.allocate.initialize
  rescue NoMethodError
    :NoMethodError
  end
end
check("Random#initialize is not public", false) { Random.public_instance_methods(false).include?(:initialize) }
check("Random#initialize is not in instance_methods", false) { Random.instance_methods(false).include?(:initialize) }
check("Struct#initialize is not public", false) { Struct.public_instance_methods(false).include?(:initialize) }
check("Struct#initialize is private", true) { Struct.private_instance_methods(false).include?(:initialize) }
check("Struct#initialize is not in instance_methods", false) { Struct.instance_methods(false).include?(:initialize) }

check("Random.new accepts a seed", true) { Random.new(1).rand(10).between?(0, 9) }
check("Random.new repeats a seed", true) { Random.new(7).rand(1000) == Random.new(7).rand(1000) }

check("Struct.new instances construct", [1, 2]) do
  klass = Struct.new(:a, :b)
  obj = klass.new(1, 2)
  [obj.a, obj.b]
end
check("Struct.new classes have no public initialize", false) do
  Struct.new(:a).public_instance_methods(false).include?(:initialize)
end
check("Struct.new classes have no own initialize", false) do
  Struct.new(:a).private_instance_methods(false).include?(:initialize)
end
check("Struct.new subclasses can override initialize", [5, 6]) do
  klass = Class.new(Struct.new(:a, :b)) do
    def initialize(a)
      super(a, a + 1)
    end
  end
  obj = klass.new(5)
  [obj.a, obj.b]
end

check("Data.define instances construct", [1, 2]) do
  klass = Data.define(:a, :b)
  [klass.new(1, 2).a, klass.new(a: 1, b: 2).b]
end
check("Data.define classes have no public initialize", false) do
  Data.define(:a).public_instance_methods(false).include?(:initialize)
end
check("Data.define classes have no own initialize", false) do
  Data.define(:a).private_instance_methods(false).include?(:initialize)
end

check("IO.instance_methods forwarding wrapper constructs", true) do
  wrapper = Class.new do
    IO.instance_methods(false).each { |name| define_method(name) { |*args, &block| nil } }
  end
  wrapper.new
  true
end

check("Object.constants scan finds no public initialize-family method", []) do
  found = []
  public_initialize_family(Object, {}, found)
  found
end

check_finish
