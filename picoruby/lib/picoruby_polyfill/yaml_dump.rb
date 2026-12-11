require "date"
require "picoruby_polyfill/yaml_emitter"

module YAML
  module Nodes
    class Scalar
      ANY = 0
      PLAIN = 1
      SINGLE_QUOTED = 2
      DOUBLE_QUOTED = 3
      LITERAL = 4
      FOLDED = 5
    end

    class Sequence
      ANY = 0
      BLOCK = 1
      FLOW = 2
    end

    class Mapping
      ANY = 0
      BLOCK = 1
      FLOW = 2
    end

    class Stream
      ANY = 0
      UTF8 = 1
      UTF16LE = 2
      UTF16BE = 3
    end
  end

  class Coder
    attr_accessor :tag, :style, :implicit, :object
    attr_reader :type, :seq

    def initialize(tag)
      @map = {}
      @seq = []
      @implicit = false
      @type = :map
      @tag = tag
      @style = Nodes::Mapping::BLOCK
      @scalar = nil
      @object = nil
    end

    def scalar(*args)
      if args.length > 0
        @tag, @scalar, _ = args
        @type = :scalar
      end
      @scalar
    end

    def map(tag = @tag, style = @style)
      @tag = tag
      @style = style
      yield self if block_given?
      @map
    end

    def represent_scalar(tag, value)
      self.tag = tag
      self.scalar = value
    end

    def represent_seq(tag, list)
      @tag = tag
      self.seq = list
    end

    def represent_map(tag, map)
      @tag = tag
      self.map = map
    end

    def represent_object(tag, obj)
      @tag = tag
      @type = :object
      @object = obj
    end

    def scalar=(value)
      @type = :scalar
      @scalar = value
    end

    def map=(map)
      @type = :map
      @map = map
    end

    def []=(key, value)
      @type = :map
      @map[key] = value
    end

    alias add []=

    def [](key)
      @type = :map
      @map[key]
    end

    def seq=(list)
      @type = :seq
      @seq = list
    end
  end

  class DisallowedClass
    def initialize(action, klass_name)
      super("Tried to #{action} unspecified class: #{klass_name}")
    end
  end

  def self.finish_dump(text, io)
    return text unless io
    io.write(text)
    io
  end

  def self.dump(object, io = nil, options = {})
    if Hash === io
      options = io
      io = nil
    end
    finish_dump(PicorubyPolyfillYamlDump.dump([object], options, false), io)
  end

  def self.safe_dump(object, io = nil, options = {})
    if Hash === io
      options = io
      io = nil
    end
    finish_dump(PicorubyPolyfillYamlDump.dump([object], options, true), io)
  end

  def self.dump_stream(*objects)
    PicorubyPolyfillYamlDump.dump(objects, {}, false)
  end
end

class Object
  def self.yaml_tag(url)
    Psych.add_tag(url, self)
  end

  def to_yaml(options = {})
    Psych.dump(self, options)
  end
end

if defined?(::Set) && Set.new.instance_variables.empty?
  class Set
    def encode_with(coder)
      hash = {}
      each do |member|
        hash[member] = true
      end
      coder["hash"] = hash
      coder
    end

    def init_with(coder)
      replace(coder["hash"].keys)
    end
  end
end
