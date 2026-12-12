class Date

  class << self
    def valid_jd?(jd, sg = ITALY)
      return false unless jd.is_a?(Numeric)
      Calc.valid_sg(sg)
      true
    end

    def valid_civil?(y, m, d, sg = ITALY)
      return false unless y.is_a?(Numeric) && m.is_a?(Numeric) && d.is_a?(Numeric)
      mi = Calc.num2int(m)
      di = Calc.num2int(d)
      sgv = Calc.valid_sg(sg)
      !Calc.valid_civil(Calc.year_int(y), mi, di, sgv).nil?
    end
    alias valid_date? valid_civil?

    def valid_ordinal?(y, d, sg = ITALY)
      return false unless y.is_a?(Numeric) && d.is_a?(Numeric)
      di = Calc.num2int(d)
      sgv = Calc.valid_sg(sg)
      !Calc.valid_ordinal(Calc.year_int(y), di, sgv).nil?
    end

    def valid_commercial?(y, w, d, sg = ITALY)
      return false unless y.is_a?(Numeric) && w.is_a?(Numeric) && d.is_a?(Numeric)
      wi = Calc.num2int(w)
      di = Calc.num2int(d)
      sgv = Calc.valid_sg(sg)
      !Calc.valid_commercial(Calc.year_int(y), wi, di, sgv).nil?
    end

    def julian_leap?(y)
      Calc.check_numeric(y, "year")
      Calc.julian_leap?(Calc.year_int(y))
    end

    def gregorian_leap?(y)
      Calc.check_numeric(y, "year")
      Calc.gregorian_leap?(Calc.year_int(y))
    end
    alias leap? gregorian_leap?

    def jd(*args)
      Calc.argc!(args.size, 0, 2)
      n = args.size
      jd = 0
      fr2 = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[1]) if n >= 2
      if n >= 1
        Calc.check_numeric(args[0], "jd")
        jd, fr2 = Calc.num_with_frac(args[0], n, nil, fr2)
      end
      ret = Calc.build(self, jd, 0, 0, 0, sg, false)
      fr2 != 0 ? ret + fr2 : ret
    end

    def ordinal(*args)
      Calc.argc!(args.size, 0, 3)
      n = args.size
      y = -4712
      d = 1
      fr2 = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[2]) if n >= 3
      if n >= 2
        Calc.check_numeric(args[1], "yday")
        d, fr2 = Calc.int_with_frac(args[1], n, nil, fr2, 1)
      end
      if n >= 1
        Calc.check_numeric(args[0], "year")
        y = args[0]
      end
      jd = Calc.valid_ordinal(Calc.year_int(y), d, sg)
      raise Date::Error, "invalid date" if jd.nil?
      ret = Calc.build(self, jd, 0, 0, 0, sg, false)
      fr2 != 0 ? ret + fr2 : ret
    end

    def civil(*args)
      Calc.argc!(args.size, 0, 4)
      obj = allocate
      obj.__send__(:_civil_init, args)
    end

    def commercial(*args)
      Calc.argc!(args.size, 0, 4)
      n = args.size
      y = -4712
      w = 1
      d = 1
      fr2 = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[3]) if n >= 4
      if n >= 3
        Calc.check_numeric(args[2], "cwday")
        d, fr2 = Calc.int_with_frac(args[2], n, nil, fr2, 1)
      end
      if n >= 2
        Calc.check_numeric(args[1], "cweek")
        w = Calc.num2int(args[1])
      end
      if n >= 1
        Calc.check_numeric(args[0], "year")
        y = args[0]
      end
      jd = Calc.valid_commercial(Calc.year_int(y), w, d, sg)
      raise Date::Error, "invalid date" if jd.nil?
      ret = Calc.build(self, jd, 0, 0, 0, sg, false)
      fr2 != 0 ? ret + fr2 : ret
    end

    def today(sg = ITALY)
      sgv = Calc.val2sg(sg)
      t = Time.now
      jd = Calc.gjd(t.year, t.mon, t.day)
      Calc.build(self, jd, 0, 0, 0, sgv, false)
    end

    def _strptime(str, fmt = "%F")
      str = Calc.string_value(str)
      fmt = Calc.string_value(fmt)
      Calc.strptime(str, fmt)
    end

    def strptime(str = "-4712-01-01", fmt = "%F", sg = ITALY)
      hash = _strptime(str, fmt)
      Calc.new_by_frags(self, hash, sg)
    end

    def _parse(str, comp = true, limit: 128)
      str = Calc.check_limit(str, limit)
      Calc.parse(str, comp)
    end

    def parse(str = "-4712-01-01", comp = true, sg = ITALY, limit: 128)
      hash = _parse(str, comp, limit: limit)
      Calc.new_by_frags(self, hash, sg)
    end

    def _iso8601(str, limit: 128)
      str = Calc.check_limit(str, limit) unless str.nil?
      Calc.iso8601(str)
    end

    def iso8601(str = "-4712-01-01", sg = ITALY, limit: 128)
      Calc.new_by_frags(self, _iso8601(str, limit: limit), sg)
    end

    def _rfc3339(str, limit: 128)
      str = Calc.check_limit(str, limit) unless str.nil?
      Calc.rfc3339(str)
    end

    def rfc3339(str = "-4712-01-01T00:00:00+00:00", sg = ITALY, limit: 128)
      Calc.new_by_frags(self, _rfc3339(str, limit: limit), sg)
    end

    def _xmlschema(str, limit: 128)
      str = Calc.check_limit(str, limit) unless str.nil?
      Calc.xmlschema(str)
    end

    def xmlschema(str = "-4712-01-01", sg = ITALY, limit: 128)
      Calc.new_by_frags(self, _xmlschema(str, limit: limit), sg)
    end

    def _rfc2822(str, limit: 128)
      str = Calc.check_limit(str, limit) unless str.nil?
      Calc.rfc2822(str)
    end
    alias _rfc822 _rfc2822

    def rfc2822(str = "Mon, 1 Jan -4712 00:00:00 +0000", sg = ITALY, limit: 128)
      Calc.new_by_frags(self, _rfc2822(str, limit: limit), sg)
    end
    alias rfc822 rfc2822

    def _httpdate(str, limit: 128)
      str = Calc.check_limit(str, limit) unless str.nil?
      Calc.httpdate(str)
    end

    def httpdate(str = "Mon, 01 Jan -4712 00:00:00 GMT", sg = ITALY, limit: 128)
      Calc.new_by_frags(self, _httpdate(str, limit: limit), sg)
    end

    def _jisx0301(str, limit: 128)
      str = Calc.check_limit(str, limit) unless str.nil?
      Calc.jisx0301(str)
    end

    def jisx0301(str = "-4712-01-01", sg = ITALY, limit: 128)
      Calc.new_by_frags(self, _jisx0301(str, limit: limit), sg)
    end

    def _load(s)
      a = Marshal.load(s)
      obj = allocate
      obj.marshal_load(a)
      obj
    end
  end

  def initialize(*args)
    Calc.argc!(args.size, 0, 4)
    _civil_init(args)
  end

  def _civil_init(args)
    n = args.size
    y = -4712
    m = 1
    d = 1
    fr2 = 0
    sg = 2299161.0
    sg = Calc.val2sg(args[3]) if n >= 4
    if n >= 3
      Calc.check_numeric(args[2], "day")
      d, fr2 = Calc.int_with_frac(args[2], n, nil, fr2, 1)
    end
    if n >= 2
      Calc.check_numeric(args[1], "month")
      m = Calc.num2int(args[1])
    end
    if n >= 1
      Calc.check_numeric(args[0], "year")
      y = args[0]
    end
    jd = Calc.valid_civil(Calc.year_int(y), m, d, sg)
    raise Date::Error, "invalid date" if jd.nil?
    _set(jd, 0, 0, 0, sg, false)
    fr2 != 0 ? self + fr2 : self
  end
  private :initialize, :_civil_init

  def _set(jd, df, sf, of, sg, cx)
    @jd = jd
    @df = df
    @sf = Calc.canon(sf)
    @of = of
    @sg = sg
    @cx = cx
    @civil = nil
    self
  end
  private :_set

  def initialize_copy(other)
    _set(other.instance_variable_get(:@jd), other.instance_variable_get(:@df), other.instance_variable_get(:@sf),
         other.instance_variable_get(:@of), other.instance_variable_get(:@sg), other.instance_variable_get(:@cx))
  end
  private :initialize_copy

  def local_jd
    return @jd if @of == 0
    x = @df + @of
    if x < 0
      @jd - 1
    elsif x >= 86400
      @jd + 1
    else
      @jd
    end
  end
  private :local_jd

  def local_df
    return @df if @of == 0
    (@df + @of) % 86400
  end
  private :local_df

  def civil_ymd
    @civil ||= Calc.jd_to_civil(local_jd, @sg)
  end
  private :civil_ymd

  def sec_fraction_r
    Calc.ns_to_sec(@sf)
  end
  private :sec_fraction_r

  def sf_ns
    @sf
  end
  private :sf_ns

  def offset_seconds
    @of
  end
  private :offset_seconds

  def wnum(f)
    Calc.jd_to_weeknum(local_jd, f, @sg)[1]
  end
  private :wnum

  def tmx_secs
    s = (@jd - 2440588) * 86400
    @cx ? s + @df : s
  end
  private :tmx_secs

  def tmx_msecs
    s = tmx_secs * 1000
    return s unless @cx
    s + (@sf / 1_000_000).floor
  end
  private :tmx_msecs

  def zone_string
    return "+00:00" unless @cx
    sgn = @of < 0 ? "-" : "+"
    a = @of < 0 ? -@of : @of
    format("%s%02d:%02d", sgn, a / 3600, a % 3600 / 60)
  end
  private :zone_string

  def hour
    @cx ? local_df / 3600 : 0
  end

  def minute
    @cx ? local_df % 3600 / 60 : 0
  end

  def second
    @cx ? local_df % 60 : 0
  end
  alias min minute
  alias sec second
  private :hour, :min, :minute, :sec, :second

  def ajd
    return Rational(@jd * 2 - 1, 2) unless @cx
    df = @df - 43200
    return @jd if df == 0 && @sf == 0
    Calc.day_ratio(@jd, df, @sf)
  end

  def amjd
    return Rational(@jd - 2400001, 1) unless @cx
    Calc.day_ratio(@jd - 2400001, @df, @sf)
  end

  def jd
    local_jd
  end

  def mjd
    local_jd - 2400001
  end

  def ld
    local_jd - 2299160
  end

  def year
    civil_ymd[0]
  end

  def yday
    Calc.jd_to_ordinal(local_jd, @sg)[1]
  end

  def mon
    civil_ymd[1]
  end
  alias month mon

  def mday
    civil_ymd[2]
  end
  alias day mday

  def day_fraction
    return 0 unless @cx
    Calc.day_ratio(0, local_df, @sf)
  end

  def cwyear
    Calc.jd_to_commercial(local_jd, @sg)[0]
  end

  def cweek
    Calc.jd_to_commercial(local_jd, @sg)[1]
  end

  def cwday
    w = wday
    w == 0 ? 7 : w
  end

  def wday
    (local_jd + 1) % 7
  end

  def sunday?
    wday == 0
  end

  def monday?
    wday == 1
  end

  def tuesday?
    wday == 2
  end

  def wednesday?
    wday == 3
  end

  def thursday?
    wday == 4
  end

  def friday?
    wday == 5
  end

  def saturday?
    wday == 6
  end

  def julian?
    @jd < @sg
  end

  def gregorian?
    !julian?
  end

  def leap?
    return Calc.gregorian_leap?(year) if gregorian?
    jd = Calc.civil_to_jd(year, 3, 1, @sg)
    ry, rm, rd = Calc.jd_to_civil(jd - 1, @sg)
    rd == 29
  end

  def start
    @sg
  end

  def new_start(sg = ITALY)
    Calc.build(self.class, @jd, @df, @sf, @of, Calc.val2sg(sg), @cx)
  end

  def italy
    Calc.build(self.class, @jd, @df, @sf, @of, 2299161.0, @cx)
  end

  def england
    Calc.build(self.class, @jd, @df, @sf, @of, 2361222.0, @cx)
  end

  def julian
    Calc.build(self.class, @jd, @df, @sf, @of, Float::INFINITY, @cx)
  end

  def gregorian
    Calc.build(self.class, @jd, @df, @sf, @of, -Float::INFINITY, @cx)
  end

  def +(other)
    case other
    when Integer
      Calc.build(self.class, @jd + other, @df, @sf, @of, @sg, @cx)
    when Float
      Calc.float_domain(other)
      o = other
      if o > 0
        s = 1
      else
        s = -1
        o = -o
      end
      tmp = o.floor
      o -= tmp
      q = tmp.to_f / 213447717
      if q.floor == 0
        nth = 0
        jd = tmp
      else
        nth = q.floor
        jd = ((q - q.floor) * 213447717).to_i
      end
      o *= 86400
      tmp = o.floor
      o -= tmp
      df = tmp
      o *= 1_000_000_000
      sf = o.round
      if s < 0
        jd = -jd
        df = -df
        sf = -sf
      end
      plus_parts(jd + nth * 213447717, df, sf)
    else
      Calc.expect_numeric(other)
      r = other.to_r
      raise TypeError, "wrong argument type #{r.class} (expected Rational)" unless r.is_a?(Rational)
      return self + r.numerator if r.denominator == 1
      neg = r < 0
      n = r.numerator.abs
      den = r.denominator
      jd = n / den
      t = (n - jd * den) * 86400
      df = t / den
      sf = Calc.ratio((t - df * den) * 1_000_000_000, den)
      if neg
        jd = -jd
        df = -df
        sf = -sf
      end
      plus_parts(jd, df, sf)
    end
  end

  def plus_parts(jd, df, sf)
    if sf == 0
      sf = @sf
    else
      sf = @sf + sf
      if sf < 0
        df -= 1
        sf += 1_000_000_000
      elsif sf >= 1_000_000_000
        df += 1
        sf -= 1_000_000_000
      end
    end
    if df == 0
      df = @df
    else
      df = @df + df
      if df < 0
        jd -= 1
        df += 86400
      elsif df >= 86400
        jd += 1
        df -= 86400
      end
    end
    jd = @jd + jd
    cx = !(df == 0 && sf == 0 && @of == 0)
    Calc.build(self.class, jd, df, sf, @of, @sg, cx)
  end
  private :plus_parts

  def -(other)
    if other.is_a?(Date)
      d = @jd - other.__send__(:ajd_jd)
      df = @df - other.__send__(:ajd_df)
      sf = @sf - other.__send__(:ajd_sf)
      total = (d * 86400 + df) * 1_000_000_000
      if sf.is_a?(Integer)
        Rational(total + sf, Calc::DAY_NS)
      else
        Rational(total, Calc::DAY_NS) + sf / Calc::DAY_NS
      end
    else
      Calc.expect_numeric(other)
      self + (-other)
    end
  end

  def ajd_jd
    @jd
  end
  private :ajd_jd

  def ajd_df
    @cx ? @df : 0
  end
  private :ajd_df

  def ajd_sf
    @cx ? @sf : 0
  end
  private :ajd_sf

  def next_day(n = 1)
    self + n
  end

  def prev_day(n = 1)
    self - n
  end

  def next
    next_day
  end
  alias succ next

  def >>(other)
    t = year * 12 + (mon - 1) + other
    if t.is_a?(Integer)
      y = t / 12
      m = t % 12 + 1
    else
      ti = t.floor
      y = ti / 12
      m = (t - y * 12).to_i + 1
    end
    d = mday
    sg = @sg
    jd = nil
    while true
      jd = Calc.valid_civil(y, m, d, sg)
      break if jd
      d -= 1
      raise Date::Error, "invalid date" if d < 1
    end
    self + (jd - local_jd)
  end

  def <<(other)
    Calc.expect_numeric(other)
    self >> -other
  end

  def next_month(n = 1)
    self >> n
  end

  def prev_month(n = 1)
    self << n
  end

  def next_year(n = 1)
    self >> n * 12
  end

  def prev_year(n = 1)
    self << n * 12
  end

  def step(limit, by = 1)
    return to_enum(:step, limit, by) unless block_given?
    date = self
    c = by <=> 0
    if c < 0
      while date.__send__(:cmp_int, limit) >= 0
        yield date
        date = date + by
      end
    elsif c == 0
      while true
        yield date
      end
    else
      while date.__send__(:cmp_int, limit) <= 0
        yield date
        date = date + by
      end
    end
    self
  end

  def upto(max)
    return to_enum(:upto, max) unless block_given?
    date = self
    while date.__send__(:cmp_int, max) <= 0
      yield date
      date = date + 1
    end
    self
  end

  def downto(min)
    return to_enum(:downto, min) unless block_given?
    date = self
    while date.__send__(:cmp_int, min) >= 0
      yield date
      date = date + -1
    end
    self
  end

  def cmp_int(other)
    r = self <=> other
    raise ArgumentError, "comparison of #{self.class} with #{other.nil? || other == true || other == false || other.is_a?(Integer) || other.is_a?(Float) || other.is_a?(Symbol) ? other.inspect : other.class} failed" if r.nil?
    r
  end
  private :cmp_int

  def num_cmp(a, b)
    if b.is_a?(Integer) || b.is_a?(Float) || b.is_a?(Rational)
      a <=> b
    elsif b.respond_to?(:coerce)
      x, y = b.coerce(a)
      x <=> y
    end
  end
  private :num_cmp

  def <=>(other)
    if other.is_a?(Date)
      ob = other.__send__(:ajd_jd)
      if @jd != ob
        return @jd < ob ? -1 : 1
      end
      a = ajd_df
      b = other.__send__(:ajd_df)
      if a != b
        return a < b ? -1 : 1
      end
      a = ajd_sf
      b = other.__send__(:ajd_sf)
      return 0 if a == b
      a < b ? -1 : 1
    elsif other.is_a?(Numeric)
      r = num_cmp(ajd, other)
      raise ArgumentError, "comparison of Rational with #{other.inspect} failed" if r.nil?
      r
    elsif other.respond_to?(:coerce)
      begin
        x, y = other.coerce(self)
        x <=> y
      rescue NoMethodError, TypeError
        nil
      end
    end
  end

  def ===(other)
    if other.is_a?(Date)
      local_jd == other.jd
    elsif other.is_a?(Numeric)
      local_jd == other
    elsif other.respond_to?(:coerce)
      begin
        x, y = other.coerce(self)
        x == y
      rescue NoMethodError, TypeError
        nil
      end
    end
  end

  def eql?(other)
    return false unless other.is_a?(Date)
    (self <=> other) == 0
  end

  def hash
    [@jd, ajd_df, ajd_sf].hash
  end

  def to_s
    y, m, d = civil_ymd
    format(y < 0 ? "%05d-%02d-%02d" : "%04d-%02d-%02d", y, m, d)
  end

  def inspect
    sgs = @sg.infinite? ? (@sg > 0 ? "Inf" : "-Inf") : format("%.0f", @sg)
    "#<#{self.class}: #{to_s} ((#{@jd}j,#{@df}s,#{@sf.inspect}n),#{format('%+d', @of)}s,#{sgs}j)>"
  end

  def strftime(fmt = "%F")
    fmt = Calc.string_value(fmt)
    Calc.strftime_top(self, fmt)
  end

  def asctime
    Calc.strftime(self, "%a %b %e %H:%M:%S %Y")
  end
  alias ctime asctime

  def iso8601
    Calc.strftime(self, "%Y-%m-%d")
  end
  alias xmlschema iso8601

  def rfc3339
    Calc.strftime(self, "%Y-%m-%dT%H:%M:%S%:z")
  end

  def rfc2822
    Calc.strftime(self, "%a, %-d %b %Y %T %z")
  end
  alias rfc822 rfc2822

  def httpdate
    Calc.strftime(Calc.build(self.class, @jd, @df, @sf, 0, @sg, true), "%a, %d %b %Y %T GMT")
  end

  def jisx0301_date_format
    jd = local_jd
    y = year
    return "%Y-%m-%d" if jd < 2405160
    if jd < 2419614
      c = "M"
      s = 1867
    elsif jd < 2424875
      c = "T"
      s = 1911
    elsif jd < 2447535
      c = "S"
      s = 1925
    elsif jd < 2458605
      c = "H"
      s = 1988
    else
      c = "R"
      s = 2018
    end
    format("%s%02d.%%m.%%d", c, y - s)
  end
  private :jisx0301_date_format

  def jisx0301
    Calc.strftime(self, jisx0301_date_format)
  end

  def deconstruct_keys(keys)
    h = {}
    if keys.nil?
      h[:year] = year
      h[:month] = mon
      h[:day] = mday
      h[:yday] = yday
      h[:wday] = wday
      return h
    end
    raise TypeError, "wrong argument type #{keys.class} (expected Array or nil)" unless keys.is_a?(Array)
    keys.each do |key|
      h[key] = year if key == :year
      h[key] = mon if key == :month
      h[key] = mday if key == :day
      h[key] = yday if key == :yday
      h[key] = wday if key == :wday
    end
    h
  end

  def marshal_dump
    [@jd / 213_447_717, @jd % 213_447_717, @df, @sf, @of, @sg]
  end

  def marshal_load(a)
    raise TypeError, "expected an array" unless a.is_a?(Array)
    case a.size
    when 6
      nth = a[0]
      jd = a[1]
      df = a[2]
      sf = a[3]
      of = a[4]
      sg = a[5].to_f
      jd += nth * 213_447_717 if nth != 0
    when 2, 3
      if a.size == 2
        ajd = a[0] - Rational(1, 2)
        vof = 0
        vsg = a[1]
        vsg = (vsg ? -Float::INFINITY : Float::INFINITY) unless vsg.is_a?(Numeric)
      else
        ajd = a[0]
        vof = a[1]
        vsg = a[2]
      end
      t = ajd + Rational(1, 2)
      jd = t.floor
      rem = (t - jd) * 86400
      df = rem.floor
      sf = (rem - df) * 1_000_000_000
      of = (vof * 86400).round
      sg = vsg.to_f
      raise Date::Error, "invalid day fraction" if df < 0 || df >= 86400
      of = 0 if of < -86400 || of > 86400
      sg = 2299161.0 unless Calc.valid_start?(sg)
    else
      raise TypeError, "invalid size"
    end
    cx = !(df == 0 && sf == 0 && of == 0) || @cx
    _set(jd, df, sf, of, sg, cx)
    self
  end

  def to_time
    d = julian? ? gregorian : self
    Time.local(d.year, d.mon, d.mday)
  end

  def to_date
    self
  end

  def to_datetime
    if @cx
      Calc.build(DateTime, @jd, 0, 0, @of, @sg, true)
    else
      Calc.build(DateTime, @jd, 0, 0, 0, @sg, false)
    end
  end
end
