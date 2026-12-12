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

  def self.nonblock?(io)
    value = io.instance_variable_get(:@__coio_nonblock)
    return value unless value.nil?
    value = begin
      PosixNative.fcntl(io.fileno, PosixNative::F_GETFL, 0) & PosixNative::OPEN_FLAGS[:NONBLOCK][0] != 0
    rescue IOError
      return false
    end
    io.instance_variable_set(:@__coio_nonblock, value)
  end

  def self.set_nonblock(io, value)
    flag = PosixNative::OPEN_FLAGS[:NONBLOCK][0]
    flags = PosixNative.fcntl(io.fileno, PosixNative::F_GETFL, 0)
    wanted = value ? flags | flag : flags & ~flag
    PosixNative.fcntl(io.fileno, PosixNative::F_SETFL, wanted) if wanted != flags
    io.instance_variable_set(:@__coio_nonblock, value ? true : false)
    value
  end

  def self.active?(io)
    (Thread.__multi? || nonblock?(io)) && !plain?(io)
  end

  def self.wait_readable(io)
    io.__ungetbyte_native(nil)
    return if PosixNative.read_pending(io) > 0
    return if IO.select([io], nil, nil, 0)
    return IO.select([io]) unless Thread.__multi?
    Task.pass
    sleep 0.001 until IO.select([io], nil, nil, 0)
  end

  def self.wait_writable(io)
    return if IO.select(nil, [io], nil, 0)
    return IO.select(nil, [io]) unless Thread.__multi?
    Task.pass
    sleep 0.001 until IO.select(nil, [io], nil, 0)
  end

  def self.chunk(io, max)
    wait_readable(io)
    pending = PosixNative.read_pending(io)
    if pending > 0
      io.__coio_read([max, pending].min)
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
    return write(text) unless PicorubyPolyfillCoio.nonblock?(self)
    PicorubyPolyfillCoio.wait_writable(self)
    __coio_syswrite(text)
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
    alias __coio_pipe pipe

    def pipe(*args, **opts)
      pair = __coio_pipe(*args, **opts)
      pair.each { |io| PicorubyPolyfillCoio.set_nonblock(io, true) }
      return pair unless block_given?
      begin
        yield pair
      ensure
        pair.each { |io| io.close unless io.closed? }
      end
    end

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

module PicorubyPolyfillCoio
  def self.wait_for(io, writable)
    return if io.instance_variable_get(:@__coio_nowait) || !active?(io)
    writable ? wait_writable(io) : wait_readable(io)
  end
end

class BasicSocket
  alias __coio_socket_initialize initialize
  alias __coio_setnonblock _setnonblock
  alias __coio_recv recv
  alias __coio_recvfrom _recvfrom
  alias __coio_send send

  def initialize(*args)
    __coio_socket_initialize(*args)
    PicorubyPolyfillCoio.set_nonblock(self, true) unless @__coio_connecting
  end

  def _setnonblock(value)
    @__coio_nowait = value ? true : nil
    __coio_setnonblock(value ? true : PicorubyPolyfillCoio.nonblock?(self))
  end

  def recv(*args)
    PicorubyPolyfillCoio.wait_for(self, false)
    __coio_recv(*args)
  end

  def _recvfrom(*args)
    PicorubyPolyfillCoio.wait_for(self, false)
    __coio_recvfrom(*args)
  end

  def send(*args)
    PicorubyPolyfillCoio.wait_for(self, true)
    __coio_send(*args)
  end

  class << self
    alias __coio_for_fd for_fd

    def for_fd(*args)
      socket = __coio_for_fd(*args)
      PicorubyPolyfillCoio.set_nonblock(socket, true)
      socket
    end
  end
end

[TCPServer, UNIXServer, Socket].each do |klass|
  klass.class_eval do
    alias_method :__coio_sysaccept, :sysaccept

    def sysaccept
      PicorubyPolyfillCoio.wait_for(self, false)
      __coio_sysaccept
    end
  end
end

class Socket
  alias __coio_connect connect

  def connect(sockaddr)
    __coio_connect(sockaddr)
  rescue Errno::EINPROGRESS, Errno::EAGAIN
    raise if @__coio_nowait
    PicorubyPolyfillCoio.wait_writable(self)
    begin
      __coio_connect(sockaddr)
    rescue Errno::EISCONN
      0
    end
  end
end

class UNIXSocket
  alias __coio_unix_initialize initialize

  def initialize(path, &block)
    return __coio_unix_initialize(path, &block) if UNIXServer === self
    @__coio_connecting = true
    __coio_unix_initialize(path)
    @__coio_connecting = nil
    PicorubyPolyfillCoio.set_nonblock(self, true)
    return unless block
    begin
      yield self
    ensure
      close unless closed?
    end
  end
end
