class BigDecimal < Numeric
  VERSION = "4.1.3"
  BASE = 1000000000
  EXCEPTION_ALL = 255
  EXCEPTION_NaN = 2
  EXCEPTION_INFINITY = 1
  EXCEPTION_UNDERFLOW = 4
  EXCEPTION_OVERFLOW = 1
  EXCEPTION_ZERODIVIDE = 16
  ROUND_MODE = 256
  ROUND_UP = 1
  ROUND_DOWN = 2
  ROUND_HALF_UP = 3
  ROUND_HALF_DOWN = 4
  ROUND_CEILING = 5
  ROUND_FLOOR = 6
  ROUND_HALF_EVEN = 7
  SIGN_NaN = 0
  SIGN_POSITIVE_ZERO = 1
  SIGN_NEGATIVE_ZERO = -1
  SIGN_POSITIVE_FINITE = 2
  SIGN_NEGATIVE_FINITE = -2
  SIGN_POSITIVE_INFINITE = 3
  SIGN_NEGATIVE_INFINITE = -3

  module Impl
    OMITTED = Object.new
    ROUND_NAMES = {
      up: 1, down: 2, truncate: 2, half_up: 3, default: 3, half_down: 4,
      ceil: 5, ceiling: 5, floor: 6, half_even: 7, banker: 7
    }
    WORD_EXP_MAX = 1024819115206086200
    WORD_EXP_MIN = -1024819115206086200
    STR_EXP_MAX = 9223372036854775800
    STR_EXP_MIN = -9223372036854775808
    TENS = [
      1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11,
      1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22
    ]
    BIGTENS = [1e16, 1e32, 1e64, 1e128, 1e256]

    @exception_mode = 0
    @round_mode = 3
    @limit = 0

    def self.exception_mode
      @exception_mode
    end

    def self.exception_mode=(v)
      @exception_mode = v
    end

    def self.round_mode
      @round_mode
    end

    def self.round_mode=(v)
      @round_mode = v
    end

    def self.limit
      @limit
    end

    def self.limit=(v)
      @limit = v
    end

    def self.space?(c)
      c == " " || c == "\t" || c == "\n" || c == "\v" || c == "\f" || c == "\r"
    end

    def self.digit?(c)
      !c.nil? && c.size == 1 && c >= "0" && c <= "9"
    end

    def self.sgn(x)
      x.sign > 0 ? 1 : -1
    end

    def self.vp_exception(flag, message, always)
      raise FloatDomainError, message if always || (@exception_mode & flag) != 0
      nil
    end

    def self.check_exception(x, always = false)
      case x.sign
      when 0
        vp_exception(2, "Computation results in 'NaN' (Not a Number)", always)
      when 3
        vp_exception(1, "Computation results in 'Infinity'", always)
      when -3
        vp_exception(1, "Computation results in '-Infinity'", always)
      end
      x
    end

    def self.check_num(x)
      check_exception(x, true)
    end

    def self.build(sign, coef, exp, digits)
      o = BigDecimal.__allocate
      o.__send__(:__setup, sign, coef, exp, digits)
      o.freeze
    end

    def self.nan
      build(0, 0, 0, nil)
    end

    def self.inf(s)
      build(s > 0 ? 3 : -3, 0, 0, nil)
    end

    def self.zero(s)
      build(s > 0 ? 1 : -1, 0, 0, nil)
    end

    def self.make(sg, coef, exp)
      return zero(sg) if coef == 0
      s = coef.to_s
      n = s.size
      k = 0
      k += 1 while s[n - 1 - k] == "0"
      if k > 0
        s = s[0, n - k]
        coef = s.to_i
        exp += k
      end
      ew = (s.size + exp + 8) / 9
      if ew > WORD_EXP_MAX
        vp_exception(1, "Exponent overflow", false)
        return inf(sg)
      end
      if ew < WORD_EXP_MIN
        vp_exception(4, "Exponent underflow", false)
        return zero(sg)
      end
      build(sg > 0 ? 2 : -2, coef, exp, s)
    end

    def self.from_integer(i)
      make(i < 0 ? -1 : 1, i.abs, 0)
    end

    def self.e10(x)
      x.__nd + x.__exp
    end

    def self.words(x)
      return 1 if x.sign.abs != 2
      e = e10(x)
      lz = 9 * ((e + 8) / 9) - e
      (lz + x.__nd + 8) / 9
    end

    def self.coerce_prec(x, prec)
      prec = words(x) * 9 if prec == 0
      prec = 32 if prec < 32
      prec
    end

    def self.precision_scale(x)
      return [0, 0] if x.sign.abs != 2
      nd = x.__nd
      exp = x.__exp
      scale = exp < 0 ? -exp : 0
      e = nd + exp
      precision = e > 0 ? e + scale : scale
      [precision, scale]
    end

    def self.num2long(v)
      n = case v
          when Integer
            v
          when Float
            raise FloatDomainError, v.nan? ? "NaN" : (v > 0 ? "Infinity" : "-Infinity") if v.nan? || v.infinite?
            v.to_i
          when nil
            raise TypeError, "no implicit conversion from nil to integer"
          else
            to_int(v)
          end
      raise RangeError, "bignum too big to convert into 'long'" if n > 9223372036854775807 || n < -9223372036854775808
      n
    end

    def self.num2int(v)
      n = num2long(v)
      raise RangeError, "integer #{n} too big to convert to 'int'" if n > 2147483647
      raise RangeError, "integer #{n} too small to convert to 'int'" if n < -2147483648
      n
    end

    def self.to_int(v)
      case v
      when Integer
        v
      when Float
        raise FloatDomainError, v.nan? ? "NaN" : (v > 0 ? "Infinity" : "-Infinity") if v.nan? || v.infinite?
        v.to_i
      else
        if v.respond_to?(:to_int)
          v.to_int
        elsif Numeric === v && v.respond_to?(:to_i)
          v.to_i
        else
          raise TypeError, "no implicit conversion of #{type_name(v)} into Integer"
        end
      end
    end

    def self.to_str(v)
      return v if String === v
      raise TypeError, "no implicit conversion of #{type_name(v)} into String" unless v.respond_to?(:to_str)
      v.to_str
    end

    def self.type_name(v)
      case v
      when nil, true, false
        v.inspect
      else
        v.class.name
      end
    end

    def self.check_int_precision(v)
      n = num2long(v)
      raise ArgumentError, "negative precision" if n < 0
      n
    end

    def self.describe(v)
      case v
      when nil, true, false, Symbol
        v.inspect
      else
        v.class.name
      end
    end

    def self.coercible?(r)
      BigDecimal === r || Integer === r || Float === r || Rational === r
    end

    def self.operand(r, prec)
      case r
      when BigDecimal
        r
      when Integer
        from_integer(r)
      when Float
        from_float(r, 0, true)
      when Rational
        from_rational(r, prec)
      end
    end

    def self.operand!(r, prec)
      b = operand(r, prec)
      raise TypeError, "#{describe(r)} can't be coerced into BigDecimal" if b.nil?
      b
    end

    def self.coerce_pair(a, r, err)
      unless r.respond_to?(:coerce)
        raise TypeError, "#{describe(r)} can't be coerced into BigDecimal" if err
        return nil
      end
      pair = r.coerce(a)
      return nil if !err && pair.nil?
      raise TypeError, "coerce must return [x, y]" unless Array === pair && pair.size == 2
      pair
    end

    def self.coerce_bin(a, r, op)
      pair = coerce_pair(a, r, true)
      pair[0].__send__(op, pair[1])
    end

    def self.coerce_cmp(a, r, op)
      pair = coerce_pair(a, r, false)
      return nil if pair.nil?
      pair[0].__send__(op, pair[1])
    end

    def self.coerce_relop(a, r, op)
      pair = coerce_pair(a, r, false)
      res = pair.nil? ? nil : pair[0].__send__(op, pair[1])
      if res.nil?
        x, y = pair.nil? ? [a, r] : pair
        shown = (y.nil? || y == true || y == false || Symbol === y || Integer === y || Float === y) ? y.inspect : y.class
        raise ArgumentError, "comparison of #{x.class} with #{shown} failed"
      end
      res
    end

    def self.round_up?(mode, sg, q, r, div, sticky)
      case mode
      when 1
        r > 0 || sticky
      when 2
        false
      when 3
        r * 2 >= div
      when 4
        r2 = r * 2
        r2 > div || (r2 == div && sticky)
      when 5
        (r > 0 || sticky) && sg > 0
      when 6
        (r > 0 || sticky) && sg < 0
      when 7
        r2 = r * 2
        r2 > div || (r2 == div && (sticky || q.odd?))
      else
        false
      end
    end

    def self.round_sig(sg, coef, exp, nd, n, mode)
      drop = nd - n
      return [coef, exp] if drop <= 0
      div = 10**drop
      q, r = coef.divmod(div)
      q += 1 if round_up?(mode, sg, q, r, div, false)
      [q, exp + drop]
    end

    def self.round_places(x, nf, mode)
      sg = sgn(x)
      exp = x.__exp
      wexp = (e10(x) + 8) / 9
      if nf + wexp * 9 < 0
        return zero(sg) unless mode == 5 || mode == 6
        up = mode == 5 ? sg > 0 : sg < 0
        return up ? make(sg, 1, -nf) : zero(sg)
      end
      unit = -nf
      return x if exp >= unit
      div = 10**(unit - exp)
      q, r = x.__coef.divmod(div)
      q += 1 if round_up?(mode, sg, q, r, div, false)
      make(sg, q, unit)
    end

    def self.active_round(x, mode, nf)
      return x if x.sign.abs != 2
      round_places(x, nf, mode)
    end

    def self.round_with(x, args, mode)
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)" if args.size > 1
      iloc = args.empty? ? 0 : num2int(args[0])
      c = check_exception(active_round(x, mode, iloc))
      args.empty? ? c.to_i : c
    end

    def self.check_rounding_mode(v)
      if Symbol === v
        m = ROUND_NAMES[v]
        raise ArgumentError, "invalid rounding mode (#{v})" if m.nil?
        return m
      end
      sw = to_int(v)
      raise ArgumentError, "invalid rounding mode (#{v})" if sw < 1 || sw > 7
      sw
    end

    def self.round_option(opts)
      mode = opts[:half]
      return @round_mode if mode.nil?
      name = Symbol === mode ? mode.to_s : mode
      if String === name
        case name.downcase
        when "up"
          return 3
        when "even"
          return 7
        when "down"
          return 4
        end
      end
      raise ArgumentError, "invalid rounding mode (#{name})"
    end

    def self.defop(a, b, op)
      sa = a.sign
      sb = b.sign
      res = nil
      if sa == 0 || sb == 0
        res = nan
      elsif sa.abs == 3
        if sb.abs == 3
          res = case op
                when :add
                  sgn(a) == sgn(b) ? inf(sgn(a)) : nan
                when :sub
                  sgn(a) != sgn(b) ? inf(sgn(a)) : nan
                when :mult
                  inf(sgn(a) * sgn(b))
                else
                  nan
                end
        else
          res = case op
                when :add, :sub
                  inf(sgn(a))
                when :mult
                  sb.abs == 1 ? nan : inf(sgn(a) * sgn(b))
                else
                  inf(sgn(a) * sgn(b))
                end
        end
      elsif sb.abs == 3
        res = case op
              when :add
                inf(sgn(b))
              when :sub
                inf(-sgn(b))
              when :mult
                sa.abs == 1 ? nan : inf(sgn(a) * sgn(b))
              else
                zero(sgn(a) * sgn(b))
              end
      end
      return nil if res.nil?
      if res.sign == 0
        vp_exception(2, "Computation results to 'NaN'", false)
      elsif res.sign == 3
        vp_exception(1, "Computation results to 'Infinity'", false)
      else
        vp_exception(1, "Computation results to '-Infinity'", false)
      end
      res
    end

    def self.limit_for(prec)
      prec != 0 ? prec : @limit
    end

    def self.addsub(a, r, prec, op)
      b = operand!(r, coerce_prec(a, prec))
      return check_exception(a) if a.sign == 0
      return check_exception(b) if b.sign == 0
      if a.sign.abs == 3 || b.sign.abs == 3
        return check_exception(defop(a, b, op > 0 ? :add : :sub))
      end
      azero = a.sign.abs == 1
      bzero = b.sign.abs == 1
      if azero && bzero
        return zero(sgn(a) < 0 && op * sgn(b) < 0 ? -1 : 1)
      end
      lim = limit_for(prec)
      if azero
        sg = sgn(b) * op
        coef = b.__coef
        exp = b.__exp
        nd = b.__nd
      elsif bzero
        sg = sgn(a)
        coef = a.__coef
        exp = a.__exp
        nd = a.__nd
      else
        if prec > 0
          b = tiny_proxy(a, b, prec)
          a = tiny_proxy(b, a, prec)
        end
        ex = a.__exp < b.__exp ? a.__exp : b.__exp
        va = sgn(a) * a.__coef * 10**(a.__exp - ex)
        vb = sgn(b) * op * b.__coef * 10**(b.__exp - ex)
        s = va + vb
        return zero(1) if s == 0
        sg = s < 0 ? -1 : 1
        coef = s.abs
        exp = ex
        nd = coef.to_s.size
      end
      coef, exp = round_sig(sg, coef, exp, nd, lim, round_mode) if lim > 0
      make(sg, coef, exp)
    end

    def self.tiny_proxy(big, small, prec)
      eb = e10(big)
      es = e10(small)
      keep = big.__nd > prec ? big.__nd : prec
      return small if es >= eb - keep - 20
      make(sgn(small), 1, eb - keep - 20)
    end

    def self.mult(a, r, prec)
      b = operand!(r, coerce_prec(a, prec))
      c = defop(a, b, :mult)
      return check_exception(c) unless c.nil?
      sg = sgn(a) * sgn(b)
      return zero(sg) if a.sign.abs == 1 || b.sign.abs == 1
      coef = a.__coef * b.__coef
      exp = a.__exp + b.__exp
      lim = limit_for(prec)
      coef, exp = round_sig(sg, coef, exp, coef.to_s.size, lim, round_mode) if lim > 0
      make(sg, coef, exp)
    end

    def self.divide(a, b, ix)
      if ix == 0
        ap = precision_scale(a)[0]
        bp = precision_scale(b)[0]
        ix = (ap > bp ? ap : bp) + 16
        ix = 32 if ix < 32
        ix = @limit if @limit != 0 && @limit < ix
      end
      c = defop(a, b, :div)
      return check_exception(c) unless c.nil?
      sg = sgn(a) * sgn(b)
      azero = a.sign.abs == 1
      bzero = b.sign.abs == 1
      if azero && bzero
        vp_exception(2, "Computation results to 'NaN'", false)
        return check_exception(nan)
      end
      if bzero
        vp_exception(16, "Divide by zero", false)
        return check_exception(inf(sg))
      end
      return zero(sg) if azero
      words_c = (ix + 26) / 9
      unit = 9 * ((e10(a) + 8) / 9 + 1 - (e10(b) + 8) / 9 - words_c)
      shift = a.__exp - b.__exp - unit
      if shift >= 0
        q0, rem = (a.__coef * 10**shift).divmod(b.__coef)
      else
        q0, rem = a.__coef.divmod(b.__coef * 10**(-shift))
      end
      return zero(sg) if q0 == 0
      if rem != 0
        top_words = (q0.to_s.size + 8) / 9
        low = 10**(9 * (top_words - 1 - (ix + 8) / 9))
        w = (q0 / low) % 1000000000
        q0 += low if w == 0 || w == 500000000
      end
      coef, exp = round_sig(sg, q0, unit, q0.to_s.size, ix, round_mode)
      make(sg, coef, exp)
    end

    def self.div2(a, r, ix)
      b = operand!(r, coerce_prec(a, ix))
      divide(a, b, ix)
    end

    def self.divmod(a, r, truncate)
      b = operand(r, coerce_prec(a, 0))
      return nil if b.nil?
      sa = a.sign
      sb = b.sign
      return [nan, nan] if sa == 0 || sb == 0 || (sa.abs == 3 && sb.abs == 3)
      raise ZeroDivisionError, "divided by 0" if sb.abs == 1
      return [inf(sgn(a) == sgn(b) ? 1 : -1), nan] if sa.abs == 3
      return [0, a] if sa.abs == 1
      if sb.abs == 3
        return [-1, b] if !truncate && sgn(a) * sgn(b) < 0
        return [0, a]
      end
      ex = a.__exp < b.__exp ? a.__exp : b.__exp
      na = a.__coef * 10**(a.__exp - ex)
      nb = b.__coef * 10**(b.__exp - ex)
      q, m = na.divmod(nb)
      sq = sgn(a) * sgn(b)
      dv = sq * q
      if !truncate && m != 0 && sq < 0
        [dv - 1, make(sgn(b), nb - m, ex)]
      else
        [dv, m == 0 ? zero(1) : make(sgn(a), m, ex)]
      end
    end

    def self.div_int(d)
      return d if Integer === d
      check_exception(d)
      d.to_i
    end

    def self.compare(a, b)
      sa = a.sign
      sb = b.sign
      return nil if sa == 0 || sb == 0
      if sa.abs == 3
        e = sb.abs == 3 ? sa - sb : sa
        return e > 0 ? 1 : (e < 0 ? -1 : 0)
      end
      return (-sb > 0 ? 1 : -1) if sb.abs == 3
      if sa.abs == 1
        return 0 if sb.abs == 1
        return sb > 0 ? -1 : 1
      end
      return sgn(a) if sb.abs == 1
      ga = sgn(a)
      gb = sgn(b)
      return 1 if ga > gb
      return -1 if ga < gb
      ea = e10(a)
      eb = e10(b)
      return(ea > eb ? ga : -ga) if ea != eb
      n = a.__nd > b.__nd ? a.__nd : b.__nd
      c = a.__digits.ljust(n, "0") <=> b.__digits.ljust(n, "0")
      c * ga
    end

    def self.cmp(a, r, op)
      b = operand(r, coerce_prec(a, 0))
      if b.nil?
        case op
        when :<=>
          return coerce_cmp(a, r, :<=>)
        when :==
          return coerce_cmp(a, r, :==) ? true : false
        else
          return coerce_relop(a, r, op)
        end
      end
      e = compare(a, b)
      return(op == :<=> ? nil : false) if e.nil?
      case op
      when :<=>
        e
      when :==
        e == 0
      when :>=
        e >= 0
      when :>
        e > 0
      when :<=
        e <= 0
      else
        e < 0
      end
    end

    def self.shortest(a)
      m, e = a.to_s.split("e")
      ip, fp = m.split(".")
      fp ||= ""
      ds = (ip + fp).to_i.to_s
      exp = (e ? e.to_i : 0) - fp.size
      tz = 0
      tz += 1 while ds[ds.size - 1 - tz] == "0"
      ds = ds[0, ds.size - tz]
      exp += tz
      if ds.size > 16
        exp += ds.size - 16
        ds = ds[0, 16]
      end
      [ds.to_i, exp]
    end

    def self.bump_up(digits, decpt)
      i = digits.size - 1
      while i >= 0 && digits[i] == "9"
        return ["1", decpt + 1] if i == 0
        i -= 1
      end
      [digits[0, i] + (digits[i].to_i + 1).to_s, decpt]
    end

    def self.dtoa_quick(a, nd)
      if a < 2.2250738585072014e-308
        m = Math.ldexp(a, 1074).to_i
        bl = m.bit_length
        x = bl > 32 ? m >> (bl - 32) : m << (32 - bl)
        d2 = x / 2147483648.0
        i = bl - 1075
      else
        fr, e2 = Math.frexp(a)
        i = e2 - 1
        d2 = fr * 2.0
      end
      ds = (d2 - 1.5) * 0.289529654602168 + 0.1760912590558 + i * 0.301029995663981
      k = ds.to_i
      k -= 1 if ds < 0.0 && ds != k
      k_check = true
      if k >= 0 && k <= 22
        k -= 1 if a < TENS[k]
        k_check = false
      end
      d = a
      ieps = 2
      bi = 0
      if k > 0
        scale = TENS[k & 15]
        j = k >> 4
        if (j & 16) != 0
          j &= 15
          d /= BIGTENS[4]
          ieps += 1
        end
        while j != 0
          if (j & 1) != 0
            ieps += 1
            scale *= BIGTENS[bi]
          end
          j >>= 1
          bi += 1
        end
        d /= scale
      elsif k < 0
        j1 = -k
        d *= TENS[j1 & 15]
        j = j1 >> 4
        while j != 0
          if (j & 1) != 0
            ieps += 1
            d *= BIGTENS[bi]
          end
          j >>= 1
          bi += 1
        end
      end
      if k_check && d < 1.0
        k -= 1
        d *= 10.0
        ieps += 1
      end
      eps = (ieps * d + 7.0) / 4503599627370496.0
      eps *= TENS[nd - 1]
      ilim = nd
      digits = +""
      i = 1
      while true
        l = d.to_i
        d -= l
        ilim = i if d == 0.0
        digits << l.to_s
        if i == ilim
          return bump_up(digits, k + 1) if d > 0.5 + eps
          if d < 0.5 - eps
            n = digits.size
            n -= 1 while n > 1 && digits[n - 1] == "0"
            return [digits[0, n], k + 1]
          end
          return bump_up(digits, k + 1) if digits[-1].to_i.odd?
          return [digits, k + 1]
        end
        i += 1
        d *= 10.0
      end
    end

    def self.rounded(a, digs)
      if digs <= 14
        res = dtoa_quick(a, digs)
        return [res[0].to_i, res[1] - res[0].size] unless res.nil?
      end
      fr, ex = Math.frexp(a)
      mant = Math.ldexp(fr, 53).to_i
      k = ex - 53
      num = mant
      den = 1
      if k >= 0
        num = mant << k
      else
        den = 1 << -k
      end
      u = Math.log10(a).floor - (digs - 1)
      lo = 10**(digs - 1)
      hi = 10**digs
      q = 0
      r = 0
      d2 = 1
      while true
        if u >= 0
          n2 = num
          d2 = den * 10**u
        else
          n2 = num * 10**(-u)
          d2 = den
        end
        q, r = n2.divmod(d2)
        if q < lo
          u -= 1
        elsif q >= hi
          u += 1
        else
          break
        end
      end
      r2 = r * 2
      q += 1 if r2 > d2 || (r2 == d2 && q.odd?)
      [q, u]
    end

    def self.from_float(f, digs, exc)
      return check_exception(nan) if f.nan?
      return check_exception(inf(f > 0 ? 1 : -1)) if f.infinite?
      return zero((1.0 / f) < 0 ? -1 : 1) if f == 0.0
      if OMITTED.equal?(digs)
        digs = 0
      elsif digs > 16
        return nil unless exc
        raise ArgumentError, "precision too large."
      end
      coef, exp = digs == 0 ? shortest(f.abs) : rounded(f.abs, digs)
      make(f < 0 ? -1 : 1, coef, exp)
    end

    def self.from_rational(r, prec)
      divide(from_integer(r.numerator), from_integer(r.denominator), prec)
    end

    def self.parse_special(chars, j)
      [["Infinity", 3], ["+Infinity", 3], ["-Infinity", -3], ["NaN", 0]].each do |word, code|
        next unless chars[j, word.size].join == word
        p = j + word.size
        p += 1 while space?(chars[p])
        next unless chars[p] == "\0"
        return code == 0 ? nan : inf(code)
      end
      nil
    end

    def self.invalid_value(str, strict, exc)
      return zero(1) unless strict
      return nil unless exc
      raise ArgumentError, "invalid value for BigDecimal(): \"#{str}\""
    end

    def self.parse(str, strict, exc)
      chars = str.chars
      chars << "\0"
      j = 0
      j += 1 while space?(chars[j])
      special = parse_special(chars, j)
      return special unless special.nil?
      j += 1 if chars[j] == "#"
      sign = 1
      c = chars[j]
      if c == "-" || c == "+"
        sign = -1 if c == "-"
        j += 1
      end
      int_s = +""
      frac_s = +""
      exp_s = +""
      ni = 0
      nf = 0
      ne = 0
      exp_seen = false
      v = nil
      while true
        v = chars[j]
        break if v == "\0"
        if !strict && space?(v)
          v = "\0"
          break
        end
        if v == "_"
          if ni > 0
            v2 = chars[j + 1]
            if v2 == "\0" || space?(v2) || digit?(v2)
              j += 1
              next
            end
            if !strict
              v = "\0"
              break
            end
          end
          return invalid_value(str, strict, exc)
        end
        break unless digit?(v)
        int_s << v
        ni += 1
        j += 1
      end
      if v != "\0"
        if chars[j] == "."
          j += 1
          while true
            v = chars[j]
            break if v == "\0"
            if !strict && space?(v)
              v = "\0"
              break
            end
            if v == "_"
              if nf > 0 && digit?(chars[j + 1])
                j += 1
                next
              end
              if !strict
                v = "\0"
                break
              end
              return invalid_value(str, strict, exc)
            end
            break unless digit?(v)
            frac_s << v
            nf += 1
            j += 1
          end
        end
        if v != "\0"
          c = chars[j]
          if c == "e" || c == "E" || c == "d" || c == "D"
            exp_seen = true
            j += 1
            v = chars[j]
            if v == "-" || v == "+"
              exp_s << v
              j += 1
            end
            while true
              v = chars[j]
              break if v == "\0"
              if !strict && space?(v)
                v = "\0"
                break
              end
              if v == "_"
                if ne > 0 && digit?(chars[j + 1])
                  j += 1
                  next
                end
                if !strict
                  v = "\0"
                  exp_seen = false if ne == 0
                  break
                end
                return invalid_value(str, strict, exc)
              end
              break unless digit?(v)
              exp_s << v
              ne += 1
              j += 1
            end
          end
        end
        if v != "\0"
          j += 1 while space?(chars[j])
          return invalid_value(str, strict, exc) if chars[j] != "\0" && strict
        end
      end
      if strict && ((ni == 0 && nf == 0) || (exp_seen && ne == 0))
        return invalid_value(str, strict, exc)
      end
      from_parts(sign, int_s, frac_s, ne > 0 ? exp_s.to_i : 0)
    end

    def self.from_parts(sign, int_s, frac_s, e)
      i = 0
      i += 1 while int_s[i] == "0"
      ints = int_s[i, int_s.size - i]
      et = e + ints.size
      er = et + (9 - et % 9) % 9
      if er < STR_EXP_MIN || er > STR_EXP_MAX
        nonzero = ints.size > 0 || frac_s.delete("0").size > 0
        if nonzero && et > 0
          vp_exception(1, "exponent overflow", false)
          return inf(sign)
        end
        return zero(sign)
      end
      digits = ints + frac_s
      coef = digits.to_i
      return zero(sign) if coef == 0
      make(sign, coef, et - digits.size)
    end

    def self.convert(val, digs, exc)
      case val
      when nil, true, false
        return nil unless exc
        raise TypeError, "can't convert #{val.inspect} into BigDecimal"
      end
      if BigDecimal === val
        check_exception(val)
      elsif Integer === val
        from_integer(val)
      elsif Float === val
        from_float(val, digs, exc)
      elsif Rational === val
        if OMITTED.equal?(digs)
          return nil unless exc
          raise ArgumentError, "can't omit precision for a Rational."
        end
        from_rational(val, digs)
      elsif defined?(Complex) && Complex === val
        im = val.imaginary
        unless im == 0
          return nil unless exc
          raise ArgumentError, "Unable to make a BigDecimal from non-zero imaginary number"
        end
        convert(val.real, digs, exc)
      elsif String === val
        convert_string(val, exc)
      elsif val.respond_to?(:to_str)
        convert_string(val.to_str, exc)
      else
        return nil unless exc
        raise TypeError, "can't convert #{val.class} into BigDecimal"
      end
    end

    def self.convert_string(str, exc)
      if str.include?("\0")
        return nil unless exc
        raise ArgumentError, "string contains null byte"
      end
      v = parse(str, true, exc)
      v.nil? ? nil : check_exception(v)
    end

    def self.to_e_string(x, mc, fplus)
      d = x.__digits
      d = d.chars.each_slice(mc).map(&:join).join(" ") if mc > 0
      sign_prefix(x, fplus) + "0." + d + "e" + e10(x).to_s
    end

    def self.sign_prefix(x, fplus)
      return "-" if x.sign < 0
      return " " if fplus == 1
      return "+" if fplus == 2
      ""
    end

    def self.group_right(s, n)
      parts = []
      i = s.size
      while i > 0
        st = i - n
        st = 0 if st < 0
        parts.unshift(s[st, i - st])
        i = st
      end
      parts.join(" ")
    end

    def self.to_f_string(x, mc, fplus)
      d = x.__digits
      nd = x.__nd
      e = e10(x)
      if e <= 0
        ip = "0"
        fp = ("0" * -e) + d
      elsif e >= nd
        ip = d + ("0" * (e - nd))
        fp = ""
      else
        ip = d[0, e]
        fp = d[e, nd - e]
      end
      if mc > 0
        ip = group_right(ip, mc)
        fp = fp.chars.each_slice(mc).map(&:join).join(" ")
      end
      fp = "0" if fp.empty?
      sign_prefix(x, fplus) + ip + "." + fp
    end

    def self.special_string(x, fplus)
      case x.sign
      when 0
        "NaN"
      when 3
        (fplus == 1 ? " " : (fplus == 2 ? "+" : "")) + "Infinity"
      when -3
        "-Infinity"
      when 1
        fplus == 1 ? " 0.0" : (fplus == 2 ? "+0.0" : "0.0")
      when -1
        "-0.0"
      end
    end

    def self.to_float(x)
      case x.sign
      when 0
        return Float::NAN
      when 1
        return 0.0
      when -1
        return -0.0
      when 3
        return Float::INFINITY
      when -3
        return -Float::INFINITY
      end
      neg = x.sign < 0
      e = ((e10(x) + 8) / 9) * 9
      if e > 317
        vp_exception(1, "BigDecimal to Float conversion", false)
        return neg ? -Float::INFINITY : Float::INFINITY
      end
      if e < -322
        vp_exception(4, "BigDecimal to Float conversion", false)
        return neg ? -0.0 : 0.0
      end
      f = "#{neg ? '-' : ''}0.#{x.__digits}e#{e10(x)}".to_f
      if f == 0.0
        vp_exception(4, "BigDecimal to Float conversion", false)
      elsif f.infinite?
        vp_exception(1, "BigDecimal to Float conversion", false)
      end
      f
    end
  end

  class << self
    undef_method :new
    alias_method :__allocate, :allocate

    def allocate
      raise TypeError, "allocator undefined for BigDecimal"
    end

    def interpret_loosely(str)
      str = Impl.to_str(str)
      nul = str.index("\0")
      str = str[0, nul] unless nul.nil?
      Impl.check_exception(Impl.parse(str, false, true))
    end

    def mode(which, val = nil)
      f = Impl.num2int(which)
      if (f & 255) != 0
        return Impl.exception_mode if val.nil?
        raise ArgumentError, "second argument must be true or false" unless val == true || val == false
        [1, 2, 4, 16].each do |bit|
          next if (f & bit) == 0
          fo = Impl.exception_mode
          Impl.exception_mode = val ? (fo | bit) : (fo & ~bit)
        end
        return Impl.exception_mode
      end
      if f == 256
        return Impl.round_mode if val.nil?
        Impl.round_mode = Impl.check_rounding_mode(val)
        return Impl.round_mode
      end
      raise TypeError, "first argument for BigDecimal.mode invalid"
    end

    def limit(*args)
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)" if args.size > 1
      cur = Impl.limit
      return cur if args.empty? || args[0].nil?
      n = Impl.num2int(args[0])
      raise ArgumentError, "argument must be positive" if n < 0
      Impl.limit = n
      cur
    end

    def double_fig
      16
    end

    def _load(str)
      str = Impl.to_str(str)
      i = 0
      while i < str.size
        ch = str[i]
        i += 1
        break if ch == ":"
        raise TypeError, "load failed: invalid character in the marshaled string" unless Impl.digit?(ch)
      end
      Impl.check_exception(Impl.parse(str[i, str.size - i], true, true))
    end

    def save_exception_mode
      saved = Impl.exception_mode
      begin
        yield
      ensure
        Impl.exception_mode = saved
      end
    end

    def save_rounding_mode
      saved = Impl.round_mode
      begin
        yield
      ensure
        Impl.round_mode = saved
      end
    end

    def save_limit
      saved = Impl.limit
      begin
        yield
      ensure
        Impl.limit = saved
      end
    end
  end

  def __setup(sign, coef, exp, digits)
    @sign = sign
    @coef = coef
    @exp = exp
    @digits = digits
    @nd = digits.nil? ? 0 : digits.size
  end
  private :__setup

  def __coef
    @coef
  end

  def __exp
    @exp
  end

  def __digits
    @digits
  end

  def __nd
    @nd
  end

  def sign
    @sign
  end

  def nan?
    @sign == 0
  end

  def infinite?
    return 1 if @sign == 3
    return -1 if @sign == -3
    nil
  end

  def finite?
    @sign != 0 && @sign.abs != 3
  end

  def zero?
    @sign.abs == 1
  end

  def nonzero?
    zero? ? nil : self
  end

  def precision
    Impl.precision_scale(self)[0]
  end

  def scale
    Impl.precision_scale(self)[1]
  end

  def precision_scale
    Impl.precision_scale(self)
  end

  def n_significant_digits
    @nd
  end

  def exponent
    return 0 if @sign.abs != 2
    @nd + @exp
  end

  def split
    case @sign
    when 0
      [0, "NaN", 10, 0]
    when 3
      [1, "Infinity", 10, 0]
    when -3
      [-1, "Infinity", 10, 0]
    when 1
      [1, "0", 10, 0]
    when -1
      [-1, "0", 10, 0]
    else
      [@sign > 0 ? 1 : -1, @digits, 10, @nd + @exp]
    end
  end

  def hash
    return @sign if @sign.abs != 2
    [@sign, @coef, @exp].hash
  end

  def to_s(fmt = Impl::OMITTED)
    mc = 0
    fplus = 0
    ff = false
    unless Impl::OMITTED.equal?(fmt)
      if String === fmt
        i = 0
        if fmt[0] == " "
          fplus = 1
          i = 1
        elsif fmt[0] == "+"
          fplus = 2
          i = 1
        end
        while i < fmt.size
          ch = fmt[i]
          i += 1
          next if Impl.space?(ch)
          unless Impl.digit?(ch)
            ff = true if ch == "F" || ch == "f"
            break
          end
          mc = mc * 10 + ch.to_i
        end
      else
        m = Impl.num2int(fmt)
        raise ArgumentError, "argument must be positive" if m <= 0
        mc = m
      end
    end
    sp = Impl.special_string(self, fplus)
    return sp unless sp.nil?
    ff ? Impl.to_f_string(self, mc, fplus) : Impl.to_e_string(self, mc, fplus)
  end

  def inspect
    sp = Impl.special_string(self, 0)
    return sp unless sp.nil?
    Impl.to_e_string(self, 0, 0)
  end

  def _dump(limit = nil)
    words = Impl.words(self)
    "#{words * 9}:#{inspect}"
  end

  def to_i
    Impl.check_num(self)
    return 0 if @sign.abs == 1
    return 0 if @nd + @exp <= 0
    v = @exp >= 0 ? @coef * 10**@exp : @coef / 10**(-@exp)
    @sign < 0 ? -v : v
  end

  def to_int
    to_i
  end

  def to_r
    Impl.check_num(self)
    num = @sign.abs == 1 ? 0 : @coef
    num = -num if @sign < 0
    dp = @sign.abs == 1 ? 0 : @exp
    dp < 0 ? Rational(num, 10**(-dp)) : Rational(num * 10**dp, 1)
  end

  def to_f
    Impl.to_float(self)
  end

  def clone
    self
  end

  def dup
    self
  end

  def _decimal_shift(n)
    shift = Impl.to_int(n)
    raise RangeError, "bignum too big to convert into 'long long'" if shift > 9223372036854775807 || shift < -9223372036854775808
    return self if @sign.abs != 2 || shift == 0
    Impl.make(@sign > 0 ? 1 : -1, @coef, @exp + shift)
  end

  def +@
    self
  end

  def -@
    c = case @sign
        when 0
          self
        when 3
          Impl.inf(-1)
        when -3
          Impl.inf(1)
        when 1
          Impl.zero(-1)
        when -1
          Impl.zero(1)
        else
          Impl.build(-@sign, @coef, @exp, @digits)
        end
    Impl.check_exception(c)
  end

  def abs
    c = @sign < 0 ? Impl.build(-@sign, @coef, @exp, @digits) : self
    Impl.check_exception(c)
  end

  def +(r)
    return Impl.coerce_bin(self, r, :+) unless Impl.coercible?(r)
    Impl.addsub(self, r, 0, 1)
  end

  def -(r)
    return Impl.coerce_bin(self, r, :-) unless Impl.coercible?(r)
    Impl.addsub(self, r, 0, -1)
  end

  def *(r)
    return Impl.coerce_bin(self, r, :*) unless Impl.coercible?(r)
    Impl.mult(self, r, 0)
  end

  def /(r)
    return Impl.coerce_bin(self, r, :/) unless Impl.coercible?(r)
    Impl.div2(self, r, 0)
  end

  def add(value, digits)
    Impl.addsub(self, value, Impl.check_int_precision(digits), 1)
  end

  def sub(value, digits)
    Impl.addsub(self, value, Impl.check_int_precision(digits), -1)
  end

  def mult(value, digits)
    Impl.mult(self, value, Impl.check_int_precision(digits))
  end

  def div(value, digits = nil)
    if digits.nil?
      pair = Impl.divmod(self, value, false)
      return Impl.coerce_bin(self, value, :div) if pair.nil?
      return Impl.div_int(pair[0])
    end
    Impl.div2(self, value, Impl.check_int_precision(digits))
  end

  def quo(value, digits = Impl::OMITTED)
    unless Impl::OMITTED.equal?(digits)
      n = Impl.check_int_precision(digits)
      return Impl.div2(self, value, n) if n > 0
    end
    self./(value)
  end

  def %(r)
    pair = Impl.divmod(self, r, false)
    return Impl.coerce_bin(self, r, :%) if pair.nil?
    Impl.check_exception(pair[1])
  end

  def modulo(r)
    self % r
  end

  def remainder(r)
    pair = Impl.divmod(self, r, true)
    return Impl.coerce_bin(self, r, :remainder) if pair.nil?
    Impl.check_exception(pair[1])
  end

  def divmod(r)
    pair = Impl.divmod(self, r, false)
    return Impl.coerce_bin(self, r, :divmod) if pair.nil?
    q = Impl.div_int(pair[0])
    [q, Impl.check_exception(pair[1])]
  end

  def coerce(other)
    b = Impl.operand!(other, Impl.coerce_prec(self, 0))
    [Impl.check_exception(b), self]
  end

  def <=>(r)
    Impl.cmp(self, r, :<=>)
  end

  def ==(r)
    Impl.cmp(self, r, :==)
  end

  def ===(r)
    Impl.cmp(self, r, :==)
  end

  def eql?(r)
    Impl.cmp(self, r, :==)
  end

  def <(r)
    Impl.cmp(self, r, :<)
  end

  def <=(r)
    Impl.cmp(self, r, :<=)
  end

  def >(r)
    Impl.cmp(self, r, :>)
  end

  def >=(r)
    Impl.cmp(self, r, :>=)
  end

  def fix
    Impl.check_exception(Impl.active_round(self, 2, 0))
  end

  def frac
    return Impl.check_exception(self) if @sign.abs != 2 || @nd + @exp <= 0
    return Impl.zero(@sign) if @exp >= 0
    Impl.make(@sign > 0 ? 1 : -1, @coef % 10**(-@exp), @exp)
  end

  def round(*args)
    mode = Impl.round_mode
    iloc = 0
    to_int = false
    case args.size
    when 0
      to_int = true
    when 1
      if Hash === args[0]
        mode = Impl.round_option(args[0])
      else
        iloc = Impl.num2int(args[0])
        to_int = true if iloc < 1
      end
    when 2
      iloc = Impl.num2int(args[0])
      mode = Hash === args[1] ? Impl.round_option(args[1]) : Impl.check_rounding_mode(args[1])
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..2)"
    end
    c = Impl.check_exception(Impl.active_round(self, mode, iloc))
    to_int ? c.to_i : c
  end

  def truncate(*args)
    Impl.round_with(self, args, 2)
  end

  def floor(*args)
    Impl.round_with(self, args, 6)
  end

  def ceil(*args)
    Impl.round_with(self, args, 5)
  end

  INFINITY = Impl.inf(1)
  NAN = Impl.nan
end

module Kernel
  def BigDecimal(value, digits = BigDecimal::Impl::OMITTED, exception: true)
    unless exception == true || exception == false
      raise ArgumentError, "expected true or false as exception: #{exception.inspect}"
    end
    unless BigDecimal::Impl::OMITTED.equal?(digits)
      digits = BigDecimal::Impl.to_int(digits)
      if digits < 0
        return nil unless exception
        raise ArgumentError, "negative precision"
      end
    end
    BigDecimal::Impl.convert(value, digits, exception)
  end
  private :BigDecimal
end
