require "picoruby_polyfill/yaml_nonword"

module PicorubyPolyfillYamlDump
  ANY = 0
  PLAIN = 1
  SINGLE_QUOTED = 2
  DOUBLE_QUOTED = 3
  LITERAL = 4
  FOLDED = 5
  BLOCK = 1
  FLOW = 2

  TIME = /^-?\d{4}-\d{1,2}-\d{1,2}(?:[Tt]|\s+)\d{1,2}:\d\d:\d\d(?:\.\d*)?(?:\s*(?:Z|[-+]\d{1,2}:?(?:\d\d)?))?$/
  FLOAT = /^(?:[-+]?([0-9][0-9_,]*)?\.[0-9]*([eE][-+][0-9]+)?)$/
  INTEGER = /^(?:[-+]?0b[_,]*[0-1][0-1_,]*|[-+]?0[_,]*[0-7][0-7_,]*|[-+]?(?:0|[1-9](?:[0-9]|,[0-9]|_[0-9])*)|[-+]?0x[_,]*[0-9a-fA-F][0-9a-fA-F_,]*)$/
  WORDISH = /^[^\d.:-]?[[:alpha:]_\s!@\#$%\^&*(){}<>|\/\\~;=]+/
  DATE = /^\d{4}-(?:1[012]|0\d|\d)-(?:[12]\d|3[01]|0\d|\d)$/

  class Node
    attr_accessor :anchor, :tag
  end

  class ScalarNode < Node
    attr_reader :value, :plain, :quoted, :style

    def initialize(value, anchor, tag, plain, quoted, style)
      @value = value
      @anchor = anchor
      @tag = tag
      @plain = plain
      @quoted = quoted
      @style = style
    end
  end

  class SequenceNode < Node
    attr_reader :children, :implicit, :style

    def initialize(anchor, tag, implicit, style)
      @children = []
      @anchor = anchor
      @tag = tag
      @implicit = implicit
      @style = style
    end
  end

  class MappingNode < SequenceNode
  end

  class AliasNode < Node
    def initialize(anchor)
      @anchor = anchor
    end
  end

  module Scalars
    def self.nonword_ranges
      @nonword_ranges ||= NONWORD_BMP.split(" ").map { |range| [range[0, 4].to_i(16), range[5, 4].to_i(16)] }
    end

    def self.word?(char)
      code = char.ord
      if code < 128
        (code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code == 95
      elsif code > 0xFFFF
        false
      else
        ranges = nonword_ranges
        low = 0
        high = ranges.size - 1
        while low <= high
          mid = (low + high) / 2
          range = ranges[mid]
          if code < range[0]
            high = mid - 1
          elsif code > range[1]
            low = mid + 1
          else
            return false
          end
        end
        true
      end
    end

    def self.ascii?(string)
      string.each_char { |char| return false if char.ord > 127 }
      true
    end

    def self.first_char_double_quoted?(string)
      chars = string.chars
      size = chars.size
      position = 0
      while position < size
        if (position == 0 || chars[position - 1] == "\n") && !word?(chars[position])
          limit = position + 1
          limit += 1 while limit < size && chars[limit] != "\""
          probe = position + 1
          while probe <= limit
            return true if probe == size || chars[probe] == "\n"
            probe += 1
          end
        end
        position += 1
      end
      false
    end

    def self.literal?(string)
      size = string.size
      position = 0
      while position < size
        if string[position] == "\n"
          rest = size - position - 1
          return true if rest >= 2 || (rest == 1 && string[position + 1] != "\n")
        end
        position += 1
      end
      false
    end

    def self.valid_date?(string)
      parts = string.split("-")
      year = parts[0].to_i
      month = parts[1].to_i
      day = parts[2].to_i
      return false if month < 1 || month > 12 || day < 1
      days = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
      days = 29 if month == 2 && (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0))
      day <= days
    end

    def self.valid_time?(string)
      date = string.split(/[Tt]|\s+/, 2)
      head = date[0].match(/^(-?\d{4})-(\d{1,2})-(\d{1,2})/)
      time = date[1].match(/(\d+:\d+:\d+)(?:\.(\d*))?\s*(Z|[-+]\d+(:\d\d)?)?/)
      month = head[2].to_i
      day = head[3].to_i
      clock = time[1].split(":")
      hour = clock[0].to_i
      minute = clock[1].to_i
      second = clock[2].to_i
      return false if time[2] && time[2].empty?
      return false if month < 1 || month > 12 || day < 1 || day > 31
      return false if hour > 24 || minute > 59 || second > 60
      return false if hour == 24 && (minute != 0 || second != 0)
      zone = time[3]
      return true if zone.nil? || zone == "Z"
      match = zone.match(/^([+\-]?\d{1,2})\:?(\d{1,2})?$/)
      return true if match.nil?
      offset = match[1].to_i * 3600
      minutes = (match[2] || "0").to_i * 60
      offset = offset < 0 ? offset - minutes : offset + minutes
      offset.abs < 86400
    end

    WORDISH_PUNCTUATION = "!@\#$%^&*(){}<>|/\\~;= \t\r\n\f\v"

    def self.wordish_char?(char)
      return word?(char) && !char.match?(/\d/) if char.ord > 127
      char.match?(/[A-Za-z_]/) || WORDISH_PUNCTUATION.include?(char)
    end

    def self.non_ascii_string?(string)
      return false if string.include?("\n")
      first = string[0]
      second = string[1]
      return false if wordish_char?(first)
      return false if !".:-0123456789".include?(first) && second && wordish_char?(second)
      string.match?(/^:./)
    end

    def self.non_string?(string)
      return true if string.empty?
      return non_ascii_string?(string) unless ascii?(string)
      if string.match?(WORDISH) || string.match?(/\n/)
        return false if string.length > 5
        if string.match?(/^[^ytonf~]/i)
          false
        elsif string == "~" || string.match?(/^null$/i)
          true
        elsif string.match?(/^(yes|true|on)$/i)
          true
        else
          string.match?(/^(no|false|off)$/i)
        end
      elsif string.match?(TIME)
        valid_time?(string)
      elsif string.match?(DATE)
        valid_date?(string)
      elsif string.match?(/^\+?\.inf$/i) || string.match?(/^-\.inf$/i) || string.match?(/^\.nan$/i)
        true
      elsif string.match?(/^:./)
        true
      elsif string.match?(/^[-+]?[0-9][0-9_]*(:[0-5]?[0-9]){1,2}$/) || string.match?(/^[-+]?[0-9][0-9_]*(:[0-5]?[0-9]){1,2}\.[0-9_]*$/)
        true
      elsif string.match?(FLOAT)
        !string.match?(/\A[-+]?\.\Z/)
      else
        string.match?(INTEGER)
      end
    end
  end

  class Tree
    attr_reader :documents, :versions

    def initialize
      @documents = []
      @stack = []
      @versions = []
    end

    def start_document(version)
      @versions << version
      @stack = []
      @root = nil
    end

    def end_document
      @documents << @root
    end

    def attach(node)
      if @stack.empty?
        @root = node
      else
        @stack.last.children << node
      end
      node
    end

    def scalar(value, anchor, tag, plain, quoted, style)
      attach(ScalarNode.new(value, anchor, tag, plain, quoted, style))
    end

    def alias(anchor)
      attach(AliasNode.new(anchor))
    end

    def start_sequence(anchor, tag, implicit, style)
      node = attach(SequenceNode.new(anchor, tag, implicit, style))
      @stack << node
      node
    end

    def start_mapping(anchor, tag, implicit, style)
      node = attach(MappingNode.new(anchor, tag, implicit, style))
      @stack << node
      node
    end

    def end_sequence
      @stack.pop
    end

    def end_mapping
      @stack.pop
    end
  end

  class Registrar
    def initialize
      @ids = {}.compare_by_identity
      @nodes = {}.compare_by_identity
      @counter = 0
    end

    def register(target, node)
      @nodes[target] = node
    end

    def key?(target)
      @nodes.key?(target)
    end

    def id_for(target)
      @ids[target] ||= (@counter += 1)
    end

    def node_for(target)
      @nodes[target]
    end
  end

  class Builder
    DISPATCH = {
      "Encoding" => :visit_Encoding,
      "Object" => :visit_Object,
      "Delegator" => :visit_Object,
      "Data" => :visit_Data,
      "Struct" => :visit_Struct,
      "Exception" => :visit_Exception,
      "NameError" => :visit_NameError,
      "Regexp" => :visit_Regexp,
      "Date" => :visit_Date,
      "DateTime" => :visit_DateTime,
      "Time" => :visit_Time,
      "Rational" => :visit_Rational,
      "Complex" => :visit_Complex,
      "Integer" => :visit_Integer,
      "TrueClass" => :visit_Integer,
      "FalseClass" => :visit_Integer,
      "Float" => :visit_Float,
      "BigDecimal" => :visit_BigDecimal,
      "String" => :visit_String,
      "Module" => :visit_Module,
      "Class" => :visit_Class,
      "Range" => :visit_Range,
      "Hash" => :visit_Hash,
      "Array" => :visit_Array,
      "Enumerator" => :visit_Enumerator,
      "NilClass" => :visit_NilClass,
      "Symbol" => :visit_Symbol,
      "BasicObject" => :visit_BasicObject
    }

    DEFAULT_PERMITTED = [TrueClass, FalseClass, NilClass, Integer, Float, String, Array, Hash]

    attr_reader :tree

    def initialize(options, restricted)
      @tree = Tree.new
      @st = Registrar.new
      @options = options
      @line_width = options[:line_width]
      if @line_width && @line_width < 0
        raise ArgumentError, "Invalid line_width #{@line_width}, must be non-negative or -1 for unlimited." unless @line_width == -1
        @line_width = nil
      end
      @stringify_names = options[:stringify_names]
      @restricted = restricted
      if restricted
        @permitted_classes = {}.compare_by_identity
        DEFAULT_PERMITTED.each { |klass| @permitted_classes[klass] = true }
        Array(options[:permitted_classes]).each { |klass| @permitted_classes[klass] = true }
        @permitted_symbols = {}.compare_by_identity
        Array(options[:permitted_symbols]).each { |symbol| @permitted_symbols[symbol] = true }
        @aliases = options.fetch(:aliases, false)
      end
    end

    def push(object)
      version = []
      version = [1, 1] if @options[:header]
      if @options.key?(:version)
        case @options[:version]
        when Array
          version = @options[:version]
        when String
          version = @options[:version].split(".").map { |part| part.to_i }
        else
          version = [1, 1]
        end
      end
      @tree.start_document(version)
      accept(object)
      @tree.end_document
    end

    def dispatch(klass)
      current = klass
      while current
        name = current.name
        found = name && DISPATCH[name]
        return found if found
        current = current.superclass
      end
      raise TypeError, "can't dump #{klass.name}"
    end

    def accept(target)
      if @restricted
        raise Psych::BadAlias, "Tried to dump an aliased object" if !@aliases && @st.key?(target)
        unless Symbol === target || @permitted_classes[target.class]
          raise Psych::DisallowedClass.new("dump", target.class.name || target.class.inspect)
        end
      end
      if @st.key?(target)
        id = @st.id_for(target)
        node = @st.node_for(target)
        anchor = id.to_s
        node.anchor = anchor
        return @tree.alias(anchor)
      end
      if target.respond_to?(:encode_with)
        dump_coder(target)
      else
        send(dispatch(target.class), target)
      end
    end

    def register(target, node)
      @st.register(target, node)
      node
    end

    def scalar(value, tag = nil, plain = true, quoted = false, style = ANY)
      @tree.scalar(value, nil, tag, plain, quoted, style)
    end

    def visit_Encoding(object)
      @tree.scalar(object.name, nil, "!ruby/encoding", false, false, ANY)
    end

    def visit_Object(object)
      tag = Psych.dump_tags[object.class]
      unless tag
        klass = object.class == Object ? nil : object.class.name
        tag = ["!ruby/object", klass].compact.join(":")
      end
      map = @tree.start_mapping(nil, tag, false, BLOCK)
      register(object, map)
      dump_ivars(object)
      @tree.end_mapping
    end

    def visit_Data(object)
      ivars = object.instance_variables
      if ivars.empty?
        tag = ["!ruby/data", object.class.name].compact.join(":")
        register(object, @tree.start_mapping(nil, tag, false, BLOCK))
        object.members.each do |member|
          @tree.scalar(member.to_s, nil, nil, true, false, ANY)
          accept(object.send(member))
        end
        @tree.end_mapping
      else
        tag = ["!ruby/data-with-ivars", object.class.name].compact.join(":")
        node = @tree.start_mapping(nil, tag, false, BLOCK)
        register(object, node)
        accept("members")
        @tree.start_mapping(nil, nil, true, BLOCK)
        object.members.each do |member|
          @tree.scalar(member.to_s, nil, nil, true, false, ANY)
          accept(object.send(member))
        end
        @tree.end_mapping
        accept("ivars")
        @tree.start_mapping(nil, nil, true, BLOCK)
        ivars.each do |ivar|
          accept(ivar.to_s)
          accept(object.instance_variable_get(ivar))
        end
        @tree.end_mapping
        @tree.end_mapping
      end
    end

    def visit_Struct(object)
      tag = ["!ruby/struct", object.class.name].compact.join(":")
      register(object, @tree.start_mapping(nil, tag, false, BLOCK))
      object.members.each do |member|
        @tree.scalar(member.to_s, nil, nil, true, false, ANY)
        accept(object[member])
      end
      dump_ivars(object)
      @tree.end_mapping
    end

    def visit_Exception(object)
      dump_exception(object, object.message.to_s)
    end

    def visit_NameError(object)
      dump_exception(object, object.message.to_s)
    end

    def visit_Regexp(object)
      register(object, @tree.scalar(object.inspect, nil, "!ruby/regexp", false, false, ANY))
    end

    def visit_Date(object)
      register(object, @tree.scalar(object.strftime("%Y-%m-%d"), nil, nil, true, false, ANY))
    end

    def visit_DateTime(object)
      time = object.italy
      formatted = format_time(time, time.offset.zero?)
      register(object, @tree.scalar(formatted, nil, "!ruby/object:DateTime", false, false, ANY))
    end

    def visit_Time(object)
      register(object, @tree.scalar(format_time(object), nil, nil, true, false, ANY))
    end

    def visit_Rational(object)
      register(object, @tree.start_mapping(nil, "!ruby/object:Rational", false, BLOCK))
      ["denominator", object.denominator.to_s, "numerator", object.numerator.to_s].each do |text|
        @tree.scalar(text, nil, nil, true, false, ANY)
      end
      @tree.end_mapping
    end

    def visit_Complex(object)
      register(object, @tree.start_mapping(nil, "!ruby/object:Complex", false, BLOCK))
      ["real", object.real.to_s, "image", object.imag.to_s].each do |text|
        @tree.scalar(text, nil, nil, true, false, ANY)
      end
      @tree.end_mapping
    end

    def visit_Integer(object)
      @tree.scalar(object.to_s, nil, nil, true, false, ANY)
    end

    def visit_Float(object)
      if object.nan?
        @tree.scalar(".nan", nil, nil, true, false, ANY)
      elsif object.infinite?
        @tree.scalar(object.infinite? > 0 ? ".inf" : "-.inf", nil, nil, true, false, ANY)
      else
        @tree.scalar(object.to_s, nil, nil, true, false, ANY)
      end
    end

    def visit_BigDecimal(object)
      @tree.scalar(object._dump, nil, "!ruby/object:BigDecimal", false, false, ANY)
    end

    def binary?(string)
      string.respond_to?(:ascii_only?) && string.encoding == Encoding::ASCII_8BIT && !string.ascii_only?
    end

    def visit_String(object)
      plain = true
      quote = true
      style = PLAIN
      tag = nil
      if binary?(object)
        object = [object].pack("m0")
        tag = "!binary"
        style = LITERAL
        plain = false
        quote = false
      elsif Scalars.literal?(object)
        style = LITERAL
      elsif object == "<<"
        style = SINGLE_QUOTED
        tag = "tag:yaml.org,2002:str"
        plain = false
        quote = false
      elsif object == "y" || object == "Y" || object == "n" || object == "N"
        style = DOUBLE_QUOTED
      elsif @line_width && object.length > @line_width
        style = FOLDED
      elsif Scalars.first_char_double_quoted?(object)
        style = DOUBLE_QUOTED
      elsif Scalars.non_string?(object) || object.match?(/\A0[0-7]*[89]/)
        style = SINGLE_QUOTED
      end
      primitive = object.class == ::String
      ivars = primitive ? [] : object.instance_variables
      if ivars.empty?
        unless primitive
          tag = "!ruby/string:#{object.class}"
          plain = false
          quote = false
        end
        @tree.scalar(object, nil, tag, plain, quote, style)
      else
        maptag = "!ruby/string"
        maptag += ":#{object.class}" unless object.class == ::String
        register(object, @tree.start_mapping(nil, maptag, false, BLOCK))
        @tree.scalar("str", nil, nil, true, false, ANY)
        @tree.scalar(object, nil, tag, plain, quote, style)
        dump_ivars(object)
        @tree.end_mapping
      end
    end

    def visit_Module(object)
      raise TypeError, "can't dump anonymous module: #{object}" unless object.name
      register(object, @tree.scalar(object.name, nil, "!ruby/module", false, false, SINGLE_QUOTED))
    end

    def visit_Class(object)
      raise TypeError, "can't dump anonymous class: #{object}" unless object.name
      register(object, @tree.scalar(object.name, nil, "!ruby/class", false, false, SINGLE_QUOTED))
    end

    def visit_Range(object)
      register(object, @tree.start_mapping(nil, "!ruby/range", false, BLOCK))
      ["begin", object.begin, "end", object.end, "excl", object.exclude_end?].each { |item| accept(item) }
      @tree.end_mapping
    end

    def visit_Hash(object)
      if object.class == ::Hash
        register(object, @tree.start_mapping(nil, nil, true, BLOCK))
        object.each do |key, value|
          accept(@stringify_names && Symbol === key ? key.to_s : key)
          accept(value)
        end
        @tree.end_mapping
      else
        visit_hash_subclass(object)
      end
    end

    def visit_Array(object)
      if object.class == ::Array
        visit_Enumerator(object)
      else
        visit_array_subclass(object)
      end
    end

    def visit_Enumerator(object)
      register(object, @tree.start_sequence(nil, nil, true, BLOCK))
      object.each { |item| accept(item) }
      @tree.end_sequence
    end

    def visit_NilClass(object)
      @tree.scalar("", nil, "tag:yaml.org,2002:null", true, false, ANY)
    end

    def visit_Symbol(object)
      if @restricted && !(@permitted_classes[Symbol] || @permitted_symbols[object])
        raise Psych::DisallowedClass.new("dump", "Symbol(#{object.inspect})")
      end
      if object.empty?
        @tree.scalar("", nil, "!ruby/symbol", false, false, ANY)
      else
        @tree.scalar(":#{object}", nil, nil, true, false, ANY)
      end
    end

    def visit_BasicObject(object)
      tag = Psych.dump_tags[object.class]
      tag ||= "!ruby/marshalable:#{object.class.name}"
      map = @tree.start_mapping(nil, tag, false, BLOCK)
      register(object, map)
      object.marshal_dump.each { |item| accept(item) }
      @tree.end_mapping
    end

    def visit_array_subclass(object)
      tag = "!ruby/array:#{object.class}"
      ivars = object.instance_variables
      if ivars.empty?
        node = @tree.start_sequence(nil, tag, false, BLOCK)
        register(object, node)
        object.each { |item| accept(item) }
        @tree.end_sequence
      else
        node = @tree.start_mapping(nil, tag, false, BLOCK)
        register(object, node)
        accept("internal")
        @tree.start_sequence(nil, nil, true, BLOCK)
        object.each { |item| accept(item) }
        @tree.end_sequence
        accept("ivars")
        @tree.start_mapping(nil, nil, true, BLOCK)
        ivars.each do |ivar|
          accept(ivar)
          accept(object.instance_variable_get(ivar))
        end
        @tree.end_mapping
        @tree.end_mapping
      end
    end

    def visit_hash_subclass(object)
      ivars = object.instance_variables
      if ivars.any?
        tag = "!ruby/hash-with-ivars:#{object.class}"
        node = @tree.start_mapping(nil, tag, false, BLOCK)
        register(object, node)
        accept("ivars")
        @tree.start_mapping(nil, nil, true, BLOCK)
        ivars.each do |ivar|
          accept(ivar)
          accept(object.instance_variable_get(ivar))
        end
        @tree.end_mapping
        accept("elements")
        @tree.start_mapping(nil, nil, true, BLOCK)
        object.each do |key, value|
          accept(key)
          accept(value)
        end
        @tree.end_mapping
        @tree.end_mapping
      else
        tag = "!ruby/hash:#{object.class}"
        node = @tree.start_mapping(nil, tag, false, BLOCK)
        register(object, node)
        object.each do |key, value|
          accept(key)
          accept(value)
        end
        @tree.end_mapping
      end
    end

    def dump_exception(object, message)
      tag = ["!ruby/exception", object.class.name].join(":")
      @tree.start_mapping(nil, tag, false, BLOCK)
      if message
        @tree.scalar("message", nil, nil, true, false, ANY)
        accept(message)
      end
      @tree.scalar("backtrace", nil, nil, true, false, ANY)
      accept(object.backtrace)
      dump_ivars(object)
      @tree.end_mapping
    end

    def format_time(time, utc = time.utc?)
      if utc
        time.strftime("%Y-%m-%d %H:%M:%S.%9N Z")
      else
        time.strftime("%Y-%m-%d %H:%M:%S.%9N %:z")
      end
    end

    def dump_coder(object)
      tag = Psych.dump_tags[object.class]
      unless tag
        klass = object.class == Object ? nil : object.class.name
        tag = ["!ruby/object", klass].compact.join(":")
      end
      coder = Psych::Coder.new(tag)
      object.encode_with(coder)
      emit_coder(coder, object)
    end

    def emit_coder(coder, object)
      case coder.type
      when :scalar
        @tree.scalar(coder.scalar, nil, coder.tag, coder.tag.nil?, false, coder.style)
      when :seq
        @tree.start_sequence(nil, coder.tag, coder.tag.nil?, coder.style)
        coder.seq.each { |item| accept(item) }
        @tree.end_sequence
      when :map
        register(object, @tree.start_mapping(nil, coder.tag, coder.implicit, coder.style))
        coder.map.each do |key, value|
          accept(key)
          accept(value)
        end
        @tree.end_mapping
      when :object
        accept(coder.object)
      end
    end

    def dump_ivars(target)
      target.instance_variables.each do |ivar|
        @tree.scalar(ivar.to_s.sub(/^@/, ""), nil, nil, true, false, ANY)
        accept(target.instance_variable_get(ivar))
      end
    end
  end

  class Emitter
    TAG_HANDLES = [["!", "!"], ["!!", "tag:yaml.org,2002:"]]

    def initialize(options)
      indent = options[:indentation]
      @best_indent = indent && indent > 1 && indent < 10 ? indent : 2
      width = options[:line_width] || 0
      width = 80 if width >= 0 && width <= @best_indent * 2
      width = 1 << 30 if width < 0
      @best_width = width
      @out = +""
      @column = 0
      @whitespace = true
      @indention = true
      @open_ended = 0
      @indent = -1
      @indents = []
      @canonical = options[:canonical] ? true : false
      @flow_level = 0
    end

    def emit(tree)
      tree.documents.each_with_index do |root, index|
        version = tree.versions[index]
        if !version.empty? && @open_ended != 0
          write_indicator("...", true, false, false)
          write_indent
        end
        @open_ended = 0
        unless version.empty?
          write_indicator("%YAML", true, false, false)
          write_indicator(version.join("."), true, false, false)
          write_indent
        end
        write_indent
        write_indicator("---", true, false, false)
        write_indent if @canonical
        @open_ended = 0
        emit_node(root, true, false, false, false)
        write_indent
      end
      if @open_ended == 2
        write_indicator("...", true, false, false)
        @open_ended = 0
        write_indent
      end
      @out
    end

    def put(char)
      @out << char
      @column += 1
    end

    def put_break
      @out << "\n"
      @column = 0
    end

    def write_break(char)
      if char == "\n"
        put_break
      else
        @out << char
        @column = 0
      end
    end

    def write_indent
      indent = @indent >= 0 ? @indent : 0
      put_break if !@indention || @column > indent || (@column == indent && !@whitespace)
      put(" ") while @column < indent
      @whitespace = true
      @indention = true
    end

    def write_indicator(text, need_whitespace, is_whitespace, is_indention)
      put(" ") if need_whitespace && !@whitespace
      @out << text
      @column += text.length
      @whitespace = is_whitespace
      @indention = @indention && is_indention
    end

    def increase_indent(flow, indentless)
      @indents << @indent
      if @indent < 0
        @indent = flow ? @best_indent : 0
      elsif !indentless
        @indent += @best_indent
      end
    end

    def pop_indent
      @indent = @indents.pop
    end

    def break_char?(char)
      char == "\n" || char == "\r" || char == "\u0085" || char == "\u2028" || char == "\u2029"
    end

    def blank_or_break?(char)
      char.nil? || char == " " || char == "\t" || break_char?(char)
    end

    def printable?(char)
      code = char.ord
      code == 0x0A || (code >= 0x20 && code <= 0x7E) || (code >= 0xA0 && code <= 0xD7FF) || (code >= 0xE000 && code <= 0xFFFD && code != 0xFEFF)
    end

    def analyze(value)
      chars = value.chars
      size = chars.size
      if size == 0
        return { multiline: false, flow_plain: false, block_plain: true, single: true, block: false }
      end
      block_indicators = false
      flow_indicators = false
      line_breaks = false
      special = false
      leading_space = false
      leading_break = false
      trailing_space = false
      trailing_break = false
      break_space = false
      space_break = false
      previous_space = false
      previous_break = false
      if size >= 3 && ((chars[0] == "-" && chars[1] == "-" && chars[2] == "-") || (chars[0] == "." && chars[1] == "." && chars[2] == "."))
        block_indicators = true
        flow_indicators = true
      end
      preceded = true
      followed = blank_or_break?(chars[1])
      index = 0
      while index < size
        char = chars[index]
        first = index == 0
        last = index == size - 1
        if first
          case char
          when "#", ",", "[", "]", "{", "}", "&", "*", "!", "|", ">", "'", "\"", "%", "@", "`"
            flow_indicators = true
            block_indicators = true
          when "?", ":"
            flow_indicators = true
            block_indicators = true if followed
          when "-"
            if followed
              flow_indicators = true
              block_indicators = true
            end
          end
        else
          case char
          when ",", "?", "[", "]", "{", "}"
            flow_indicators = true
          when ":"
            flow_indicators = true
            block_indicators = true if followed
          when "#"
            if preceded
              flow_indicators = true
              block_indicators = true
            end
          end
        end
        special = true unless printable?(char)
        is_break = break_char?(char)
        line_breaks = true if is_break
        if char == " "
          leading_space = true if first
          trailing_space = true if last
          break_space = true if previous_break
          previous_space = true
          previous_break = false
        elsif is_break
          leading_break = true if first
          trailing_break = true if last
          space_break = true if previous_space
          previous_space = false
          previous_break = true
        else
          previous_space = false
          previous_break = false
        end
        preceded = blank_or_break?(char)
        followed = blank_or_break?(chars[index + 2]) if index + 1 < size
        index += 1
      end
      flow_plain = true
      block_plain = true
      single = true
      block = true
      if leading_space || leading_break || trailing_space || trailing_break
        flow_plain = false
        block_plain = false
      end
      block = false if trailing_space
      if break_space
        flow_plain = false
        block_plain = false
        single = false
      end
      if space_break || special
        flow_plain = false
        block_plain = false
        single = false
        block = false
      end
      if line_breaks
        flow_plain = false
        block_plain = false
      end
      flow_plain = false if flow_indicators
      block_plain = false if block_indicators
      { multiline: line_breaks, flow_plain: flow_plain, block_plain: block_plain, single: single, block: block }
    end

    def tag_parts(tag)
      TAG_HANDLES.each do |handle, prefix|
        return [handle, tag[prefix.length, tag.length]] if prefix.length < tag.length && tag[0, prefix.length] == prefix
      end
      [nil, tag]
    end

    def scalar_tag_used?(node)
      node.tag && (@canonical || (!node.plain && !node.quoted))
    end

    def collection_tag_used?(node)
      node.tag && (@canonical || !node.implicit)
    end

    def empty?(node)
      (SequenceNode === node) && node.children.empty?
    end

    def simple_key?(node)
      length = 0
      case node
      when AliasNode
        length += node.anchor.length
      when ScalarNode
        info = analyze(node.value)
        return false if info[:multiline]
        length += node.anchor.length if node.anchor
        length += tag_length(node) if scalar_tag_used?(node)
        length += node.value.bytesize
      else
        return false unless empty?(node)
        length += node.anchor.length if node.anchor
        length += tag_length(node) if collection_tag_used?(node)
      end
      length <= 128
    end

    def tag_length(node)
      handle, suffix = tag_parts(node.tag)
      (handle ? handle.length : 0) + suffix.length
    end

    def emit_node(node, root, sequence, mapping, simple_key)
      case node
      when AliasNode
        write_indicator("*", true, false, false)
        @out << node.anchor
        @column += node.anchor.length
        @whitespace = false
        @indention = false
        put(" ") if simple_key
      when ScalarNode
        emit_scalar(node, simple_key)
      when MappingNode
        emit_mapping(node, mapping)
      else
        emit_sequence(node, mapping)
      end
    end

    def process_anchor(node)
      return unless node.anchor
      write_indicator("&", true, false, false)
      @out << node.anchor
      @column += node.anchor.length
      @whitespace = false
      @indention = false
    end

    def tag_content(text)
      out = +""
      text.each_char do |char|
        code = char.ord
        if (code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || ";/?:@&=+$,_.~*'()[]-".include?(char)
          out << char
        else
          char.bytes.each { |byte| out << "%" << byte.to_s(16).upcase.rjust(2, "0") }
        end
      end
      out
    end

    def process_tag(node, handle_override = nil)
      handle, suffix = nil, nil
      if handle_override
        handle = handle_override
        suffix = nil
      else
        handle, suffix = tag_parts(node.tag)
      end
      if handle
        put(" ") unless @whitespace
        @out << handle
        @column += handle.length
        @whitespace = false
        @indention = false
        if suffix
          content = tag_content(suffix)
          @out << content
          @column += content.length
          @whitespace = false
          @indention = false
        end
      else
        write_indicator("!<", true, false, false)
        content = tag_content(suffix)
        @out << content
        @column += content.length
        @whitespace = false
        @indention = false
        write_indicator(">", false, false, false)
      end
    end

    def emit_scalar(node, simple_key)
      info = analyze(node.value)
      style = node.style
      has_tag = scalar_tag_used?(node)
      style = PLAIN if style == ANY
      style = DOUBLE_QUOTED if @canonical
      style = DOUBLE_QUOTED if simple_key && info[:multiline]
      if style == PLAIN
        style = SINGLE_QUOTED unless @flow_level > 0 ? info[:flow_plain] : info[:block_plain]
        style = SINGLE_QUOTED if node.value.empty? && (@flow_level > 0 || simple_key)
        style = SINGLE_QUOTED if !has_tag && !node.plain
      end
      style = DOUBLE_QUOTED if style == SINGLE_QUOTED && !info[:single]
      style = DOUBLE_QUOTED if (style == LITERAL || style == FOLDED) && (!info[:block] || @flow_level > 0 || simple_key)
      bang = !has_tag && !node.quoted && style != PLAIN
      process_anchor(node)
      if bang
        process_tag(node, "!")
      elsif has_tag
        process_tag(node)
      end
      increase_indent(false, false)
      @indent = @best_indent if @indents.last < 0
      write_scalar(node.value, style, simple_key)
      pop_indent
    end

    def write_scalar(value, style, simple_key)
      case style
      when PLAIN
        write_plain(value, !simple_key)
      when SINGLE_QUOTED
        write_single_quoted(value, !simple_key)
      when DOUBLE_QUOTED
        write_double_quoted(value, !simple_key)
      when LITERAL
        write_literal(value)
      else
        write_folded(value)
      end
    end

    def write_char(char)
      @out << char
      @column += 1
    end

    def write_plain(value, allow_breaks)
      put(" ") if !@whitespace && (!value.empty? || @flow_level > 0)
      chars = value.chars
      spaces = false
      breaks = false
      index = 0
      while index < chars.size
        char = chars[index]
        if char == " "
          if allow_breaks && !spaces && @column > @best_width && chars[index + 1] != " "
            write_indent
          else
            write_char(char)
          end
          spaces = true
        elsif break_char?(char)
          put_break if !breaks && char == "\n"
          write_break(char)
          @indention = true
          breaks = true
        else
          write_indent if breaks
          write_char(char)
          @indention = false
          spaces = false
          breaks = false
        end
        index += 1
      end
      @whitespace = false
      @indention = false
    end

    def write_single_quoted(value, allow_breaks)
      write_indicator("'", true, false, false)
      chars = value.chars
      size = chars.size
      spaces = false
      breaks = false
      index = 0
      while index < size
        char = chars[index]
        if char == " "
          if allow_breaks && !spaces && @column > @best_width && index != 0 && index != size - 1 && chars[index + 1] != " "
            write_indent
          else
            write_char(char)
          end
          spaces = true
        elsif break_char?(char)
          put_break if !breaks && char == "\n"
          write_break(char)
          @indention = true
          breaks = true
        else
          write_indent if breaks
          put("'") if char == "'"
          write_char(char)
          @indention = false
          spaces = false
          breaks = false
        end
        index += 1
      end
      write_indent if breaks
      write_indicator("'", false, false, false)
      @whitespace = false
      @indention = false
    end

    ESCAPES = {
      0x00 => "0", 0x07 => "a", 0x08 => "b", 0x09 => "t", 0x0A => "n", 0x0B => "v", 0x0C => "f", 0x0D => "r",
      0x1B => "e", 0x22 => "\"", 0x5C => "\\", 0x85 => "N", 0xA0 => "_", 0x2028 => "L", 0x2029 => "P"
    }

    def write_double_quoted(value, allow_breaks)
      write_indicator("\"", true, false, false)
      chars = value.chars
      size = chars.size
      spaces = false
      index = 0
      while index < size
        char = chars[index]
        code = char.ord
        if !printable?(char) || code == 0xFEFF || break_char?(char) || char == "\"" || char == "\\"
          put("\\")
          escape = ESCAPES[code]
          if escape
            put(escape)
          elsif code <= 0xFF
            put("x")
            @out << code.to_s(16).upcase.rjust(2, "0")
            @column += 2
          elsif code <= 0xFFFF
            put("u")
            @out << code.to_s(16).upcase.rjust(4, "0")
            @column += 4
          else
            put("U")
            @out << code.to_s(16).upcase.rjust(8, "0")
            @column += 8
          end
          spaces = false
        elsif char == " "
          if allow_breaks && !spaces && @column > @best_width && index != 0 && index != size - 1
            write_indent
            put("\\") if chars[index + 1] == " "
          else
            write_char(char)
          end
          spaces = true
        else
          write_char(char)
          spaces = false
        end
        index += 1
      end
      write_indicator("\"", false, false, false)
      @whitespace = false
      @indention = false
    end

    def block_scalar_hints(chars)
      first = chars[0]
      if first == " " || (first && break_char?(first))
        write_indicator(@best_indent.to_s, false, false, false)
      end
      @open_ended = 0
      hint = nil
      if chars.empty?
        hint = "-"
      else
        last = chars[chars.size - 1]
        if !break_char?(last)
          hint = "-"
        elsif chars.size == 1
          hint = "+"
          @open_ended = 2
        elsif break_char?(chars[chars.size - 2])
          hint = "+"
          @open_ended = 2
        end
      end
      write_indicator(hint, false, false, false) if hint
    end

    def write_literal(value)
      chars = value.chars
      write_indicator("|", true, false, false)
      block_scalar_hints(chars)
      put_break
      @indention = true
      @whitespace = true
      breaks = true
      chars.each do |char|
        if break_char?(char)
          write_break(char)
          @indention = true
          breaks = true
        else
          write_indent if breaks
          write_char(char)
          @indention = false
          breaks = false
        end
      end
    end

    def write_folded(value)
      chars = value.chars
      size = chars.size
      write_indicator(">", true, false, false)
      block_scalar_hints(chars)
      put_break
      @indention = true
      @whitespace = true
      breaks = true
      leading_spaces = true
      index = 0
      while index < size
        char = chars[index]
        if break_char?(char)
          if !breaks && !leading_spaces && char == "\n"
            probe = index
            probe += 1 while probe < size && break_char?(chars[probe])
            put_break unless blank_or_break?(chars[probe]) || chars[probe] == " " || chars[probe] == "\t"
          end
          write_break(char)
          @indention = true
          breaks = true
        else
          if breaks
            write_indent
            leading_spaces = char == " " || char == "\t"
          end
          if !breaks && char == " " && chars[index + 1] != " " && @column > @best_width
            write_indent
          else
            write_char(char)
          end
          @indention = false
          breaks = false
        end
        index += 1
      end
    end

    def flow?(node)
      @flow_level > 0 || @canonical || node.style == FLOW || node.children.empty?
    end

    def flow_break
      write_indent if @canonical || @column > @best_width
    end

    def flow_close(node, closer)
      @flow_level -= 1
      pop_indent
      if @canonical && !node.children.empty?
        write_indicator(",", false, false, false)
        write_indent
      end
      write_indicator(closer, false, false, false)
    end

    def emit_sequence(node, mapping_context)
      process_anchor(node)
      process_tag(node) if collection_tag_used?(node)
      if flow?(node)
        write_indicator("[", true, true, false)
        increase_indent(true, false)
        @flow_level += 1
        node.children.each_with_index do |child, index|
          write_indicator(",", false, false, false) if index > 0
          flow_break
          emit_node(child, false, true, false, false)
        end
        flow_close(node, "]")
      else
        increase_indent(false, mapping_context && !@indention)
        node.children.each do |child|
          write_indent
          write_indicator("-", true, false, true)
          emit_node(child, false, true, false, false)
        end
        pop_indent
      end
    end

    def emit_mapping(node, mapping_context)
      process_anchor(node)
      process_tag(node) if collection_tag_used?(node)
      flow = flow?(node)
      if flow
        write_indicator("{", true, true, false)
        @flow_level += 1
      end
      increase_indent(flow, false)
      pairs = node.children
      index = 0
      while index < pairs.size
        key = pairs[index]
        value = pairs[index + 1]
        if flow
          write_indicator(",", false, false, false) if index > 0
          flow_break
        else
          write_indent
        end
        if !@canonical && simple_key?(key)
          emit_node(key, false, false, true, true)
          write_indicator(":", false, false, false)
        else
          write_indicator("?", true, false, !flow)
          emit_node(key, false, false, true, false)
          if flow
            flow_break
          else
            write_indent
          end
          write_indicator(":", true, false, !flow)
        end
        emit_node(value, false, false, true, false)
        index += 2
      end
      if flow
        flow_close(node, "}")
      else
        pop_indent
      end
    end
  end

  def self.dump(objects, options, restricted)
    builder = Builder.new(options, restricted)
    objects.each { |object| builder.push(object) }
    Emitter.new(options).emit(builder.tree)
  end
end
