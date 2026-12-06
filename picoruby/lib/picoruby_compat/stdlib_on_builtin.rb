module Kernel
  module_function :require
end

module StdlibOnBuiltin
  NAMES = %w[time]
  LOADED = {}

  private

  def require(name)
    result = super(name)
    return result unless NAMES.include?(name)
    return false if LOADED[name]
    LOADED[name] = true
    super("rbconfig")
    load(File.join(RbConfig::CONFIG["rubylibdir"], "#{name}.rb"))
    true
  end
end

Object.prepend(StdlibOnBuiltin)
