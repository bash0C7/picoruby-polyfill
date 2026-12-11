module PicorubyPolyfillCoio
  CHUNK = 512
  PIECE = 16384

  def self.plain?(io)
    plain = io.instance_variable_get(:@__coio_plain)
    return plain unless plain.nil?
    plain = begin
      io.stat.file?
    rescue SystemCallError
      false
    end
    io.instance_variable_set(:@__coio_plain, plain)
    plain
  end

  def self.active?(io)
    Thread.__multi? && !plain?(io)
  end

  def self.wait_readable(io)
    io.__ungetbyte_native(nil)
    return if IO.select([io], nil, nil, 0)
    io.instance_variable_set(:@__buffered, false)
    Task.pass
    sleep 0.001 until IO.select([io], nil, nil, 0)
  end

  def self.wait_writable(io)
    return if IO.select(nil, [io], nil, 0)
    Task.pass
    sleep 0.001 until IO.select(nil, [io], nil, 0)
  end

  def self.chunk(io, max)
    wait_readable(io)
    if io.instance_variable_get(:@__buffered)
      byte = io.__coio_getbyte
      byte && byte.chr
    else
      begin
        io.__coio_sysread(max)
      rescue EOFError
        nil
      end
    end
  end

  def self.read(io, length, outbuf)
    data = "".b
    while length.nil? || data.bytesize < length
      piece = chunk(io, length ? [length - data.bytesize, PIECE].min : PIECE)
      break if piece.nil?
      data << piece
    end
    data.force_encoding(io.binmode? ? "BINARY" : "UTF-8") if length.nil?
    data = nil if length && data.empty?
    return data unless outbuf
    outbuf.replace(data || "")
    data && outbuf
  end

  def self.line(io, separator)
    text = io.binmode? ? "".b : ""
    last = separator && separator[-1]
    while (char = io.getc)
      text << char
      break if char == last && text.end_with?(separator)
    end
    text.empty? ? nil : text
  end

  def self.write(io, objects)
    total = 0
    objects.each do |object|
      text = object.to_s
      size = text.bytesize
      offset = 0
      while offset < size
        wait_writable(io)
        offset += io.__coio_syswrite(text.byteslice(offset, CHUNK))
      end
      total += size
    end
    total
  end

  def self.lines(objects, depth = 0)
    return "\n" if objects.empty?
    text = ""
    objects.each do |object|
      if Array === object
        text << (depth >= 16 ? "[...]\n" : lines(object, depth + 1))
      else
        line = object.to_s
        text << line
        text << "\n" unless line.end_with?("\n")
      end
    end
    text
  end
end

class IO
  [:getc, :getbyte, :readchar, :readbyte, :eof?, :eof].each do |name|
    native = :"__coio_#{name}"
    alias_method native, name
    define_method(name) do
      PicorubyPolyfillCoio.wait_readable(self) if PicorubyPolyfillCoio.active?(self)
      __send__(native)
    end
  end

  alias __coio_sysread sysread
  alias __coio_read read
  alias __coio_gets_native __gets_native
  alias __coio_write write
  alias __coio_syswrite syswrite
  alias __coio_puts puts
  alias __coio_print print
  alias __coio_lshift <<
  alias __coio_putc putc

  def sysread(length, *rest)
    PicorubyPolyfillCoio.wait_readable(self) if Integer === length && length > 0 && PicorubyPolyfillCoio.active?(self)
    __coio_sysread(length, *rest)
  end

  def read(*args)
    length, outbuf = args
    plain = args.size > 2 || (!length.nil? && !(Integer === length && length > 0)) || (!outbuf.nil? && !(String === outbuf))
    return __coio_read(*args) if plain || !PicorubyPolyfillCoio.active?(self)
    PicorubyPolyfillCoio.read(self, length, outbuf)
  end

  def __gets_native(*args)
    return __coio_gets_native(*args) unless PicorubyPolyfillCoio.active?(self)
    PicorubyPolyfillCoio.line(self, args.empty? ? "\n" : args[0])
  end

  def write(*args)
    return __coio_write(*args) unless PicorubyPolyfillCoio.active?(self)
    __coio_write
    PicorubyPolyfillCoio.write(self, args)
  end

  def syswrite(text)
    return __coio_syswrite(text) unless PicorubyPolyfillCoio.active?(self)
    write(text)
  end

  def puts(*args)
    return __coio_puts(*args) unless PicorubyPolyfillCoio.active?(self)
    write(PicorubyPolyfillCoio.lines(args))
    nil
  end

  def print(*args)
    return __coio_print(*args) unless PicorubyPolyfillCoio.active?(self)
    write(*args)
    nil
  end

  def <<(object)
    return __coio_lshift(object) unless PicorubyPolyfillCoio.active?(self)
    write(object)
    self
  end

  def putc(object)
    PicorubyPolyfillCoio.wait_writable(self) if PicorubyPolyfillCoio.active?(self)
    __coio_putc(object)
  end

  class << self
    alias __coio_select select

    def select(read, write = nil, error = nil, timeout = nil)
      return __coio_select(read, write, error, timeout) if timeout == 0 || !Thread.__multi?
      started = Task.tick
      limit = timeout && (timeout * 1000).to_i
      until (ready = __coio_select(read, write, error, 0))
        return nil if limit && Task.tick - started >= limit
        sleep 0.001
      end
      ready
    end
  end
end
