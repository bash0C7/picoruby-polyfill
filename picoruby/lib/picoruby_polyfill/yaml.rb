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
    document(yaml, fallback, symbolize_names, freeze)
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
    documents = stream(yaml).map { |text| document(text, nil, false, false) }
    return documents unless block_given?
    documents.each { |doc| yield doc }
    nil
  end

  def self.to_json(object)
    json(object) + "\n"
  end

  def self.safe_load(yaml, permitted_classes: [], permitted_symbols: [], aliases: false, filename: nil, fallback: nil, symbolize_names: false, freeze: false)
    document(yaml, fallback, symbolize_names, freeze)
  end

  def self.unsafe_load(yaml, filename: nil, fallback: false, symbolize_names: false, freeze: false)
    document(yaml, fallback, symbolize_names, freeze)
  end

  def self.load_file(path, **options)
    safe_load(File.read(path), **options)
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
    return parse(text) if line == "-" || line.start_with?("- ")
    quoted = line.size > 1 && (line[0] == "\"" || line[0] == "'") && line[-1] == line[0]
    return parse_value(line) if quoted || line.start_with?("[") || line.start_with?("{")
    return parse(text) if line.include?(": ") || line.end_with?(":")
    parse_value(line)
  end

  def self.parse(yaml_string)
    lines = []
    yaml_string.split("\n").each do |line|
      text = line.strip
      next if text.empty? || text.start_with?("#")
      lines << [count_leading_spaces(line), text]
    end
    return nil if lines.empty?
    pos = [0]
    node = block_node(lines, pos, {})
    raise SyntaxError, "could not parse line #{lines[pos[0]][1].inspect}" if pos[0] < lines.size
    node
  end

  def self.dash?(text)
    text == "-" || text.start_with?("- ")
  end

  def self.block_key?(text)
    first = text.getbyte(0)
    first != 91 && first != 123 && mapping_item?(text)
  end

  def self.block_node(lines, pos, anchors)
    text = lines[pos[0]][1]
    if dash?(text)
      block_seq(lines, pos, anchors)
    elsif block_key?(text)
      block_map(lines, pos, anchors)
    else
      pos[0] += 1
      parse_value(text, anchors)
    end
  end

  def self.block_child(lines, pos, anchors, indent, dash_ok, name)
    pos[0] += 1
    node = nil
    if pos[0] < lines.size
      next_indent, next_text = lines[pos[0]]
      if indent < next_indent || (dash_ok && indent == next_indent && dash?(next_text))
        node = block_node(lines, pos, anchors)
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
        lines[pos[0]] = [indent + text.bytesize - rest.bytesize, rest]
        list << block_node(lines, pos, anchors)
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

  private_class_method :document, :symbolize, :freeze_tree, :stream, :top_value, :block_node, :block_child, :block_seq, :block_map, :block_key?, :dash?, :marker?, :json
end

Psych = YAML
