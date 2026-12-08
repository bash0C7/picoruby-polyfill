class Module
  def __picoruby_polyfill_privatize_initialize(seen)
    return if seen[object_id]
    seen[object_id] = true
    public_names = public_instance_methods(false)
    [:initialize, :initialize_copy, :initialize_dup, :initialize_clone, :respond_to_missing?].each do |name|
      private name if public_names.include?(name)
    end
    constants.each do |const|
      value = const_get(const)
      value.__picoruby_polyfill_privatize_initialize(seen) if value.is_a?(Module)
    end
  end
end

Object.__picoruby_polyfill_privatize_initialize({})

class Module
  remove_method :__picoruby_polyfill_privatize_initialize
end
