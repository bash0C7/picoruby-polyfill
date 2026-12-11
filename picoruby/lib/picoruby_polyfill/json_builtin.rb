module JSON
  %i[State Parser Generator Fragment UnparserError PRETTY_STATE_PROTOTYPE].each do |name|
    remove_const(name) if const_defined?(name, false)
  end

  JSON.singleton_methods(false).each do |name|
    singleton_class.send(:remove_method, name)
  end
end

[Object, Hash, Array, String, Integer, Float, TrueClass, FalseClass, NilClass].each do |klass|
  klass.send(:remove_method, :to_json) if klass.instance_methods(false).include?(:to_json)
end
