require_relative "check"

check("require", true) { require "objspace" }
check("require twice", false) { require "objspace" }

[:_dump, :_dump_all, :_dump_shapes].each do |name|
  check("ObjectSpace.#{name} is private", [false, true]) { [ObjectSpace.respond_to?(name), ObjectSpace.respond_to?(name, true)] }
end

[:dump, :dump_all, :dump_shapes].each do |name|
  check("ObjectSpace.#{name} is public", true) { ObjectSpace.respond_to?(name) }
end

check("ObjectSpace.dump dumps or is not implemented", true) do
  begin
    ObjectSpace.dump("x").is_a?(String)
  rescue NotImplementedError
    true
  end
end
check("ObjectSpace.dump_all dumps or is not implemented", true) do
  begin
    ObjectSpace.dump_all(output: :string).is_a?(String)
  rescue NotImplementedError
    true
  end
end
check("ObjectSpace.dump_shapes dumps or is not implemented", true) do
  begin
    ObjectSpace.dump_shapes(output: :string).is_a?(String)
  rescue NotImplementedError
    true
  end
end
check_raises("ObjectSpace.dump with an unknown output", ArgumentError, "wrong output option: :nonsense") { ObjectSpace.dump("x", output: :nonsense) }

[
  :memsize_of, :memsize_of_all, :count_objects_size, :count_symbols, :count_nodes, :count_tdata_objects,
  :count_imemo_objects, :reachable_objects_from, :reachable_objects_from_root, :internal_class_of, :internal_super_of,
  :trace_object_allocations, :trace_object_allocations_start, :trace_object_allocations_stop,
  :trace_object_allocations_clear, :trace_object_allocations_debug_start, :allocation_class_path,
  :allocation_generation, :allocation_method_id, :allocation_sourcefile, :allocation_sourceline
].each do |name|
  check("ObjectSpace.#{name} is defined or absent", true) do
    if ObjectSpace.respond_to?(name)
      true
    else
      begin
        ObjectSpace.public_send(name)
        false
      rescue NoMethodError
        true
      end
    end
  end
end

check("ObjectSpace::InternalObjectWrapper is defined or absent", true) { ObjectSpace.const_defined?(:InternalObjectWrapper) || !ObjectSpace.constants.include?(:InternalObjectWrapper) }

check_finish
