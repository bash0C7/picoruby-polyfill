class Array
  def to_ary
    self
  end
end

class Float
  def to_int
    to_i
  end
end

class Hash
  alias __merge_bang_without_to_hash merge!
  alias __merge_without_to_hash merge
  alias __replace_without_to_hash replace

  def merge!(*others, &block)
    return self if others.empty?
    __merge_bang_without_to_hash(*__implicit_hashes(others), &block)
  end

  alias update merge!

  def merge(*others, &block)
    return dup if others.empty?
    __merge_without_to_hash(*__implicit_hashes(others), &block)
  end

  def replace(other)
    __replace_without_to_hash(__implicit_hash(other))
  end

  private

  def __implicit_hashes(list)
    i = 0
    size = list.size
    while i < size
      item = list[i]
      list[i] = __implicit_hash(item) unless Hash === item
      i += 1
    end
    list
  end

  def __implicit_hash(obj)
    return obj if Hash === obj
    unless obj.respond_to?(:to_hash)
      name = if obj.nil?
        "nil"
      elsif true.equal?(obj)
        "true"
      elsif false.equal?(obj)
        "false"
      else
        obj.class
      end
      raise TypeError, "no implicit conversion of #{name} into Hash"
    end
    converted = obj.to_hash
    unless Hash === converted
      raise TypeError, "can't convert #{obj.class} to Hash (#{obj.class}#to_hash gives #{converted.class})"
    end
    converted
  end
end

class File
  class << self
    alias __fnmatch_without_to_str fnmatch

    def fnmatch(pattern, path, *flags)
      __fnmatch_without_to_str(__implicit_string(pattern), __implicit_string(path), *flags)
    end

    alias fnmatch? fnmatch

    private

    def __implicit_string(obj)
      return obj if String === obj
      unless obj.respond_to?(:to_str)
        name = if obj.nil?
          "nil"
        elsif true.equal?(obj)
          "true"
        elsif false.equal?(obj)
          "false"
        else
          obj.class
        end
        raise TypeError, "no implicit conversion of #{name} into String"
      end
      converted = obj.to_str
      unless String === converted
        raise TypeError, "can't convert #{obj.class} to String (#{obj.class}#to_str gives #{converted.class})"
      end
      converted
    end
  end
end
