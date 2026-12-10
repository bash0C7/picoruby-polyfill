module PicorubyPolyfillFileOps
  @errno_by_text = nil

  def self.errno_class(text)
    unless @errno_by_text
      @errno_by_text = {}
      number = 1
      while number < 150
        error = SystemCallError.new(number)
        @errno_by_text[error.message] = error.class unless error.class == SystemCallError
        number += 1
      end
    end
    @errno_by_text[text]
  end

  def self.failure(output, path, function, fallback)
    text = output.to_s.strip.split(": ").last.to_s
    klass = errno_class(text) || fallback
    error = klass.new(path, function)
    error.set_backtrace(caller)
    raise error
  end

  def self.integer(value)
    return value if Integer === value
    return value.to_i if Float === value
    if String === value
      raise TypeError, "no implicit conversion of String into Integer"
    end
    PicorubyPolyfillLines.integer(value)
  end

  def self.identity(value)
    return nil if value.nil?
    number = integer(value)
    number < 0 ? nil : number
  end

  def self.path(value)
    PicorubyPolyfillStat.path(value)
  end

  def self.at_least_two(args)
    return if args.size >= 2
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 2+)"
  end

  def self.exists?(path, follow)
    follow ? File.exist?(path) : (File.exist?(path) || File.symlink?(path))
  end

  def self.run(*words)
    command = words.map { |word| Kernel.send(:__system_quote, word) }.join(" ")
    output = `#{command} 2>&1`
    [$?.exitstatus == 0, output]
  end

  def self.owner_group(owner, group)
    "#{owner}:#{group}"
  end

  def self.change_owner(owner, group, paths, follow, function)
    owner = identity(owner)
    group = identity(group)
    paths.each do |item|
      path = self.path(item)
      unless exists?(path, follow)
        error = Errno::ENOENT.new(path, function)
        error.set_backtrace(caller)
        raise error
      end
      next if owner.nil? && group.nil?
      spec = "#{owner}#{group.nil? ? "" : ":#{group}"}"
      words = follow ? ["chown", spec, path] : ["chown", "-h", spec, path]
      success, output = run(*words)
      failure(output, path, function, Errno::EPERM) unless success
    end
    paths.size
  end

  def self.platform_has_lchmod?
    @lchmod = (`uname -s`.strip =~ /Darwin|BSD/) ? true : false if @lchmod.nil?
    @lchmod
  end

  def self.truncate_length(value)
    return value if Integer === value
    return value.to_i if Float === value
    raise TypeError, "no implicit conversion from string" if String === value
    raise TypeError, "no implicit conversion from nil to integer" if value.nil?
    PicorubyPolyfillLines.integer(value)
  end

  def self.missing_component(full)
    current = ""
    full.split("/").each do |part|
      next if part.empty?
      current = "#{current}/#{part}"
      return current unless File.exist?(current) || File.symlink?(current)
    end
    full
  end

  def self.real_directory_path(full, depth)
    return File.realpath(full) if File.exist?(full)
    if File.symlink?(full)
      raise Errno::ELOOP.new(full, "realpath_rec") if depth > 40
      target = File.expand_path(File.readlink(full), File.dirname(full))
      return real_directory_path(target, depth + 1)
    end
    parent = File.dirname(full)
    unless File.exist?(parent)
      error = Errno::ENOENT.new(missing_component(full), "realpath_rec")
      error.set_backtrace(caller)
      raise error
    end
    File.join(File.realpath(parent), File.basename(full))
  end
end

class File
  def self.link(old, new)
    old = PicorubyPolyfillFileOps.path(old)
    new = PicorubyPolyfillFileOps.path(new)
    pair = "(#{old}, #{new})"
    unless File.exist?(old) || File.symlink?(old)
      error = Errno::ENOENT.new(pair, "rb_file_s_link")
      error.set_backtrace(caller)
      raise error
    end
    if File.exist?(new) || File.symlink?(new)
      error = Errno::EEXIST.new(new, "syserr_fail2_in")
      error.set_backtrace(caller)
      raise error
    end
    if File.directory?(old)
      error = Errno::EPERM.new(pair, "rb_file_s_link")
      error.set_backtrace(caller)
      raise error
    end
    success, output = PicorubyPolyfillFileOps.run("ln", old, new)
    PicorubyPolyfillFileOps.failure(output, pair, "rb_file_s_link", Errno::EPERM) unless success
    0
  end

  def self.mkfifo(*args)
    unless args.size == 1 || args.size == 2
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)"
    end
    path = PicorubyPolyfillFileOps.path(args[0])
    mode = args.size == 2 ? PicorubyPolyfillFileOps.integer(args[1]) : 0666
    parent = File.dirname(path)
    if File.exist?(path) || File.symlink?(path)
      error = Errno::EEXIST.new(path, "rb_file_s_mkfifo")
      error.set_backtrace(caller)
      raise error
    end
    unless File.directory?(parent)
      klass = File.exist?(parent) ? Errno::ENOTDIR : Errno::ENOENT
      error = klass.new(path, "rb_file_s_mkfifo")
      error.set_backtrace(caller)
      raise error
    end
    effective = mode & ~File.umask & 07777
    success, output = PicorubyPolyfillFileOps.run("mkfifo", "-m", effective.to_s(8), path)
    PicorubyPolyfillFileOps.failure(output, path, "rb_file_s_mkfifo", Errno::EPERM) unless success
    0
  end

  def self.chown(*args)
    PicorubyPolyfillFileOps.at_least_two(args)
    PicorubyPolyfillFileOps.change_owner(args[0], args[1], args.drop(2), true, "apply2files")
  end

  def self.lchown(*args)
    PicorubyPolyfillFileOps.at_least_two(args)
    PicorubyPolyfillFileOps.change_owner(args[0], args[1], args.drop(2), false, "apply2files")
  end

  def self.lchmod(*args)
    raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if args.empty?
    raise NotImplementedError, "lchmod() function is unimplemented on this machine" unless PicorubyPolyfillFileOps.platform_has_lchmod?
    mode = PicorubyPolyfillFileOps.integer(args[0])
    paths = args.drop(1)
    paths.each do |item|
      path = PicorubyPolyfillFileOps.path(item)
      unless File.exist?(path) || File.symlink?(path)
        error = Errno::ENOENT.new(path, "apply2files")
        error.set_backtrace(caller)
        raise error
      end
      success, output = PicorubyPolyfillFileOps.run("chmod", "-h", (mode & 07777).to_s(8), path)
      PicorubyPolyfillFileOps.failure(output, path, "apply2files", Errno::EPERM) unless success
    end
    paths.size
  end

  def self.truncate(path, length)
    path = PicorubyPolyfillFileOps.path(path)
    length = PicorubyPolyfillFileOps.truncate_length(length)
    begin
      File.open(path, File::WRONLY) { |file| file.truncate(length) }
    rescue SystemCallError => error
      rebuilt = error.class.new(path, "rb_file_s_truncate")
      rebuilt.set_backtrace(caller)
      raise rebuilt
    end
    0
  end

  def self.realdirpath(*args)
    unless args.size == 1 || args.size == 2
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)"
    end
    text = PicorubyPolyfillFileOps.path(args[0])
    full = args[1].nil? ? File.expand_path(text) : File.expand_path(text, PicorubyPolyfillFileOps.path(args[1]))
    PicorubyPolyfillFileOps.real_directory_path(full, 0)
  end

  def chmod(mode)
    raise IOError, "closed stream" if closed?
    File.chmod(PicorubyPolyfillFileOps.integer(mode), path)
    0
  end

  def chown(owner, group)
    raise IOError, "closed stream" if closed?
    begin
      File.chown(owner, group, path)
    rescue SystemCallError => error
      raise error unless error.message.include?("apply2files")
      rebuilt = error.class.new(path, "rb_file_chown")
      rebuilt.set_backtrace(caller)
      raise rebuilt
    end
    0
  end
end
