class StringScanner
  class Error < StandardError; end

  Version = "3.1.6"
  Id = "$Id$"

  ANCHORED = {}
  ANCHORED_FIXED = {}
  LITERALS = {}

  def self.must_C_version
    self
  end

  def self.anchored(regexp, fixed)
    table = fixed ? ANCHORED_FIXED : ANCHORED
    table.clear if table.size > 512
    tail = (regexp.options & 2) == 0 ? "" : "\n"
    table[regexp] ||= Regexp.new("#{fixed ? '\\G' : '\\A'}(?:#{regexp.source}#{tail})", regexp.options)
  end

  def self.literal(string)
    LITERALS.clear if LITERALS.size > 512
    LITERALS[string] ||= Regexp.new(Regexp.escape(string))
  end

  def initialize(string, dup = false, fixed_anchor: false)
    @string = StringScanner.string_arg(string)
    @fixed = fixed_anchor ? true : false
    @pos = 0
    __clear
  end

  def self.string_arg(value)
    raise TypeError, "no implicit conversion of #{StringScanner.type_name(value)} into String" unless value.is_a?(String)
    value
  end

  def self.type_name(value)
    case value
    when nil then "nil"
    when true then "true"
    when false then "false"
    else value.class.to_s
    end
  end

  def fixed_anchor?
    @fixed
  end

  def string
    @string
  end

  def string=(value)
    @string = StringScanner.string_arg(value)
    @pos = 0
    __clear
    value
  end

  def concat(value)
    @string << StringScanner.string_arg(value)
    self
  end
  alias << concat

  def pos
    @pos
  end
  alias pointer pos

  def pos=(value)
    raise TypeError, "no implicit conversion of #{StringScanner.type_name(value)} into Integer" unless value.is_a?(Integer)
    size = @string.bytesize
    value += size if value < 0
    raise RangeError, "index out of range" if value < 0 || value > size
    @pos = value
  end
  alias pointer= pos=

  def charpos
    @string.byteslice(0, @pos).size
  end

  def reset
    @pos = 0
    __clear
    self
  end

  def terminate
    @pos = @string.bytesize
    __clear
    self
  end

  def unscan
    raise Error, "unscan failed: previous match record not exist" unless @mend
    @pos = @prev
    __clear
    self
  end

  def eos?
    @pos >= @string.bytesize
  end

  def rest?
    !eos?
  end

  def rest
    @string.byteslice(@pos, @string.bytesize)
  end

  def rest_size
    left = @string.bytesize - @pos
    left < 0 ? 0 : left
  end

  def beginning_of_line?
    return nil if @pos > @string.bytesize
    @pos == 0 || @string.getbyte(@pos - 1) == 10
  end
  alias bol? beginning_of_line?

  def peek(length)
    @string.byteslice(@pos, length) || ""
  end

  def peek_byte
    @string.getbyte(@pos)
  end

  def scan_byte
    byte = @string.getbyte(@pos)
    return __miss if byte.nil?
    __hit(nil, @pos, @pos + 1, true)
    byte
  end

  def get_byte
    return __miss if eos?
    __hit(nil, @pos, @pos + 1, true)
    @string.byteslice(@prev, 1)
  end

  def getch
    return __miss if eos?
    width = @string.byteslice(@pos, 4)[0].bytesize
    __hit(nil, @pos, @pos + width, true)
    @string.byteslice(@prev, width)
  end

  def scan(pattern)
    __scan(pattern, true, true, true)
  end

  def match?(pattern)
    __scan(pattern, false, false, true)
  end

  def skip(pattern)
    __scan(pattern, true, false, true)
  end

  def check(pattern)
    __scan(pattern, false, true, true)
  end

  def scan_full(pattern, advance, return_string)
    __scan(pattern, advance, return_string, true)
  end

  def scan_until(pattern)
    __scan(pattern, true, true, false)
  end

  def exist?(pattern)
    __scan(pattern, false, false, false)
  end

  def skip_until(pattern)
    __scan(pattern, true, false, false)
  end

  def check_until(pattern)
    __scan(pattern, false, true, false)
  end

  def search_full(pattern, advance, return_string)
    __scan(pattern, advance, return_string, false)
  end

  def scan_integer(base: 10)
    case base
    when 10
      return nil unless scan(/[+-]?\d+/)
      matched.to_i
    when 16
      return nil unless scan(/[+-]?(?:0x)?[0-9a-fA-F]+/)
      text = matched
      negative = text.start_with?("-")
      digits = text.sub(/\A[+-]/, "").sub(/\A0x/, "")
      value = digits.to_i(16)
      negative ? -value : value
    else
      raise ArgumentError, "Unsupported integer base: #{base.inspect}, expected 10 or 16"
    end
  end

  def matched?
    !@mend.nil?
  end

  def matched
    return nil unless @mend
    @string.byteslice(@mbeg, @mend - @mbeg)
  end

  def matched_size
    return nil unless @mend
    @mend - @mbeg
  end

  def pre_match
    return nil unless @mend
    @string.byteslice(0, @mbeg)
  end

  def post_match
    return nil unless @mend
    @string.byteslice(@mend, @string.bytesize)
  end

  def size
    return nil unless @mend
    @md ? @md.size : 1
  end

  def [](index)
    return nil unless @mend
    case index
    when Symbol, String
      raise IndexError, "undefined group name reference: #{index}" unless @md && @md.names.include?(index.to_s)
      @md[index]
    when Integer
      count = size
      index += count if index < 0
      return nil if index < 0 || index >= count
      @md ? @md[index] : matched
    else
      raise TypeError, "no implicit conversion of #{StringScanner.type_name(index)} into Integer"
    end
  end

  def captures
    return nil unless @mend
    return [] unless @md
    @md.captures
  end

  def values_at(*indexes)
    return nil unless @mend
    indexes.map { |i| self[i] }
  end

  def named_captures
    return {} unless @md
    @md.named_captures
  end

  def inspect
    return "#<#{self.class} fin>" if eos?
    total = @string.bytesize
    if @pos == 0
      "#<#{self.class} #{@pos}/#{total} @ #{__dump_after}>"
    else
      "#<#{self.class} #{@pos}/#{total} #{__dump_before} @ #{__dump_after}>"
    end
  end

  def __clear
    @md = nil
    @mbeg = nil
    @mend = nil
    @prev = @pos
  end

  def __miss
    @md = nil
    @mbeg = nil
    @mend = nil
    nil
  end

  def __hit(md, beg, fin, advance)
    @prev = @pos
    @md = md
    @mbeg = beg
    @mend = fin
    @pos = fin if advance
  end

  def __regexp(pattern)
    case pattern
    when Regexp then pattern
    when String then StringScanner.literal(pattern)
    else raise TypeError, "no implicit conversion of #{StringScanner.type_name(pattern)} into String"
    end
  end

  def __scan(pattern, advance, return_string, anchored)
    regexp = __regexp(pattern)
    return __miss if @pos > @string.bytesize
    if @fixed
      target = anchored ? StringScanner.anchored(regexp, true) : regexp
      md = target.match(@string, charpos)
      base = 0
    else
      target = anchored ? StringScanner.anchored(regexp, false) : regexp
      md = target.match(rest)
      base = @pos
    end
    return __miss unless md
    offsets = md.byteoffset(0)
    start = @pos
    __hit(md, base + offsets[0], base + offsets[1], advance)
    length = @mend - start
    return_string ? @string.byteslice(start, length) : length
  end

  def __dump_before
    text = @pos > 5 ? @string.byteslice(@pos - 5, 5) : @string.byteslice(0, @pos)
    text = text.dup.force_encoding("BINARY").dump
    @pos > 5 ? "\"...#{text[1..]}" : text
  end

  def __dump_after
    left = @string.bytesize - @pos
    text = left > 5 ? @string.byteslice(@pos, 5) : @string.byteslice(@pos, left)
    text = text.dup.force_encoding("BINARY").dump
    left > 5 ? "#{text[0..-2]}...\"" : text
  end
end

ScanError = StringScanner::Error
