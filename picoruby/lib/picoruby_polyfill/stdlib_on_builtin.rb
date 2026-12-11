module Kernel
  module_function :require

  class << self
    alias __builtin_require require

    def require(name)
      name = StdlibOnBuiltin.replacement(name)
      StdlibOnBuiltin.before_require(name)
      StdlibOnBuiltin.after_require(name, __builtin_require(name))
    end
  end
end

module StdlibOnBuiltin
  NAMES = %w[time json]
  BEFORE = {
    "json" => %w[picoruby_polyfill/json_builtin],
    "json/common" => %w[picoruby_polyfill/json_builtin]
  }
  POLYFILLS = {"sqlite3" => %w[picoruby_polyfill/sqlite3_core picoruby_polyfill/sqlite3_pragmas], "yaml" => %w[picoruby_polyfill/yaml_dump psych]}
  REPLACEMENTS = {"prism/ffi" => "picoruby_polyfill/prism_ffi", "prism/translation/ripper/sexp" => "picoruby_polyfill/prism_ripper_sexp"}
  LOADED = {}

  def self.replacement(name)
    return name unless defined?(PrismNative)
    REPLACEMENTS.each { |suffix, file| return file if name == suffix || name.end_with?("/#{suffix}") }
    name
  end

  def self.before_require(name)
    BEFORE.fetch(name, []).each { |file| Kernel.__builtin_require(file) }
  end

  def self.after_require(name, result)
    POLYFILLS.fetch(name, []).each { |file| Kernel.__builtin_require(file) }
    return result unless NAMES.include?(name)
    return false if LOADED[name]
    LOADED[name] = true
    path = $LOAD_PATH.map { |dir| File.join(dir, "#{name}.rb") }.find { |file| File.file?(file) }
    raise LoadError, "cannot load such file -- #{name}" unless path
    load(path)
    true
  end

  private

  def require(name)
    name = StdlibOnBuiltin.replacement(name)
    StdlibOnBuiltin.before_require(name)
    StdlibOnBuiltin.after_require(name, super(name))
  end
end

Object.prepend(StdlibOnBuiltin)
