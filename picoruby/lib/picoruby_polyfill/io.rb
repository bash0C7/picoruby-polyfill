module PicorubyPolyfillLines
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

  def self.arguments(args)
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
    [separator, limit]
  end

  def self.getline(io, args, chomp)
    separator, limit = arguments(args)
    fetch(io, separator, limit, chomp)
  end

  def self.fetch(io, separator, limit, chomp)
    @counted = true
    return "" if limit == 0
    paragraph = separator == ""
    line = limit.nil? && !paragraph ? whole_line(io, separator) : limited_line(io, separator, limit, paragraph)
    chomp ? chomped(line, separator, paragraph) : line
  end

  def self.counted?
    @counted
  end

  def self.native_gets(io, *args)
    io.respond_to?(:__gets_native) ? io.__gets_native(*args) : io.gets(*args)
  end

  def self.whole_line(io, separator)
    return native_gets(io) if separator == "\n"
    native_gets(io, separator)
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
    @counted = false if limit && size >= limit && !(separator && line.end_with?(separator))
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

  def self.read(io, args, chomp)
    separator, limit = arguments(args)
    line = fetch(io, separator, limit, chomp)
    unless line.nil? || limit == 0 || !counted?
      number = (io.instance_variable_get(:@__lineno) || 0) + 1
      io.instance_variable_set(:@__lineno, number)
      $. = number
    end
    line
  end

  def self.check_limit(args, name)
    separator, limit = arguments(args)
    raise ArgumentError, "invalid limit: 0 for #{name}" if limit == 0
  end

  def self.access(mode)
    return [true, false] if mode.nil?
    if Integer === mode
      return [(mode & 3) != 1, (mode & 3) != 0]
    end
    text = mode.to_s
    text = text[0, text.index(":") || text.size]
    plus = text.include?("+")
    [plus || text.start_with?("r"), plus || text.start_with?("w") || text.start_with?("a")]
  end

  def self.encoding_of(value)
    return nil if value.nil?
    name = value.to_s.sub(/\ABOM\|/i, "")
    Encoding.find(name)
  rescue ArgumentError
    warn("Unsupported encoding #{name} ignored", uplevel: 2)
    nil
  end

  def self.parse_mode(io, mode, options)
    readable, writable = access(mode)
    external = nil
    internal = nil
    if String === mode && mode.include?(":")
      parts = mode.split(":")
      external = encoding_of(parts[1]) unless parts[1].nil? || parts[1].empty? || parts[1] == "-"
      internal = encoding_of(parts[2]) unless parts[2].nil? || parts[2].empty? || parts[2] == "-"
    end
    if Hash === options
      encoding = options[:encoding]
      if encoding
        names = encoding.to_s.split(":")
        external = encoding_of(names[0])
        internal = encoding_of(names[1]) if names[1]
      end
      external = encoding_of(options[:external_encoding]) if options[:external_encoding]
      internal = encoding_of(options[:internal_encoding]) if options[:internal_encoding]
    end
    internal = nil if internal && internal == external
    io.instance_variable_set(:@__readable, readable)
    io.instance_variable_set(:@__writable, writable)
    io.instance_variable_set(:@__external, external)
    io.instance_variable_set(:@__internal, internal)
  end

  def self.copy_source(source, offset)
    return [source, false] if source.respond_to?(:read) || source.respond_to?(:readpartial)
    path = source.respond_to?(:to_path) ? source.to_path : PicorubyPolyfillLines.string(source)
    file = File.open(path, "rb")
    file.seek(offset) if offset
    [file, true]
  end

  def self.string(value)
    return value if String === value
    raise TypeError, "no implicit conversion of #{value.nil? ? "nil" : value.class} into String" unless value.respond_to?(:to_str)
    value.to_str
  end
end

class IO
  alias __gets_native gets
  alias __initialize_native initialize
  alias __rewind_native rewind
  alias __getc_native getc
  alias __getbyte_native getbyte
  alias __readchar_native readchar
  alias __readbyte_native readbyte
  alias __read_native read
  alias __eof_native eof?
  alias __ungetc_native ungetc
  alias __ungetbyte_native ungetbyte

  def getc
    @__buffered = true
    __getc_native
  end

  def getbyte
    @__buffered = true
    __getbyte_native
  end

  def readchar
    @__buffered = true
    __readchar_native
  end

  def readbyte
    @__buffered = true
    __readbyte_native
  end

  def read(*args)
    @__buffered = true
    __read_native(*args)
  end

  def eof?
    @__buffered = true
    __eof_native
  end

  alias eof eof?

  def ungetc(character)
    @__buffered = true
    __ungetc_native(character)
  end

  def ungetbyte(byte)
    @__buffered = true
    __ungetbyte_native(byte)
  end

  def initialize(fd, *rest, **options)
    __initialize_native(fd, *rest, **options)
    mode = rest[0]
    mode = options[:mode] if mode.nil? && options[:mode]
    extra = Hash === rest[1] ? options.merge(rest[1]) : options
    PicorubyPolyfillLines.parse_mode(self, mode, extra)
  rescue Errno::EBADF
    error = Errno::EBADF.new
    error.set_backtrace(caller)
    raise error
  end

  def gets(*args, chomp: false)
    @__buffered = true
    $_ = PicorubyPolyfillLines.read(self, args, chomp)
  end

  def readline(*args, chomp: false)
    line = gets(*args, chomp: chomp)
    raise EOFError, "end of file reached" if line.nil?
    line
  end

  def readlines(*args, chomp: false)
    PicorubyPolyfillLines.check_limit(args, "readlines")
    @__buffered = true
    lines = []
    while (line = PicorubyPolyfillLines.read(self, args, chomp))
      lines << line
    end
    lines
  end

  def each_line(*args, chomp: false)
    return enum_for(:each_line, *args, chomp: chomp) unless block_given?
    PicorubyPolyfillLines.check_limit(args, "each_line")
    @__buffered = true
    while (line = PicorubyPolyfillLines.read(self, args, chomp))
      yield line
    end
    self
  end

  alias each each_line

  def each_codepoint
    return enum_for(:each_codepoint) unless block_given?
    each_char { |char| yield char.ord }
    self
  end

  def lineno
    raise IOError, "closed stream" if closed?
    @__lineno || 0
  end

  def lineno=(number)
    raise IOError, "closed stream" if closed?
    @__lineno = PicorubyPolyfillLines.integer(number)
  end

  def rewind
    result = __rewind_native
    @__lineno = 0
    result
  end

  def readpartial(length, buffer = nil)
    length = PicorubyPolyfillLines.integer(length)
    raise ArgumentError, "negative length #{length} given" if length < 0
    unless buffer.nil?
      buffer = PicorubyPolyfillLines.string(buffer)
      buffer.replace("")
    end
    return buffer || "" if length == 0
    data = if respond_to?(:path) && path && File.file?(path)
      read(length)
    elsif @__buffered
      first = getbyte
      first.nil? ? nil : first.chr
    else
      begin
        sysread(length)
      rescue EOFError
        nil
      end
    end
    raise EOFError, "end of file reached" if data.nil?
    buffer ? buffer.replace(data) : data
  end

  def external_encoding
    return @__external if @__external
    return Encoding::BINARY if binmode?
    return nil if __writable?
    Encoding.default_external
  end

  def internal_encoding
    return @__internal if @__internal
    return nil if binmode? || __writable?
    Encoding.default_internal
  end

  private def __writable?
    writable = @__writable
    writable.nil? ? fileno != 0 : writable
  end

  def set_encoding(*args, **options)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)" if args.empty? || args.size > 2
    external, internal = args
    if internal.nil? && external.respond_to?(:to_str) && external.to_str.include?(":")
      external, internal = external.to_str.split(":", 2)
    end
    external = nil if external == "-" || external == ""
    internal = nil if internal == "-" || internal == ""
    @__external = PicorubyPolyfillLines.encoding_of(external)
    @__internal = PicorubyPolyfillLines.encoding_of(internal)
    @__internal = nil if @__internal && @__internal == @__external
    self
  end

  def to_io
    self
  end

  def stat
    raise IOError, "closed stream" if closed?
    directory = File.exist?("/dev/fd") ? "/dev/fd" : "/proc/self/fd"
    File.stat("#{directory}/#{fileno}")
  end

  def self.foreach(path, *args, chomp: false, **options, &block)
    return enum_for(:foreach, path, *args, chomp: chomp, **options) unless block
    PicorubyPolyfillLines.check_limit(args, "foreach")
    File.open(path, **options) do |file|
      file.each_line(*args, chomp: chomp, &block)
    end
    nil
  end

  def self.readlines(path, *args, chomp: false, **options)
    PicorubyPolyfillLines.check_limit(args, "readlines")
    File.open(path, **options) { |file| file.readlines(*args, chomp: chomp) }
  end

  def self.copy_stream(source, destination, length = nil, offset = nil)
    input, close_input = PicorubyPolyfillLines.copy_source(source, offset)
    output = destination
    close_output = false
    unless destination.respond_to?(:write)
      path = destination.respond_to?(:to_path) ? destination.to_path : PicorubyPolyfillLines.string(destination)
      output = File.open(path, "wb")
      close_output = true
    end
    total = 0
    remaining = length
    position = offset
    begin
      while remaining.nil? || remaining > 0
        want = remaining.nil? ? 16384 : (remaining < 16384 ? remaining : 16384)
        data = if !close_input && position
          input.respond_to?(:pread) ? input.pread(want, position) : input.read(want)
        else
          input.read(want)
        end
        break if data.nil? || data.empty?
        output.write(data)
        total += data.bytesize
        remaining -= data.bytesize if remaining
        position += data.bytesize if position && !close_input
      end
    rescue EOFError
    ensure
      input.close if close_input
      output.close if close_output
    end
    total
  end
end

class File
  class << self
    remove_method :foreach
  end
end
