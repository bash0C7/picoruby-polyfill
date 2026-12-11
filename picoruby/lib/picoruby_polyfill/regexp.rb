class MatchData
  unless method_defined?(:byteoffset)
    def byteoffset(n)
      from = self.begin(n)
      return [nil, nil] if from.nil?
      text = string
      [text[0, from].bytesize, text[0, self.end(n)].bytesize]
    end
  end

  alias_method :__named_captures_engine, :named_captures

  def named_captures(symbolize_names: false)
    captures = __named_captures_engine
    return captures unless symbolize_names
    result = {}
    captures.each { |name, value| result[name.to_sym] = value }
    result
  end

  def bytebegin(n)
    byteoffset(n)[0]
  end

  def byteend(n)
    byteoffset(n)[1]
  end

  def match(n)
    self.begin(n)
    self[n]
  end

  def match_length(n)
    text = match(n)
    text && text.length
  end

  unless method_defined?(:deconstruct)
    def deconstruct
      captures
    end
  end

  unless method_defined?(:deconstruct_keys)
    def deconstruct_keys(keys)
      group_names = names
      if keys.nil?
        result = {}
        group_names.each { |name| result[name.to_sym] = self[name] }
        return result
      end
      raise TypeError, "wrong argument type #{MatchData.__type_name(keys)} (expected Array)" unless keys.is_a?(Array)
      return {} if group_names.size < keys.size
      result = {}
      keys.each do |key|
        raise TypeError, "wrong argument type #{MatchData.__type_name(key)} (expected Symbol)" unless key.is_a?(Symbol)
        return result unless group_names.include?(key.to_s)
        result[key] = self[key]
      end
      result
    end
  end

  def self.__type_name(value)
    if value.nil?
      "nil"
    elsif true.equal?(value)
      "true"
    elsif false.equal?(value)
      "false"
    else
      value.class
    end
  end
end

class Regexp
  FIXEDENCODING = 16 unless const_defined?(:FIXEDENCODING)
  NOENCODING = 32 unless const_defined?(:NOENCODING)

  TIMEOUT_LIMIT = 18446744073.709553

  def self.try_convert(object)
    return object if object.is_a?(Regexp)
    return nil unless object.respond_to?(:to_regexp)
    converted = object.to_regexp
    return converted if converted.nil? || converted.is_a?(Regexp)
    raise TypeError, "can't convert #{object.class} to Regexp (#{object.class}#to_regexp gives #{converted.class})"
  end

  def self.__timeout_value(value)
    return nil if value.nil?
    raise TypeError, "no implicit conversion to float from string" if value.is_a?(String)
    raise TypeError, "no implicit conversion to float from true" if true.equal?(value)
    raise TypeError, "no implicit conversion to float from false" if false.equal?(value)
    raise TypeError, "can't convert #{value.class} into Float" unless value.is_a?(Numeric)
    seconds = value.to_f
    return nil if seconds.nan?
    raise ArgumentError, "invalid timeout: #{value.inspect}" if seconds <= 0
    seconds > TIMEOUT_LIMIT ? TIMEOUT_LIMIT : seconds
  end

  def self.timeout
    @__timeout
  end

  def self.timeout=(value)
    @__timeout = __timeout_value(value)
  end

  def self.linear_time?(pattern, options = nil, timeout: nil)
    if pattern.is_a?(Regexp)
      source = pattern.source
    else
      unless pattern.is_a?(String)
        raise TypeError, "no implicit conversion of #{MatchData.__type_name(pattern)} into String" unless pattern.respond_to?(:to_str)
        pattern = pattern.to_str
      end
      source = pattern
      Regexp.new(source, options)
    end
    !__nonlinear_source?(source)
  end

  def self.__nonlinear_source?(source)
    index = 0
    size = source.size
    class_depth = 0
    while index < size
      char = source[index]
      if char == "\\"
        escaped = source[index + 1]
        following = source[index + 2]
        return true if class_depth == 0 && (escaped =~ /[1-9]/ || ((escaped == "k" || escaped == "g") && (following == "<" || following == "'")))
        index += 2
        next
      end
      if class_depth > 0
        if char == "["
          class_depth += 1
        elsif char == "]"
          class_depth -= 1
        end
      elsif char == "["
        class_depth = 1
      elsif char == "(" && source[index + 1] == "?"
        marker = source[index + 2]
        return true if marker == "~" || marker == "("
      end
      index += 1
    end
    false
  end

  def timeout
    @__timeout
  end

  def ~
    line = $_
    line.is_a?(String) ? (self =~ line) : nil
  end

  if private_instance_methods(false).include?(:initialize)
    alias_method :__initialize_engine, :initialize
    private :__initialize_engine

    def initialize(*args, timeout: nil)
      source = args[0]
      option = args[1]
      original = nil
      if args.size.between?(1, 2) && !source.is_a?(Regexp)
        unless source.is_a?(String)
          raise TypeError, "no implicit conversion of #{MatchData.__type_name(source)} into String" unless source.respond_to?(:to_str)
          source = source.to_str
        end
        source = source.dup
        expanded = Regexp.__expand_grapheme_clusters(source)
        unless expanded == source
          original = source.freeze
          source = expanded
        end
        args = [source, *args[1..]]
      end
      original = source.__original_source if source.is_a?(Regexp)
      raise ArgumentError, "unknown regexp option: #{option}" if option.is_a?(String) && option.chars.any? { |letter| !"imxunes".include?(letter) }
      __initialize_engine(*args)
      @__source = original
      @__timeout = Regexp.__timeout_value(timeout)
      bits = 0
      bits = source.options & (FIXEDENCODING | NOENCODING) if source.is_a?(Regexp)
      if option.is_a?(Integer)
        bits |= option & (FIXEDENCODING | NOENCODING)
      elsif option.is_a?(String)
        bits |= FIXEDENCODING if option.include?("u")
        bits |= NOENCODING if option.include?("n")
      end
      @__encoding_bits = bits
      self
    end
  end

  def self.__expand_grapheme_clusters(source)
    return source unless source.include?("\\X")
    expanded = +""
    chars = source.chars
    index = 0
    class_depth = 0
    while index < chars.size
      char = chars[index]
      if char == "\\"
        following = chars[index + 1]
        if following == "X" && class_depth == 0
          require "picoruby_polyfill/grapheme_break"
          expanded << PicorubyPolyfillGraphemeBreak::SOURCE
        else
          expanded << char << following.to_s
        end
        index += 2
        next
      end
      if class_depth > 0
        class_depth += 1 if char == "["
        class_depth -= 1 if char == "]"
      elsif char == "["
        class_depth = 1
      end
      expanded << char
      index += 1
    end
    expanded
  end

  def __original_source
    @__source
  end

  alias_method :__source_engine, :source
  alias_method :__to_s_engine, :to_s

  def source
    @__source || __source_engine
  end

  def to_s
    text = __to_s_engine
    return text unless @__source
    expanded = __source_engine
    text.sub(expanded) { @__source }
  end

  alias_method :__options_engine, :options

  def options
    bits = __options_engine | (@__encoding_bits || 0)
    text = source
    bits |= FIXEDENCODING if text.bytesize != text.size || text.include?("\\u")
    bits
  end

  alias_method :__inspect_engine, :inspect

  def inspect
    native = __inspect_engine
    flags = native[(native.rindex("/") + 1)..]
    flags += "n" if options & NOENCODING != 0 && !flags.include?("n")
    escaped = ""
    chars = source.chars
    index = 0
    while index < chars.size
      char = chars[index]
      if char == "\\"
        escaped += char + chars[index + 1].to_s
        index += 2
        next
      end
      escaped += char == "/" ? "\\/" : char
      index += 1
    end
    "/#{escaped}/#{flags}"
  end

  class << self
    alias_method :__escape_engine, :escape

    def escape(string)
      __escape_engine(string.is_a?(Symbol) ? string.to_s : string)
    end

    alias_method :quote, :escape
  end

  def fixed_encoding?
    options & FIXEDENCODING != 0
  end

  def encoding
    if fixed_encoding?
      Encoding::UTF_8
    elsif options & NOENCODING != 0 && source =~ /\\x[89a-fA-F][0-9a-fA-F]/
      Encoding::BINARY
    else
      Encoding::US_ASCII
    end
  end
end

class String
  alias_method :__split_engine, :split

  def split(*args, &block)
    parts = __split_engine(*args)
    return parts unless block
    parts.each(&block)
    self
  end

  if defined?(Regexp::STEP_LIMIT) && !method_defined?(:grapheme_clusters)
    def grapheme_clusters
      scan(/\X/)
    end

    def each_grapheme_cluster
      return to_enum(:each_grapheme_cluster) unless block_given?
      grapheme_clusters.each { |cluster| yield cluster }
      self
    end
  end
end
