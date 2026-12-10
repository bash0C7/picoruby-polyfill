module PicorubyPolyfillArgf
  class State
    attr_accessor :file, :filename, :next_p, :init_p, :lineno, :last_lineno, :file_lineno, :binmode, :external, :internal

    def initialize
      @file = nil
      @filename = "-"
      @next_p = 0
      @init_p = 0
      @lineno = 0
      @last_lineno = 0
      @file_lineno = 0
      @binmode = false
      @external = nil
      @internal = nil
    end
  end

  def self.integer(value)
    return value if Integer === value
    unless value.respond_to?(:to_int)
      name = if value.nil?
        "nil"
      elsif true.equal?(value)
        "true"
      elsif false.equal?(value)
        "false"
      else
        value.class
      end
      raise TypeError, "no implicit conversion of #{name} into Integer"
    end
    value.to_int
  end

  def self.separator(value)
    return value if value.nil? || String === value
    unless value.respond_to?(:to_str)
      name = true.equal?(value) ? "true" : (false.equal?(value) ? "false" : value.class)
      raise TypeError, "no implicit conversion of #{name} into String"
    end
    value.to_str
  end

  def self.getline(io, args, chomp)
    separator = $/ || "\n"
    limit = nil
    case args.size
    when 0
    when 1
      argument = args[0]
      if argument.nil? || String === argument || argument.respond_to?(:to_str)
        separator = separator(argument)
      else
        limit = integer(argument)
      end
    when 2
      separator = separator(args[0])
      limit = args[1].nil? ? nil : integer(args[1])
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..2)"
    end
    limit = nil if limit && limit < 0
    return "" if limit == 0
    paragraph = separator == ""
    line = limit.nil? && !paragraph ? whole_line(io, separator) : limited_line(io, separator, limit, paragraph)
    chomp ? chomped(line, separator, paragraph) : line
  end

  def self.whole_line(io, separator)
    return io.gets if separator == "\n"
    io.gets(separator)
  end

  def self.limited_line(io, separator, limit, paragraph)
    if paragraph
      separator = "\n\n"
      while (char = io.getc)
        unless char == "\n"
          io.ungetc(char)
          break
        end
      end
    end
    line = ""
    size = 0
    last = separator ? separator[-1] : nil
    while limit.nil? || size < limit
      char = io.getc
      break if char.nil?
      line << char
      size += char.bytesize
      break if separator && char == last && line.end_with?(separator)
    end
    return nil if line.empty?
    if paragraph && line.end_with?(separator)
      while (char = io.getc)
        unless char == "\n"
          io.ungetc(char)
          break
        end
      end
    end
    line
  end

  def self.chomped(line, separator, paragraph)
    return line if line.nil? || separator.nil?
    if paragraph
      return line.end_with?("\n\n") ? line[0, line.size - 2] : line
    end
    if separator == "\n"
      return line[0, line.size - 2] if line.end_with?("\r\n")
      return line.end_with?("\n") ? line[0, line.size - 1] : line
    end
    line.end_with?(separator) ? line[0, line.size - separator.size] : line
  end

  def self.close(state)
    file = state.file
    return if file.equal?($stdin)
    file.close if file && !file.closed?
    state.init_p = -1
  end

  def self.next_argv(state)
    if state.init_p == 0
      state.next_p = ARGV.size > 0 ? 1 : -1
      state.init_p = 1
    elsif state.next_p == -1 && ARGV.size > 0
      state.next_p = 1
    end
    if state.next_p == 1
      return false if ARGV.empty?
      name = ARGV.shift
      name = name.to_path if !(String === name) && name.respond_to?(:to_path)
      name = name.to_str if !(String === name) && name.respond_to?(:to_str)
      state.filename = name
      $FILENAME = name
      if name == "-"
        state.file = $stdin
      else
        begin
          state.file = File.open(name, state.binmode ? "rb" : "r")
        rescue SystemCallError => error
          raise error.class.new(name, "rb_sysopen")
        end
      end
      state.file_lineno = 0
      state.next_p = 0
    elsif state.next_p == -1
      state.file = $stdin
      state.filename = "-"
      $FILENAME = "-"
    end
    state.init_p = 1 if state.init_p == -1
    true
  end

  def self.gets(state, args, chomp)
    loop do
      return nil unless next_argv(state)
      line = getline(state.file, args, chomp)
      if line.nil? && state.next_p != -1
        close(state)
        state.next_p = 1
        next
      end
      unless line.nil?
        state.lineno += 1
        state.file_lineno += 1
        state.last_lineno = state.lineno
        $. = state.lineno
      end
      return line
    end
  end

  def self.each_unit(state, count_lines, reader)
    while next_argv(state)
      file = state.file
      finished = true
      while true
        item = reader.call(file)
        break if item.nil?
        if count_lines
          state.lineno += 1
          state.file_lineno += 1
          state.last_lineno = state.lineno
          $. = state.lineno
        end
        yield item
        if state.init_p == -1 || !file.equal?(state.file)
          finished = false
          break
        end
      end
      if finished
        state.next_p = 1
        close(state)
        state.init_p = 1
      end
    end
  end

  def self.read(state, length, buffer)
    length = integer(length) unless length.nil?
    unless buffer.nil?
      buffer = to_string(buffer)
      buffer.replace("")
    end
    result = buffer
    wanted = length
    loop do
      return result unless next_argv(state)
      part = wanted.nil? ? state.file.read : state.file.read(wanted)
      if result.nil?
        result = part
      elsif !part.nil?
        result << part
      end
      if part.nil? || length.nil?
        if state.next_p != -1
          close(state)
          state.next_p = 1
          next
        end
      elsif result.bytesize < length
        wanted = length - result.bytesize
        next
      end
      return result
    end
  end

  def self.to_string(value)
    return value if String === value
    raise TypeError, "no implicit conversion of #{value.nil? ? "nil" : value.class} into String" unless value.respond_to?(:to_str)
    value.to_str
  end

  def self.partial(state, length, buffer, exception)
    length = integer(length)
    buffer = to_string(buffer) unless buffer.nil?
    unless next_argv(state)
      buffer.replace("") if buffer
      raise EOFError, "end of file reached" if exception
      return nil
    end
    data = state.file.read(length)
    if data.nil?
      if state.next_p == -1
        raise EOFError, "end of file reached" if exception
        return nil
      end
      close(state)
      state.next_p = 1
      if ARGV.empty?
        raise EOFError, "end of file reached" if exception
        return nil
      end
      return buffer.nil? ? "" : buffer.replace("")
    end
    return data if buffer.nil?
    buffer.replace(data)
  end

  def self.character(state, name)
    loop do
      return nil unless next_argv(state)
      value = state.file.send(name)
      if value.nil? && state.next_p != -1
        close(state)
        state.next_p = 1
        next
      end
      return value
    end
  end

  def self.write_io(state)
    raise IOError, "not opened for writing" unless state.file
    state.file
  end

  def self.stream(state, message)
    raise ArgumentError, message unless next_argv(state)
    state.file
  end
end

argf_class = Class.new do
  include Enumerable

  def initialize
    @state = PicorubyPolyfillArgf::State.new
  end

  def argv
    ARGV
  end

  def filename
    PicorubyPolyfillArgf.next_argv(@state)
    @state.filename
  end

  alias path filename

  def file
    PicorubyPolyfillArgf.next_argv(@state)
    @state.file
  end

  def lineno
    @state.lineno
  end

  def lineno=(value)
    @state.lineno = PicorubyPolyfillArgf.integer(value)
    @state.last_lineno = @state.lineno
    $. = @state.lineno
    value
  end

  def gets(*args, chomp: false)
    $_ = PicorubyPolyfillArgf.gets(@state, args, chomp)
  end

  def readline(*args, chomp: false)
    raise EOFError, "end of file reached" unless PicorubyPolyfillArgf.next_argv(@state)
    line = gets(*args, chomp: chomp)
    raise EOFError, "end of file reached" if line.nil?
    line
  end

  def readlines(*args, chomp: false)
    state = @state
    start = state.lineno
    result = []
    while PicorubyPolyfillArgf.next_argv(state)
      lines = []
      while (line = PicorubyPolyfillArgf.getline(state.file, args, chomp))
        lines << line
      end
      PicorubyPolyfillArgf.close(state)
      state.next_p = 1
      result.concat(lines)
      state.lineno = start + result.size
      state.file_lineno += lines.size
      state.last_lineno = state.lineno
      $. = state.lineno
    end
    state.init_p = 0
    result
  end

  alias to_a readlines

  def each_line(*args, chomp: false)
    return enum_for(:each_line, *args, chomp: chomp) unless block_given?
    reader = proc { |file| PicorubyPolyfillArgf.getline(file, args, chomp) }
    PicorubyPolyfillArgf.each_unit(@state, true, reader) { |line| yield line }
    self
  end

  alias each each_line

  def each_byte
    return enum_for(:each_byte) unless block_given?
    PicorubyPolyfillArgf.each_unit(@state, false, proc { |file| file.getbyte }) { |byte| yield byte }
    self
  end

  def each_char
    return enum_for(:each_char) unless block_given?
    PicorubyPolyfillArgf.each_unit(@state, false, proc { |file| file.getc }) { |char| yield char }
    self
  end

  def each_codepoint
    return enum_for(:each_codepoint) unless block_given?
    PicorubyPolyfillArgf.each_unit(@state, false, proc { |file| file.getc }) { |char| yield char.ord }
    self
  end

  def getc
    PicorubyPolyfillArgf.character(@state, :getc)
  end

  def getbyte
    PicorubyPolyfillArgf.character(@state, :getbyte)
  end

  def readchar
    loop do
      raise EOFError, "end of file reached" unless PicorubyPolyfillArgf.next_argv(@state)
      char = @state.file.getc
      if char.nil? && @state.next_p != -1
        PicorubyPolyfillArgf.close(@state)
        @state.next_p = 1
        next
      end
      return char
    end
  end

  def readbyte
    return nil unless PicorubyPolyfillArgf.next_argv(@state)
    byte = getbyte
    raise EOFError, "end of file reached" if byte.nil?
    byte
  end

  def read(length = nil, buffer = nil)
    PicorubyPolyfillArgf.read(@state, length, buffer)
  end

  def readpartial(length, buffer = nil)
    PicorubyPolyfillArgf.partial(@state, length, buffer, true)
  end

  def read_nonblock(length, buffer = nil, exception: true)
    PicorubyPolyfillArgf.partial(@state, length, buffer, exception)
  end

  def eof?
    PicorubyPolyfillArgf.next_argv(@state)
    return false unless @state.file
    return true if @state.init_p == 0
    PicorubyPolyfillArgf.next_argv(@state)
    @state.file.eof?
  end

  alias eof eof?

  def skip
    if @state.init_p != 0 && @state.next_p == 0
      PicorubyPolyfillArgf.close(@state)
      @state.next_p = 1
    end
    self
  end

  def close
    PicorubyPolyfillArgf.next_argv(@state)
    PicorubyPolyfillArgf.close(@state)
    @state.next_p = 1 if @state.next_p != -1
    @state.lineno = 0
    self
  end

  def closed?
    PicorubyPolyfillArgf.next_argv(@state)
    @state.file ? @state.file.closed? : true
  end

  def rewind
    result = PicorubyPolyfillArgf.stream(@state, "no stream to rewind").rewind
    @state.lineno -= @state.file_lineno
    @state.last_lineno = @state.lineno
    @state.file_lineno = 0
    result
  end

  def pos
    PicorubyPolyfillArgf.stream(@state, "no stream to tell").pos
  end

  alias tell pos

  def pos=(position)
    PicorubyPolyfillArgf.stream(@state, "no stream to set position").pos = position
  end

  def seek(*args)
    PicorubyPolyfillArgf.stream(@state, "no stream to seek").seek(*args)
  end

  def to_io
    PicorubyPolyfillArgf.next_argv(@state)
    @state.file
  end

  def to_i
    raise ArgumentError, "no stream" unless PicorubyPolyfillArgf.next_argv(@state)
    @state.file.fileno
  end

  alias fileno to_i

  def to_write_io
    PicorubyPolyfillArgf.write_io(@state)
  end

  def write(*args)
    PicorubyPolyfillArgf.write_io(@state).write(*args)
  end

  def print(*args)
    PicorubyPolyfillArgf.write_io(@state).print(*args)
  end

  def printf(*args)
    PicorubyPolyfillArgf.write_io(@state).printf(*args)
  end

  def putc(character)
    PicorubyPolyfillArgf.write_io(@state).putc(character)
  end

  def puts(*args)
    PicorubyPolyfillArgf.write_io(@state).puts(*args)
  end

  def binmode
    @state.binmode = true
    PicorubyPolyfillArgf.next_argv(@state)
    @state.file.binmode if @state.file && @state.file.respond_to?(:binmode)
    self
  end

  def binmode?
    @state.binmode
  end

  def external_encoding
    return Encoding.default_external unless PicorubyPolyfillArgf.next_argv(@state)
    @state.external || Encoding.default_external
  end

  def internal_encoding
    return Encoding.default_internal unless PicorubyPolyfillArgf.next_argv(@state)
    @state.internal
  end

  def set_encoding(external, internal = nil)
    raise ArgumentError, "no stream to set encoding" unless PicorubyPolyfillArgf.next_argv(@state)
    name = external.to_s
    if internal.nil? && name.include?(":")
      external, internal = name.split(":", 2)
    end
    @state.external = Encoding.find(external)
    @state.internal = internal.nil? ? nil : Encoding.find(internal)
    self
  end

  def inplace_mode
    nil
  end

  def to_s
    "ARGF"
  end

  alias inspect to_s
end

def argf_class.name
  "ARGF.class"
end

def argf_class.to_s
  "ARGF.class"
end

def argf_class.inspect
  "ARGF.class"
end

ARGF = argf_class.new
$< = ARGF
$FILENAME = "-"

module Kernel
  def gets(*args, chomp: false)
    ARGF.gets(*args, chomp: chomp)
  end

  def readline(*args, chomp: false)
    $_ = ARGF.readline(*args, chomp: chomp)
  end

  def readlines(*args, chomp: false)
    ARGF.readlines(*args, chomp: chomp)
  end

  module_function :gets, :readline, :readlines
end
