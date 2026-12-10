module PicorubyPolyfillErrnoContext
  def self.path(value)
    return value if String === value
    return value.to_path if value.respond_to?(:to_path)
    value.to_s
  end

  def self.detail(error, subject, args)
    case subject
    when :pair
      "(#{path(args[0])}, #{path(args[1])})"
    when :message
      text = error.message
      index = text.index(" - ")
      found = index ? text[index + 3, text.size].sub(/\Aopen /, "") : ""
      found.empty? ? path(args[0]) : found
    else
      path(args[0])
    end
  end

  def self.rebuild(error, function, subject, args)
    return error if error.message.include?(" @ ")
    text = detail(error, subject, args)
    if error.class == Errno::EEXIST && subject == :pair
      function = "syserr_fail2_in"
      text = path(args[1])
    end
    rebuilt = if error.class == SystemCallError
      SystemCallError.new(text, error.errno, function)
    else
      error.class.new(text, function)
    end
    rebuilt
  end

  def self.wrap(target, name, function, subject)
    original = :"__without_context_#{name}"
    target.send(:alias_method, original, name)
    target.send(:define_method, name) do |*args, **options, &block|
      begin
        __send__(original, *args, **options, &block)
      rescue SystemCallError => error
        rebuilt = PicorubyPolyfillErrnoContext.rebuild(error, function, subject, args)
        raise error if rebuilt.equal?(error)
        rebuilt.set_backtrace(caller)
        raise rebuilt
      end
    end
  end
end

[
  [IO.singleton_class, :sysopen, "rb_sysopen", :message],
  [File.singleton_class, :size, "rb_file_s_size", :path],
  [File.singleton_class, :mtime, "rb_file_s_mtime", :path],
  [File.singleton_class, :atime, "rb_file_s_atime", :path],
  [File.singleton_class, :ctime, "rb_file_s_ctime", :path],
  [File.singleton_class, :birthtime, "rb_file_s_birthtime", :path],
  [File.singleton_class, :ftype, "rb_file_s_ftype", :path],
  [File.singleton_class, :readlink, "rb_readlink", :path],
  [File.singleton_class, :realpath, "rb_check_realpath_internal", :path],
  [File.singleton_class, :rename, "rb_file_s_rename", :pair],
  [File.singleton_class, :delete, "apply2files", :message],
  [File.singleton_class, :unlink, "apply2files", :message],
  [File.singleton_class, :utime, "apply2files", :message],
  [File.singleton_class, :chmod, "apply2files", :message],
  [File.singleton_class, :symlink, "rb_file_s_symlink", :pair],
  [Dir.singleton_class, :mkdir, "dir_s_mkdir", :path],
  [Dir.singleton_class, :delete, "dir_s_rmdir", :path],
  [Dir.singleton_class, :rmdir, "dir_s_rmdir", :path],
  [Dir.singleton_class, :unlink, "dir_s_rmdir", :path],
  [IO.singleton_class, :read, "io_fread", :path],
  [Dir.singleton_class, :_chdir, "chdir_path", :path],
  [Dir.singleton_class, :empty?, "rb_dir_s_empty_p", :path],
  [Dir.singleton_class, :entries, "dir_initialize", :path],
  [Dir.singleton_class, :children, "dir_initialize", :path],
  [Dir, :initialize, "dir_initialize", :path]
].each do |target, name, function, subject|
  PicorubyPolyfillErrnoContext.wrap(target, name, function, subject) if target.method_defined?(name) || target.private_method_defined?(name)
end

class IO
  class << self
    alias __sysopen_without_mode_text sysopen

    def sysopen(*args, **options)
      __sysopen_without_mode_text(*args, **options)
    rescue ArgumentError => error
      raise error unless error.message.start_with?("illegal access mode")
      raise ArgumentError, error.message.sub("illegal access mode", "invalid access mode"), caller
    end
  end

  alias __seek_without_context seek

  def seek(*args)
    __seek_without_context(*args)
  rescue Errno::EINVAL => error
    raise error if error.message.include?(" @ ") || !respond_to?(:path) || path.nil?
    rebuilt = Errno::EINVAL.new(path, "rb_io_seek")
    rebuilt.set_backtrace(caller)
    raise rebuilt
  end
end
