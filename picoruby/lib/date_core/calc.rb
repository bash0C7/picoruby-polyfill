class Date
  include Comparable

  class Error < ArgumentError
  end

  MONTHNAMES = [nil, "January".freeze, "February".freeze, "March".freeze, "April".freeze, "May".freeze, "June".freeze,
                "July".freeze, "August".freeze, "September".freeze, "October".freeze, "November".freeze, "December".freeze].freeze
  ABBR_MONTHNAMES = [nil, "Jan".freeze, "Feb".freeze, "Mar".freeze, "Apr".freeze, "May".freeze, "Jun".freeze,
                     "Jul".freeze, "Aug".freeze, "Sep".freeze, "Oct".freeze, "Nov".freeze, "Dec".freeze].freeze
  DAYNAMES = ["Sunday".freeze, "Monday".freeze, "Tuesday".freeze, "Wednesday".freeze, "Thursday".freeze,
              "Friday".freeze, "Saturday".freeze].freeze
  ABBR_DAYNAMES = ["Sun".freeze, "Mon".freeze, "Tue".freeze, "Wed".freeze, "Thu".freeze, "Fri".freeze, "Sat".freeze].freeze
  ITALY = 2299161
  ENGLAND = 2361222
  JULIAN = Float::INFINITY
  GREGORIAN = -Float::INFINITY

  module Calc
    INF = Float::INFINITY
    NS = 1_000_000_000
    DAY_NS = 86_400_000_000_000
    INT_MAX = 2_147_483_647
    INT_MIN = -2_147_483_648
    LEFT = 1
    CHCASE = 2
    LOWER = 4
    UPPER = 8
    LOCALE_O = 16
    LOCALE_E = 32
    COLONS = 64
    DAYS_RE = "sunday|monday|tuesday|wednesday|thursday|friday|saturday"
    MONTHS_RE = "january|february|march|april|may|june|july|august|september|october|november|december"
    ABBR_DAYS_RE = "sun|mon|tue|wed|thu|fri|sat"
    ABBR_MONTHS_RE = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"
    ABBR_DAYS = %w[sun mon tue wed thu fri sat].freeze
    ABBR_MONTHS = %w[jan feb mar apr may jun jul aug sep oct nov dec].freeze
    ZONES = {
      "ut" => 0, "gmt" => 0, "est" => -18000, "edt" => -14400, "cst" => -21600, "cdt" => -18000,
      "mst" => -25200, "mdt" => -21600, "pst" => -28800, "pdt" => -25200, "a" => 3600, "b" => 7200,
      "c" => 10800, "d" => 14400, "e" => 18000, "f" => 21600, "g" => 25200, "h" => 28800,
      "i" => 32400, "k" => 36000, "l" => 39600, "m" => 43200, "n" => -3600, "o" => -7200,
      "p" => -10800, "q" => -14400, "r" => -18000, "s" => -21600, "t" => -25200, "u" => -28800,
      "v" => -32400, "w" => -36000, "x" => -39600, "y" => -43200, "z" => 0, "utc" => 0,
      "wet" => 0, "at" => -7200, "brst" => -7200, "ndt" => -5400, "art" => -10800, "adt" => -10800,
      "brt" => -10800, "clst" => -10800, "nst" => -9000, "ast" => -14400, "clt" => -14400, "akdt" => -28800,
      "ydt" => -28800, "akst" => -32400, "hadt" => -32400, "hdt" => -32400, "yst" => -32400, "ahst" => -36000,
      "cat" => 7200, "hast" => -36000, "hst" => -36000, "nt" => -39600, "idlw" => -43200, "bst" => 3600,
      "cet" => 3600, "fwt" => 3600, "met" => 3600, "mewt" => 3600, "mez" => 3600, "swt" => 3600,
      "wat" => 3600, "west" => 3600, "cest" => 7200, "eet" => 7200, "fst" => 7200, "mest" => 7200,
      "mesz" => 7200, "sast" => 7200, "sst" => -39600, "bt" => 10800, "eat" => 10800, "eest" => 10800,
      "msk" => 10800, "msd" => 14400, "zp4" => 14400, "zp5" => 18000, "ist" => 19800, "zp6" => 21600,
      "wast" => 7200, "cct" => 23400, "sgt" => 28800, "wadt" => 28800, "jst" => 32400, "kst" => 32400,
      "east" => -21600, "gst" => 36000, "eadt" => 39600, "idle" => 43200, "nzst" => 43200, "nzt" => 43200,
      "nzdt" => 46800, "afghanistan" => 16200, "alaskan" => -32400, "arab" => 10800, "arabian" => 14400, "arabic" => 10800,
      "atlantic" => -14400, "aus central" => 34200, "aus eastern" => 36000, "azores" => -3600, "canada central" => -21600, "cape verde" => -3600,
      "caucasus" => 14400, "cen. australia" => 34200, "central america" => -21600, "central asia" => 21600, "central europe" => 3600, "central european" => 3600,
      "central pacific" => 39600, "central" => -21600, "china" => 28800, "dateline" => -43200, "e. africa" => 10800, "e. australia" => 36000,
      "e. europe" => 7200, "e. south america" => -10800, "eastern" => -18000, "egypt" => 7200, "ekaterinburg" => 18000, "fiji" => 43200,
      "fle" => 7200, "greenland" => -10800, "greenwich" => 0, "gtb" => 7200, "hawaiian" => -36000, "india" => 19800,
      "iran" => 12600, "jerusalem" => 7200, "korea" => 32400, "mexico" => -21600, "mid-atlantic" => -7200, "mountain" => -25200,
      "myanmar" => 23400, "n. central asia" => 21600, "nepal" => 20700, "new zealand" => 43200, "newfoundland" => -12600, "north asia east" => 28800,
      "north asia" => 25200, "pacific sa" => -14400, "pacific" => -28800, "romance" => 3600, "russian" => 10800, "sa eastern" => -10800,
      "sa pacific" => -18000, "sa western" => -14400, "samoa" => -39600, "se asia" => 25200, "malay peninsula" => 28800, "south africa" => 7200,
      "sri lanka" => 21600, "taipei" => 28800, "tasmania" => 36000, "tokyo" => 32400, "tonga" => 46800, "us eastern" => -18000,
      "us mountain" => -25200, "vladivostok" => 36000, "w. australia" => 28800, "w. central africa" => 3600, "w. europe" => 3600, "west asia" => 18000,
      "west pacific" => 36000, "yakutsk" => 32400, "acdt" => 37800, "acst" => 34200, "act" => -18000, "acwst" => 31500,
      "aedt" => 39600, "aest" => 36000, "aft" => 16200, "almt" => 21600, "anast" => 43200, "anat" => 43200,
      "aoe" => -43200, "aqtt" => 18000, "awdt" => 32400, "awst" => 28800, "azost" => 0, "azot" => -3600,
      "azst" => 18000, "azt" => 14400, "bnt" => 28800, "bot" => -14400, "btt" => 21600, "cast" => 28800,
      "chadt" => 49500, "chast" => 45900, "chost" => 32400, "chot" => 28800, "chst" => 36000, "chut" => 36000,
      "cidst" => -14400, "cist" => -18000, "ckt" => -36000, "cot" => -18000, "cvt" => -3600, "cxt" => 25200,
      "davt" => 25200, "ddut" => 36000, "easst" => -18000, "ect" => -18000, "egst" => 0, "egt" => -3600,
      "fet" => 10800, "fjst" => 46800, "fjt" => 43200, "fkst" => -10800, "fkt" => -14400, "fnt" => -7200,
      "galt" => -21600, "gamt" => -32400, "get" => 14400, "gft" => -10800, "gilt" => 43200, "gyt" => -14400,
      "hkt" => 28800, "hovst" => 28800, "hovt" => 25200, "ict" => 25200, "idt" => 10800, "iot" => 21600,
      "irdt" => 16200, "irkst" => 32400, "irkt" => 28800, "irst" => 12600, "kgt" => 21600, "kost" => 39600,
      "krast" => 28800, "krat" => 25200, "kuyt" => 14400, "lhdt" => 39600, "lhst" => 37800, "lint" => 50400,
      "magst" => 43200, "magt" => 39600, "mart" => -30600, "mawt" => 18000, "mht" => 43200, "mmt" => 23400,
      "mut" => 14400, "mvt" => 18000, "myt" => 28800, "nct" => 39600, "nfdt" => 43200, "nft" => 39600,
      "novst" => 25200, "novt" => 25200, "npt" => 20700, "nrt" => 43200, "nut" => -39600, "omsst" => 25200,
      "omst" => 21600, "orat" => 18000, "pet" => -18000, "petst" => 43200, "pett" => 43200, "pgt" => 36000,
      "phot" => 46800, "pht" => 28800, "pkt" => 18000, "pmdt" => -7200, "pmst" => -10800, "pont" => 39600,
      "pwt" => 32400, "pyst" => -10800, "qyzt" => 21600, "ret" => 14400, "rott" => -10800, "sakt" => 39600,
      "samt" => 14400, "sbt" => 39600, "sct" => 14400, "sret" => 39600, "srt" => -10800, "syot" => 10800,
      "taht" => -36000, "tft" => 18000, "tjt" => 18000, "tkt" => 46800, "tlt" => 32400, "tmt" => 18000,
      "tost" => 50400, "tot" => 46800, "trt" => 10800, "tvt" => 43200, "ulast" => 32400, "ulat" => 28800,
      "uyst" => -7200, "uyt" => -10800, "uzt" => 18000, "vet" => -14400, "vlast" => 39600, "vlat" => 36000,
      "vost" => 21600, "vut" => 39600, "wakt" => 43200, "warst" => -10800, "wft" => 43200, "wgst" => -3600,
      "wgt" => -7200, "wib" => 25200, "wit" => 32400, "wita" => 28800, "wt" => 0, "yakst" => 36000,
      "yakt" => 32400, "yapt" => 36000, "yekst" => 21600, "yekt" => 18000
    }.freeze
    REGEXPS = {}

    def self.re(key, source, icase)
      REGEXPS[key] ||= (icase ? Regexp.new(source, Regexp::IGNORECASE) : Regexp.new(source))
    end

    def self.argc!(n, min, max)
      return if n >= min && (max < 0 || n <= max)
      expected = if max < 0
                   "#{min}+"
                 elsif min == max
                   min.to_s
                 else
                   "#{min}..#{max}"
                 end
      raise ArgumentError, "wrong number of arguments (given #{n}, expected #{expected})"
    end

    def self.type_name(x)
      if x.nil?
        "nil"
      elsif x == true
        "true"
      elsif x == false
        "false"
      else
        x.class.to_s
      end
    end

    def self.string_value(x)
      return x if x.is_a?(String)
      return x.to_str if x.respond_to?(:to_str)
      raise TypeError, "no implicit conversion of #{type_name(x)} into String"
    end

    def self.check_numeric(x, field)
      raise TypeError, "invalid #{field} (not numeric)" unless x.is_a?(Numeric)
    end

    def self.expect_numeric(x)
      raise TypeError, "expected numeric" unless x.is_a?(Numeric)
    end

    def self.float_domain(x)
      raise FloatDomainError, (x.nan? ? "NaN" : (x > 0 ? "Infinity" : "-Infinity")) if x.nan? || x.infinite?
    end

    def self.num2int(x)
      if x.is_a?(Integer)
        v = x
      elsif x.is_a?(Float)
        float_domain(x)
        v = x.to_i
      elsif x.nil?
        raise TypeError, "no implicit conversion from nil to integer"
      elsif x.is_a?(Numeric)
        v = x.to_i
      else
        raise TypeError, "no implicit conversion of #{type_name(x)} into Integer"
      end
      raise RangeError, "integer #{v} too big to convert to 'int'" if v > INT_MAX
      raise RangeError, "integer #{v} too small to convert to 'int'" if v < INT_MIN
      v
    end

    def self.num2dbl(x)
      if x.is_a?(Float)
        x
      elsif x.is_a?(Numeric)
        x.to_f
      elsif x.nil?
        raise TypeError, "no implicit conversion to float from nil"
      elsif x == true
        raise TypeError, "no implicit conversion to float from true"
      elsif x == false
        raise TypeError, "no implicit conversion to float from false"
      elsif x.is_a?(String)
        raise TypeError, "no implicit conversion to float from string"
      else
        raise TypeError, "can't convert #{type_name(x)} into Float"
      end
    end

    def self.valid_start?(sg)
      return false if sg.nan?
      return true if sg.infinite?
      sg >= 2298874 && sg <= 2426355
    end

    def self.val2sg(v)
      sg = num2dbl(v)
      valid_start?(sg) ? sg : 2299161.0
    end

    def self.valid_sg(v)
      sg = num2dbl(v)
      valid_start?(sg) ? sg : 0.0
    end

    def self.canon(x)
      x.is_a?(Rational) && x.denominator == 1 ? x.numerator : x
    end

    def self.wholenum?(x)
      if x.is_a?(Integer)
        true
      elsif x.is_a?(Float)
        x.nan? ? false : (x.infinite? ? true : x.round == x)
      elsif x.is_a?(Rational)
        x.denominator == 1
      else
        false
      end
    end

    def self.to_integer(x)
      return x if x.is_a?(Integer)
      float_domain(x) if x.is_a?(Float)
      x.to_i
    end

    def self.frac_of(x, divisor)
      i = x.floor
      f = x - i
      f = f / divisor if divisor != 1
      [i, f]
    end

    def self.trunc_num(x, divisor)
      return [to_integer(x), 0] if wholenum?(x)
      float_domain(x) if x.is_a?(Float)
      frac_of(x, divisor)
    end

    def self.int_with_frac(x, argc, limit, fr2, divisor)
      r, fr = trunc_num(x, divisor)
      r = num2int(r)
      if fr != 0
        raise Date::Error, "invalid fraction" if limit && argc > limit
        fr2 = fr
      end
      [r, fr2]
    end

    def self.num_with_frac(x, argc, limit, fr2)
      r, fr = trunc_num(x, 1)
      if fr != 0
        raise Date::Error, "invalid fraction" if limit && argc > limit
        fr2 = fr
      end
      [r, fr2]
    end

    def self.year_int(y)
      y.is_a?(Integer) ? y : (y.is_a?(Float) ? (float_domain(y); y.to_i) : y.to_i)
    end

    def self.ns_to_day(n)
      n.is_a?(Integer) ? Rational(n, DAY_NS) : n / DAY_NS
    end

    def self.ns_to_sec(n)
      n.is_a?(Integer) ? Rational(n, NS) : n / NS
    end

    def self.day_ratio(days, df, sf)
      return Rational(days * 86400 + df, 86400) if sf == 0
      base = (days * 86400 + df) * NS
      return Rational(base + sf, DAY_NS) if sf.is_a?(Integer)
      Rational(base, DAY_NS) + sf / DAY_NS
    end

    def self.ratio(num, den)
      num % den == 0 ? num / den : Rational(num, den)
    end

    def self.sec_to_ns(s)
      return s * NS if s.is_a?(Integer)
      ratio(s.numerator * NS, s.denominator)
    end

    def self.julian_leap?(y)
      y % 4 == 0
    end

    def self.gregorian_leap?(y)
      (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
    end

    MONTHTAB = [
      [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31],
      [0, 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    ].freeze

    def self.julian_last_day(y, m)
      MONTHTAB[julian_leap?(y) ? 1 : 0][m]
    end

    def self.gregorian_last_day(y, m)
      MONTHTAB[gregorian_leap?(y) ? 1 : 0][m]
    end

    def self.gjd(y, m, d)
      j = m < 3 ? 1 : 0
      y0 = y - j
      m0 = j == 1 ? m + 12 : m
      q1 = y0 / 100
      yc = (1461 * y0) / 4 - q1 + q1 / 4
      mc = (979 * m0 - 2919) / 32
      yc + mc + (d - 1) + 1721120
    end

    def self.gjd_to_civil(jd)
      r0 = jd - 1721120
      n1 = 4 * r0 + 3
      q1 = n1 / 146097
      r1 = (n1 % 146097) / 4
      n2 = 4 * r1 + 3
      u2 = 2939745 * n2
      q2 = u2 >> 32
      r2 = (u2 & 0xFFFFFFFF) / 2939745 / 4
      n3 = 2141 * r2 + 197913
      q3 = n3 >> 16
      r3 = (n3 & 0xFFFF) / 2141
      y0 = 100 * q1 + q2
      j = r2 >= 306 ? 1 : 0
      [y0 + j, j == 1 ? q3 - 12 : q3, r3 + 1]
    end

    def self.jjd(y, m, d)
      if m <= 2
        y -= 1
        m += 12
      end
      (1461 * (y + 4716)) / 4 + (306001 * (m + 1)) / 10000 + d - 1524
    end

    def self.jjd_to_civil(jd)
      b = jd + 1524
      c = (20 * b - 2442) / 7305
      d = (1461 * c) / 4
      e = ((b - d) * 10000) / 306001
      dom = b - d - (306001 * e) / 10000
      if e <= 13
        [c - 4716, e - 1, dom]
      else
        [c - 4715, e - 13, dom]
      end
    end

    def self.civil_to_jd(y, m, d, sg)
      g = gjd(y, m, d)
      g < sg ? jjd(y, m, d) : g
    end

    def self.jd_to_civil(jd, sg)
      jd < sg ? jjd_to_civil(jd) : gjd_to_civil(jd)
    end

    def self.valid_civil(y, m, d, sg)
      m += 13 if m < 0
      return nil if m < 1 || m > 12
      if d < 0
        ljd = find_ldom(y, m, sg)
        return nil unless ljd
        ry, rm, rd = jd_to_civil(ljd + d + 1, sg)
        return nil if ry != y || rm != m
        d = rd
      end
      jd = civil_to_jd(y, m, d, sg)
      ry, rm, rd = jd_to_civil(jd, sg)
      return nil if ry != y || rm != m || rd != d
      jd
    end

    def self.find_fdoy(y, sg)
      return gjd(y, 1, 1) if sg == -INF
      d = 1
      while d < 31
        jd = valid_civil(y, 1, d, sg)
        return jd if jd
        d += 1
      end
      nil
    end

    def self.find_ldoy(y, sg)
      return gjd(y, 12, 31) if sg == -INF
      i = 0
      while i < 30
        jd = valid_civil(y, 12, 31 - i, sg)
        return jd if jd
        i += 1
      end
      nil
    end

    def self.find_ldom(y, m, sg)
      return gjd(y, m, gregorian_last_day(y, m)) if sg == -INF
      i = 0
      while i < 30
        jd = valid_civil(y, m, 31 - i, sg)
        return jd if jd
        i += 1
      end
      nil
    end

    def self.ordinal_to_jd(y, d, sg)
      find_fdoy(y, sg) + d - 1
    end

    def self.jd_to_ordinal(jd, sg)
      ry, = jd_to_civil(jd, sg)
      [ry, jd - find_fdoy(ry, sg) + 1]
    end

    def self.valid_ordinal(y, d, sg)
      if d < 0
        ljd = find_ldoy(y, sg)
        return nil unless ljd
        ry2, rd2 = jd_to_ordinal(ljd + d + 1, sg)
        return nil if ry2 != y
        d = rd2
      end
      jd = ordinal_to_jd(y, d, sg)
      ry2, rd2 = jd_to_ordinal(jd, sg)
      return nil if ry2 != y || rd2 != d
      jd
    end

    def self.commercial_to_jd(y, w, d, sg)
      rjd2 = find_fdoy(y, sg) + 3
      (rjd2 - rjd2 % 7) + 7 * (w - 1) + (d - 1)
    end

    def self.jd_to_commercial(jd, sg)
      a, = jd_to_civil(jd - 3, sg)
      rjd2 = commercial_to_jd(a + 1, 1, 1, sg)
      if jd >= rjd2
        ry = a + 1
      else
        rjd2 = commercial_to_jd(a, 1, 1, sg)
        ry = a
      end
      rd = (jd + 1) % 7
      rd = 7 if rd == 0
      [ry, 1 + (jd - rjd2) / 7, rd]
    end

    def self.valid_commercial(y, w, d, sg)
      d += 8 if d < 0
      if w < 0
        return nil if w < -53
        rjd2 = commercial_to_jd(y + 1, 1, 1, sg)
        ry2, rw2, = jd_to_commercial(rjd2 + w * 7, sg)
        return nil if ry2 != y
        w = rw2
      else
        return nil if w < 1 || 53 < w
      end
      jd = commercial_to_jd(y, w, d, sg)
      ry2, rw, rd = jd_to_commercial(jd, sg)
      return nil if y != ry2 || w != rw || d != rd
      jd
    end

    def self.weeknum_to_jd(y, w, d, f, sg)
      rjd2 = find_fdoy(y, sg) + 6
      (rjd2 - ((rjd2 - f) + 1) % 7 - 7) + 7 * w + d
    end

    def self.jd_to_weeknum(jd, f, sg)
      ry, = jd_to_civil(jd, sg)
      rjd = find_fdoy(ry, sg) + 6
      j = jd - (rjd - ((rjd - f) + 1) % 7) + 7
      [ry, j / 7, j % 7]
    end

    def self.valid_weeknum(y, w, d, f, sg)
      d += 7 if d < 0
      if w < 0
        rjd2 = weeknum_to_jd(y + 1, 1, f, f, sg)
        ry2, rw2, = jd_to_weeknum(rjd2 + w * 7, f, sg)
        return nil if ry2 != y
        w = rw2
      end
      jd = weeknum_to_jd(y, w, d, f, sg)
      ry2, rw, rd = jd_to_weeknum(jd, f, sg)
      return nil if y != ry2 || w != rw || d != rd
      jd
    end

    def self.valid_time(h, min, s)
      h += 24 if h < 0
      min += 60 if min < 0
      s += 60 if s < 0
      return nil if h < 0 || h > 24 || min < 0 || min > 59 || s < 0 || s > 59 || (h == 24 && (min > 0 || s > 0))
      [h, min, s]
    end

    def self.offset_to_sec(vof)
      case vof
      when Integer
        return nil unless vof == -1 || vof == 0 || vof == 1
        vof * 86400
      when Float
        n = vof * 86400
        return nil if n < -86400 || n > 86400
        n.round
      when String
        vs = zone_to_diff(vof)
        return nil unless vs.is_a?(Integer)
        return nil if vs < -86400 || vs > 86400
        vs
      else
        expect_numeric(vof)
        vs = vof.to_r * 86400
        n = vs.denominator == 1 ? vs.numerator : vs.round
        return nil if n < -86400 || n > 86400
        n
      end
    end

    def self.val2off(vof)
      offset_to_sec(vof) || 0
    end

    def self.build(klass, jd, df, sf, of, sg, cx)
      o = klass.allocate
      o.__send__(:_set, jd, df, sf, of, sg, cx)
      o
    end

    def self.build_local(klass, ljd, ldf, sf, of, sg, cx)
      jd = ljd
      df = ldf - of
      if df < 0
        jd -= 1
        df += 86400
      elsif df >= 86400
        jd += 1
        df -= 86400
      end
      build(klass, jd, df, sf, of, sg, cx)
    end

    def self.digit?(c)
      !c.nil? && c >= "0" && c <= "9"
    end

    def self.space?(c)
      c == " " || c == "\t" || c == "\n" || c == "\v" || c == "\f" || c == "\r"
    end

    def self.alpha?(c)
      !c.nil? && ((c >= "a" && c <= "z") || (c >= "A" && c <= "Z"))
    end

    def self.sign?(c)
      c == "-" || c == "+"
    end

    def self.digit_span(s, i)
      n = 0
      n += 1 while digit?(s[i + n])
      n
    end

    def self.str2num(s)
      s.to_i
    end

    def self.day_num(s)
      d = s[0, 3].downcase
      i = ABBR_DAYS.index(d)
      i ? i : ABBR_DAYS.size
    end

    def self.mon_num(s)
      d = s[0, 3].downcase
      i = ABBR_MONTHS.index(d)
      (i ? i : ABBR_MONTHS.size) + 1
    end

    def self.str_end_with_word(s, l, w)
      n = w.size
      return 0 if l <= n || !space?(s[l - n - 1])
      return 0 if s[l - n, n].downcase != w
      n += 1
      n += 1 while l > n && space?(s[l - n - 1])
      n
    end

    def self.shrunk(s, l)
      out = +""
      sp = false
      i = 0
      while i < l
        c = s[i]
        if space?(c)
          sp = true
        else
          out << " " if sp
          sp = false
          out << c
        end
        i += 1
      end
      out
    end

    def self.zone_to_diff(str)
      s = str
      l = s.size
      dst = false
      w = str_end_with_word(s, l, "time")
      if w > 0
        wtime = w
        l -= w
        w = str_end_with_word(s, l, "standard")
        if w > 0
          l -= w
        else
          w = str_end_with_word(s, l, "daylight")
          if w > 0
            l -= w
            dst = true
          else
            l += wtime
          end
        end
      else
        w = str_end_with_word(s, l, "dst")
        if w > 0
          l -= w
          dst = true
        end
      end
      sh = shrunk(s, l)
      zn = sh.size < l ? sh : s[0, l]
      if zn.size > 0 && zn.size <= 17
        z = ZONES[zn.downcase]
        if z
          z += 3600 if dst
          return z
        end
      end
      p = 0
      sign = false
      hour = 0
      min = 0
      sec = 0
      if l > 3 && (s[0, 3].downcase == "gmt" || s[0, 3].downcase == "utc")
        s = s[3, s.size - 3]
        l -= 3
      end
      if sign?(s[0])
        sign = s[0] == "-"
        s = s[1, s.size - 1]
        l -= 1
        n = digit_span(s, 0)
        hour = s[0, n].to_i
        p = n
        if s[p] == ":"
          return nil if hour < 0 || hour > 23
          p += 1
          n = digit_span(s, p)
          min = s[p, n].to_i
          p += n
          return nil if min < 0 || min > 59
          if s[p] == ":"
            p += 1
            n = digit_span(s, p)
            sec = s[p, n].to_i
            p += n
            return nil if sec < 0 || sec > 59
          end
        elsif s[p] == "," || s[p] == "."
          return nil if hour < 0 || hour > 23
          p += 1
          n = l - p
          n = 7 if n > 7
          k = 0
          k += 1 while k < n && digit?(s[p + k])
          n = k
          sec = n > 0 ? s[p, n].to_i : 0
          p += n
          if p < l && s[p] >= ((sec & 1) == 1 ? "5" : "6") && s[p] <= "9"
            sec += 1
          end
          sec *= 36
          if sign
            hour = -hour
            sec = -sec
          end
          if n <= 2
            sec *= 10 if n == 1
            return sec + hour * 3600
          else
            denom = 10**(n - 2)
            offset = Rational(sec, denom) + hour * 3600
            offset = offset.numerator if offset.denominator == 1
            return offset
          end
        elsif l > 2
          k = 2 - l % 2
          hour = s[0, k].to_i
          min = s[k, 2].to_i if l >= 3
          sec = s[k + 2, 2].to_i if l >= 5
          return nil if hour > 23 || min > 59 || sec > 59
        end
        sec += min * 60 + hour * 3600
        sec = -sec if sign
        return sec
      end
      nil
    end

    def self.strftime_top(d, fmt)
      out = strftime(d, fmt)
      cap = 1024
      cap *= 2 while cap < 1024 * fmt.bytesize
      raise Errno::ERANGE, fmt if out.bytesize >= cap
      out
    end

    def self.strftime(d, fmt)
      out = +""
      n = fmt.size
      i = 0
      while i < n
        ch = fmt[i]
        if ch != "%"
          out << ch
          i += 1
          next
        end
        s, i = directive(d, fmt, i)
        out << s
      end
      out
    end

    def self.unknown_directive(fmt, sp, p)
      [fmt[sp, p - sp + 1], p + 1]
    end

    def self.pad_string(s, precision, flags, padding)
      if flags & LEFT == 0 && precision > s.size
        s = (padding || " ") * (precision - s.size) + s
      end
      if flags & UPPER != 0 && flags & LOWER == 0
        s = s.upcase
      elsif flags & LOWER != 0 && flags & UPPER == 0
        s = s.downcase
      end
      s
    end

    def self.fmt_int(def_pad, def_prec, val, precision, flags, padding)
      precision = def_prec if precision <= 0
      precision = 1 if flags & LEFT != 0
      if padding == "0" || (padding.nil? && def_pad == "0")
        format("%0*d", precision, val)
      else
        format("%*d", precision, val)
      end
    end

    def self.composite(d, sub, precision, flags, padding)
      s = strftime(d, sub)
      s = s.upcase if flags & UPPER != 0
      if flags & LEFT == 0 && precision > s.size
        s = (padding || " ") * (precision - s.size) + s
      end
      s
    end

    def self.directive(d, fmt, sp)
      precision = -1
      flags = 0
      padding = nil
      colons = 0
      p = sp
      while true
        p += 1
        c = fmt[p]
        case c
        when nil
          p -= 1
          return unknown_directive(fmt, sp, p)
        when "A", "a"
          if flags & CHCASE != 0
            flags &= ~(LOWER | CHCASE)
            flags |= UPPER
          end
          wday = d.wday
          s = c == "A" ? Date::DAYNAMES[wday] : Date::ABBR_DAYNAMES[wday]
          return [pad_string(s, precision, flags, padding), p + 1]
        when "B", "b", "h"
          if flags & CHCASE != 0
            flags &= ~(LOWER | CHCASE)
            flags |= UPPER
          end
          mon = d.mon
          s = c == "B" ? Date::MONTHNAMES[mon] : Date::ABBR_MONTHNAMES[mon]
          return [pad_string(s, precision, flags, padding), p + 1]
        when "C"
          return [fmt_int("0", 2, d.year / 100, precision, flags, padding), p + 1]
        when "c"
          return [composite(d, "%a %b %e %H:%M:%S %Y", precision, flags, padding), p + 1]
        when "D", "x"
          return [composite(d, "%m/%d/%y", precision, flags, padding), p + 1]
        when "d", "e"
          return [fmt_int(c == "d" ? "0" : " ", 2, d.mday, precision, flags, padding), p + 1]
        when "F"
          return [composite(d, "%Y-%m-%d", precision, flags, padding), p + 1]
        when "G", "Y"
          y = c == "G" ? d.cwyear : d.year
          return [fmt_int("0", y >= 0 ? 4 : 5, y, precision, flags, padding), p + 1]
        when "g", "y"
          y = c == "g" ? d.cwyear : d.year
          return [fmt_int("0", 2, y % 100, precision, flags, padding), p + 1]
        when "H", "k"
          return [fmt_int(c == "H" ? "0" : " ", 2, d.__send__(:hour), precision, flags, padding), p + 1]
        when "I", "l"
          v = d.__send__(:hour)
          if v == 0
            v = 12
          elsif v > 12
            v -= 12
          end
          return [fmt_int(c == "I" ? "0" : " ", 2, v, precision, flags, padding), p + 1]
        when "j"
          return [fmt_int("0", 3, d.yday, precision, flags, padding), p + 1]
        when "L", "N"
          w = c == "L" ? 3 : 9
          precision = w if precision <= 0
          sf = d.__send__(:sf_ns)
          return [format("%0*d", precision, (sf * (10**precision) / NS).floor), p + 1]
        when "M"
          return [fmt_int("0", 2, d.__send__(:minute), precision, flags, padding), p + 1]
        when "m"
          return [fmt_int("0", 2, d.mon, precision, flags, padding), p + 1]
        when "n", "t"
          s = c == "n" ? "\n" : "\t"
          if flags & LEFT == 0 && precision > 1
            s = (padding || " ") * (precision - 1) + s
          end
          return [s, p + 1]
        when "P", "p"
          if (c == "p" && flags & CHCASE != 0) || (c == "P" && flags & (CHCASE | UPPER) == 0)
            flags &= ~(UPPER | CHCASE)
            flags |= LOWER
          end
          s = d.__send__(:hour) < 12 ? "AM" : "PM"
          return [pad_string(s, precision, flags, padding), p + 1]
        when "Q"
          return [fmt_int("0", 1, d.__send__(:tmx_msecs), precision, flags, padding), p + 1]
        when "R"
          return [composite(d, "%H:%M", precision, flags, padding), p + 1]
        when "r"
          return [composite(d, "%I:%M:%S %p", precision, flags, padding), p + 1]
        when "S"
          return [fmt_int("0", 2, d.__send__(:second), precision, flags, padding), p + 1]
        when "s"
          return [fmt_int("0", 1, d.__send__(:tmx_secs), precision, flags, padding), p + 1]
        when "T", "X"
          return [composite(d, "%H:%M:%S", precision, flags, padding), p + 1]
        when "U", "W"
          v = d.__send__(:wnum, c == "U" ? 0 : 1)
          return [fmt_int("0", 2, v, precision, flags, padding), p + 1]
        when "u"
          return [fmt_int("0", 1, d.cwday, precision, flags, padding), p + 1]
        when "V"
          return [fmt_int("0", 2, d.cweek, precision, flags, padding), p + 1]
        when "v"
          return [composite(d, "%e-%^b-%Y", precision, flags, padding), p + 1]
        when "w"
          return [fmt_int("0", 1, d.wday, precision, flags, padding), p + 1]
        when "Z"
          if flags & CHCASE != 0
            flags &= ~(UPPER | CHCASE)
            flags |= LOWER
          end
          return [pad_string(d.__send__(:zone_string), precision, flags, padding), p + 1]
        when "z"
          off = d.__send__(:offset_seconds)
          aoff = off < 0 ? -off : off
          hl = (aoff / 3600) < 10 ? 1 : 2
          hw = 2
          hw = 1 if flags & LEFT != 0 && hl == 1
          case colons
          when 0
            precision = precision <= (3 + hw) ? hw : precision - 3
          when 1
            precision = precision <= (4 + hw) ? hw : precision - 4
          when 2
            precision = precision <= (7 + hw) ? hw : precision - 7
          when 3
            if aoff % 3600 == 0
              precision = precision <= (1 + hw) ? hw : precision - 1
            elsif aoff % 60 == 0
              precision = precision <= (4 + hw) ? hw : precision - 4
            else
              precision = precision <= (7 + hw) ? hw : precision - 7
            end
          else
            p -= 1
            return unknown_directive(fmt, sp, p)
          end
          s = +""
          if padding == " " && precision > hl
            s << " " * (precision - hl)
            precision = hl
          end
          if off < 0
            off = -off
            s << "-"
          else
            s << "+"
          end
          s << (off / 3600).to_s.rjust(precision, "0")
          off = off % 3600
          if colons == 3 && off == 0
            return [s, p + 1]
          end
          s << ":" if 1 <= colons
          s << format("%02d", off / 60)
          off = off % 60
          if colons == 3 && off == 0
            return [s, p + 1]
          end
          if 2 <= colons
            s << ":"
            s << format("%02d", off)
          end
          return [s, p + 1]
        when "+"
          return [composite(d, "%a %b %e %H:%M:%S %Z %Y", precision, flags, padding), p + 1]
        when "E"
          flags |= LOCALE_E
          nx = fmt[p + 1]
          next if nx && "cCxXyY".include?(nx)
          return unknown_directive(fmt, sp, p)
        when "O"
          flags |= LOCALE_O
          nx = fmt[p + 1]
          next if nx && "deHkIlmMSuUVwWy".include?(nx)
          return unknown_directive(fmt, sp, p)
        when ":"
          flags |= COLONS
          l = 0
          l += 1 while fmt[p + l] == ":"
          if fmt[p + l] == "z"
            colons = l
            p += l - 1
            next
          end
          return unknown_directive(fmt, sp, p)
        when "_", "-", "^", "#"
          return unknown_directive(fmt, sp, p) if precision > 0 || flags & (LOCALE_E | LOCALE_O | COLONS) != 0
          if c == "_"
            padding = " "
          elsif c == "-"
            flags |= LEFT
          elsif c == "^"
            flags |= UPPER
          else
            flags |= CHCASE
          end
        when "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"
          if c == "0"
            return unknown_directive(fmt, sp, p) if precision > 0 || flags & (LOCALE_E | LOCALE_O | COLONS) != 0
            padding = "0"
          end
          e = p
          e += 1 while digit?(fmt[e])
          precision = fmt[p, e - p].to_i
          raise Errno::ERANGE, fmt if precision > 2048 * fmt.bytesize
          p = e - 1
        when "%"
          s = "%"
          if flags & LEFT == 0 && precision > 1
            s = (padding || " ") * (precision - 1) + s
          end
          return [s, p + 1]
        else
          return unknown_directive(fmt, sp, p)
        end
      end
    end

    def self.read_digits(str, si, width)
      slen = str.size
      l = 0
      while si + l < slen && digit?(str[si + l])
        l += 1
        break if l == width
      end
      return nil if l == 0
      [str[si, l].to_i, l]
    end

    def self.num_pattern?(fmt, i)
      c = fmt[i]
      return false if c.nil?
      return true if digit?(c)
      if c == "%"
        i += 1
        c = fmt[i]
        if c == "E" || c == "O"
          i += 1
          c = fmt[i]
        end
        return true if c && ("CDdeFGgHIjkLlMmNQRrSsTUuVvWwXxYy".include?(c) || digit?(c))
      end
      false
    end

    def self.valid_range?(v, a, b)
      v >= a && v <= b
    end

    def self.head_match?(str, si, name, len)
      str.size - si >= len && str[si, len].downcase == name[0, len].downcase
    end

    def self.zone_pattern
      re(:strptime_zone, "\\A(" \
        "(?:gmt|utc?)?[-+]\\d+(?:[,.:]\\d+(?::\\d+)?)?" \
        "|(?-i:[[:alpha:].\\s]+)(?:standard|daylight)\\s+time\\b" \
        "|(?-i:[[:alpha:]]+)(?:\\s+dst)?\\b" \
        ")", true)
    end

    def self.strptime_internal(str, si, fmt, hash)
      slen = str.size
      flen = fmt.size
      fi = 0
      while fi < flen
        fc = fmt[fi]
        if space?(fc)
          si += 1 while si < slen && space?(str[si])
          fi += 1
          fi += 1 while fi < flen && space?(fmt[fi])
          next
        end
        return nil if si >= slen
        if fc != "%"
          return nil if str[si] != fc
          si += 1
          fi += 1
          next
        end
        fi += 1
        c = fmt[fi]
        if c == "E"
          nx = fmt[fi + 1]
          if nx && "cCxXyY".include?(nx)
            fi += 1
            c = fmt[fi]
          else
            fi -= 1
            return nil if str[si] != fmt[fi]
            si += 1
            fi += 1
            next
          end
        elsif c == "O"
          nx = fmt[fi + 1]
          if nx && "deHImMSuUVwWy".include?(nx)
            fi += 1
            c = fmt[fi]
          else
            fi -= 1
            return nil if str[si] != fmt[fi]
            si += 1
            fi += 1
            next
          end
        elsif c == ":"
          i = 1
          i += 1 while i < 3 && fi + i < flen && fmt[fi + i] == ":"
          return nil unless fmt[fi + i] == "z"
          fi += i
          c = "z"
        end
        case c
        when "A", "a"
          found = false
          Date::DAYNAMES.each_with_index do |name, i|
            if head_match?(str, si, name, name.size)
              si += name.size
              hash[:wday] = i
              found = true
              break
            elsif head_match?(str, si, name, 3)
              si += 3
              hash[:wday] = i
              found = true
              break
            end
          end
          return nil unless found
        when "B", "b", "h"
          found = false
          Date::MONTHNAMES.each_with_index do |name, i|
            next if name.nil?
            if head_match?(str, si, name, name.size)
              si += name.size
              hash[:mon] = i
              found = true
              break
            elsif head_match?(str, si, name, 3)
              si += 3
              hash[:mon] = i
              found = true
              break
            end
          end
          return nil unless found
        when "C"
          r = num_pattern?(fmt, fi + 1) ? read_digits(str, si, 2) : read_digits(str, si, -1)
          return nil unless r
          hash[:_cent] = r[0]
          si += r[1]
        when "c"
          si = strptime_internal(str, si, "%a %b %e %H:%M:%S %Y", hash)
          return nil unless si
        when "D", "x"
          si = strptime_internal(str, si, "%m/%d/%y", hash)
          return nil unless si
        when "d", "e"
          if str[si] == " "
            si += 1
            r = read_digits(str, si, 1)
          else
            r = read_digits(str, si, 2)
          end
          return nil unless r
          return nil unless valid_range?(r[0], 1, 31)
          hash[:mday] = r[0]
          si += r[1]
        when "F"
          si = strptime_internal(str, si, "%Y-%m-%d", hash)
          return nil unless si
        when "G"
          r = num_pattern?(fmt, fi + 1) ? read_digits(str, si, 4) : read_digits(str, si, -1)
          return nil unless r
          hash[:cwyear] = r[0]
          si += r[1]
        when "g"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 0, 99)
          hash[:cwyear] = r[0]
          si += r[1]
          hash[:_cent] = (r[0] >= 69 ? 19 : 20) if hash[:_cent].nil?
        when "H", "k"
          if str[si] == " "
            si += 1
            r = read_digits(str, si, 1)
          else
            r = read_digits(str, si, 2)
          end
          return nil unless r
          return nil unless valid_range?(r[0], 0, 24)
          hash[:hour] = r[0]
          si += r[1]
        when "I", "l"
          if str[si] == " "
            si += 1
            r = read_digits(str, si, 1)
          else
            r = read_digits(str, si, 2)
          end
          return nil unless r
          return nil unless valid_range?(r[0], 1, 12)
          hash[:hour] = r[0]
          si += r[1]
        when "j"
          r = read_digits(str, si, 3)
          return nil unless r
          return nil unless valid_range?(r[0], 1, 366)
          hash[:yday] = r[0]
          si += r[1]
        when "L", "N"
          sign = 1
          if sign?(str[si])
            sign = -1 if str[si] == "-"
            si += 1
          end
          osi = si
          r = num_pattern?(fmt, fi + 1) ? read_digits(str, si, c == "L" ? 3 : 9) : read_digits(str, si, -1)
          return nil unless r
          si += r[1]
          n = r[0]
          n = -n if sign == -1
          hash[:sec_fraction] = Rational(n, 10**(si - osi))
        when "M"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 0, 59)
          hash[:min] = r[0]
          si += r[1]
        when "m"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 1, 12)
          hash[:mon] = r[0]
          si += r[1]
        when "n", "t"
          si = strptime_internal(str, si, " ", hash)
          return nil unless si
        when "P", "p"
          return nil if slen - si < 2
          ch = str[si]
          hour = (ch == "P" || ch == "p") ? 12 : 0
          return nil if hour == 0 && !(ch == "A" || ch == "a")
          ch = str[si + 1]
          if ch == "."
            return nil if slen - si < 4 || str[si + 3] != "."
            si += 2
            ch = str[si]
          end
          return nil unless ch == "M" || ch == "m"
          si += 2
          hash[:_merid] = hour
        when "Q"
          sign = 1
          if str[si] == "-"
            sign = -1
            si += 1
          end
          r = read_digits(str, si, -1)
          return nil unless r
          si += r[1]
          n = r[0]
          n = -n if sign == -1
          hash[:seconds] = Rational(n, 1000)
        when "R"
          si = strptime_internal(str, si, "%H:%M", hash)
          return nil unless si
        when "r"
          si = strptime_internal(str, si, "%I:%M:%S %p", hash)
          return nil unless si
        when "S"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 0, 60)
          hash[:sec] = r[0]
          si += r[1]
        when "s"
          sign = 1
          if str[si] == "-"
            sign = -1
            si += 1
          end
          r = read_digits(str, si, -1)
          return nil unless r
          si += r[1]
          n = r[0]
          n = -n if sign == -1
          hash[:seconds] = n
        when "T", "X"
          si = strptime_internal(str, si, "%H:%M:%S", hash)
          return nil unless si
        when "U", "W"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 0, 53)
          hash[c == "U" ? :wnum0 : :wnum1] = r[0]
          si += r[1]
        when "u"
          r = read_digits(str, si, 1)
          return nil unless r
          return nil unless valid_range?(r[0], 1, 7)
          hash[:cwday] = r[0]
          si += r[1]
        when "V"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 1, 53)
          hash[:cweek] = r[0]
          si += r[1]
        when "v"
          si = strptime_internal(str, si, "%e-%b-%Y", hash)
          return nil unless si
        when "w"
          r = read_digits(str, si, 1)
          return nil unless r
          return nil unless valid_range?(r[0], 0, 6)
          hash[:wday] = r[0]
          si += r[1]
        when "Y"
          sign = 1
          if sign?(str[si])
            sign = -1 if str[si] == "-"
            si += 1
          end
          r = num_pattern?(fmt, fi + 1) ? read_digits(str, si, 4) : read_digits(str, si, -1)
          return nil unless r
          si += r[1]
          n = r[0]
          n = -n if sign == -1
          hash[:year] = n
        when "y"
          r = read_digits(str, si, 2)
          return nil unless r
          return nil unless valid_range?(r[0], 0, 99)
          hash[:year] = r[0]
          si += r[1]
          hash[:_cent] = (r[0] >= 69 ? 19 : 20) if hash[:_cent].nil?
        when "Z", "z"
          m = zone_pattern.match(str[si, slen - si])
          return nil unless m
          s = m[1]
          o = zone_to_diff(s)
          si += s.size
          hash[:zone] = s
          hash[:offset] = o
        when "%"
          return nil if str[si] != "%"
          si += 1
        when "+"
          si = strptime_internal(str, si, "%a %b %e %H:%M:%S %Z %Y", hash)
          return nil unless si
        else
          return nil if str[si] != "%"
          si += 1
          if fi < flen
            return nil if si >= slen || str[si] != fmt[fi]
            si += 1
          end
        end
        fi += 1
      end
      si
    end

    def self.strptime(str, fmt)
      hash = {}
      si = strptime_internal(str, 0, fmt, hash)
      return nil unless si
      slen = str.size
      hash[:leftover] = str[si, slen - si] if slen > si
      cent = hash.delete(:_cent)
      if cent
        y = hash[:cwyear]
        hash[:cwyear] = y + cent * 100 if y
        y = hash[:year]
        hash[:year] = y + cent * 100 if y
      end
      merid = hash.delete(:_merid)
      if merid
        hour = hash[:hour]
        hash[:hour] = hour % 12 + merid if hour
      end
      hash
    end

    def self.subx(str, pat)
      m = pat.match(str)
      return false unless m
      be = m.begin(0)
      en = m.end(0)
      str[be, en - be] = " "
      yield m
      true
    end

    def self.match_cb(str, pat)
      m = pat.match(str)
      return false unless m
      yield m
      true
    end

    def self.s3e(hash, y, m, d, bc)
      c = nil
      m = m.to_s unless m.is_a?(String)
      if y && m && d.nil?
        y, m, d = nil, y, m
      end
      if y.nil?
        if d && d.size > 2
          y = d
          d = nil
        end
        if d && d.size > 0 && d[0] == "'"
          y = d
          d = nil
        end
      end
      if y
        s = 0
        ep = y.size
        s += 1 while s < ep && !sign?(y[s]) && !digit?(y[s])
        if s < ep
          bp = s
          s += 1 if sign?(y[s])
          l = digit_span(y, s)
          ep2 = s + l
          if ep2 < y.size
            ny = d
            nd = y[bp, ep2 - bp]
            y = ny
            d = nd
          end
        end
      end
      if m
        if m[0] == "'" || m.size > 2
          y, m, d = m, d, y
        end
      end
      if d
        if d[0] == "'" || d.size > 2
          y, d = d, y
        end
      end
      if y
        s = 0
        ep = y.size
        s += 1 while s < ep && !sign?(y[s]) && !digit?(y[s])
        if s < ep
          bp = s
          sign = false
          if sign?(y[s])
            s += 1
            sign = true
          end
          c = false if sign
          l = digit_span(y, s)
          ep2 = s + l
          c = false if l > 2
          hash[:year] = y[bp, ep2 - bp].to_i
        end
      end
      hash[:_bc] = true if bc
      if m
        s = 0
        ep = m.size
        s += 1 while s < ep && !digit?(m[s])
        if s < ep
          l = digit_span(m, s)
          hash[:mon] = m[s, l].to_i
        end
      end
      if d
        s = 0
        ep = d.size
        s += 1 while s < ep && !digit?(d[s])
        if s < ep
          l = digit_span(d, s)
          hash[:mday] = d[s, l].to_i
        end
      end
      hash[:_comp] = c unless c.nil?
    end

    def self.parse_day(str, hash)
      pat = re(:day, "\\b(" + ABBR_DAYS_RE + ")[^-/\\d\\s]*", true)
      subx(str, pat) { |m| hash[:wday] = day_num(m[1]) }
    end

    def self.parse_time2(m, hash)
      h = m[1].to_i
      min = m[2]
      min = min.to_i if min
      s = m[3]
      s = s.to_i if s
      f = m[4]
      f = Rational(f.to_i, 10**f.size) if f
      p = m[5]
      if p
        ih = h % 12
        ih += 12 if p[0] == "P" || p[0] == "p"
        h = ih
      end
      hash[:hour] = h
      hash[:min] = min if min
      hash[:sec] = s if s
      hash[:sec_fraction] = f if f
    end

    def self.parse_time(str, hash)
      pat = re(:time, "(" \
        "(?<!\\d)\\d+\\s*" \
        "(?:" \
        "(?:" \
        ":\\s*\\d+" \
        "(?:" \
        "\\s*:\\s*\\d+(?:[,.]\\d*)?" \
        ")?" \
        "|" \
        "h(?:\\s*\\d+m?(?:\\s*\\d+s?)?)?" \
        ")" \
        "(?:" \
        "\\s*" \
        "[ap](?:m\\b|\\.m\\.)" \
        ")?" \
        "|" \
        "[ap](?:m\\b|\\.m\\.)" \
        ")" \
        ")" \
        "(?:" \
        "\\s*" \
        "(" \
        "(?:gmt|utc?)?[-+]\\d+(?:[,.:]\\d+(?::\\d+)?)?" \
        "|" \
        "(?-i:[[:alpha:].\\s]+)(?:standard|daylight)\\stime\\b" \
        "|" \
        "(?-i:[[:alpha:]]+)(?:\\sdst)?\\b" \
        ")" \
        ")?", true)
      subx(str, pat) do |m|
        s1 = m[1]
        s2 = m[2]
        hash[:zone] = s2 if s2
        pat2 = re(:time_cb, "\\A(\\d+)h?" \
          "(?:\\s*:?\\s*(\\d+)m?" \
          "(?:" \
          "\\s*:?\\s*(\\d+)(?:[,.](\\d+))?s?" \
          ")?" \
          ")?" \
          "(?:\\s*([ap])(?:m\\b|\\.m\\.))?", true)
        m2 = pat2.match(s1)
        parse_time2(m2, hash) if m2
      end
    end

    def self.parse_eu(str, hash)
      pat = re(:eu, "('?(?<!\\d)\\d+)[^-\\d\\s]*" \
        "\\s*" \
        "(" + ABBR_MONTHS_RE + ")[^-\\d\\s']*" \
        "(?:" \
        "\\s*" \
        "(?:" \
        "\\b" \
        "(c(?:e|\\.e\\.)|b(?:ce|\\.c\\.e\\.)|a(?:d|\\.d\\.)|b(?:c|\\.c\\.))" \
        "(?!(?<!\\.)[a-z])" \
        ")?" \
        "\\s*" \
        "('?-?\\d+(?:(?:st|nd|rd|th)\\b)?)" \
        ")?", true)
      subx(str, pat) do |m|
        d = m[1]
        mon = m[2]
        b = m[3]
        y = m[4]
        mon = mon_num(mon)
        s3e(hash, y, mon, d, !b.nil? && (b[0] == "B" || b[0] == "b"))
      end
    end

    def self.parse_us(str, hash)
      pat = re(:us, "\\b(" + ABBR_MONTHS_RE + ")[^-\\d\\s']*" \
        "\\s*" \
        "('?\\d+)[^-\\d\\s']*" \
        "(?:" \
        "\\s*+,?" \
        "\\s*+" \
        "(c(?:e|\\.e\\.)|b(?:ce|\\.c\\.e\\.)|a(?:d|\\.d\\.)|b(?:c|\\.c\\.))?" \
        "\\s*" \
        "('?-?\\d+)" \
        ")?", true)
      subx(str, pat) do |m|
        mon = m[1]
        d = m[2]
        b = m[3]
        y = m[4]
        mon = mon_num(mon)
        s3e(hash, y, mon, d, !b.nil? && (b[0] == "B" || b[0] == "b"))
      end
    end

    def self.parse_iso(str, hash)
      pat = re(:iso, "('?[-+]?(?<!\\d)\\d+)-(\\d+)-('?-?\\d+)", false)
      subx(str, pat) { |m| s3e(hash, m[1], m[2], m[3], false) }
    end

    def self.parse_iso21(str, hash)
      pat = re(:iso21, "\\b(\\d{2}|\\d{4})?-?w(\\d{2})(?:-?(\\d))?\\b", true)
      subx(str, pat) do |m|
        hash[:cwyear] = m[1].to_i if m[1]
        hash[:cweek] = m[2].to_i
        hash[:cwday] = m[3].to_i if m[3]
      end
    end

    def self.parse_iso22(str, hash)
      pat = re(:iso22, "-w-(\\d)\\b", true)
      subx(str, pat) { |m| hash[:cwday] = m[1].to_i }
    end

    def self.parse_iso23(str, hash)
      pat = re(:iso23, "--(\\d{2})?-(\\d{2})\\b", false)
      subx(str, pat) do |m|
        hash[:mon] = m[1].to_i if m[1]
        hash[:mday] = m[2].to_i
      end
    end

    def self.parse_iso24(str, hash)
      pat = re(:iso24, "--(\\d{2})(\\d{2})?\\b", false)
      subx(str, pat) do |m|
        hash[:mon] = m[1].to_i
        hash[:mday] = m[2].to_i if m[2]
      end
    end

    def self.parse_iso25(str, hash)
      pat0 = re(:iso25a, "[,.](\\d{2}|\\d{4})-\\d{3}\\b", false)
      pat = re(:iso25b, "\\b(\\d{2}|\\d{4})-(\\d{3})\\b", false)
      return false if pat0.match(str)
      subx(str, pat) do |m|
        hash[:year] = m[1].to_i
        hash[:yday] = m[2].to_i
      end
    end

    def self.parse_iso26(str, hash)
      pat0 = re(:iso26a, "\\d-\\d{3}\\b", false)
      pat = re(:iso26b, "\\b-(\\d{3})\\b", false)
      return false if pat0.match(str)
      subx(str, pat) { |m| hash[:yday] = m[1].to_i }
    end

    def self.parse_iso2(str, hash)
      parse_iso21(str, hash) || parse_iso22(str, hash) || parse_iso23(str, hash) ||
        parse_iso24(str, hash) || parse_iso25(str, hash) || parse_iso26(str, hash)
    end

    def self.gengo(c)
      case c
      when "M", "m" then 1867
      when "T", "t" then 1911
      when "S", "s" then 1925
      when "H", "h" then 1988
      when "R", "r" then 2018
      else 0
      end
    end

    def self.parse_jis(str, hash)
      pat = re(:jis, "\\b([mtshr])(\\d+)\\.(\\d+)\\.(\\d+)", true)
      subx(str, pat) do |m|
        ep = gengo(m[1][0])
        hash[:year] = m[2].to_i + ep
        hash[:mon] = m[3].to_i
        hash[:mday] = m[4].to_i
      end
    end

    def self.parse_vms11(str, hash)
      pat = re(:vms11, "('?-?(?<!\\d)\\d+)-(" + ABBR_MONTHS_RE + ")[^-/.]*" \
        "-('?-?\\d+)", true)
      subx(str, pat) do |m|
        s3e(hash, m[3], mon_num(m[2]), m[1], false)
      end
    end

    def self.parse_vms12(str, hash)
      pat = re(:vms12, "\\b(" + ABBR_MONTHS_RE + ")[^-/.]*" \
        "-('?-?\\d+)(?:-('?-?\\d+))?", true)
      subx(str, pat) do |m|
        s3e(hash, m[3], mon_num(m[1]), m[2], false)
      end
    end

    def self.parse_vms(str, hash)
      parse_vms11(str, hash) || parse_vms12(str, hash)
    end

    def self.parse_sla(str, hash)
      pat = re(:sla, "('?-?(?<!\\d)\\d+)/\\s*('?\\d+)(?:\\D\\s*('?-?\\d+))?", true)
      subx(str, pat) { |m| s3e(hash, m[1], m[2], m[3], false) }
    end

    def self.parse_dot(str, hash)
      pat = re(:dot, "('?-?(?<!\\d)\\d+)\\.\\s*('?\\d+)\\.\\s*('?-?\\d+)", true)
      subx(str, pat) { |m| s3e(hash, m[1], m[2], m[3], false) }
    end

    def self.parse_year(str, hash)
      pat = re(:year, "'(\\d+)\\b", false)
      subx(str, pat) { |m| hash[:year] = m[1].to_i }
    end

    def self.parse_mon(str, hash)
      pat = re(:mon, "\\b(" + ABBR_MONTHS_RE + ")\\S*", true)
      subx(str, pat) { |m| hash[:mon] = mon_num(m[1]) }
    end

    def self.parse_mday(str, hash)
      pat = re(:mday, "((?<!\\d)\\d+)(st|nd|rd|th)\\b", true)
      subx(str, pat) { |m| hash[:mday] = m[1].to_i }
    end

    def self.n2i(s, f, w)
      s[f, w].to_i
    end

    def self.parse_ddd(str, hash)
      pat = re(:ddd, "([-+]?)((?<!\\d)\\d{2,14})" \
        "(?:" \
        "\\s*" \
        "t?" \
        "\\s*" \
        "(\\d{2,6})?(?:[,.](\\d*))?" \
        ")?" \
        "(?:" \
        "\\s*" \
        "(" \
        "z\\b" \
        "|" \
        "[-+]\\d{1,4}\\b" \
        "|" \
        "\\[[-+]?\\d[^\\]]*\\]" \
        ")" \
        ")?", true)
      subx(str, pat) do |m|
        s1 = m[1]
        s2 = m[2]
        s3 = m[3]
        s4 = m[4]
        s5 = m[5]
        l2 = s2.size
        neg = !s1.nil? && s1[0] == "-"
        case l2
        when 2
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
          else
            hash[:mday] = n2i(s2, 0, 2)
          end
        when 4
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
            hash[:min] = n2i(s2, l2 - 4, 2)
          else
            hash[:mon] = n2i(s2, 0, 2)
            hash[:mday] = n2i(s2, 2, 2)
          end
        when 6
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
            hash[:min] = n2i(s2, l2 - 4, 2)
            hash[:hour] = n2i(s2, l2 - 6, 2)
          else
            y = n2i(s2, 0, 2)
            y = -y if neg
            hash[:year] = y
            hash[:mon] = n2i(s2, 2, 2)
            hash[:mday] = n2i(s2, 4, 2)
          end
        when 8, 10, 12, 14
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
            hash[:min] = n2i(s2, l2 - 4, 2)
            hash[:hour] = n2i(s2, l2 - 6, 2)
            hash[:mday] = n2i(s2, l2 - 8, 2)
            hash[:mon] = n2i(s2, l2 - 10, 2) if l2 >= 10
            if l2 == 12
              y = n2i(s2, l2 - 12, 2)
              y = -y if neg
              hash[:year] = y
            end
            if l2 == 14
              y = n2i(s2, l2 - 14, 4)
              y = -y if neg
              hash[:year] = y
              hash[:_comp] = false
            end
          else
            y = n2i(s2, 0, 4)
            y = -y if neg
            hash[:year] = y
            hash[:mon] = n2i(s2, 4, 2)
            hash[:mday] = n2i(s2, 6, 2)
            hash[:hour] = n2i(s2, 8, 2) if l2 >= 10
            hash[:min] = n2i(s2, 10, 2) if l2 >= 12
            hash[:sec] = n2i(s2, 12, 2) if l2 >= 14
            hash[:_comp] = false
          end
        when 3
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
            hash[:min] = n2i(s2, l2 - 3, 1)
          else
            hash[:yday] = n2i(s2, 0, 3)
          end
        when 5
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
            hash[:min] = n2i(s2, l2 - 4, 2)
            hash[:hour] = n2i(s2, l2 - 5, 1)
          else
            y = n2i(s2, 0, 2)
            y = -y if neg
            hash[:year] = y
            hash[:yday] = n2i(s2, 2, 3)
          end
        when 7
          if s3.nil? && !s4.nil?
            hash[:sec] = n2i(s2, l2 - 2, 2)
            hash[:min] = n2i(s2, l2 - 4, 2)
            hash[:hour] = n2i(s2, l2 - 6, 2)
            hash[:mday] = n2i(s2, l2 - 7, 1)
          else
            y = n2i(s2, 0, 4)
            y = -y if neg
            hash[:year] = y
            hash[:yday] = n2i(s2, 4, 3)
          end
        end
        if s3
          l3 = s3.size
          if s4
            if l3 == 2 || l3 == 4 || l3 == 6
              hash[:sec] = n2i(s3, l3 - 2, 2)
              hash[:min] = n2i(s3, l3 - 4, 2) if l3 >= 4
              hash[:hour] = n2i(s3, l3 - 6, 2) if l3 >= 6
            end
          elsif l3 == 2 || l3 == 4 || l3 == 6
            hash[:hour] = n2i(s3, 0, 2)
            hash[:min] = n2i(s3, 2, 2) if l3 >= 4
            hash[:sec] = n2i(s3, 4, 2) if l3 >= 6
          end
        end
        if s4
          hash[:sec_fraction] = Rational(s4.to_i, 10**s4.size)
        end
        if s5
          hash[:zone] = s5
          if s5[0] == "["
            l5 = s5.size - 2
            s1b = s5[1, l5]
            ci = s1b.index(":")
            if ci
              zone = s1b[ci + 1, l5 - ci - 1]
              s5b = s1b[0, ci + 1]
            else
              zone = s1b
              s5b = digit?(s1b[0]) ? "+" + zone : zone
            end
            hash[:zone] = zone
            hash[:offset] = zone_to_diff(s5b)
          end
        end
      end
    end

    def self.parse_bc(str, hash)
      pat = re(:bc, "\\b(bc\\b|bce\\b|b\\.c\\.|b\\.c\\.e\\.)", true)
      subx(str, pat) { |m| hash[:_bc] = true }
    end

    def self.parse_frag(str, hash)
      pat = re(:frag, "\\A\\s*(\\d{1,2})\\s*\\z", true)
      subx(str, pat) do |m|
        s = m[1]
        if !hash[:hour].nil? && hash[:mday].nil?
          n = s.to_i
          hash[:mday] = n if n >= 1 && n <= 31
        end
        if !hash[:mday].nil? && hash[:hour].nil?
          n = s.to_i
          hash[:hour] = n if n >= 0 && n <= 24
        end
      end
    end

    HAVE_ALPHA = 1
    HAVE_DIGIT = 2
    HAVE_DASH = 4
    HAVE_DOT = 8
    HAVE_SLASH = 16

    def self.check_class(s)
      flags = 0
      s.each_char do |c|
        if alpha?(c)
          flags |= HAVE_ALPHA
        elsif digit?(c)
          flags |= HAVE_DIGIT
        elsif c == "-"
          flags |= HAVE_DASH
        elsif c == "."
          flags |= HAVE_DOT
        elsif c == "/"
          flags |= HAVE_SLASH
        end
      end
      flags
    end

    def self.have?(str, bits)
      (check_class(str) & bits) == bits
    end

    def self.parse(str, comp)
      pat = re(:ws, "[^-+',./:@[:alnum:]\\[\\]]+", false)
      str = str.gsub(pat, " ")
      hash = {}
      hash[:_comp] = comp
      parse_day(str, hash) if have?(str, HAVE_ALPHA)
      parse_time(str, hash) if have?(str, HAVE_DIGIT)
      ok = false
      if have?(str, HAVE_ALPHA | HAVE_DIGIT)
        ok = parse_eu(str, hash) || parse_us(str, hash)
      end
      ok ||= have?(str, HAVE_DIGIT | HAVE_DASH) && parse_iso(str, hash)
      ok ||= have?(str, HAVE_DIGIT | HAVE_DOT) && parse_jis(str, hash)
      ok ||= have?(str, HAVE_ALPHA | HAVE_DIGIT | HAVE_DASH) && parse_vms(str, hash)
      ok ||= have?(str, HAVE_DIGIT | HAVE_SLASH) && parse_sla(str, hash)
      ok ||= have?(str, HAVE_DIGIT | HAVE_DOT) && parse_dot(str, hash)
      ok ||= have?(str, HAVE_DIGIT) && parse_iso2(str, hash)
      ok ||= have?(str, HAVE_DIGIT) && parse_year(str, hash)
      ok ||= have?(str, HAVE_ALPHA) && parse_mon(str, hash)
      ok ||= have?(str, HAVE_DIGIT) && parse_mday(str, hash)
      ok ||= have?(str, HAVE_DIGIT) && parse_ddd(str, hash)
      parse_bc(str, hash) if have?(str, HAVE_ALPHA)
      parse_frag(str, hash) if have?(str, HAVE_DIGIT)
      if hash.delete(:_bc)
        y = hash[:cwyear]
        hash[:cwyear] = -y + 1 if y
        y = hash[:year]
        hash[:year] = -y + 1 if y
      end
      if hash.delete(:_comp)
        y = hash[:cwyear]
        if y && y >= 0 && y <= 99
          hash[:cwyear] = y >= 69 ? y + 1900 : y + 2000
        end
        y = hash[:year]
        if y && y >= 0 && y <= 99
          hash[:year] = y >= 69 ? y + 1900 : y + 2000
        end
      end
      zone = hash[:zone]
      hash[:offset] = zone_to_diff(zone) if zone && hash[:offset].nil?
      hash
    end

    def self.comp_year69(y)
      y >= 69 ? y + 1900 : y + 2000
    end

    def self.comp_year50(y)
      y >= 50 ? y + 1900 : y + 2000
    end

    def self.sec_fraction(f)
      Rational(f.to_i, 10**f.size)
    end

    def self.iso8601_ext_datetime(str, hash)
      pat = re(:iso_ext_dt, "\\A\\s*(?:([-+]?\\d{2,}|-)-(\\d{2})?(?:-(\\d{2}))?|" \
        "([-+]?\\d{2,})?-(\\d{3})|" \
        "(\\d{4}|\\d{2})?-w(\\d{2})-(\\d)|" \
        "-w-(\\d))" \
        "(?:t" \
        "(\\d{2}):(\\d{2})(?::(\\d{2})(?:[,.](\\d+))?)?" \
        "(z|[-+]\\d{2}(?::?\\d{2})?)?)?\\s*\\z", true)
      m = pat.match(str)
      return false unless m
      s = m.to_a
      if !s[1].nil?
        hash[:mday] = s[3].to_i if s[3]
        if s[1] != "-"
          y = s[1].to_i
          y = comp_year69(y) if s[1].size < 4
          hash[:year] = y
        end
        if s[2].nil?
          return false if s[1] != "-"
        else
          hash[:mon] = s[2].to_i
        end
      elsif !s[5].nil?
        hash[:yday] = s[5].to_i
        if s[4]
          y = s[4].to_i
          y = comp_year69(y) if s[4].size < 4
          hash[:year] = y
        end
      elsif !s[8].nil?
        hash[:cweek] = s[7].to_i
        hash[:cwday] = s[8].to_i
        if s[6]
          y = s[6].to_i
          y = comp_year69(y) if s[6].size < 4
          hash[:cwyear] = y
        end
      elsif !s[9].nil?
        hash[:cwday] = s[9].to_i
      end
      if s[10]
        hash[:hour] = s[10].to_i
        hash[:min] = s[11].to_i
        hash[:sec] = s[12].to_i if s[12]
      end
      hash[:sec_fraction] = sec_fraction(s[13]) if s[13]
      if s[14]
        hash[:zone] = s[14]
        hash[:offset] = zone_to_diff(s[14])
      end
      true
    end

    def self.iso8601_bas_datetime(str, hash)
      pat = re(:iso_bas_dt, "\\A\\s*(?:([-+]?(?:\\d{4}|\\d{2})|--)(\\d{2}|-)(\\d{2})|" \
        "([-+]?(?:\\d{4}|\\d{2}))(\\d{3})|" \
        "-(\\d{3})|" \
        "(\\d{4}|\\d{2})w(\\d{2})(\\d)|" \
        "-w(\\d{2})(\\d)|" \
        "-w-(\\d))" \
        "(?:t?" \
        "(\\d{2})(\\d{2})(?:(\\d{2})(?:[,.](\\d+))?)?" \
        "(z|[-+]\\d{2}(?:\\d{2})?)?)?\\s*\\z", true)
      m = pat.match(str)
      return false unless m
      s = m.to_a
      if !s[3].nil?
        hash[:mday] = s[3].to_i
        if s[1] != "--"
          y = s[1].to_i
          y = comp_year69(y) if s[1].size < 4
          hash[:year] = y
        end
        if s[2][0] == "-"
          return false if s[1] != "--"
        else
          hash[:mon] = s[2].to_i
        end
      elsif !s[5].nil?
        hash[:yday] = s[5].to_i
        y = s[4].to_i
        y = comp_year69(y) if s[4].size < 4
        hash[:year] = y
      elsif !s[6].nil?
        hash[:yday] = s[6].to_i
      elsif !s[9].nil?
        hash[:cweek] = s[8].to_i
        hash[:cwday] = s[9].to_i
        y = s[7].to_i
        y = comp_year69(y) if s[7].size < 4
        hash[:cwyear] = y
      elsif !s[11].nil?
        hash[:cweek] = s[10].to_i
        hash[:cwday] = s[11].to_i
      elsif !s[12].nil?
        hash[:cwday] = s[12].to_i
      end
      if s[13]
        hash[:hour] = s[13].to_i
        hash[:min] = s[14].to_i
        hash[:sec] = s[15].to_i if s[15]
      end
      hash[:sec_fraction] = sec_fraction(s[16]) if s[16]
      if s[17]
        hash[:zone] = s[17]
        hash[:offset] = zone_to_diff(s[17])
      end
      true
    end

    def self.time_cb(m, hash)
      hash[:hour] = m[1].to_i
      hash[:min] = m[2].to_i
      hash[:sec] = m[3].to_i if m[3]
      hash[:sec_fraction] = sec_fraction(m[4]) if m[4]
      if m[5]
        hash[:zone] = m[5]
        hash[:offset] = zone_to_diff(m[5])
      end
    end

    def self.iso8601_ext_time(str, hash)
      pat = re(:iso_ext_t, "\\A\\s*(\\d{2}):(\\d{2})(?::(\\d{2})(?:[,.](\\d+))?" \
        "(z|[-+]\\d{2}(:?\\d{2})?)?)?\\s*\\z", true)
      m = pat.match(str)
      return false unless m
      time_cb(m, hash)
      true
    end

    def self.iso8601_bas_time(str, hash)
      pat = re(:iso_bas_t, "\\A\\s*(\\d{2})(\\d{2})(?:(\\d{2})(?:[,.](\\d+))?" \
        "(z|[-+]\\d{2}(\\d{2})?)?)?\\s*\\z", true)
      m = pat.match(str)
      return false unless m
      time_cb(m, hash)
      true
    end

    def self.iso8601(str)
      hash = {}
      iso8601_ext_datetime(str, hash) || iso8601_bas_datetime(str, hash) ||
        iso8601_ext_time(str, hash) || iso8601_bas_time(str, hash)
      hash
    end

    def self.rfc3339(str)
      hash = {}
      pat = re(:rfc3339, "\\A\\s*(-?\\d{4})-(\\d{2})-(\\d{2})" \
        "(?:t|\\s)" \
        "(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d+))?" \
        "(z|[-+]\\d{2}:\\d{2})\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:year] = m[1].to_i
        hash[:mon] = m[2].to_i
        hash[:mday] = m[3].to_i
        hash[:hour] = m[4].to_i
        hash[:min] = m[5].to_i
        hash[:sec] = m[6].to_i
        hash[:zone] = m[8]
        hash[:offset] = zone_to_diff(m[8])
        hash[:sec_fraction] = sec_fraction(m[7]) if m[7]
      end
      hash
    end

    def self.xmlschema(str)
      hash = {}
      pat = re(:xml_dt, "\\A\\s*(-?\\d{4,})(?:-(\\d{2})(?:-(\\d{2}))?)?" \
        "(?:t" \
        "(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d+))?)?" \
        "(z|[-+]\\d{2}:\\d{2})?\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:year] = m[1].to_i
        hash[:mon] = m[2].to_i if m[2]
        hash[:mday] = m[3].to_i if m[3]
        hash[:hour] = m[4].to_i if m[4]
        hash[:min] = m[5].to_i if m[5]
        hash[:sec] = m[6].to_i if m[6]
        hash[:sec_fraction] = sec_fraction(m[7]) if m[7]
        if m[8]
          hash[:zone] = m[8]
          hash[:offset] = zone_to_diff(m[8])
        end
        return hash
      end
      pat = re(:xml_t, "\\A\\s*(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d+))?" \
        "(z|[-+]\\d{2}:\\d{2})?\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:hour] = m[1].to_i
        hash[:min] = m[2].to_i
        hash[:sec] = m[3].to_i if m[3]
        hash[:sec_fraction] = sec_fraction(m[4]) if m[4]
        if m[5]
          hash[:zone] = m[5]
          hash[:offset] = zone_to_diff(m[5])
        end
        return hash
      end
      pat = re(:xml_trunc, "\\A\\s*(?:--(\\d{2})(?:-(\\d{2}))?|---(\\d{2}))" \
        "(z|[-+]\\d{2}:\\d{2})?\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:mon] = m[1].to_i if m[1]
        hash[:mday] = m[2].to_i if m[2]
        hash[:mday] = m[3].to_i if m[3]
        if m[4]
          hash[:zone] = m[4]
          hash[:offset] = zone_to_diff(m[4])
        end
      end
      hash
    end

    def self.rfc2822(str)
      hash = {}
      pat = re(:rfc2822, "\\A\\s*(?:(" + ABBR_DAYS_RE + ")\\s*,\\s+)?" \
        "(\\d{1,2})\\s+" \
        "(" + ABBR_MONTHS_RE + ")\\s+" \
        "(-?\\d{2,})\\s+" \
        "(\\d{2}):(\\d{2})(?::(\\d{2}))?\\s*" \
        "([-+]\\d{4}|ut|gmt|e[sd]t|c[sd]t|m[sd]t|p[sd]t|[a-ik-z])\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:wday] = day_num(m[1]) if m[1]
        hash[:mday] = m[2].to_i
        hash[:mon] = mon_num(m[3])
        y = m[4].to_i
        y = comp_year50(y) if m[4].size < 4
        hash[:year] = y
        hash[:hour] = m[5].to_i
        hash[:min] = m[6].to_i
        hash[:sec] = m[7].to_i if m[7]
        hash[:zone] = m[8]
        hash[:offset] = zone_to_diff(m[8])
      end
      hash
    end

    def self.httpdate(str)
      hash = {}
      pat = re(:http1, "\\A\\s*(" + ABBR_DAYS_RE + ")\\s*,\\s+" \
        "(\\d{2})\\s+" \
        "(" + ABBR_MONTHS_RE + ")\\s+" \
        "(-?\\d{4})\\s+" \
        "(\\d{2}):(\\d{2}):(\\d{2})\\s+" \
        "(gmt)\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:wday] = day_num(m[1])
        hash[:mday] = m[2].to_i
        hash[:mon] = mon_num(m[3])
        hash[:year] = m[4].to_i
        hash[:hour] = m[5].to_i
        hash[:min] = m[6].to_i
        hash[:sec] = m[7].to_i
        hash[:zone] = m[8]
        hash[:offset] = 0
        return hash
      end
      pat = re(:http2, "\\A\\s*(" + DAYS_RE + ")\\s*,\\s+" \
        "(\\d{2})\\s*-\\s*" \
        "(" + ABBR_MONTHS_RE + ")\\s*-\\s*" \
        "(\\d{2})\\s+" \
        "(\\d{2}):(\\d{2}):(\\d{2})\\s+" \
        "(gmt)\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:wday] = day_num(m[1])
        hash[:mday] = m[2].to_i
        hash[:mon] = mon_num(m[3])
        y = m[4].to_i
        y = comp_year69(y) if y >= 0 && y <= 99
        hash[:year] = y
        hash[:hour] = m[5].to_i
        hash[:min] = m[6].to_i
        hash[:sec] = m[7].to_i
        hash[:zone] = m[8]
        hash[:offset] = 0
        return hash
      end
      pat = re(:http3, "\\A\\s*(" + ABBR_DAYS_RE + ")\\s+" \
        "(" + ABBR_MONTHS_RE + ")\\s+" \
        "(\\d{1,2})\\s+" \
        "(\\d{2}):(\\d{2}):(\\d{2})\\s+" \
        "(\\d{4})\\s*\\z", true)
      m = pat.match(str)
      if m
        hash[:wday] = day_num(m[1])
        hash[:mon] = mon_num(m[2])
        hash[:mday] = m[3].to_i
        hash[:hour] = m[4].to_i
        hash[:min] = m[5].to_i
        hash[:sec] = m[6].to_i
        hash[:year] = m[7].to_i
      end
      hash
    end

    def self.jisx0301(str)
      hash = {}
      pat = re(:jisx0301, "\\A\\s*([mtshr])?(\\d{2})\\.(\\d{2})\\.(\\d{2})" \
        "(?:t" \
        "(?:(\\d{2}):(\\d{2})(?::(\\d{2})(?:[,.](\\d*))?)?" \
        "(z|[-+]\\d{2}(?::?\\d{2})?)?)?)?\\s*\\z", true)
      m = pat.match(str)
      return iso8601(str) unless m
      ep = gengo(m[1].nil? ? "H" : m[1][0])
      hash[:year] = m[2].to_i + ep
      hash[:mon] = m[3].to_i
      hash[:mday] = m[4].to_i
      if m[5]
        hash[:hour] = m[5].to_i
        hash[:min] = m[6].to_i if m[6]
        hash[:sec] = m[7].to_i if m[7]
      end
      hash[:sec_fraction] = sec_fraction(m[8]) if m[8]
      if m[9]
        hash[:zone] = m[9]
        hash[:offset] = zone_to_diff(m[9])
      end
      hash
    end

    def self.check_limit(str, opt_limit)
      str = string_value(str)
      unless opt_limit.nil?
        raise TypeError, "no implicit conversion from #{type_name(opt_limit)} to integer" unless opt_limit.is_a?(Numeric)
        limit = opt_limit.to_i
        if limit >= 0 && str.size > limit
          raise ArgumentError, "string length (#{str.size}) exceeds the limit #{limit}"
        end
      end
      str
    end

    def self.rewrite_frags(hash)
      seconds = hash.delete(:seconds)
      if seconds
        offset = hash[:offset]
        seconds += offset if offset
        isec = seconds.floor
        fr = seconds - isec
        d = isec / 86400
        r = isec % 86400
        h = r / 3600
        r %= 3600
        min = r / 60
        s = r % 60
        hash[:jd] = 2440588 + d
        hash[:hour] = h
        hash[:min] = min
        hash[:sec] = s
        hash[:sec_fraction] = fr
      end
      hash
    end

    FRAG_TAB = [
      [:time, [:hour, :min, :sec]],
      [nil, [:jd]],
      [:ordinal, [:year, :yday, :hour, :min, :sec]],
      [:civil, [:year, :mon, :mday, :hour, :min, :sec]],
      [:commercial, [:cwyear, :cweek, :cwday, :hour, :min, :sec]],
      [:wday, [:wday, :hour, :min, :sec]],
      [:wnum0, [:year, :wnum0, :wday, :hour, :min, :sec]],
      [:wnum1, [:year, :wnum1, :wday, :hour, :min, :sec]],
      [nil, [:cwyear, :cweek, :wday, :hour, :min, :sec]],
      [nil, [:year, :wnum0, :cwday, :hour, :min, :sec]],
      [nil, [:year, :wnum1, :cwday, :hour, :min, :sec]]
    ].freeze

    def self.complete_frags(klass, hash)
      k = nil
      a = nil
      eno = 0
      t = nil
      FRAG_TAB.each do |x|
        n = 0
        x[1].each { |key| n += 1 unless hash[key].nil? }
        if n > eno
          eno = n
          t = x
        end
      end
      if eno > 0
        k = t[0]
        a = t[1]
      end
      e = eno
      d = nil
      if !k.nil? && a.size > e
        case k
        when :ordinal
          if hash[:year].nil?
            d ||= Date.today
            hash[:year] = d.year
          end
          hash[:yday] = 1 if hash[:yday].nil?
        when :civil
          a.each do |key|
            break unless hash[key].nil?
            d ||= Date.today
            hash[key] = d.__send__(key)
          end
          hash[:mon] = 1 if hash[:mon].nil?
          hash[:mday] = 1 if hash[:mday].nil?
        when :commercial
          a.each do |key|
            break unless hash[key].nil?
            d ||= Date.today
            hash[key] = d.__send__(key)
          end
          hash[:cweek] = 1 if hash[:cweek].nil?
          hash[:cwday] = 1 if hash[:cwday].nil?
        when :wday
          d ||= Date.today
          hash[:jd] = (d - d.wday + hash[:wday]).jd
        when :wnum0
          a.each do |key|
            break unless hash[key].nil?
            d ||= Date.today
            hash[key] = d.__send__(key)
          end
          hash[:wnum0] = 0 if hash[:wnum0].nil?
          hash[:wday] = 0 if hash[:wday].nil?
        when :wnum1
          a.each do |key|
            break unless hash[key].nil?
            d ||= Date.today
            hash[key] = d.__send__(key)
          end
          hash[:wnum1] = 0 if hash[:wnum1].nil?
          hash[:wday] = 1 if hash[:wday].nil?
        end
      end
      if k == :time
        if klass <= DateTime
          d ||= Date.today
          hash[:jd] = d.jd if hash[:jd].nil?
        end
      end
      hash[:hour] = 0 if hash[:hour].nil?
      hash[:min] = 0 if hash[:min].nil?
      if hash[:sec].nil?
        hash[:sec] = 0
      elsif hash[:sec] > 59
        hash[:sec] = 59
      end
      hash
    end

    def self.valid_date_frags(hash, sg)
      jd = hash[:jd]
      return jd if jd
      year = hash[:year]
      yday = hash[:yday]
      if yday && year
        jd = valid_ordinal(year_int(year), num2int(yday), sg)
        return jd if jd
      end
      mday = hash[:mday]
      mon = hash[:mon]
      if mday && mon && year
        jd = valid_civil(year_int(year), num2int(mon), num2int(mday), sg)
        return jd if jd
      end
      wday = hash[:cwday]
      if wday.nil?
        wday = hash[:wday]
        wday = 7 if wday && wday == 0
      end
      week = hash[:cweek]
      cwyear = hash[:cwyear]
      if wday && week && cwyear
        jd = valid_commercial(year_int(cwyear), num2int(week), num2int(wday), sg)
        return jd if jd
      end
      wday = hash[:wday]
      if wday.nil?
        wday = hash[:cwday]
        wday = 0 if wday && wday == 7
      end
      week = hash[:wnum0]
      if wday && week && year
        jd = valid_weeknum(year_int(year), num2int(week), num2int(wday), 0, sg)
        return jd if jd
      end
      wday = hash[:wday]
      wday = hash[:cwday] if wday.nil?
      wday = (wday - 1) % 7 if wday
      week = hash[:wnum1]
      if wday && week && year
        jd = valid_weeknum(year_int(year), num2int(week), num2int(wday), 1, sg)
        return jd if jd
      end
      nil
    end

    def self.new_by_frags(klass, hash, sg)
      sg = 2299161.0 unless valid_start?(num2dbl(sg))
      raise Date::Error, "invalid date" if hash.nil?
      if hash[:jd].nil? && hash[:yday].nil? && !hash[:year].nil? && !hash[:mon].nil? && !hash[:mday].nil?
        jd = valid_civil(year_int(hash[:year]), num2int(hash[:mon]), num2int(hash[:mday]), num2dbl(sg))
      else
        hash = rewrite_frags(hash)
        hash = complete_frags(klass, hash)
        jd = valid_date_frags(hash, num2dbl(sg))
      end
      raise Date::Error, "invalid date" if jd.nil?
      build(klass, jd, 0, 0, 0, num2dbl(sg), false)
    end

    def self.dt_new_by_frags(klass, hash, sg)
      sg = 2299161.0 unless valid_start?(num2dbl(sg))
      raise Date::Error, "invalid date" if hash.nil?
      if hash[:jd].nil? && hash[:yday].nil? && !hash[:year].nil? && !hash[:mon].nil? && !hash[:mday].nil?
        jd = valid_civil(year_int(hash[:year]), num2int(hash[:mon]), num2int(hash[:mday]), num2dbl(sg))
        hash[:hour] = 0 if hash[:hour].nil?
        hash[:min] = 0 if hash[:min].nil?
        if hash[:sec].nil?
          hash[:sec] = 0
        elsif hash[:sec] == 60
          hash[:sec] = 59
        end
      else
        hash = rewrite_frags(hash)
        hash = complete_frags(klass, hash)
        jd = valid_date_frags(hash, num2dbl(sg))
      end
      raise Date::Error, "invalid date" if jd.nil?
      t = valid_time(num2int(hash[:hour]), num2int(hash[:min]), num2int(hash[:sec]))
      raise Date::Error, "invalid date" if t.nil?
      df = t[0] * 3600 + t[1] * 60 + t[2]
      t = hash[:sec_fraction]
      sf = t.nil? ? 0 : canon(sec_to_ns(t))
      t = hash[:offset]
      if t.nil?
        of = 0
      else
        of = num2int(t)
        of = 0 if of < -86400 || of > 86400
      end
      build_local(klass, jd, df, sf, of, num2dbl(sg), true)
    end
  end
end
