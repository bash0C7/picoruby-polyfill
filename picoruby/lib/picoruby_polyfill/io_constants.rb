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
    end
  end
end

class IO
  include File::Constants

  READABLE = 1
  PRIORITY = 2
  WRITABLE = 4
end
