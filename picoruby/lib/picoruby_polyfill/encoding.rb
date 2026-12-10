module Encoding
  GB18030 = "GB18030".freeze

  def self.list
    @list.dup
  end

  def self.aliases
    @aliases.dup
  end

  def self.name_list
    @name_list.dup
  end

  def self.default_external
    @default_external || UTF_8
  end

  def self.default_internal
    @default_internal
  end

  def self.default_external=(encoding)
    raise ArgumentError, "default external can not be nil" if encoding.nil?
    found = __encoding_from(encoding)
    raise ArgumentError, "default external can not be nil" if found.nil?
    @default_external = found
  end

  def self.default_internal=(encoding)
    @default_internal = encoding.nil? ? nil : __encoding_from(encoding)
  end

  def self.__encoding_from(value)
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
    find(value)
  end

  private_class_method :__encoding_from

  def self.locale_charmap
    UTF_8
  end

  def self.find(name)
    key = name.to_s
    lowered = key.downcase
    return locale_charmap if lowered == "locale"
    return default_external if lowered == "external" || lowered == "filesystem"
    return default_internal if lowered == "internal"
    i = 0
    while i < @list.size
      return @list[i] if @list[i].downcase == lowered
      i += 1
    end
    names = @aliases.keys
    i = 0
    while i < names.size
      return @aliases[names[i]] if names[i].downcase == lowered
      i += 1
    end
    raise ArgumentError, "unknown encoding name - #{key}"
  end

  def self.compatible?(a, b)
    enc_a = a.respond_to?(:encoding) ? a.encoding : a
    enc_b = b.respond_to?(:encoding) ? b.encoding : b
    return enc_a if enc_a == enc_b
    return enc_a if b.is_a?(String) && b.ascii_only? && enc_a.ascii_compatible?
    return enc_b if a.is_a?(String) && a.ascii_only? && enc_b.ascii_compatible?
    nil
  end

end

class String
  def name
    self
  end

  def names
    aliases = Encoding.aliases
    names = [self]
    keys = aliases.keys
    i = 0
    while i < keys.size
      names << keys[i] if aliases[keys[i]] == self
      i += 1
    end
    names
  end

  def dummy?
    Encoding.instance_variable_get(:@dummies).include?(self)
  end

  def ascii_compatible?
    !Encoding.instance_variable_get(:@ascii_incompatibles).include?(self)
  end
end
