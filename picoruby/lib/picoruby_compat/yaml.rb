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

  @load_tags = {}
  @dump_tags = {}
  @domain_types = {}

  def self.load_tags
    @load_tags
  end

  def self.load_tags=(value)
    @load_tags = value
  end

  def self.dump_tags
    @dump_tags
  end

  def self.dump_tags=(value)
    @dump_tags = value
  end

  def self.domain_types
    @domain_types
  end

  def self.domain_types=(value)
    @domain_types = value
  end

  def self.add_builtin_type(type_tag, &block)
    key = ["tag", "yaml.org,2002", type_tag].join(":")
    @domain_types[key] = [key, block]
  end

  def self.add_domain_type(domain, type_tag, &block)
    key = ["tag", domain, type_tag].join(":")
    @domain_types[key] = [key, block]
    @domain_types["tag:#{type_tag}"] = [key, block]
  end

  def self.add_tag(tag, klass)
    @load_tags[tag] = klass.name
    @dump_tags[klass] = tag
  end

  def self.remove_type(type_tag)
    @domain_types.delete(type_tag)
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
    yaml = yaml.read if yaml.respond_to?(:read)
    return fallback if yaml.strip.empty?
    result = parse(yaml)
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

  private_class_method :document, :symbolize, :freeze_tree
end

Psych = YAML
