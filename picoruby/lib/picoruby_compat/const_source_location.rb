class Module
  def const_source_location(name, inherit = true)
    const_defined?(name, inherit) ? [] : nil
  end
end
