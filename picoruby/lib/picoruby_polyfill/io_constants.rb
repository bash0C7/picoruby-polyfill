module PicorubyPolyfillOpenFlags
  NAMES = [
    :RDONLY, :WRONLY, :RDWR, :APPEND, :CREAT, :EXCL, :TRUNC, :NONBLOCK, :NOCTTY, :BINARY, :SHARE_DELETE,
    :SYNC, :DSYNC, :RSYNC, :NOFOLLOW, :NOATIME, :DIRECT, :TMPFILE
  ]

  def self.to_mruby(mode)
    return mode unless Integer === mode
    result = 0
    PosixNative::OPEN_FLAGS.each_value do |platform, mruby|
      result |= mruby if platform != 0 && mode & platform == platform
    end
    result
  end

  def self.options(hash)
    return hash unless hash.key?(:mode)
    hash.merge(mode: to_mruby(hash[:mode]))
  end
end

class File
  separator = Constants::SEPARATOR
  path_separator = Constants::PATH_SEPARATOR
  alt_separator = Constants::ALT_SEPARATOR

  module Constants
    remove_const :SEPARATOR
    remove_const :PATH_SEPARATOR
    remove_const :ALT_SEPARATOR
    PicorubyPolyfillOpenFlags::NAMES.each do |name|
      remove_const(name) if const_defined?(name)
    end
    PosixNative::OPEN_FLAGS.each { |name, (platform, _)| const_set(name, platform) }
  end

  SEPARATOR = separator
  Separator = separator
  PATH_SEPARATOR = path_separator
  ALT_SEPARATOR = alt_separator
end

class IO
  include File::Constants

  READABLE = 1
  PRIORITY = 2
  WRITABLE = 4

  SEEK_DATA = PosixNative::SEEK_DATA if PosixNative.const_defined?(:SEEK_DATA)
  SEEK_HOLE = PosixNative::SEEK_HOLE if PosixNative.const_defined?(:SEEK_HOLE)

  class << self
    alias __sysopen_with_mruby_flags sysopen

    def sysopen(path, *rest)
      rest[0] = PicorubyPolyfillOpenFlags.to_mruby(rest[0]) unless rest.empty?
      __sysopen_with_mruby_flags(path, *rest)
    end
  end

  alias __initialize_with_mruby_flags __initialize_native
  alias __seek_without_whence_name seek
  alias __sysseek_without_whence_name sysseek

  def __initialize_native(fd, *rest, **options)
    rest = rest.map do |arg|
      Hash === arg ? PicorubyPolyfillOpenFlags.options(arg) : PicorubyPolyfillOpenFlags.to_mruby(arg)
    end
    __initialize_with_mruby_flags(fd, *rest, **PicorubyPolyfillOpenFlags.options(options))
  end

  def seek(*args)
    args[1] = __whence_number(args[1]) if args.size == 2
    if args.size == 2 && __sparse_whence?(args[1])
      __seek_without_whence_name(__sparse_offset(args[0], args[1], "rb_io_seek"), SEEK_SET)
    else
      __seek_without_whence_name(*args)
    end
    0
  end

  def sysseek(*args)
    args[1] = __whence_number(args[1]) if args.size == 2
    return __sysseek_without_whence_name(*args) unless args.size == 2 && __sparse_whence?(args[1])
    __sysseek_without_whence_name(__sparse_offset(args[0], args[1], "rb_io_sysseek"), SEEK_SET)
  end

  def pos=(offset)
    __seek_without_whence_name(offset, SEEK_SET)
  end

  private

  def __whence_number(whence)
    case whence
    when :SET then SEEK_SET
    when :CUR then SEEK_CUR
    when :END then SEEK_END
    when :DATA, :HOLE
      name = :"SEEK_#{whence}"
      raise TypeError, "no implicit conversion of Symbol into Integer" unless IO.const_defined?(name)
      IO.const_get(name)
    when Symbol then raise TypeError, "no implicit conversion of Symbol into Integer"
    else whence
    end
  end

  def __sparse_whence?(whence)
    [:SEEK_DATA, :SEEK_HOLE].any? { |name| IO.const_defined?(name) && IO.const_get(name) == whence }
  end

  def __sparse_offset(offset, whence, function)
    raise IOError, "closed stream" if closed?
    PosixNative.lseek(fileno, offset, whence)
  rescue SystemCallError => error
    name = respond_to?(:path) ? path : nil
    raise name ? error.class.new(name, function) : error
  end
end
