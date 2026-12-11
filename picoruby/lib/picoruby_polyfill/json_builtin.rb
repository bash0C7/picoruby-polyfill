module JSON
  %i[State Parser Generator Fragment UnparserError PRETTY_STATE_PROTOTYPE].each do |name|
    remove_const(name) if const_defined?(name, false)
  end
end
