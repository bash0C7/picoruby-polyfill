module Kernel
  module_function :require

  class << self
    alias __builtin_require require

    def require(name)
      StdlibOnBuiltin.after_require(name, __builtin_require(name))
    end
  end
end

module StdlibOnBuiltin
  NAMES = %w[time]
  POLYFILLS = {"sqlite3" => %w[picoruby_polyfill/sqlite3_core picoruby_polyfill/sqlite3_pragmas]}
  LOADED = {}

  def self.after_require(name, result)
    POLYFILLS.fetch(name, []).each { |file| Kernel.__builtin_require(file) }
    return result unless NAMES.include?(name)
    return false if LOADED[name]
    LOADED[name] = true
    Kernel.__builtin_require("rbconfig")
    load(File.join(RbConfig::CONFIG["rubylibdir"], "#{name}.rb"))
    true
  end

  private

  def require(name)
    StdlibOnBuiltin.after_require(name, super(name))
  end
end

Object.prepend(StdlibOnBuiltin)
