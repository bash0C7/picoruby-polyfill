module Zlib
  VERSION = "3.2.3"
  ZLIB_VERSION = "1.2.12"

  BINARY = 0
  ASCII = 1
  TEXT = 1
  UNKNOWN = 2

  NO_COMPRESSION = 0
  BEST_SPEED = 1
  BEST_COMPRESSION = 9
  DEFAULT_COMPRESSION = -1

  FILTERED = 1
  HUFFMAN_ONLY = 2
  RLE = 3
  FIXED = 4
  DEFAULT_STRATEGY = 0

  MAX_WBITS = 15
  DEF_MEM_LEVEL = 8
  MAX_MEM_LEVEL = 9

  NO_FLUSH = 0
  SYNC_FLUSH = 2
  FULL_FLUSH = 3
  FINISH = 4

  OS_MSDOS = 0
  OS_AMIGA = 1
  OS_VMS = 2
  OS_UNIX = 3
  OS_VMCMS = 4
  OS_ATARI = 5
  OS_OS2 = 6
  OS_MACOS = 7
  OS_ZSYSTEM = 8
  OS_CPM = 9
  OS_TOPS20 = 10
  OS_WIN32 = 11
  OS_QDOS = 12
  OS_RISCOS = 13
  OS_UNKNOWN = 255
  OS_CODE = OS_UNIX

  class Error < StandardError; end
  class StreamEnd < Error; end
  class NeedDict < Error; end
  class DataError < Error; end
  class StreamError < Error; end
  class MemError < Error; end
  class BufError < Error; end
  class VersionError < Error; end
  class InProgressError < Error; end

  module Impl
    SLICE = 2048
    TABLE_SHIFT = 12
    TABLE_SIZE = 1 << TABLE_SHIFT
    TABLE_MASK = TABLE_SIZE - 1

    CRC_TABLE = begin
      table = Array.new(256, 0)
      n = 0
      while n < 256
        c = n
        k = 0
        while k < 8
          c = (c & 1) == 1 ? (0xedb88320 ^ (c >> 1)) : (c >> 1)
          k += 1
        end
        table[n] = c
        n += 1
      end
      table
    end

    LEN_BASE = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    LEN_EXTRA = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    DIST_BASE = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    DIST_EXTRA = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    CL_ORDER = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    def self.rev(code, len)
      r = 0
      i = 0
      while i < len
        r = (r << 1) | (code & 1)
        code >>= 1
        i += 1
      end
      r
    end

    def self.canonical_codes(lens)
      n = lens.size
      count = Array.new(16, 0)
      i = 0
      while i < n
        count[lens[i]] += 1
        i += 1
      end
      count[0] = 0
      nextc = Array.new(16, 0)
      code = 0
      l = 1
      while l <= 15
        code = (code + count[l - 1]) << 1
        nextc[l] = code
        l += 1
      end
      codes = Array.new(n, 0)
      i = 0
      while i < n
        l = lens[i]
        if l > 0
          codes[i] = nextc[l]
          nextc[l] += 1
        end
        i += 1
      end
      codes
    end

    FIXED_LIT_LENS = begin
      lens = Array.new(288, 8)
      i = 144
      while i < 256
        lens[i] = 9
        i += 1
      end
      i = 256
      while i < 280
        lens[i] = 7
        i += 1
      end
      lens
    end

    FIXED_LIT_CODE = begin
      codes = canonical_codes(FIXED_LIT_LENS)
      out = Array.new(288, 0)
      i = 0
      while i < 288
        out[i] = rev(codes[i], FIXED_LIT_LENS[i])
        i += 1
      end
      out
    end

    FIXED_DIST_CODE = begin
      out = Array.new(30, 0)
      i = 0
      while i < 30
        out[i] = rev(i, 5)
        i += 1
      end
      out
    end

    LEN_SYM = begin
      table = Array.new(259, 0)
      i = 0
      while i < 29
        top = LEN_BASE[i] + (1 << LEN_EXTRA[i]) - 1
        top = 258 if top > 258
        l = LEN_BASE[i]
        while l <= top
          table[l] = i
          l += 1
        end
        i += 1
      end
      table
    end

    LEN_COST = begin
      table = Array.new(259, 0)
      l = 3
      while l <= 258
        s = LEN_SYM[l]
        table[l] = FIXED_LIT_LENS[257 + s] + LEN_EXTRA[s]
        l += 1
      end
      table
    end

    DIST_LOW = Array.new(256, 0)
    DIST_HIGH = Array.new(256, 0)
    begin
      s = 0
      while s < 30
        d = DIST_BASE[s]
        top = d + (1 << DIST_EXTRA[s])
        while d < top
          if d <= 256
            DIST_LOW[d - 1] = s
            d += 1
          else
            DIST_HIGH[(d - 1) >> 7] = s
            d += 128
          end
        end
        s += 1
      end
    end

    LEVEL_CHAIN = [0, 4, 8, 32, 16, 32, 128, 256, 1024, 1024]
    LEVEL_NICE = [0, 8, 16, 32, 16, 32, 128, 128, 258, 258]

    def self.str(x)
      return x if x.is_a?(String)
      return x.to_str if x.respond_to?(:to_str)
      name = x.nil? ? "nil" : (x == true ? "true" : (x == false ? "false" : x.class.to_s))
      raise TypeError, "no implicit conversion of #{name} into String"
    end

    def self.crc32_range(crc, bytes, from, to)
      t = CRC_TABLE
      c = crc ^ 0xffffffff
      i = from
      while i < to
        c = t[(c ^ bytes[i]) & 255] ^ (c >> 8)
        i += 1
      end
      c ^ 0xffffffff
    end

    def self.adler32_range(adler, bytes, from, to)
      a = adler & 0xffff
      b = (adler >> 16) & 0xffff
      i = from
      while i < to
        lim = i + 5552
        lim = to if lim > to
        while i < lim
          a += bytes[i]
          b += a
          i += 1
        end
        a %= 65521
        b %= 65521
      end
      (b << 16) | a
    end

    def self.crc32_update(crc, bytes)
      crc32_range(crc, bytes, 0, bytes.size)
    end

    def self.adler32_update(adler, bytes)
      adler32_range(adler, bytes, 0, bytes.size)
    end

    def self.crc32_str(crc, str, from = 0, to = str.bytesize)
      i = from
      while i < to
        k = to - i < SLICE ? to - i : SLICE
        crc = crc32_update(crc, str.byteslice(i, k).bytes)
        i += k
      end
      crc
    end

    def self.adler32_str(adler, str, from = 0, to = str.bytesize)
      i = from
      while i < to
        k = to - i < SLICE ? to - i : SLICE
        adler = adler32_update(adler, str.byteslice(i, k).bytes)
        i += k
      end
      adler
    end

    def self.table(size, fill)
      per = size < TABLE_SIZE ? size : TABLE_SIZE
      Array.new(size / per) { Array.new(per, fill) }
    end

    def self.gf2_times(mat, vec)
      sum = 0
      i = 0
      while vec != 0
        sum ^= mat[i] if (vec & 1) == 1
        vec >>= 1
        i += 1
      end
      sum
    end

    def self.gf2_square(square, mat)
      n = 0
      while n < 32
        square[n] = gf2_times(mat, mat[n])
        n += 1
      end
    end

    def self.build_table(lens, n, allow_incomplete, primary_max)
      count = Array.new(16, 0)
      i = 0
      while i < n
        count[lens[i]] += 1
        i += 1
      end
      count[0] = 0
      maxbits = 15
      while maxbits > 0 && count[maxbits] == 0
        maxbits -= 1
      end
      return [[0, 0], 1, count, [], 0] if maxbits == 0
      left = 1
      l = 1
      while l <= 15
        left = (left << 1) - count[l]
        return nil if left < 0
        l += 1
      end
      return nil if left > 0 && !(allow_incomplete && maxbits == 1)
      nextc = Array.new(16, 0)
      offs = Array.new(16, 0)
      code = 0
      l = 1
      while l <= 15
        code = (code + count[l - 1]) << 1
        nextc[l] = code
        offs[l] = offs[l - 1] + count[l - 1] if l > 1
        l += 1
      end
      pbits = maxbits < primary_max ? maxbits : primary_max
      size = 1 << pbits
      tab = Array.new(size, 0)
      syms = Array.new(n, 0)
      i = 0
      while i < n
        l = lens[i]
        if l > 0
          syms[offs[l]] = i
          offs[l] += 1
          c = nextc[l]
          nextc[l] += 1
          if l <= pbits
            e = (i << 4) | l
            step = 1 << l
            k = rev(c, l)
            while k < size
              tab[k] = e
              k += step
            end
          end
        end
        i += 1
      end
      [tab, pbits, count, syms, maxbits]
    end

    def self.long_code(bb, bc, cnt, syms, maxbits)
      code = 0
      first = 0
      index = 0
      len = 1
      while len <= maxbits
        return 0 if len > bc
        code |= (bb >> (len - 1)) & 1
        c = cnt[len]
        return (syms[index + (code - first)] << 4) | len if code - c < first
        index += c
        first += c
        first <<= 1
        code <<= 1
        len += 1
      end
      -1
    end

    def self.fixed_tables
      @fixed ||= begin
        lit = build_table(FIXED_LIT_LENS, 288, false, 9)
        dist = build_table(Array.new(32, 5), 32, false, 5)
        [lit, dist]
      end
    end

    def self.le32(n)
      [n & 255, (n >> 8) & 255, (n >> 16) & 255, (n >> 24) & 255]
    end

    def self.gzip_header(level, mtime, os_code, orig_name, comment)
      flags = 0
      flags |= 8 if orig_name
      flags |= 16 if comment
      xfl = level == BEST_SPEED ? 4 : (level == BEST_COMPRESSION ? 2 : 0)
      head = [0x1f, 0x8b, 8, flags] + le32(mtime) + [xfl, os_code]
      head.concat(orig_name.bytes + [0]) if orig_name
      head.concat(comment.bytes + [0]) if comment
      head
    end

    def self.parse_gzip_header(raw, short_message, head_message)
      n = raw.bytesize
      raise GzipFile::Error.new(head_message, raw) if n < 10
      raise GzipFile::Error.new("not in gzip format", raw) if raw.getbyte(0) != 0x1f || raw.getbyte(1) != 0x8b
      raise GzipFile::Error, "unsupported compression method #{raw.getbyte(2)}" if raw.getbyte(2) != 8
      flags = raw.getbyte(3)
      raise GzipFile::Error, "multi-part gzip file is not supported" if (flags & 0x02) != 0
      raise GzipFile::Error, "encrypted gzip file is not supported" if (flags & 0x20) != 0
      raise GzipFile::Error, "unknown flags 0x%02x" % flags if (flags & 0xc0) != 0
      info = {}
      info[:mtime] = raw.getbyte(4) | (raw.getbyte(5) << 8) | (raw.getbyte(6) << 16) | (raw.getbyte(7) << 24)
      xfl = raw.getbyte(8)
      info[:level] = (xfl & 4) != 0 ? BEST_SPEED : ((xfl & 2) != 0 ? BEST_COMPRESSION : DEFAULT_COMPRESSION)
      info[:os_code] = raw.getbyte(9)
      pos = 10
      if (flags & 4) != 0
        raise GzipFile::Error, short_message if pos + 2 > n
        xlen = raw.getbyte(pos) | (raw.getbyte(pos + 1) << 8)
        pos += 2 + xlen
        raise GzipFile::Error, short_message if pos > n
      end
      if (flags & 8) != 0
        e = pos
        e += 1 while e < n && raw.getbyte(e) != 0
        raise GzipFile::Error, short_message if e >= n
        info[:orig_name] = raw.byteslice(pos, e - pos)
        pos = e + 1
      end
      if (flags & 16) != 0
        e = pos
        e += 1 while e < n && raw.getbyte(e) != 0
        raise GzipFile::Error, short_message if e >= n
        info[:comment] = raw.byteslice(pos, e - pos)
        pos = e + 1
      end
      if (flags & 2) != 0
        pos += 2
        raise GzipFile::Error, short_message if pos > n
      end
      info[:length] = pos
      info
    end

    class BytesIO
      def initialize(str)
        @str = str
      end

      def read(*)
        s = @str
        @str = "".b
        s
      end
    end
  end

  def self.zlib_version
    ZLIB_VERSION
  end

  def self.crc32(str = nil, crc = 0)
    return 0 if str.nil?
    Impl.crc32_str(crc & 0xffffffff, Impl.str(str))
  end

  def self.adler32(str = nil, adler = 1)
    return 1 if str.nil?
    Impl.adler32_str(adler & 0xffffffff, Impl.str(str))
  end

  def self.crc_table
    Impl::CRC_TABLE.dup
  end

  def self.crc32_combine(crc1, crc2, len2)
    return crc1 ^ crc2 if len2 <= 0
    even = Array.new(32, 0)
    odd = Array.new(32, 0)
    odd[0] = 0xedb88320
    row = 1
    n = 1
    while n < 32
      odd[n] = row
      row <<= 1
      n += 1
    end
    Impl.gf2_square(even, odd)
    Impl.gf2_square(odd, even)
    while true
      Impl.gf2_square(even, odd)
      crc1 = Impl.gf2_times(even, crc1) if (len2 & 1) == 1
      len2 >>= 1
      break if len2 == 0
      Impl.gf2_square(odd, even)
      crc1 = Impl.gf2_times(odd, crc1) if (len2 & 1) == 1
      len2 >>= 1
      break if len2 == 0
    end
    crc1 ^ crc2
  end

  def self.adler32_combine(adler1, adler2, len2)
    base = 65521
    rem = len2 % base
    sum1 = adler1 & 0xffff
    sum2 = (rem * sum1) % base
    sum1 += (adler2 & 0xffff) + base - 1
    sum2 += ((adler1 >> 16) & 0xffff) + ((adler2 >> 16) & 0xffff) + base - rem
    sum1 -= base if sum1 >= base
    sum1 -= base if sum1 >= base
    sum2 -= (base << 1) if sum2 >= (base << 1)
    sum2 -= base if sum2 >= base
    sum1 | (sum2 << 16)
  end

  def self.deflate(src, level = DEFAULT_COMPRESSION)
    Deflate.deflate(src, level)
  end

  def self.inflate(src)
    Inflate.inflate(src)
  end

  def self.gzip(src, level: nil, strategy: nil)
    src = Impl.str(src)
    lv = level.nil? ? DEFAULT_COMPRESSION : level
    z = Deflate.new(lv, -MAX_WBITS, DEF_MEM_LEVEL, strategy)
    body = z.deflate(src, FINISH)
    z.close
    out = Impl.gzip_header(lv, Time.now.to_i, OS_CODE, nil, nil).pack("C*")
    out << body
    out << (Impl.le32(crc32(src)) + Impl.le32(src.bytesize & 0xffffffff)).pack("C*")
    out.force_encoding(Encoding::BINARY)
  end

  def self.gunzip(src)
    raw = Impl.str(src)
    info = Impl.parse_gzip_header(raw, "unexpected end of string", "unexpected end of string")
    z = Inflate.new(-MAX_WBITS)
    out = z.inflate(raw.byteslice(info[:length], raw.bytesize - info[:length]))
    raise GzipFile::Error.new("unexpected end of file", raw) unless z.finished?
    rest = z.flush_next_out
    raise GzipFile::Error.new("unexpected end of string", raw) if rest.bytesize < 8
    crc = rest.getbyte(0) | (rest.getbyte(1) << 8) | (rest.getbyte(2) << 16) | (rest.getbyte(3) << 24)
    isize = rest.getbyte(4) | (rest.getbyte(5) << 8) | (rest.getbyte(6) << 16) | (rest.getbyte(7) << 24)
    raise GzipFile::CRCError, "invalid compressed data -- crc error" if crc != crc32(out)
    raise GzipFile::LengthError, "invalid compressed data -- length error" if isize != (out.bytesize & 0xffffffff)
    out.force_encoding(Encoding::BINARY)
  end

  class ZStream
    def ready!
      raise Error, "stream is not ready" if @closed
    end

    def adler
      ready!
      @adler
    end

    def avail_out
      ready!
      @avail_out
    end

    def avail_out=(size)
      ready!
      @avail_out = size
    end

    def data_type
      ready!
      @data_type
    end

    def total_in
      ready!
      @total_in
    end

    def total_out
      ready!
      @detached + @out.bytesize
    end

    def finished?
      ready!
      @finished
    end

    alias_method :stream_end?, :finished?

    def closed?
      @closed
    end

    alias_method :ended?, :closed?

    def close
      ready!
      @closed = true
      nil
    end

    alias_method :end, :close

    def finish
      ready!
      finish_stream
    end

    def flush_next_out
      ready!
      detach
    end

    private

    def detach
      s = @out
      @detached += s.bytesize
      @out = "".b
      s
    end
  end

  class Deflate < ZStream
    CHUNK = 4096

    def self.deflate(src, level = DEFAULT_COMPRESSION)
      src = Impl.str(src)
      z = new(level)
      r = z.deflate(src, FINISH)
      z.close
      r
    end

    def initialize(level = nil, wbits = nil, memlevel = nil, strategy = nil)
      level = DEFAULT_COMPRESSION if level.nil?
      wbits = MAX_WBITS if wbits.nil?
      memlevel = DEF_MEM_LEVEL if memlevel.nil?
      strategy = DEFAULT_STRATEGY if strategy.nil?
      raise StreamError, "stream error" if level < -1 || level > 9 || strategy < 0 || strategy > 4 || memlevel < 1 || memlevel > 9
      if wbits < 0
        @mode = :raw
        wb = -wbits
      elsif wbits > 15
        @mode = :gzip
        wb = wbits - 16
      else
        @mode = :zlib
        wb = wbits
      end
      raise StreamError, "stream error" if wb < 8 || wb > 15 || (wb == 8 && @mode == :raw)
      wb = 9 if wb == 8
      @wbits = wb
      @window = 1 << wb
      @level = level == -1 ? 6 : level
      @strategy = strategy
      @closed = false
      @avail_out = 0
      reset_state
    end

    def reset
      ready!
      reset_state
      nil
    end

    def avail_in
      ready!
      0
    end

    def flush_next_in
      ready!
      "".b
    end

    def close
      ready!
      release
      super
    end

    alias_method :end, :close

    def deflate(src, flush = NO_FLUSH)
      ready!
      flush = FINISH if src.nil?
      src = src.nil? ? "" : Impl.str(src)
      check_flush(flush)
      raise StreamError, "stream error" if @finished && (!src.empty? || (flush != NO_FLUSH && flush != FINISH))
      write_input(src)
      run(flush)
      r = detach
      if block_given?
        yield r unless r.empty?
        return nil
      end
      r
    end

    def <<(src)
      ready!
      src = Impl.str(src)
      raise StreamError, "stream error" if @finished && !src.empty?
      write_input(src)
      run(NO_FLUSH)
      self
    end

    def flush(flush = SYNC_FLUSH)
      ready!
      check_flush(flush)
      raise StreamError, "stream error" if @finished && flush != NO_FLUSH && flush != FINISH
      run(flush) unless flush == NO_FLUSH
      detach
    end

    def params(level, strategy)
      ready!
      raise StreamError, "stream error" if level < -1 || level > 9 || strategy < 0 || strategy > 4
      unless @pending.empty?
        data = @pending
        @pending = "".b
        compress_block(data, false)
      end
      @level = level == -1 ? 6 : level
      @strategy = strategy
      nil
    end

    def set_dictionary(dict)
      ready!
      dict = Impl.str(dict)
      raise StreamError, "stream error" if @mode == :gzip || @header_done
      @dict_id = Impl.adler32_str(1, dict) if @mode == :zlib
      make_tables(0, false)
      keep = dict.bytesize > @win ? @win : dict.bytesize
      i = 0
      while i < keep
        @ring.setbyte(i, dict.getbyte(dict.bytesize - keep + i))
        i += 1
      end
      @apos = keep
      @ins = 0
      @hstart = 0
      dict
    end

    private

    def reset_state
      @pending = "".b
      @ppos = 0
      @ring = nil
      @head = nil
      @prev = nil
      @tokens = []
      @apos = 0
      @ins = 0
      @hstart = 0
      @wa = []
      @bb = 0
      @bc = 0
      @out = "".b
      @detached = 0
      @header_done = false
      @finished = false
      @total_in = 0
      @adler = @mode == :gzip ? 0 : 1
      @data_type = UNKNOWN
      @dict_id = nil
    end

    def finish_stream
      run(FINISH) unless @finished
      detach
    end

    def check_flush(flush)
      raise StreamError, "stream error" if flush < 0 || flush > 5
    end

    def release
      if @ring
        @ring.clear
        @head.each { |b| b.clear }
        @prev.each { |b| b.clear }
      end
      @ring = nil
      @head = nil
      @prev = nil
    end

    def write_input(str)
      return if str.empty?
      @pending << str
      @total_in += str.bytesize
      if @mode == :gzip
        @adler = Impl.crc32_str(@adler, str)
      elsif @mode == :zlib
        @adler = Impl.adler32_str(@adler, str)
      end
    end

    def commit
      return if @wa.empty?
      @out << @wa.pack("C*")
      @wa.clear
    end

    def run(flush)
      start_header unless @header_done
      while @pending.bytesize - @ppos >= CHUNK
        compress_block(@pending.byteslice(@ppos, CHUNK), false)
        @ppos += CHUNK
      end
      if @ppos > 0
        @pending = @pending.byteslice(@ppos, @pending.bytesize - @ppos)
        @ppos = 0
      end
      unless @finished
        if flush == SYNC_FLUSH || flush == FULL_FLUSH || flush == 1 || flush == 5
          unless @pending.empty?
            data = @pending
            @pending = "".b
            compress_block(data, false)
          end
          emit_stored("".b, false)
          @hstart = @apos if flush == FULL_FLUSH
        elsif flush == FINISH
          data = @pending
          @pending = "".b
          compress_block(data, true)
          finish_footer
          @finished = true
          release
        end
      end
      commit
    end

    def start_header
      @header_done = true
      if @mode == :zlib
        cmf = 8 | ((@wbits - 8) << 4)
        lv = @level
        flevel = (@strategy >= HUFFMAN_ONLY || lv < 2) ? 0 : (lv < 6 ? 1 : (lv == 6 ? 2 : 3))
        hdr = (cmf << 8) | (flevel << 6)
        hdr |= 0x20 if @dict_id
        hdr += 31 - (hdr % 31)
        @wa << (hdr >> 8) << (hdr & 255)
        @wa.concat([(@dict_id >> 24) & 255, (@dict_id >> 16) & 255, (@dict_id >> 8) & 255, @dict_id & 255]) if @dict_id
      elsif @mode == :gzip
        xfl = @level == 9 ? 2 : ((@strategy >= HUFFMAN_ONLY || @level < 2) ? 4 : 0)
        @wa.concat([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, xfl, OS_CODE])
      end
    end

    def finish_footer
      if @bc > 0
        @wa << (@bb & 255)
        @bb = 0
        @bc = 0
      end
      if @mode == :zlib
        a = @adler
        @wa.concat([(a >> 24) & 255, (a >> 16) & 255, (a >> 8) & 255, a & 255])
      elsif @mode == :gzip
        @wa.concat(Impl.le32(@adler) + Impl.le32(@total_in & 0xffffffff))
      end
    end

    def make_tables(dlen, final)
      return unless @head.nil?
      hbits = 13
      size = 32768
      if final && @apos == 0
        if dlen <= 2048
          hbits = 10
          size = 2048
        elsif dlen <= 8192
          hbits = 12
          size = 8192
        end
      end
      @head = Impl.table(1 << hbits, -1)
      @hmask = (1 << hbits) - 1
      @prev = Impl.table(size, -1)
      @pmask = size - 1
      @win = @window < size ? @window : size
      @rsize = size == 32768 ? size + CHUNK : size * 2
      @ring = "\0".b * @rsize
    end

    def compress_block(chunk, final)
      n = chunk.bytesize
      if @level == 0
        emit_stored(chunk, final)
        @apos += n
        @hstart = @apos
      else
        make_tables(n, final)
        tokens, cost = lz77(chunk, n)
        detect_data_type(tokens) if @data_type == UNKNOWN
        if cost >= 42 + n * 8
          emit_stored(chunk, final)
        else
          emit_fixed(tokens, final)
        end
      end
      commit
    end

    def detect_data_type(tokens)
      text = false
      i = 0
      n = tokens.size
      while i < n
        t = tokens[i]
        if t < 256
          if t < 32
            if t == 9 || t == 10 || t == 13
              text = true
            elsif t <= 6 || (t >= 14 && t <= 25) || t >= 28
              @data_type = BINARY
              return
            end
          else
            text = true
          end
        end
        i += 1
      end
      @data_type = text ? TEXT : BINARY
    end

    def lz77(chunk, dlen)
      tokens = @tokens
      tokens.clear
      cost = 10
      return [tokens, cost] if dlen == 0
      ring = @ring
      rsize = @rsize
      a = @apos
      n = a + dlen
      i = 0
      while i < dlen
        ring.setbyte((a + i) % rsize, chunk.getbyte(i))
        i += 1
      end
      strategy = @strategy
      win = @win
      hstart = @hstart
      max_chain = Impl::LEVEL_CHAIN[@level]
      nice = Impl::LEVEL_NICE[@level]
      matching = strategy != HUFFMAN_ONLY
      hashing = matching && strategy != RLE
      len_cost = Impl::LEN_COST
      dist_low = Impl::DIST_LOW
      dist_high = Impl::DIST_HIGH
      dist_extra = Impl::DIST_EXTRA
      head = @head
      prev = @prev
      hmask = @hmask
      pmask = @pmask
      tshift = Impl::TABLE_SHIFT
      tmask = Impl::TABLE_MASK
      if hashing
        p = @ins
        p = hstart if p < hstart
        while p < a && p + 2 < n
          h = ((ring.getbyte(p % rsize) << 10) ^ (ring.getbyte((p + 1) % rsize) << 5) ^ ring.getbyte((p + 2) % rsize)) & hmask
          hb = head[h >> tshift]
          hi = h & tmask
          pi = p & pmask
          prev[pi >> tshift][pi & tmask] = hb[hi]
          hb[hi] = p
          p += 1
        end
      end
      pos = a
      while pos < n
        best_len = 0
        best_dist = 0
        if matching && pos + 2 < n
          maxl = n - pos
          maxl = 258 if maxl > 258
          if strategy == RLE
            if pos > hstart && ring.getbyte((pos - 1) % rsize) == ring.getbyte(pos % rsize)
              l = 1
              while l < maxl && ring.getbyte((pos - 1 + l) % rsize) == ring.getbyte((pos + l) % rsize)
                l += 1
              end
              if l >= 3
                best_len = l
                best_dist = 1
              end
            end
          else
            h = ((ring.getbyte(pos % rsize) << 10) ^ (ring.getbyte((pos + 1) % rsize) << 5) ^ ring.getbyte((pos + 2) % rsize)) & hmask
            cand = head[h >> tshift][h & tmask]
            tries = max_chain
            limit = pos - win
            limit = hstart if limit < hstart
            while cand >= limit && tries > 0
              if best_len == 0 || ring.getbyte((cand + best_len) % rsize) == ring.getbyte((pos + best_len) % rsize)
                l = 0
                while l < maxl && ring.getbyte((cand + l) % rsize) == ring.getbyte((pos + l) % rsize)
                  l += 1
                end
                if l > best_len
                  best_len = l
                  best_dist = pos - cand
                  break if l >= nice || l >= maxl
                end
              end
              pi = cand & pmask
              nxt = prev[pi >> tshift][pi & tmask]
              break if nxt >= cand
              cand = nxt
              tries -= 1
            end
            hb = head[h >> tshift]
            hi = h & tmask
            pi = pos & pmask
            prev[pi >> tshift][pi & tmask] = hb[hi]
            hb[hi] = pos
          end
        end
        best_len = 0 if best_len == 3 && best_dist > 4096
        if best_len >= 3
          tokens << ((best_len << 16) | best_dist)
          ds = best_dist <= 256 ? dist_low[best_dist - 1] : dist_high[(best_dist - 1) >> 7]
          cost += len_cost[best_len] + 5 + dist_extra[ds]
          if hashing
            j = pos + 1
            stop = pos + best_len
            while j < stop
              if j + 2 < n
                h = ((ring.getbyte(j % rsize) << 10) ^ (ring.getbyte((j + 1) % rsize) << 5) ^ ring.getbyte((j + 2) % rsize)) & hmask
                hb = head[h >> tshift]
                hi = h & tmask
                pi = j & pmask
                prev[pi >> tshift][pi & tmask] = hb[hi]
                hb[hi] = j
              end
              j += 1
            end
          end
          pos += best_len
        else
          b = ring.getbyte(pos % rsize)
          tokens << b
          cost += b < 144 ? 8 : 9
          pos += 1
        end
      end
      @ins = n > 2 ? n - 2 : 0 if hashing
      @apos = n
      [tokens, cost]
    end

    def emit_fixed(tokens, final)
      bb = @bb
      bc = @bc
      out = @wa
      lit_code = Impl::FIXED_LIT_CODE
      lit_bits = Impl::FIXED_LIT_LENS
      dist_code = Impl::FIXED_DIST_CODE
      len_sym = Impl::LEN_SYM
      len_base = Impl::LEN_BASE
      len_extra = Impl::LEN_EXTRA
      dist_low = Impl::DIST_LOW
      dist_high = Impl::DIST_HIGH
      dist_base = Impl::DIST_BASE
      dist_extra = Impl::DIST_EXTRA
      bb |= (final ? 3 : 2) << bc
      bc += 3
      i = 0
      nt = tokens.size
      while i < nt
        t = tokens[i]
        if t < 256
          bb |= lit_code[t] << bc
          bc += lit_bits[t]
        else
          len = t >> 16
          dist = t & 0xffff
          ls = len_sym[len]
          sym = 257 + ls
          bb |= lit_code[sym] << bc
          bc += lit_bits[sym]
          eb = len_extra[ls]
          if eb > 0
            bb |= (len - len_base[ls]) << bc
            bc += eb
          end
          ds = dist <= 256 ? dist_low[dist - 1] : dist_high[(dist - 1) >> 7]
          bb |= dist_code[ds] << bc
          bc += 5
          deb = dist_extra[ds]
          if deb > 0
            bb |= (dist - dist_base[ds]) << bc
            bc += deb
          end
        end
        while bc >= 8
          out << (bb & 255)
          bb >>= 8
          bc -= 8
        end
        i += 1
      end
      bb |= lit_code[256] << bc
      bc += 7
      while bc >= 8
        out << (bb & 255)
        bb >>= 8
        bc -= 8
      end
      @bb = bb
      @bc = bc
    end

    def emit_stored(chunk, final)
      bb = @bb | ((final ? 1 : 0) << @bc)
      bc = @bc + 3
      while bc >= 8
        @wa << (bb & 255)
        bb >>= 8
        bc -= 8
      end
      @wa << (bb & 255) if bc > 0
      @bb = 0
      @bc = 0
      len = chunk.bytesize
      @wa << (len & 255) << (len >> 8) << ((len ^ 0xffff) & 255) << ((len ^ 0xffff) >> 8)
      i = 0
      while i < len
        @wa << chunk.getbyte(i)
        i += 1
      end
    end
  end

  class Inflate < ZStream
    READ_CHUNK = 4096
    DRAIN = 4096

    def self.inflate(src)
      src = Impl.str(src)
      z = new
      r = z.inflate(src)
      done = z.finished?
      z.close
      raise BufError, "buffer error" unless done
      r
    end

    def initialize(window_bits = MAX_WBITS)
      wb = window_bits.nil? ? MAX_WBITS : window_bits
      if wb < 0
        raise StreamError, "stream error" if wb < -15 || wb > -8
        @mode0 = :raw
        @wbits = -wb
      elsif wb >= 40
        raise StreamError, "stream error" if wb > 47
        @mode0 = :auto
        @wbits = wb - 32
      elsif wb >= 24
        raise StreamError, "stream error" if wb > 31
        @mode0 = :gzip
        @wbits = wb - 16
      else
        raise StreamError, "stream error" if wb != 0 && (wb < 8 || wb > 15)
        @mode0 = :zlib
        @wbits = wb == 0 ? 15 : wb
      end
      @closed = false
      @avail_out = 0
      @dictionaries = {}
      reset_state
    end

    def reset
      ready!
      reset_state
      nil
    end

    def avail_in
      ready!
      unread
    end

    def close
      ready!
      release_window
      @inbuf.clear
      @ip = 0
      super
    end

    alias_method :end, :close

    def flush_next_in
      ready!
      rest = @inbuf[@ip..].pack("C*")
      rest << @instr.byteslice(@spos, @instr.bytesize - @spos)
      @inbuf = []
      @ip = 0
      @instr = "".b
      @spos = 0
      rest
    end

    def inflate(src, buffer: nil)
      ready!
      return finish if src.nil?
      src = Impl.str(src)
      if @finished
        @out << src
        r = "".b
      else
        feed(src)
        process
        r = detach
        passthrough if @finished
      end
      if block_given?
        yield r unless r.empty?
        return nil
      end
      r
    end

    def <<(src)
      ready!
      src = Impl.str(src)
      if @finished
        @out << src
      else
        feed(src)
        process
        passthrough if @finished
      end
      self
    end

    def add_dictionary(dict)
      ready!
      dict = Impl.str(dict)
      @dictionaries[Impl.adler32_str(1, dict)] = dict
      self
    end

    def set_dictionary(dict)
      ready!
      dict = Impl.str(dict)
      if @state == :dict_wait
        raise DataError, "data error" if Impl.adler32_str(1, dict) != @dictid
        load_dictionary(dict)
        @state = :block
      elsif @mode == :raw && (@state == :head || @state == :block) && @o.empty? && @total_in == 0
        load_dictionary(dict)
      else
        raise StreamError, "stream error"
      end
      dict
    end

    def sync(src)
      ready!
      src = Impl.str(src)
      data = @inbuf[@ip..].pack("C*")
      data << @instr.byteslice(@spos, @instr.bytesize - @spos)
      data << src.b
      @fed += src.bytesize
      @instr = "".b
      @spos = 0
      @bb = 0
      @bc = 0
      @inbuf = []
      i = data.index("\x00\x00\xff\xff".b)
      if i
        @instr = data.byteslice(i + 4, data.bytesize - i - 4)
        @state = :block
        @finished = false
      end
      @ip = 0
      @total_in = @fed - unread
      !i.nil?
    end

    def sync_point?
      ready!
      @state == :stored && @bc == 0
    end

    def data_type
      ready!
      @bc + (@last == 1 ? 64 : 0) + (@state == :block ? 128 : 0) + (@state == :codes ? 256 : 0)
    end

    def total_out
      ready!
      @total_out
    end

    private

    def reset_state
      @mode = @mode0
      @instr = "".b
      @spos = 0
      @inbuf = []
      @ip = 0
      @bb = 0
      @bc = 0
      @o = "".b
      @oret = 0
      @csum_pos = 0
      @out = "".b
      @detached = 0
      @state = :head
      @last = 0
      @finished = false
      @fed = 0
      @total_in = 0
      @total_out = 0
      @adler = @mode == :zlib ? 1 : 0
      @data_type = 0
      @stored_left = 0
      @dictid = nil
    end

    def unread
      (@inbuf.size - @ip) + (@instr.bytesize - @spos)
    end

    def release_window
      @o = "".b
      @oret = 0
      @csum_pos = 0
      @lit = nil
      @dist = nil
    end

    def finish_stream
      process unless @finished
      raise BufError, "buffer error" unless @finished
      detach
    end

    def feed(str)
      @instr << str
      @fed += str.bytesize
    end

    def refill_input
      avail = @instr.bytesize - @spos
      return false if avail <= 0
      n = avail < READ_CHUNK ? avail : READ_CHUNK
      chunk = @instr.byteslice(@spos, n).bytes
      @spos += n
      if @ip < @inbuf.size
        @inbuf = @ip == 0 ? @inbuf.concat(chunk) : @inbuf[@ip..].concat(chunk)
      else
        @inbuf.clear
        @inbuf = chunk
      end
      @ip = 0
      true
    end

    def passthrough
      rest = @inbuf[@ip..].pack("C*")
      rest << @instr.byteslice(@spos, @instr.bytesize - @spos)
      @out << rest
      @inbuf = []
      @ip = 0
      @instr = "".b
      @spos = 0
    end

    def load_dictionary(dict)
      dict = dict.byteslice(dict.bytesize - 32768, 32768) if dict.bytesize > 32768
      @o = dict.b
      @oret = @o.bytesize
      @csum_pos = @o.bytesize
    end

    def process
      go = true
      while go
        drain_output if @o.bytesize - @oret >= DRAIN
        case @state
        when :head
          go = parse_head
        when :dict_wait
          raise NeedDict, "need dictionary"
        when :block
          go = parse_block_header
        when :stored
          go = copy_stored
        when :codes
          go = decode_codes
        when :tail
          go = parse_tail
        else
          go = false
        end
        go = refill_input if !go && @state != :done
      end
    ensure
      drain_output
      release_window if @finished
      if @spos > 0
        @instr = @instr.byteslice(@spos, @instr.bytesize - @spos)
        @spos = 0
      end
      @total_in = @fed - unread unless @finished
    end

    def sync_csum
      size = @o.bytesize
      return if @csum_pos >= size
      if @mode == :zlib
        @adler = Impl.adler32_str(@adler, @o, @csum_pos, size)
      elsif @mode == :gzip
        @adler = Impl.crc32_str(@adler, @o, @csum_pos, size)
      end
      @csum_pos = size
    end

    def drain_output
      sync_csum
      o = @o
      stop = o.bytesize
      n = stop - @oret
      if n > 0
        @out << o.byteslice(@oret, n)
        @total_out += n
        @oret = stop
      end
      if stop > 36864
        o.slice!(0, stop - 32768)
        @oret = o.bytesize
        @csum_pos = o.bytesize
      end
    end

    def parse_head
      avail = @inbuf.size - @ip
      b = @inbuf
      ip = @ip
      if @mode == :raw
        @state = :block
        return true
      end
      if @mode == :auto
        return false if avail < 2
        @mode = (b[ip] == 0x1f && b[ip + 1] == 0x8b) ? :gzip : :zlib
        @adler = @mode == :zlib ? 1 : 0
      end
      if @mode == :zlib
        return false if avail < 2
        cmf = b[ip]
        flg = b[ip + 1]
        raise DataError, "incorrect header check" if ((cmf << 8) + flg) % 31 != 0
        raise DataError, "unknown compression method" if (cmf & 15) != 8
        raise DataError, "invalid window size" if (cmf >> 4) + 8 > @wbits
        if (flg & 0x20) != 0
          return false if avail < 6
          @dictid = (b[ip + 2] << 24) | (b[ip + 3] << 16) | (b[ip + 4] << 8) | b[ip + 5]
          @ip += 6
          if @dictionaries.key?(@dictid)
            load_dictionary(@dictionaries[@dictid])
            @state = :block
            return true
          end
          @state = :dict_wait
          raise NeedDict, "need dictionary"
        end
        @ip += 2
        @state = :block
        return true
      end
      return false if avail < 2
      raise DataError, "incorrect header check" if b[ip] != 0x1f || b[ip + 1] != 0x8b
      return false if avail < 10
      raise DataError, "unknown compression method" if b[ip + 2] != 8
      flags = b[ip + 3]
      raise DataError, "unknown header flags set" if (flags & 0xe0) != 0
      pos = ip + 10
      n = b.size
      if (flags & 4) != 0
        return false if pos + 2 > n
        pos += 2 + (b[pos] | (b[pos + 1] << 8))
        return false if pos > n
      end
      if (flags & 8) != 0
        pos += 1 while pos < n && b[pos] != 0
        return false if pos >= n
        pos += 1
      end
      if (flags & 16) != 0
        pos += 1 while pos < n && b[pos] != 0
        return false if pos >= n
        pos += 1
      end
      if (flags & 2) != 0
        pos += 2
        return false if pos > n
      end
      @ip = pos
      @state = :block
      true
    end

    def fill_to(bits)
      while @bc < bits && @ip < @inbuf.size
        @bb |= @inbuf[@ip] << @bc
        @ip += 1
        @bc += 8
      end
      @bc >= bits
    end

    def parse_block_header
      return false unless fill_to(3)
      last = @bb & 1
      type = (@bb >> 1) & 3
      if type == 0
        drop = (@bc - 3) & 7
        return false unless fill_to(3 + drop + 32)
        @bb >>= 3 + drop
        @bc -= 3 + drop
        len = @bb & 0xffff
        nlen = (@bb >> 16) & 0xffff
        @bb >>= 32
        @bc -= 32
        raise DataError, "invalid stored block lengths" if (len ^ 0xffff) != nlen
        @stored_left = len
        @last = last
        @state = :stored
        return true
      elsif type == 1
        @bb >>= 3
        @bc -= 3
        @lit, @dist = Impl.fixed_tables
        @last = last
        @state = :codes
        return true
      elsif type == 3
        raise DataError, "invalid block type"
      end
      sv = [@bb, @bc, @ip]
      ok = catch(:need) do
        @bb >>= 3
        @bc -= 3
        read_dynamic_tables
        true
      end
      unless ok
        @bb, @bc, @ip = sv
        return false
      end
      @last = last
      @state = :codes
      true
    end

    def getbits(n)
      throw :need unless fill_to(n)
      v = @bb & ((1 << n) - 1)
      @bb >>= n
      @bc -= n
      v
    end

    def decode_sym(tab, bits)
      fill_to(bits)
      e = tab[@bb & ((1 << bits) - 1)]
      l = e & 15
      if l == 0
        raise DataError, "invalid code lengths set" if @bc >= bits
        throw :need
      end
      throw :need if l > @bc
      @bb >>= l
      @bc -= l
      e >> 4
    end

    def read_dynamic_tables
      hlit = getbits(5) + 257
      hdist = getbits(5) + 1
      hclen = getbits(4) + 4
      raise DataError, "too many length or distance symbols" if hlit > 286 || hdist > 30
      cl = Array.new(19, 0)
      i = 0
      while i < hclen
        cl[Impl::CL_ORDER[i]] = getbits(3)
        i += 1
      end
      built = Impl.build_table(cl, 19, false, 7)
      raise DataError, "invalid code lengths set" if built.nil?
      cltab = built[0]
      clbits = built[1]
      total = hlit + hdist
      lens = Array.new(total, 0)
      i = 0
      while i < total
        sym = decode_sym(cltab, clbits)
        if sym < 16
          lens[i] = sym
          i += 1
        else
          if sym == 16
            raise DataError, "invalid bit length repeat" if i == 0
            prevl = lens[i - 1]
            rep = 3 + getbits(2)
          elsif sym == 17
            prevl = 0
            rep = 3 + getbits(3)
          else
            prevl = 0
            rep = 11 + getbits(7)
          end
          raise DataError, "invalid bit length repeat" if i + rep > total
          k = 0
          while k < rep
            lens[i] = prevl
            i += 1
            k += 1
          end
        end
      end
      raise DataError, "invalid code -- missing end-of-block" if lens[256] == 0
      lit = Impl.build_table(lens[0, hlit], hlit, true, 10)
      raise DataError, "invalid literal/lengths set" if lit.nil?
      dist = Impl.build_table(lens[hlit, hdist], hdist, true, 8)
      raise DataError, "invalid distances set" if dist.nil?
      @lit = lit
      @dist = dist
    end

    def copy_stored
      while @stored_left > 0 && @bc >= 8
        @o << (@bb & 255)
        @bb >>= 8
        @bc -= 8
        @stored_left -= 1
      end
      if @stored_left > 0
        avail = @inbuf.size - @ip
        k = avail < @stored_left ? avail : @stored_left
        if k > 0
          @o << @inbuf[@ip, k].pack("C*")
          @ip += k
          @stored_left -= k
        end
      end
      return false if @stored_left > 0
      end_of_block
      true
    end

    def end_of_block
      if @last == 1
        drop = @bc & 7
        @bb >>= drop
        @bc -= drop
        back = []
        while @bc >= 8
          back << (@bb & 255)
          @bb >>= 8
          @bc -= 8
        end
        unless back.empty?
          @inbuf = back + @inbuf[@ip..]
          @ip = 0
        end
        @bb = 0
        @bc = 0
        @state = :tail
      else
        @state = :block
      end
    end

    def parse_tail
      sync_csum
      avail = @inbuf.size - @ip
      b = @inbuf
      ip = @ip
      if @mode == :zlib
        return false if avail < 4
        want = (b[ip] << 24) | (b[ip + 1] << 16) | (b[ip + 2] << 8) | b[ip + 3]
        raise DataError, "incorrect data check" if want != @adler
        @ip += 4
      elsif @mode == :gzip
        return false if avail < 8
        crc = b[ip] | (b[ip + 1] << 8) | (b[ip + 2] << 16) | (b[ip + 3] << 24)
        isize = b[ip + 4] | (b[ip + 5] << 8) | (b[ip + 6] << 16) | (b[ip + 7] << 24)
        raise DataError, "incorrect data check" if crc != @adler
        raise DataError, "incorrect length check" if isize != ((@total_out + (@o.bytesize - @oret)) & 0xffffffff)
        @ip += 8
      end
      @total_in = @fed - unread
      @finished = true
      @state = :done
      false
    end

    def decode_codes
      inbuf = @inbuf
      ip = @ip
      n = inbuf.size
      bb = @bb
      bc = @bc
      o = @o
      limit = @oret + DRAIN
      lt, lbits, lcnt, lsyms, lmax = @lit
      lmask = (1 << lbits) - 1
      dt, dbits, dcnt, dsyms, dmax = @dist
      dmask = (1 << dbits) - 1
      len_base = Impl::LEN_BASE
      len_extra = Impl::LEN_EXTRA
      dist_base = Impl::DIST_BASE
      dist_extra = Impl::DIST_EXTRA
      status = nil
      while true
        if o.bytesize >= limit
          status = :drain
          break
        end
        while bc < 48 && ip < n
          bb |= inbuf[ip] << bc
          ip += 1
          bc += 8
        end
        e = lt[bb & lmask]
        l = e & 15
        if l == 0
          e = Impl.long_code(bb, bc, lcnt, lsyms, lmax)
          raise DataError, "invalid literal/length code" if e < 0
          if e == 0
            status = :need
            break
          end
          l = e & 15
        end
        if l > bc
          status = :need
          break
        end
        sym = e >> 4
        if sym < 256
          o << sym
          bb >>= l
          bc -= l
          next
        end
        if sym == 256
          bb >>= l
          bc -= l
          status = :end
          break
        end
        sym -= 257
        raise DataError, "invalid literal/length code" if sym >= 29
        eb = len_extra[sym]
        tot = l + eb
        if tot > bc
          status = :need
          break
        end
        len = len_base[sym] + ((bb >> l) & ((1 << eb) - 1))
        e2 = dt[(bb >> tot) & dmask]
        dl = e2 & 15
        if dl == 0
          e2 = Impl.long_code(bb >> tot, bc - tot, dcnt, dsyms, dmax)
          raise DataError, "invalid distance code" if e2 < 0
          if e2 == 0
            status = :need
            break
          end
          dl = e2 & 15
        end
        if tot + dl > bc
          status = :need
          break
        end
        ds = e2 >> 4
        raise DataError, "invalid distance code" if ds >= 30
        deb = dist_extra[ds]
        tot2 = tot + dl + deb
        if tot2 > bc
          status = :need
          break
        end
        dist = dist_base[ds] + ((bb >> (tot + dl)) & ((1 << deb) - 1))
        osz = o.bytesize
        raise DataError, "invalid distance too far back" if dist > osz
        src = osz - dist
        if dist >= len
          o << o.byteslice(src, len)
        else
          k = 0
          while k < len
            o << o.getbyte(src + k)
            k += 1
          end
        end
        bb >>= tot2
        bc -= tot2
      end
      @ip = ip
      @bb = bb
      @bc = bc
      if status == :end
        end_of_block
        return true
      end
      status == :drain
    end
  end

  class GzipFile
    class Error < Zlib::Error
      attr_reader :input

      def initialize(msg = nil, input = nil)
        super(msg)
        @input = input
      end

      def inspect
        s = "#<#{self.class}: #{message}"
        s += ", input=#{@input.inspect}" if @input
        s + ">"
      end
    end

    class NoFooter < Error; end
    class CRCError < Error; end
    class LengthError < Error; end

    def self.wrap(*args, **opts)
      gz = new(*args, **opts)
      return gz unless block_given?
      begin
        yield gz
      ensure
        gz.close unless gz.closed?
      end
    end

    def closed?
      @closed
    end

    def sync
      ensure_open
      @sync
    end

    def sync=(flag)
      ensure_open
      @sync = flag
    end

    def to_io
      ensure_open
      @io
    end

    def level
      ensure_open
      @level
    end

    def os_code
      ensure_open
      @os_code
    end

    def mtime
      ensure_open
      Time.at(@mtime)
    end

    def orig_name
      ensure_open
      @orig_name
    end

    def comment
      ensure_open
      @comment
    end

    def crc
      ensure_open
      current_crc
    end

    def close
      return nil if @closed
      begin
        finish_stream
      ensure
        @io.close if @io.respond_to?(:close)
      end
      @io
    end

    def finish
      ensure_open
      finish_stream
      @io
    end

    private

    def ensure_open
      raise Error, "closed gzip stream" if @closed
    end
  end

  class GzipWriter < GzipFile
    def self.open(filename, level = nil, strategy = nil, &blk)
      wrap(File.open(filename, "wb"), level, strategy, &blk)
    end

    def initialize(io, level = nil, strategy = nil, **opts)
      @io = io
      @deflater = Deflate.new(level.nil? ? DEFAULT_COMPRESSION : level, -MAX_WBITS, DEF_MEM_LEVEL, strategy)
      @level = level.nil? ? DEFAULT_COMPRESSION : level
      @os_code = OS_CODE
      @mtime = 0
      @orig_name = nil
      @comment = nil
      @sync = false
      @closed = false
      @header_done = false
      @crc = 0
      @pos = 0
    end

    def mtime=(t)
      ensure_open
      raise GzipFile::Error, "header is already written" if @header_done
      @mtime = t.to_i
      t
    end

    def orig_name=(name)
      ensure_open
      raise GzipFile::Error, "header is already written" if @header_done
      @orig_name = Impl.str(name).b
      name
    end

    def comment=(text)
      ensure_open
      raise GzipFile::Error, "header is already written" if @header_done
      @comment = Impl.str(text).b
      text
    end

    def pos
      ensure_open
      @pos
    end

    alias_method :tell, :pos

    def write(*strs)
      ensure_open
      total = 0
      strs.each do |s|
        s = s.to_s unless s.is_a?(String)
        total += write_str(s)
      end
      sync_out if @sync
      total
    end

    def <<(s)
      write(s)
      self
    end

    def print(*args)
      args.each { |a| write(a.to_s) }
      nil
    end

    def puts(*args)
      ensure_open
      if args.empty?
        write("\n")
      else
        args.each { |a| puts_one(a) }
      end
      nil
    end

    def printf(fmt, *args)
      write(fmt % args)
      nil
    end

    def putc(ch)
      if ch.is_a?(String)
        write(ch.byteslice(0, 1))
      else
        write((ch & 255).chr)
      end
      ch
    end

    def flush(flush = SYNC_FLUSH)
      ensure_open
      write_header unless @header_done
      if flush != NO_FLUSH
        out = @deflater.flush(flush)
        @io.write(out) unless out.empty?
      end
      @io.flush if @io.respond_to?(:flush)
      self
    end

    private

    def current_crc
      @crc
    end

    def sync_out
      out = @deflater.flush(SYNC_FLUSH)
      @io.write(out) unless out.empty?
      @io.flush if @io.respond_to?(:flush)
    end

    def puts_one(a)
      if a.is_a?(Array)
        a.each { |e| puts_one(e) }
      else
        s = a.nil? ? "" : a.to_s
        write(s)
        write("\n") unless s.end_with?("\n")
      end
    end

    def write_header
      @header_done = true
      @mtime = Time.now.to_i if @mtime == 0
      @io.write(Impl.gzip_header(@level, @mtime, @os_code, @orig_name, @comment).pack("C*"))
    end

    def write_str(s)
      write_header unless @header_done
      @crc = Impl.crc32_str(@crc, s)
      @pos += s.bytesize
      out = @deflater.deflate(s)
      @io.write(out) unless out.empty?
      s.bytesize
    end

    def finish_stream
      write_header unless @header_done
      out = @deflater.finish
      @io.write(out) unless out.empty?
      @io.write((Impl.le32(@crc) + Impl.le32(@pos & 0xffffffff)).pack("C*"))
      @io.flush if @io.respond_to?(:flush)
      @deflater.close
      @closed = true
    end
  end

  class GzipReader < GzipFile
    def self.open(filename, **opts, &blk)
      wrap(File.open(filename, "rb"), **opts, &blk)
    end

    def self.zcat(io, **opts, &blk)
      raw = io.read
      result = blk ? nil : "".b
      while true
        gz = new(Impl::BytesIO.new(raw), **opts)
        data = gz.read
        if blk
          blk.call(data)
        else
          result << data.b
        end
        rest = gz.unused
        gz.finish
        break if rest.nil?
        raw = rest
      end
      result
    end

    def initialize(io, **opts)
      @io = io
      @enc = opts[:external_encoding] || opts[:encoding] || Encoding.default_external
      raw = io.read
      raw = "" if raw.nil?
      raw = raw.b
      info = Impl.parse_gzip_header(raw, "unexpected end of file", "not in gzip format")
      @raw = raw
      @hdr_len = info[:length]
      @level = info[:level]
      @os_code = info[:os_code]
      @mtime = info[:mtime]
      @orig_name = info[:orig_name]
      @comment = info[:comment]
      @sync = false
      @closed = false
      @lineno = 0
      @data = nil
      @off = 0
      @shift = 0
      @unused = nil
      @pending_error = nil
    end

    def lineno
      ensure_open
      @lineno
    end

    def lineno=(n)
      ensure_open
      @lineno = n
    end

    def external_encoding
      ensure_open
      @enc
    end

    def pos
      ensure_open
      ensure_data
      @off + @shift
    end

    alias_method :tell, :pos

    def eof?
      ensure_open
      ensure_data
      at_end?
    end

    alias_method :eof, :eof?

    def unused
      return nil if @closed
      ensure_data
      raise_pending
      at_end? ? @unused : nil
    end

    def rewind
      ensure_open
      ensure_data
      @data = @orig
      @off = 0
      @shift = 0
      @lineno = 0
      0
    end

    def read(len = nil, outbuf = nil)
      ensure_open
      ensure_data
      raise_pending unless len == 0
      if len.nil?
        s = take(@data.bytesize - @off)
        return s.force_encoding(@enc)
      end
      raise ArgumentError, "negative length #{len} given" if len < 0
      s = take(len)
      if len > 0 && s.empty?
        outbuf.replace("") if outbuf
        return nil
      end
      outbuf ? outbuf.replace(s) : s
    end

    def readpartial(maxlen, outbuf = nil)
      ensure_open
      ensure_data
      raise ArgumentError, "negative length #{maxlen} given" if maxlen < 0
      raise_pending unless maxlen == 0
      s = take(maxlen)
      raise EOFError, "end of file reached" if maxlen > 0 && s.empty?
      outbuf ? outbuf.replace(s) : s
    end

    def getbyte
      ensure_open
      ensure_data
      raise_pending
      return nil if at_end?
      b = @data.getbyte(@off)
      @off += 1
      b
    end

    def readbyte
      getbyte || raise(EOFError, "end of file reached")
    end

    def each_byte
      return to_enum(:each_byte) unless block_given?
      while (b = getbyte)
        yield b
      end
      nil
    end

    def getc
      ensure_open
      ensure_data
      raise_pending
      return nil if at_end?
      b = @data.getbyte(@off)
      n = 1
      if @enc.to_s == "UTF-8"
        n = b >= 0xf0 ? 4 : (b >= 0xe0 ? 3 : (b >= 0xc0 ? 2 : 1))
        n = @data.bytesize - @off if n > @data.bytesize - @off
      end
      s = take(n)
      s.force_encoding(@enc)
    end

    def readchar
      getc || raise(EOFError, "end of file reached")
    end

    def each_char
      return to_enum(:each_char) unless block_given?
      while (c = getc)
        yield c
      end
      nil
    end

    def ungetc(c)
      ensure_open
      ensure_data
      c = c.is_a?(Integer) ? (@enc.to_s == "UTF-8" ? [c].pack("U") : c.chr) : c.to_s
      unget(c.b)
    end

    def ungetbyte(b)
      ensure_open
      ensure_data
      raise TypeError, "no implicit conversion from nil to integer" if b.nil?
      unget(b.is_a?(Integer) ? (b & 255).chr : b.to_s.b)
    end

    def gets(*args, chomp: false)
      ensure_open
      ensure_data
      sep = "\n"
      limit = nil
      if args.size == 1
        a = args[0]
        if a.nil?
          sep = nil
        elsif a.is_a?(Integer)
          limit = a
        else
          sep = a
        end
      elsif args.size >= 2
        sep = args[0]
        limit = args[1]
      end
      return "" if limit == 0
      raise_pending
      return nil if at_end?
      rest = @data.bytesize - @off
      skip_blank = false
      if sep.nil?
        n = rest
        term = ""
      elsif sep.empty?
        while @off < @data.bytesize && @data.getbyte(@off) == 10
          @off += 1
        end
        return nil if at_end?
        rest = @data.bytesize - @off
        idx = @data.byteindex("\n\n", @off)
        n = idx ? idx + 2 - @off : rest
        term = "\n\n"
        skip_blank = true
      else
        idx = @data.byteindex(sep, @off)
        n = idx ? idx + sep.bytesize - @off : rest
        term = sep
      end
      if limit && limit > 0 && limit < n
        n = limit
        if @enc.to_s == "UTF-8"
          while n < rest && (@data.getbyte(@off + n) & 0xc0) == 0x80
            n += 1
          end
        end
        term = nil
      end
      line = @data.byteslice(@off, n)
      @off += n
      if skip_blank
        while @off < @data.bytesize && @data.getbyte(@off) == 10
          @off += 1
        end
      end
      if chomp && term && !term.empty? && line.end_with?(term)
        line = line.byteslice(0, line.bytesize - term.bytesize)
        line = line.byteslice(0, line.bytesize - 1) if term == "\n" && line.end_with?("\r")
      end
      @lineno += 1
      line.force_encoding(@enc)
    end

    def readline(*args)
      gets(*args) || raise(EOFError, "end of file reached")
    end

    def readlines(*args)
      lines = []
      while (l = gets(*args))
        lines << l
      end
      lines
    end

    def each_line(*args)
      return to_enum(:each_line) unless block_given?
      while (l = gets(*args))
        yield l
      end
      self
    end

    alias_method :each, :each_line

    private

    def current_crc
      ensure_data
      pos = @off + @shift
      pos = 0 if pos < 0
      Impl.crc32_str(0, @orig.byteslice(0, pos))
    end

    def at_end?
      @off >= @data.bytesize
    end

    def raise_pending
      raise @pending_error if @pending_error && at_end?
    end

    def take(n)
      avail = @data.bytesize - @off
      n = avail if n > avail
      return "".b if n <= 0
      s = @data.byteslice(@off, n)
      @off += n
      s
    end

    def unget(bytes)
      @data = bytes + @data.byteslice(@off, @data.bytesize - @off)
      @shift = @off + @shift - bytes.bytesize
      @off = 0
      nil
    end

    def ensure_data
      return if @data
      z = Inflate.new(-MAX_WBITS)
      out = z.inflate(@raw.byteslice(@hdr_len, @raw.bytesize - @hdr_len))
      raise GzipFile::Error.new("unexpected end of file", @raw) unless z.finished?
      rest = z.flush_next_out
      if rest.bytesize >= 8
        crc = rest.getbyte(0) | (rest.getbyte(1) << 8) | (rest.getbyte(2) << 16) | (rest.getbyte(3) << 24)
        isize = rest.getbyte(4) | (rest.getbyte(5) << 8) | (rest.getbyte(6) << 16) | (rest.getbyte(7) << 24)
        if crc != Zlib.crc32(out)
          @pending_error = GzipFile::CRCError.new("invalid compressed data -- crc error", @raw)
        elsif isize != (out.bytesize & 0xffffffff)
          @pending_error = GzipFile::LengthError.new("invalid compressed data -- length error", @raw)
        end
        @unused = rest.bytesize > 8 ? rest.byteslice(8, rest.bytesize - 8) : nil
      else
        @pending_error = GzipFile::NoFooter.new("footer is not found", @raw)
      end
      @orig = out.force_encoding(Encoding::BINARY)
      @data = @orig
    end

    def finish_stream
      @closed = true
      raise_pending if @data
    end
  end
end
