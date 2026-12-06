class StringIO
  include Enumerable

  class State
    attr_accessor :string, :pos, :lineno, :readable, :writable, :append, :enc
  end

  def self.open(*args, **opts)
    io = new(*args, **opts)
    return io unless block_given?
    begin
      yield io
    ensure
      io.__finalize
    end
  end

  def initialize(*args, **opts)
    __setup(args, opts)
  end

  def reopen(*args, **opts)
    if args.size == 1 && opts.empty? && StringIO === args[0]
      @st = args[0].__state
    else
      __setup(args, opts)
    end
    self
  end

  def __state
    @st
  end

  def __finalize
    @st.string = nil
    @st.readable = false
    @st.writable = false
    nil
  end

  def string
    @st.string
  end

  def string=(str)
    str = __to_string(str)
    st = @st
    st.pos = 0
    st.lineno = 0
    st.string = str
    if st.readable || st.writable
      st.readable = true
      st.writable = !str.frozen?
    end
    str
  end

  def close
    @st.readable = false
    @st.writable = false
    nil
  end

  def close_read
    raise IOError, "closing non-duplex IO for reading" unless @st.readable
    @st.readable = false
    nil
  end

  def close_write
    raise IOError, "closing non-duplex IO for writing" unless @st.writable
    @st.writable = false
    nil
  end

  def closed?
    !(@st.readable || @st.writable)
  end

  def closed_read?
    !@st.readable
  end

  def closed_write?
    !@st.writable
  end

  def pos
    @st.pos
  end
  alias tell pos

  def pos=(n)
    raise Errno::EINVAL if n < 0
    @st.pos = n
  end

  def seek(offset, whence = 0)
    raise IOError, "closed stream" if closed?
    raise TypeError, "no implicit conversion of #{whence.class} into Integer" unless Integer === whence
    case whence
    when 0
      base = 0
    when 1
      base = @st.pos
    when 2
      base = @st.string.bytesize
    else
      raise Errno::EINVAL, "invalid whence"
    end
    target = base + offset
    raise Errno::EINVAL if target < 0
    @st.pos = target
    0
  end

  def rewind
    @st.pos = 0
    @st.lineno = 0
    0
  end

  def lineno
    @st.lineno
  end

  def lineno=(n)
    @st.lineno = n
  end

  def size
    @st.string.bytesize
  end
  alias length size

  def eof?
    __readable!
    @st.pos >= @st.string.bytesize
  end
  alias eof eof?

  def sync
    true
  end

  def sync=(value)
    value
  end

  def fsync
    0
  end

  def flush
    self
  end

  def fileno
    nil
  end

  def isatty
    false
  end
  alias tty? isatty

  def pid
    nil
  end

  def fcntl(*)
    raise NotImplementedError, "fcntl() function is unimplemented on this machine"
  end

  def binmode
    st = @st
    st.enc = "ASCII-8BIT"
    st.string.force_encoding("ASCII-8BIT") if st.writable && !st.string.frozen?
    self
  end

  def external_encoding
    @st.enc || @st.string.encoding
  end

  def internal_encoding
    nil
  end

  def set_encoding(ext, _int = nil, **_opts)
    st = @st
    name = ext.nil? ? "UTF-8" : __enc_name(ext)
    st.enc = name
    st.string.force_encoding(name) if st.writable && !st.string.frozen?
    self
  end

  def set_encoding_by_bom
    st = @st
    str = st.string
    head = str.byteslice(0, 4).b
    if head.start_with?("\xEF\xBB\xBF".b)
      st.enc = "UTF-8"
      st.pos = 3
      return "UTF-8"
    end
    if head.start_with?("\xFE\xFF".b) || head.start_with?("\xFF\xFE".b) || head.start_with?("\x00\x00\xFE\xFF".b)
      raise NotImplementedError, "UTF-16 and UTF-32 are not available"
    end
    nil
  end

  def read(len = nil, outbuf = nil)
    __readable!
    st = @st
    size = st.string.bytesize
    pos = st.pos
    if len.nil?
      if pos >= size
        result = __enc_string(st, "")
      else
        result = __sub(st, pos, size - pos)
        st.pos = size
      end
    else
      raise ArgumentError, "negative length #{len} given" if len < 0
      if len > 0 && pos >= size
        outbuf.clear if outbuf
        return nil
      end
      n = pos >= size ? 0 : (len < size - pos ? len : size - pos)
      result = n == 0 ? (+"").force_encoding("ASCII-8BIT") : st.string.byteslice(pos, n).force_encoding("ASCII-8BIT")
      st.pos = pos + n if n > 0
    end
    return result unless outbuf
    outbuf.replace(result)
    outbuf
  end

  def pread(maxlen, offset, outbuf = nil)
    __readable!
    str = @st.string
    raise ArgumentError, "negative string size (or size too big): #{maxlen}" if maxlen < 0
    raise Errno::EINVAL, "pread: Invalid offset argument: #{offset}" if offset < 0
    if maxlen == 0
      result = (+"").force_encoding("ASCII-8BIT")
    else
      raise EOFError, "end of file reached" if offset >= str.bytesize
      result = str.byteslice(offset, maxlen).force_encoding("ASCII-8BIT")
    end
    return result unless outbuf
    outbuf.replace(result)
    outbuf
  end

  def sysread(len = nil, outbuf = nil)
    result = read(len, outbuf)
    raise EOFError, "end of file reached" if result.nil?
    result
  end
  alias readpartial sysread

  def read_nonblock(len, outbuf = nil, exception: true)
    result = read(len, outbuf)
    if result.nil?
      return nil unless exception
      raise EOFError, "end of file reached"
    end
    result
  end

  def getc
    __readable!
    st = @st
    return nil if st.pos >= st.string.bytesize
    n = __char_len(st, st.pos)
    result = __sub(st, st.pos, n)
    st.pos += n
    result
  end

  def getbyte
    __readable!
    st = @st
    return nil if st.pos >= st.string.bytesize
    b = st.string.getbyte(st.pos)
    st.pos += 1
    b
  end

  def readchar
    getc || raise(EOFError, "end of file reached")
  end

  def readbyte
    getbyte || raise(EOFError, "end of file reached")
  end

  def ungetc(c)
    __readable!
    return nil if c.nil?
    if Integer === c
      bytes = (@st.enc || @st.string.encoding).to_s == "UTF-8" ? c.chr("UTF-8") : c.chr
    else
      bytes = __to_string(c)
    end
    __unget_bytes(bytes)
  end

  def ungetbyte(b)
    __readable!
    return nil if b.nil?
    if Integer === b
      bytes = (b & 0xff).chr
    else
      bytes = __to_string(b)
    end
    __unget_bytes(bytes)
  end

  def gets(*args, chomp: false)
    __readable!
    sep, limit = __line_args(args)
    __getline(sep, limit, chomp)
  end

  def readline(*args, chomp: false)
    gets(*args, chomp: chomp) || raise(EOFError, "end of file reached")
  end

  def readlines(*args, chomp: false)
    __readable!
    sep, limit = __line_args(args)
    raise ArgumentError, "invalid limit: 0 for readlines" if limit == 0
    lines = []
    while (line = __getline(sep, limit, chomp))
      lines << line
    end
    lines
  end

  def each_line(*args, chomp: false)
    return to_enum(:each_line, *args, chomp: chomp) unless block_given?
    __readable!
    sep, limit = __line_args(args)
    raise ArgumentError, "invalid limit: 0 for each_line" if limit == 0
    while (line = __getline(sep, limit, chomp))
      yield line
    end
    self
  end

  def each(*args, **opts, &block)
    each_line(*args, **opts, &block)
  end

  def each_byte
    return to_enum(:each_byte) unless block_given?
    __readable!
    while (b = getbyte)
      yield b
    end
    self
  end

  def each_char
    return to_enum(:each_char) unless block_given?
    __readable!
    while (c = getc)
      yield c
    end
    self
  end

  def each_codepoint
    return to_enum(:each_codepoint) unless block_given?
    __readable!
    utf8 = __utf8?(@st)
    while (c = getc)
      yield(utf8 ? c.ord : c.getbyte(0))
    end
    self
  end

  def write(*objs)
    total = 0
    objs.each { |obj| total += __write_one(obj) }
    total
  end
  alias syswrite write

  def write_nonblock(obj, _opts = nil, exception: true)
    __write_one(obj)
  end

  def <<(obj)
    write(obj)
    self
  end

  def print(*args)
    args = [$_] if args.empty?
    args.each { |a| write(a.to_s) }
    nil
  end

  def puts(*args)
    if args.empty?
      write("\n")
    else
      args.each { |a| __puts_one(a) }
    end
    nil
  end

  def printf(*args)
    raise ArgumentError, "too few arguments" if args.empty?
    write(format(*args))
    nil
  end

  def putc(ch)
    __writable!
    if String === ch
      write(ch[0])
    else
      write((ch & 0xff).chr)
    end
    ch
  end

  def truncate(len)
    __writable!
    raise Errno::EINVAL, "negative length" if len < 0
    str = @st.string
    size = str.bytesize
    if len < size
      str.bytesplice(len, size - len, "")
    elsif len > size
      str.append_as_bytes("\0" * (len - size))
    end
    0
  end

  private

  def __setup(args, opts)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..2)" if args.size > 2
    string = args.empty? ? +"" : __to_string(args[0])
    mode = args.size > 1 ? args[1] : opts[:mode]
    readable = writable = append = trunc = false
    enc = nil
    if mode.nil?
      readable = true
      writable = !string.frozen?
    elsif Integer === mode
      access = mode & 3
      readable = access != File::WRONLY
      writable = access != File::RDONLY
      append = (mode & File::APPEND) != 0
      trunc = (mode & File::TRUNC) != 0
    else
      mode = mode.to_s
      main, encname = mode.split(":", 2)
      plus = main.include?("+")
      case main[0]
      when "r"
        readable = true
        writable = plus
      when "w"
        writable = true
        readable = plus
        trunc = true
      when "a"
        writable = true
        readable = plus
        append = true
      else
        raise ArgumentError, "invalid access mode #{mode}"
      end
      enc = "ASCII-8BIT" if main.include?("b")
      enc = __enc_name(encname.split(":")[0]) if encname && !encname.empty?
    end
    enc = "ASCII-8BIT" if opts[:binmode]
    enc = __enc_name(opts[:external_encoding]) if opts[:external_encoding]
    enc = __enc_name(opts[:encoding].to_s.split(":")[0]) if opts[:encoding]
    raise Errno::EACCES, "Permission denied" if writable && string.frozen?
    string.clear if trunc
    st = State.new
    st.string = string
    st.pos = 0
    st.lineno = 0
    st.readable = readable
    st.writable = writable
    st.append = append
    st.enc = enc
    @st = st
  end

  def __to_string(obj)
    return obj if String === obj
    return obj.to_str if obj.respond_to?(:to_str)
    raise TypeError, "no implicit conversion of #{obj.class} into String"
  end

  def __enc_name(enc)
    name = enc.to_s.upcase
    name == "BINARY" ? "ASCII-8BIT" : name
  end

  def __readable!
    raise IOError, "not opened for reading" unless @st.readable
  end

  def __writable!
    raise IOError, "not opened for writing" unless @st.writable
  end

  def __utf8?(st)
    (st.enc || st.string.encoding).to_s == "UTF-8"
  end

  def __enc_string(st, str)
    str = str.dup
    str.force_encoding(st.enc) if st.enc
    str
  end

  def __sub(st, pos, n)
    s = st.string.byteslice(pos, n)
    s.force_encoding(st.enc) if st.enc
    s
  end

  def __char_len(st, pos)
    return 1 unless __utf8?(st)
    str = st.string
    b = str.getbyte(pos)
    n = if b < 0x80
      1
    elsif b < 0xC2
      1
    elsif b < 0xE0
      2
    elsif b < 0xF0
      3
    elsif b < 0xF5
      4
    else
      1
    end
    return 1 if pos + n > str.bytesize
    i = 1
    while i < n
      return 1 unless (str.getbyte(pos + i) & 0xC0) == 0x80
      i += 1
    end
    n
  end

  def __unget_bytes(bytes)
    return nil if bytes.empty?
    st = @st
    raise IOError, "not modifiable string" if st.string.frozen?
    str = st.string
    cl = bytes.bytesize
    pos = st.pos
    size = str.bytesize
    if cl > pos
      rest = pos > size ? 0 : size - pos
      str.bytesplice(0, size - rest, bytes)
      st.pos = 0
    else
      str.append_as_bytes("\0" * (pos - size)) if pos > size
      pos -= cl
      str.bytesplice(pos, cl, bytes)
      st.pos = pos
    end
    nil
  end

  def __line_args(args)
    sep = "\n"
    limit = nil
    case args.size
    when 0
    when 1
      a = args[0]
      if a.nil?
        sep = nil
      elsif Integer === a
        limit = a
      else
        sep = __to_string(a)
      end
    when 2
      sep = args[0].nil? ? nil : __to_string(args[0])
      limit = args[1]
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..2)"
    end
    [sep, limit]
  end

  def __byte_index(str, sep, from)
    str.byteindex(sep, from)
  rescue IndexError
    str.b.byteindex(sep.b, from)
  end

  def __getline(sep, limit, chomp)
    st = @st
    str = st.string
    size = str.bytesize
    pos = st.pos
    return nil if pos >= size
    return __enc_string(st, "") if limit == 0
    e = size
    if limit && limit > 0 && limit < size - pos
      e = pos + limit
      if __utf8?(st)
        e += 1 while e < size && (str.getbyte(e) & 0xC0) == 0x80
      end
    end
    line_end = nil
    if sep.nil?
      line_end = e
    elsif sep.empty?
      s = pos
      s += 1 while s < e && str.getbyte(s) == 10
      return nil if s >= e
      pos = s
      para_end = nil
      q = s
      while q < e
        if str.getbyte(q) == 10
          q += 1
          if (q < e && str.getbyte(q) == 10) || (q + 1 < e && str.getbyte(q) == 13 && str.getbyte(q + 1) == 10)
            para_end = q - ((q >= 2 && str.getbyte(q - 2) == 13) ? 2 : 1)
            while (q < e && str.getbyte(q) == 10) || (q + 1 < e && str.getbyte(q) == 13 && str.getbyte(q + 1) == 10)
              q += str.getbyte(q) == 13 ? 2 : 1
            end
            e = q
            break
          end
        else
          q += 1
        end
      end
      line_end = chomp && para_end ? para_end : e
    else
      idx = __byte_index(str, sep, pos)
      if idx && idx + sep.bytesize <= e
        e = idx + sep.bytesize
        line_end = e
        if chomp
          line_end = idx
          line_end -= 1 if sep == "\n" && line_end > pos && str.getbyte(line_end - 1) == 13
        end
      else
        line_end = e
      end
    end
    st.pos = e
    st.lineno += 1
    __sub(st, pos, line_end - pos)
  end

  def __write_one(obj)
    __writable!
    st = @st
    data = String === obj ? obj : obj.to_s
    n = data.bytesize
    return 0 if n == 0
    raise IOError, "not modifiable string" if st.string.frozen?
    str = st.string
    size = str.bytesize
    st.pos = size if st.append
    pos = st.pos
    if pos > size
      str.append_as_bytes("\0" * (pos - size))
      size = pos
    end
    if pos == size
      str.append_as_bytes(data)
    else
      overlap = n < size - pos ? n : size - pos
      str.bytesplice(pos, overlap, data)
    end
    st.pos = pos + n
    n
  end

  def __puts_one(obj)
    if Array === obj
      obj.each { |o| __puts_one(o) }
      return
    end
    s = obj.nil? ? "" : obj.to_s
    s = "#{s}\n" unless s.end_with?("\n")
    write(s)
  end
end
