module PicorubyPolyfillStat
  PREDICATES = [
    :directory?, :file?, :pipe?, :socket?, :blockdev?, :chardev?,
    :readable?, :readable_real?, :writable?, :writable_real?, :executable?, :executable_real?,
    :world_readable?, :world_writable?, :sticky?, :setuid?, :setgid?, :owned?, :grpowned?
  ]

  def self.path(value)
    value = value.to_path if !(String === value) && value.respond_to?(:to_path)
    unless String === value
      unless value.respond_to?(:to_str)
        name = if value.nil?
          "nil"
        elsif true.equal?(value)
          "true"
        elsif false.equal?(value)
          "false"
        else
          value.class
        end
        raise TypeError, "no implicit conversion of #{name} into String"
      end
      value = value.to_str
    end
    raise ArgumentError, "path name contains null byte" if value.include?("\0")
    value
  end

  def self.missing(path, function)
    parent = File.dirname(path)
    until parent == "/" || parent == "."
      if File.exist?(parent)
        raise Errno::ENOTDIR.new(path, function) unless File.directory?(parent)
        break
      end
      parent = File.dirname(parent)
    end
    raise Errno::ENOENT.new(path, function)
  end

  def self.kind(path, values)
    return "directory" if values[:directory?]
    return "file" if values[:file?]
    return "fifo" if values[:pipe?]
    return "socket" if values[:socket?]
    return "characterSpecial" if values[:chardev?]
    return "blockSpecial" if values[:blockdev?]
    "unknown"
  end

  def self.read(path, link, function)
    path = self.path(path)
    symlink = File.symlink?(path)
    reachable = File.exist?(path)
    missing(path, function) unless reachable || (link && symlink)
    values = {}
    if reachable
      PREDICATES.each { |name| values[name] = File.send(name, path) }
      values[:size] = File.size(path)
      values[:atime] = File.atime(path)
      values[:mtime] = File.mtime(path)
      values[:ctime] = File.ctime(path)
      values[:birthtime] = begin
        File.birthtime(path)
      rescue NotImplementedError => error
        error
      end
      values[:ftype] = kind(path, values)
    else
      PREDICATES.each { |name| values[name] = false }
      [:readable?, :readable_real?, :writable?, :writable_real?, :executable?, :executable_real?, :owned?, :grpowned?].each { |name| values[name] = true }
      values[:world_readable?] = nil
      values[:world_writable?] = nil
      values[:size] = 0
      values[:atime] = values[:mtime] = values[:ctime] = values[:birthtime] = Time.at(0)
      values[:ftype] = "unknown"
    end
    if link && symlink
      [:directory?, :file?, :pipe?, :socket?, :blockdev?, :chardev?].each { |name| values[name] = false }
      values[:size] = File.readlink(path).bytesize
      values[:ftype] = "link"
    end
    values[:symlink?] = link && symlink ? true : false
    values
  end
end

class File
  class Stat
    include Comparable

    def initialize(*args)
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
      @values = PicorubyPolyfillStat.read(args[0], false, "rb_stat_init")
    end

    PicorubyPolyfillStat::PREDICATES.each do |name|
      define_method(name) { @values[name] }
    end

    def symlink?
      @values[:symlink?]
    end

    def size
      @values[:size]
    end

    def size?
      @values[:size] == 0 ? nil : @values[:size]
    end

    def zero?
      @values[:size] == 0
    end

    def atime
      @values[:atime]
    end

    def mtime
      @values[:mtime]
    end

    def ctime
      @values[:ctime]
    end

    def birthtime
      value = @values[:birthtime]
      raise value if Exception === value
      value
    end

    def ftype
      @values[:ftype]
    end

    def <=>(other)
      return nil unless File::Stat === other
      mtime <=> other.mtime
    end

    private

    def __read(path, link, function)
      @values = PicorubyPolyfillStat.read(path, link, function)
      self
    end
  end

  def self.stat(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
    Stat.allocate.send(:__read, args[0], false, "rb_file_s_stat")
  end

  def self.lstat(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
    Stat.allocate.send(:__read, args[0], true, "rb_file_s_lstat")
  end

  def stat
    raise IOError, "closed stream" if closed?
    File.stat(path)
  end

  def lstat
    raise IOError, "closed stream" if closed?
    File.lstat(path)
  end
end
