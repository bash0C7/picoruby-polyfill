module YAML
  VERSION = "5.1.0"

  class Exception < RuntimeError
  end

  class SyntaxError < Exception
  end

  class DisallowedClass < Exception
  end

  class BadAlias < Exception
  end

  class << self
    class Config
      attr_accessor :load_tags, :dump_tags, :domain_types

      def initialize
        @load_tags = {}
        @dump_tags = {}
        @domain_types = {}
      end
    end
  end

  @config = singleton_class::Config.new

  def self.config
    @config
  end

  def self.load_tags
    config.load_tags
  end

  def self.load_tags=(value)
    config.load_tags = value
  end

  def self.dump_tags
    config.dump_tags
  end

  def self.dump_tags=(value)
    config.dump_tags = value
  end

  def self.domain_types
    config.domain_types
  end

  def self.domain_types=(value)
    config.domain_types = value
  end

  def self.add_builtin_type(type_tag, &block)
    key = ["tag", "yaml.org,2002", type_tag].join(":")
    domain_types[key] = [key, block]
  end

  def self.add_domain_type(domain, type_tag, &block)
    key = ["tag", domain, type_tag].join(":")
    domain_types[key] = [key, block]
    domain_types["tag:#{type_tag}"] = [key, block]
  end

  def self.add_tag(tag, klass)
    load_tags[tag] = klass.name
    dump_tags[klass] = tag
  end

  def self.remove_type(type_tag)
    domain_types.delete(type_tag)
  end

  def self.load(yaml, permitted_classes: [Symbol], permitted_symbols: [], aliases: false, filename: nil, fallback: nil, symbolize_names: false, freeze: false, strict_integer: false, parse_symbols: true)
    with_scanner(permitted_classes, permitted_symbols, strict_integer, parse_symbols) do
      document(yaml, fallback, symbolize_names, freeze)
    end
  end

  def self.load_stream(yaml, filename: nil, fallback: [], **kwargs)
    documents = stream(yaml).map { |text| document(text, nil, kwargs[:symbolize_names], kwargs[:freeze]) }
    if block_given?
      documents.each { |doc| yield doc }
      nil
    else
      documents.empty? ? fallback : documents
    end
  end

  def self.safe_load_stream(yaml, filename: nil, permitted_classes: [], aliases: false)
    documents = with_scanner(permitted_classes, [], false, true) do
      stream(yaml).map { |text| document(text, nil, false, false) }
    end
    return documents unless block_given?
    documents.each { |doc| yield doc }
    nil
  end

  def self.to_json(object)
    json(object) + "\n"
  end

  def self.safe_load(yaml, permitted_classes: [], permitted_symbols: [], aliases: false, filename: nil, fallback: nil, symbolize_names: false, freeze: false, strict_integer: false)
    with_scanner(permitted_classes, permitted_symbols, strict_integer, true) do
      document(yaml, fallback, symbolize_names, freeze)
    end
  end

  def self.unsafe_load(yaml, filename: nil, fallback: false, symbolize_names: false, freeze: false)
    document(yaml, fallback, symbolize_names, freeze)
  end

  def self.load_file(path, **options)
    load(File.read(path), **options)
  end

  def self.safe_load_file(path, **options)
    safe_load(File.read(path), **options)
  end

  def self.unsafe_load_file(path, **options)
    unsafe_load(File.read(path), **options)
  end

  def self.safe_dump(object, io = nil, options = {})
    dump(object)
  end

  def self.document(yaml, fallback, symbolize_names, freeze)
    text = stream(yaml).first
    return fallback if text.nil? || text.strip.empty?
    result = top_value(text)
    result = symbolize(result) if symbolize_names
    result = freeze_tree(result) if freeze
    result
  end

  def self.symbolize(value)
    if value.is_a?(Hash)
      out = {}
      keys = value.keys
      i = 0
      while i < keys.size
        key = keys[i]
        out[key.is_a?(String) ? key.to_sym : key] = symbolize(value[key])
        i += 1
      end
      out
    elsif value.is_a?(Array)
      out = []
      i = 0
      while i < value.size
        out << symbolize(value[i])
        i += 1
      end
      out
    else
      value
    end
  end

  def self.freeze_tree(value)
    if value.is_a?(Hash)
      keys = value.keys
      i = 0
      while i < keys.size
        freeze_tree(value[keys[i]])
        i += 1
      end
    elsif value.is_a?(Array)
      i = 0
      while i < value.size
        freeze_tree(value[i])
        i += 1
      end
    end
    value.freeze
  end

  def self.stream(yaml)
    yaml = yaml.read if yaml.respond_to?(:read)
    documents = []
    current = nil
    marked = false
    yaml.each_line do |line|
      if marker?(line, "---")
        documents << current if current && (marked || !current.strip.empty?)
        current = line[3, line.size].sub(/\A /, "")
        marked = true
      elsif marker?(line, "...")
        documents << current if current && (marked || !current.strip.empty?)
        current = nil
        marked = false
      else
        current = (current || "") + line
      end
    end
    documents << current if current && (marked || !current.strip.empty?)
    documents
  end

  def self.top_value(text)
    lines = text.lines.reject { |line| line.strip.empty? || line.strip.start_with?("#") }
    return parse(text) unless lines.size == 1
    line = lines[0].strip
    return parse(text) if line == "-" || line.start_with?("- ") || block_scalar_header(line)
    quoted = line.size > 1 && (line[0] == "\"" || line[0] == "'") && line[-1] == line[0]
    return parse_value(line) if quoted || line.start_with?("[") || line.start_with?("{")
    return parse(text) if line.include?(": ") || line.end_with?(":")
    parse_value(line)
  end

  def self.parse(yaml_string)
    lines = node_lines(yaml_string)
    return nil if lines.empty?
    pos = [0, yaml_string, nil]
    node = block_node(lines, pos, {}, -1)
    raise SyntaxError, "could not parse line #{lines[pos[0]][1].inspect}" if pos[0] < lines.size
    node
  end

  def self.node_lines(yaml_string)
    raw = yaml_string.lines
    lines = []
    i = 0
    while i < raw.size
      text = raw[i].strip
      lines << [count_leading_spaces(raw[i]), text, i] unless text.empty? || text.start_with?("#")
      i += 1
    end
    lines
  end

  def self.dash?(text)
    text == "-" || text.start_with?("- ")
  end

  def self.block_key?(text)
    first = text.getbyte(0)
    first != 91 && first != 123 && mapping_item?(text)
  end

  def self.block_node(lines, pos, anchors, parent)
    text = lines[pos[0]][1]
    if dash?(text)
      block_seq(lines, pos, anchors)
    elsif block_key?(text)
      block_map(lines, pos, anchors)
    elsif (header = block_scalar_header(text))
      block_scalar(lines, pos, anchors, header, parent)
    else
      pos[0] += 1
      parse_value(text, anchors)
    end
  end

  def self.block_scalar_header(value)
    name = nil
    if value.getbyte(0) == 38
      parts = value.split(" ", 2)
      name = parts[0].byteslice(1, parts[0].bytesize - 1).to_s
      value = parts[1].to_s.lstrip
    end
    first = value.getbyte(0)
    return nil unless first == 124 || first == 62
    chomp = 0
    increment = 0
    i = 1
    n = value.bytesize
    while i < n
      c = value.getbyte(i)
      if (c == 43 || c == 45) && chomp == 0
        chomp = c == 43 ? 1 : -1
      elsif 49 <= c && c <= 57 && increment == 0
        increment = c - 48
      else
        break
      end
      i += 1
    end
    rest = value.byteslice(i, n - i).to_s.lstrip
    return nil unless rest.empty? || rest.getbyte(0) == 35
    [first == 124, chomp, increment, name]
  end

  def self.block_scalar(lines, pos, anchors, header, parent)
    literal, chomp, increment, name = header
    entry = lines[pos[0]]
    raw = (pos[2] ||= pos[1].lines)
    indent = 0
    indent = 0 <= parent ? parent + increment : increment if 0 < increment
    i, column, breaks, max_indent = block_scalar_breaks(raw, entry[2] + 1, indent, 0)
    if indent == 0
      indent = max_indent
      indent = parent + 1 if indent < parent + 1
      indent = 1 if indent < 1
    end
    string = ""
    leading_break = ""
    leading_blank = false
    while i < raw.size && column == indent
      line = raw[i]
      content = line.chomp
      rest = content.byteslice(column, content.bytesize - column).to_s
      first = rest.getbyte(0)
      trailing_blank = first == 32 || first == 9
      if !literal && leading_break == "\n" && !leading_blank && !trailing_blank
        string << " " if breaks.empty?
      else
        string << leading_break
      end
      string << breaks
      leading_blank = trailing_blank
      string << rest
      leading_break = content.bytesize < line.bytesize ? "\n" : ""
      i += 1
      i, column, breaks, max_indent = block_scalar_breaks(raw, i, indent, max_indent)
    end
    string << leading_break unless chomp < 0
    string << breaks if 0 < chomp
    pos[0] += 1 while pos[0] < lines.size && lines[pos[0]][2] < i
    anchors[name] = string if name
    string
  end

  def self.block_scalar_breaks(raw, i, indent, max_indent)
    breaks = ""
    while i < raw.size
      line = raw[i]
      content = line.chomp
      n = content.bytesize
      column = 0
      column += 1 while column < n && (indent == 0 || column < indent) && content.getbyte(column) == 32
      max_indent = column if max_indent < column
      if (indent == 0 || column < indent) && content.getbyte(column) == 9
        raise SyntaxError, "found a tab character where an indentation space is expected while scanning a block scalar at line #{i + 1} column #{column + 1}"
      end
      return [i, column, breaks, max_indent] if column < n
      return [raw.size, column, breaks, max_indent] if n == line.bytesize
      breaks << "\n"
      i += 1
    end
    [i, 0, breaks, max_indent]
  end

  def self.block_child(lines, pos, anchors, indent, dash_ok, name)
    pos[0] += 1
    node = nil
    if pos[0] < lines.size
      next_indent, next_text = lines[pos[0]]
      if indent < next_indent || (indent == next_indent && ((dash_ok && dash?(next_text)) || block_scalar_header(next_text)))
        node = block_node(lines, pos, anchors, indent)
      end
    end
    anchors[name] = node if name
    node
  end

  def self.block_seq(lines, pos, anchors)
    indent = lines[pos[0]][0]
    list = []
    while pos[0] < lines.size && lines[pos[0]][0] == indent && dash?(lines[pos[0]][1])
      text = lines[pos[0]][1]
      rest = text.byteslice(1, text.bytesize - 1).to_s.strip
      name = anchor_only(rest)
      if rest.empty? || rest.start_with?("#") || name
        list << block_child(lines, pos, anchors, indent, false, name)
      else
        entry = lines[pos[0]]
        lines[pos[0]] = [indent + text.bytesize - rest.bytesize, rest, entry[2]]
        list << block_node(lines, pos, anchors, indent)
      end
    end
    list
  end

  def self.block_map(lines, pos, anchors)
    indent = lines[pos[0]][0]
    hash = {}
    while pos[0] < lines.size && lines[pos[0]][0] == indent && !dash?(lines[pos[0]][1]) && block_key?(lines[pos[0]][1])
      key, value = split_key_value(lines[pos[0]][1])
      name = anchor_only(value)
      if value.nil? || value.empty? || value.start_with?("#") || name
        assign(hash, key, block_child(lines, pos, anchors, indent, true, name))
      elsif (header = block_scalar_header(value))
        assign(hash, key, block_scalar(lines, pos, anchors, header, indent))
      else
        assign(hash, key, parse_value(value, anchors))
        pos[0] += 1
      end
    end
    hash
  end

  def self.marker?(line, marker)
    line.start_with?(marker) && (line.size == 3 || line[3] == " " || line[3] == "\n")
  end

  def self.json(value)
    if value.is_a?(Hash)
      "{" + value.keys.map { |key| "#{json(key)}: #{json(value[key])}" }.join(", ") + "}"
    elsif value.is_a?(Array)
      "[" + value.map { |item| json(item) }.join(", ") + "]"
    elsif value.is_a?(String)
      escapes = { "\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n", "\t" => "\\t", "\r" => "\\r" }
      "\"" + value.gsub(/[\\"\n\t\r]/) { |char| escapes[char] } + "\""
    elsif value.nil?
      "null"
    else
      value.to_s
    end
  end

  SCALAR_TIME = /^-?\d{4}-\d{1,2}-\d{1,2}(?:[Tt]|\s+)\d{1,2}:\d\d:\d\d(?:\.\d*)?(?:\s*(?:Z|[-+]\d{1,2}:?(?:\d\d)?))?$/
  SCALAR_FLOAT = /^(?:[-+]?([0-9][0-9_,]*)?\.[0-9]*([eE][-+][0-9]+)?)$/
  INTEGER_STRICT = /^(?:[-+]?0b[_]*[0-1][0-1_]*|[-+]?0[_]*[0-7][0-7_]*|[-+]?(0|[1-9][0-9_]*)|[-+]?0x[_]*[0-9a-fA-F][0-9a-fA-F_]*)$/
  INTEGER_LEGACY = /^(?:[-+]?0b[_,]*[0-1][0-1_,]*|[-+]?0[_,]*[0-7][0-7_,]*|[-+]?(?:0|[1-9](?:[0-9]|,[0-9]|_[0-9])*)|[-+]?0x[_,]*[0-9a-fA-F][0-9a-fA-F_,]*)$/

  class << self
    alias __parse_value_builtin parse_value
    alias __split_key_value_builtin split_key_value
  end

  def self.with_scanner(classes, symbols, strict_integer, parse_symbols)
    saved = @scanner
    @scanner = { classes: classes && classes.map(&:to_s), symbols: symbols.map(&:to_s), strict_integer: strict_integer, parse_symbols: parse_symbols }
    yield
  ensure
    @scanner = saved
  end

  def self.scanner_option(name, default)
    @scanner ? @scanner[name] : default
  end

  def self.scalar_class(name)
    classes = scanner_option(:classes, nil)
    raise DisallowedClass.new("load", name) if classes && !classes.include?(name)
    require "date" if name == "Date"
    Object.const_get(name)
  end

  def self.scalar_symbol(name)
    symbols = scanner_option(:symbols, [])
    raise DisallowedClass.new("load", "Symbol") unless symbols.empty? || symbols.include?(name)
    scalar_class("Symbol")
    name.to_sym
  end

  def self.parse_value(value, anchors = nil)
    first = value.strip.getbyte(0)
    return __parse_value_builtin(value, anchors) if first == 34 || first == 39 || first == 91 || first == 123 || ((first == 42 || first == 38) && anchors)
    tokenize(strip_comment(value.strip))
  end

  def self.split_key_value(string)
    return __split_key_value_builtin(string) if quoted?(string)
    colon = string.index(": ")
    colon ||= string.size - 1 if string.end_with?(":")
    return __split_key_value_builtin(string) unless colon
    [tokenize(string[0, colon].strip), string[colon + 1, string.size].strip]
  end

  def self.tokenize(string)
    return nil if string.empty?
    integer = scanner_option(:strict_integer, false) ? INTEGER_STRICT : INTEGER_LEGACY
    if string.match?(%r{^[^\d.:-]?[[:alpha:]_\s!@#$%\^&*(){}<>|/\\~;=]+}) || string.include?("\n")
      return string if string.length > 5
      if string.match?(/^[^ytonf~]/i)
        string
      elsif string == "~" || string.match?(/^null$/i)
        nil
      elsif string.match?(/^(yes|true|on)$/i)
        true
      elsif string.match?(/^(no|false|off)$/i)
        false
      else
        string
      end
    elsif string.match?(SCALAR_TIME)
      begin
        parse_time(string)
      rescue ArgumentError
        string
      end
    elsif string.match?(/^\d{4}-(?:1[012]|0\d|\d)-(?:[12]\d|3[01]|0\d|\d)$/)
      date = scalar_class("Date")
      begin
        date.strptime(string, "%F", Date::GREGORIAN)
      rescue ArgumentError
        string
      end
    elsif string.match?(/^\+?\.inf$/i)
      Float::INFINITY
    elsif string.match?(/^-\.inf$/i)
      -Float::INFINITY
    elsif string.match?(/^\.nan$/i)
      Float::NAN
    elsif scanner_option(:parse_symbols, true) && string.match?(/^:./)
      if (quoted = string.match(/^:(["'])(.*)\1/))
        scalar_symbol(quoted[2].sub(/^:/, ""))
      else
        scalar_symbol(string.sub(/^:/, ""))
      end
    elsif string.match?(/^[-+]?[0-9][0-9_]*(:[0-5]?[0-9]){1,2}$/)
      total = 0
      string.split(":").each_with_index { |n, e| total += n.to_i * 60**(e - 2).abs }
      total
    elsif string.match?(/^[-+]?[0-9][0-9_]*(:[0-5]?[0-9]){1,2}\.[0-9_]*$/)
      total = 0
      string.split(":").each_with_index { |n, e| total += n.to_f * 60**(e - 2).abs }
      total
    elsif string.match?(SCALAR_FLOAT)
      if string.match?(/\A[-+]?\.\Z/)
        string
      else
        Float(string.delete(",_").gsub(/\.([Ee]|$)/, '\1'))
      end
    elsif string.match?(integer)
      Integer(string.delete(",_"))
    else
      string
    end
  end

  def self.parse_time(string)
    klass = scalar_class("Time")
    date, time = string.split(/[ tT]/, 2)
    yy, m, dd = date.match(/^(-?\d{4})-(\d{1,2})-(\d{1,2})/).captures.map(&:to_i)
    md = time.match(/(\d+:\d+:\d+)(?:\.(\d*))?\s*(Z|[-+]\d+(:\d\d)?)?/)
    hh, mm, ss = md[1].split(":").map(&:to_i)
    digits = md[2].to_s
    us = digits.empty? ? 0 : Rational(digits.to_i, 10**digits.size) * 1_000_000
    us = us.to_i if us.is_a?(Rational) && us.denominator == 1
    time = klass.utc(yy, m, dd, hh, mm, ss, us)
    return time if md[3] == "Z"
    return klass.at(time.to_i, us) unless md[3]
    tz = md[3].match(/^([+\-]?\d{1,2})\:?(\d{1,2})?$/)[1..-1].compact.map { |digit| Integer(digit, 10) }
    offset = tz.first * 3600
    if offset < 0
      offset -= (tz[1] || 0) * 60
    else
      offset += (tz[1] || 0) * 60
    end
    klass.new(yy, m, dd, hh, mm, ss + Rational(us, 1_000_000), offset)
  end

  private_class_method :with_scanner, :scanner_option, :scalar_class, :scalar_symbol, :tokenize, :parse_time
  private_class_method :document, :symbolize, :freeze_tree, :stream, :top_value, :node_lines, :block_node, :block_scalar_header, :block_scalar, :block_scalar_breaks, :block_child, :block_seq, :block_map, :block_key?, :dash?, :marker?, :json
end

Psych = YAML
