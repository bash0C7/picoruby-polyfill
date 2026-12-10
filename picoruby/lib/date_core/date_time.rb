
class DateTime < Date
  Calc = Date::Calc

  class << self
    undef_method :today

    def jd(*args)
      Calc.argc!(args.size, 0, 6)
      n = args.size
      jd = 0
      h = min = s = 0
      fr2 = 0
      rof = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[5]) if n >= 6
      rof = Calc.val2off(args[4]) if n >= 5
      if n >= 4
        Calc.check_numeric(args[3], "second")
        s, fr2 = Calc.int_with_frac(args[3], n, nil, fr2, 86400)
      end
      if n >= 3
        Calc.check_numeric(args[2], "minute")
        min, fr2 = Calc.int_with_frac(args[2], n, 3, fr2, 1440)
      end
      if n >= 2
        Calc.check_numeric(args[1], "hour")
        h, fr2 = Calc.int_with_frac(args[1], n, 2, fr2, 24)
      end
      if n >= 1
        Calc.check_numeric(args[0], "jd")
        jd, fr2 = Calc.num_with_frac(args[0], n, 1, fr2)
      end
      finish_civil(jd, h, min, s, rof, sg, fr2)
    end

    def ordinal(*args)
      Calc.argc!(args.size, 0, 7)
      n = args.size
      y = -4712
      d = 1
      h = min = s = 0
      fr2 = 0
      rof = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[6]) if n >= 7
      rof = Calc.val2off(args[5]) if n >= 6
      if n >= 5
        Calc.check_numeric(args[4], "second")
        s, fr2 = Calc.int_with_frac(args[4], n, nil, fr2, 86400)
      end
      if n >= 4
        Calc.check_numeric(args[3], "minute")
        min, fr2 = Calc.int_with_frac(args[3], n, 4, fr2, 1440)
      end
      if n >= 3
        Calc.check_numeric(args[2], "hour")
        h, fr2 = Calc.int_with_frac(args[2], n, 3, fr2, 24)
      end
      if n >= 2
        Calc.check_numeric(args[1], "yday")
        d, fr2 = Calc.int_with_frac(args[1], n, 2, fr2, 1)
      end
      if n >= 1
        Calc.check_numeric(args[0], "year")
        y = args[0]
      end
      jd = Calc.valid_ordinal(Calc.year_int(y), d, sg)
      raise Date::Error, "invalid date" if jd.nil?
      finish_civil(jd, h, min, s, rof, sg, fr2)
    end

    def civil(*args)
      Calc.argc!(args.size, 0, 8)
      n = args.size
      y = -4712
      m = 1
      d = 1
      h = min = s = 0
      fr2 = 0
      rof = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[7]) if n >= 8
      rof = Calc.val2off(args[6]) if n >= 7
      if n >= 6
        Calc.check_numeric(args[5], "second")
        s, fr2 = Calc.int_with_frac(args[5], n, nil, fr2, 86400)
      end
      if n >= 5
        Calc.check_numeric(args[4], "minute")
        min, fr2 = Calc.int_with_frac(args[4], n, 5, fr2, 1440)
      end
      if n >= 4
        Calc.check_numeric(args[3], "hour")
        h, fr2 = Calc.int_with_frac(args[3], n, 4, fr2, 24)
      end
      if n >= 3
        Calc.check_numeric(args[2], "day")
        d, fr2 = Calc.int_with_frac(args[2], n, 3, fr2, 1)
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
      finish_civil(jd, h, min, s, rof, sg, fr2)
    end
    alias new civil

    def commercial(*args)
      Calc.argc!(args.size, 0, 8)
      n = args.size
      y = -4712
      w = 1
      d = 1
      h = min = s = 0
      fr2 = 0
      rof = 0
      sg = 2299161.0
      sg = Calc.val2sg(args[7]) if n >= 8
      rof = Calc.val2off(args[6]) if n >= 7
      if n >= 6
        Calc.check_numeric(args[5], "second")
        s, fr2 = Calc.int_with_frac(args[5], n, nil, fr2, 86400)
      end
      if n >= 5
        Calc.check_numeric(args[4], "minute")
        min, fr2 = Calc.int_with_frac(args[4], n, 5, fr2, 1440)
      end
      if n >= 4
        Calc.check_numeric(args[3], "hour")
        h, fr2 = Calc.int_with_frac(args[3], n, 4, fr2, 24)
      end
      if n >= 3
        Calc.check_numeric(args[2], "cwday")
        d, fr2 = Calc.int_with_frac(args[2], n, 3, fr2, 1)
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
      finish_civil(jd, h, min, s, rof, sg, fr2)
    end

    def finish_civil(jd, h, min, s, rof, sg, fr2)
      t = Calc.valid_time(h, min, s)
      raise Date::Error, "invalid date" if t.nil?
      rh, rmin, rs = t
      if rh == 24
        rh = 0
        fr2 += 1
      end
      ret = Calc.build_local(self, jd, rh * 3600 + rmin * 60 + rs, 0, rof, sg, true)
      fr2 != 0 ? ret + fr2 : ret
    end
    private :finish_civil

    def now(sg = ITALY)
      sgv = Calc.num2dbl(sg)
      t = Time.now
      s = t.sec
      s = 59 if s == 60
      of = t.utc_offset
      of = 0 if of < -86400 || of > 86400
      jd = Calc.gjd(t.year, t.mon, t.day)
      Calc.build_local(self, jd, t.hour * 3600 + t.min * 60 + s, t.nsec, of, sgv, true)
    end

    def _strptime(str, fmt = "%FT%T%z")
      str = Calc.string_value(str)
      fmt = Calc.string_value(fmt)
      Calc.strptime(str, fmt)
    end

    def strptime(str = "-4712-01-01T00:00:00+00:00", fmt = "%FT%T%z", sg = ITALY)
      hash = _strptime(str, fmt)
      Calc.dt_new_by_frags(self, hash, sg)
    end

    def parse(str = "-4712-01-01T00:00:00+00:00", comp = true, sg = ITALY, limit: 128)
      hash = _parse(str, comp, limit: limit)
      Calc.dt_new_by_frags(self, hash, sg)
    end

    def iso8601(str = "-4712-01-01T00:00:00+00:00", sg = ITALY, limit: 128)
      Calc.dt_new_by_frags(self, _iso8601(str, limit: limit), sg)
    end

    def rfc3339(str = "-4712-01-01T00:00:00+00:00", sg = ITALY, limit: 128)
      Calc.dt_new_by_frags(self, _rfc3339(str, limit: limit), sg)
    end

    def xmlschema(str = "-4712-01-01T00:00:00+00:00", sg = ITALY, limit: 128)
      Calc.dt_new_by_frags(self, _xmlschema(str, limit: limit), sg)
    end

    def rfc2822(str = "Mon, 1 Jan -4712 00:00:00 +0000", sg = ITALY, limit: 128)
      Calc.dt_new_by_frags(self, _rfc2822(str, limit: limit), sg)
    end
    alias rfc822 rfc2822

    def httpdate(str = "Mon, 01 Jan -4712 00:00:00 GMT", sg = ITALY, limit: 128)
      Calc.dt_new_by_frags(self, _httpdate(str, limit: limit), sg)
    end

    def jisx0301(str = "-4712-01-01T00:00:00+00:00", sg = ITALY, limit: 128)
      Calc.dt_new_by_frags(self, _jisx0301(str, limit: limit), sg)
    end
  end

  public :hour, :min, :minute, :sec, :second

  def sec_fraction
    sec_fraction_r
  end
  alias second_fraction sec_fraction

  def offset
    Rational(@of, 86400)
  end

  def zone
    zone_string
  end

  def new_offset(of = 0)
    Calc.build(self.class, @jd, @df, @sf, Calc.val2off(of), @sg, true)
  end

  def to_s
    Calc.strftime(self, "%Y-%m-%dT%H:%M:%S%:z")
  end

  def strftime(fmt = "%FT%T%:z")
    fmt = Calc.string_value(fmt)
    Calc.strftime_top(self, fmt)
  end

  def timediv_format(n)
    fmt = +"T%H:%M:%S"
    fmt << ".%#{n}N" if n > 0
    fmt << "%:z"
    fmt
  end
  private :timediv_format

  def iso8601(n = 0)
    Calc.strftime(self, "%Y-%m-%d") + Calc.strftime(self, timediv_format(Calc.num2int(n)))
  end
  alias xmlschema iso8601
  alias rfc3339 iso8601

  def jisx0301(n = 0)
    Calc.strftime(self, jisx0301_date_format) + Calc.strftime(self, timediv_format(Calc.num2int(n)))
  end

  def deconstruct_keys(keys)
    h = {}
    if keys.nil?
      h[:year] = year
      h[:month] = mon
      h[:day] = mday
      h[:yday] = yday
      h[:wday] = wday
      h[:hour] = hour
      h[:min] = min
      h[:sec] = sec
      h[:sec_fraction] = sec_fraction
      h[:zone] = zone
      return h
    end
    raise TypeError, "wrong argument type #{keys.class} (expected Array or nil)" unless keys.is_a?(Array)
    keys.each do |key|
      h[key] = year if key == :year
      h[key] = mon if key == :month
      h[key] = mday if key == :day
      h[key] = yday if key == :yday
      h[key] = wday if key == :wday
      h[key] = hour if key == :hour
      h[key] = min if key == :min
      h[key] = sec if key == :sec
      h[key] = sec_fraction if key == :sec_fraction
      h[key] = zone if key == :zone
    end
    h
  end

  def to_time
    d = julian? ? gregorian : self
    Time.new(d.year, d.mon, d.mday, d.hour, d.min, d.sec + d.sec_fraction, d.__send__(:offset_seconds))
  end

  def to_date
    Calc.build(Date, local_jd, 0, 0, 0, @sg, false)
  end

  def to_datetime
    self
  end
end

class Time
  def to_time
    self
  end

  def to_date
    Date::Calc.build(Date, Date::Calc.gjd(year, mon, day), 0, 0, 0, 2299161.0, false)
  end

  def to_datetime
    s = sec
    s = 59 if s == 60
    sf = Date::Calc.canon(Date::Calc.sec_to_ns(subsec))
    jd = Date::Calc.gjd(year, mon, day)
    Date::Calc.build_local(DateTime, jd, hour * 3600 + min * 60 + s, sf, utc_offset, 2299161.0, true)
  end
end
