class File
  separator = Constants::SEPARATOR
  path_separator = Constants::PATH_SEPARATOR
  alt_separator = Constants::ALT_SEPARATOR

  module Constants
    remove_const :SEPARATOR
    remove_const :PATH_SEPARATOR
    remove_const :ALT_SEPARATOR
  end

  SEPARATOR = separator
  Separator = separator
  PATH_SEPARATOR = path_separator
  ALT_SEPARATOR = alt_separator

  unless alt_separator
    module Constants
      remove_const :SHARE_DELETE
      SHARE_DELETE = 0
      remove_const :BINARY
      BINARY = 0
    end
  end
end

class IO
  include File::Constants

  READABLE = 1
  PRIORITY = 2
  WRITABLE = 4

  alias __seek_without_whence_name seek
  alias __sysseek_without_whence_name sysseek

  def seek(*args)
    args[1] = __whence_number(args[1]) if args.size == 2
    __seek_without_whence_name(*args)
    0
  end

  def sysseek(*args)
    args[1] = __whence_number(args[1]) if args.size == 2
    __sysseek_without_whence_name(*args)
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
    when :DATA then 4
    when :HOLE then 3
    when Symbol then raise TypeError, "no implicit conversion of Symbol into Integer"
    else whence
    end
  end
end
