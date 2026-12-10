module ObjectSpace
  def garbage_collect(full_mark: true, immediate_sweep: true, **unknown)
    unless unknown.empty?
      raise ArgumentError, "unknown keyword#{unknown.size == 1 ? "" : "s"}: #{unknown.keys.map { |name| name.inspect }.join(", ")}", caller
    end
    GC.start
    nil
  end

  def _id2ref(id)
    unless Integer === id
      unless id.respond_to?(:to_int)
        name = id.nil? ? "nil" : (id == true ? "true" : (id == false ? "false" : id.class))
        raise TypeError, "no implicit conversion of #{name} into Integer"
      end
      id = id.to_int
    end
    [nil, true, false].each { |value| return value if value.object_id == id }
    ObjectSpace.each_object { |object| return object if object.object_id == id }
    number = id ^ 0.object_id
    return number if number.object_id == id
    raise RangeError, "\"#{id}\" is not an id value"
  end

  module_function :garbage_collect, :_id2ref
end
