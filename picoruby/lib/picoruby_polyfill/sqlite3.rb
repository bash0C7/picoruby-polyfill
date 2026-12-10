class Object
  def require(name)
    loaded = super
    if name == "sqlite3"
      super("picoruby_polyfill/sqlite3_core")
      super("picoruby_polyfill/sqlite3_pragmas")
    end
    loaded
  end
end
