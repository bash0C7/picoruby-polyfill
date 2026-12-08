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

  private_class_method :document, :symbolize, :freeze_tree, :stream, :top_value, :marker?, :json
end

Psych = YAML
