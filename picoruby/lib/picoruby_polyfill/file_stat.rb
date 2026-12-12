module PicorubyPolyfillStat
  S_IFMT = 0o170000
  TYPES = {
    0o100000 => "file", 0o040000 => "directory", 0o020000 => "characterSpecial", 0o060000 => "blockSpecial",
    0o010000 => "fifo", 0o120000 => "link", 0o140000 => "socket"
  }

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

  def self.read(path, link, function)
    path = self.path(path)
    link ? PosixNative.lstat(path) : PosixNative.stat(path)
  rescue SystemCallError => error
    raise error.class.new(path, function)
  end

  def self.fstat(io)
    raise IOError, "closed stream" if io.closed?
    PosixNative.fstat(io.fileno)
  end

  def self.time(values, index)
    Time.at(values[index], values[index + 1], :nsec)
  end

  def self.birthtime(values)
    raise NotImplementedError, defined?(PosixNative::STATX) ? "birthtime is unimplemented on this filesystem" : "birthtime() function is unimplemented on this machine" if values[16].nil?
    time(values, 16)
  end

  def self.group_member?(gid)
    gid == Process.gid || gid == Process.egid || PosixNative.getgroups.include?(gid)
  end

  def self.permitted?(stat, bit, real)
    uid = real ? Process.uid : Process.euid
    return bit != 1 || stat.mode & 0o111 != 0 if uid == 0
    return stat.mode & (bit << 6) != 0 if stat.uid == uid
    return stat.mode & (bit << 3) != 0 if group_member?(stat.gid)
    stat.mode & bit != 0
  end
end

class File
  class Stat
    include Comparable

    def initialize(*args)
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
      @values = PicorubyPolyfillStat.read(args[0], false, "rb_stat_init")
    end

    [:dev, :ino, :mode, :nlink, :uid, :gid, :rdev, :size, :blksize, :blocks].each_with_index do |name, index|
      define_method(name) { @values[index] }
    end

    [:dev_major, :dev_minor, :rdev_major, :rdev_minor].each_with_index do |name, index|
      define_method(name) { @values[18 + index] }
    end

    {
      directory?: 0o040000, file?: 0o100000, pipe?: 0o010000, socket?: 0o140000,
      blockdev?: 0o060000, chardev?: 0o020000, symlink?: 0o120000
    }.each do |name, type|
      define_method(name) { mode & PicorubyPolyfillStat::S_IFMT == type }
    end

    { setuid?: 0o4000, setgid?: 0o2000, sticky?: 0o1000 }.each do |name, bit|
      define_method(name) { mode & bit != 0 }
    end

    { readable?: [4, false], readable_real?: [4, true], writable?: [2, false], writable_real?: [2, true],
      executable?: [1, false], executable_real?: [1, true] }.each do |name, (bit, real)|
      define_method(name) { PicorubyPolyfillStat.permitted?(self, bit, real) }
    end

    def world_readable?
      mode & 0o004 != 0 ? mode & 0o777 : nil
    end

    def world_writable?
      mode & 0o002 != 0 ? mode & 0o777 : nil
    end

    def owned?
      uid == Process.euid
    end

    def grpowned?
      PicorubyPolyfillStat.group_member?(gid)
    end

    def size?
      size == 0 ? nil : size
    end

    def zero?
      size == 0
    end

    def atime
      PicorubyPolyfillStat.time(@values, 10)
    end

    def mtime
      PicorubyPolyfillStat.time(@values, 12)
    end

    def ctime
      PicorubyPolyfillStat.time(@values, 14)
    end

    def birthtime
      PicorubyPolyfillStat.birthtime(@values)
    end

    def ftype
      PicorubyPolyfillStat::TYPES[mode & PicorubyPolyfillStat::S_IFMT] || "unknown"
    end

    def <=>(other)
      return nil unless File::Stat === other
      mtime <=> other.mtime
    end

    def inspect
      fields = [
        "dev=0x#{dev.to_s(16)}", "ino=#{ino}", "mode=0#{mode.to_s(8)}", "nlink=#{nlink}", "uid=#{uid}", "gid=#{gid}",
        "rdev=0x#{rdev.to_s(16)}", "size=#{size}", "blksize=#{blksize}", "blocks=#{blocks}"
      ]
      fields << "atime=#{atime.inspect}" << "mtime=#{mtime.inspect}" << "ctime=#{ctime.inspect}"
      fields << "birthtime=#{birthtime.inspect}" unless @values[16].nil?
      "#<File::Stat #{fields.join(", ")}>"
    end

    private

    def __values(values)
      @values = values
      self
    end
  end

  def self.stat(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
    Stat.allocate.send(:__values, PicorubyPolyfillStat.read(args[0], false, "rb_file_s_stat"))
  end

  def self.lstat(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1)" unless args.size == 1
    Stat.allocate.send(:__values, PicorubyPolyfillStat.read(args[0], true, "rb_file_s_lstat"))
  end

  { atime: 10, mtime: 12, ctime: 14 }.each do |name, index|
    define_singleton_method(name) do |path|
      PicorubyPolyfillStat.time(PicorubyPolyfillStat.read(path, false, "rb_file_s_#{name}"), index)
    end

    define_method(name) do
      PicorubyPolyfillStat.time(PicorubyPolyfillStat.fstat(self), index)
    end
  end

  def self.birthtime(path)
    PicorubyPolyfillStat.birthtime(PicorubyPolyfillStat.read(path, false, "rb_file_s_birthtime"))
  end

  def birthtime
    PicorubyPolyfillStat.birthtime(PicorubyPolyfillStat.fstat(self))
  end

  def lstat
    raise IOError, "closed stream" if closed?
    Stat.allocate.send(:__values, PicorubyPolyfillStat.read(path, true, "rb_file_lstat"))
  end
end

class IO
  def stat
    File::Stat.allocate.send(:__values, PicorubyPolyfillStat.fstat(self))
  end
end
