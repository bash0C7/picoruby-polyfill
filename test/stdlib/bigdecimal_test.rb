require_relative "check"
require "rbconfig"

bigdecimal_gems = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems")
bigdecimal_dir = Dir.children(bigdecimal_gems).select { |n| n.start_with?("bigdecimal-") }.sort.last
$LOAD_PATH << File.join(bigdecimal_gems, bigdecimal_dir, "lib")

require "bigdecimal"
require "bigdecimal/util"

class CoerceSeven
  def coerce(x)
    [x, BigDecimal("7")]
  end
end

class CoerceTwo
  def coerce(x)
    [x, BigDecimal("2")]
  end
end

class CoerceNope
  def coerce(x)
    :nope
  end
end

class CoerceNil
  def coerce(x)
    nil
  end
end

class ToStrObj
  def to_str
    "12.5"
  end
end

class ToStrLoose
  def to_str
    "3.5x"
  end
end

def d(s)
  BigDecimal(s)
end

def s(x)
  case x
  when BigDecimal then x.to_s
  when Array then x.map { |e| s(e) }
  when Float then x.finite? ? x : x.to_s
  when Rational, Complex then x.inspect
  else x
  end
end

def with_mode(m)
  BigDecimal.save_rounding_mode do
    BigDecimal.mode(BigDecimal::ROUND_MODE, m)
    yield
  end
end

def with_limit(n)
  BigDecimal.save_limit do
    BigDecimal.limit(n)
    yield
  end
end

def with_exc(bits)
  BigDecimal.save_exception_mode do
    BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false)
    BigDecimal.mode(bits, true)
    yield
  end
end

def unesc(p)
  p.gsub("\\n", "\n").gsub("\\t", "\t").gsub("\\0", "\0")
end

def spec(tok)
  k = tok[0]
  v = tok[2, tok.size] || ""
  case k
  when "d" then BigDecimal(v)
  when "i" then v.to_i
  when "f"
    if v == "inf"
      Float::INFINITY
    elsif v == "-inf"
      -Float::INFINITY
    elsif v == "nan"
      Float::NAN
    else
      v.to_f
    end
  when "r"
    a, b = v.split("/")
    Rational(a.to_i, b.to_i)
  when "s" then unesc(v)
  when "y" then v.to_sym
  when "c"
    a, b = v.split(",")
    Complex(a.include?(".") ? a.to_f : a.to_i, b.include?(".") ? b.to_f : b.to_i)
  when "k" then BigDecimal.const_get(v.to_sym)
  when "o"
    case v
    when "seven" then CoerceSeven.new
    when "two" then CoerceTwo.new
    when "nope" then CoerceNope.new
    when "nil" then CoerceNil.new
    when "str" then ToStrObj.new
    when "loose" then ToStrLoose.new
    else Object.new
    end
  when "h"
    key, val = v.split("=", 2)
    { key.to_sym => spec(val) }
  when "N" then nil
  when "T" then true
  when "F" then false
  else raise "bad spec #{tok}"
  end
end

def wrapped(wr, &blk)
  return blk.call if wr.empty?
  k, v = wr[0]
  rest = wr[1, wr.size]
  inner = proc { wrapped(rest, &blk) }
  case k
  when "mode" then with_mode(v, &inner)
  when "limit" then with_limit(v, &inner)
  when "exc" then with_exc(v, &inner)
  else raise "bad wrapper #{k}"
  end
end

def safe
  s(yield)
rescue Exception => e
  "!#{e.class}: #{e.message}"
end

def pseudo(meth, a, args)
  b = args[0]
  n = args[1]
  case meth
  when "@props"
    s([a.precision, a.scale, a.precision_scale, a.n_significant_digits, a.exponent, a.sign, a.split])
  when "@arith"
    [safe { a + b }, safe { a - b }, safe { a * b }, safe { a / b }]
  when "@cmp"
    [safe { a <=> b }, safe { a == b }, safe { a === b }, safe { a.eql?(b) }, safe { a < b }, safe { a <= b }, safe { a > b }, safe { a >= b }]
  when "@modops"
    [safe { a % b }, safe { a.modulo(b) }, safe { a.remainder(b) }, safe { a.divmod(b) }, safe { a.div(b) }, safe { a.quo(b) }]
  when "@precops"
    [safe { a.add(b, n) }, safe { a.sub(b, n) }, safe { a.mult(b, n) }, safe { a.div(b, n) }, safe { a.quo(b, n) }]
  when "@limitops"
    [safe { a + b }, safe { a - b }, safe { a * b }, safe { a / b }, safe { a.add(b, 0) }, safe { a.mult(b, 0) }, safe { a.div(b, 0) }, safe { a.mult(b, 8) }, safe { a.add(b, 8) }]
  when "@unary"
    [safe { -a }, safe { +a }, safe { a.abs }, a.clone.equal?(a), a.dup.equal?(a), a.hash == a.hash]
  when "@roundall"
    if b.nil?
      [safe { a.round }, safe { a.truncate }, safe { a.floor }, safe { a.ceil }]
    else
      [safe { a.round(b) }, safe { a.truncate(b) }, safe { a.floor(b) }, safe { a.ceil(b) }]
    end
  when "@roundmodes"
    [0, 1, 2, -1, -2, -20, 20].map { |k| safe { a.round(k, b) } }
  when "@halfopts"
    h = { half: b }
    [safe { a.round(h) }, safe { a.round(0, h) }, safe { a.round(1, h) }, safe { a.round(-1, h) }]
  when "@samehash"
    a.hash == b.hash
  else raise "bad pseudo #{meth}"
  end
end

def call_row(recv_tok, meth, args, kw)
  return pseudo(meth, spec(recv_tok), args) if meth[0] == "@"
  if recv_tok == "$K"
    return kw.empty? ? BigDecimal(*args) : BigDecimal(*args, **kw)
  end
  recv = recv_tok == "$B" ? BigDecimal : spec(recv_tok)
  recv.__send__(meth, *args)
end

def run_row(toks)
  toks = toks.dup
  wr = []
  kw = {}
  while toks[0] && toks[0][0] == "%"
    t = toks.shift
    k, v = t[1, t.size].split("=", 2)
    wr << [k, v.include?(":") ? spec(v) : v.to_i]
  end
  while toks[-1] && toks[-1][0] == "&"
    t = toks.pop
    k, v = t[1, t.size].split("=", 2)
    kw[k.to_sym] = spec(v)
  end
  recv_tok = toks.shift
  meth = toks.shift
  args = toks.map { |t| spec(t) }
  r = wrapped(wr) { call_row(recv_tok, meth, args, kw) }
  s(r).inspect
rescue Exception => e
  "!#{e.class}: #{e.message}"
end

ROWS = []
ROWS << <<'ROWS_DATA'
Kernel#BigDecimal string "0"	$K	BigDecimal	s:0	"0.0"
Kernel#BigDecimal string "-0"	$K	BigDecimal	s:-0	"-0.0"
Kernel#BigDecimal string "+0"	$K	BigDecimal	s:+0	"0.0"
Kernel#BigDecimal string "0.0"	$K	BigDecimal	s:0.0	"0.0"
Kernel#BigDecimal string "1"	$K	BigDecimal	s:1	"0.1e1"
Kernel#BigDecimal string "-1"	$K	BigDecimal	s:-1	"-0.1e1"
Kernel#BigDecimal string "+1"	$K	BigDecimal	s:+1	"0.1e1"
Kernel#BigDecimal string "10"	$K	BigDecimal	s:10	"0.1e2"
Kernel#BigDecimal string "0.1"	$K	BigDecimal	s:0.1	"0.1e0"
Kernel#BigDecimal string "-0.1"	$K	BigDecimal	s:-0.1	"-0.1e0"
Kernel#BigDecimal string "1.5"	$K	BigDecimal	s:1.5	"0.15e1"
Kernel#BigDecimal string "123.456"	$K	BigDecimal	s:123.456	"0.123456e3"
Kernel#BigDecimal string "-123.456"	$K	BigDecimal	s:-123.456	"-0.123456e3"
Kernel#BigDecimal string "0.000123"	$K	BigDecimal	s:0.000123	"0.123e-3"
Kernel#BigDecimal string "123456789012345678901234567890"	$K	BigDecimal	s:123456789012345678901234567890	"0.12345678901234567890123456789e30"
Kernel#BigDecimal string "0.123456789012345678901234567890"	$K	BigDecimal	s:0.123456789012345678901234567890	"0.12345678901234567890123456789e0"
Kernel#BigDecimal string "1e5"	$K	BigDecimal	s:1e5	"0.1e6"
Kernel#BigDecimal string "1E5"	$K	BigDecimal	s:1E5	"0.1e6"
Kernel#BigDecimal string "1d5"	$K	BigDecimal	s:1d5	"0.1e6"
Kernel#BigDecimal string "1D-5"	$K	BigDecimal	s:1D-5	"0.1e-4"
Kernel#BigDecimal string "1e+5"	$K	BigDecimal	s:1e+5	"0.1e6"
Kernel#BigDecimal string "1e-5"	$K	BigDecimal	s:1e-5	"0.1e-4"
Kernel#BigDecimal string "1.5e3"	$K	BigDecimal	s:1.5e3	"0.15e4"
Kernel#BigDecimal string "-1.5e-3"	$K	BigDecimal	s:-1.5e-3	"-0.15e-2"
Kernel#BigDecimal string "12345.6789e-2"	$K	BigDecimal	s:12345.6789e-2	"0.123456789e3"
Kernel#BigDecimal string "0e5"	$K	BigDecimal	s:0e5	"0.0"
Kernel#BigDecimal string "0.000e-5"	$K	BigDecimal	s:0.000e-5	"0.0"
Kernel#BigDecimal string " 1 "	$K	BigDecimal	s: 1 	"0.1e1"
Kernel#BigDecimal string "\\t1\\n"	$K	BigDecimal	s:\t1\n	"0.1e1"
Kernel#BigDecimal string " -1.5 "	$K	BigDecimal	s: -1.5 	"-0.15e1"
Kernel#BigDecimal string "1_000"	$K	BigDecimal	s:1_000	"0.1e4"
Kernel#BigDecimal string "1_000.000_1"	$K	BigDecimal	s:1_000.000_1	"0.10000001e4"
Kernel#BigDecimal string "1e1_0"	$K	BigDecimal	s:1e1_0	"0.1e11"
Kernel#BigDecimal string "0001"	$K	BigDecimal	s:0001	"0.1e1"
Kernel#BigDecimal string "00.00100"	$K	BigDecimal	s:00.00100	"0.1e-2"
Kernel#BigDecimal string "1."	$K	BigDecimal	s:1.	"0.1e1"
Kernel#BigDecimal string ".5"	$K	BigDecimal	s:.5	"0.5e0"
Kernel#BigDecimal string "-.5"	$K	BigDecimal	s:-.5	"-0.5e0"
Kernel#BigDecimal string "+.5"	$K	BigDecimal	s:+.5	"0.5e0"
Kernel#BigDecimal string "5."	$K	BigDecimal	s:5.	"0.5e1"
Kernel#BigDecimal string "1_"	$K	BigDecimal	s:1_	"0.1e1"
Kernel#BigDecimal string "Infinity"	$K	BigDecimal	s:Infinity	"Infinity"
Kernel#BigDecimal string "+Infinity"	$K	BigDecimal	s:+Infinity	"Infinity"
Kernel#BigDecimal string "-Infinity"	$K	BigDecimal	s:-Infinity	"-Infinity"
Kernel#BigDecimal string " Infinity "	$K	BigDecimal	s: Infinity 	"Infinity"
Kernel#BigDecimal string "NaN"	$K	BigDecimal	s:NaN	"NaN"
Kernel#BigDecimal string " NaN "	$K	BigDecimal	s: NaN 	"NaN"
Kernel#BigDecimal string "#1"	$K	BigDecimal	s:#1	"0.1e1"
Kernel#BigDecimal string "#1.5"	$K	BigDecimal	s:#1.5	"0.15e1"
Kernel#BigDecimal string "1e400"	$K	BigDecimal	s:1e400	"0.1e401"
Kernel#BigDecimal string "1e-400"	$K	BigDecimal	s:1e-400	"0.1e-399"
Kernel#BigDecimal string "-1e400"	$K	BigDecimal	s:-1e400	"-0.1e401"
Kernel#BigDecimal string "1e9223372036854775807"	$K	BigDecimal	s:1e9223372036854775807	"Infinity"
Kernel#BigDecimal string "1e-9223372036854775808"	$K	BigDecimal	s:1e-9223372036854775808	"0.1e-9223372036854775807"
Kernel#BigDecimal string "1e9223372036854775800"	$K	BigDecimal	s:1e9223372036854775800	"Infinity"
Kernel#BigDecimal string "1e9223372036854775799"	$K	BigDecimal	s:1e9223372036854775799	"0.1e9223372036854775800"
Kernel#BigDecimal string "1e99999999999999999999999"	$K	BigDecimal	s:1e99999999999999999999999	"Infinity"
Kernel#BigDecimal string "1e-99999999999999999999999"	$K	BigDecimal	s:1e-99999999999999999999999	"0.0"
Kernel#BigDecimal string "0e99999999999999999999999"	$K	BigDecimal	s:0e99999999999999999999999	"0.0"
Kernel#BigDecimal string "9999999999.9999999999"	$K	BigDecimal	s:9999999999.9999999999	"0.99999999999999999999e10"
Kernel#BigDecimal string "10000000000000000000000000000000000000000"	$K	BigDecimal	s:10000000000000000000000000000000000000000	"0.1e41"
Kernel#BigDecimal string "0.00000000000000000000000000000000000000001"	$K	BigDecimal	s:0.00000000000000000000000000000000000000001	"0.1e-40"
Kernel#BigDecimal invalid string ""	$K	BigDecimal	s:	!ArgumentError: invalid value for BigDecimal(): ""
Kernel#BigDecimal invalid string "" exception false	$K	BigDecimal	s:	&exception=F	nil
Kernel#BigDecimal invalid string " "	$K	BigDecimal	s: 	!ArgumentError: invalid value for BigDecimal(): " "
Kernel#BigDecimal invalid string " " exception false	$K	BigDecimal	s: 	&exception=F	nil
Kernel#BigDecimal invalid string "-"	$K	BigDecimal	s:-	!ArgumentError: invalid value for BigDecimal(): "-"
Kernel#BigDecimal invalid string "-" exception false	$K	BigDecimal	s:-	&exception=F	nil
Kernel#BigDecimal invalid string "+"	$K	BigDecimal	s:+	!ArgumentError: invalid value for BigDecimal(): "+"
Kernel#BigDecimal invalid string "+" exception false	$K	BigDecimal	s:+	&exception=F	nil
Kernel#BigDecimal invalid string "--1"	$K	BigDecimal	s:--1	!ArgumentError: invalid value for BigDecimal(): "--1"
Kernel#BigDecimal invalid string "--1" exception false	$K	BigDecimal	s:--1	&exception=F	nil
Kernel#BigDecimal invalid string "+-1"	$K	BigDecimal	s:+-1	!ArgumentError: invalid value for BigDecimal(): "+-1"
Kernel#BigDecimal invalid string "+-1" exception false	$K	BigDecimal	s:+-1	&exception=F	nil
Kernel#BigDecimal invalid string "1.2.3"	$K	BigDecimal	s:1.2.3	!ArgumentError: invalid value for BigDecimal(): "1.2.3"
Kernel#BigDecimal invalid string "1.2.3" exception false	$K	BigDecimal	s:1.2.3	&exception=F	nil
Kernel#BigDecimal invalid string "1,5"	$K	BigDecimal	s:1,5	!ArgumentError: invalid value for BigDecimal(): "1,5"
Kernel#BigDecimal invalid string "1,5" exception false	$K	BigDecimal	s:1,5	&exception=F	nil
Kernel#BigDecimal invalid string "0x1A"	$K	BigDecimal	s:0x1A	!ArgumentError: invalid value for BigDecimal(): "0x1A"
Kernel#BigDecimal invalid string "0x1A" exception false	$K	BigDecimal	s:0x1A	&exception=F	nil
Kernel#BigDecimal invalid string "12abc"	$K	BigDecimal	s:12abc	!ArgumentError: invalid value for BigDecimal(): "12abc"
Kernel#BigDecimal invalid string "12abc" exception false	$K	BigDecimal	s:12abc	&exception=F	nil
Kernel#BigDecimal invalid string "abc"	$K	BigDecimal	s:abc	!ArgumentError: invalid value for BigDecimal(): "abc"
Kernel#BigDecimal invalid string "abc" exception false	$K	BigDecimal	s:abc	&exception=F	nil
Kernel#BigDecimal invalid string "1 2"	$K	BigDecimal	s:1 2	!ArgumentError: invalid value for BigDecimal(): "1 2"
Kernel#BigDecimal invalid string "1 2" exception false	$K	BigDecimal	s:1 2	&exception=F	nil
Kernel#BigDecimal invalid string "1e"	$K	BigDecimal	s:1e	!ArgumentError: invalid value for BigDecimal(): "1e"
Kernel#BigDecimal invalid string "1e" exception false	$K	BigDecimal	s:1e	&exception=F	nil
Kernel#BigDecimal invalid string "1e+"	$K	BigDecimal	s:1e+	!ArgumentError: invalid value for BigDecimal(): "1e+"
Kernel#BigDecimal invalid string "1e+" exception false	$K	BigDecimal	s:1e+	&exception=F	nil
Kernel#BigDecimal invalid string "e5"	$K	BigDecimal	s:e5	!ArgumentError: invalid value for BigDecimal(): "e5"
Kernel#BigDecimal invalid string "e5" exception false	$K	BigDecimal	s:e5	&exception=F	nil
Kernel#BigDecimal invalid string "1e5.5"	$K	BigDecimal	s:1e5.5	!ArgumentError: invalid value for BigDecimal(): "1e5.5"
Kernel#BigDecimal invalid string "1e5.5" exception false	$K	BigDecimal	s:1e5.5	&exception=F	nil
Kernel#BigDecimal invalid string "1e_10"	$K	BigDecimal	s:1e_10	!ArgumentError: invalid value for BigDecimal(): "1e_10"
Kernel#BigDecimal invalid string "1e_10" exception false	$K	BigDecimal	s:1e_10	&exception=F	nil
Kernel#BigDecimal invalid string "_1"	$K	BigDecimal	s:_1	!ArgumentError: invalid value for BigDecimal(): "_1"
Kernel#BigDecimal invalid string "_1" exception false	$K	BigDecimal	s:_1	&exception=F	nil
Kernel#BigDecimal invalid string "1__0"	$K	BigDecimal	s:1__0	!ArgumentError: invalid value for BigDecimal(): "1__0"
Kernel#BigDecimal invalid string "1__0" exception false	$K	BigDecimal	s:1__0	&exception=F	nil
Kernel#BigDecimal invalid string "1_.5"	$K	BigDecimal	s:1_.5	!ArgumentError: invalid value for BigDecimal(): "1_.5"
Kernel#BigDecimal invalid string "1_.5" exception false	$K	BigDecimal	s:1_.5	&exception=F	nil
Kernel#BigDecimal invalid string "1._5"	$K	BigDecimal	s:1._5	!ArgumentError: invalid value for BigDecimal(): "1._5"
Kernel#BigDecimal invalid string "1._5" exception false	$K	BigDecimal	s:1._5	&exception=F	nil
Kernel#BigDecimal invalid string "1.5_"	$K	BigDecimal	s:1.5_	!ArgumentError: invalid value for BigDecimal(): "1.5_"
Kernel#BigDecimal invalid string "1.5_" exception false	$K	BigDecimal	s:1.5_	&exception=F	nil
Kernel#BigDecimal invalid string "infinity"	$K	BigDecimal	s:infinity	!ArgumentError: invalid value for BigDecimal(): "infinity"
Kernel#BigDecimal invalid string "infinity" exception false	$K	BigDecimal	s:infinity	&exception=F	nil
Kernel#BigDecimal invalid string "INF"	$K	BigDecimal	s:INF	!ArgumentError: invalid value for BigDecimal(): "INF"
Kernel#BigDecimal invalid string "INF" exception false	$K	BigDecimal	s:INF	&exception=F	nil
Kernel#BigDecimal invalid string "-NaN"	$K	BigDecimal	s:-NaN	!ArgumentError: invalid value for BigDecimal(): "-NaN"
Kernel#BigDecimal invalid string "-NaN" exception false	$K	BigDecimal	s:-NaN	&exception=F	nil
Kernel#BigDecimal invalid string "+NaN"	$K	BigDecimal	s:+NaN	!ArgumentError: invalid value for BigDecimal(): "+NaN"
Kernel#BigDecimal invalid string "+NaN" exception false	$K	BigDecimal	s:+NaN	&exception=F	nil
Kernel#BigDecimal invalid string "NaN1"	$K	BigDecimal	s:NaN1	!ArgumentError: invalid value for BigDecimal(): "NaN1"
Kernel#BigDecimal invalid string "NaN1" exception false	$K	BigDecimal	s:NaN1	&exception=F	nil
Kernel#BigDecimal invalid string "Infinity1"	$K	BigDecimal	s:Infinity1	!ArgumentError: invalid value for BigDecimal(): "Infinity1"
Kernel#BigDecimal invalid string "Infinity1" exception false	$K	BigDecimal	s:Infinity1	&exception=F	nil
Kernel#BigDecimal invalid string "."	$K	BigDecimal	s:.	!ArgumentError: invalid value for BigDecimal(): "."
Kernel#BigDecimal invalid string "." exception false	$K	BigDecimal	s:.	&exception=F	nil
Kernel#BigDecimal invalid string "1e5x"	$K	BigDecimal	s:1e5x	!ArgumentError: invalid value for BigDecimal(): "1e5x"
Kernel#BigDecimal invalid string "1e5x" exception false	$K	BigDecimal	s:1e5x	&exception=F	nil
Kernel#BigDecimal invalid string "1.5 x"	$K	BigDecimal	s:1.5 x	!ArgumentError: invalid value for BigDecimal(): "1.5 x"
Kernel#BigDecimal invalid string "1.5 x" exception false	$K	BigDecimal	s:1.5 x	&exception=F	nil
Kernel#BigDecimal invalid string "1\\0"	$K	BigDecimal	s:1\0	!ArgumentError: string contains null byte
Kernel#BigDecimal invalid string "1\\0" exception false	$K	BigDecimal	s:1\0	&exception=F	nil
Kernel#BigDecimal integer 0	$K	BigDecimal	i:0	"0.0"
Kernel#BigDecimal integer 0 ignores digits	$K	BigDecimal	i:0	i:2	"0.0"
Kernel#BigDecimal integer 1	$K	BigDecimal	i:1	"0.1e1"
Kernel#BigDecimal integer 1 ignores digits	$K	BigDecimal	i:1	i:2	"0.1e1"
Kernel#BigDecimal integer -1	$K	BigDecimal	i:-1	"-0.1e1"
Kernel#BigDecimal integer -1 ignores digits	$K	BigDecimal	i:-1	i:2	"-0.1e1"
Kernel#BigDecimal integer 123	$K	BigDecimal	i:123	"0.123e3"
Kernel#BigDecimal integer 123 ignores digits	$K	BigDecimal	i:123	i:2	"0.123e3"
Kernel#BigDecimal integer 100000000000000000000	$K	BigDecimal	i:100000000000000000000	"0.1e21"
Kernel#BigDecimal integer 100000000000000000000 ignores digits	$K	BigDecimal	i:100000000000000000000	i:2	"0.1e21"
Kernel#BigDecimal integer -100000000000000000000	$K	BigDecimal	i:-100000000000000000000	"-0.1e21"
Kernel#BigDecimal integer -100000000000000000000 ignores digits	$K	BigDecimal	i:-100000000000000000000	i:2	"-0.1e21"
Kernel#BigDecimal integer 18446744073709551616	$K	BigDecimal	i:18446744073709551616	"0.18446744073709551616e20"
Kernel#BigDecimal integer 18446744073709551616 ignores digits	$K	BigDecimal	i:18446744073709551616	i:2	"0.18446744073709551616e20"
Kernel#BigDecimal integer 1267650600228229401496703205376	$K	BigDecimal	i:1267650600228229401496703205376	"0.1267650600228229401496703205376e31"
Kernel#BigDecimal integer 1267650600228229401496703205376 ignores digits	$K	BigDecimal	i:1267650600228229401496703205376	i:2	"0.1267650600228229401496703205376e31"
Kernel#BigDecimal integer 12345678901234567890123	$K	BigDecimal	i:12345678901234567890123	"0.12345678901234567890123e23"
Kernel#BigDecimal integer 12345678901234567890123 ignores digits	$K	BigDecimal	i:12345678901234567890123	i:2	"0.12345678901234567890123e23"
Kernel#BigDecimal float 0.0	$K	BigDecimal	f:0.0	"0.0"
Kernel#BigDecimal float 0.0 digits 0	$K	BigDecimal	f:0.0	i:0	"0.0"
Kernel#BigDecimal float 0.0 digits 1	$K	BigDecimal	f:0.0	i:1	"0.0"
Kernel#BigDecimal float 0.0 digits 2	$K	BigDecimal	f:0.0	i:2	"0.0"
Kernel#BigDecimal float 0.0 digits 3	$K	BigDecimal	f:0.0	i:3	"0.0"
Kernel#BigDecimal float 0.0 digits 5	$K	BigDecimal	f:0.0	i:5	"0.0"
Kernel#BigDecimal float 0.0 digits 9	$K	BigDecimal	f:0.0	i:9	"0.0"
Kernel#BigDecimal float 0.0 digits 14	$K	BigDecimal	f:0.0	i:14	"0.0"
Kernel#BigDecimal float 0.0 digits 15	$K	BigDecimal	f:0.0	i:15	"0.0"
Kernel#BigDecimal float 0.0 digits 16	$K	BigDecimal	f:0.0	i:16	"0.0"
Kernel#BigDecimal float 0.0 digits 17	$K	BigDecimal	f:0.0	i:17	"0.0"
Kernel#BigDecimal float 0.0 digits 17 exception false	$K	BigDecimal	f:0.0	i:17	&exception=F	"0.0"
Kernel#BigDecimal float -0.0	$K	BigDecimal	f:-0.0	"-0.0"
Kernel#BigDecimal float -0.0 digits 0	$K	BigDecimal	f:-0.0	i:0	"-0.0"
Kernel#BigDecimal float -0.0 digits 1	$K	BigDecimal	f:-0.0	i:1	"-0.0"
Kernel#BigDecimal float -0.0 digits 2	$K	BigDecimal	f:-0.0	i:2	"-0.0"
Kernel#BigDecimal float -0.0 digits 3	$K	BigDecimal	f:-0.0	i:3	"-0.0"
Kernel#BigDecimal float -0.0 digits 5	$K	BigDecimal	f:-0.0	i:5	"-0.0"
Kernel#BigDecimal float -0.0 digits 9	$K	BigDecimal	f:-0.0	i:9	"-0.0"
Kernel#BigDecimal float -0.0 digits 14	$K	BigDecimal	f:-0.0	i:14	"-0.0"
Kernel#BigDecimal float -0.0 digits 15	$K	BigDecimal	f:-0.0	i:15	"-0.0"
Kernel#BigDecimal float -0.0 digits 16	$K	BigDecimal	f:-0.0	i:16	"-0.0"
Kernel#BigDecimal float -0.0 digits 17	$K	BigDecimal	f:-0.0	i:17	"-0.0"
Kernel#BigDecimal float -0.0 digits 17 exception false	$K	BigDecimal	f:-0.0	i:17	&exception=F	"-0.0"
Kernel#BigDecimal float 0.1	$K	BigDecimal	f:0.1	"0.1e0"
Kernel#BigDecimal float 0.1 digits 0	$K	BigDecimal	f:0.1	i:0	"0.1e0"
Kernel#BigDecimal float 0.1 digits 1	$K	BigDecimal	f:0.1	i:1	"0.1e0"
Kernel#BigDecimal float 0.1 digits 2	$K	BigDecimal	f:0.1	i:2	"0.1e0"
Kernel#BigDecimal float 0.1 digits 3	$K	BigDecimal	f:0.1	i:3	"0.1e0"
Kernel#BigDecimal float 0.1 digits 5	$K	BigDecimal	f:0.1	i:5	"0.1e0"
Kernel#BigDecimal float 0.1 digits 9	$K	BigDecimal	f:0.1	i:9	"0.1e0"
Kernel#BigDecimal float 0.1 digits 14	$K	BigDecimal	f:0.1	i:14	"0.1e0"
Kernel#BigDecimal float 0.1 digits 15	$K	BigDecimal	f:0.1	i:15	"0.1e0"
Kernel#BigDecimal float 0.1 digits 16	$K	BigDecimal	f:0.1	i:16	"0.1e0"
Kernel#BigDecimal float 0.1 digits 17	$K	BigDecimal	f:0.1	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.1 digits 17 exception false	$K	BigDecimal	f:0.1	i:17	&exception=F	nil
Kernel#BigDecimal float 0.5	$K	BigDecimal	f:0.5	"0.5e0"
Kernel#BigDecimal float 0.5 digits 0	$K	BigDecimal	f:0.5	i:0	"0.5e0"
Kernel#BigDecimal float 0.5 digits 1	$K	BigDecimal	f:0.5	i:1	"0.5e0"
Kernel#BigDecimal float 0.5 digits 2	$K	BigDecimal	f:0.5	i:2	"0.5e0"
Kernel#BigDecimal float 0.5 digits 3	$K	BigDecimal	f:0.5	i:3	"0.5e0"
Kernel#BigDecimal float 0.5 digits 5	$K	BigDecimal	f:0.5	i:5	"0.5e0"
Kernel#BigDecimal float 0.5 digits 9	$K	BigDecimal	f:0.5	i:9	"0.5e0"
Kernel#BigDecimal float 0.5 digits 14	$K	BigDecimal	f:0.5	i:14	"0.5e0"
Kernel#BigDecimal float 0.5 digits 15	$K	BigDecimal	f:0.5	i:15	"0.5e0"
Kernel#BigDecimal float 0.5 digits 16	$K	BigDecimal	f:0.5	i:16	"0.5e0"
Kernel#BigDecimal float 0.5 digits 17	$K	BigDecimal	f:0.5	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.5 digits 17 exception false	$K	BigDecimal	f:0.5	i:17	&exception=F	nil
Kernel#BigDecimal float 1.0	$K	BigDecimal	f:1.0	"0.1e1"
Kernel#BigDecimal float 1.0 digits 0	$K	BigDecimal	f:1.0	i:0	"0.1e1"
Kernel#BigDecimal float 1.0 digits 1	$K	BigDecimal	f:1.0	i:1	"0.1e1"
Kernel#BigDecimal float 1.0 digits 2	$K	BigDecimal	f:1.0	i:2	"0.1e1"
Kernel#BigDecimal float 1.0 digits 3	$K	BigDecimal	f:1.0	i:3	"0.1e1"
Kernel#BigDecimal float 1.0 digits 5	$K	BigDecimal	f:1.0	i:5	"0.1e1"
Kernel#BigDecimal float 1.0 digits 9	$K	BigDecimal	f:1.0	i:9	"0.1e1"
Kernel#BigDecimal float 1.0 digits 14	$K	BigDecimal	f:1.0	i:14	"0.1e1"
Kernel#BigDecimal float 1.0 digits 15	$K	BigDecimal	f:1.0	i:15	"0.1e1"
Kernel#BigDecimal float 1.0 digits 16	$K	BigDecimal	f:1.0	i:16	"0.1e1"
Kernel#BigDecimal float 1.0 digits 17	$K	BigDecimal	f:1.0	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1.0 digits 17 exception false	$K	BigDecimal	f:1.0	i:17	&exception=F	nil
Kernel#BigDecimal float -1.5	$K	BigDecimal	f:-1.5	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 0	$K	BigDecimal	f:-1.5	i:0	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 1	$K	BigDecimal	f:-1.5	i:1	"-0.2e1"
Kernel#BigDecimal float -1.5 digits 2	$K	BigDecimal	f:-1.5	i:2	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 3	$K	BigDecimal	f:-1.5	i:3	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 5	$K	BigDecimal	f:-1.5	i:5	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 9	$K	BigDecimal	f:-1.5	i:9	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 14	$K	BigDecimal	f:-1.5	i:14	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 15	$K	BigDecimal	f:-1.5	i:15	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 16	$K	BigDecimal	f:-1.5	i:16	"-0.15e1"
Kernel#BigDecimal float -1.5 digits 17	$K	BigDecimal	f:-1.5	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float -1.5 digits 17 exception false	$K	BigDecimal	f:-1.5	i:17	&exception=F	nil
Kernel#BigDecimal float 3.14159	$K	BigDecimal	f:3.14159	"0.314159e1"
Kernel#BigDecimal float 3.14159 digits 0	$K	BigDecimal	f:3.14159	i:0	"0.314159e1"
Kernel#BigDecimal float 3.14159 digits 1	$K	BigDecimal	f:3.14159	i:1	"0.3e1"
Kernel#BigDecimal float 3.14159 digits 2	$K	BigDecimal	f:3.14159	i:2	"0.31e1"
Kernel#BigDecimal float 3.14159 digits 3	$K	BigDecimal	f:3.14159	i:3	"0.314e1"
Kernel#BigDecimal float 3.14159 digits 5	$K	BigDecimal	f:3.14159	i:5	"0.31416e1"
Kernel#BigDecimal float 3.14159 digits 9	$K	BigDecimal	f:3.14159	i:9	"0.314159e1"
Kernel#BigDecimal float 3.14159 digits 14	$K	BigDecimal	f:3.14159	i:14	"0.314159e1"
Kernel#BigDecimal float 3.14159 digits 15	$K	BigDecimal	f:3.14159	i:15	"0.314159e1"
Kernel#BigDecimal float 3.14159 digits 16	$K	BigDecimal	f:3.14159	i:16	"0.314159e1"
Kernel#BigDecimal float 3.14159 digits 17	$K	BigDecimal	f:3.14159	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 3.14159 digits 17 exception false	$K	BigDecimal	f:3.14159	i:17	&exception=F	nil
Kernel#BigDecimal float 0.3333333333333333	$K	BigDecimal	f:0.3333333333333333	"0.3333333333333333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 0	$K	BigDecimal	f:0.3333333333333333	i:0	"0.3333333333333333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 1	$K	BigDecimal	f:0.3333333333333333	i:1	"0.3e0"
Kernel#BigDecimal float 0.3333333333333333 digits 2	$K	BigDecimal	f:0.3333333333333333	i:2	"0.33e0"
Kernel#BigDecimal float 0.3333333333333333 digits 3	$K	BigDecimal	f:0.3333333333333333	i:3	"0.333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 5	$K	BigDecimal	f:0.3333333333333333	i:5	"0.33333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 9	$K	BigDecimal	f:0.3333333333333333	i:9	"0.333333333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 14	$K	BigDecimal	f:0.3333333333333333	i:14	"0.33333333333333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 15	$K	BigDecimal	f:0.3333333333333333	i:15	"0.333333333333333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 16	$K	BigDecimal	f:0.3333333333333333	i:16	"0.3333333333333333e0"
Kernel#BigDecimal float 0.3333333333333333 digits 17	$K	BigDecimal	f:0.3333333333333333	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.3333333333333333 digits 17 exception false	$K	BigDecimal	f:0.3333333333333333	i:17	&exception=F	nil
Kernel#BigDecimal float 0.6666666666666666	$K	BigDecimal	f:0.6666666666666666	"0.6666666666666666e0"
Kernel#BigDecimal float 0.6666666666666666 digits 0	$K	BigDecimal	f:0.6666666666666666	i:0	"0.6666666666666666e0"
Kernel#BigDecimal float 0.6666666666666666 digits 1	$K	BigDecimal	f:0.6666666666666666	i:1	"0.7e0"
Kernel#BigDecimal float 0.6666666666666666 digits 2	$K	BigDecimal	f:0.6666666666666666	i:2	"0.67e0"
Kernel#BigDecimal float 0.6666666666666666 digits 3	$K	BigDecimal	f:0.6666666666666666	i:3	"0.667e0"
Kernel#BigDecimal float 0.6666666666666666 digits 5	$K	BigDecimal	f:0.6666666666666666	i:5	"0.66667e0"
Kernel#BigDecimal float 0.6666666666666666 digits 9	$K	BigDecimal	f:0.6666666666666666	i:9	"0.666666667e0"
Kernel#BigDecimal float 0.6666666666666666 digits 14	$K	BigDecimal	f:0.6666666666666666	i:14	"0.66666666666667e0"
Kernel#BigDecimal float 0.6666666666666666 digits 15	$K	BigDecimal	f:0.6666666666666666	i:15	"0.666666666666667e0"
Kernel#BigDecimal float 0.6666666666666666 digits 16	$K	BigDecimal	f:0.6666666666666666	i:16	"0.6666666666666666e0"
Kernel#BigDecimal float 0.6666666666666666 digits 17	$K	BigDecimal	f:0.6666666666666666	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.6666666666666666 digits 17 exception false	$K	BigDecimal	f:0.6666666666666666	i:17	&exception=F	nil
Kernel#BigDecimal float 1e10	$K	BigDecimal	f:1e10	"0.1e11"
Kernel#BigDecimal float 1e10 digits 0	$K	BigDecimal	f:1e10	i:0	"0.1e11"
Kernel#BigDecimal float 1e10 digits 1	$K	BigDecimal	f:1e10	i:1	"0.1e11"
Kernel#BigDecimal float 1e10 digits 2	$K	BigDecimal	f:1e10	i:2	"0.1e11"
Kernel#BigDecimal float 1e10 digits 3	$K	BigDecimal	f:1e10	i:3	"0.1e11"
Kernel#BigDecimal float 1e10 digits 5	$K	BigDecimal	f:1e10	i:5	"0.1e11"
Kernel#BigDecimal float 1e10 digits 9	$K	BigDecimal	f:1e10	i:9	"0.1e11"
Kernel#BigDecimal float 1e10 digits 14	$K	BigDecimal	f:1e10	i:14	"0.1e11"
Kernel#BigDecimal float 1e10 digits 15	$K	BigDecimal	f:1e10	i:15	"0.1e11"
Kernel#BigDecimal float 1e10 digits 16	$K	BigDecimal	f:1e10	i:16	"0.1e11"
Kernel#BigDecimal float 1e10 digits 17	$K	BigDecimal	f:1e10	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1e10 digits 17 exception false	$K	BigDecimal	f:1e10	i:17	&exception=F	nil
Kernel#BigDecimal float 1e-10	$K	BigDecimal	f:1e-10	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 0	$K	BigDecimal	f:1e-10	i:0	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 1	$K	BigDecimal	f:1e-10	i:1	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 2	$K	BigDecimal	f:1e-10	i:2	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 3	$K	BigDecimal	f:1e-10	i:3	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 5	$K	BigDecimal	f:1e-10	i:5	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 9	$K	BigDecimal	f:1e-10	i:9	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 14	$K	BigDecimal	f:1e-10	i:14	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 15	$K	BigDecimal	f:1e-10	i:15	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 16	$K	BigDecimal	f:1e-10	i:16	"0.1e-9"
Kernel#BigDecimal float 1e-10 digits 17	$K	BigDecimal	f:1e-10	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1e-10 digits 17 exception false	$K	BigDecimal	f:1e-10	i:17	&exception=F	nil
Kernel#BigDecimal float 1e20	$K	BigDecimal	f:1e20	"0.1e21"
Kernel#BigDecimal float 1e20 digits 0	$K	BigDecimal	f:1e20	i:0	"0.1e21"
Kernel#BigDecimal float 1e20 digits 1	$K	BigDecimal	f:1e20	i:1	"0.1e21"
Kernel#BigDecimal float 1e20 digits 2	$K	BigDecimal	f:1e20	i:2	"0.1e21"
Kernel#BigDecimal float 1e20 digits 3	$K	BigDecimal	f:1e20	i:3	"0.1e21"
Kernel#BigDecimal float 1e20 digits 5	$K	BigDecimal	f:1e20	i:5	"0.1e21"
Kernel#BigDecimal float 1e20 digits 9	$K	BigDecimal	f:1e20	i:9	"0.1e21"
Kernel#BigDecimal float 1e20 digits 14	$K	BigDecimal	f:1e20	i:14	"0.1e21"
Kernel#BigDecimal float 1e20 digits 15	$K	BigDecimal	f:1e20	i:15	"0.1e21"
Kernel#BigDecimal float 1e20 digits 16	$K	BigDecimal	f:1e20	i:16	"0.1e21"
Kernel#BigDecimal float 1e20 digits 17	$K	BigDecimal	f:1e20	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1e20 digits 17 exception false	$K	BigDecimal	f:1e20	i:17	&exception=F	nil
Kernel#BigDecimal float 1e22	$K	BigDecimal	f:1e22	"0.1e23"
Kernel#BigDecimal float 1e22 digits 0	$K	BigDecimal	f:1e22	i:0	"0.1e23"
Kernel#BigDecimal float 1e22 digits 1	$K	BigDecimal	f:1e22	i:1	"0.1e23"
Kernel#BigDecimal float 1e22 digits 2	$K	BigDecimal	f:1e22	i:2	"0.1e23"
Kernel#BigDecimal float 1e22 digits 3	$K	BigDecimal	f:1e22	i:3	"0.1e23"
Kernel#BigDecimal float 1e22 digits 5	$K	BigDecimal	f:1e22	i:5	"0.1e23"
Kernel#BigDecimal float 1e22 digits 9	$K	BigDecimal	f:1e22	i:9	"0.1e23"
Kernel#BigDecimal float 1e22 digits 14	$K	BigDecimal	f:1e22	i:14	"0.1e23"
Kernel#BigDecimal float 1e22 digits 15	$K	BigDecimal	f:1e22	i:15	"0.1e23"
Kernel#BigDecimal float 1e22 digits 16	$K	BigDecimal	f:1e22	i:16	"0.1e23"
Kernel#BigDecimal float 1e22 digits 17	$K	BigDecimal	f:1e22	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1e22 digits 17 exception false	$K	BigDecimal	f:1e22	i:17	&exception=F	nil
Kernel#BigDecimal float 1e23	$K	BigDecimal	f:1e23	"0.1e24"
Kernel#BigDecimal float 1e23 digits 0	$K	BigDecimal	f:1e23	i:0	"0.1e24"
Kernel#BigDecimal float 1e23 digits 1	$K	BigDecimal	f:1e23	i:1	"0.1e24"
Kernel#BigDecimal float 1e23 digits 2	$K	BigDecimal	f:1e23	i:2	"0.1e24"
Kernel#BigDecimal float 1e23 digits 3	$K	BigDecimal	f:1e23	i:3	"0.1e24"
Kernel#BigDecimal float 1e23 digits 5	$K	BigDecimal	f:1e23	i:5	"0.1e24"
Kernel#BigDecimal float 1e23 digits 9	$K	BigDecimal	f:1e23	i:9	"0.1e24"
Kernel#BigDecimal float 1e23 digits 14	$K	BigDecimal	f:1e23	i:14	"0.1e24"
Kernel#BigDecimal float 1e23 digits 15	$K	BigDecimal	f:1e23	i:15	"0.1e24"
Kernel#BigDecimal float 1e23 digits 16	$K	BigDecimal	f:1e23	i:16	"0.9999999999999999e23"
Kernel#BigDecimal float 1e23 digits 17	$K	BigDecimal	f:1e23	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1e23 digits 17 exception false	$K	BigDecimal	f:1e23	i:17	&exception=F	nil
Kernel#BigDecimal float 123456789.123456789	$K	BigDecimal	f:123456789.123456789	"0.1234567891234567e9"
Kernel#BigDecimal float 123456789.123456789 digits 0	$K	BigDecimal	f:123456789.123456789	i:0	"0.1234567891234567e9"
Kernel#BigDecimal float 123456789.123456789 digits 1	$K	BigDecimal	f:123456789.123456789	i:1	"0.1e9"
Kernel#BigDecimal float 123456789.123456789 digits 2	$K	BigDecimal	f:123456789.123456789	i:2	"0.12e9"
Kernel#BigDecimal float 123456789.123456789 digits 3	$K	BigDecimal	f:123456789.123456789	i:3	"0.123e9"
Kernel#BigDecimal float 123456789.123456789 digits 5	$K	BigDecimal	f:123456789.123456789	i:5	"0.12346e9"
Kernel#BigDecimal float 123456789.123456789 digits 9	$K	BigDecimal	f:123456789.123456789	i:9	"0.123456789e9"
Kernel#BigDecimal float 123456789.123456789 digits 14	$K	BigDecimal	f:123456789.123456789	i:14	"0.12345678912346e9"
Kernel#BigDecimal float 123456789.123456789 digits 15	$K	BigDecimal	f:123456789.123456789	i:15	"0.123456789123457e9"
Kernel#BigDecimal float 123456789.123456789 digits 16	$K	BigDecimal	f:123456789.123456789	i:16	"0.1234567891234568e9"
Kernel#BigDecimal float 123456789.123456789 digits 17	$K	BigDecimal	f:123456789.123456789	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 123456789.123456789 digits 17 exception false	$K	BigDecimal	f:123456789.123456789	i:17	&exception=F	nil
Kernel#BigDecimal float 0.30000000000000004	$K	BigDecimal	f:0.30000000000000004	"0.3e0"
ROWS_DATA
ROWS << <<'ROWS_DATA'
Kernel#BigDecimal float 0.30000000000000004 digits 0	$K	BigDecimal	f:0.30000000000000004	i:0	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 1	$K	BigDecimal	f:0.30000000000000004	i:1	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 2	$K	BigDecimal	f:0.30000000000000004	i:2	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 3	$K	BigDecimal	f:0.30000000000000004	i:3	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 5	$K	BigDecimal	f:0.30000000000000004	i:5	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 9	$K	BigDecimal	f:0.30000000000000004	i:9	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 14	$K	BigDecimal	f:0.30000000000000004	i:14	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 15	$K	BigDecimal	f:0.30000000000000004	i:15	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 16	$K	BigDecimal	f:0.30000000000000004	i:16	"0.3e0"
Kernel#BigDecimal float 0.30000000000000004 digits 17	$K	BigDecimal	f:0.30000000000000004	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.30000000000000004 digits 17 exception false	$K	BigDecimal	f:0.30000000000000004	i:17	&exception=F	nil
Kernel#BigDecimal float 4.35	$K	BigDecimal	f:4.35	"0.435e1"
Kernel#BigDecimal float 4.35 digits 0	$K	BigDecimal	f:4.35	i:0	"0.435e1"
Kernel#BigDecimal float 4.35 digits 1	$K	BigDecimal	f:4.35	i:1	"0.4e1"
Kernel#BigDecimal float 4.35 digits 2	$K	BigDecimal	f:4.35	i:2	"0.44e1"
Kernel#BigDecimal float 4.35 digits 3	$K	BigDecimal	f:4.35	i:3	"0.435e1"
Kernel#BigDecimal float 4.35 digits 5	$K	BigDecimal	f:4.35	i:5	"0.435e1"
Kernel#BigDecimal float 4.35 digits 9	$K	BigDecimal	f:4.35	i:9	"0.435e1"
Kernel#BigDecimal float 4.35 digits 14	$K	BigDecimal	f:4.35	i:14	"0.435e1"
Kernel#BigDecimal float 4.35 digits 15	$K	BigDecimal	f:4.35	i:15	"0.435e1"
Kernel#BigDecimal float 4.35 digits 16	$K	BigDecimal	f:4.35	i:16	"0.435e1"
Kernel#BigDecimal float 4.35 digits 17	$K	BigDecimal	f:4.35	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 4.35 digits 17 exception false	$K	BigDecimal	f:4.35	i:17	&exception=F	nil
Kernel#BigDecimal float 1.5e-7	$K	BigDecimal	f:1.5e-7	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 0	$K	BigDecimal	f:1.5e-7	i:0	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 1	$K	BigDecimal	f:1.5e-7	i:1	"0.2e-6"
Kernel#BigDecimal float 1.5e-7 digits 2	$K	BigDecimal	f:1.5e-7	i:2	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 3	$K	BigDecimal	f:1.5e-7	i:3	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 5	$K	BigDecimal	f:1.5e-7	i:5	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 9	$K	BigDecimal	f:1.5e-7	i:9	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 14	$K	BigDecimal	f:1.5e-7	i:14	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 15	$K	BigDecimal	f:1.5e-7	i:15	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 16	$K	BigDecimal	f:1.5e-7	i:16	"0.15e-6"
Kernel#BigDecimal float 1.5e-7 digits 17	$K	BigDecimal	f:1.5e-7	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1.5e-7 digits 17 exception false	$K	BigDecimal	f:1.5e-7	i:17	&exception=F	nil
Kernel#BigDecimal float 100.0	$K	BigDecimal	f:100.0	"0.1e3"
Kernel#BigDecimal float 100.0 digits 0	$K	BigDecimal	f:100.0	i:0	"0.1e3"
Kernel#BigDecimal float 100.0 digits 1	$K	BigDecimal	f:100.0	i:1	"0.1e3"
Kernel#BigDecimal float 100.0 digits 2	$K	BigDecimal	f:100.0	i:2	"0.1e3"
Kernel#BigDecimal float 100.0 digits 3	$K	BigDecimal	f:100.0	i:3	"0.1e3"
Kernel#BigDecimal float 100.0 digits 5	$K	BigDecimal	f:100.0	i:5	"0.1e3"
Kernel#BigDecimal float 100.0 digits 9	$K	BigDecimal	f:100.0	i:9	"0.1e3"
Kernel#BigDecimal float 100.0 digits 14	$K	BigDecimal	f:100.0	i:14	"0.1e3"
Kernel#BigDecimal float 100.0 digits 15	$K	BigDecimal	f:100.0	i:15	"0.1e3"
Kernel#BigDecimal float 100.0 digits 16	$K	BigDecimal	f:100.0	i:16	"0.1e3"
Kernel#BigDecimal float 100.0 digits 17	$K	BigDecimal	f:100.0	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 100.0 digits 17 exception false	$K	BigDecimal	f:100.0	i:17	&exception=F	nil
Kernel#BigDecimal float 12345.678	$K	BigDecimal	f:12345.678	"0.12345678e5"
Kernel#BigDecimal float 12345.678 digits 0	$K	BigDecimal	f:12345.678	i:0	"0.12345678e5"
Kernel#BigDecimal float 12345.678 digits 1	$K	BigDecimal	f:12345.678	i:1	"0.1e5"
Kernel#BigDecimal float 12345.678 digits 2	$K	BigDecimal	f:12345.678	i:2	"0.12e5"
Kernel#BigDecimal float 12345.678 digits 3	$K	BigDecimal	f:12345.678	i:3	"0.123e5"
Kernel#BigDecimal float 12345.678 digits 5	$K	BigDecimal	f:12345.678	i:5	"0.12346e5"
Kernel#BigDecimal float 12345.678 digits 9	$K	BigDecimal	f:12345.678	i:9	"0.12345678e5"
Kernel#BigDecimal float 12345.678 digits 14	$K	BigDecimal	f:12345.678	i:14	"0.12345678e5"
Kernel#BigDecimal float 12345.678 digits 15	$K	BigDecimal	f:12345.678	i:15	"0.12345678e5"
Kernel#BigDecimal float 12345.678 digits 16	$K	BigDecimal	f:12345.678	i:16	"0.12345678e5"
Kernel#BigDecimal float 12345.678 digits 17	$K	BigDecimal	f:12345.678	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 12345.678 digits 17 exception false	$K	BigDecimal	f:12345.678	i:17	&exception=F	nil
Kernel#BigDecimal float 2.675	$K	BigDecimal	f:2.675	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 0	$K	BigDecimal	f:2.675	i:0	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 1	$K	BigDecimal	f:2.675	i:1	"0.3e1"
Kernel#BigDecimal float 2.675 digits 2	$K	BigDecimal	f:2.675	i:2	"0.27e1"
Kernel#BigDecimal float 2.675 digits 3	$K	BigDecimal	f:2.675	i:3	"0.268e1"
Kernel#BigDecimal float 2.675 digits 5	$K	BigDecimal	f:2.675	i:5	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 9	$K	BigDecimal	f:2.675	i:9	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 14	$K	BigDecimal	f:2.675	i:14	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 15	$K	BigDecimal	f:2.675	i:15	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 16	$K	BigDecimal	f:2.675	i:16	"0.2675e1"
Kernel#BigDecimal float 2.675 digits 17	$K	BigDecimal	f:2.675	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 2.675 digits 17 exception false	$K	BigDecimal	f:2.675	i:17	&exception=F	nil
Kernel#BigDecimal float 0.125	$K	BigDecimal	f:0.125	"0.125e0"
Kernel#BigDecimal float 0.125 digits 0	$K	BigDecimal	f:0.125	i:0	"0.125e0"
Kernel#BigDecimal float 0.125 digits 1	$K	BigDecimal	f:0.125	i:1	"0.1e0"
Kernel#BigDecimal float 0.125 digits 2	$K	BigDecimal	f:0.125	i:2	"0.12e0"
Kernel#BigDecimal float 0.125 digits 3	$K	BigDecimal	f:0.125	i:3	"0.125e0"
Kernel#BigDecimal float 0.125 digits 5	$K	BigDecimal	f:0.125	i:5	"0.125e0"
Kernel#BigDecimal float 0.125 digits 9	$K	BigDecimal	f:0.125	i:9	"0.125e0"
Kernel#BigDecimal float 0.125 digits 14	$K	BigDecimal	f:0.125	i:14	"0.125e0"
Kernel#BigDecimal float 0.125 digits 15	$K	BigDecimal	f:0.125	i:15	"0.125e0"
Kernel#BigDecimal float 0.125 digits 16	$K	BigDecimal	f:0.125	i:16	"0.125e0"
Kernel#BigDecimal float 0.125 digits 17	$K	BigDecimal	f:0.125	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.125 digits 17 exception false	$K	BigDecimal	f:0.125	i:17	&exception=F	nil
Kernel#BigDecimal float 0.375	$K	BigDecimal	f:0.375	"0.375e0"
Kernel#BigDecimal float 0.375 digits 0	$K	BigDecimal	f:0.375	i:0	"0.375e0"
Kernel#BigDecimal float 0.375 digits 1	$K	BigDecimal	f:0.375	i:1	"0.4e0"
Kernel#BigDecimal float 0.375 digits 2	$K	BigDecimal	f:0.375	i:2	"0.38e0"
Kernel#BigDecimal float 0.375 digits 3	$K	BigDecimal	f:0.375	i:3	"0.375e0"
Kernel#BigDecimal float 0.375 digits 5	$K	BigDecimal	f:0.375	i:5	"0.375e0"
Kernel#BigDecimal float 0.375 digits 9	$K	BigDecimal	f:0.375	i:9	"0.375e0"
Kernel#BigDecimal float 0.375 digits 14	$K	BigDecimal	f:0.375	i:14	"0.375e0"
Kernel#BigDecimal float 0.375 digits 15	$K	BigDecimal	f:0.375	i:15	"0.375e0"
Kernel#BigDecimal float 0.375 digits 16	$K	BigDecimal	f:0.375	i:16	"0.375e0"
Kernel#BigDecimal float 0.375 digits 17	$K	BigDecimal	f:0.375	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.375 digits 17 exception false	$K	BigDecimal	f:0.375	i:17	&exception=F	nil
Kernel#BigDecimal float 2.5	$K	BigDecimal	f:2.5	"0.25e1"
Kernel#BigDecimal float 2.5 digits 0	$K	BigDecimal	f:2.5	i:0	"0.25e1"
Kernel#BigDecimal float 2.5 digits 1	$K	BigDecimal	f:2.5	i:1	"0.2e1"
Kernel#BigDecimal float 2.5 digits 2	$K	BigDecimal	f:2.5	i:2	"0.25e1"
Kernel#BigDecimal float 2.5 digits 3	$K	BigDecimal	f:2.5	i:3	"0.25e1"
Kernel#BigDecimal float 2.5 digits 5	$K	BigDecimal	f:2.5	i:5	"0.25e1"
Kernel#BigDecimal float 2.5 digits 9	$K	BigDecimal	f:2.5	i:9	"0.25e1"
Kernel#BigDecimal float 2.5 digits 14	$K	BigDecimal	f:2.5	i:14	"0.25e1"
Kernel#BigDecimal float 2.5 digits 15	$K	BigDecimal	f:2.5	i:15	"0.25e1"
Kernel#BigDecimal float 2.5 digits 16	$K	BigDecimal	f:2.5	i:16	"0.25e1"
Kernel#BigDecimal float 2.5 digits 17	$K	BigDecimal	f:2.5	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 2.5 digits 17 exception false	$K	BigDecimal	f:2.5	i:17	&exception=F	nil
Kernel#BigDecimal float 0.15	$K	BigDecimal	f:0.15	"0.15e0"
Kernel#BigDecimal float 0.15 digits 0	$K	BigDecimal	f:0.15	i:0	"0.15e0"
Kernel#BigDecimal float 0.15 digits 1	$K	BigDecimal	f:0.15	i:1	"0.2e0"
Kernel#BigDecimal float 0.15 digits 2	$K	BigDecimal	f:0.15	i:2	"0.15e0"
Kernel#BigDecimal float 0.15 digits 3	$K	BigDecimal	f:0.15	i:3	"0.15e0"
Kernel#BigDecimal float 0.15 digits 5	$K	BigDecimal	f:0.15	i:5	"0.15e0"
Kernel#BigDecimal float 0.15 digits 9	$K	BigDecimal	f:0.15	i:9	"0.15e0"
Kernel#BigDecimal float 0.15 digits 14	$K	BigDecimal	f:0.15	i:14	"0.15e0"
Kernel#BigDecimal float 0.15 digits 15	$K	BigDecimal	f:0.15	i:15	"0.15e0"
Kernel#BigDecimal float 0.15 digits 16	$K	BigDecimal	f:0.15	i:16	"0.15e0"
Kernel#BigDecimal float 0.15 digits 17	$K	BigDecimal	f:0.15	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.15 digits 17 exception false	$K	BigDecimal	f:0.15	i:17	&exception=F	nil
Kernel#BigDecimal float 0.35	$K	BigDecimal	f:0.35	"0.35e0"
Kernel#BigDecimal float 0.35 digits 0	$K	BigDecimal	f:0.35	i:0	"0.35e0"
Kernel#BigDecimal float 0.35 digits 1	$K	BigDecimal	f:0.35	i:1	"0.4e0"
Kernel#BigDecimal float 0.35 digits 2	$K	BigDecimal	f:0.35	i:2	"0.35e0"
Kernel#BigDecimal float 0.35 digits 3	$K	BigDecimal	f:0.35	i:3	"0.35e0"
Kernel#BigDecimal float 0.35 digits 5	$K	BigDecimal	f:0.35	i:5	"0.35e0"
Kernel#BigDecimal float 0.35 digits 9	$K	BigDecimal	f:0.35	i:9	"0.35e0"
Kernel#BigDecimal float 0.35 digits 14	$K	BigDecimal	f:0.35	i:14	"0.35e0"
Kernel#BigDecimal float 0.35 digits 15	$K	BigDecimal	f:0.35	i:15	"0.35e0"
Kernel#BigDecimal float 0.35 digits 16	$K	BigDecimal	f:0.35	i:16	"0.35e0"
Kernel#BigDecimal float 0.35 digits 17	$K	BigDecimal	f:0.35	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.35 digits 17 exception false	$K	BigDecimal	f:0.35	i:17	&exception=F	nil
Kernel#BigDecimal float 1.45	$K	BigDecimal	f:1.45	"0.145e1"
Kernel#BigDecimal float 1.45 digits 0	$K	BigDecimal	f:1.45	i:0	"0.145e1"
Kernel#BigDecimal float 1.45 digits 1	$K	BigDecimal	f:1.45	i:1	"0.1e1"
Kernel#BigDecimal float 1.45 digits 2	$K	BigDecimal	f:1.45	i:2	"0.14e1"
Kernel#BigDecimal float 1.45 digits 3	$K	BigDecimal	f:1.45	i:3	"0.145e1"
Kernel#BigDecimal float 1.45 digits 5	$K	BigDecimal	f:1.45	i:5	"0.145e1"
Kernel#BigDecimal float 1.45 digits 9	$K	BigDecimal	f:1.45	i:9	"0.145e1"
Kernel#BigDecimal float 1.45 digits 14	$K	BigDecimal	f:1.45	i:14	"0.145e1"
Kernel#BigDecimal float 1.45 digits 15	$K	BigDecimal	f:1.45	i:15	"0.145e1"
Kernel#BigDecimal float 1.45 digits 16	$K	BigDecimal	f:1.45	i:16	"0.145e1"
Kernel#BigDecimal float 1.45 digits 17	$K	BigDecimal	f:1.45	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1.45 digits 17 exception false	$K	BigDecimal	f:1.45	i:17	&exception=F	nil
Kernel#BigDecimal float 8.41e21	$K	BigDecimal	f:8.41e21	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 0	$K	BigDecimal	f:8.41e21	i:0	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 1	$K	BigDecimal	f:8.41e21	i:1	"0.8e22"
Kernel#BigDecimal float 8.41e21 digits 2	$K	BigDecimal	f:8.41e21	i:2	"0.84e22"
Kernel#BigDecimal float 8.41e21 digits 3	$K	BigDecimal	f:8.41e21	i:3	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 5	$K	BigDecimal	f:8.41e21	i:5	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 9	$K	BigDecimal	f:8.41e21	i:9	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 14	$K	BigDecimal	f:8.41e21	i:14	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 15	$K	BigDecimal	f:8.41e21	i:15	"0.841e22"
Kernel#BigDecimal float 8.41e21 digits 16	$K	BigDecimal	f:8.41e21	i:16	"0.8409999999999999e22"
Kernel#BigDecimal float 8.41e21 digits 17	$K	BigDecimal	f:8.41e21	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 8.41e21 digits 17 exception false	$K	BigDecimal	f:8.41e21	i:17	&exception=F	nil
Kernel#BigDecimal float 5e-324	$K	BigDecimal	f:5e-324	"0.5e-323"
Kernel#BigDecimal float 5e-324 digits 0	$K	BigDecimal	f:5e-324	i:0	"0.5e-323"
Kernel#BigDecimal float 5e-324 digits 1	$K	BigDecimal	f:5e-324	i:1	"0.5e-323"
Kernel#BigDecimal float 5e-324 digits 2	$K	BigDecimal	f:5e-324	i:2	"0.49e-323"
Kernel#BigDecimal float 5e-324 digits 3	$K	BigDecimal	f:5e-324	i:3	"0.494e-323"
Kernel#BigDecimal float 5e-324 digits 5	$K	BigDecimal	f:5e-324	i:5	"0.49407e-323"
Kernel#BigDecimal float 5e-324 digits 9	$K	BigDecimal	f:5e-324	i:9	"0.494065646e-323"
Kernel#BigDecimal float 5e-324 digits 14	$K	BigDecimal	f:5e-324	i:14	"0.49406564584125e-323"
Kernel#BigDecimal float 5e-324 digits 15	$K	BigDecimal	f:5e-324	i:15	"0.494065645841247e-323"
Kernel#BigDecimal float 5e-324 digits 16	$K	BigDecimal	f:5e-324	i:16	"0.4940656458412465e-323"
Kernel#BigDecimal float 5e-324 digits 17	$K	BigDecimal	f:5e-324	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 5e-324 digits 17 exception false	$K	BigDecimal	f:5e-324	i:17	&exception=F	nil
Kernel#BigDecimal float 1.7976931348623157e308	$K	BigDecimal	f:1.7976931348623157e308	"0.1797693134862315e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 0	$K	BigDecimal	f:1.7976931348623157e308	i:0	"0.1797693134862315e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 1	$K	BigDecimal	f:1.7976931348623157e308	i:1	"0.2e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 2	$K	BigDecimal	f:1.7976931348623157e308	i:2	"0.18e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 3	$K	BigDecimal	f:1.7976931348623157e308	i:3	"0.18e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 5	$K	BigDecimal	f:1.7976931348623157e308	i:5	"0.17977e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 9	$K	BigDecimal	f:1.7976931348623157e308	i:9	"0.179769313e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 14	$K	BigDecimal	f:1.7976931348623157e308	i:14	"0.17976931348623e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 15	$K	BigDecimal	f:1.7976931348623157e308	i:15	"0.179769313486232e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 16	$K	BigDecimal	f:1.7976931348623157e308	i:16	"0.1797693134862316e309"
Kernel#BigDecimal float 1.7976931348623157e308 digits 17	$K	BigDecimal	f:1.7976931348623157e308	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 1.7976931348623157e308 digits 17 exception false	$K	BigDecimal	f:1.7976931348623157e308	i:17	&exception=F	nil
Kernel#BigDecimal float 9007199254740993.0	$K	BigDecimal	f:9007199254740993.0	"0.9007199254740992e16"
Kernel#BigDecimal float 9007199254740993.0 digits 0	$K	BigDecimal	f:9007199254740993.0	i:0	"0.9007199254740992e16"
Kernel#BigDecimal float 9007199254740993.0 digits 1	$K	BigDecimal	f:9007199254740993.0	i:1	"0.9e16"
Kernel#BigDecimal float 9007199254740993.0 digits 2	$K	BigDecimal	f:9007199254740993.0	i:2	"0.9e16"
Kernel#BigDecimal float 9007199254740993.0 digits 3	$K	BigDecimal	f:9007199254740993.0	i:3	"0.901e16"
Kernel#BigDecimal float 9007199254740993.0 digits 5	$K	BigDecimal	f:9007199254740993.0	i:5	"0.90072e16"
Kernel#BigDecimal float 9007199254740993.0 digits 9	$K	BigDecimal	f:9007199254740993.0	i:9	"0.900719925e16"
Kernel#BigDecimal float 9007199254740993.0 digits 14	$K	BigDecimal	f:9007199254740993.0	i:14	"0.9007199254741e16"
Kernel#BigDecimal float 9007199254740993.0 digits 15	$K	BigDecimal	f:9007199254740993.0	i:15	"0.900719925474099e16"
Kernel#BigDecimal float 9007199254740993.0 digits 16	$K	BigDecimal	f:9007199254740993.0	i:16	"0.9007199254740992e16"
Kernel#BigDecimal float 9007199254740993.0 digits 17	$K	BigDecimal	f:9007199254740993.0	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 9007199254740993.0 digits 17 exception false	$K	BigDecimal	f:9007199254740993.0	i:17	&exception=F	nil
Kernel#BigDecimal float 0.000123456789	$K	BigDecimal	f:0.000123456789	"0.123456789e-3"
Kernel#BigDecimal float 0.000123456789 digits 0	$K	BigDecimal	f:0.000123456789	i:0	"0.123456789e-3"
Kernel#BigDecimal float 0.000123456789 digits 1	$K	BigDecimal	f:0.000123456789	i:1	"0.1e-3"
Kernel#BigDecimal float 0.000123456789 digits 2	$K	BigDecimal	f:0.000123456789	i:2	"0.12e-3"
Kernel#BigDecimal float 0.000123456789 digits 3	$K	BigDecimal	f:0.000123456789	i:3	"0.123e-3"
Kernel#BigDecimal float 0.000123456789 digits 5	$K	BigDecimal	f:0.000123456789	i:5	"0.12346e-3"
Kernel#BigDecimal float 0.000123456789 digits 9	$K	BigDecimal	f:0.000123456789	i:9	"0.123456789e-3"
Kernel#BigDecimal float 0.000123456789 digits 14	$K	BigDecimal	f:0.000123456789	i:14	"0.123456789e-3"
Kernel#BigDecimal float 0.000123456789 digits 15	$K	BigDecimal	f:0.000123456789	i:15	"0.123456789e-3"
Kernel#BigDecimal float 0.000123456789 digits 16	$K	BigDecimal	f:0.000123456789	i:16	"0.123456789e-3"
Kernel#BigDecimal float 0.000123456789 digits 17	$K	BigDecimal	f:0.000123456789	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 0.000123456789 digits 17 exception false	$K	BigDecimal	f:0.000123456789	i:17	&exception=F	nil
Kernel#BigDecimal float 8.670333e-318	$K	BigDecimal	f:8.670333e-318	"0.8670333e-317"
Kernel#BigDecimal float 8.670333e-318 digits 0	$K	BigDecimal	f:8.670333e-318	i:0	"0.8670333e-317"
Kernel#BigDecimal float 8.670333e-318 digits 1	$K	BigDecimal	f:8.670333e-318	i:1	"0.9e-317"
Kernel#BigDecimal float 8.670333e-318 digits 2	$K	BigDecimal	f:8.670333e-318	i:2	"0.87e-317"
Kernel#BigDecimal float 8.670333e-318 digits 3	$K	BigDecimal	f:8.670333e-318	i:3	"0.867e-317"
Kernel#BigDecimal float 8.670333e-318 digits 5	$K	BigDecimal	f:8.670333e-318	i:5	"0.86703e-317"
Kernel#BigDecimal float 8.670333e-318 digits 9	$K	BigDecimal	f:8.670333e-318	i:9	"0.867033332e-317"
Kernel#BigDecimal float 8.670333e-318 digits 14	$K	BigDecimal	f:8.670333e-318	i:14	"0.86703333155858e-317"
Kernel#BigDecimal float 8.670333e-318 digits 15	$K	BigDecimal	f:8.670333e-318	i:15	"0.867033331558574e-317"
Kernel#BigDecimal float 8.670333e-318 digits 16	$K	BigDecimal	f:8.670333e-318	i:16	"0.8670333315585744e-317"
Kernel#BigDecimal float 8.670333e-318 digits 17	$K	BigDecimal	f:8.670333e-318	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 8.670333e-318 digits 17 exception false	$K	BigDecimal	f:8.670333e-318	i:17	&exception=F	nil
Kernel#BigDecimal float 2.5e30	$K	BigDecimal	f:2.5e30	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 0	$K	BigDecimal	f:2.5e30	i:0	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 1	$K	BigDecimal	f:2.5e30	i:1	"0.2e31"
Kernel#BigDecimal float 2.5e30 digits 2	$K	BigDecimal	f:2.5e30	i:2	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 3	$K	BigDecimal	f:2.5e30	i:3	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 5	$K	BigDecimal	f:2.5e30	i:5	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 9	$K	BigDecimal	f:2.5e30	i:9	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 14	$K	BigDecimal	f:2.5e30	i:14	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 15	$K	BigDecimal	f:2.5e30	i:15	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 16	$K	BigDecimal	f:2.5e30	i:16	"0.25e31"
Kernel#BigDecimal float 2.5e30 digits 17	$K	BigDecimal	f:2.5e30	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 2.5e30 digits 17 exception false	$K	BigDecimal	f:2.5e30	i:17	&exception=F	nil
Kernel#BigDecimal float 7.5e-30	$K	BigDecimal	f:7.5e-30	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 0	$K	BigDecimal	f:7.5e-30	i:0	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 1	$K	BigDecimal	f:7.5e-30	i:1	"0.8e-29"
Kernel#BigDecimal float 7.5e-30 digits 2	$K	BigDecimal	f:7.5e-30	i:2	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 3	$K	BigDecimal	f:7.5e-30	i:3	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 5	$K	BigDecimal	f:7.5e-30	i:5	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 9	$K	BigDecimal	f:7.5e-30	i:9	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 14	$K	BigDecimal	f:7.5e-30	i:14	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 15	$K	BigDecimal	f:7.5e-30	i:15	"0.75e-29"
Kernel#BigDecimal float 7.5e-30 digits 16	$K	BigDecimal	f:7.5e-30	i:16	"0.7500000000000001e-29"
Kernel#BigDecimal float 7.5e-30 digits 17	$K	BigDecimal	f:7.5e-30	i:17	!ArgumentError: precision too large.
Kernel#BigDecimal float 7.5e-30 digits 17 exception false	$K	BigDecimal	f:7.5e-30	i:17	&exception=F	nil
Kernel#BigDecimal float inf	$K	BigDecimal	f:inf	"Infinity"
Kernel#BigDecimal float -inf	$K	BigDecimal	f:-inf	"-Infinity"
Kernel#BigDecimal float nan	$K	BigDecimal	f:nan	"NaN"
Kernel#BigDecimal float nan exception mode	%exc=i:2	$K	BigDecimal	f:nan	!FloatDomainError: Computation results in 'NaN' (Not a Number)
Kernel#BigDecimal float infinity exception mode	%exc=i:1	$K	BigDecimal	f:inf	!FloatDomainError: Computation results in 'Infinity'
Kernel#BigDecimal rational 1/3 without digits	$K	BigDecimal	r:1/3	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 1/3 without digits exception false	$K	BigDecimal	r:1/3	&exception=F	nil
Kernel#BigDecimal rational 1/3 digits 0	$K	BigDecimal	r:1/3	i:0	"0.33333333333333333333333333333333e0"
Kernel#BigDecimal rational 1/3 digits 1	$K	BigDecimal	r:1/3	i:1	"0.3e0"
Kernel#BigDecimal rational 1/3 digits 3	$K	BigDecimal	r:1/3	i:3	"0.333e0"
Kernel#BigDecimal rational 1/3 digits 10	$K	BigDecimal	r:1/3	i:10	"0.3333333333e0"
Kernel#BigDecimal rational 1/3 digits 20	$K	BigDecimal	r:1/3	i:20	"0.33333333333333333333e0"
Kernel#BigDecimal rational 1/3 digits 40	$K	BigDecimal	r:1/3	i:40	"0.3333333333333333333333333333333333333333e0"
Kernel#BigDecimal rational 1/3 rounding mode 1	%mode=i:1	$K	BigDecimal	r:1/3	i:5	"0.33334e0"
Kernel#BigDecimal rational 1/3 rounding mode 2	%mode=i:2	$K	BigDecimal	r:1/3	i:5	"0.33333e0"
Kernel#BigDecimal rational 1/3 rounding mode 3	%mode=i:3	$K	BigDecimal	r:1/3	i:5	"0.33333e0"
Kernel#BigDecimal rational 1/3 rounding mode 4	%mode=i:4	$K	BigDecimal	r:1/3	i:5	"0.33333e0"
Kernel#BigDecimal rational 1/3 rounding mode 5	%mode=i:5	$K	BigDecimal	r:1/3	i:5	"0.33334e0"
Kernel#BigDecimal rational 1/3 rounding mode 6	%mode=i:6	$K	BigDecimal	r:1/3	i:5	"0.33333e0"
Kernel#BigDecimal rational 1/3 rounding mode 7	%mode=i:7	$K	BigDecimal	r:1/3	i:5	"0.33333e0"
Kernel#BigDecimal rational -2/3 without digits	$K	BigDecimal	r:-2/3	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational -2/3 without digits exception false	$K	BigDecimal	r:-2/3	&exception=F	nil
Kernel#BigDecimal rational -2/3 digits 0	$K	BigDecimal	r:-2/3	i:0	"-0.66666666666666666666666666666667e0"
Kernel#BigDecimal rational -2/3 digits 1	$K	BigDecimal	r:-2/3	i:1	"-0.7e0"
Kernel#BigDecimal rational -2/3 digits 3	$K	BigDecimal	r:-2/3	i:3	"-0.667e0"
Kernel#BigDecimal rational -2/3 digits 10	$K	BigDecimal	r:-2/3	i:10	"-0.6666666667e0"
Kernel#BigDecimal rational -2/3 digits 20	$K	BigDecimal	r:-2/3	i:20	"-0.66666666666666666667e0"
Kernel#BigDecimal rational -2/3 digits 40	$K	BigDecimal	r:-2/3	i:40	"-0.6666666666666666666666666666666666666667e0"
Kernel#BigDecimal rational -2/3 rounding mode 1	%mode=i:1	$K	BigDecimal	r:-2/3	i:5	"-0.66667e0"
Kernel#BigDecimal rational -2/3 rounding mode 2	%mode=i:2	$K	BigDecimal	r:-2/3	i:5	"-0.66666e0"
Kernel#BigDecimal rational -2/3 rounding mode 3	%mode=i:3	$K	BigDecimal	r:-2/3	i:5	"-0.66667e0"
Kernel#BigDecimal rational -2/3 rounding mode 4	%mode=i:4	$K	BigDecimal	r:-2/3	i:5	"-0.66667e0"
Kernel#BigDecimal rational -2/3 rounding mode 5	%mode=i:5	$K	BigDecimal	r:-2/3	i:5	"-0.66666e0"
Kernel#BigDecimal rational -2/3 rounding mode 6	%mode=i:6	$K	BigDecimal	r:-2/3	i:5	"-0.66667e0"
Kernel#BigDecimal rational -2/3 rounding mode 7	%mode=i:7	$K	BigDecimal	r:-2/3	i:5	"-0.66667e0"
Kernel#BigDecimal rational 22/7 without digits	$K	BigDecimal	r:22/7	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 22/7 without digits exception false	$K	BigDecimal	r:22/7	&exception=F	nil
Kernel#BigDecimal rational 22/7 digits 0	$K	BigDecimal	r:22/7	i:0	"0.31428571428571428571428571428571e1"
Kernel#BigDecimal rational 22/7 digits 1	$K	BigDecimal	r:22/7	i:1	"0.3e1"
Kernel#BigDecimal rational 22/7 digits 3	$K	BigDecimal	r:22/7	i:3	"0.314e1"
Kernel#BigDecimal rational 22/7 digits 10	$K	BigDecimal	r:22/7	i:10	"0.3142857143e1"
Kernel#BigDecimal rational 22/7 digits 20	$K	BigDecimal	r:22/7	i:20	"0.31428571428571428571e1"
Kernel#BigDecimal rational 22/7 digits 40	$K	BigDecimal	r:22/7	i:40	"0.3142857142857142857142857142857142857143e1"
Kernel#BigDecimal rational 22/7 rounding mode 1	%mode=i:1	$K	BigDecimal	r:22/7	i:5	"0.31429e1"
Kernel#BigDecimal rational 22/7 rounding mode 2	%mode=i:2	$K	BigDecimal	r:22/7	i:5	"0.31428e1"
Kernel#BigDecimal rational 22/7 rounding mode 3	%mode=i:3	$K	BigDecimal	r:22/7	i:5	"0.31429e1"
Kernel#BigDecimal rational 22/7 rounding mode 4	%mode=i:4	$K	BigDecimal	r:22/7	i:5	"0.31429e1"
Kernel#BigDecimal rational 22/7 rounding mode 5	%mode=i:5	$K	BigDecimal	r:22/7	i:5	"0.31429e1"
Kernel#BigDecimal rational 22/7 rounding mode 6	%mode=i:6	$K	BigDecimal	r:22/7	i:5	"0.31428e1"
Kernel#BigDecimal rational 22/7 rounding mode 7	%mode=i:7	$K	BigDecimal	r:22/7	i:5	"0.31429e1"
Kernel#BigDecimal rational 1/1 without digits	$K	BigDecimal	r:1/1	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 1/1 without digits exception false	$K	BigDecimal	r:1/1	&exception=F	nil
Kernel#BigDecimal rational 1/1 digits 0	$K	BigDecimal	r:1/1	i:0	"0.1e1"
Kernel#BigDecimal rational 1/1 digits 1	$K	BigDecimal	r:1/1	i:1	"0.1e1"
Kernel#BigDecimal rational 1/1 digits 3	$K	BigDecimal	r:1/1	i:3	"0.1e1"
Kernel#BigDecimal rational 1/1 digits 10	$K	BigDecimal	r:1/1	i:10	"0.1e1"
Kernel#BigDecimal rational 1/1 digits 20	$K	BigDecimal	r:1/1	i:20	"0.1e1"
Kernel#BigDecimal rational 1/1 digits 40	$K	BigDecimal	r:1/1	i:40	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 1	%mode=i:1	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 2	%mode=i:2	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 3	%mode=i:3	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 4	%mode=i:4	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 5	%mode=i:5	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 6	%mode=i:6	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 1/1 rounding mode 7	%mode=i:7	$K	BigDecimal	r:1/1	i:5	"0.1e1"
Kernel#BigDecimal rational 0/1 without digits	$K	BigDecimal	r:0/1	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 0/1 without digits exception false	$K	BigDecimal	r:0/1	&exception=F	nil
Kernel#BigDecimal rational 0/1 digits 0	$K	BigDecimal	r:0/1	i:0	"0.0"
Kernel#BigDecimal rational 0/1 digits 1	$K	BigDecimal	r:0/1	i:1	"0.0"
Kernel#BigDecimal rational 0/1 digits 3	$K	BigDecimal	r:0/1	i:3	"0.0"
Kernel#BigDecimal rational 0/1 digits 10	$K	BigDecimal	r:0/1	i:10	"0.0"
Kernel#BigDecimal rational 0/1 digits 20	$K	BigDecimal	r:0/1	i:20	"0.0"
Kernel#BigDecimal rational 0/1 digits 40	$K	BigDecimal	r:0/1	i:40	"0.0"
Kernel#BigDecimal rational 0/1 rounding mode 1	%mode=i:1	$K	BigDecimal	r:0/1	i:5	"0.0"
Kernel#BigDecimal rational 0/1 rounding mode 2	%mode=i:2	$K	BigDecimal	r:0/1	i:5	"0.0"
Kernel#BigDecimal rational 0/1 rounding mode 3	%mode=i:3	$K	BigDecimal	r:0/1	i:5	"0.0"
Kernel#BigDecimal rational 0/1 rounding mode 4	%mode=i:4	$K	BigDecimal	r:0/1	i:5	"0.0"
Kernel#BigDecimal rational 0/1 rounding mode 5	%mode=i:5	$K	BigDecimal	r:0/1	i:5	"0.0"
Kernel#BigDecimal rational 0/1 rounding mode 6	%mode=i:6	$K	BigDecimal	r:0/1	i:5	"0.0"
ROWS_DATA
ROWS << <<'ROWS_DATA'
Kernel#BigDecimal rational 0/1 rounding mode 7	%mode=i:7	$K	BigDecimal	r:0/1	i:5	"0.0"
Kernel#BigDecimal rational 100000000000000000000/3 without digits	$K	BigDecimal	r:100000000000000000000/3	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 100000000000000000000/3 without digits exception false	$K	BigDecimal	r:100000000000000000000/3	&exception=F	nil
Kernel#BigDecimal rational 100000000000000000000/3 digits 0	$K	BigDecimal	r:100000000000000000000/3	i:0	"0.3333333333333333333333333333333333333e20"
Kernel#BigDecimal rational 100000000000000000000/3 digits 1	$K	BigDecimal	r:100000000000000000000/3	i:1	"0.3e20"
Kernel#BigDecimal rational 100000000000000000000/3 digits 3	$K	BigDecimal	r:100000000000000000000/3	i:3	"0.333e20"
Kernel#BigDecimal rational 100000000000000000000/3 digits 10	$K	BigDecimal	r:100000000000000000000/3	i:10	"0.3333333333e20"
Kernel#BigDecimal rational 100000000000000000000/3 digits 20	$K	BigDecimal	r:100000000000000000000/3	i:20	"0.33333333333333333333e20"
Kernel#BigDecimal rational 100000000000000000000/3 digits 40	$K	BigDecimal	r:100000000000000000000/3	i:40	"0.3333333333333333333333333333333333333333e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 1	%mode=i:1	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33334e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 2	%mode=i:2	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33333e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 3	%mode=i:3	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33333e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 4	%mode=i:4	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33333e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 5	%mode=i:5	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33334e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 6	%mode=i:6	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33333e20"
Kernel#BigDecimal rational 100000000000000000000/3 rounding mode 7	%mode=i:7	$K	BigDecimal	r:100000000000000000000/3	i:5	"0.33333e20"
Kernel#BigDecimal rational 1/100000000000000000000 without digits	$K	BigDecimal	r:1/100000000000000000000	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 1/100000000000000000000 without digits exception false	$K	BigDecimal	r:1/100000000000000000000	&exception=F	nil
Kernel#BigDecimal rational 1/100000000000000000000 digits 0	$K	BigDecimal	r:1/100000000000000000000	i:0	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 digits 1	$K	BigDecimal	r:1/100000000000000000000	i:1	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 digits 3	$K	BigDecimal	r:1/100000000000000000000	i:3	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 digits 10	$K	BigDecimal	r:1/100000000000000000000	i:10	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 digits 20	$K	BigDecimal	r:1/100000000000000000000	i:20	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 digits 40	$K	BigDecimal	r:1/100000000000000000000	i:40	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 1	%mode=i:1	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 2	%mode=i:2	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 3	%mode=i:3	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 4	%mode=i:4	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 5	%mode=i:5	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 6	%mode=i:6	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 1/100000000000000000000 rounding mode 7	%mode=i:7	$K	BigDecimal	r:1/100000000000000000000	i:5	"0.1e-19"
Kernel#BigDecimal rational 5/2 without digits	$K	BigDecimal	r:5/2	!ArgumentError: can't omit precision for a Rational.
Kernel#BigDecimal rational 5/2 without digits exception false	$K	BigDecimal	r:5/2	&exception=F	nil
Kernel#BigDecimal rational 5/2 digits 0	$K	BigDecimal	r:5/2	i:0	"0.25e1"
Kernel#BigDecimal rational 5/2 digits 1	$K	BigDecimal	r:5/2	i:1	"0.3e1"
Kernel#BigDecimal rational 5/2 digits 3	$K	BigDecimal	r:5/2	i:3	"0.25e1"
Kernel#BigDecimal rational 5/2 digits 10	$K	BigDecimal	r:5/2	i:10	"0.25e1"
Kernel#BigDecimal rational 5/2 digits 20	$K	BigDecimal	r:5/2	i:20	"0.25e1"
Kernel#BigDecimal rational 5/2 digits 40	$K	BigDecimal	r:5/2	i:40	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 1	%mode=i:1	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 2	%mode=i:2	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 3	%mode=i:3	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 4	%mode=i:4	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 5	%mode=i:5	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 6	%mode=i:6	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal rational 5/2 rounding mode 7	%mode=i:7	$K	BigDecimal	r:5/2	i:5	"0.25e1"
Kernel#BigDecimal complex real	$K	BigDecimal	c:1,0	"0.1e1"
Kernel#BigDecimal complex float	$K	BigDecimal	c:1.5,0	i:2	"0.15e1"
Kernel#BigDecimal complex imaginary	$K	BigDecimal	c:1,2	!ArgumentError: Unable to make a BigDecimal from non-zero imaginary number
Kernel#BigDecimal complex imaginary exception false	$K	BigDecimal	c:1,2	&exception=F	nil
Kernel#BigDecimal bigdecimal	$K	BigDecimal	d:1.5	"0.15e1"
Kernel#BigDecimal bigdecimal digits	$K	BigDecimal	d:1.2345	i:2	"0.12345e1"
Kernel#BigDecimal N	$K	BigDecimal	N	!TypeError: can't convert nil into BigDecimal
Kernel#BigDecimal N exception false	$K	BigDecimal	N	&exception=F	nil
Kernel#BigDecimal T	$K	BigDecimal	T	!TypeError: can't convert true into BigDecimal
Kernel#BigDecimal T exception false	$K	BigDecimal	T	&exception=F	nil
Kernel#BigDecimal F	$K	BigDecimal	F	!TypeError: can't convert false into BigDecimal
Kernel#BigDecimal F exception false	$K	BigDecimal	F	&exception=F	nil
Kernel#BigDecimal y:a	$K	BigDecimal	y:a	!TypeError: can't convert Symbol into BigDecimal
Kernel#BigDecimal y:a exception false	$K	BigDecimal	y:a	&exception=F	nil
Kernel#BigDecimal object exception false	$K	BigDecimal	o:plain	&exception=F	nil
Kernel#BigDecimal to_str object	$K	BigDecimal	o:str	"0.125e2"
Kernel#BigDecimal negative digits	$K	BigDecimal	i:1	i:-1	!ArgumentError: negative precision
Kernel#BigDecimal negative digits exception false	$K	BigDecimal	i:1	i:-1	&exception=F	nil
Kernel#BigDecimal float digits argument	$K	BigDecimal	s:1	f:2.5	"0.1e1"
Kernel#BigDecimal nil digits	$K	BigDecimal	s:1	N	!TypeError: no implicit conversion of nil into Integer
Kernel#BigDecimal string digits	$K	BigDecimal	s:1	s:a	!TypeError: no implicit conversion of String into Integer
Kernel#BigDecimal exception option 1	$K	BigDecimal	s:1	&exception=i:1	!ArgumentError: expected true or false as exception: 1
Kernel#BigDecimal exception option nil	$K	BigDecimal	s:1	&exception=N	!ArgumentError: expected true or false as exception: nil
Kernel#BigDecimal exception option true	$K	BigDecimal	s:1	&exception=T	"0.1e1"
Kernel#BigDecimal NaN exception mode	%exc=i:2	$K	BigDecimal	s:NaN	!FloatDomainError: Computation results in 'NaN' (Not a Number)
Kernel#BigDecimal Infinity exception mode	%exc=i:1	$K	BigDecimal	s:Infinity	!FloatDomainError: Computation results in 'Infinity'
Kernel#BigDecimal -Infinity exception mode	%exc=i:1	$K	BigDecimal	s:-Infinity	!FloatDomainError: Computation results in '-Infinity'
Kernel#BigDecimal overflow exception mode	%exc=i:1	$K	BigDecimal	s:1e9223372036854775807	!FloatDomainError: exponent overflow
Kernel#BigDecimal underflow exception mode	%exc=i:4	$K	BigDecimal	s:1e-9223372036854775808	"0.1e-9223372036854775807"
Kernel#BigDecimal rounding mode unused for strings	%mode=i:1	$K	BigDecimal	s:1.23456789012345678901234567890	"0.12345678901234567890123456789e1"
Kernel#BigDecimal limit unused for strings	%limit=i:3	$K	BigDecimal	s:1.23456789	"0.123456789e1"
BigDecimal.interpret_loosely ""	$B	interpret_loosely	s:	"0.0"
String#to_d ""	s:	to_d	"0.0"
BigDecimal.interpret_loosely " "	$B	interpret_loosely	s: 	"0.0"
String#to_d " "	s: 	to_d	"0.0"
BigDecimal.interpret_loosely "1"	$B	interpret_loosely	s:1	"0.1e1"
String#to_d "1"	s:1	to_d	"0.1e1"
BigDecimal.interpret_loosely " 1 "	$B	interpret_loosely	s: 1 	"0.1e1"
String#to_d " 1 "	s: 1 	to_d	"0.1e1"
BigDecimal.interpret_loosely "1.5abc"	$B	interpret_loosely	s:1.5abc	"0.15e1"
String#to_d "1.5abc"	s:1.5abc	to_d	"0.15e1"
BigDecimal.interpret_loosely "abc"	$B	interpret_loosely	s:abc	"0.0"
String#to_d "abc"	s:abc	to_d	"0.0"
BigDecimal.interpret_loosely "-abc"	$B	interpret_loosely	s:-abc	"-0.0"
String#to_d "-abc"	s:-abc	to_d	"-0.0"
BigDecimal.interpret_loosely "+abc"	$B	interpret_loosely	s:+abc	"0.0"
String#to_d "+abc"	s:+abc	to_d	"0.0"
BigDecimal.interpret_loosely "1e"	$B	interpret_loosely	s:1e	"0.1e1"
String#to_d "1e"	s:1e	to_d	"0.1e1"
BigDecimal.interpret_loosely "1e+"	$B	interpret_loosely	s:1e+	"0.1e1"
String#to_d "1e+"	s:1e+	to_d	"0.1e1"
BigDecimal.interpret_loosely "1e5x"	$B	interpret_loosely	s:1e5x	"0.1e6"
String#to_d "1e5x"	s:1e5x	to_d	"0.1e6"
BigDecimal.interpret_loosely "1_000"	$B	interpret_loosely	s:1_000	"0.1e4"
String#to_d "1_000"	s:1_000	to_d	"0.1e4"
BigDecimal.interpret_loosely "1__0"	$B	interpret_loosely	s:1__0	"0.1e1"
String#to_d "1__0"	s:1__0	to_d	"0.1e1"
BigDecimal.interpret_loosely "_1"	$B	interpret_loosely	s:_1	"0.0"
String#to_d "_1"	s:_1	to_d	"0.0"
BigDecimal.interpret_loosely "1_"	$B	interpret_loosely	s:1_	"0.1e1"
String#to_d "1_"	s:1_	to_d	"0.1e1"
BigDecimal.interpret_loosely "1_.5"	$B	interpret_loosely	s:1_.5	"0.1e1"
String#to_d "1_.5"	s:1_.5	to_d	"0.1e1"
BigDecimal.interpret_loosely "1.5_5"	$B	interpret_loosely	s:1.5_5	"0.155e1"
String#to_d "1.5_5"	s:1.5_5	to_d	"0.155e1"
BigDecimal.interpret_loosely "1.5_"	$B	interpret_loosely	s:1.5_	"0.15e1"
String#to_d "1.5_"	s:1.5_	to_d	"0.15e1"
BigDecimal.interpret_loosely "1e1_0"	$B	interpret_loosely	s:1e1_0	"0.1e11"
String#to_d "1e1_0"	s:1e1_0	to_d	"0.1e11"
BigDecimal.interpret_loosely "45.67 degrees"	$B	interpret_loosely	s:45.67 degrees	"0.4567e2"
String#to_d "45.67 degrees"	s:45.67 degrees	to_d	"0.4567e2"
BigDecimal.interpret_loosely "123.45e1"	$B	interpret_loosely	s:123.45e1	"0.12345e4"
String#to_d "123.45e1"	s:123.45e1	to_d	"0.12345e4"
BigDecimal.interpret_loosely ".5"	$B	interpret_loosely	s:.5	"0.5e0"
String#to_d ".5"	s:.5	to_d	"0.5e0"
BigDecimal.interpret_loosely "-.5"	$B	interpret_loosely	s:-.5	"-0.5e0"
String#to_d "-.5"	s:-.5	to_d	"-0.5e0"
BigDecimal.interpret_loosely "5."	$B	interpret_loosely	s:5.	"0.5e1"
String#to_d "5."	s:5.	to_d	"0.5e1"
BigDecimal.interpret_loosely "1 2"	$B	interpret_loosely	s:1 2	"0.1e1"
String#to_d "1 2"	s:1 2	to_d	"0.1e1"
BigDecimal.interpret_loosely "1,5"	$B	interpret_loosely	s:1,5	"0.1e1"
String#to_d "1,5"	s:1,5	to_d	"0.1e1"
BigDecimal.interpret_loosely "0x1A"	$B	interpret_loosely	s:0x1A	"0.0"
String#to_d "0x1A"	s:0x1A	to_d	"0.0"
BigDecimal.interpret_loosely "NaN"	$B	interpret_loosely	s:NaN	"NaN"
String#to_d "NaN"	s:NaN	to_d	"NaN"
BigDecimal.interpret_loosely "Infinity"	$B	interpret_loosely	s:Infinity	"Infinity"
String#to_d "Infinity"	s:Infinity	to_d	"Infinity"
BigDecimal.interpret_loosely "-Infinity"	$B	interpret_loosely	s:-Infinity	"-Infinity"
String#to_d "-Infinity"	s:-Infinity	to_d	"-Infinity"
BigDecimal.interpret_loosely "NaN1"	$B	interpret_loosely	s:NaN1	"0.0"
String#to_d "NaN1"	s:NaN1	to_d	"0.0"
BigDecimal.interpret_loosely "Infinity x"	$B	interpret_loosely	s:Infinity x	"0.0"
String#to_d "Infinity x"	s:Infinity x	to_d	"0.0"
BigDecimal.interpret_loosely "12abc34"	$B	interpret_loosely	s:12abc34	"0.12e2"
String#to_d "12abc34"	s:12abc34	to_d	"0.12e2"
BigDecimal.interpret_loosely "1.2.3"	$B	interpret_loosely	s:1.2.3	"0.12e1"
String#to_d "1.2.3"	s:1.2.3	to_d	"0.12e1"
BigDecimal.interpret_loosely "--1"	$B	interpret_loosely	s:--1	"-0.0"
String#to_d "--1"	s:--1	to_d	"-0.0"
BigDecimal.interpret_loosely "1e5.5"	$B	interpret_loosely	s:1e5.5	"0.1e6"
String#to_d "1e5.5"	s:1e5.5	to_d	"0.1e6"
BigDecimal.interpret_loosely "#1.5"	$B	interpret_loosely	s:#1.5	"0.15e1"
String#to_d "#1.5"	s:#1.5	to_d	"0.15e1"
BigDecimal.interpret_loosely "1e400"	$B	interpret_loosely	s:1e400	"0.1e401"
String#to_d "1e400"	s:1e400	to_d	"0.1e401"
BigDecimal.interpret_loosely "-1e400"	$B	interpret_loosely	s:-1e400	"-0.1e401"
String#to_d "-1e400"	s:-1e400	to_d	"-0.1e401"
BigDecimal.interpret_loosely "1e-400"	$B	interpret_loosely	s:1e-400	"0.1e-399"
String#to_d "1e-400"	s:1e-400	to_d	"0.1e-399"
BigDecimal.interpret_loosely "-0"	$B	interpret_loosely	s:-0	"-0.0"
String#to_d "-0"	s:-0	to_d	"-0.0"
BigDecimal.interpret_loosely "-0.0"	$B	interpret_loosely	s:-0.0	"-0.0"
String#to_d "-0.0"	s:-0.0	to_d	"-0.0"
BigDecimal.interpret_loosely "00012"	$B	interpret_loosely	s:00012	"0.12e2"
String#to_d "00012"	s:00012	to_d	"0.12e2"
BigDecimal.interpret_loosely "1.5\\n2.5"	$B	interpret_loosely	s:1.5\n2.5	"0.15e1"
String#to_d "1.5\\n2.5"	s:1.5\n2.5	to_d	"0.15e1"
BigDecimal.interpret_loosely "\\t 7 \\n"	$B	interpret_loosely	s:\t 7 \n	"0.7e1"
String#to_d "\\t 7 \\n"	s:\t 7 \n	to_d	"0.7e1"
BigDecimal.interpret_loosely "1.5\\0 2"	$B	interpret_loosely	s:1.5\0 2	"0.15e1"
String#to_d "1.5\\0 2"	s:1.5\0 2	to_d	"0.15e1"
BigDecimal.interpret_loosely integer	$B	interpret_loosely	i:1	!TypeError: no implicit conversion of Integer into String
BigDecimal.interpret_loosely nil	$B	interpret_loosely	N	!TypeError: no implicit conversion of nil into String
BigDecimal.interpret_loosely symbol	$B	interpret_loosely	y:sym	!TypeError: no implicit conversion of Symbol into String
BigDecimal.interpret_loosely to_str object	$B	interpret_loosely	o:loose	"0.35e1"
BigDecimal.interpret_loosely NaN exception mode	%exc=i:2	$B	interpret_loosely	s:NaN	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#precision_scale props 0	d:0	@props	[0, 0, [0, 0], 0, 0, 1, [1, "0", 10, 0]]
BigDecimal#precision 0	d:0	precision	0
BigDecimal#scale 0	d:0	scale	0
BigDecimal#precision_scale 0	d:0	precision_scale	[0, 0]
BigDecimal#n_significant_digits 0	d:0	n_significant_digits	0
BigDecimal#exponent 0	d:0	exponent	0
BigDecimal#sign 0	d:0	sign	1
BigDecimal#split 0	d:0	split	[1, "0", 10, 0]
BigDecimal#inspect 0	d:0	inspect	"0.0"
BigDecimal#nan? 0	d:0	nan?	false
BigDecimal#infinite? 0	d:0	infinite?	nil
BigDecimal#finite? 0	d:0	finite?	true
BigDecimal#zero? 0	d:0	zero?	true
BigDecimal#nonzero? 0	d:0	nonzero?	nil
BigDecimal#_dump 0	d:0	_dump	"9:0.0"
BigDecimal._load of _dump 0	$B	_load	s:9:0.0	"0.0"
BigDecimal#precision_scale props -0	d:-0	@props	[0, 0, [0, 0], 0, 0, -1, [-1, "0", 10, 0]]
BigDecimal#precision -0	d:-0	precision	0
BigDecimal#scale -0	d:-0	scale	0
BigDecimal#precision_scale -0	d:-0	precision_scale	[0, 0]
BigDecimal#n_significant_digits -0	d:-0	n_significant_digits	0
BigDecimal#exponent -0	d:-0	exponent	0
BigDecimal#sign -0	d:-0	sign	-1
BigDecimal#split -0	d:-0	split	[-1, "0", 10, 0]
BigDecimal#inspect -0	d:-0	inspect	"-0.0"
BigDecimal#nan? -0	d:-0	nan?	false
BigDecimal#infinite? -0	d:-0	infinite?	nil
BigDecimal#finite? -0	d:-0	finite?	true
BigDecimal#zero? -0	d:-0	zero?	true
BigDecimal#nonzero? -0	d:-0	nonzero?	nil
BigDecimal#_dump -0	d:-0	_dump	"9:-0.0"
BigDecimal._load of _dump -0	$B	_load	s:9:-0.0	"-0.0"
BigDecimal#precision_scale props 1	d:1	@props	[1, 0, [1, 0], 1, 1, 2, [1, "1", 10, 1]]
BigDecimal#precision 1	d:1	precision	1
BigDecimal#scale 1	d:1	scale	0
BigDecimal#precision_scale 1	d:1	precision_scale	[1, 0]
BigDecimal#n_significant_digits 1	d:1	n_significant_digits	1
BigDecimal#exponent 1	d:1	exponent	1
BigDecimal#sign 1	d:1	sign	2
BigDecimal#split 1	d:1	split	[1, "1", 10, 1]
BigDecimal#inspect 1	d:1	inspect	"0.1e1"
BigDecimal#nan? 1	d:1	nan?	false
BigDecimal#infinite? 1	d:1	infinite?	nil
BigDecimal#finite? 1	d:1	finite?	true
BigDecimal#zero? 1	d:1	zero?	false
BigDecimal#nonzero? 1	d:1	nonzero?	"0.1e1"
BigDecimal#_dump 1	d:1	_dump	"9:0.1e1"
BigDecimal._load of _dump 1	$B	_load	s:9:0.1e1	"0.1e1"
BigDecimal#precision_scale props -1	d:-1	@props	[1, 0, [1, 0], 1, 1, -2, [-1, "1", 10, 1]]
BigDecimal#precision -1	d:-1	precision	1
BigDecimal#scale -1	d:-1	scale	0
BigDecimal#precision_scale -1	d:-1	precision_scale	[1, 0]
BigDecimal#n_significant_digits -1	d:-1	n_significant_digits	1
BigDecimal#exponent -1	d:-1	exponent	1
BigDecimal#sign -1	d:-1	sign	-2
BigDecimal#split -1	d:-1	split	[-1, "1", 10, 1]
BigDecimal#inspect -1	d:-1	inspect	"-0.1e1"
BigDecimal#nan? -1	d:-1	nan?	false
BigDecimal#infinite? -1	d:-1	infinite?	nil
BigDecimal#finite? -1	d:-1	finite?	true
BigDecimal#zero? -1	d:-1	zero?	false
BigDecimal#nonzero? -1	d:-1	nonzero?	"-0.1e1"
BigDecimal#_dump -1	d:-1	_dump	"9:-0.1e1"
BigDecimal._load of _dump -1	$B	_load	s:9:-0.1e1	"-0.1e1"
BigDecimal#precision_scale props 1.1	d:1.1	@props	[2, 1, [2, 1], 2, 1, 2, [1, "11", 10, 1]]
BigDecimal#precision 1.1	d:1.1	precision	2
BigDecimal#scale 1.1	d:1.1	scale	1
BigDecimal#precision_scale 1.1	d:1.1	precision_scale	[2, 1]
BigDecimal#n_significant_digits 1.1	d:1.1	n_significant_digits	2
BigDecimal#exponent 1.1	d:1.1	exponent	1
BigDecimal#sign 1.1	d:1.1	sign	2
BigDecimal#split 1.1	d:1.1	split	[1, "11", 10, 1]
BigDecimal#inspect 1.1	d:1.1	inspect	"0.11e1"
BigDecimal#nan? 1.1	d:1.1	nan?	false
BigDecimal#infinite? 1.1	d:1.1	infinite?	nil
BigDecimal#finite? 1.1	d:1.1	finite?	true
BigDecimal#zero? 1.1	d:1.1	zero?	false
BigDecimal#nonzero? 1.1	d:1.1	nonzero?	"0.11e1"
BigDecimal#_dump 1.1	d:1.1	_dump	"18:0.11e1"
BigDecimal._load of _dump 1.1	$B	_load	s:18:0.11e1	"0.11e1"
BigDecimal#precision_scale props 3.1415	d:3.1415	@props	[5, 4, [5, 4], 5, 1, 2, [1, "31415", 10, 1]]
BigDecimal#precision 3.1415	d:3.1415	precision	5
BigDecimal#scale 3.1415	d:3.1415	scale	4
BigDecimal#precision_scale 3.1415	d:3.1415	precision_scale	[5, 4]
BigDecimal#n_significant_digits 3.1415	d:3.1415	n_significant_digits	5
BigDecimal#exponent 3.1415	d:3.1415	exponent	1
BigDecimal#sign 3.1415	d:3.1415	sign	2
BigDecimal#split 3.1415	d:3.1415	split	[1, "31415", 10, 1]
BigDecimal#inspect 3.1415	d:3.1415	inspect	"0.31415e1"
BigDecimal#nan? 3.1415	d:3.1415	nan?	false
BigDecimal#infinite? 3.1415	d:3.1415	infinite?	nil
BigDecimal#finite? 3.1415	d:3.1415	finite?	true
BigDecimal#zero? 3.1415	d:3.1415	zero?	false
BigDecimal#nonzero? 3.1415	d:3.1415	nonzero?	"0.31415e1"
BigDecimal#_dump 3.1415	d:3.1415	_dump	"18:0.31415e1"
BigDecimal._load of _dump 3.1415	$B	_load	s:18:0.31415e1	"0.31415e1"
BigDecimal#precision_scale props -1e20	d:-1e20	@props	[21, 0, [21, 0], 1, 21, -2, [-1, "1", 10, 21]]
BigDecimal#precision -1e20	d:-1e20	precision	21
BigDecimal#scale -1e20	d:-1e20	scale	0
BigDecimal#precision_scale -1e20	d:-1e20	precision_scale	[21, 0]
BigDecimal#n_significant_digits -1e20	d:-1e20	n_significant_digits	1
BigDecimal#exponent -1e20	d:-1e20	exponent	21
BigDecimal#sign -1e20	d:-1e20	sign	-2
BigDecimal#split -1e20	d:-1e20	split	[-1, "1", 10, 21]
BigDecimal#inspect -1e20	d:-1e20	inspect	"-0.1e21"
BigDecimal#nan? -1e20	d:-1e20	nan?	false
BigDecimal#infinite? -1e20	d:-1e20	infinite?	nil
BigDecimal#finite? -1e20	d:-1e20	finite?	true
BigDecimal#zero? -1e20	d:-1e20	zero?	false
BigDecimal#nonzero? -1e20	d:-1e20	nonzero?	"-0.1e21"
BigDecimal#_dump -1e20	d:-1e20	_dump	"9:-0.1e21"
BigDecimal._load of _dump -1e20	$B	_load	s:9:-0.1e21	"-0.1e21"
BigDecimal#precision_scale props 1e-20	d:1e-20	@props	[20, 20, [20, 20], 1, -19, 2, [1, "1", 10, -19]]
BigDecimal#precision 1e-20	d:1e-20	precision	20
BigDecimal#scale 1e-20	d:1e-20	scale	20
BigDecimal#precision_scale 1e-20	d:1e-20	precision_scale	[20, 20]
BigDecimal#n_significant_digits 1e-20	d:1e-20	n_significant_digits	1
BigDecimal#exponent 1e-20	d:1e-20	exponent	-19
BigDecimal#sign 1e-20	d:1e-20	sign	2
BigDecimal#split 1e-20	d:1e-20	split	[1, "1", 10, -19]
BigDecimal#inspect 1e-20	d:1e-20	inspect	"0.1e-19"
BigDecimal#nan? 1e-20	d:1e-20	nan?	false
BigDecimal#infinite? 1e-20	d:1e-20	infinite?	nil
BigDecimal#finite? 1e-20	d:1e-20	finite?	true
BigDecimal#zero? 1e-20	d:1e-20	zero?	false
BigDecimal#nonzero? 1e-20	d:1e-20	nonzero?	"0.1e-19"
BigDecimal#_dump 1e-20	d:1e-20	_dump	"9:0.1e-19"
BigDecimal._load of _dump 1e-20	$B	_load	s:9:0.1e-19	"0.1e-19"
BigDecimal#precision_scale props 1e20	d:1e20	@props	[21, 0, [21, 0], 1, 21, 2, [1, "1", 10, 21]]
BigDecimal#precision 1e20	d:1e20	precision	21
BigDecimal#scale 1e20	d:1e20	scale	0
BigDecimal#precision_scale 1e20	d:1e20	precision_scale	[21, 0]
BigDecimal#n_significant_digits 1e20	d:1e20	n_significant_digits	1
BigDecimal#exponent 1e20	d:1e20	exponent	21
BigDecimal#sign 1e20	d:1e20	sign	2
BigDecimal#split 1e20	d:1e20	split	[1, "1", 10, 21]
BigDecimal#inspect 1e20	d:1e20	inspect	"0.1e21"
BigDecimal#nan? 1e20	d:1e20	nan?	false
BigDecimal#infinite? 1e20	d:1e20	infinite?	nil
BigDecimal#finite? 1e20	d:1e20	finite?	true
BigDecimal#zero? 1e20	d:1e20	zero?	false
BigDecimal#nonzero? 1e20	d:1e20	nonzero?	"0.1e21"
BigDecimal#_dump 1e20	d:1e20	_dump	"9:0.1e21"
BigDecimal._load of _dump 1e20	$B	_load	s:9:0.1e21	"0.1e21"
BigDecimal#precision_scale props 123.456	d:123.456	@props	[6, 3, [6, 3], 6, 3, 2, [1, "123456", 10, 3]]
BigDecimal#precision 123.456	d:123.456	precision	6
BigDecimal#scale 123.456	d:123.456	scale	3
BigDecimal#precision_scale 123.456	d:123.456	precision_scale	[6, 3]
BigDecimal#n_significant_digits 123.456	d:123.456	n_significant_digits	6
BigDecimal#exponent 123.456	d:123.456	exponent	3
BigDecimal#sign 123.456	d:123.456	sign	2
BigDecimal#split 123.456	d:123.456	split	[1, "123456", 10, 3]
BigDecimal#inspect 123.456	d:123.456	inspect	"0.123456e3"
BigDecimal#nan? 123.456	d:123.456	nan?	false
BigDecimal#infinite? 123.456	d:123.456	infinite?	nil
BigDecimal#finite? 123.456	d:123.456	finite?	true
BigDecimal#zero? 123.456	d:123.456	zero?	false
BigDecimal#nonzero? 123.456	d:123.456	nonzero?	"0.123456e3"
BigDecimal#_dump 123.456	d:123.456	_dump	"18:0.123456e3"
BigDecimal._load of _dump 123.456	$B	_load	s:18:0.123456e3	"0.123456e3"
BigDecimal#precision_scale props 0.05	d:0.05	@props	[2, 2, [2, 2], 1, -1, 2, [1, "5", 10, -1]]
BigDecimal#precision 0.05	d:0.05	precision	2
BigDecimal#scale 0.05	d:0.05	scale	2
BigDecimal#precision_scale 0.05	d:0.05	precision_scale	[2, 2]
BigDecimal#n_significant_digits 0.05	d:0.05	n_significant_digits	1
BigDecimal#exponent 0.05	d:0.05	exponent	-1
BigDecimal#sign 0.05	d:0.05	sign	2
BigDecimal#split 0.05	d:0.05	split	[1, "5", 10, -1]
BigDecimal#inspect 0.05	d:0.05	inspect	"0.5e-1"
BigDecimal#nan? 0.05	d:0.05	nan?	false
BigDecimal#infinite? 0.05	d:0.05	infinite?	nil
BigDecimal#finite? 0.05	d:0.05	finite?	true
BigDecimal#zero? 0.05	d:0.05	zero?	false
BigDecimal#nonzero? 0.05	d:0.05	nonzero?	"0.5e-1"
BigDecimal#_dump 0.05	d:0.05	_dump	"9:0.5e-1"
BigDecimal._load of _dump 0.05	$B	_load	s:9:0.5e-1	"0.5e-1"
BigDecimal#precision_scale props 0.5	d:0.5	@props	[1, 1, [1, 1], 1, 0, 2, [1, "5", 10, 0]]
BigDecimal#precision 0.5	d:0.5	precision	1
BigDecimal#scale 0.5	d:0.5	scale	1
BigDecimal#precision_scale 0.5	d:0.5	precision_scale	[1, 1]
BigDecimal#n_significant_digits 0.5	d:0.5	n_significant_digits	1
BigDecimal#exponent 0.5	d:0.5	exponent	0
BigDecimal#sign 0.5	d:0.5	sign	2
BigDecimal#split 0.5	d:0.5	split	[1, "5", 10, 0]
BigDecimal#inspect 0.5	d:0.5	inspect	"0.5e0"
BigDecimal#nan? 0.5	d:0.5	nan?	false
BigDecimal#infinite? 0.5	d:0.5	infinite?	nil
BigDecimal#finite? 0.5	d:0.5	finite?	true
BigDecimal#zero? 0.5	d:0.5	zero?	false
BigDecimal#nonzero? 0.5	d:0.5	nonzero?	"0.5e0"
BigDecimal#_dump 0.5	d:0.5	_dump	"9:0.5e0"
BigDecimal._load of _dump 0.5	$B	_load	s:9:0.5e0	"0.5e0"
BigDecimal#precision_scale props 100	d:100	@props	[3, 0, [3, 0], 1, 3, 2, [1, "1", 10, 3]]
BigDecimal#precision 100	d:100	precision	3
BigDecimal#scale 100	d:100	scale	0
BigDecimal#precision_scale 100	d:100	precision_scale	[3, 0]
BigDecimal#n_significant_digits 100	d:100	n_significant_digits	1
BigDecimal#exponent 100	d:100	exponent	3
BigDecimal#sign 100	d:100	sign	2
BigDecimal#split 100	d:100	split	[1, "1", 10, 3]
BigDecimal#inspect 100	d:100	inspect	"0.1e3"
BigDecimal#nan? 100	d:100	nan?	false
BigDecimal#infinite? 100	d:100	infinite?	nil
BigDecimal#finite? 100	d:100	finite?	true
BigDecimal#zero? 100	d:100	zero?	false
BigDecimal#nonzero? 100	d:100	nonzero?	"0.1e3"
BigDecimal#_dump 100	d:100	_dump	"9:0.1e3"
BigDecimal._load of _dump 100	$B	_load	s:9:0.1e3	"0.1e3"
BigDecimal#precision_scale props 1200	d:1200	@props	[4, 0, [4, 0], 2, 4, 2, [1, "12", 10, 4]]
BigDecimal#precision 1200	d:1200	precision	4
BigDecimal#scale 1200	d:1200	scale	0
BigDecimal#precision_scale 1200	d:1200	precision_scale	[4, 0]
BigDecimal#n_significant_digits 1200	d:1200	n_significant_digits	2
BigDecimal#exponent 1200	d:1200	exponent	4
BigDecimal#sign 1200	d:1200	sign	2
BigDecimal#split 1200	d:1200	split	[1, "12", 10, 4]
BigDecimal#inspect 1200	d:1200	inspect	"0.12e4"
BigDecimal#nan? 1200	d:1200	nan?	false
BigDecimal#infinite? 1200	d:1200	infinite?	nil
BigDecimal#finite? 1200	d:1200	finite?	true
BigDecimal#zero? 1200	d:1200	zero?	false
BigDecimal#nonzero? 1200	d:1200	nonzero?	"0.12e4"
BigDecimal#_dump 1200	d:1200	_dump	"9:0.12e4"
BigDecimal._load of _dump 1200	$B	_load	s:9:0.12e4	"0.12e4"
BigDecimal#precision_scale props 0.00120	d:0.00120	@props	[4, 4, [4, 4], 2, -2, 2, [1, "12", 10, -2]]
BigDecimal#precision 0.00120	d:0.00120	precision	4
BigDecimal#scale 0.00120	d:0.00120	scale	4
BigDecimal#precision_scale 0.00120	d:0.00120	precision_scale	[4, 4]
BigDecimal#n_significant_digits 0.00120	d:0.00120	n_significant_digits	2
BigDecimal#exponent 0.00120	d:0.00120	exponent	-2
BigDecimal#sign 0.00120	d:0.00120	sign	2
BigDecimal#split 0.00120	d:0.00120	split	[1, "12", 10, -2]
BigDecimal#inspect 0.00120	d:0.00120	inspect	"0.12e-2"
BigDecimal#nan? 0.00120	d:0.00120	nan?	false
BigDecimal#infinite? 0.00120	d:0.00120	infinite?	nil
BigDecimal#finite? 0.00120	d:0.00120	finite?	true
BigDecimal#zero? 0.00120	d:0.00120	zero?	false
BigDecimal#nonzero? 0.00120	d:0.00120	nonzero?	"0.12e-2"
BigDecimal#_dump 0.00120	d:0.00120	_dump	"9:0.12e-2"
BigDecimal._load of _dump 0.00120	$B	_load	s:9:0.12e-2	"0.12e-2"
BigDecimal#precision_scale props 123456789012345678901234567890	d:123456789012345678901234567890	@props	[30, 0, [30, 0], 29, 30, 2, [1, "12345678901234567890123456789", 10, 30]]
BigDecimal#precision 123456789012345678901234567890	d:123456789012345678901234567890	precision	30
BigDecimal#scale 123456789012345678901234567890	d:123456789012345678901234567890	scale	0
BigDecimal#precision_scale 123456789012345678901234567890	d:123456789012345678901234567890	precision_scale	[30, 0]
BigDecimal#n_significant_digits 123456789012345678901234567890	d:123456789012345678901234567890	n_significant_digits	29
BigDecimal#exponent 123456789012345678901234567890	d:123456789012345678901234567890	exponent	30
BigDecimal#sign 123456789012345678901234567890	d:123456789012345678901234567890	sign	2
BigDecimal#split 123456789012345678901234567890	d:123456789012345678901234567890	split	[1, "12345678901234567890123456789", 10, 30]
BigDecimal#inspect 123456789012345678901234567890	d:123456789012345678901234567890	inspect	"0.12345678901234567890123456789e30"
BigDecimal#nan? 123456789012345678901234567890	d:123456789012345678901234567890	nan?	false
BigDecimal#infinite? 123456789012345678901234567890	d:123456789012345678901234567890	infinite?	nil
BigDecimal#finite? 123456789012345678901234567890	d:123456789012345678901234567890	finite?	true
BigDecimal#zero? 123456789012345678901234567890	d:123456789012345678901234567890	zero?	false
BigDecimal#nonzero? 123456789012345678901234567890	d:123456789012345678901234567890	nonzero?	"0.12345678901234567890123456789e30"
BigDecimal#_dump 123456789012345678901234567890	d:123456789012345678901234567890	_dump	"36:0.12345678901234567890123456789e30"
BigDecimal._load of _dump 123456789012345678901234567890	$B	_load	s:36:0.12345678901234567890123456789e30	"0.12345678901234567890123456789e30"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#precision_scale props 0.000000000123456789	d:0.000000000123456789	@props	[18, 18, [18, 18], 9, -9, 2, [1, "123456789", 10, -9]]
BigDecimal#precision 0.000000000123456789	d:0.000000000123456789	precision	18
BigDecimal#scale 0.000000000123456789	d:0.000000000123456789	scale	18
BigDecimal#precision_scale 0.000000000123456789	d:0.000000000123456789	precision_scale	[18, 18]
BigDecimal#n_significant_digits 0.000000000123456789	d:0.000000000123456789	n_significant_digits	9
BigDecimal#exponent 0.000000000123456789	d:0.000000000123456789	exponent	-9
BigDecimal#sign 0.000000000123456789	d:0.000000000123456789	sign	2
BigDecimal#split 0.000000000123456789	d:0.000000000123456789	split	[1, "123456789", 10, -9]
BigDecimal#inspect 0.000000000123456789	d:0.000000000123456789	inspect	"0.123456789e-9"
BigDecimal#nan? 0.000000000123456789	d:0.000000000123456789	nan?	false
BigDecimal#infinite? 0.000000000123456789	d:0.000000000123456789	infinite?	nil
BigDecimal#finite? 0.000000000123456789	d:0.000000000123456789	finite?	true
BigDecimal#zero? 0.000000000123456789	d:0.000000000123456789	zero?	false
BigDecimal#nonzero? 0.000000000123456789	d:0.000000000123456789	nonzero?	"0.123456789e-9"
BigDecimal#_dump 0.000000000123456789	d:0.000000000123456789	_dump	"9:0.123456789e-9"
BigDecimal._load of _dump 0.000000000123456789	$B	_load	s:9:0.123456789e-9	"0.123456789e-9"
BigDecimal#precision_scale props 9999999999.9999999999	d:9999999999.9999999999	@props	[20, 10, [20, 10], 20, 10, 2, [1, "99999999999999999999", 10, 10]]
BigDecimal#precision 9999999999.9999999999	d:9999999999.9999999999	precision	20
BigDecimal#scale 9999999999.9999999999	d:9999999999.9999999999	scale	10
BigDecimal#precision_scale 9999999999.9999999999	d:9999999999.9999999999	precision_scale	[20, 10]
BigDecimal#n_significant_digits 9999999999.9999999999	d:9999999999.9999999999	n_significant_digits	20
BigDecimal#exponent 9999999999.9999999999	d:9999999999.9999999999	exponent	10
BigDecimal#sign 9999999999.9999999999	d:9999999999.9999999999	sign	2
BigDecimal#split 9999999999.9999999999	d:9999999999.9999999999	split	[1, "99999999999999999999", 10, 10]
BigDecimal#inspect 9999999999.9999999999	d:9999999999.9999999999	inspect	"0.99999999999999999999e10"
BigDecimal#nan? 9999999999.9999999999	d:9999999999.9999999999	nan?	false
BigDecimal#infinite? 9999999999.9999999999	d:9999999999.9999999999	infinite?	nil
BigDecimal#finite? 9999999999.9999999999	d:9999999999.9999999999	finite?	true
BigDecimal#zero? 9999999999.9999999999	d:9999999999.9999999999	zero?	false
BigDecimal#nonzero? 9999999999.9999999999	d:9999999999.9999999999	nonzero?	"0.99999999999999999999e10"
BigDecimal#_dump 9999999999.9999999999	d:9999999999.9999999999	_dump	"36:0.99999999999999999999e10"
BigDecimal._load of _dump 9999999999.9999999999	$B	_load	s:36:0.99999999999999999999e10	"0.99999999999999999999e10"
BigDecimal#precision_scale props 1e100	d:1e100	@props	[101, 0, [101, 0], 1, 101, 2, [1, "1", 10, 101]]
BigDecimal#precision 1e100	d:1e100	precision	101
BigDecimal#scale 1e100	d:1e100	scale	0
BigDecimal#precision_scale 1e100	d:1e100	precision_scale	[101, 0]
BigDecimal#n_significant_digits 1e100	d:1e100	n_significant_digits	1
BigDecimal#exponent 1e100	d:1e100	exponent	101
BigDecimal#sign 1e100	d:1e100	sign	2
BigDecimal#split 1e100	d:1e100	split	[1, "1", 10, 101]
BigDecimal#inspect 1e100	d:1e100	inspect	"0.1e101"
BigDecimal#nan? 1e100	d:1e100	nan?	false
BigDecimal#infinite? 1e100	d:1e100	infinite?	nil
BigDecimal#finite? 1e100	d:1e100	finite?	true
BigDecimal#zero? 1e100	d:1e100	zero?	false
BigDecimal#nonzero? 1e100	d:1e100	nonzero?	"0.1e101"
BigDecimal#_dump 1e100	d:1e100	_dump	"9:0.1e101"
BigDecimal._load of _dump 1e100	$B	_load	s:9:0.1e101	"0.1e101"
BigDecimal#precision_scale props 1e-100	d:1e-100	@props	[100, 100, [100, 100], 1, -99, 2, [1, "1", 10, -99]]
BigDecimal#precision 1e-100	d:1e-100	precision	100
BigDecimal#scale 1e-100	d:1e-100	scale	100
BigDecimal#precision_scale 1e-100	d:1e-100	precision_scale	[100, 100]
BigDecimal#n_significant_digits 1e-100	d:1e-100	n_significant_digits	1
BigDecimal#exponent 1e-100	d:1e-100	exponent	-99
BigDecimal#sign 1e-100	d:1e-100	sign	2
BigDecimal#split 1e-100	d:1e-100	split	[1, "1", 10, -99]
BigDecimal#inspect 1e-100	d:1e-100	inspect	"0.1e-99"
BigDecimal#nan? 1e-100	d:1e-100	nan?	false
BigDecimal#infinite? 1e-100	d:1e-100	infinite?	nil
BigDecimal#finite? 1e-100	d:1e-100	finite?	true
BigDecimal#zero? 1e-100	d:1e-100	zero?	false
BigDecimal#nonzero? 1e-100	d:1e-100	nonzero?	"0.1e-99"
BigDecimal#_dump 1e-100	d:1e-100	_dump	"9:0.1e-99"
BigDecimal._load of _dump 1e-100	$B	_load	s:9:0.1e-99	"0.1e-99"
BigDecimal#precision_scale props 12345678.123456789	d:12345678.123456789	@props	[17, 9, [17, 9], 17, 8, 2, [1, "12345678123456789", 10, 8]]
BigDecimal#precision 12345678.123456789	d:12345678.123456789	precision	17
BigDecimal#scale 12345678.123456789	d:12345678.123456789	scale	9
BigDecimal#precision_scale 12345678.123456789	d:12345678.123456789	precision_scale	[17, 9]
BigDecimal#n_significant_digits 12345678.123456789	d:12345678.123456789	n_significant_digits	17
BigDecimal#exponent 12345678.123456789	d:12345678.123456789	exponent	8
BigDecimal#sign 12345678.123456789	d:12345678.123456789	sign	2
BigDecimal#split 12345678.123456789	d:12345678.123456789	split	[1, "12345678123456789", 10, 8]
BigDecimal#inspect 12345678.123456789	d:12345678.123456789	inspect	"0.12345678123456789e8"
BigDecimal#nan? 12345678.123456789	d:12345678.123456789	nan?	false
BigDecimal#infinite? 12345678.123456789	d:12345678.123456789	infinite?	nil
BigDecimal#finite? 12345678.123456789	d:12345678.123456789	finite?	true
BigDecimal#zero? 12345678.123456789	d:12345678.123456789	zero?	false
BigDecimal#nonzero? 12345678.123456789	d:12345678.123456789	nonzero?	"0.12345678123456789e8"
BigDecimal#_dump 12345678.123456789	d:12345678.123456789	_dump	"18:0.12345678123456789e8"
BigDecimal._load of _dump 12345678.123456789	$B	_load	s:18:0.12345678123456789e8	"0.12345678123456789e8"
BigDecimal#precision_scale props 1000000000	d:1000000000	@props	[10, 0, [10, 0], 1, 10, 2, [1, "1", 10, 10]]
BigDecimal#precision 1000000000	d:1000000000	precision	10
BigDecimal#scale 1000000000	d:1000000000	scale	0
BigDecimal#precision_scale 1000000000	d:1000000000	precision_scale	[10, 0]
BigDecimal#n_significant_digits 1000000000	d:1000000000	n_significant_digits	1
BigDecimal#exponent 1000000000	d:1000000000	exponent	10
BigDecimal#sign 1000000000	d:1000000000	sign	2
BigDecimal#split 1000000000	d:1000000000	split	[1, "1", 10, 10]
BigDecimal#inspect 1000000000	d:1000000000	inspect	"0.1e10"
BigDecimal#nan? 1000000000	d:1000000000	nan?	false
BigDecimal#infinite? 1000000000	d:1000000000	infinite?	nil
BigDecimal#finite? 1000000000	d:1000000000	finite?	true
BigDecimal#zero? 1000000000	d:1000000000	zero?	false
BigDecimal#nonzero? 1000000000	d:1000000000	nonzero?	"0.1e10"
BigDecimal#_dump 1000000000	d:1000000000	_dump	"9:0.1e10"
BigDecimal._load of _dump 1000000000	$B	_load	s:9:0.1e10	"0.1e10"
BigDecimal#precision_scale props 0.000000001	d:0.000000001	@props	[9, 9, [9, 9], 1, -8, 2, [1, "1", 10, -8]]
BigDecimal#precision 0.000000001	d:0.000000001	precision	9
BigDecimal#scale 0.000000001	d:0.000000001	scale	9
BigDecimal#precision_scale 0.000000001	d:0.000000001	precision_scale	[9, 9]
BigDecimal#n_significant_digits 0.000000001	d:0.000000001	n_significant_digits	1
BigDecimal#exponent 0.000000001	d:0.000000001	exponent	-8
BigDecimal#sign 0.000000001	d:0.000000001	sign	2
BigDecimal#split 0.000000001	d:0.000000001	split	[1, "1", 10, -8]
BigDecimal#inspect 0.000000001	d:0.000000001	inspect	"0.1e-8"
BigDecimal#nan? 0.000000001	d:0.000000001	nan?	false
BigDecimal#infinite? 0.000000001	d:0.000000001	infinite?	nil
BigDecimal#finite? 0.000000001	d:0.000000001	finite?	true
BigDecimal#zero? 0.000000001	d:0.000000001	zero?	false
BigDecimal#nonzero? 0.000000001	d:0.000000001	nonzero?	"0.1e-8"
BigDecimal#_dump 0.000000001	d:0.000000001	_dump	"9:0.1e-8"
BigDecimal._load of _dump 0.000000001	$B	_load	s:9:0.1e-8	"0.1e-8"
BigDecimal#precision_scale props 999999999	d:999999999	@props	[9, 0, [9, 0], 9, 9, 2, [1, "999999999", 10, 9]]
BigDecimal#precision 999999999	d:999999999	precision	9
BigDecimal#scale 999999999	d:999999999	scale	0
BigDecimal#precision_scale 999999999	d:999999999	precision_scale	[9, 0]
BigDecimal#n_significant_digits 999999999	d:999999999	n_significant_digits	9
BigDecimal#exponent 999999999	d:999999999	exponent	9
BigDecimal#sign 999999999	d:999999999	sign	2
BigDecimal#split 999999999	d:999999999	split	[1, "999999999", 10, 9]
BigDecimal#inspect 999999999	d:999999999	inspect	"0.999999999e9"
BigDecimal#nan? 999999999	d:999999999	nan?	false
BigDecimal#infinite? 999999999	d:999999999	infinite?	nil
BigDecimal#finite? 999999999	d:999999999	finite?	true
BigDecimal#zero? 999999999	d:999999999	zero?	false
BigDecimal#nonzero? 999999999	d:999999999	nonzero?	"0.999999999e9"
BigDecimal#_dump 999999999	d:999999999	_dump	"9:0.999999999e9"
BigDecimal._load of _dump 999999999	$B	_load	s:9:0.999999999e9	"0.999999999e9"
BigDecimal#precision_scale props 1234567890123456789	d:1234567890123456789	@props	[19, 0, [19, 0], 19, 19, 2, [1, "1234567890123456789", 10, 19]]
BigDecimal#precision 1234567890123456789	d:1234567890123456789	precision	19
BigDecimal#scale 1234567890123456789	d:1234567890123456789	scale	0
BigDecimal#precision_scale 1234567890123456789	d:1234567890123456789	precision_scale	[19, 0]
BigDecimal#n_significant_digits 1234567890123456789	d:1234567890123456789	n_significant_digits	19
BigDecimal#exponent 1234567890123456789	d:1234567890123456789	exponent	19
BigDecimal#sign 1234567890123456789	d:1234567890123456789	sign	2
BigDecimal#split 1234567890123456789	d:1234567890123456789	split	[1, "1234567890123456789", 10, 19]
BigDecimal#inspect 1234567890123456789	d:1234567890123456789	inspect	"0.1234567890123456789e19"
BigDecimal#nan? 1234567890123456789	d:1234567890123456789	nan?	false
BigDecimal#infinite? 1234567890123456789	d:1234567890123456789	infinite?	nil
BigDecimal#finite? 1234567890123456789	d:1234567890123456789	finite?	true
BigDecimal#zero? 1234567890123456789	d:1234567890123456789	zero?	false
BigDecimal#nonzero? 1234567890123456789	d:1234567890123456789	nonzero?	"0.1234567890123456789e19"
BigDecimal#_dump 1234567890123456789	d:1234567890123456789	_dump	"27:0.1234567890123456789e19"
BigDecimal._load of _dump 1234567890123456789	$B	_load	s:27:0.1234567890123456789e19	"0.1234567890123456789e19"
BigDecimal#precision_scale props NaN	d:NaN	@props	[0, 0, [0, 0], 0, 0, 0, [0, "NaN", 10, 0]]
BigDecimal#precision NaN	d:NaN	precision	0
BigDecimal#scale NaN	d:NaN	scale	0
BigDecimal#precision_scale NaN	d:NaN	precision_scale	[0, 0]
BigDecimal#n_significant_digits NaN	d:NaN	n_significant_digits	0
BigDecimal#exponent NaN	d:NaN	exponent	0
BigDecimal#sign NaN	d:NaN	sign	0
BigDecimal#split NaN	d:NaN	split	[0, "NaN", 10, 0]
BigDecimal#inspect NaN	d:NaN	inspect	"NaN"
BigDecimal#nan? NaN	d:NaN	nan?	true
BigDecimal#infinite? NaN	d:NaN	infinite?	nil
BigDecimal#finite? NaN	d:NaN	finite?	false
BigDecimal#zero? NaN	d:NaN	zero?	false
BigDecimal#nonzero? NaN	d:NaN	nonzero?	"NaN"
BigDecimal#_dump NaN	d:NaN	_dump	"9:NaN"
BigDecimal._load of _dump NaN	$B	_load	s:9:NaN	"NaN"
BigDecimal#precision_scale props Infinity	d:Infinity	@props	[0, 0, [0, 0], 0, 0, 3, [1, "Infinity", 10, 0]]
BigDecimal#precision Infinity	d:Infinity	precision	0
BigDecimal#scale Infinity	d:Infinity	scale	0
BigDecimal#precision_scale Infinity	d:Infinity	precision_scale	[0, 0]
BigDecimal#n_significant_digits Infinity	d:Infinity	n_significant_digits	0
BigDecimal#exponent Infinity	d:Infinity	exponent	0
BigDecimal#sign Infinity	d:Infinity	sign	3
BigDecimal#split Infinity	d:Infinity	split	[1, "Infinity", 10, 0]
BigDecimal#inspect Infinity	d:Infinity	inspect	"Infinity"
BigDecimal#nan? Infinity	d:Infinity	nan?	false
BigDecimal#infinite? Infinity	d:Infinity	infinite?	1
BigDecimal#finite? Infinity	d:Infinity	finite?	false
BigDecimal#zero? Infinity	d:Infinity	zero?	false
BigDecimal#nonzero? Infinity	d:Infinity	nonzero?	"Infinity"
BigDecimal#_dump Infinity	d:Infinity	_dump	"9:Infinity"
BigDecimal._load of _dump Infinity	$B	_load	s:9:Infinity	"Infinity"
BigDecimal#precision_scale props -Infinity	d:-Infinity	@props	[0, 0, [0, 0], 0, 0, -3, [-1, "Infinity", 10, 0]]
BigDecimal#precision -Infinity	d:-Infinity	precision	0
BigDecimal#scale -Infinity	d:-Infinity	scale	0
BigDecimal#precision_scale -Infinity	d:-Infinity	precision_scale	[0, 0]
BigDecimal#n_significant_digits -Infinity	d:-Infinity	n_significant_digits	0
BigDecimal#exponent -Infinity	d:-Infinity	exponent	0
BigDecimal#sign -Infinity	d:-Infinity	sign	-3
BigDecimal#split -Infinity	d:-Infinity	split	[-1, "Infinity", 10, 0]
BigDecimal#inspect -Infinity	d:-Infinity	inspect	"-Infinity"
BigDecimal#nan? -Infinity	d:-Infinity	nan?	false
BigDecimal#infinite? -Infinity	d:-Infinity	infinite?	-1
BigDecimal#finite? -Infinity	d:-Infinity	finite?	false
BigDecimal#zero? -Infinity	d:-Infinity	zero?	false
BigDecimal#nonzero? -Infinity	d:-Infinity	nonzero?	"-Infinity"
BigDecimal#_dump -Infinity	d:-Infinity	_dump	"9:-Infinity"
BigDecimal._load of _dump -Infinity	$B	_load	s:9:-Infinity	"-Infinity"
BigDecimal#precision_scale props 5	d:5	@props	[1, 0, [1, 0], 1, 1, 2, [1, "5", 10, 1]]
BigDecimal#precision 5	d:5	precision	1
BigDecimal#scale 5	d:5	scale	0
BigDecimal#precision_scale 5	d:5	precision_scale	[1, 0]
BigDecimal#n_significant_digits 5	d:5	n_significant_digits	1
BigDecimal#exponent 5	d:5	exponent	1
BigDecimal#sign 5	d:5	sign	2
BigDecimal#split 5	d:5	split	[1, "5", 10, 1]
BigDecimal#inspect 5	d:5	inspect	"0.5e1"
BigDecimal#nan? 5	d:5	nan?	false
BigDecimal#infinite? 5	d:5	infinite?	nil
BigDecimal#finite? 5	d:5	finite?	true
BigDecimal#zero? 5	d:5	zero?	false
BigDecimal#nonzero? 5	d:5	nonzero?	"0.5e1"
BigDecimal#_dump 5	d:5	_dump	"9:0.5e1"
BigDecimal._load of _dump 5	$B	_load	s:9:0.5e1	"0.5e1"
BigDecimal#precision_scale props 50	d:50	@props	[2, 0, [2, 0], 1, 2, 2, [1, "5", 10, 2]]
BigDecimal#precision 50	d:50	precision	2
BigDecimal#scale 50	d:50	scale	0
BigDecimal#precision_scale 50	d:50	precision_scale	[2, 0]
BigDecimal#n_significant_digits 50	d:50	n_significant_digits	1
BigDecimal#exponent 50	d:50	exponent	2
BigDecimal#sign 50	d:50	sign	2
BigDecimal#split 50	d:50	split	[1, "5", 10, 2]
BigDecimal#inspect 50	d:50	inspect	"0.5e2"
BigDecimal#nan? 50	d:50	nan?	false
BigDecimal#infinite? 50	d:50	infinite?	nil
BigDecimal#finite? 50	d:50	finite?	true
BigDecimal#zero? 50	d:50	zero?	false
BigDecimal#nonzero? 50	d:50	nonzero?	"0.5e2"
BigDecimal#_dump 50	d:50	_dump	"9:0.5e2"
BigDecimal._load of _dump 50	$B	_load	s:9:0.5e2	"0.5e2"
BigDecimal#precision_scale props 0.1234567891234567891	d:0.1234567891234567891	@props	[19, 19, [19, 19], 19, 0, 2, [1, "1234567891234567891", 10, 0]]
BigDecimal#precision 0.1234567891234567891	d:0.1234567891234567891	precision	19
BigDecimal#scale 0.1234567891234567891	d:0.1234567891234567891	scale	19
BigDecimal#precision_scale 0.1234567891234567891	d:0.1234567891234567891	precision_scale	[19, 19]
BigDecimal#n_significant_digits 0.1234567891234567891	d:0.1234567891234567891	n_significant_digits	19
BigDecimal#exponent 0.1234567891234567891	d:0.1234567891234567891	exponent	0
BigDecimal#sign 0.1234567891234567891	d:0.1234567891234567891	sign	2
BigDecimal#split 0.1234567891234567891	d:0.1234567891234567891	split	[1, "1234567891234567891", 10, 0]
BigDecimal#inspect 0.1234567891234567891	d:0.1234567891234567891	inspect	"0.1234567891234567891e0"
BigDecimal#nan? 0.1234567891234567891	d:0.1234567891234567891	nan?	false
BigDecimal#infinite? 0.1234567891234567891	d:0.1234567891234567891	infinite?	nil
BigDecimal#finite? 0.1234567891234567891	d:0.1234567891234567891	finite?	true
BigDecimal#zero? 0.1234567891234567891	d:0.1234567891234567891	zero?	false
BigDecimal#nonzero? 0.1234567891234567891	d:0.1234567891234567891	nonzero?	"0.1234567891234567891e0"
BigDecimal#_dump 0.1234567891234567891	d:0.1234567891234567891	_dump	"27:0.1234567891234567891e0"
BigDecimal._load of _dump 0.1234567891234567891	$B	_load	s:27:0.1234567891234567891e0	"0.1234567891234567891e0"
BigDecimal#precision_scale props 1e9	d:1e9	@props	[10, 0, [10, 0], 1, 10, 2, [1, "1", 10, 10]]
BigDecimal#precision 1e9	d:1e9	precision	10
BigDecimal#scale 1e9	d:1e9	scale	0
BigDecimal#precision_scale 1e9	d:1e9	precision_scale	[10, 0]
BigDecimal#n_significant_digits 1e9	d:1e9	n_significant_digits	1
BigDecimal#exponent 1e9	d:1e9	exponent	10
BigDecimal#sign 1e9	d:1e9	sign	2
BigDecimal#split 1e9	d:1e9	split	[1, "1", 10, 10]
BigDecimal#inspect 1e9	d:1e9	inspect	"0.1e10"
BigDecimal#nan? 1e9	d:1e9	nan?	false
BigDecimal#infinite? 1e9	d:1e9	infinite?	nil
BigDecimal#finite? 1e9	d:1e9	finite?	true
BigDecimal#zero? 1e9	d:1e9	zero?	false
BigDecimal#nonzero? 1e9	d:1e9	nonzero?	"0.1e10"
BigDecimal#_dump 1e9	d:1e9	_dump	"9:0.1e10"
BigDecimal._load of _dump 1e9	$B	_load	s:9:0.1e10	"0.1e10"
BigDecimal#precision_scale props 1e8	d:1e8	@props	[9, 0, [9, 0], 1, 9, 2, [1, "1", 10, 9]]
BigDecimal#precision 1e8	d:1e8	precision	9
BigDecimal#scale 1e8	d:1e8	scale	0
BigDecimal#precision_scale 1e8	d:1e8	precision_scale	[9, 0]
BigDecimal#n_significant_digits 1e8	d:1e8	n_significant_digits	1
BigDecimal#exponent 1e8	d:1e8	exponent	9
BigDecimal#sign 1e8	d:1e8	sign	2
BigDecimal#split 1e8	d:1e8	split	[1, "1", 10, 9]
BigDecimal#inspect 1e8	d:1e8	inspect	"0.1e9"
BigDecimal#nan? 1e8	d:1e8	nan?	false
BigDecimal#infinite? 1e8	d:1e8	infinite?	nil
BigDecimal#finite? 1e8	d:1e8	finite?	true
BigDecimal#zero? 1e8	d:1e8	zero?	false
BigDecimal#nonzero? 1e8	d:1e8	nonzero?	"0.1e9"
BigDecimal#_dump 1e8	d:1e8	_dump	"9:0.1e9"
BigDecimal._load of _dump 1e8	$B	_load	s:9:0.1e9	"0.1e9"
BigDecimal#precision_scale props 1e-9	d:1e-9	@props	[9, 9, [9, 9], 1, -8, 2, [1, "1", 10, -8]]
BigDecimal#precision 1e-9	d:1e-9	precision	9
BigDecimal#scale 1e-9	d:1e-9	scale	9
BigDecimal#precision_scale 1e-9	d:1e-9	precision_scale	[9, 9]
BigDecimal#n_significant_digits 1e-9	d:1e-9	n_significant_digits	1
BigDecimal#exponent 1e-9	d:1e-9	exponent	-8
BigDecimal#sign 1e-9	d:1e-9	sign	2
BigDecimal#split 1e-9	d:1e-9	split	[1, "1", 10, -8]
BigDecimal#inspect 1e-9	d:1e-9	inspect	"0.1e-8"
BigDecimal#nan? 1e-9	d:1e-9	nan?	false
BigDecimal#infinite? 1e-9	d:1e-9	infinite?	nil
BigDecimal#finite? 1e-9	d:1e-9	finite?	true
BigDecimal#zero? 1e-9	d:1e-9	zero?	false
BigDecimal#nonzero? 1e-9	d:1e-9	nonzero?	"0.1e-8"
BigDecimal#_dump 1e-9	d:1e-9	_dump	"9:0.1e-8"
BigDecimal._load of _dump 1e-9	$B	_load	s:9:0.1e-8	"0.1e-8"
BigDecimal#precision_scale props 1e-8	d:1e-8	@props	[8, 8, [8, 8], 1, -7, 2, [1, "1", 10, -7]]
BigDecimal#precision 1e-8	d:1e-8	precision	8
BigDecimal#scale 1e-8	d:1e-8	scale	8
BigDecimal#precision_scale 1e-8	d:1e-8	precision_scale	[8, 8]
BigDecimal#n_significant_digits 1e-8	d:1e-8	n_significant_digits	1
BigDecimal#exponent 1e-8	d:1e-8	exponent	-7
BigDecimal#sign 1e-8	d:1e-8	sign	2
BigDecimal#split 1e-8	d:1e-8	split	[1, "1", 10, -7]
BigDecimal#inspect 1e-8	d:1e-8	inspect	"0.1e-7"
BigDecimal#nan? 1e-8	d:1e-8	nan?	false
BigDecimal#infinite? 1e-8	d:1e-8	infinite?	nil
BigDecimal#finite? 1e-8	d:1e-8	finite?	true
BigDecimal#zero? 1e-8	d:1e-8	zero?	false
BigDecimal#nonzero? 1e-8	d:1e-8	nonzero?	"0.1e-7"
BigDecimal#_dump 1e-8	d:1e-8	_dump	"9:0.1e-7"
BigDecimal._load of _dump 1e-8	$B	_load	s:9:0.1e-7	"0.1e-7"
BigDecimal#_dump with argument	d:123.45	_dump	i:3	"18:0.12345e3"
BigDecimal._load plain	$B	_load	s:18:0.12345e3	"0.12345e3"
BigDecimal._load infinity	$B	_load	s:9:Infinity	"Infinity"
BigDecimal._load trailing space	$B	_load	s:9:0.1e1 	"0.1e1"
BigDecimal._load invalid s:abc	$B	_load	s:abc	!TypeError: load failed: invalid character in the marshaled string
BigDecimal._load invalid s:12	$B	_load	s:12	!ArgumentError: invalid value for BigDecimal(): ""
BigDecimal._load invalid s:	$B	_load	s:	!ArgumentError: invalid value for BigDecimal(): ""
BigDecimal._load invalid N	$B	_load	N	!TypeError: no implicit conversion of nil into String
BigDecimal._load invalid i:1	$B	_load	i:1	!TypeError: no implicit conversion of Integer into String
BigDecimal._load invalid s:9:abc	$B	_load	s:9:abc	!ArgumentError: invalid value for BigDecimal(): "abc"
BigDecimal.double_fig	$B	double_fig	16
BigDecimal#to_s default 0	d:0	to_s	"0.0"
BigDecimal#to_s "" 0	d:0	to_s	s:	"0.0"
BigDecimal#to_s "F" 0	d:0	to_s	s:F	"0.0"
BigDecimal#to_s "E" 0	d:0	to_s	s:E	"0.0"
BigDecimal#to_s "f" 0	d:0	to_s	s:f	"0.0"
BigDecimal#to_s "e" 0	d:0	to_s	s:e	"0.0"
BigDecimal#to_s "+F" 0	d:0	to_s	s:+F	"+0.0"
BigDecimal#to_s "+E" 0	d:0	to_s	s:+E	"+0.0"
BigDecimal#to_s " F" 0	d:0	to_s	s: F	" 0.0"
BigDecimal#to_s " E" 0	d:0	to_s	s: E	" 0.0"
BigDecimal#to_s "+" 0	d:0	to_s	s:+	"+0.0"
BigDecimal#to_s " " 0	d:0	to_s	s: 	" 0.0"
BigDecimal#to_s "3F" 0	d:0	to_s	s:3F	"0.0"
BigDecimal#to_s "5E" 0	d:0	to_s	s:5E	"0.0"
BigDecimal#to_s "3" 0	d:0	to_s	s:3	"0.0"
BigDecimal#to_s "1F" 0	d:0	to_s	s:1F	"0.0"
BigDecimal#to_s "1E" 0	d:0	to_s	s:1E	"0.0"
BigDecimal#to_s "+3F" 0	d:0	to_s	s:+3F	"+0.0"
BigDecimal#to_s " 4E" 0	d:0	to_s	s: 4E	" 0.0"
BigDecimal#to_s "+5" 0	d:0	to_s	s:+5	"+0.0"
BigDecimal#to_s " 5" 0	d:0	to_s	s: 5	" 0.0"
BigDecimal#to_s "0F" 0	d:0	to_s	s:0F	"0.0"
BigDecimal#to_s "10F" 0	d:0	to_s	s:10F	"0.0"
BigDecimal#to_s "2E" 0	d:0	to_s	s:2E	"0.0"
BigDecimal#to_s "9F" 0	d:0	to_s	s:9F	"0.0"
BigDecimal#to_s " 2F" 0	d:0	to_s	s: 2F	" 0.0"
BigDecimal#to_s "+2F" 0	d:0	to_s	s:+2F	"+0.0"
BigDecimal#to_s "F3" 0	d:0	to_s	s:F3	"0.0"
BigDecimal#to_s "3 F" 0	d:0	to_s	s:3 F	"0.0"
BigDecimal#to_s "3x" 0	d:0	to_s	s:3x	"0.0"
BigDecimal#to_s "x" 0	d:0	to_s	s:x	"0.0"
BigDecimal#to_s integer 1 0	d:0	to_s	i:1	"0.0"
BigDecimal#to_s integer 2 0	d:0	to_s	i:2	"0.0"
BigDecimal#to_s integer 3 0	d:0	to_s	i:3	"0.0"
BigDecimal#to_s integer 5 0	d:0	to_s	i:5	"0.0"
BigDecimal#to_s integer 9 0	d:0	to_s	i:9	"0.0"
BigDecimal#to_s integer 20 0	d:0	to_s	i:20	"0.0"
BigDecimal#to_s default -0	d:-0	to_s	"-0.0"
BigDecimal#to_s "" -0	d:-0	to_s	s:	"-0.0"
BigDecimal#to_s "F" -0	d:-0	to_s	s:F	"-0.0"
BigDecimal#to_s "E" -0	d:-0	to_s	s:E	"-0.0"
BigDecimal#to_s "f" -0	d:-0	to_s	s:f	"-0.0"
BigDecimal#to_s "e" -0	d:-0	to_s	s:e	"-0.0"
BigDecimal#to_s "+F" -0	d:-0	to_s	s:+F	"-0.0"
BigDecimal#to_s "+E" -0	d:-0	to_s	s:+E	"-0.0"
BigDecimal#to_s " F" -0	d:-0	to_s	s: F	"-0.0"
BigDecimal#to_s " E" -0	d:-0	to_s	s: E	"-0.0"
BigDecimal#to_s "+" -0	d:-0	to_s	s:+	"-0.0"
BigDecimal#to_s " " -0	d:-0	to_s	s: 	"-0.0"
BigDecimal#to_s "3F" -0	d:-0	to_s	s:3F	"-0.0"
BigDecimal#to_s "5E" -0	d:-0	to_s	s:5E	"-0.0"
BigDecimal#to_s "3" -0	d:-0	to_s	s:3	"-0.0"
BigDecimal#to_s "1F" -0	d:-0	to_s	s:1F	"-0.0"
BigDecimal#to_s "1E" -0	d:-0	to_s	s:1E	"-0.0"
BigDecimal#to_s "+3F" -0	d:-0	to_s	s:+3F	"-0.0"
BigDecimal#to_s " 4E" -0	d:-0	to_s	s: 4E	"-0.0"
BigDecimal#to_s "+5" -0	d:-0	to_s	s:+5	"-0.0"
BigDecimal#to_s " 5" -0	d:-0	to_s	s: 5	"-0.0"
BigDecimal#to_s "0F" -0	d:-0	to_s	s:0F	"-0.0"
BigDecimal#to_s "10F" -0	d:-0	to_s	s:10F	"-0.0"
BigDecimal#to_s "2E" -0	d:-0	to_s	s:2E	"-0.0"
BigDecimal#to_s "9F" -0	d:-0	to_s	s:9F	"-0.0"
BigDecimal#to_s " 2F" -0	d:-0	to_s	s: 2F	"-0.0"
BigDecimal#to_s "+2F" -0	d:-0	to_s	s:+2F	"-0.0"
BigDecimal#to_s "F3" -0	d:-0	to_s	s:F3	"-0.0"
BigDecimal#to_s "3 F" -0	d:-0	to_s	s:3 F	"-0.0"
BigDecimal#to_s "3x" -0	d:-0	to_s	s:3x	"-0.0"
BigDecimal#to_s "x" -0	d:-0	to_s	s:x	"-0.0"
BigDecimal#to_s integer 1 -0	d:-0	to_s	i:1	"-0.0"
BigDecimal#to_s integer 2 -0	d:-0	to_s	i:2	"-0.0"
BigDecimal#to_s integer 3 -0	d:-0	to_s	i:3	"-0.0"
BigDecimal#to_s integer 5 -0	d:-0	to_s	i:5	"-0.0"
BigDecimal#to_s integer 9 -0	d:-0	to_s	i:9	"-0.0"
BigDecimal#to_s integer 20 -0	d:-0	to_s	i:20	"-0.0"
BigDecimal#to_s default 1	d:1	to_s	"0.1e1"
BigDecimal#to_s "" 1	d:1	to_s	s:	"0.1e1"
BigDecimal#to_s "F" 1	d:1	to_s	s:F	"1.0"
BigDecimal#to_s "E" 1	d:1	to_s	s:E	"0.1e1"
BigDecimal#to_s "f" 1	d:1	to_s	s:f	"1.0"
BigDecimal#to_s "e" 1	d:1	to_s	s:e	"0.1e1"
BigDecimal#to_s "+F" 1	d:1	to_s	s:+F	"+1.0"
BigDecimal#to_s "+E" 1	d:1	to_s	s:+E	"+0.1e1"
BigDecimal#to_s " F" 1	d:1	to_s	s: F	" 1.0"
BigDecimal#to_s " E" 1	d:1	to_s	s: E	" 0.1e1"
BigDecimal#to_s "+" 1	d:1	to_s	s:+	"+0.1e1"
BigDecimal#to_s " " 1	d:1	to_s	s: 	" 0.1e1"
BigDecimal#to_s "3F" 1	d:1	to_s	s:3F	"1.0"
BigDecimal#to_s "5E" 1	d:1	to_s	s:5E	"0.1e1"
BigDecimal#to_s "3" 1	d:1	to_s	s:3	"0.1e1"
BigDecimal#to_s "1F" 1	d:1	to_s	s:1F	"1.0"
BigDecimal#to_s "1E" 1	d:1	to_s	s:1E	"0.1e1"
BigDecimal#to_s "+3F" 1	d:1	to_s	s:+3F	"+1.0"
BigDecimal#to_s " 4E" 1	d:1	to_s	s: 4E	" 0.1e1"
BigDecimal#to_s "+5" 1	d:1	to_s	s:+5	"+0.1e1"
BigDecimal#to_s " 5" 1	d:1	to_s	s: 5	" 0.1e1"
BigDecimal#to_s "0F" 1	d:1	to_s	s:0F	"1.0"
BigDecimal#to_s "10F" 1	d:1	to_s	s:10F	"1.0"
BigDecimal#to_s "2E" 1	d:1	to_s	s:2E	"0.1e1"
BigDecimal#to_s "9F" 1	d:1	to_s	s:9F	"1.0"
BigDecimal#to_s " 2F" 1	d:1	to_s	s: 2F	" 1.0"
BigDecimal#to_s "+2F" 1	d:1	to_s	s:+2F	"+1.0"
BigDecimal#to_s "F3" 1	d:1	to_s	s:F3	"1.0"
BigDecimal#to_s "3 F" 1	d:1	to_s	s:3 F	"1.0"
BigDecimal#to_s "3x" 1	d:1	to_s	s:3x	"0.1e1"
BigDecimal#to_s "x" 1	d:1	to_s	s:x	"0.1e1"
BigDecimal#to_s integer 1 1	d:1	to_s	i:1	"0.1e1"
BigDecimal#to_s integer 2 1	d:1	to_s	i:2	"0.1e1"
BigDecimal#to_s integer 3 1	d:1	to_s	i:3	"0.1e1"
BigDecimal#to_s integer 5 1	d:1	to_s	i:5	"0.1e1"
BigDecimal#to_s integer 9 1	d:1	to_s	i:9	"0.1e1"
BigDecimal#to_s integer 20 1	d:1	to_s	i:20	"0.1e1"
BigDecimal#to_s default -1	d:-1	to_s	"-0.1e1"
BigDecimal#to_s "" -1	d:-1	to_s	s:	"-0.1e1"
BigDecimal#to_s "F" -1	d:-1	to_s	s:F	"-1.0"
BigDecimal#to_s "E" -1	d:-1	to_s	s:E	"-0.1e1"
BigDecimal#to_s "f" -1	d:-1	to_s	s:f	"-1.0"
BigDecimal#to_s "e" -1	d:-1	to_s	s:e	"-0.1e1"
BigDecimal#to_s "+F" -1	d:-1	to_s	s:+F	"-1.0"
BigDecimal#to_s "+E" -1	d:-1	to_s	s:+E	"-0.1e1"
BigDecimal#to_s " F" -1	d:-1	to_s	s: F	"-1.0"
BigDecimal#to_s " E" -1	d:-1	to_s	s: E	"-0.1e1"
BigDecimal#to_s "+" -1	d:-1	to_s	s:+	"-0.1e1"
BigDecimal#to_s " " -1	d:-1	to_s	s: 	"-0.1e1"
BigDecimal#to_s "3F" -1	d:-1	to_s	s:3F	"-1.0"
BigDecimal#to_s "5E" -1	d:-1	to_s	s:5E	"-0.1e1"
BigDecimal#to_s "3" -1	d:-1	to_s	s:3	"-0.1e1"
BigDecimal#to_s "1F" -1	d:-1	to_s	s:1F	"-1.0"
BigDecimal#to_s "1E" -1	d:-1	to_s	s:1E	"-0.1e1"
BigDecimal#to_s "+3F" -1	d:-1	to_s	s:+3F	"-1.0"
BigDecimal#to_s " 4E" -1	d:-1	to_s	s: 4E	"-0.1e1"
BigDecimal#to_s "+5" -1	d:-1	to_s	s:+5	"-0.1e1"
BigDecimal#to_s " 5" -1	d:-1	to_s	s: 5	"-0.1e1"
BigDecimal#to_s "0F" -1	d:-1	to_s	s:0F	"-1.0"
BigDecimal#to_s "10F" -1	d:-1	to_s	s:10F	"-1.0"
BigDecimal#to_s "2E" -1	d:-1	to_s	s:2E	"-0.1e1"
BigDecimal#to_s "9F" -1	d:-1	to_s	s:9F	"-1.0"
BigDecimal#to_s " 2F" -1	d:-1	to_s	s: 2F	"-1.0"
BigDecimal#to_s "+2F" -1	d:-1	to_s	s:+2F	"-1.0"
BigDecimal#to_s "F3" -1	d:-1	to_s	s:F3	"-1.0"
BigDecimal#to_s "3 F" -1	d:-1	to_s	s:3 F	"-1.0"
BigDecimal#to_s "3x" -1	d:-1	to_s	s:3x	"-0.1e1"
BigDecimal#to_s "x" -1	d:-1	to_s	s:x	"-0.1e1"
BigDecimal#to_s integer 1 -1	d:-1	to_s	i:1	"-0.1e1"
BigDecimal#to_s integer 2 -1	d:-1	to_s	i:2	"-0.1e1"
BigDecimal#to_s integer 3 -1	d:-1	to_s	i:3	"-0.1e1"
BigDecimal#to_s integer 5 -1	d:-1	to_s	i:5	"-0.1e1"
BigDecimal#to_s integer 9 -1	d:-1	to_s	i:9	"-0.1e1"
BigDecimal#to_s integer 20 -1	d:-1	to_s	i:20	"-0.1e1"
BigDecimal#to_s default 0.5	d:0.5	to_s	"0.5e0"
BigDecimal#to_s "" 0.5	d:0.5	to_s	s:	"0.5e0"
BigDecimal#to_s "F" 0.5	d:0.5	to_s	s:F	"0.5"
BigDecimal#to_s "E" 0.5	d:0.5	to_s	s:E	"0.5e0"
BigDecimal#to_s "f" 0.5	d:0.5	to_s	s:f	"0.5"
BigDecimal#to_s "e" 0.5	d:0.5	to_s	s:e	"0.5e0"
BigDecimal#to_s "+F" 0.5	d:0.5	to_s	s:+F	"+0.5"
BigDecimal#to_s "+E" 0.5	d:0.5	to_s	s:+E	"+0.5e0"
BigDecimal#to_s " F" 0.5	d:0.5	to_s	s: F	" 0.5"
BigDecimal#to_s " E" 0.5	d:0.5	to_s	s: E	" 0.5e0"
BigDecimal#to_s "+" 0.5	d:0.5	to_s	s:+	"+0.5e0"
BigDecimal#to_s " " 0.5	d:0.5	to_s	s: 	" 0.5e0"
BigDecimal#to_s "3F" 0.5	d:0.5	to_s	s:3F	"0.5"
BigDecimal#to_s "5E" 0.5	d:0.5	to_s	s:5E	"0.5e0"
BigDecimal#to_s "3" 0.5	d:0.5	to_s	s:3	"0.5e0"
BigDecimal#to_s "1F" 0.5	d:0.5	to_s	s:1F	"0.5"
BigDecimal#to_s "1E" 0.5	d:0.5	to_s	s:1E	"0.5e0"
BigDecimal#to_s "+3F" 0.5	d:0.5	to_s	s:+3F	"+0.5"
BigDecimal#to_s " 4E" 0.5	d:0.5	to_s	s: 4E	" 0.5e0"
BigDecimal#to_s "+5" 0.5	d:0.5	to_s	s:+5	"+0.5e0"
BigDecimal#to_s " 5" 0.5	d:0.5	to_s	s: 5	" 0.5e0"
BigDecimal#to_s "0F" 0.5	d:0.5	to_s	s:0F	"0.5"
BigDecimal#to_s "10F" 0.5	d:0.5	to_s	s:10F	"0.5"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#to_s "2E" 0.5	d:0.5	to_s	s:2E	"0.5e0"
BigDecimal#to_s "9F" 0.5	d:0.5	to_s	s:9F	"0.5"
BigDecimal#to_s " 2F" 0.5	d:0.5	to_s	s: 2F	" 0.5"
BigDecimal#to_s "+2F" 0.5	d:0.5	to_s	s:+2F	"+0.5"
BigDecimal#to_s "F3" 0.5	d:0.5	to_s	s:F3	"0.5"
BigDecimal#to_s "3 F" 0.5	d:0.5	to_s	s:3 F	"0.5"
BigDecimal#to_s "3x" 0.5	d:0.5	to_s	s:3x	"0.5e0"
BigDecimal#to_s "x" 0.5	d:0.5	to_s	s:x	"0.5e0"
BigDecimal#to_s integer 1 0.5	d:0.5	to_s	i:1	"0.5e0"
BigDecimal#to_s integer 2 0.5	d:0.5	to_s	i:2	"0.5e0"
BigDecimal#to_s integer 3 0.5	d:0.5	to_s	i:3	"0.5e0"
BigDecimal#to_s integer 5 0.5	d:0.5	to_s	i:5	"0.5e0"
BigDecimal#to_s integer 9 0.5	d:0.5	to_s	i:9	"0.5e0"
BigDecimal#to_s integer 20 0.5	d:0.5	to_s	i:20	"0.5e0"
BigDecimal#to_s default -0.5	d:-0.5	to_s	"-0.5e0"
BigDecimal#to_s "" -0.5	d:-0.5	to_s	s:	"-0.5e0"
BigDecimal#to_s "F" -0.5	d:-0.5	to_s	s:F	"-0.5"
BigDecimal#to_s "E" -0.5	d:-0.5	to_s	s:E	"-0.5e0"
BigDecimal#to_s "f" -0.5	d:-0.5	to_s	s:f	"-0.5"
BigDecimal#to_s "e" -0.5	d:-0.5	to_s	s:e	"-0.5e0"
BigDecimal#to_s "+F" -0.5	d:-0.5	to_s	s:+F	"-0.5"
BigDecimal#to_s "+E" -0.5	d:-0.5	to_s	s:+E	"-0.5e0"
BigDecimal#to_s " F" -0.5	d:-0.5	to_s	s: F	"-0.5"
BigDecimal#to_s " E" -0.5	d:-0.5	to_s	s: E	"-0.5e0"
BigDecimal#to_s "+" -0.5	d:-0.5	to_s	s:+	"-0.5e0"
BigDecimal#to_s " " -0.5	d:-0.5	to_s	s: 	"-0.5e0"
BigDecimal#to_s "3F" -0.5	d:-0.5	to_s	s:3F	"-0.5"
BigDecimal#to_s "5E" -0.5	d:-0.5	to_s	s:5E	"-0.5e0"
BigDecimal#to_s "3" -0.5	d:-0.5	to_s	s:3	"-0.5e0"
BigDecimal#to_s "1F" -0.5	d:-0.5	to_s	s:1F	"-0.5"
BigDecimal#to_s "1E" -0.5	d:-0.5	to_s	s:1E	"-0.5e0"
BigDecimal#to_s "+3F" -0.5	d:-0.5	to_s	s:+3F	"-0.5"
BigDecimal#to_s " 4E" -0.5	d:-0.5	to_s	s: 4E	"-0.5e0"
BigDecimal#to_s "+5" -0.5	d:-0.5	to_s	s:+5	"-0.5e0"
BigDecimal#to_s " 5" -0.5	d:-0.5	to_s	s: 5	"-0.5e0"
BigDecimal#to_s "0F" -0.5	d:-0.5	to_s	s:0F	"-0.5"
BigDecimal#to_s "10F" -0.5	d:-0.5	to_s	s:10F	"-0.5"
BigDecimal#to_s "2E" -0.5	d:-0.5	to_s	s:2E	"-0.5e0"
BigDecimal#to_s "9F" -0.5	d:-0.5	to_s	s:9F	"-0.5"
BigDecimal#to_s " 2F" -0.5	d:-0.5	to_s	s: 2F	"-0.5"
BigDecimal#to_s "+2F" -0.5	d:-0.5	to_s	s:+2F	"-0.5"
BigDecimal#to_s "F3" -0.5	d:-0.5	to_s	s:F3	"-0.5"
BigDecimal#to_s "3 F" -0.5	d:-0.5	to_s	s:3 F	"-0.5"
BigDecimal#to_s "3x" -0.5	d:-0.5	to_s	s:3x	"-0.5e0"
BigDecimal#to_s "x" -0.5	d:-0.5	to_s	s:x	"-0.5e0"
BigDecimal#to_s integer 1 -0.5	d:-0.5	to_s	i:1	"-0.5e0"
BigDecimal#to_s integer 2 -0.5	d:-0.5	to_s	i:2	"-0.5e0"
BigDecimal#to_s integer 3 -0.5	d:-0.5	to_s	i:3	"-0.5e0"
BigDecimal#to_s integer 5 -0.5	d:-0.5	to_s	i:5	"-0.5e0"
BigDecimal#to_s integer 9 -0.5	d:-0.5	to_s	i:9	"-0.5e0"
BigDecimal#to_s integer 20 -0.5	d:-0.5	to_s	i:20	"-0.5e0"
BigDecimal#to_s default 1234.5678	d:1234.5678	to_s	"0.12345678e4"
BigDecimal#to_s "" 1234.5678	d:1234.5678	to_s	s:	"0.12345678e4"
BigDecimal#to_s "F" 1234.5678	d:1234.5678	to_s	s:F	"1234.5678"
BigDecimal#to_s "E" 1234.5678	d:1234.5678	to_s	s:E	"0.12345678e4"
BigDecimal#to_s "f" 1234.5678	d:1234.5678	to_s	s:f	"1234.5678"
BigDecimal#to_s "e" 1234.5678	d:1234.5678	to_s	s:e	"0.12345678e4"
BigDecimal#to_s "+F" 1234.5678	d:1234.5678	to_s	s:+F	"+1234.5678"
BigDecimal#to_s "+E" 1234.5678	d:1234.5678	to_s	s:+E	"+0.12345678e4"
BigDecimal#to_s " F" 1234.5678	d:1234.5678	to_s	s: F	" 1234.5678"
BigDecimal#to_s " E" 1234.5678	d:1234.5678	to_s	s: E	" 0.12345678e4"
BigDecimal#to_s "+" 1234.5678	d:1234.5678	to_s	s:+	"+0.12345678e4"
BigDecimal#to_s " " 1234.5678	d:1234.5678	to_s	s: 	" 0.12345678e4"
BigDecimal#to_s "3F" 1234.5678	d:1234.5678	to_s	s:3F	"1 234.567 8"
BigDecimal#to_s "5E" 1234.5678	d:1234.5678	to_s	s:5E	"0.12345 678e4"
BigDecimal#to_s "3" 1234.5678	d:1234.5678	to_s	s:3	"0.123 456 78e4"
BigDecimal#to_s "1F" 1234.5678	d:1234.5678	to_s	s:1F	"1 2 3 4.5 6 7 8"
BigDecimal#to_s "1E" 1234.5678	d:1234.5678	to_s	s:1E	"0.1 2 3 4 5 6 7 8e4"
BigDecimal#to_s "+3F" 1234.5678	d:1234.5678	to_s	s:+3F	"+1 234.567 8"
BigDecimal#to_s " 4E" 1234.5678	d:1234.5678	to_s	s: 4E	" 0.1234 5678e4"
BigDecimal#to_s "+5" 1234.5678	d:1234.5678	to_s	s:+5	"+0.12345 678e4"
BigDecimal#to_s " 5" 1234.5678	d:1234.5678	to_s	s: 5	" 0.12345 678e4"
BigDecimal#to_s "0F" 1234.5678	d:1234.5678	to_s	s:0F	"1234.5678"
BigDecimal#to_s "10F" 1234.5678	d:1234.5678	to_s	s:10F	"1234.5678"
BigDecimal#to_s "2E" 1234.5678	d:1234.5678	to_s	s:2E	"0.12 34 56 78e4"
BigDecimal#to_s "9F" 1234.5678	d:1234.5678	to_s	s:9F	"1234.5678"
BigDecimal#to_s " 2F" 1234.5678	d:1234.5678	to_s	s: 2F	" 12 34.56 78"
BigDecimal#to_s "+2F" 1234.5678	d:1234.5678	to_s	s:+2F	"+12 34.56 78"
BigDecimal#to_s "F3" 1234.5678	d:1234.5678	to_s	s:F3	"1234.5678"
BigDecimal#to_s "3 F" 1234.5678	d:1234.5678	to_s	s:3 F	"1 234.567 8"
BigDecimal#to_s "3x" 1234.5678	d:1234.5678	to_s	s:3x	"0.123 456 78e4"
BigDecimal#to_s "x" 1234.5678	d:1234.5678	to_s	s:x	"0.12345678e4"
BigDecimal#to_s integer 1 1234.5678	d:1234.5678	to_s	i:1	"0.1 2 3 4 5 6 7 8e4"
BigDecimal#to_s integer 2 1234.5678	d:1234.5678	to_s	i:2	"0.12 34 56 78e4"
BigDecimal#to_s integer 3 1234.5678	d:1234.5678	to_s	i:3	"0.123 456 78e4"
BigDecimal#to_s integer 5 1234.5678	d:1234.5678	to_s	i:5	"0.12345 678e4"
BigDecimal#to_s integer 9 1234.5678	d:1234.5678	to_s	i:9	"0.12345678e4"
BigDecimal#to_s integer 20 1234.5678	d:1234.5678	to_s	i:20	"0.12345678e4"
BigDecimal#to_s default -1234.5678	d:-1234.5678	to_s	"-0.12345678e4"
BigDecimal#to_s "" -1234.5678	d:-1234.5678	to_s	s:	"-0.12345678e4"
BigDecimal#to_s "F" -1234.5678	d:-1234.5678	to_s	s:F	"-1234.5678"
BigDecimal#to_s "E" -1234.5678	d:-1234.5678	to_s	s:E	"-0.12345678e4"
BigDecimal#to_s "f" -1234.5678	d:-1234.5678	to_s	s:f	"-1234.5678"
BigDecimal#to_s "e" -1234.5678	d:-1234.5678	to_s	s:e	"-0.12345678e4"
BigDecimal#to_s "+F" -1234.5678	d:-1234.5678	to_s	s:+F	"-1234.5678"
BigDecimal#to_s "+E" -1234.5678	d:-1234.5678	to_s	s:+E	"-0.12345678e4"
BigDecimal#to_s " F" -1234.5678	d:-1234.5678	to_s	s: F	"-1234.5678"
BigDecimal#to_s " E" -1234.5678	d:-1234.5678	to_s	s: E	"-0.12345678e4"
BigDecimal#to_s "+" -1234.5678	d:-1234.5678	to_s	s:+	"-0.12345678e4"
BigDecimal#to_s " " -1234.5678	d:-1234.5678	to_s	s: 	"-0.12345678e4"
BigDecimal#to_s "3F" -1234.5678	d:-1234.5678	to_s	s:3F	"-1 234.567 8"
BigDecimal#to_s "5E" -1234.5678	d:-1234.5678	to_s	s:5E	"-0.12345 678e4"
BigDecimal#to_s "3" -1234.5678	d:-1234.5678	to_s	s:3	"-0.123 456 78e4"
BigDecimal#to_s "1F" -1234.5678	d:-1234.5678	to_s	s:1F	"-1 2 3 4.5 6 7 8"
BigDecimal#to_s "1E" -1234.5678	d:-1234.5678	to_s	s:1E	"-0.1 2 3 4 5 6 7 8e4"
BigDecimal#to_s "+3F" -1234.5678	d:-1234.5678	to_s	s:+3F	"-1 234.567 8"
BigDecimal#to_s " 4E" -1234.5678	d:-1234.5678	to_s	s: 4E	"-0.1234 5678e4"
BigDecimal#to_s "+5" -1234.5678	d:-1234.5678	to_s	s:+5	"-0.12345 678e4"
BigDecimal#to_s " 5" -1234.5678	d:-1234.5678	to_s	s: 5	"-0.12345 678e4"
BigDecimal#to_s "0F" -1234.5678	d:-1234.5678	to_s	s:0F	"-1234.5678"
BigDecimal#to_s "10F" -1234.5678	d:-1234.5678	to_s	s:10F	"-1234.5678"
BigDecimal#to_s "2E" -1234.5678	d:-1234.5678	to_s	s:2E	"-0.12 34 56 78e4"
BigDecimal#to_s "9F" -1234.5678	d:-1234.5678	to_s	s:9F	"-1234.5678"
BigDecimal#to_s " 2F" -1234.5678	d:-1234.5678	to_s	s: 2F	"-12 34.56 78"
BigDecimal#to_s "+2F" -1234.5678	d:-1234.5678	to_s	s:+2F	"-12 34.56 78"
BigDecimal#to_s "F3" -1234.5678	d:-1234.5678	to_s	s:F3	"-1234.5678"
BigDecimal#to_s "3 F" -1234.5678	d:-1234.5678	to_s	s:3 F	"-1 234.567 8"
BigDecimal#to_s "3x" -1234.5678	d:-1234.5678	to_s	s:3x	"-0.123 456 78e4"
BigDecimal#to_s "x" -1234.5678	d:-1234.5678	to_s	s:x	"-0.12345678e4"
BigDecimal#to_s integer 1 -1234.5678	d:-1234.5678	to_s	i:1	"-0.1 2 3 4 5 6 7 8e4"
BigDecimal#to_s integer 2 -1234.5678	d:-1234.5678	to_s	i:2	"-0.12 34 56 78e4"
BigDecimal#to_s integer 3 -1234.5678	d:-1234.5678	to_s	i:3	"-0.123 456 78e4"
BigDecimal#to_s integer 5 -1234.5678	d:-1234.5678	to_s	i:5	"-0.12345 678e4"
BigDecimal#to_s integer 9 -1234.5678	d:-1234.5678	to_s	i:9	"-0.12345678e4"
BigDecimal#to_s integer 20 -1234.5678	d:-1234.5678	to_s	i:20	"-0.12345678e4"
BigDecimal#to_s default 0.00001234	d:0.00001234	to_s	"0.1234e-4"
BigDecimal#to_s "" 0.00001234	d:0.00001234	to_s	s:	"0.1234e-4"
BigDecimal#to_s "F" 0.00001234	d:0.00001234	to_s	s:F	"0.00001234"
BigDecimal#to_s "E" 0.00001234	d:0.00001234	to_s	s:E	"0.1234e-4"
BigDecimal#to_s "f" 0.00001234	d:0.00001234	to_s	s:f	"0.00001234"
BigDecimal#to_s "e" 0.00001234	d:0.00001234	to_s	s:e	"0.1234e-4"
BigDecimal#to_s "+F" 0.00001234	d:0.00001234	to_s	s:+F	"+0.00001234"
BigDecimal#to_s "+E" 0.00001234	d:0.00001234	to_s	s:+E	"+0.1234e-4"
BigDecimal#to_s " F" 0.00001234	d:0.00001234	to_s	s: F	" 0.00001234"
BigDecimal#to_s " E" 0.00001234	d:0.00001234	to_s	s: E	" 0.1234e-4"
BigDecimal#to_s "+" 0.00001234	d:0.00001234	to_s	s:+	"+0.1234e-4"
BigDecimal#to_s " " 0.00001234	d:0.00001234	to_s	s: 	" 0.1234e-4"
BigDecimal#to_s "3F" 0.00001234	d:0.00001234	to_s	s:3F	"0.000 012 34"
BigDecimal#to_s "5E" 0.00001234	d:0.00001234	to_s	s:5E	"0.1234e-4"
BigDecimal#to_s "3" 0.00001234	d:0.00001234	to_s	s:3	"0.123 4e-4"
BigDecimal#to_s "1F" 0.00001234	d:0.00001234	to_s	s:1F	"0.0 0 0 0 1 2 3 4"
BigDecimal#to_s "1E" 0.00001234	d:0.00001234	to_s	s:1E	"0.1 2 3 4e-4"
BigDecimal#to_s "+3F" 0.00001234	d:0.00001234	to_s	s:+3F	"+0.000 012 34"
BigDecimal#to_s " 4E" 0.00001234	d:0.00001234	to_s	s: 4E	" 0.1234e-4"
BigDecimal#to_s "+5" 0.00001234	d:0.00001234	to_s	s:+5	"+0.1234e-4"
BigDecimal#to_s " 5" 0.00001234	d:0.00001234	to_s	s: 5	" 0.1234e-4"
BigDecimal#to_s "0F" 0.00001234	d:0.00001234	to_s	s:0F	"0.00001234"
BigDecimal#to_s "10F" 0.00001234	d:0.00001234	to_s	s:10F	"0.00001234"
BigDecimal#to_s "2E" 0.00001234	d:0.00001234	to_s	s:2E	"0.12 34e-4"
BigDecimal#to_s "9F" 0.00001234	d:0.00001234	to_s	s:9F	"0.00001234"
BigDecimal#to_s " 2F" 0.00001234	d:0.00001234	to_s	s: 2F	" 0.00 00 12 34"
BigDecimal#to_s "+2F" 0.00001234	d:0.00001234	to_s	s:+2F	"+0.00 00 12 34"
BigDecimal#to_s "F3" 0.00001234	d:0.00001234	to_s	s:F3	"0.00001234"
BigDecimal#to_s "3 F" 0.00001234	d:0.00001234	to_s	s:3 F	"0.000 012 34"
BigDecimal#to_s "3x" 0.00001234	d:0.00001234	to_s	s:3x	"0.123 4e-4"
BigDecimal#to_s "x" 0.00001234	d:0.00001234	to_s	s:x	"0.1234e-4"
BigDecimal#to_s integer 1 0.00001234	d:0.00001234	to_s	i:1	"0.1 2 3 4e-4"
BigDecimal#to_s integer 2 0.00001234	d:0.00001234	to_s	i:2	"0.12 34e-4"
BigDecimal#to_s integer 3 0.00001234	d:0.00001234	to_s	i:3	"0.123 4e-4"
BigDecimal#to_s integer 5 0.00001234	d:0.00001234	to_s	i:5	"0.1234e-4"
BigDecimal#to_s integer 9 0.00001234	d:0.00001234	to_s	i:9	"0.1234e-4"
BigDecimal#to_s integer 20 0.00001234	d:0.00001234	to_s	i:20	"0.1234e-4"
BigDecimal#to_s default 123456789012345678901234567890	d:123456789012345678901234567890	to_s	"0.12345678901234567890123456789e30"
BigDecimal#to_s "" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:	"0.12345678901234567890123456789e30"
BigDecimal#to_s "F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:F	"123456789012345678901234567890.0"
BigDecimal#to_s "E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:E	"0.12345678901234567890123456789e30"
BigDecimal#to_s "f" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:f	"123456789012345678901234567890.0"
BigDecimal#to_s "e" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:e	"0.12345678901234567890123456789e30"
BigDecimal#to_s "+F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:+F	"+123456789012345678901234567890.0"
BigDecimal#to_s "+E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:+E	"+0.12345678901234567890123456789e30"
BigDecimal#to_s " F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s: F	" 123456789012345678901234567890.0"
BigDecimal#to_s " E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s: E	" 0.12345678901234567890123456789e30"
BigDecimal#to_s "+" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:+	"+0.12345678901234567890123456789e30"
BigDecimal#to_s " " 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s: 	" 0.12345678901234567890123456789e30"
BigDecimal#to_s "3F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:3F	"123 456 789 012 345 678 901 234 567 890.0"
BigDecimal#to_s "5E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:5E	"0.12345 67890 12345 67890 12345 6789e30"
BigDecimal#to_s "3" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:3	"0.123 456 789 012 345 678 901 234 567 89e30"
BigDecimal#to_s "1F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:1F	"1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0.0"
BigDecimal#to_s "1E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:1E	"0.1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9e30"
BigDecimal#to_s "+3F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:+3F	"+123 456 789 012 345 678 901 234 567 890.0"
BigDecimal#to_s " 4E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s: 4E	" 0.1234 5678 9012 3456 7890 1234 5678 9e30"
BigDecimal#to_s "+5" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:+5	"+0.12345 67890 12345 67890 12345 6789e30"
BigDecimal#to_s " 5" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s: 5	" 0.12345 67890 12345 67890 12345 6789e30"
BigDecimal#to_s "0F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:0F	"123456789012345678901234567890.0"
BigDecimal#to_s "10F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:10F	"1234567890 1234567890 1234567890.0"
BigDecimal#to_s "2E" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:2E	"0.12 34 56 78 90 12 34 56 78 90 12 34 56 78 9e30"
BigDecimal#to_s "9F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:9F	"123 456789012 345678901 234567890.0"
BigDecimal#to_s " 2F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s: 2F	" 12 34 56 78 90 12 34 56 78 90 12 34 56 78 90.0"
BigDecimal#to_s "+2F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:+2F	"+12 34 56 78 90 12 34 56 78 90 12 34 56 78 90.0"
BigDecimal#to_s "F3" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:F3	"123456789012345678901234567890.0"
BigDecimal#to_s "3 F" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:3 F	"123 456 789 012 345 678 901 234 567 890.0"
BigDecimal#to_s "3x" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:3x	"0.123 456 789 012 345 678 901 234 567 89e30"
BigDecimal#to_s "x" 123456789012345678901234567890	d:123456789012345678901234567890	to_s	s:x	"0.12345678901234567890123456789e30"
BigDecimal#to_s integer 1 123456789012345678901234567890	d:123456789012345678901234567890	to_s	i:1	"0.1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9e30"
BigDecimal#to_s integer 2 123456789012345678901234567890	d:123456789012345678901234567890	to_s	i:2	"0.12 34 56 78 90 12 34 56 78 90 12 34 56 78 9e30"
BigDecimal#to_s integer 3 123456789012345678901234567890	d:123456789012345678901234567890	to_s	i:3	"0.123 456 789 012 345 678 901 234 567 89e30"
BigDecimal#to_s integer 5 123456789012345678901234567890	d:123456789012345678901234567890	to_s	i:5	"0.12345 67890 12345 67890 12345 6789e30"
BigDecimal#to_s integer 9 123456789012345678901234567890	d:123456789012345678901234567890	to_s	i:9	"0.123456789 012345678 901234567 89e30"
BigDecimal#to_s integer 20 123456789012345678901234567890	d:123456789012345678901234567890	to_s	i:20	"0.12345678901234567890 123456789e30"
BigDecimal#to_s default 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	"0.12345678901234567890123456789e0"
BigDecimal#to_s "" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:	"0.12345678901234567890123456789e0"
BigDecimal#to_s "F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:F	"0.12345678901234567890123456789"
BigDecimal#to_s "E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:E	"0.12345678901234567890123456789e0"
BigDecimal#to_s "f" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:f	"0.12345678901234567890123456789"
BigDecimal#to_s "e" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:e	"0.12345678901234567890123456789e0"
BigDecimal#to_s "+F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:+F	"+0.12345678901234567890123456789"
BigDecimal#to_s "+E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:+E	"+0.12345678901234567890123456789e0"
BigDecimal#to_s " F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s: F	" 0.12345678901234567890123456789"
BigDecimal#to_s " E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s: E	" 0.12345678901234567890123456789e0"
BigDecimal#to_s "+" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:+	"+0.12345678901234567890123456789e0"
BigDecimal#to_s " " 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s: 	" 0.12345678901234567890123456789e0"
BigDecimal#to_s "3F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:3F	"0.123 456 789 012 345 678 901 234 567 89"
BigDecimal#to_s "5E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:5E	"0.12345 67890 12345 67890 12345 6789e0"
BigDecimal#to_s "3" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:3	"0.123 456 789 012 345 678 901 234 567 89e0"
BigDecimal#to_s "1F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:1F	"0.1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9"
BigDecimal#to_s "1E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:1E	"0.1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9e0"
BigDecimal#to_s "+3F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:+3F	"+0.123 456 789 012 345 678 901 234 567 89"
BigDecimal#to_s " 4E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s: 4E	" 0.1234 5678 9012 3456 7890 1234 5678 9e0"
BigDecimal#to_s "+5" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:+5	"+0.12345 67890 12345 67890 12345 6789e0"
BigDecimal#to_s " 5" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s: 5	" 0.12345 67890 12345 67890 12345 6789e0"
BigDecimal#to_s "0F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:0F	"0.12345678901234567890123456789"
BigDecimal#to_s "10F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:10F	"0.1234567890 1234567890 123456789"
BigDecimal#to_s "2E" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:2E	"0.12 34 56 78 90 12 34 56 78 90 12 34 56 78 9e0"
BigDecimal#to_s "9F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:9F	"0.123456789 012345678 901234567 89"
BigDecimal#to_s " 2F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s: 2F	" 0.12 34 56 78 90 12 34 56 78 90 12 34 56 78 9"
BigDecimal#to_s "+2F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:+2F	"+0.12 34 56 78 90 12 34 56 78 90 12 34 56 78 9"
BigDecimal#to_s "F3" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:F3	"0.12345678901234567890123456789"
BigDecimal#to_s "3 F" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:3 F	"0.123 456 789 012 345 678 901 234 567 89"
BigDecimal#to_s "3x" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:3x	"0.123 456 789 012 345 678 901 234 567 89e0"
BigDecimal#to_s "x" 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	s:x	"0.12345678901234567890123456789e0"
BigDecimal#to_s integer 1 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	i:1	"0.1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9e0"
BigDecimal#to_s integer 2 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	i:2	"0.12 34 56 78 90 12 34 56 78 90 12 34 56 78 9e0"
BigDecimal#to_s integer 3 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	i:3	"0.123 456 789 012 345 678 901 234 567 89e0"
BigDecimal#to_s integer 5 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	i:5	"0.12345 67890 12345 67890 12345 6789e0"
BigDecimal#to_s integer 9 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	i:9	"0.123456789 012345678 901234567 89e0"
BigDecimal#to_s integer 20 0.123456789012345678901234567890	d:0.123456789012345678901234567890	to_s	i:20	"0.12345678901234567890 123456789e0"
BigDecimal#to_s default 1e20	d:1e20	to_s	"0.1e21"
BigDecimal#to_s "" 1e20	d:1e20	to_s	s:	"0.1e21"
BigDecimal#to_s "F" 1e20	d:1e20	to_s	s:F	"100000000000000000000.0"
BigDecimal#to_s "E" 1e20	d:1e20	to_s	s:E	"0.1e21"
BigDecimal#to_s "f" 1e20	d:1e20	to_s	s:f	"100000000000000000000.0"
BigDecimal#to_s "e" 1e20	d:1e20	to_s	s:e	"0.1e21"
BigDecimal#to_s "+F" 1e20	d:1e20	to_s	s:+F	"+100000000000000000000.0"
BigDecimal#to_s "+E" 1e20	d:1e20	to_s	s:+E	"+0.1e21"
BigDecimal#to_s " F" 1e20	d:1e20	to_s	s: F	" 100000000000000000000.0"
BigDecimal#to_s " E" 1e20	d:1e20	to_s	s: E	" 0.1e21"
BigDecimal#to_s "+" 1e20	d:1e20	to_s	s:+	"+0.1e21"
BigDecimal#to_s " " 1e20	d:1e20	to_s	s: 	" 0.1e21"
BigDecimal#to_s "3F" 1e20	d:1e20	to_s	s:3F	"100 000 000 000 000 000 000.0"
BigDecimal#to_s "5E" 1e20	d:1e20	to_s	s:5E	"0.1e21"
BigDecimal#to_s "3" 1e20	d:1e20	to_s	s:3	"0.1e21"
BigDecimal#to_s "1F" 1e20	d:1e20	to_s	s:1F	"1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0.0"
BigDecimal#to_s "1E" 1e20	d:1e20	to_s	s:1E	"0.1e21"
BigDecimal#to_s "+3F" 1e20	d:1e20	to_s	s:+3F	"+100 000 000 000 000 000 000.0"
BigDecimal#to_s " 4E" 1e20	d:1e20	to_s	s: 4E	" 0.1e21"
BigDecimal#to_s "+5" 1e20	d:1e20	to_s	s:+5	"+0.1e21"
BigDecimal#to_s " 5" 1e20	d:1e20	to_s	s: 5	" 0.1e21"
BigDecimal#to_s "0F" 1e20	d:1e20	to_s	s:0F	"100000000000000000000.0"
BigDecimal#to_s "10F" 1e20	d:1e20	to_s	s:10F	"1 0000000000 0000000000.0"
BigDecimal#to_s "2E" 1e20	d:1e20	to_s	s:2E	"0.1e21"
BigDecimal#to_s "9F" 1e20	d:1e20	to_s	s:9F	"100 000000000 000000000.0"
BigDecimal#to_s " 2F" 1e20	d:1e20	to_s	s: 2F	" 1 00 00 00 00 00 00 00 00 00 00.0"
BigDecimal#to_s "+2F" 1e20	d:1e20	to_s	s:+2F	"+1 00 00 00 00 00 00 00 00 00 00.0"
BigDecimal#to_s "F3" 1e20	d:1e20	to_s	s:F3	"100000000000000000000.0"
BigDecimal#to_s "3 F" 1e20	d:1e20	to_s	s:3 F	"100 000 000 000 000 000 000.0"
BigDecimal#to_s "3x" 1e20	d:1e20	to_s	s:3x	"0.1e21"
BigDecimal#to_s "x" 1e20	d:1e20	to_s	s:x	"0.1e21"
BigDecimal#to_s integer 1 1e20	d:1e20	to_s	i:1	"0.1e21"
BigDecimal#to_s integer 2 1e20	d:1e20	to_s	i:2	"0.1e21"
BigDecimal#to_s integer 3 1e20	d:1e20	to_s	i:3	"0.1e21"
BigDecimal#to_s integer 5 1e20	d:1e20	to_s	i:5	"0.1e21"
BigDecimal#to_s integer 9 1e20	d:1e20	to_s	i:9	"0.1e21"
BigDecimal#to_s integer 20 1e20	d:1e20	to_s	i:20	"0.1e21"
BigDecimal#to_s default 1e-20	d:1e-20	to_s	"0.1e-19"
BigDecimal#to_s "" 1e-20	d:1e-20	to_s	s:	"0.1e-19"
BigDecimal#to_s "F" 1e-20	d:1e-20	to_s	s:F	"0.00000000000000000001"
BigDecimal#to_s "E" 1e-20	d:1e-20	to_s	s:E	"0.1e-19"
BigDecimal#to_s "f" 1e-20	d:1e-20	to_s	s:f	"0.00000000000000000001"
BigDecimal#to_s "e" 1e-20	d:1e-20	to_s	s:e	"0.1e-19"
BigDecimal#to_s "+F" 1e-20	d:1e-20	to_s	s:+F	"+0.00000000000000000001"
BigDecimal#to_s "+E" 1e-20	d:1e-20	to_s	s:+E	"+0.1e-19"
BigDecimal#to_s " F" 1e-20	d:1e-20	to_s	s: F	" 0.00000000000000000001"
BigDecimal#to_s " E" 1e-20	d:1e-20	to_s	s: E	" 0.1e-19"
BigDecimal#to_s "+" 1e-20	d:1e-20	to_s	s:+	"+0.1e-19"
BigDecimal#to_s " " 1e-20	d:1e-20	to_s	s: 	" 0.1e-19"
BigDecimal#to_s "3F" 1e-20	d:1e-20	to_s	s:3F	"0.000 000 000 000 000 000 01"
BigDecimal#to_s "5E" 1e-20	d:1e-20	to_s	s:5E	"0.1e-19"
BigDecimal#to_s "3" 1e-20	d:1e-20	to_s	s:3	"0.1e-19"
BigDecimal#to_s "1F" 1e-20	d:1e-20	to_s	s:1F	"0.0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1"
BigDecimal#to_s "1E" 1e-20	d:1e-20	to_s	s:1E	"0.1e-19"
BigDecimal#to_s "+3F" 1e-20	d:1e-20	to_s	s:+3F	"+0.000 000 000 000 000 000 01"
BigDecimal#to_s " 4E" 1e-20	d:1e-20	to_s	s: 4E	" 0.1e-19"
BigDecimal#to_s "+5" 1e-20	d:1e-20	to_s	s:+5	"+0.1e-19"
BigDecimal#to_s " 5" 1e-20	d:1e-20	to_s	s: 5	" 0.1e-19"
BigDecimal#to_s "0F" 1e-20	d:1e-20	to_s	s:0F	"0.00000000000000000001"
BigDecimal#to_s "10F" 1e-20	d:1e-20	to_s	s:10F	"0.0000000000 0000000001"
BigDecimal#to_s "2E" 1e-20	d:1e-20	to_s	s:2E	"0.1e-19"
BigDecimal#to_s "9F" 1e-20	d:1e-20	to_s	s:9F	"0.000000000 000000000 01"
BigDecimal#to_s " 2F" 1e-20	d:1e-20	to_s	s: 2F	" 0.00 00 00 00 00 00 00 00 00 01"
BigDecimal#to_s "+2F" 1e-20	d:1e-20	to_s	s:+2F	"+0.00 00 00 00 00 00 00 00 00 01"
BigDecimal#to_s "F3" 1e-20	d:1e-20	to_s	s:F3	"0.00000000000000000001"
BigDecimal#to_s "3 F" 1e-20	d:1e-20	to_s	s:3 F	"0.000 000 000 000 000 000 01"
BigDecimal#to_s "3x" 1e-20	d:1e-20	to_s	s:3x	"0.1e-19"
BigDecimal#to_s "x" 1e-20	d:1e-20	to_s	s:x	"0.1e-19"
BigDecimal#to_s integer 1 1e-20	d:1e-20	to_s	i:1	"0.1e-19"
BigDecimal#to_s integer 2 1e-20	d:1e-20	to_s	i:2	"0.1e-19"
BigDecimal#to_s integer 3 1e-20	d:1e-20	to_s	i:3	"0.1e-19"
BigDecimal#to_s integer 5 1e-20	d:1e-20	to_s	i:5	"0.1e-19"
BigDecimal#to_s integer 9 1e-20	d:1e-20	to_s	i:9	"0.1e-19"
BigDecimal#to_s integer 20 1e-20	d:1e-20	to_s	i:20	"0.1e-19"
BigDecimal#to_s default 12345678.12345678	d:12345678.12345678	to_s	"0.1234567812345678e8"
BigDecimal#to_s "" 12345678.12345678	d:12345678.12345678	to_s	s:	"0.1234567812345678e8"
BigDecimal#to_s "F" 12345678.12345678	d:12345678.12345678	to_s	s:F	"12345678.12345678"
BigDecimal#to_s "E" 12345678.12345678	d:12345678.12345678	to_s	s:E	"0.1234567812345678e8"
BigDecimal#to_s "f" 12345678.12345678	d:12345678.12345678	to_s	s:f	"12345678.12345678"
BigDecimal#to_s "e" 12345678.12345678	d:12345678.12345678	to_s	s:e	"0.1234567812345678e8"
BigDecimal#to_s "+F" 12345678.12345678	d:12345678.12345678	to_s	s:+F	"+12345678.12345678"
BigDecimal#to_s "+E" 12345678.12345678	d:12345678.12345678	to_s	s:+E	"+0.1234567812345678e8"
BigDecimal#to_s " F" 12345678.12345678	d:12345678.12345678	to_s	s: F	" 12345678.12345678"
BigDecimal#to_s " E" 12345678.12345678	d:12345678.12345678	to_s	s: E	" 0.1234567812345678e8"
BigDecimal#to_s "+" 12345678.12345678	d:12345678.12345678	to_s	s:+	"+0.1234567812345678e8"
BigDecimal#to_s " " 12345678.12345678	d:12345678.12345678	to_s	s: 	" 0.1234567812345678e8"
BigDecimal#to_s "3F" 12345678.12345678	d:12345678.12345678	to_s	s:3F	"12 345 678.123 456 78"
BigDecimal#to_s "5E" 12345678.12345678	d:12345678.12345678	to_s	s:5E	"0.12345 67812 34567 8e8"
BigDecimal#to_s "3" 12345678.12345678	d:12345678.12345678	to_s	s:3	"0.123 456 781 234 567 8e8"
BigDecimal#to_s "1F" 12345678.12345678	d:12345678.12345678	to_s	s:1F	"1 2 3 4 5 6 7 8.1 2 3 4 5 6 7 8"
BigDecimal#to_s "1E" 12345678.12345678	d:12345678.12345678	to_s	s:1E	"0.1 2 3 4 5 6 7 8 1 2 3 4 5 6 7 8e8"
BigDecimal#to_s "+3F" 12345678.12345678	d:12345678.12345678	to_s	s:+3F	"+12 345 678.123 456 78"
BigDecimal#to_s " 4E" 12345678.12345678	d:12345678.12345678	to_s	s: 4E	" 0.1234 5678 1234 5678e8"
BigDecimal#to_s "+5" 12345678.12345678	d:12345678.12345678	to_s	s:+5	"+0.12345 67812 34567 8e8"
BigDecimal#to_s " 5" 12345678.12345678	d:12345678.12345678	to_s	s: 5	" 0.12345 67812 34567 8e8"
BigDecimal#to_s "0F" 12345678.12345678	d:12345678.12345678	to_s	s:0F	"12345678.12345678"
BigDecimal#to_s "10F" 12345678.12345678	d:12345678.12345678	to_s	s:10F	"12345678.12345678"
BigDecimal#to_s "2E" 12345678.12345678	d:12345678.12345678	to_s	s:2E	"0.12 34 56 78 12 34 56 78e8"
BigDecimal#to_s "9F" 12345678.12345678	d:12345678.12345678	to_s	s:9F	"12345678.12345678"
BigDecimal#to_s " 2F" 12345678.12345678	d:12345678.12345678	to_s	s: 2F	" 12 34 56 78.12 34 56 78"
BigDecimal#to_s "+2F" 12345678.12345678	d:12345678.12345678	to_s	s:+2F	"+12 34 56 78.12 34 56 78"
BigDecimal#to_s "F3" 12345678.12345678	d:12345678.12345678	to_s	s:F3	"12345678.12345678"
BigDecimal#to_s "3 F" 12345678.12345678	d:12345678.12345678	to_s	s:3 F	"12 345 678.123 456 78"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#to_s "3x" 12345678.12345678	d:12345678.12345678	to_s	s:3x	"0.123 456 781 234 567 8e8"
BigDecimal#to_s "x" 12345678.12345678	d:12345678.12345678	to_s	s:x	"0.1234567812345678e8"
BigDecimal#to_s integer 1 12345678.12345678	d:12345678.12345678	to_s	i:1	"0.1 2 3 4 5 6 7 8 1 2 3 4 5 6 7 8e8"
BigDecimal#to_s integer 2 12345678.12345678	d:12345678.12345678	to_s	i:2	"0.12 34 56 78 12 34 56 78e8"
BigDecimal#to_s integer 3 12345678.12345678	d:12345678.12345678	to_s	i:3	"0.123 456 781 234 567 8e8"
BigDecimal#to_s integer 5 12345678.12345678	d:12345678.12345678	to_s	i:5	"0.12345 67812 34567 8e8"
BigDecimal#to_s integer 9 12345678.12345678	d:12345678.12345678	to_s	i:9	"0.123456781 2345678e8"
BigDecimal#to_s integer 20 12345678.12345678	d:12345678.12345678	to_s	i:20	"0.1234567812345678e8"
BigDecimal#to_s default 100	d:100	to_s	"0.1e3"
BigDecimal#to_s "" 100	d:100	to_s	s:	"0.1e3"
BigDecimal#to_s "F" 100	d:100	to_s	s:F	"100.0"
BigDecimal#to_s "E" 100	d:100	to_s	s:E	"0.1e3"
BigDecimal#to_s "f" 100	d:100	to_s	s:f	"100.0"
BigDecimal#to_s "e" 100	d:100	to_s	s:e	"0.1e3"
BigDecimal#to_s "+F" 100	d:100	to_s	s:+F	"+100.0"
BigDecimal#to_s "+E" 100	d:100	to_s	s:+E	"+0.1e3"
BigDecimal#to_s " F" 100	d:100	to_s	s: F	" 100.0"
BigDecimal#to_s " E" 100	d:100	to_s	s: E	" 0.1e3"
BigDecimal#to_s "+" 100	d:100	to_s	s:+	"+0.1e3"
BigDecimal#to_s " " 100	d:100	to_s	s: 	" 0.1e3"
BigDecimal#to_s "3F" 100	d:100	to_s	s:3F	"100.0"
BigDecimal#to_s "5E" 100	d:100	to_s	s:5E	"0.1e3"
BigDecimal#to_s "3" 100	d:100	to_s	s:3	"0.1e3"
BigDecimal#to_s "1F" 100	d:100	to_s	s:1F	"1 0 0.0"
BigDecimal#to_s "1E" 100	d:100	to_s	s:1E	"0.1e3"
BigDecimal#to_s "+3F" 100	d:100	to_s	s:+3F	"+100.0"
BigDecimal#to_s " 4E" 100	d:100	to_s	s: 4E	" 0.1e3"
BigDecimal#to_s "+5" 100	d:100	to_s	s:+5	"+0.1e3"
BigDecimal#to_s " 5" 100	d:100	to_s	s: 5	" 0.1e3"
BigDecimal#to_s "0F" 100	d:100	to_s	s:0F	"100.0"
BigDecimal#to_s "10F" 100	d:100	to_s	s:10F	"100.0"
BigDecimal#to_s "2E" 100	d:100	to_s	s:2E	"0.1e3"
BigDecimal#to_s "9F" 100	d:100	to_s	s:9F	"100.0"
BigDecimal#to_s " 2F" 100	d:100	to_s	s: 2F	" 1 00.0"
BigDecimal#to_s "+2F" 100	d:100	to_s	s:+2F	"+1 00.0"
BigDecimal#to_s "F3" 100	d:100	to_s	s:F3	"100.0"
BigDecimal#to_s "3 F" 100	d:100	to_s	s:3 F	"100.0"
BigDecimal#to_s "3x" 100	d:100	to_s	s:3x	"0.1e3"
BigDecimal#to_s "x" 100	d:100	to_s	s:x	"0.1e3"
BigDecimal#to_s integer 1 100	d:100	to_s	i:1	"0.1e3"
BigDecimal#to_s integer 2 100	d:100	to_s	i:2	"0.1e3"
BigDecimal#to_s integer 3 100	d:100	to_s	i:3	"0.1e3"
BigDecimal#to_s integer 5 100	d:100	to_s	i:5	"0.1e3"
BigDecimal#to_s integer 9 100	d:100	to_s	i:9	"0.1e3"
BigDecimal#to_s integer 20 100	d:100	to_s	i:20	"0.1e3"
BigDecimal#to_s default 1200.5	d:1200.5	to_s	"0.12005e4"
BigDecimal#to_s "" 1200.5	d:1200.5	to_s	s:	"0.12005e4"
BigDecimal#to_s "F" 1200.5	d:1200.5	to_s	s:F	"1200.5"
BigDecimal#to_s "E" 1200.5	d:1200.5	to_s	s:E	"0.12005e4"
BigDecimal#to_s "f" 1200.5	d:1200.5	to_s	s:f	"1200.5"
BigDecimal#to_s "e" 1200.5	d:1200.5	to_s	s:e	"0.12005e4"
BigDecimal#to_s "+F" 1200.5	d:1200.5	to_s	s:+F	"+1200.5"
BigDecimal#to_s "+E" 1200.5	d:1200.5	to_s	s:+E	"+0.12005e4"
BigDecimal#to_s " F" 1200.5	d:1200.5	to_s	s: F	" 1200.5"
BigDecimal#to_s " E" 1200.5	d:1200.5	to_s	s: E	" 0.12005e4"
BigDecimal#to_s "+" 1200.5	d:1200.5	to_s	s:+	"+0.12005e4"
BigDecimal#to_s " " 1200.5	d:1200.5	to_s	s: 	" 0.12005e4"
BigDecimal#to_s "3F" 1200.5	d:1200.5	to_s	s:3F	"1 200.5"
BigDecimal#to_s "5E" 1200.5	d:1200.5	to_s	s:5E	"0.12005e4"
BigDecimal#to_s "3" 1200.5	d:1200.5	to_s	s:3	"0.120 05e4"
BigDecimal#to_s "1F" 1200.5	d:1200.5	to_s	s:1F	"1 2 0 0.5"
BigDecimal#to_s "1E" 1200.5	d:1200.5	to_s	s:1E	"0.1 2 0 0 5e4"
BigDecimal#to_s "+3F" 1200.5	d:1200.5	to_s	s:+3F	"+1 200.5"
BigDecimal#to_s " 4E" 1200.5	d:1200.5	to_s	s: 4E	" 0.1200 5e4"
BigDecimal#to_s "+5" 1200.5	d:1200.5	to_s	s:+5	"+0.12005e4"
BigDecimal#to_s " 5" 1200.5	d:1200.5	to_s	s: 5	" 0.12005e4"
BigDecimal#to_s "0F" 1200.5	d:1200.5	to_s	s:0F	"1200.5"
BigDecimal#to_s "10F" 1200.5	d:1200.5	to_s	s:10F	"1200.5"
BigDecimal#to_s "2E" 1200.5	d:1200.5	to_s	s:2E	"0.12 00 5e4"
BigDecimal#to_s "9F" 1200.5	d:1200.5	to_s	s:9F	"1200.5"
BigDecimal#to_s " 2F" 1200.5	d:1200.5	to_s	s: 2F	" 12 00.5"
BigDecimal#to_s "+2F" 1200.5	d:1200.5	to_s	s:+2F	"+12 00.5"
BigDecimal#to_s "F3" 1200.5	d:1200.5	to_s	s:F3	"1200.5"
BigDecimal#to_s "3 F" 1200.5	d:1200.5	to_s	s:3 F	"1 200.5"
BigDecimal#to_s "3x" 1200.5	d:1200.5	to_s	s:3x	"0.120 05e4"
BigDecimal#to_s "x" 1200.5	d:1200.5	to_s	s:x	"0.12005e4"
BigDecimal#to_s integer 1 1200.5	d:1200.5	to_s	i:1	"0.1 2 0 0 5e4"
BigDecimal#to_s integer 2 1200.5	d:1200.5	to_s	i:2	"0.12 00 5e4"
BigDecimal#to_s integer 3 1200.5	d:1200.5	to_s	i:3	"0.120 05e4"
BigDecimal#to_s integer 5 1200.5	d:1200.5	to_s	i:5	"0.12005e4"
BigDecimal#to_s integer 9 1200.5	d:1200.5	to_s	i:9	"0.12005e4"
BigDecimal#to_s integer 20 1200.5	d:1200.5	to_s	i:20	"0.12005e4"
BigDecimal#to_s default NaN	d:NaN	to_s	"NaN"
BigDecimal#to_s "" NaN	d:NaN	to_s	s:	"NaN"
BigDecimal#to_s "F" NaN	d:NaN	to_s	s:F	"NaN"
BigDecimal#to_s "E" NaN	d:NaN	to_s	s:E	"NaN"
BigDecimal#to_s "f" NaN	d:NaN	to_s	s:f	"NaN"
BigDecimal#to_s "e" NaN	d:NaN	to_s	s:e	"NaN"
BigDecimal#to_s "+F" NaN	d:NaN	to_s	s:+F	"NaN"
BigDecimal#to_s "+E" NaN	d:NaN	to_s	s:+E	"NaN"
BigDecimal#to_s " F" NaN	d:NaN	to_s	s: F	"NaN"
BigDecimal#to_s " E" NaN	d:NaN	to_s	s: E	"NaN"
BigDecimal#to_s "+" NaN	d:NaN	to_s	s:+	"NaN"
BigDecimal#to_s " " NaN	d:NaN	to_s	s: 	"NaN"
BigDecimal#to_s "3F" NaN	d:NaN	to_s	s:3F	"NaN"
BigDecimal#to_s "5E" NaN	d:NaN	to_s	s:5E	"NaN"
BigDecimal#to_s "3" NaN	d:NaN	to_s	s:3	"NaN"
BigDecimal#to_s "1F" NaN	d:NaN	to_s	s:1F	"NaN"
BigDecimal#to_s "1E" NaN	d:NaN	to_s	s:1E	"NaN"
BigDecimal#to_s "+3F" NaN	d:NaN	to_s	s:+3F	"NaN"
BigDecimal#to_s " 4E" NaN	d:NaN	to_s	s: 4E	"NaN"
BigDecimal#to_s "+5" NaN	d:NaN	to_s	s:+5	"NaN"
BigDecimal#to_s " 5" NaN	d:NaN	to_s	s: 5	"NaN"
BigDecimal#to_s "0F" NaN	d:NaN	to_s	s:0F	"NaN"
BigDecimal#to_s "10F" NaN	d:NaN	to_s	s:10F	"NaN"
BigDecimal#to_s "2E" NaN	d:NaN	to_s	s:2E	"NaN"
BigDecimal#to_s "9F" NaN	d:NaN	to_s	s:9F	"NaN"
BigDecimal#to_s " 2F" NaN	d:NaN	to_s	s: 2F	"NaN"
BigDecimal#to_s "+2F" NaN	d:NaN	to_s	s:+2F	"NaN"
BigDecimal#to_s "F3" NaN	d:NaN	to_s	s:F3	"NaN"
BigDecimal#to_s "3 F" NaN	d:NaN	to_s	s:3 F	"NaN"
BigDecimal#to_s "3x" NaN	d:NaN	to_s	s:3x	"NaN"
BigDecimal#to_s "x" NaN	d:NaN	to_s	s:x	"NaN"
BigDecimal#to_s integer 1 NaN	d:NaN	to_s	i:1	"NaN"
BigDecimal#to_s integer 2 NaN	d:NaN	to_s	i:2	"NaN"
BigDecimal#to_s integer 3 NaN	d:NaN	to_s	i:3	"NaN"
BigDecimal#to_s integer 5 NaN	d:NaN	to_s	i:5	"NaN"
BigDecimal#to_s integer 9 NaN	d:NaN	to_s	i:9	"NaN"
BigDecimal#to_s integer 20 NaN	d:NaN	to_s	i:20	"NaN"
BigDecimal#to_s default Infinity	d:Infinity	to_s	"Infinity"
BigDecimal#to_s "" Infinity	d:Infinity	to_s	s:	"Infinity"
BigDecimal#to_s "F" Infinity	d:Infinity	to_s	s:F	"Infinity"
BigDecimal#to_s "E" Infinity	d:Infinity	to_s	s:E	"Infinity"
BigDecimal#to_s "f" Infinity	d:Infinity	to_s	s:f	"Infinity"
BigDecimal#to_s "e" Infinity	d:Infinity	to_s	s:e	"Infinity"
BigDecimal#to_s "+F" Infinity	d:Infinity	to_s	s:+F	"+Infinity"
BigDecimal#to_s "+E" Infinity	d:Infinity	to_s	s:+E	"+Infinity"
BigDecimal#to_s " F" Infinity	d:Infinity	to_s	s: F	" Infinity"
BigDecimal#to_s " E" Infinity	d:Infinity	to_s	s: E	" Infinity"
BigDecimal#to_s "+" Infinity	d:Infinity	to_s	s:+	"+Infinity"
BigDecimal#to_s " " Infinity	d:Infinity	to_s	s: 	" Infinity"
BigDecimal#to_s "3F" Infinity	d:Infinity	to_s	s:3F	"Infinity"
BigDecimal#to_s "5E" Infinity	d:Infinity	to_s	s:5E	"Infinity"
BigDecimal#to_s "3" Infinity	d:Infinity	to_s	s:3	"Infinity"
BigDecimal#to_s "1F" Infinity	d:Infinity	to_s	s:1F	"Infinity"
BigDecimal#to_s "1E" Infinity	d:Infinity	to_s	s:1E	"Infinity"
BigDecimal#to_s "+3F" Infinity	d:Infinity	to_s	s:+3F	"+Infinity"
BigDecimal#to_s " 4E" Infinity	d:Infinity	to_s	s: 4E	" Infinity"
BigDecimal#to_s "+5" Infinity	d:Infinity	to_s	s:+5	"+Infinity"
BigDecimal#to_s " 5" Infinity	d:Infinity	to_s	s: 5	" Infinity"
BigDecimal#to_s "0F" Infinity	d:Infinity	to_s	s:0F	"Infinity"
BigDecimal#to_s "10F" Infinity	d:Infinity	to_s	s:10F	"Infinity"
BigDecimal#to_s "2E" Infinity	d:Infinity	to_s	s:2E	"Infinity"
BigDecimal#to_s "9F" Infinity	d:Infinity	to_s	s:9F	"Infinity"
BigDecimal#to_s " 2F" Infinity	d:Infinity	to_s	s: 2F	" Infinity"
BigDecimal#to_s "+2F" Infinity	d:Infinity	to_s	s:+2F	"+Infinity"
BigDecimal#to_s "F3" Infinity	d:Infinity	to_s	s:F3	"Infinity"
BigDecimal#to_s "3 F" Infinity	d:Infinity	to_s	s:3 F	"Infinity"
BigDecimal#to_s "3x" Infinity	d:Infinity	to_s	s:3x	"Infinity"
BigDecimal#to_s "x" Infinity	d:Infinity	to_s	s:x	"Infinity"
BigDecimal#to_s integer 1 Infinity	d:Infinity	to_s	i:1	"Infinity"
BigDecimal#to_s integer 2 Infinity	d:Infinity	to_s	i:2	"Infinity"
BigDecimal#to_s integer 3 Infinity	d:Infinity	to_s	i:3	"Infinity"
BigDecimal#to_s integer 5 Infinity	d:Infinity	to_s	i:5	"Infinity"
BigDecimal#to_s integer 9 Infinity	d:Infinity	to_s	i:9	"Infinity"
BigDecimal#to_s integer 20 Infinity	d:Infinity	to_s	i:20	"Infinity"
BigDecimal#to_s default -Infinity	d:-Infinity	to_s	"-Infinity"
BigDecimal#to_s "" -Infinity	d:-Infinity	to_s	s:	"-Infinity"
BigDecimal#to_s "F" -Infinity	d:-Infinity	to_s	s:F	"-Infinity"
BigDecimal#to_s "E" -Infinity	d:-Infinity	to_s	s:E	"-Infinity"
BigDecimal#to_s "f" -Infinity	d:-Infinity	to_s	s:f	"-Infinity"
BigDecimal#to_s "e" -Infinity	d:-Infinity	to_s	s:e	"-Infinity"
BigDecimal#to_s "+F" -Infinity	d:-Infinity	to_s	s:+F	"-Infinity"
BigDecimal#to_s "+E" -Infinity	d:-Infinity	to_s	s:+E	"-Infinity"
BigDecimal#to_s " F" -Infinity	d:-Infinity	to_s	s: F	"-Infinity"
BigDecimal#to_s " E" -Infinity	d:-Infinity	to_s	s: E	"-Infinity"
BigDecimal#to_s "+" -Infinity	d:-Infinity	to_s	s:+	"-Infinity"
BigDecimal#to_s " " -Infinity	d:-Infinity	to_s	s: 	"-Infinity"
BigDecimal#to_s "3F" -Infinity	d:-Infinity	to_s	s:3F	"-Infinity"
BigDecimal#to_s "5E" -Infinity	d:-Infinity	to_s	s:5E	"-Infinity"
BigDecimal#to_s "3" -Infinity	d:-Infinity	to_s	s:3	"-Infinity"
BigDecimal#to_s "1F" -Infinity	d:-Infinity	to_s	s:1F	"-Infinity"
BigDecimal#to_s "1E" -Infinity	d:-Infinity	to_s	s:1E	"-Infinity"
BigDecimal#to_s "+3F" -Infinity	d:-Infinity	to_s	s:+3F	"-Infinity"
BigDecimal#to_s " 4E" -Infinity	d:-Infinity	to_s	s: 4E	"-Infinity"
BigDecimal#to_s "+5" -Infinity	d:-Infinity	to_s	s:+5	"-Infinity"
BigDecimal#to_s " 5" -Infinity	d:-Infinity	to_s	s: 5	"-Infinity"
BigDecimal#to_s "0F" -Infinity	d:-Infinity	to_s	s:0F	"-Infinity"
BigDecimal#to_s "10F" -Infinity	d:-Infinity	to_s	s:10F	"-Infinity"
BigDecimal#to_s "2E" -Infinity	d:-Infinity	to_s	s:2E	"-Infinity"
BigDecimal#to_s "9F" -Infinity	d:-Infinity	to_s	s:9F	"-Infinity"
BigDecimal#to_s " 2F" -Infinity	d:-Infinity	to_s	s: 2F	"-Infinity"
BigDecimal#to_s "+2F" -Infinity	d:-Infinity	to_s	s:+2F	"-Infinity"
BigDecimal#to_s "F3" -Infinity	d:-Infinity	to_s	s:F3	"-Infinity"
BigDecimal#to_s "3 F" -Infinity	d:-Infinity	to_s	s:3 F	"-Infinity"
BigDecimal#to_s "3x" -Infinity	d:-Infinity	to_s	s:3x	"-Infinity"
BigDecimal#to_s "x" -Infinity	d:-Infinity	to_s	s:x	"-Infinity"
BigDecimal#to_s integer 1 -Infinity	d:-Infinity	to_s	i:1	"-Infinity"
BigDecimal#to_s integer 2 -Infinity	d:-Infinity	to_s	i:2	"-Infinity"
BigDecimal#to_s integer 3 -Infinity	d:-Infinity	to_s	i:3	"-Infinity"
BigDecimal#to_s integer 5 -Infinity	d:-Infinity	to_s	i:5	"-Infinity"
BigDecimal#to_s integer 9 -Infinity	d:-Infinity	to_s	i:9	"-Infinity"
BigDecimal#to_s integer 20 -Infinity	d:-Infinity	to_s	i:20	"-Infinity"
BigDecimal#to_s default 999999999	d:999999999	to_s	"0.999999999e9"
BigDecimal#to_s "" 999999999	d:999999999	to_s	s:	"0.999999999e9"
BigDecimal#to_s "F" 999999999	d:999999999	to_s	s:F	"999999999.0"
BigDecimal#to_s "E" 999999999	d:999999999	to_s	s:E	"0.999999999e9"
BigDecimal#to_s "f" 999999999	d:999999999	to_s	s:f	"999999999.0"
BigDecimal#to_s "e" 999999999	d:999999999	to_s	s:e	"0.999999999e9"
BigDecimal#to_s "+F" 999999999	d:999999999	to_s	s:+F	"+999999999.0"
BigDecimal#to_s "+E" 999999999	d:999999999	to_s	s:+E	"+0.999999999e9"
BigDecimal#to_s " F" 999999999	d:999999999	to_s	s: F	" 999999999.0"
BigDecimal#to_s " E" 999999999	d:999999999	to_s	s: E	" 0.999999999e9"
BigDecimal#to_s "+" 999999999	d:999999999	to_s	s:+	"+0.999999999e9"
BigDecimal#to_s " " 999999999	d:999999999	to_s	s: 	" 0.999999999e9"
BigDecimal#to_s "3F" 999999999	d:999999999	to_s	s:3F	"999 999 999.0"
BigDecimal#to_s "5E" 999999999	d:999999999	to_s	s:5E	"0.99999 9999e9"
BigDecimal#to_s "3" 999999999	d:999999999	to_s	s:3	"0.999 999 999e9"
BigDecimal#to_s "1F" 999999999	d:999999999	to_s	s:1F	"9 9 9 9 9 9 9 9 9.0"
BigDecimal#to_s "1E" 999999999	d:999999999	to_s	s:1E	"0.9 9 9 9 9 9 9 9 9e9"
BigDecimal#to_s "+3F" 999999999	d:999999999	to_s	s:+3F	"+999 999 999.0"
BigDecimal#to_s " 4E" 999999999	d:999999999	to_s	s: 4E	" 0.9999 9999 9e9"
BigDecimal#to_s "+5" 999999999	d:999999999	to_s	s:+5	"+0.99999 9999e9"
BigDecimal#to_s " 5" 999999999	d:999999999	to_s	s: 5	" 0.99999 9999e9"
BigDecimal#to_s "0F" 999999999	d:999999999	to_s	s:0F	"999999999.0"
BigDecimal#to_s "10F" 999999999	d:999999999	to_s	s:10F	"999999999.0"
BigDecimal#to_s "2E" 999999999	d:999999999	to_s	s:2E	"0.99 99 99 99 9e9"
BigDecimal#to_s "9F" 999999999	d:999999999	to_s	s:9F	"999999999.0"
BigDecimal#to_s " 2F" 999999999	d:999999999	to_s	s: 2F	" 9 99 99 99 99.0"
BigDecimal#to_s "+2F" 999999999	d:999999999	to_s	s:+2F	"+9 99 99 99 99.0"
BigDecimal#to_s "F3" 999999999	d:999999999	to_s	s:F3	"999999999.0"
BigDecimal#to_s "3 F" 999999999	d:999999999	to_s	s:3 F	"999 999 999.0"
BigDecimal#to_s "3x" 999999999	d:999999999	to_s	s:3x	"0.999 999 999e9"
BigDecimal#to_s "x" 999999999	d:999999999	to_s	s:x	"0.999999999e9"
BigDecimal#to_s integer 1 999999999	d:999999999	to_s	i:1	"0.9 9 9 9 9 9 9 9 9e9"
BigDecimal#to_s integer 2 999999999	d:999999999	to_s	i:2	"0.99 99 99 99 9e9"
BigDecimal#to_s integer 3 999999999	d:999999999	to_s	i:3	"0.999 999 999e9"
BigDecimal#to_s integer 5 999999999	d:999999999	to_s	i:5	"0.99999 9999e9"
BigDecimal#to_s integer 9 999999999	d:999999999	to_s	i:9	"0.999999999e9"
BigDecimal#to_s integer 20 999999999	d:999999999	to_s	i:20	"0.999999999e9"
BigDecimal#to_s default 0.000000001	d:0.000000001	to_s	"0.1e-8"
BigDecimal#to_s "" 0.000000001	d:0.000000001	to_s	s:	"0.1e-8"
BigDecimal#to_s "F" 0.000000001	d:0.000000001	to_s	s:F	"0.000000001"
BigDecimal#to_s "E" 0.000000001	d:0.000000001	to_s	s:E	"0.1e-8"
BigDecimal#to_s "f" 0.000000001	d:0.000000001	to_s	s:f	"0.000000001"
BigDecimal#to_s "e" 0.000000001	d:0.000000001	to_s	s:e	"0.1e-8"
BigDecimal#to_s "+F" 0.000000001	d:0.000000001	to_s	s:+F	"+0.000000001"
BigDecimal#to_s "+E" 0.000000001	d:0.000000001	to_s	s:+E	"+0.1e-8"
BigDecimal#to_s " F" 0.000000001	d:0.000000001	to_s	s: F	" 0.000000001"
BigDecimal#to_s " E" 0.000000001	d:0.000000001	to_s	s: E	" 0.1e-8"
BigDecimal#to_s "+" 0.000000001	d:0.000000001	to_s	s:+	"+0.1e-8"
BigDecimal#to_s " " 0.000000001	d:0.000000001	to_s	s: 	" 0.1e-8"
BigDecimal#to_s "3F" 0.000000001	d:0.000000001	to_s	s:3F	"0.000 000 001"
BigDecimal#to_s "5E" 0.000000001	d:0.000000001	to_s	s:5E	"0.1e-8"
BigDecimal#to_s "3" 0.000000001	d:0.000000001	to_s	s:3	"0.1e-8"
BigDecimal#to_s "1F" 0.000000001	d:0.000000001	to_s	s:1F	"0.0 0 0 0 0 0 0 0 1"
BigDecimal#to_s "1E" 0.000000001	d:0.000000001	to_s	s:1E	"0.1e-8"
BigDecimal#to_s "+3F" 0.000000001	d:0.000000001	to_s	s:+3F	"+0.000 000 001"
BigDecimal#to_s " 4E" 0.000000001	d:0.000000001	to_s	s: 4E	" 0.1e-8"
BigDecimal#to_s "+5" 0.000000001	d:0.000000001	to_s	s:+5	"+0.1e-8"
BigDecimal#to_s " 5" 0.000000001	d:0.000000001	to_s	s: 5	" 0.1e-8"
BigDecimal#to_s "0F" 0.000000001	d:0.000000001	to_s	s:0F	"0.000000001"
BigDecimal#to_s "10F" 0.000000001	d:0.000000001	to_s	s:10F	"0.000000001"
BigDecimal#to_s "2E" 0.000000001	d:0.000000001	to_s	s:2E	"0.1e-8"
BigDecimal#to_s "9F" 0.000000001	d:0.000000001	to_s	s:9F	"0.000000001"
BigDecimal#to_s " 2F" 0.000000001	d:0.000000001	to_s	s: 2F	" 0.00 00 00 00 1"
BigDecimal#to_s "+2F" 0.000000001	d:0.000000001	to_s	s:+2F	"+0.00 00 00 00 1"
BigDecimal#to_s "F3" 0.000000001	d:0.000000001	to_s	s:F3	"0.000000001"
BigDecimal#to_s "3 F" 0.000000001	d:0.000000001	to_s	s:3 F	"0.000 000 001"
BigDecimal#to_s "3x" 0.000000001	d:0.000000001	to_s	s:3x	"0.1e-8"
BigDecimal#to_s "x" 0.000000001	d:0.000000001	to_s	s:x	"0.1e-8"
BigDecimal#to_s integer 1 0.000000001	d:0.000000001	to_s	i:1	"0.1e-8"
BigDecimal#to_s integer 2 0.000000001	d:0.000000001	to_s	i:2	"0.1e-8"
BigDecimal#to_s integer 3 0.000000001	d:0.000000001	to_s	i:3	"0.1e-8"
BigDecimal#to_s integer 5 0.000000001	d:0.000000001	to_s	i:5	"0.1e-8"
BigDecimal#to_s integer 9 0.000000001	d:0.000000001	to_s	i:9	"0.1e-8"
BigDecimal#to_s integer 20 0.000000001	d:0.000000001	to_s	i:20	"0.1e-8"
BigDecimal#to_s zero integer	d:1	to_s	i:0	!ArgumentError: argument must be positive
BigDecimal#to_s negative integer	d:1	to_s	i:-1	!ArgumentError: argument must be positive
BigDecimal#to_s nil	d:1	to_s	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#to_s float argument	d:1234567.1234567	to_s	f:2.9	"0.12 34 56 71 23 45 67e7"
BigDecimal#to_s documented 5F	d:-1234567890123.45678901234567890	to_s	s:5F	"-123 45678 90123.45678 90123 45678 9"
BigDecimal#to_s documented +8F	d:1234567890123.45678901234567890	to_s	s:+8F	"+12345 67890123.45678901 23456789"
BigDecimal#to_s documented space F	d:1234567890123.45678901234567890	to_s	s: F	" 1234567890123.4567890123456789"
BigDecimal#to_i 0	d:0	to_i	0
BigDecimal#to_int 0	d:0	to_int	0
BigDecimal#to_r 0	d:0	to_r	"(0/1)"
BigDecimal#to_f 0	d:0	to_f	0.0
BigDecimal#to_i -0	d:-0	to_i	0
BigDecimal#to_int -0	d:-0	to_int	0
BigDecimal#to_r -0	d:-0	to_r	"(0/1)"
BigDecimal#to_f -0	d:-0	to_f	-0.0
BigDecimal#to_i 1	d:1	to_i	1
BigDecimal#to_int 1	d:1	to_int	1
BigDecimal#to_r 1	d:1	to_r	"(1/1)"
BigDecimal#to_f 1	d:1	to_f	1.0
BigDecimal#to_i -1	d:-1	to_i	-1
BigDecimal#to_int -1	d:-1	to_int	-1
BigDecimal#to_r -1	d:-1	to_r	"(-1/1)"
BigDecimal#to_f -1	d:-1	to_f	-1.0
BigDecimal#to_i 0.5	d:0.5	to_i	0
BigDecimal#to_int 0.5	d:0.5	to_int	0
BigDecimal#to_r 0.5	d:0.5	to_r	"(1/2)"
BigDecimal#to_f 0.5	d:0.5	to_f	0.5
BigDecimal#to_i -0.5	d:-0.5	to_i	0
BigDecimal#to_int -0.5	d:-0.5	to_int	0
BigDecimal#to_r -0.5	d:-0.5	to_r	"(-1/2)"
BigDecimal#to_f -0.5	d:-0.5	to_f	-0.5
BigDecimal#to_i 1.5	d:1.5	to_i	1
BigDecimal#to_int 1.5	d:1.5	to_int	1
BigDecimal#to_r 1.5	d:1.5	to_r	"(3/2)"
BigDecimal#to_f 1.5	d:1.5	to_f	1.5
BigDecimal#to_i -1.5	d:-1.5	to_i	-1
BigDecimal#to_int -1.5	d:-1.5	to_int	-1
BigDecimal#to_r -1.5	d:-1.5	to_r	"(-3/2)"
BigDecimal#to_f -1.5	d:-1.5	to_f	-1.5
BigDecimal#to_i 123.456	d:123.456	to_i	123
BigDecimal#to_int 123.456	d:123.456	to_int	123
BigDecimal#to_r 123.456	d:123.456	to_r	"(15432/125)"
BigDecimal#to_f 123.456	d:123.456	to_f	123.456
BigDecimal#to_i -123.456	d:-123.456	to_i	-123
BigDecimal#to_int -123.456	d:-123.456	to_int	-123
BigDecimal#to_r -123.456	d:-123.456	to_r	"(-15432/125)"
BigDecimal#to_f -123.456	d:-123.456	to_f	-123.456
BigDecimal#to_i 0.99999	d:0.99999	to_i	0
BigDecimal#to_int 0.99999	d:0.99999	to_int	0
BigDecimal#to_r 0.99999	d:0.99999	to_r	"(99999/100000)"
BigDecimal#to_f 0.99999	d:0.99999	to_f	0.99999
BigDecimal#to_i 99999.99999	d:99999.99999	to_i	99999
BigDecimal#to_int 99999.99999	d:99999.99999	to_int	99999
BigDecimal#to_r 99999.99999	d:99999.99999	to_r	"(9999999999/100000)"
BigDecimal#to_f 99999.99999	d:99999.99999	to_f	99999.99999
BigDecimal#to_i 1e10	d:1e10	to_i	10000000000
BigDecimal#to_int 1e10	d:1e10	to_int	10000000000
BigDecimal#to_r 1e10	d:1e10	to_r	"(10000000000/1)"
BigDecimal#to_f 1e10	d:1e10	to_f	10000000000.0
BigDecimal#to_i 1e-10	d:1e-10	to_i	0
BigDecimal#to_int 1e-10	d:1e-10	to_int	0
BigDecimal#to_r 1e-10	d:1e-10	to_r	"(1/10000000000)"
BigDecimal#to_f 1e-10	d:1e-10	to_f	1.0e-10
BigDecimal#to_i 123456789012345678901234567890	d:123456789012345678901234567890	to_i	123456789012345678901234567890
BigDecimal#to_int 123456789012345678901234567890	d:123456789012345678901234567890	to_int	123456789012345678901234567890
BigDecimal#to_r 123456789012345678901234567890	d:123456789012345678901234567890	to_r	"(123456789012345678901234567890/1)"
BigDecimal#to_f 123456789012345678901234567890	d:123456789012345678901234567890	to_f	1.2345678901234568e+29
BigDecimal#to_i -123456789012345678901234567890.5	d:-123456789012345678901234567890.5	to_i	-123456789012345678901234567890
BigDecimal#to_int -123456789012345678901234567890.5	d:-123456789012345678901234567890.5	to_int	-123456789012345678901234567890
BigDecimal#to_r -123456789012345678901234567890.5	d:-123456789012345678901234567890.5	to_r	"(-246913578024691357802469135781/2)"
BigDecimal#to_f -123456789012345678901234567890.5	d:-123456789012345678901234567890.5	to_f	-1.2345678901234568e+29
BigDecimal#to_i 1e30	d:1e30	to_i	1000000000000000000000000000000
BigDecimal#to_int 1e30	d:1e30	to_int	1000000000000000000000000000000
BigDecimal#to_r 1e30	d:1e30	to_r	"(1000000000000000000000000000000/1)"
BigDecimal#to_f 1e30	d:1e30	to_f	1.0e+30
BigDecimal#to_i 0.000000000123456789	d:0.000000000123456789	to_i	0
BigDecimal#to_int 0.000000000123456789	d:0.000000000123456789	to_int	0
BigDecimal#to_r 0.000000000123456789	d:0.000000000123456789	to_r	"(123456789/1000000000000000000)"
BigDecimal#to_f 0.000000000123456789	d:0.000000000123456789	to_f	1.23456789e-10
BigDecimal#to_i 3.14159265358979323846	d:3.14159265358979323846	to_i	3
BigDecimal#to_int 3.14159265358979323846	d:3.14159265358979323846	to_int	3
BigDecimal#to_r 3.14159265358979323846	d:3.14159265358979323846	to_r	"(157079632679489661923/50000000000000000000)"
BigDecimal#to_f 3.14159265358979323846	d:3.14159265358979323846	to_f	3.141592653589793
BigDecimal#to_i 1234567890.123456789	d:1234567890.123456789	to_i	1234567890
BigDecimal#to_int 1234567890.123456789	d:1234567890.123456789	to_int	1234567890
BigDecimal#to_r 1234567890.123456789	d:1234567890.123456789	to_r	"(1234567890123456789/1000000000)"
BigDecimal#to_f 1234567890.123456789	d:1234567890.123456789	to_f	1234567890.1234567
BigDecimal#to_i 1e-5	d:1e-5	to_i	0
BigDecimal#to_int 1e-5	d:1e-5	to_int	0
BigDecimal#to_r 1e-5	d:1e-5	to_r	"(1/100000)"
BigDecimal#to_f 1e-5	d:1e-5	to_f	1.0e-05
BigDecimal#to_i 1e22	d:1e22	to_i	10000000000000000000000
BigDecimal#to_int 1e22	d:1e22	to_int	10000000000000000000000
BigDecimal#to_r 1e22	d:1e22	to_r	"(10000000000000000000000/1)"
BigDecimal#to_f 1e22	d:1e22	to_f	1.0e+22
BigDecimal#to_i 1e23	d:1e23	to_i	100000000000000000000000
BigDecimal#to_int 1e23	d:1e23	to_int	100000000000000000000000
BigDecimal#to_r 1e23	d:1e23	to_r	"(100000000000000000000000/1)"
BigDecimal#to_f 1e23	d:1e23	to_f	1.0e+23
BigDecimal#to_i 7e-8	d:7e-8	to_i	0
BigDecimal#to_int 7e-8	d:7e-8	to_int	0
BigDecimal#to_r 7e-8	d:7e-8	to_r	"(7/100000000)"
BigDecimal#to_f 7e-8	d:7e-8	to_f	7.0e-08
BigDecimal#to_i 0.1	d:0.1	to_i	0
BigDecimal#to_int 0.1	d:0.1	to_int	0
BigDecimal#to_r 0.1	d:0.1	to_r	"(1/10)"
BigDecimal#to_f 0.1	d:0.1	to_f	0.1
BigDecimal#to_i 0.2	d:0.2	to_i	0
BigDecimal#to_int 0.2	d:0.2	to_int	0
BigDecimal#to_r 0.2	d:0.2	to_r	"(1/5)"
BigDecimal#to_f 0.2	d:0.2	to_f	0.2
BigDecimal#to_i 0.3	d:0.3	to_i	0
BigDecimal#to_int 0.3	d:0.3	to_int	0
BigDecimal#to_r 0.3	d:0.3	to_r	"(3/10)"
BigDecimal#to_f 0.3	d:0.3	to_f	0.3
BigDecimal#to_i 1e300	d:1e300	to_i	1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_int 1e300	d:1e300	to_int	1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_r 1e300	d:1e300	to_r	"(1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000/1)"
BigDecimal#to_f 1e300	d:1e300	to_f	1.0e+300
BigDecimal#to_i 1e-300	d:1e-300	to_i	0
BigDecimal#to_int 1e-300	d:1e-300	to_int	0
BigDecimal#to_r 1e-300	d:1e-300	to_r	"(1/1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f 1e-300	d:1e-300	to_f	1.0e-300
BigDecimal#to_i 1.7976931348623157e308	d:1.7976931348623157e308	to_i	179769313486231570000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_int 1.7976931348623157e308	d:1.7976931348623157e308	to_int	179769313486231570000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_r 1.7976931348623157e308	d:1.7976931348623157e308	to_r	"(179769313486231570000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000/1)"
BigDecimal#to_f 1.7976931348623157e308	d:1.7976931348623157e308	to_f	1.7976931348623157e+308
BigDecimal#to_i 2.2250738585072014e-308	d:2.2250738585072014e-308	to_i	0
BigDecimal#to_int 2.2250738585072014e-308	d:2.2250738585072014e-308	to_int	0
BigDecimal#to_r 2.2250738585072014e-308	d:2.2250738585072014e-308	to_r	"(11125369292536007/500000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f 2.2250738585072014e-308	d:2.2250738585072014e-308	to_f	2.2250738585072014e-308
BigDecimal#to_i 1e308	d:1e308	to_i	100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_int 1e308	d:1e308	to_int	100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_r 1e308	d:1e308	to_r	"(100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000/1)"
BigDecimal#to_f 1e308	d:1e308	to_f	1.0e+308
BigDecimal#to_i 9.999e-307	d:9.999e-307	to_i	0
BigDecimal#to_int 9.999e-307	d:9.999e-307	to_int	0
BigDecimal#to_r 9.999e-307	d:9.999e-307	to_r	"(9999/10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f 9.999e-307	d:9.999e-307	to_f	9.999e-307
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#to_i 123e-320	d:123e-320	to_i	0
BigDecimal#to_int 123e-320	d:123e-320	to_int	0
BigDecimal#to_r 123e-320	d:123e-320	to_r	"(123/100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f 123e-320	d:123e-320	to_f	1.23e-318
BigDecimal#to_i NaN	d:NaN	to_i	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#to_int NaN	d:NaN	to_int	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#to_r NaN	d:NaN	to_r	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#to_f NaN	d:NaN	to_f	"NaN"
BigDecimal#to_i Infinity	d:Infinity	to_i	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#to_int Infinity	d:Infinity	to_int	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#to_r Infinity	d:Infinity	to_r	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#to_f Infinity	d:Infinity	to_f	"Infinity"
BigDecimal#to_i -Infinity	d:-Infinity	to_i	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#to_int -Infinity	d:-Infinity	to_int	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#to_r -Infinity	d:-Infinity	to_r	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#to_f -Infinity	d:-Infinity	to_f	"-Infinity"
BigDecimal#to_i 4.9e-324	d:4.9e-324	to_i	0
BigDecimal#to_int 4.9e-324	d:4.9e-324	to_int	0
BigDecimal#to_r 4.9e-324	d:4.9e-324	to_r	"(49/10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f 4.9e-324	d:4.9e-324	to_f	5.0e-324
BigDecimal#to_i 1e400	d:1e400	to_i	10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_int 1e400	d:1e400	to_int	10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_r 1e400	d:1e400	to_r	"(10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000/1)"
BigDecimal#to_f 1e400	d:1e400	to_f	"Infinity"
BigDecimal#to_i -1e400	d:-1e400	to_i	-10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_int -1e400	d:-1e400	to_int	-10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
BigDecimal#to_r -1e400	d:-1e400	to_r	"(-10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000/1)"
BigDecimal#to_f -1e400	d:-1e400	to_f	"-Infinity"
BigDecimal#to_i 1e-400	d:1e-400	to_i	0
BigDecimal#to_int 1e-400	d:1e-400	to_int	0
BigDecimal#to_r 1e-400	d:1e-400	to_r	"(1/10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f 1e-400	d:1e-400	to_f	0.0
BigDecimal#to_i -1e-400	d:-1e-400	to_i	0
BigDecimal#to_int -1e-400	d:-1e-400	to_int	0
BigDecimal#to_r -1e-400	d:-1e-400	to_r	"(-1/10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000)"
BigDecimal#to_f -1e-400	d:-1e-400	to_f	-0.0
BigDecimal#to_f overflow exception mode	%exc=i:1	d:1e400	to_f	!FloatDomainError: BigDecimal to Float conversion
BigDecimal#to_f underflow exception mode	%exc=i:4	d:1e-400	to_f	!FloatDomainError: BigDecimal to Float conversion
BigDecimal#+ arith 1.1 2.2	d:1.1	@arith	d:2.2	["0.33e1", "-0.11e1", "0.242e1", "0.5e0"]
BigDecimal#<=> cmp 1.1 2.2	d:1.1	@cmp	d:2.2	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1.1 2.2	d:1.1	@modops	d:2.2	["0.11e1", "0.11e1", "0.11e1", [0, "0.11e1"], 0, "0.5e0"]
BigDecimal#coerce 1.1 2.2	d:1.1	coerce	d:2.2	["0.22e1", "0.11e1"]
BigDecimal#hash same 1.1 2.2	d:1.1	@samehash	d:2.2	false
BigDecimal#+ arith 0.1 0.2	d:0.1	@arith	d:0.2	["0.3e0", "-0.1e0", "0.2e-1", "0.5e0"]
BigDecimal#<=> cmp 0.1 0.2	d:0.1	@cmp	d:0.2	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 0.1 0.2	d:0.1	@modops	d:0.2	["0.1e0", "0.1e0", "0.1e0", [0, "0.1e0"], 0, "0.5e0"]
BigDecimal#coerce 0.1 0.2	d:0.1	coerce	d:0.2	["0.2e0", "0.1e0"]
BigDecimal#hash same 0.1 0.2	d:0.1	@samehash	d:0.2	false
BigDecimal#+ arith 1 3	d:1	@arith	d:3	["0.4e1", "-0.2e1", "0.3e1", "0.33333333333333333333333333333333e0"]
BigDecimal#<=> cmp 1 3	d:1	@cmp	d:3	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1 3	d:1	@modops	d:3	["0.1e1", "0.1e1", "0.1e1", [0, "0.1e1"], 0, "0.33333333333333333333333333333333e0"]
BigDecimal#coerce 1 3	d:1	coerce	d:3	["0.3e1", "0.1e1"]
BigDecimal#hash same 1 3	d:1	@samehash	d:3	false
BigDecimal#+ arith 2 3	d:2	@arith	d:3	["0.5e1", "-0.1e1", "0.6e1", "0.66666666666666666666666666666667e0"]
BigDecimal#<=> cmp 2 3	d:2	@cmp	d:3	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 2 3	d:2	@modops	d:3	["0.2e1", "0.2e1", "0.2e1", [0, "0.2e1"], 0, "0.66666666666666666666666666666667e0"]
BigDecimal#coerce 2 3	d:2	coerce	d:3	["0.3e1", "0.2e1"]
BigDecimal#hash same 2 3	d:2	@samehash	d:3	false
BigDecimal#+ arith -1 3	d:-1	@arith	d:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.33333333333333333333333333333333e0"]
BigDecimal#<=> cmp -1 3	d:-1	@cmp	d:3	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops -1 3	d:-1	@modops	d:3	["0.2e1", "0.2e1", "-0.1e1", [-1, "0.2e1"], -1, "-0.33333333333333333333333333333333e0"]
BigDecimal#coerce -1 3	d:-1	coerce	d:3	["0.3e1", "-0.1e1"]
BigDecimal#hash same -1 3	d:-1	@samehash	d:3	false
BigDecimal#+ arith 1 -3	d:1	@arith	d:-3	["-0.2e1", "0.4e1", "-0.3e1", "-0.33333333333333333333333333333333e0"]
BigDecimal#<=> cmp 1 -3	d:1	@cmp	d:-3	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 1 -3	d:1	@modops	d:-3	["-0.2e1", "-0.2e1", "0.1e1", [-1, "-0.2e1"], -1, "-0.33333333333333333333333333333333e0"]
BigDecimal#coerce 1 -3	d:1	coerce	d:-3	["-0.3e1", "0.1e1"]
BigDecimal#hash same 1 -3	d:1	@samehash	d:-3	false
BigDecimal#+ arith 100 0.001	d:100	@arith	d:0.001	["0.100001e3", "0.99999e2", "0.1e0", "0.1e6"]
BigDecimal#<=> cmp 100 0.001	d:100	@cmp	d:0.001	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 100 0.001	d:100	@modops	d:0.001	["0.0", "0.0", "0.0", [100000, "0.0"], 100000, "0.1e6"]
BigDecimal#coerce 100 0.001	d:100	coerce	d:0.001	["0.1e-2", "0.1e3"]
BigDecimal#hash same 100 0.001	d:100	@samehash	d:0.001	false
BigDecimal#+ arith 1e20 1e-20	d:1e20	@arith	d:1e-20	["0.10000000000000000000000000000000000000001e21", "0.9999999999999999999999999999999999999999e20", "0.1e1", "0.1e41"]
BigDecimal#<=> cmp 1e20 1e-20	d:1e20	@cmp	d:1e-20	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 1e20 1e-20	d:1e20	@modops	d:1e-20	["0.0", "0.0", "0.0", [10000000000000000000000000000000000000000, "0.0"], 10000000000000000000000000000000000000000, "0.1e41"]
BigDecimal#coerce 1e20 1e-20	d:1e20	coerce	d:1e-20	["0.1e-19", "0.1e21"]
BigDecimal#hash same 1e20 1e-20	d:1e20	@samehash	d:1e-20	false
BigDecimal#+ arith 123456789.123456789 987654321.987654321	d:123456789.123456789	@arith	d:987654321.987654321	["0.111111111111111111e10", "-0.864197532864197532e9", "0.121932631356500531347203169112635269e18", "0.124999998860937500014238281249822e0"]
BigDecimal#<=> cmp 123456789.123456789 987654321.987654321	d:123456789.123456789	@cmp	d:987654321.987654321	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 123456789.123456789 987654321.987654321	d:123456789.123456789	@modops	d:987654321.987654321	["0.123456789123456789e9", "0.123456789123456789e9", "0.123456789123456789e9", [0, "0.123456789123456789e9"], 0, "0.124999998860937500014238281249822e0"]
BigDecimal#coerce 123456789.123456789 987654321.987654321	d:123456789.123456789	coerce	d:987654321.987654321	["0.987654321987654321e9", "0.123456789123456789e9"]
BigDecimal#hash same 123456789.123456789 987654321.987654321	d:123456789.123456789	@samehash	d:987654321.987654321	false
BigDecimal#+ arith 0 5	d:0	@arith	d:5	["0.5e1", "-0.5e1", "0.0", "0.0"]
BigDecimal#<=> cmp 0 5	d:0	@cmp	d:5	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 0 5	d:0	@modops	d:5	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce 0 5	d:0	coerce	d:5	["0.5e1", "0.0"]
BigDecimal#hash same 0 5	d:0	@samehash	d:5	false
BigDecimal#+ arith 5 0	d:5	@arith	d:0	["0.5e1", "0.5e1", "0.0", "Infinity"]
BigDecimal#<=> cmp 5 0	d:5	@cmp	d:0	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 5 0	d:5	@modops	d:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce 5 0	d:5	coerce	d:0	["0.0", "0.5e1"]
BigDecimal#hash same 5 0	d:5	@samehash	d:0	false
BigDecimal#+ arith 0 0	d:0	@arith	d:0	["0.0", "0.0", "0.0", "NaN"]
BigDecimal#<=> cmp 0 0	d:0	@cmp	d:0	[0, true, true, true, false, true, false, true]
BigDecimal#% modops 0 0	d:0	@modops	d:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "NaN"]
BigDecimal#coerce 0 0	d:0	coerce	d:0	["0.0", "0.0"]
BigDecimal#hash same 0 0	d:0	@samehash	d:0	true
BigDecimal#+ arith -0 0	d:-0	@arith	d:0	["0.0", "-0.0", "-0.0", "NaN"]
BigDecimal#<=> cmp -0 0	d:-0	@cmp	d:0	[0, true, true, true, false, true, false, true]
BigDecimal#% modops -0 0	d:-0	@modops	d:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "NaN"]
BigDecimal#coerce -0 0	d:-0	coerce	d:0	["0.0", "-0.0"]
BigDecimal#hash same -0 0	d:-0	@samehash	d:0	false
BigDecimal#+ arith 0 -0	d:0	@arith	d:-0	["0.0", "0.0", "-0.0", "NaN"]
BigDecimal#<=> cmp 0 -0	d:0	@cmp	d:-0	[0, true, true, true, false, true, false, true]
BigDecimal#% modops 0 -0	d:0	@modops	d:-0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "NaN"]
BigDecimal#coerce 0 -0	d:0	coerce	d:-0	["-0.0", "0.0"]
BigDecimal#hash same 0 -0	d:0	@samehash	d:-0	false
BigDecimal#+ arith -0 -0	d:-0	@arith	d:-0	["-0.0", "0.0", "0.0", "NaN"]
BigDecimal#<=> cmp -0 -0	d:-0	@cmp	d:-0	[0, true, true, true, false, true, false, true]
BigDecimal#% modops -0 -0	d:-0	@modops	d:-0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "NaN"]
BigDecimal#coerce -0 -0	d:-0	coerce	d:-0	["-0.0", "-0.0"]
BigDecimal#hash same -0 -0	d:-0	@samehash	d:-0	true
BigDecimal#+ arith 1 1	d:1	@arith	d:1	["0.2e1", "0.0", "0.1e1", "0.1e1"]
BigDecimal#<=> cmp 1 1	d:1	@cmp	d:1	[0, true, true, true, false, true, false, true]
BigDecimal#% modops 1 1	d:1	@modops	d:1	["0.0", "0.0", "0.0", [1, "0.0"], 1, "0.1e1"]
BigDecimal#coerce 1 1	d:1	coerce	d:1	["0.1e1", "0.1e1"]
BigDecimal#hash same 1 1	d:1	@samehash	d:1	true
BigDecimal#+ arith 1 -1	d:1	@arith	d:-1	["0.0", "0.2e1", "-0.1e1", "-0.1e1"]
BigDecimal#<=> cmp 1 -1	d:1	@cmp	d:-1	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 1 -1	d:1	@modops	d:-1	["0.0", "0.0", "0.0", [-1, "0.0"], -1, "-0.1e1"]
BigDecimal#coerce 1 -1	d:1	coerce	d:-1	["-0.1e1", "0.1e1"]
BigDecimal#hash same 1 -1	d:1	@samehash	d:-1	false
BigDecimal#+ arith -1 -1	d:-1	@arith	d:-1	["-0.2e1", "0.0", "0.1e1", "0.1e1"]
BigDecimal#<=> cmp -1 -1	d:-1	@cmp	d:-1	[0, true, true, true, false, true, false, true]
BigDecimal#% modops -1 -1	d:-1	@modops	d:-1	["0.0", "0.0", "0.0", [1, "0.0"], 1, "0.1e1"]
BigDecimal#coerce -1 -1	d:-1	coerce	d:-1	["-0.1e1", "-0.1e1"]
BigDecimal#hash same -1 -1	d:-1	@samehash	d:-1	true
BigDecimal#+ arith 0.5 0.5	d:0.5	@arith	d:0.5	["0.1e1", "0.0", "0.25e0", "0.1e1"]
BigDecimal#<=> cmp 0.5 0.5	d:0.5	@cmp	d:0.5	[0, true, true, true, false, true, false, true]
BigDecimal#% modops 0.5 0.5	d:0.5	@modops	d:0.5	["0.0", "0.0", "0.0", [1, "0.0"], 1, "0.1e1"]
BigDecimal#coerce 0.5 0.5	d:0.5	coerce	d:0.5	["0.5e0", "0.5e0"]
BigDecimal#hash same 0.5 0.5	d:0.5	@samehash	d:0.5	true
BigDecimal#+ arith 10 4	d:10	@arith	d:4	["0.14e2", "0.6e1", "0.4e2", "0.25e1"]
BigDecimal#<=> cmp 10 4	d:10	@cmp	d:4	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 10 4	d:10	@modops	d:4	["0.2e1", "0.2e1", "0.2e1", [2, "0.2e1"], 2, "0.25e1"]
BigDecimal#coerce 10 4	d:10	coerce	d:4	["0.4e1", "0.1e2"]
BigDecimal#hash same 10 4	d:10	@samehash	d:4	false
BigDecimal#+ arith 7 2	d:7	@arith	d:2	["0.9e1", "0.5e1", "0.14e2", "0.35e1"]
BigDecimal#<=> cmp 7 2	d:7	@cmp	d:2	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 7 2	d:7	@modops	d:2	["0.1e1", "0.1e1", "0.1e1", [3, "0.1e1"], 3, "0.35e1"]
BigDecimal#coerce 7 2	d:7	coerce	d:2	["0.2e1", "0.7e1"]
BigDecimal#hash same 7 2	d:7	@samehash	d:2	false
BigDecimal#+ arith -7 2	d:-7	@arith	d:2	["-0.5e1", "-0.9e1", "-0.14e2", "-0.35e1"]
BigDecimal#<=> cmp -7 2	d:-7	@cmp	d:2	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops -7 2	d:-7	@modops	d:2	["0.1e1", "0.1e1", "-0.1e1", [-4, "0.1e1"], -4, "-0.35e1"]
BigDecimal#coerce -7 2	d:-7	coerce	d:2	["0.2e1", "-0.7e1"]
BigDecimal#hash same -7 2	d:-7	@samehash	d:2	false
BigDecimal#+ arith 7 -2	d:7	@arith	d:-2	["0.5e1", "0.9e1", "-0.14e2", "-0.35e1"]
BigDecimal#<=> cmp 7 -2	d:7	@cmp	d:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 7 -2	d:7	@modops	d:-2	["-0.1e1", "-0.1e1", "0.1e1", [-4, "-0.1e1"], -4, "-0.35e1"]
BigDecimal#coerce 7 -2	d:7	coerce	d:-2	["-0.2e1", "0.7e1"]
BigDecimal#hash same 7 -2	d:7	@samehash	d:-2	false
BigDecimal#+ arith -7 -2	d:-7	@arith	d:-2	["-0.9e1", "-0.5e1", "0.14e2", "0.35e1"]
BigDecimal#<=> cmp -7 -2	d:-7	@cmp	d:-2	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops -7 -2	d:-7	@modops	d:-2	["-0.1e1", "-0.1e1", "-0.1e1", [3, "-0.1e1"], 3, "0.35e1"]
BigDecimal#coerce -7 -2	d:-7	coerce	d:-2	["-0.2e1", "-0.7e1"]
BigDecimal#hash same -7 -2	d:-7	@samehash	d:-2	false
BigDecimal#+ arith 1e-100 1e100	d:1e-100	@arith	d:1e100	["0.100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001e101", "-0.99999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999e100", "0.1e1", "0.1e-199"]
BigDecimal#<=> cmp 1e-100 1e100	d:1e-100	@cmp	d:1e100	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1e-100 1e100	d:1e-100	@modops	d:1e100	["0.1e-99", "0.1e-99", "0.1e-99", [0, "0.1e-99"], 0, "0.1e-199"]
BigDecimal#coerce 1e-100 1e100	d:1e-100	coerce	d:1e100	["0.1e101", "0.1e-99"]
BigDecimal#hash same 1e-100 1e100	d:1e-100	@samehash	d:1e100	false
BigDecimal#+ arith 3.14159 2.71828	d:3.14159	@arith	d:2.71828	["0.585987e1", "0.42331e0", "0.85397212652e1", "0.11557271509925393999146519122386e1"]
BigDecimal#<=> cmp 3.14159 2.71828	d:3.14159	@cmp	d:2.71828	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 3.14159 2.71828	d:3.14159	@modops	d:2.71828	["0.42331e0", "0.42331e0", "0.42331e0", [1, "0.42331e0"], 1, "0.11557271509925393999146519122386e1"]
BigDecimal#coerce 3.14159 2.71828	d:3.14159	coerce	d:2.71828	["0.271828e1", "0.314159e1"]
BigDecimal#hash same 3.14159 2.71828	d:3.14159	@samehash	d:2.71828	false
BigDecimal#+ arith 1234567890123456789 9876543210987654321	d:1234567890123456789	@arith	d:9876543210987654321	["0.1111111110111111111e20", "-0.8641975320864197532e19", "0.12193263113702179522374638011112635269e38", "0.12499999886093750001423828124982202e0"]
BigDecimal#<=> cmp 1234567890123456789 9876543210987654321	d:1234567890123456789	@cmp	d:9876543210987654321	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1234567890123456789 9876543210987654321	d:1234567890123456789	@modops	d:9876543210987654321	["0.1234567890123456789e19", "0.1234567890123456789e19", "0.1234567890123456789e19", [0, "0.1234567890123456789e19"], 0, "0.12499999886093750001423828124982202e0"]
BigDecimal#coerce 1234567890123456789 9876543210987654321	d:1234567890123456789	coerce	d:9876543210987654321	["0.9876543210987654321e19", "0.1234567890123456789e19"]
BigDecimal#hash same 1234567890123456789 9876543210987654321	d:1234567890123456789	@samehash	d:9876543210987654321	false
BigDecimal#+ arith 0.000001 1000000	d:0.000001	@arith	d:1000000	["0.1000000000001e7", "-0.999999999999e6", "0.1e1", "0.1e-11"]
BigDecimal#<=> cmp 0.000001 1000000	d:0.000001	@cmp	d:1000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 0.000001 1000000	d:0.000001	@modops	d:1000000	["0.1e-5", "0.1e-5", "0.1e-5", [0, "0.1e-5"], 0, "0.1e-11"]
BigDecimal#coerce 0.000001 1000000	d:0.000001	coerce	d:1000000	["0.1e7", "0.1e-5"]
BigDecimal#hash same 0.000001 1000000	d:0.000001	@samehash	d:1000000	false
BigDecimal#+ arith 99999999999999999999 0.00000000000000000001	d:99999999999999999999	@arith	d:0.00000000000000000001	["0.9999999999999999999900000000000000000001e20", "0.9999999999999999999899999999999999999999e20", "0.99999999999999999999e0", "0.99999999999999999999e40"]
BigDecimal#<=> cmp 99999999999999999999 0.00000000000000000001	d:99999999999999999999	@cmp	d:0.00000000000000000001	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 99999999999999999999 0.00000000000000000001	d:99999999999999999999	@modops	d:0.00000000000000000001	["0.0", "0.0", "0.0", [9999999999999999999900000000000000000000, "0.0"], 9999999999999999999900000000000000000000, "0.99999999999999999999e40"]
BigDecimal#coerce 99999999999999999999 0.00000000000000000001	d:99999999999999999999	coerce	d:0.00000000000000000001	["0.1e-19", "0.99999999999999999999e20"]
BigDecimal#hash same 99999999999999999999 0.00000000000000000001	d:99999999999999999999	@samehash	d:0.00000000000000000001	false
BigDecimal#+ arith 1.0000000000000000000000000001 3	d:1.0000000000000000000000000001	@arith	d:3	["0.40000000000000000000000000001e1", "-0.19999999999999999999999999999e1", "0.30000000000000000000000000003e1", "0.333333333333333333333333333366666666666666667e0"]
BigDecimal#<=> cmp 1.0000000000000000000000000001 3	d:1.0000000000000000000000000001	@cmp	d:3	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1.0000000000000000000000000001 3	d:1.0000000000000000000000000001	@modops	d:3	["0.10000000000000000000000000001e1", "0.10000000000000000000000000001e1", "0.10000000000000000000000000001e1", [0, "0.10000000000000000000000000001e1"], 0, "0.333333333333333333333333333366666666666666667e0"]
BigDecimal#coerce 1.0000000000000000000000000001 3	d:1.0000000000000000000000000001	coerce	d:3	["0.3e1", "0.10000000000000000000000000001e1"]
BigDecimal#hash same 1.0000000000000000000000000001 3	d:1.0000000000000000000000000001	@samehash	d:3	false
BigDecimal#+ arith 22 7	d:22	@arith	d:7	["0.29e2", "0.15e2", "0.154e3", "0.31428571428571428571428571428571e1"]
BigDecimal#<=> cmp 22 7	d:22	@cmp	d:7	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 22 7	d:22	@modops	d:7	["0.1e1", "0.1e1", "0.1e1", [3, "0.1e1"], 3, "0.31428571428571428571428571428571e1"]
BigDecimal#coerce 22 7	d:22	coerce	d:7	["0.7e1", "0.22e2"]
BigDecimal#hash same 22 7	d:22	@samehash	d:7	false
BigDecimal#+ arith 355 113	d:355	@arith	d:113	["0.468e3", "0.242e3", "0.40115e5", "0.31415929203539823008849557522124e1"]
BigDecimal#<=> cmp 355 113	d:355	@cmp	d:113	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 355 113	d:355	@modops	d:113	["0.16e2", "0.16e2", "0.16e2", [3, "0.16e2"], 3, "0.31415929203539823008849557522124e1"]
BigDecimal#coerce 355 113	d:355	coerce	d:113	["0.113e3", "0.355e3"]
BigDecimal#hash same 355 113	d:355	@samehash	d:113	false
BigDecimal#+ arith 1 7	d:1	@arith	d:7	["0.8e1", "-0.6e1", "0.7e1", "0.14285714285714285714285714285714e0"]
BigDecimal#<=> cmp 1 7	d:1	@cmp	d:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1 7	d:1	@modops	d:7	["0.1e1", "0.1e1", "0.1e1", [0, "0.1e1"], 0, "0.14285714285714285714285714285714e0"]
BigDecimal#coerce 1 7	d:1	coerce	d:7	["0.7e1", "0.1e1"]
BigDecimal#hash same 1 7	d:1	@samehash	d:7	false
BigDecimal#+ arith 1 9	d:1	@arith	d:9	["0.1e2", "-0.8e1", "0.9e1", "0.11111111111111111111111111111111e0"]
BigDecimal#<=> cmp 1 9	d:1	@cmp	d:9	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1 9	d:1	@modops	d:9	["0.1e1", "0.1e1", "0.1e1", [0, "0.1e1"], 0, "0.11111111111111111111111111111111e0"]
BigDecimal#coerce 1 9	d:1	coerce	d:9	["0.9e1", "0.1e1"]
BigDecimal#hash same 1 9	d:1	@samehash	d:9	false
BigDecimal#+ arith 1 81	d:1	@arith	d:81	["0.82e2", "-0.8e2", "0.81e2", "0.12345679012345679012345679012346e-1"]
BigDecimal#<=> cmp 1 81	d:1	@cmp	d:81	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1 81	d:1	@modops	d:81	["0.1e1", "0.1e1", "0.1e1", [0, "0.1e1"], 0, "0.12345679012345679012345679012346e-1"]
BigDecimal#coerce 1 81	d:1	coerce	d:81	["0.81e2", "0.1e1"]
BigDecimal#hash same 1 81	d:1	@samehash	d:81	false
BigDecimal#+ arith 12345678901234567890 3	d:12345678901234567890	@arith	d:3	["0.12345678901234567893e20", "0.12345678901234567887e20", "0.3703703670370370367e20", "0.411522630041152263e19"]
BigDecimal#<=> cmp 12345678901234567890 3	d:12345678901234567890	@cmp	d:3	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 12345678901234567890 3	d:12345678901234567890	@modops	d:3	["0.0", "0.0", "0.0", [4115226300411522630, "0.0"], 4115226300411522630, "0.411522630041152263e19"]
BigDecimal#coerce 12345678901234567890 3	d:12345678901234567890	coerce	d:3	["0.3e1", "0.1234567890123456789e20"]
BigDecimal#hash same 12345678901234567890 3	d:12345678901234567890	@samehash	d:3	false
BigDecimal#+ arith 5 1e30	d:5	@arith	d:1e30	["0.1000000000000000000000000000005e31", "-0.999999999999999999999999999995e30", "0.5e31", "0.5e-29"]
BigDecimal#<=> cmp 5 1e30	d:5	@cmp	d:1e30	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 5 1e30	d:5	@modops	d:1e30	["0.5e1", "0.5e1", "0.5e1", [0, "0.5e1"], 0, "0.5e-29"]
BigDecimal#coerce 5 1e30	d:5	coerce	d:1e30	["0.1e31", "0.5e1"]
BigDecimal#hash same 5 1e30	d:5	@samehash	d:1e30	false
BigDecimal#+ arith 1e-30 3	d:1e-30	@arith	d:3	["0.3000000000000000000000000000001e1", "-0.2999999999999999999999999999999e1", "0.3e-29", "0.3333333333333333333333333333333333333333333333e-30"]
BigDecimal#<=> cmp 1e-30 3	d:1e-30	@cmp	d:3	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 1e-30 3	d:1e-30	@modops	d:3	["0.1e-29", "0.1e-29", "0.1e-29", [0, "0.1e-29"], 0, "0.3333333333333333333333333333333333333333333333e-30"]
BigDecimal#coerce 1e-30 3	d:1e-30	coerce	d:3	["0.3e1", "0.1e-29"]
BigDecimal#hash same 1e-30 3	d:1e-30	@samehash	d:3	false
BigDecimal#+ arith NaN 1	d:NaN	@arith	d:1	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> cmp NaN 1	d:NaN	@cmp	d:1	[nil, false, false, false, false, false, false, false]
BigDecimal#% modops NaN 1	d:NaN	@modops	d:1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce NaN 1	d:NaN	coerce	d:1	["0.1e1", "NaN"]
BigDecimal#hash same NaN 1	d:NaN	@samehash	d:1	false
BigDecimal#+ arith 1 NaN	d:1	@arith	d:NaN	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> cmp 1 NaN	d:1	@cmp	d:NaN	[nil, false, false, false, false, false, false, false]
BigDecimal#% modops 1 NaN	d:1	@modops	d:NaN	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce 1 NaN	d:1	coerce	d:NaN	["NaN", "0.1e1"]
BigDecimal#hash same 1 NaN	d:1	@samehash	d:NaN	false
BigDecimal#+ arith NaN NaN	d:NaN	@arith	d:NaN	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> cmp NaN NaN	d:NaN	@cmp	d:NaN	[nil, false, false, false, false, false, false, false]
BigDecimal#% modops NaN NaN	d:NaN	@modops	d:NaN	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce NaN NaN	d:NaN	coerce	d:NaN	["NaN", "NaN"]
BigDecimal#hash same NaN NaN	d:NaN	@samehash	d:NaN	true
BigDecimal#+ arith Infinity 1	d:Infinity	@arith	d:1	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> cmp Infinity 1	d:Infinity	@cmp	d:1	[1, false, false, false, false, false, true, true]
BigDecimal#% modops Infinity 1	d:Infinity	@modops	d:1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce Infinity 1	d:Infinity	coerce	d:1	["0.1e1", "Infinity"]
BigDecimal#hash same Infinity 1	d:Infinity	@samehash	d:1	false
BigDecimal#+ arith 1 Infinity	d:1	@arith	d:Infinity	["Infinity", "-Infinity", "Infinity", "0.0"]
BigDecimal#<=> cmp 1 Infinity	d:1	@cmp	d:Infinity	[-1, false, false, false, true, true, false, false]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#% modops 1 Infinity	d:1	@modops	d:Infinity	["0.1e1", "0.1e1", "0.1e1", [0, "0.1e1"], 0, "0.0"]
BigDecimal#coerce 1 Infinity	d:1	coerce	d:Infinity	["Infinity", "0.1e1"]
BigDecimal#hash same 1 Infinity	d:1	@samehash	d:Infinity	false
BigDecimal#+ arith -Infinity 1	d:-Infinity	@arith	d:1	["-Infinity", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#<=> cmp -Infinity 1	d:-Infinity	@cmp	d:1	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops -Infinity 1	d:-Infinity	@modops	d:1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "-Infinity"]
BigDecimal#coerce -Infinity 1	d:-Infinity	coerce	d:1	["0.1e1", "-Infinity"]
BigDecimal#hash same -Infinity 1	d:-Infinity	@samehash	d:1	false
BigDecimal#+ arith 1 -Infinity	d:1	@arith	d:-Infinity	["-Infinity", "Infinity", "-Infinity", "-0.0"]
BigDecimal#<=> cmp 1 -Infinity	d:1	@cmp	d:-Infinity	[1, false, false, false, false, false, true, true]
BigDecimal#% modops 1 -Infinity	d:1	@modops	d:-Infinity	["-Infinity", "-Infinity", "0.1e1", [-1, "-Infinity"], -1, "-0.0"]
BigDecimal#coerce 1 -Infinity	d:1	coerce	d:-Infinity	["-Infinity", "0.1e1"]
BigDecimal#hash same 1 -Infinity	d:1	@samehash	d:-Infinity	false
BigDecimal#+ arith Infinity Infinity	d:Infinity	@arith	d:Infinity	["Infinity", "NaN", "Infinity", "NaN"]
BigDecimal#<=> cmp Infinity Infinity	d:Infinity	@cmp	d:Infinity	[0, true, true, true, false, true, false, true]
BigDecimal#% modops Infinity Infinity	d:Infinity	@modops	d:Infinity	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce Infinity Infinity	d:Infinity	coerce	d:Infinity	["Infinity", "Infinity"]
BigDecimal#hash same Infinity Infinity	d:Infinity	@samehash	d:Infinity	true
BigDecimal#+ arith Infinity -Infinity	d:Infinity	@arith	d:-Infinity	["NaN", "Infinity", "-Infinity", "NaN"]
BigDecimal#<=> cmp Infinity -Infinity	d:Infinity	@cmp	d:-Infinity	[1, false, false, false, false, false, true, true]
BigDecimal#% modops Infinity -Infinity	d:Infinity	@modops	d:-Infinity	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce Infinity -Infinity	d:Infinity	coerce	d:-Infinity	["-Infinity", "Infinity"]
BigDecimal#hash same Infinity -Infinity	d:Infinity	@samehash	d:-Infinity	false
BigDecimal#+ arith -Infinity -Infinity	d:-Infinity	@arith	d:-Infinity	["-Infinity", "NaN", "Infinity", "NaN"]
BigDecimal#<=> cmp -Infinity -Infinity	d:-Infinity	@cmp	d:-Infinity	[0, true, true, true, false, true, false, true]
BigDecimal#% modops -Infinity -Infinity	d:-Infinity	@modops	d:-Infinity	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce -Infinity -Infinity	d:-Infinity	coerce	d:-Infinity	["-Infinity", "-Infinity"]
BigDecimal#hash same -Infinity -Infinity	d:-Infinity	@samehash	d:-Infinity	true
BigDecimal#+ arith Infinity 0	d:Infinity	@arith	d:0	["Infinity", "Infinity", "NaN", "Infinity"]
BigDecimal#<=> cmp Infinity 0	d:Infinity	@cmp	d:0	[1, false, false, false, false, false, true, true]
BigDecimal#% modops Infinity 0	d:Infinity	@modops	d:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce Infinity 0	d:Infinity	coerce	d:0	["0.0", "Infinity"]
BigDecimal#hash same Infinity 0	d:Infinity	@samehash	d:0	false
BigDecimal#+ arith 0 Infinity	d:0	@arith	d:Infinity	["Infinity", "-Infinity", "NaN", "0.0"]
BigDecimal#<=> cmp 0 Infinity	d:0	@cmp	d:Infinity	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops 0 Infinity	d:0	@modops	d:Infinity	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce 0 Infinity	d:0	coerce	d:Infinity	["Infinity", "0.0"]
BigDecimal#hash same 0 Infinity	d:0	@samehash	d:Infinity	false
BigDecimal#+ arith -Infinity 0	d:-Infinity	@arith	d:0	["-Infinity", "-Infinity", "NaN", "-Infinity"]
BigDecimal#<=> cmp -Infinity 0	d:-Infinity	@cmp	d:0	[-1, false, false, false, true, true, false, false]
BigDecimal#% modops -Infinity 0	d:-Infinity	@modops	d:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "-Infinity"]
BigDecimal#coerce -Infinity 0	d:-Infinity	coerce	d:0	["0.0", "-Infinity"]
BigDecimal#hash same -Infinity 0	d:-Infinity	@samehash	d:0	false
BigDecimal#+ arith NaN Infinity	d:NaN	@arith	d:Infinity	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> cmp NaN Infinity	d:NaN	@cmp	d:Infinity	[nil, false, false, false, false, false, false, false]
BigDecimal#% modops NaN Infinity	d:NaN	@modops	d:Infinity	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce NaN Infinity	d:NaN	coerce	d:Infinity	["Infinity", "NaN"]
BigDecimal#hash same NaN Infinity	d:NaN	@samehash	d:Infinity	false
BigDecimal#+ arith 0 NaN	d:0	@arith	d:NaN	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> cmp 0 NaN	d:0	@cmp	d:NaN	[nil, false, false, false, false, false, false, false]
BigDecimal#% modops 0 NaN	d:0	@modops	d:NaN	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce 0 NaN	d:0	coerce	d:NaN	["NaN", "0.0"]
BigDecimal#hash same 0 NaN	d:0	@samehash	d:NaN	false
BigDecimal#+ 1.5 2	d:1.5	+	d:2	"0.35e1"
BigDecimal#+ -7 2	d:-7	+	d:2	"-0.5e1"
BigDecimal#+ 0 3	d:0	+	d:3	"0.3e1"
BigDecimal#+ 1 0	d:1	+	d:0	"0.1e1"
BigDecimal#+ NaN 1	d:NaN	+	d:1	"NaN"
BigDecimal#+ Infinity 2	d:Infinity	+	d:2	"Infinity"
BigDecimal#+ 1e20 3	d:1e20	+	d:3	"0.100000000000000000003e21"
BigDecimal#- 1.5 2	d:1.5	-	d:2	"-0.5e0"
BigDecimal#- -7 2	d:-7	-	d:2	"-0.9e1"
BigDecimal#- 0 3	d:0	-	d:3	"-0.3e1"
BigDecimal#- 1 0	d:1	-	d:0	"0.1e1"
BigDecimal#- NaN 1	d:NaN	-	d:1	"NaN"
BigDecimal#- Infinity 2	d:Infinity	-	d:2	"Infinity"
BigDecimal#- 1e20 3	d:1e20	-	d:3	"0.99999999999999999997e20"
BigDecimal#* 1.5 2	d:1.5	*	d:2	"0.3e1"
BigDecimal#* -7 2	d:-7	*	d:2	"-0.14e2"
BigDecimal#* 0 3	d:0	*	d:3	"0.0"
BigDecimal#* 1 0	d:1	*	d:0	"0.0"
BigDecimal#* NaN 1	d:NaN	*	d:1	"NaN"
BigDecimal#* Infinity 2	d:Infinity	*	d:2	"Infinity"
BigDecimal#* 1e20 3	d:1e20	*	d:3	"0.3e21"
BigDecimal#/ 1.5 2	d:1.5	/	d:2	"0.75e0"
BigDecimal#/ -7 2	d:-7	/	d:2	"-0.35e1"
BigDecimal#/ 0 3	d:0	/	d:3	"0.0"
BigDecimal#/ 1 0	d:1	/	d:0	"Infinity"
BigDecimal#/ NaN 1	d:NaN	/	d:1	"NaN"
BigDecimal#/ Infinity 2	d:Infinity	/	d:2	"Infinity"
BigDecimal#/ 1e20 3	d:1e20	/	d:3	"0.3333333333333333333333333333333333333e20"
BigDecimal#% 1.5 2	d:1.5	%	d:2	"0.15e1"
BigDecimal#% -7 2	d:-7	%	d:2	"0.1e1"
BigDecimal#% 0 3	d:0	%	d:3	"0.0"
BigDecimal#% 1 0	d:1	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#% NaN 1	d:NaN	%	d:1	"NaN"
BigDecimal#% Infinity 2	d:Infinity	%	d:2	"NaN"
BigDecimal#% 1e20 3	d:1e20	%	d:3	"0.1e1"
BigDecimal#modulo 1.5 2	d:1.5	modulo	d:2	"0.15e1"
BigDecimal#modulo -7 2	d:-7	modulo	d:2	"0.1e1"
BigDecimal#modulo 0 3	d:0	modulo	d:3	"0.0"
BigDecimal#modulo 1 0	d:1	modulo	d:0	!ZeroDivisionError: divided by 0
BigDecimal#modulo NaN 1	d:NaN	modulo	d:1	"NaN"
BigDecimal#modulo Infinity 2	d:Infinity	modulo	d:2	"NaN"
BigDecimal#modulo 1e20 3	d:1e20	modulo	d:3	"0.1e1"
BigDecimal#remainder 1.5 2	d:1.5	remainder	d:2	"0.15e1"
BigDecimal#remainder -7 2	d:-7	remainder	d:2	"-0.1e1"
BigDecimal#remainder 0 3	d:0	remainder	d:3	"0.0"
BigDecimal#remainder 1 0	d:1	remainder	d:0	!ZeroDivisionError: divided by 0
BigDecimal#remainder NaN 1	d:NaN	remainder	d:1	"NaN"
BigDecimal#remainder Infinity 2	d:Infinity	remainder	d:2	"NaN"
BigDecimal#remainder 1e20 3	d:1e20	remainder	d:3	"0.1e1"
BigDecimal#divmod 1.5 2	d:1.5	divmod	d:2	[0, "0.15e1"]
BigDecimal#divmod -7 2	d:-7	divmod	d:2	[-4, "0.1e1"]
BigDecimal#divmod 0 3	d:0	divmod	d:3	[0, "0.0"]
BigDecimal#divmod 1 0	d:1	divmod	d:0	!ZeroDivisionError: divided by 0
BigDecimal#divmod NaN 1	d:NaN	divmod	d:1	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#divmod Infinity 2	d:Infinity	divmod	d:2	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#divmod 1e20 3	d:1e20	divmod	d:3	[33333333333333333333, "0.1e1"]
BigDecimal#div 1.5 2	d:1.5	div	d:2	0
BigDecimal#div -7 2	d:-7	div	d:2	-4
BigDecimal#div 0 3	d:0	div	d:3	0
BigDecimal#div 1 0	d:1	div	d:0	!ZeroDivisionError: divided by 0
BigDecimal#div NaN 1	d:NaN	div	d:1	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#div Infinity 2	d:Infinity	div	d:2	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#div 1e20 3	d:1e20	div	d:3	33333333333333333333
BigDecimal#quo 1.5 2	d:1.5	quo	d:2	"0.75e0"
BigDecimal#quo -7 2	d:-7	quo	d:2	"-0.35e1"
BigDecimal#quo 0 3	d:0	quo	d:3	"0.0"
BigDecimal#quo 1 0	d:1	quo	d:0	"Infinity"
BigDecimal#quo NaN 1	d:NaN	quo	d:1	"NaN"
BigDecimal#quo Infinity 2	d:Infinity	quo	d:2	"Infinity"
BigDecimal#quo 1e20 3	d:1e20	quo	d:3	"0.3333333333333333333333333333333333333e20"
BigDecimal#<=> 1.5 2	d:1.5	<=>	d:2	-1
BigDecimal#<=> -7 2	d:-7	<=>	d:2	-1
BigDecimal#<=> 0 3	d:0	<=>	d:3	-1
BigDecimal#<=> 1 0	d:1	<=>	d:0	1
BigDecimal#<=> NaN 1	d:NaN	<=>	d:1	nil
BigDecimal#<=> Infinity 2	d:Infinity	<=>	d:2	1
BigDecimal#<=> 1e20 3	d:1e20	<=>	d:3	1
BigDecimal#== 1.5 2	d:1.5	==	d:2	false
BigDecimal#== -7 2	d:-7	==	d:2	false
BigDecimal#== 0 3	d:0	==	d:3	false
BigDecimal#== 1 0	d:1	==	d:0	false
BigDecimal#== NaN 1	d:NaN	==	d:1	false
BigDecimal#== Infinity 2	d:Infinity	==	d:2	false
BigDecimal#== 1e20 3	d:1e20	==	d:3	false
BigDecimal#=== 1.5 2	d:1.5	===	d:2	false
BigDecimal#=== -7 2	d:-7	===	d:2	false
BigDecimal#=== 0 3	d:0	===	d:3	false
BigDecimal#=== 1 0	d:1	===	d:0	false
BigDecimal#=== NaN 1	d:NaN	===	d:1	false
BigDecimal#=== Infinity 2	d:Infinity	===	d:2	false
BigDecimal#=== 1e20 3	d:1e20	===	d:3	false
BigDecimal#eql? 1.5 2	d:1.5	eql?	d:2	false
BigDecimal#eql? -7 2	d:-7	eql?	d:2	false
BigDecimal#eql? 0 3	d:0	eql?	d:3	false
BigDecimal#eql? 1 0	d:1	eql?	d:0	false
BigDecimal#eql? NaN 1	d:NaN	eql?	d:1	false
BigDecimal#eql? Infinity 2	d:Infinity	eql?	d:2	false
BigDecimal#eql? 1e20 3	d:1e20	eql?	d:3	false
BigDecimal#< 1.5 2	d:1.5	<	d:2	true
BigDecimal#< -7 2	d:-7	<	d:2	true
BigDecimal#< 0 3	d:0	<	d:3	true
BigDecimal#< 1 0	d:1	<	d:0	false
BigDecimal#< NaN 1	d:NaN	<	d:1	false
BigDecimal#< Infinity 2	d:Infinity	<	d:2	false
BigDecimal#< 1e20 3	d:1e20	<	d:3	false
BigDecimal#<= 1.5 2	d:1.5	<=	d:2	true
BigDecimal#<= -7 2	d:-7	<=	d:2	true
BigDecimal#<= 0 3	d:0	<=	d:3	true
BigDecimal#<= 1 0	d:1	<=	d:0	false
BigDecimal#<= NaN 1	d:NaN	<=	d:1	false
BigDecimal#<= Infinity 2	d:Infinity	<=	d:2	false
BigDecimal#<= 1e20 3	d:1e20	<=	d:3	false
BigDecimal#> 1.5 2	d:1.5	>	d:2	false
BigDecimal#> -7 2	d:-7	>	d:2	false
BigDecimal#> 0 3	d:0	>	d:3	false
BigDecimal#> 1 0	d:1	>	d:0	true
BigDecimal#> NaN 1	d:NaN	>	d:1	false
BigDecimal#> Infinity 2	d:Infinity	>	d:2	true
BigDecimal#> 1e20 3	d:1e20	>	d:3	true
BigDecimal#>= 1.5 2	d:1.5	>=	d:2	false
BigDecimal#>= -7 2	d:-7	>=	d:2	false
BigDecimal#>= 0 3	d:0	>=	d:3	false
BigDecimal#>= 1 0	d:1	>=	d:0	true
BigDecimal#>= NaN 1	d:NaN	>=	d:1	false
BigDecimal#>= Infinity 2	d:Infinity	>=	d:2	true
BigDecimal#>= 1e20 3	d:1e20	>=	d:3	true
BigDecimal#+ mixed 1.5 i:1	d:1.5	@arith	i:1	["0.25e1", "0.5e0", "0.15e1", "0.15e1"]
BigDecimal#<=> mixed 1.5 i:1	d:1.5	@cmp	i:1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 i:1	d:1.5	@modops	i:1	["0.5e0", "0.5e0", "0.5e0", [1, "0.5e0"], 1, "0.15e1"]
BigDecimal#coerce mixed 1.5 i:1	d:1.5	coerce	i:1	["0.1e1", "0.15e1"]
BigDecimal#+ mixed 1.5 i:-2	d:1.5	@arith	i:-2	["-0.5e0", "0.35e1", "-0.3e1", "-0.75e0"]
BigDecimal#<=> mixed 1.5 i:-2	d:1.5	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 i:-2	d:1.5	@modops	i:-2	["-0.5e0", "-0.5e0", "0.15e1", [-1, "-0.5e0"], -1, "-0.75e0"]
BigDecimal#coerce mixed 1.5 i:-2	d:1.5	coerce	i:-2	["-0.2e1", "0.15e1"]
BigDecimal#+ mixed 1.5 i:0	d:1.5	@arith	i:0	["0.15e1", "0.15e1", "0.0", "Infinity"]
BigDecimal#<=> mixed 1.5 i:0	d:1.5	@cmp	i:0	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 i:0	d:1.5	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce mixed 1.5 i:0	d:1.5	coerce	i:0	["0.0", "0.15e1"]
BigDecimal#+ mixed 1.5 i:7	d:1.5	@arith	i:7	["0.85e1", "-0.55e1", "0.105e2", "0.21428571428571428571428571428571e0"]
BigDecimal#<=> mixed 1.5 i:7	d:1.5	@cmp	i:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 i:7	d:1.5	@modops	i:7	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.21428571428571428571428571428571e0"]
BigDecimal#coerce mixed 1.5 i:7	d:1.5	coerce	i:7	["0.7e1", "0.15e1"]
BigDecimal#+ mixed 1.5 f:2.5	d:1.5	@arith	f:2.5	["0.4e1", "-0.1e1", "0.375e1", "0.6e0"]
BigDecimal#<=> mixed 1.5 f:2.5	d:1.5	@cmp	f:2.5	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 f:2.5	d:1.5	@modops	f:2.5	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.6e0"]
BigDecimal#coerce mixed 1.5 f:2.5	d:1.5	coerce	f:2.5	["0.25e1", "0.15e1"]
BigDecimal#+ mixed 1.5 f:-0.5	d:1.5	@arith	f:-0.5	["0.1e1", "0.2e1", "-0.75e0", "-0.3e1"]
BigDecimal#<=> mixed 1.5 f:-0.5	d:1.5	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 f:-0.5	d:1.5	@modops	f:-0.5	["0.0", "0.0", "0.0", [-3, "0.0"], -3, "-0.3e1"]
BigDecimal#coerce mixed 1.5 f:-0.5	d:1.5	coerce	f:-0.5	["-0.5e0", "0.15e1"]
BigDecimal#+ mixed 1.5 f:0.1	d:1.5	@arith	f:0.1	["0.16e1", "0.14e1", "0.15e0", "0.15e2"]
BigDecimal#<=> mixed 1.5 f:0.1	d:1.5	@cmp	f:0.1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 f:0.1	d:1.5	@modops	f:0.1	["0.0", "0.0", "0.0", [15, "0.0"], 15, "0.15e2"]
BigDecimal#coerce mixed 1.5 f:0.1	d:1.5	coerce	f:0.1	["0.1e0", "0.15e1"]
BigDecimal#+ mixed 1.5 f:1e-3	d:1.5	@arith	f:1e-3	["0.1501e1", "0.1499e1", "0.15e-2", "0.15e4"]
BigDecimal#<=> mixed 1.5 f:1e-3	d:1.5	@cmp	f:1e-3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 f:1e-3	d:1.5	@modops	f:1e-3	["0.0", "0.0", "0.0", [1500, "0.0"], 1500, "0.15e4"]
BigDecimal#coerce mixed 1.5 f:1e-3	d:1.5	coerce	f:1e-3	["0.1e-2", "0.15e1"]
BigDecimal#+ mixed 1.5 r:1/3	d:1.5	@arith	r:1/3	["0.183333333333333333333333333333333e1", "0.116666666666666666666666666666667e1", "0.499999999999999999999999999999995e0", "0.4500000000000000000000000000000045e1"]
BigDecimal#<=> mixed 1.5 r:1/3	d:1.5	@cmp	r:1/3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 r:1/3	d:1.5	@modops	r:1/3	["0.16666666666666666666666666666668e0", "0.16666666666666666666666666666668e0", "0.16666666666666666666666666666668e0", [4, "0.16666666666666666666666666666668e0"], 4, "0.4500000000000000000000000000000045e1"]
BigDecimal#coerce mixed 1.5 r:1/3	d:1.5	coerce	r:1/3	["0.33333333333333333333333333333333e0", "0.15e1"]
BigDecimal#+ mixed 1.5 r:-5/2	d:1.5	@arith	r:-5/2	["-0.1e1", "0.4e1", "-0.375e1", "-0.6e0"]
BigDecimal#<=> mixed 1.5 r:-5/2	d:1.5	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 r:-5/2	d:1.5	@modops	r:-5/2	["-0.1e1", "-0.1e1", "0.15e1", [-1, "-0.1e1"], -1, "-0.6e0"]
BigDecimal#coerce mixed 1.5 r:-5/2	d:1.5	coerce	r:-5/2	["-0.25e1", "0.15e1"]
BigDecimal#+ mixed 1.5 r:3/1	d:1.5	@arith	r:3/1	["0.45e1", "-0.15e1", "0.45e1", "0.5e0"]
BigDecimal#<=> mixed 1.5 r:3/1	d:1.5	@cmp	r:3/1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 r:3/1	d:1.5	@modops	r:3/1	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.5e0"]
BigDecimal#coerce mixed 1.5 r:3/1	d:1.5	coerce	r:3/1	["0.3e1", "0.15e1"]
BigDecimal#+ mixed 1.5 i:1000000000000000000000000000000	d:1.5	@arith	i:1000000000000000000000000000000	["0.10000000000000000000000000000015e31", "-0.9999999999999999999999999999985e30", "0.15e31", "0.15e-29"]
BigDecimal#<=> mixed 1.5 i:1000000000000000000000000000000	d:1.5	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 i:1000000000000000000000000000000	d:1.5	@modops	i:1000000000000000000000000000000	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.15e-29"]
BigDecimal#coerce mixed 1.5 i:1000000000000000000000000000000	d:1.5	coerce	i:1000000000000000000000000000000	["0.1e31", "0.15e1"]
BigDecimal#+ mixed 1.5 i:-1000000000000000000000000000000	d:1.5	@arith	i:-1000000000000000000000000000000	["-0.9999999999999999999999999999985e30", "0.10000000000000000000000000000015e31", "-0.15e31", "-0.15e-29"]
BigDecimal#<=> mixed 1.5 i:-1000000000000000000000000000000	d:1.5	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1.5 i:-1000000000000000000000000000000	d:1.5	@modops	i:-1000000000000000000000000000000	["-0.9999999999999999999999999999985e30", "-0.9999999999999999999999999999985e30", "0.15e1", [-1, "-0.9999999999999999999999999999985e30"], -1, "-0.15e-29"]
BigDecimal#coerce mixed 1.5 i:-1000000000000000000000000000000	d:1.5	coerce	i:-1000000000000000000000000000000	["-0.1e31", "0.15e1"]
BigDecimal#+ mixed 1.5 f:1e20	d:1.5	@arith	f:1e20	["0.1000000000000000000015e21", "-0.999999999999999999985e20", "0.15e21", "0.15e-19"]
BigDecimal#<=> mixed 1.5 f:1e20	d:1.5	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 f:1e20	d:1.5	@modops	f:1e20	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.15e-19"]
BigDecimal#coerce mixed 1.5 f:1e20	d:1.5	coerce	f:1e20	["0.1e21", "0.15e1"]
BigDecimal#+ mixed 1.5 i:1180591620717411303424	d:1.5	@arith	i:1180591620717411303424	["0.11805916207174113034255e22", "-0.11805916207174113034225e22", "0.1770887431076116955136e22", "0.12705494208814505086024837510194629431e-20"]
BigDecimal#<=> mixed 1.5 i:1180591620717411303424	d:1.5	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 i:1180591620717411303424	d:1.5	@modops	i:1180591620717411303424	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.12705494208814505086024837510194629431e-20"]
BigDecimal#coerce mixed 1.5 i:1180591620717411303424	d:1.5	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "0.15e1"]
BigDecimal#+ mixed 1.5 f:inf	d:1.5	@arith	f:inf	["Infinity", "-Infinity", "Infinity", "0.0"]
BigDecimal#<=> mixed 1.5 f:inf	d:1.5	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1.5 f:inf	d:1.5	@modops	f:inf	["0.15e1", "0.15e1", "0.15e1", [0, "0.15e1"], 0, "0.0"]
BigDecimal#coerce mixed 1.5 f:inf	d:1.5	coerce	f:inf	["Infinity", "0.15e1"]
BigDecimal#+ mixed 1.5 f:nan	d:1.5	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed 1.5 f:nan	d:1.5	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed 1.5 f:nan	d:1.5	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed 1.5 f:nan	d:1.5	coerce	f:nan	["NaN", "0.15e1"]
BigDecimal#+ mixed -2.5 i:1	d:-2.5	@arith	i:1	["-0.15e1", "-0.35e1", "-0.25e1", "-0.25e1"]
BigDecimal#<=> mixed -2.5 i:1	d:-2.5	@cmp	i:1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 i:1	d:-2.5	@modops	i:1	["0.5e0", "0.5e0", "-0.5e0", [-3, "0.5e0"], -3, "-0.25e1"]
BigDecimal#coerce mixed -2.5 i:1	d:-2.5	coerce	i:1	["0.1e1", "-0.25e1"]
BigDecimal#+ mixed -2.5 i:-2	d:-2.5	@arith	i:-2	["-0.45e1", "-0.5e0", "0.5e1", "0.125e1"]
BigDecimal#<=> mixed -2.5 i:-2	d:-2.5	@cmp	i:-2	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 i:-2	d:-2.5	@modops	i:-2	["-0.5e0", "-0.5e0", "-0.5e0", [1, "-0.5e0"], 1, "0.125e1"]
BigDecimal#coerce mixed -2.5 i:-2	d:-2.5	coerce	i:-2	["-0.2e1", "-0.25e1"]
BigDecimal#+ mixed -2.5 i:0	d:-2.5	@arith	i:0	["-0.25e1", "-0.25e1", "-0.0", "-Infinity"]
BigDecimal#<=> mixed -2.5 i:0	d:-2.5	@cmp	i:0	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 i:0	d:-2.5	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "-Infinity"]
BigDecimal#coerce mixed -2.5 i:0	d:-2.5	coerce	i:0	["0.0", "-0.25e1"]
BigDecimal#+ mixed -2.5 i:7	d:-2.5	@arith	i:7	["0.45e1", "-0.95e1", "-0.175e2", "-0.35714285714285714285714285714286e0"]
BigDecimal#<=> mixed -2.5 i:7	d:-2.5	@cmp	i:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 i:7	d:-2.5	@modops	i:7	["0.45e1", "0.45e1", "-0.25e1", [-1, "0.45e1"], -1, "-0.35714285714285714285714285714286e0"]
BigDecimal#coerce mixed -2.5 i:7	d:-2.5	coerce	i:7	["0.7e1", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:2.5	d:-2.5	@arith	f:2.5	["0.0", "-0.5e1", "-0.625e1", "-0.1e1"]
BigDecimal#<=> mixed -2.5 f:2.5	d:-2.5	@cmp	f:2.5	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 f:2.5	d:-2.5	@modops	f:2.5	["0.0", "0.0", "0.0", [-1, "0.0"], -1, "-0.1e1"]
BigDecimal#coerce mixed -2.5 f:2.5	d:-2.5	coerce	f:2.5	["0.25e1", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:-0.5	d:-2.5	@arith	f:-0.5	["-0.3e1", "-0.2e1", "0.125e1", "0.5e1"]
BigDecimal#<=> mixed -2.5 f:-0.5	d:-2.5	@cmp	f:-0.5	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 f:-0.5	d:-2.5	@modops	f:-0.5	["0.0", "0.0", "0.0", [5, "0.0"], 5, "0.5e1"]
BigDecimal#coerce mixed -2.5 f:-0.5	d:-2.5	coerce	f:-0.5	["-0.5e0", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:0.1	d:-2.5	@arith	f:0.1	["-0.24e1", "-0.26e1", "-0.25e0", "-0.25e2"]
BigDecimal#<=> mixed -2.5 f:0.1	d:-2.5	@cmp	f:0.1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 f:0.1	d:-2.5	@modops	f:0.1	["0.0", "0.0", "0.0", [-25, "0.0"], -25, "-0.25e2"]
BigDecimal#coerce mixed -2.5 f:0.1	d:-2.5	coerce	f:0.1	["0.1e0", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:1e-3	d:-2.5	@arith	f:1e-3	["-0.2499e1", "-0.2501e1", "-0.25e-2", "-0.25e4"]
BigDecimal#<=> mixed -2.5 f:1e-3	d:-2.5	@cmp	f:1e-3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 f:1e-3	d:-2.5	@modops	f:1e-3	["0.0", "0.0", "0.0", [-2500, "0.0"], -2500, "-0.25e4"]
BigDecimal#coerce mixed -2.5 f:1e-3	d:-2.5	coerce	f:1e-3	["0.1e-2", "-0.25e1"]
BigDecimal#+ mixed -2.5 r:1/3	d:-2.5	@arith	r:1/3	["-0.216666666666666666666666666666667e1", "-0.283333333333333333333333333333333e1", "-0.833333333333333333333333333333325e0", "-0.7500000000000000000000000000000075e1"]
BigDecimal#<=> mixed -2.5 r:1/3	d:-2.5	@cmp	r:1/3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 r:1/3	d:-2.5	@modops	r:1/3	["0.16666666666666666666666666666664e0", "0.16666666666666666666666666666664e0", "-0.16666666666666666666666666666669e0", [-8, "0.16666666666666666666666666666664e0"], -8, "-0.7500000000000000000000000000000075e1"]
BigDecimal#coerce mixed -2.5 r:1/3	d:-2.5	coerce	r:1/3	["0.33333333333333333333333333333333e0", "-0.25e1"]
BigDecimal#+ mixed -2.5 r:-5/2	d:-2.5	@arith	r:-5/2	["-0.5e1", "0.0", "0.625e1", "0.1e1"]
BigDecimal#<=> mixed -2.5 r:-5/2	d:-2.5	@cmp	r:-5/2	[0, true, true, true, false, true, false, true]
BigDecimal#% mixed -2.5 r:-5/2	d:-2.5	@modops	r:-5/2	["0.0", "0.0", "0.0", [1, "0.0"], 1, "0.1e1"]
BigDecimal#coerce mixed -2.5 r:-5/2	d:-2.5	coerce	r:-5/2	["-0.25e1", "-0.25e1"]
BigDecimal#+ mixed -2.5 r:3/1	d:-2.5	@arith	r:3/1	["0.5e0", "-0.55e1", "-0.75e1", "-0.83333333333333333333333333333333e0"]
BigDecimal#<=> mixed -2.5 r:3/1	d:-2.5	@cmp	r:3/1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 r:3/1	d:-2.5	@modops	r:3/1	["0.5e0", "0.5e0", "-0.25e1", [-1, "0.5e0"], -1, "-0.83333333333333333333333333333333e0"]
BigDecimal#coerce mixed -2.5 r:3/1	d:-2.5	coerce	r:3/1	["0.3e1", "-0.25e1"]
BigDecimal#+ mixed -2.5 i:1000000000000000000000000000000	d:-2.5	@arith	i:1000000000000000000000000000000	["0.9999999999999999999999999999975e30", "-0.10000000000000000000000000000025e31", "-0.25e31", "-0.25e-29"]
BigDecimal#<=> mixed -2.5 i:1000000000000000000000000000000	d:-2.5	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 i:1000000000000000000000000000000	d:-2.5	@modops	i:1000000000000000000000000000000	["0.9999999999999999999999999999975e30", "0.9999999999999999999999999999975e30", "-0.25e1", [-1, "0.9999999999999999999999999999975e30"], -1, "-0.25e-29"]
BigDecimal#coerce mixed -2.5 i:1000000000000000000000000000000	d:-2.5	coerce	i:1000000000000000000000000000000	["0.1e31", "-0.25e1"]
BigDecimal#+ mixed -2.5 i:-1000000000000000000000000000000	d:-2.5	@arith	i:-1000000000000000000000000000000	["-0.10000000000000000000000000000025e31", "0.9999999999999999999999999999975e30", "0.25e31", "0.25e-29"]
BigDecimal#<=> mixed -2.5 i:-1000000000000000000000000000000	d:-2.5	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed -2.5 i:-1000000000000000000000000000000	d:-2.5	@modops	i:-1000000000000000000000000000000	["-0.25e1", "-0.25e1", "-0.25e1", [0, "-0.25e1"], 0, "0.25e-29"]
BigDecimal#coerce mixed -2.5 i:-1000000000000000000000000000000	d:-2.5	coerce	i:-1000000000000000000000000000000	["-0.1e31", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:1e20	d:-2.5	@arith	f:1e20	["0.999999999999999999975e20", "-0.1000000000000000000025e21", "-0.25e21", "-0.25e-19"]
BigDecimal#<=> mixed -2.5 f:1e20	d:-2.5	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 f:1e20	d:-2.5	@modops	f:1e20	["0.999999999999999999975e20", "0.999999999999999999975e20", "-0.25e1", [-1, "0.999999999999999999975e20"], -1, "-0.25e-19"]
BigDecimal#coerce mixed -2.5 f:1e20	d:-2.5	coerce	f:1e20	["0.1e21", "-0.25e1"]
BigDecimal#+ mixed -2.5 i:1180591620717411303424	d:-2.5	@arith	i:1180591620717411303424	["0.11805916207174113034215e22", "-0.11805916207174113034265e22", "-0.295147905179352825856e22", "-0.21175823681357508476708062516991049051e-20"]
BigDecimal#<=> mixed -2.5 i:1180591620717411303424	d:-2.5	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 i:1180591620717411303424	d:-2.5	@modops	i:1180591620717411303424	["0.11805916207174113034215e22", "0.11805916207174113034215e22", "-0.25e1", [-1, "0.11805916207174113034215e22"], -1, "-0.21175823681357508476708062516991049051e-20"]
BigDecimal#coerce mixed -2.5 i:1180591620717411303424	d:-2.5	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:inf	d:-2.5	@arith	f:inf	["Infinity", "-Infinity", "-Infinity", "-0.0"]
BigDecimal#<=> mixed -2.5 f:inf	d:-2.5	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -2.5 f:inf	d:-2.5	@modops	f:inf	["Infinity", "Infinity", "-0.25e1", [-1, "Infinity"], -1, "-0.0"]
BigDecimal#coerce mixed -2.5 f:inf	d:-2.5	coerce	f:inf	["Infinity", "-0.25e1"]
BigDecimal#+ mixed -2.5 f:nan	d:-2.5	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed -2.5 f:nan	d:-2.5	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed -2.5 f:nan	d:-2.5	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed -2.5 f:nan	d:-2.5	coerce	f:nan	["NaN", "-0.25e1"]
BigDecimal#+ mixed 0 i:1	d:0	@arith	i:1	["0.1e1", "-0.1e1", "0.0", "0.0"]
BigDecimal#<=> mixed 0 i:1	d:0	@cmp	i:1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 i:1	d:0	@modops	i:1	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 i:1	d:0	coerce	i:1	["0.1e1", "0.0"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#+ mixed 0 i:-2	d:0	@arith	i:-2	["-0.2e1", "0.2e1", "-0.0", "-0.0"]
BigDecimal#<=> mixed 0 i:-2	d:0	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 0 i:-2	d:0	@modops	i:-2	["0.0", "0.0", "0.0", [0, "0.0"], 0, "-0.0"]
BigDecimal#coerce mixed 0 i:-2	d:0	coerce	i:-2	["-0.2e1", "0.0"]
BigDecimal#+ mixed 0 i:0	d:0	@arith	i:0	["0.0", "0.0", "0.0", "NaN"]
BigDecimal#<=> mixed 0 i:0	d:0	@cmp	i:0	[0, true, true, true, false, true, false, true]
BigDecimal#% mixed 0 i:0	d:0	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "NaN"]
BigDecimal#coerce mixed 0 i:0	d:0	coerce	i:0	["0.0", "0.0"]
BigDecimal#+ mixed 0 i:7	d:0	@arith	i:7	["0.7e1", "-0.7e1", "0.0", "0.0"]
BigDecimal#<=> mixed 0 i:7	d:0	@cmp	i:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 i:7	d:0	@modops	i:7	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 i:7	d:0	coerce	i:7	["0.7e1", "0.0"]
BigDecimal#+ mixed 0 f:2.5	d:0	@arith	f:2.5	["0.25e1", "-0.25e1", "0.0", "0.0"]
BigDecimal#<=> mixed 0 f:2.5	d:0	@cmp	f:2.5	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 f:2.5	d:0	@modops	f:2.5	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 f:2.5	d:0	coerce	f:2.5	["0.25e1", "0.0"]
BigDecimal#+ mixed 0 f:-0.5	d:0	@arith	f:-0.5	["-0.5e0", "0.5e0", "-0.0", "-0.0"]
BigDecimal#<=> mixed 0 f:-0.5	d:0	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 0 f:-0.5	d:0	@modops	f:-0.5	["0.0", "0.0", "0.0", [0, "0.0"], 0, "-0.0"]
BigDecimal#coerce mixed 0 f:-0.5	d:0	coerce	f:-0.5	["-0.5e0", "0.0"]
BigDecimal#+ mixed 0 f:0.1	d:0	@arith	f:0.1	["0.1e0", "-0.1e0", "0.0", "0.0"]
BigDecimal#<=> mixed 0 f:0.1	d:0	@cmp	f:0.1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 f:0.1	d:0	@modops	f:0.1	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 f:0.1	d:0	coerce	f:0.1	["0.1e0", "0.0"]
BigDecimal#+ mixed 0 f:1e-3	d:0	@arith	f:1e-3	["0.1e-2", "-0.1e-2", "0.0", "0.0"]
BigDecimal#<=> mixed 0 f:1e-3	d:0	@cmp	f:1e-3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 f:1e-3	d:0	@modops	f:1e-3	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 f:1e-3	d:0	coerce	f:1e-3	["0.1e-2", "0.0"]
BigDecimal#+ mixed 0 r:1/3	d:0	@arith	r:1/3	["0.33333333333333333333333333333333e0", "-0.33333333333333333333333333333333e0", "0.0", "0.0"]
BigDecimal#<=> mixed 0 r:1/3	d:0	@cmp	r:1/3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 r:1/3	d:0	@modops	r:1/3	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 r:1/3	d:0	coerce	r:1/3	["0.33333333333333333333333333333333e0", "0.0"]
BigDecimal#+ mixed 0 r:-5/2	d:0	@arith	r:-5/2	["-0.25e1", "0.25e1", "-0.0", "-0.0"]
BigDecimal#<=> mixed 0 r:-5/2	d:0	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 0 r:-5/2	d:0	@modops	r:-5/2	["0.0", "0.0", "0.0", [0, "0.0"], 0, "-0.0"]
BigDecimal#coerce mixed 0 r:-5/2	d:0	coerce	r:-5/2	["-0.25e1", "0.0"]
BigDecimal#+ mixed 0 r:3/1	d:0	@arith	r:3/1	["0.3e1", "-0.3e1", "0.0", "0.0"]
BigDecimal#<=> mixed 0 r:3/1	d:0	@cmp	r:3/1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 r:3/1	d:0	@modops	r:3/1	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 r:3/1	d:0	coerce	r:3/1	["0.3e1", "0.0"]
BigDecimal#+ mixed 0 i:1000000000000000000000000000000	d:0	@arith	i:1000000000000000000000000000000	["0.1e31", "-0.1e31", "0.0", "0.0"]
BigDecimal#<=> mixed 0 i:1000000000000000000000000000000	d:0	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 i:1000000000000000000000000000000	d:0	@modops	i:1000000000000000000000000000000	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 i:1000000000000000000000000000000	d:0	coerce	i:1000000000000000000000000000000	["0.1e31", "0.0"]
BigDecimal#+ mixed 0 i:-1000000000000000000000000000000	d:0	@arith	i:-1000000000000000000000000000000	["-0.1e31", "0.1e31", "-0.0", "-0.0"]
BigDecimal#<=> mixed 0 i:-1000000000000000000000000000000	d:0	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 0 i:-1000000000000000000000000000000	d:0	@modops	i:-1000000000000000000000000000000	["0.0", "0.0", "0.0", [0, "0.0"], 0, "-0.0"]
BigDecimal#coerce mixed 0 i:-1000000000000000000000000000000	d:0	coerce	i:-1000000000000000000000000000000	["-0.1e31", "0.0"]
BigDecimal#+ mixed 0 f:1e20	d:0	@arith	f:1e20	["0.1e21", "-0.1e21", "0.0", "0.0"]
BigDecimal#<=> mixed 0 f:1e20	d:0	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 f:1e20	d:0	@modops	f:1e20	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 f:1e20	d:0	coerce	f:1e20	["0.1e21", "0.0"]
BigDecimal#+ mixed 0 i:1180591620717411303424	d:0	@arith	i:1180591620717411303424	["0.1180591620717411303424e22", "-0.1180591620717411303424e22", "0.0", "0.0"]
BigDecimal#<=> mixed 0 i:1180591620717411303424	d:0	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 i:1180591620717411303424	d:0	@modops	i:1180591620717411303424	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 i:1180591620717411303424	d:0	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "0.0"]
BigDecimal#+ mixed 0 f:inf	d:0	@arith	f:inf	["Infinity", "-Infinity", "NaN", "0.0"]
BigDecimal#<=> mixed 0 f:inf	d:0	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 0 f:inf	d:0	@modops	f:inf	["0.0", "0.0", "0.0", [0, "0.0"], 0, "0.0"]
BigDecimal#coerce mixed 0 f:inf	d:0	coerce	f:inf	["Infinity", "0.0"]
BigDecimal#+ mixed 0 f:nan	d:0	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed 0 f:nan	d:0	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed 0 f:nan	d:0	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed 0 f:nan	d:0	coerce	f:nan	["NaN", "0.0"]
BigDecimal#+ mixed 3 i:1	d:3	@arith	i:1	["0.4e1", "0.2e1", "0.3e1", "0.3e1"]
BigDecimal#<=> mixed 3 i:1	d:3	@cmp	i:1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 i:1	d:3	@modops	i:1	["0.0", "0.0", "0.0", [3, "0.0"], 3, "0.3e1"]
BigDecimal#coerce mixed 3 i:1	d:3	coerce	i:1	["0.1e1", "0.3e1"]
BigDecimal#+ mixed 3 i:-2	d:3	@arith	i:-2	["0.1e1", "0.5e1", "-0.6e1", "-0.15e1"]
BigDecimal#<=> mixed 3 i:-2	d:3	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 i:-2	d:3	@modops	i:-2	["-0.1e1", "-0.1e1", "0.1e1", [-2, "-0.1e1"], -2, "-0.15e1"]
BigDecimal#coerce mixed 3 i:-2	d:3	coerce	i:-2	["-0.2e1", "0.3e1"]
BigDecimal#+ mixed 3 i:0	d:3	@arith	i:0	["0.3e1", "0.3e1", "0.0", "Infinity"]
BigDecimal#<=> mixed 3 i:0	d:3	@cmp	i:0	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 i:0	d:3	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce mixed 3 i:0	d:3	coerce	i:0	["0.0", "0.3e1"]
BigDecimal#+ mixed 3 i:7	d:3	@arith	i:7	["0.1e2", "-0.4e1", "0.21e2", "0.42857142857142857142857142857143e0"]
BigDecimal#<=> mixed 3 i:7	d:3	@cmp	i:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 3 i:7	d:3	@modops	i:7	["0.3e1", "0.3e1", "0.3e1", [0, "0.3e1"], 0, "0.42857142857142857142857142857143e0"]
BigDecimal#coerce mixed 3 i:7	d:3	coerce	i:7	["0.7e1", "0.3e1"]
BigDecimal#+ mixed 3 f:2.5	d:3	@arith	f:2.5	["0.55e1", "0.5e0", "0.75e1", "0.12e1"]
BigDecimal#<=> mixed 3 f:2.5	d:3	@cmp	f:2.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 f:2.5	d:3	@modops	f:2.5	["0.5e0", "0.5e0", "0.5e0", [1, "0.5e0"], 1, "0.12e1"]
BigDecimal#coerce mixed 3 f:2.5	d:3	coerce	f:2.5	["0.25e1", "0.3e1"]
BigDecimal#+ mixed 3 f:-0.5	d:3	@arith	f:-0.5	["0.25e1", "0.35e1", "-0.15e1", "-0.6e1"]
BigDecimal#<=> mixed 3 f:-0.5	d:3	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 f:-0.5	d:3	@modops	f:-0.5	["0.0", "0.0", "0.0", [-6, "0.0"], -6, "-0.6e1"]
BigDecimal#coerce mixed 3 f:-0.5	d:3	coerce	f:-0.5	["-0.5e0", "0.3e1"]
BigDecimal#+ mixed 3 f:0.1	d:3	@arith	f:0.1	["0.31e1", "0.29e1", "0.3e0", "0.3e2"]
BigDecimal#<=> mixed 3 f:0.1	d:3	@cmp	f:0.1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 f:0.1	d:3	@modops	f:0.1	["0.0", "0.0", "0.0", [30, "0.0"], 30, "0.3e2"]
BigDecimal#coerce mixed 3 f:0.1	d:3	coerce	f:0.1	["0.1e0", "0.3e1"]
BigDecimal#+ mixed 3 f:1e-3	d:3	@arith	f:1e-3	["0.3001e1", "0.2999e1", "0.3e-2", "0.3e4"]
BigDecimal#<=> mixed 3 f:1e-3	d:3	@cmp	f:1e-3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 f:1e-3	d:3	@modops	f:1e-3	["0.0", "0.0", "0.0", [3000, "0.0"], 3000, "0.3e4"]
BigDecimal#coerce mixed 3 f:1e-3	d:3	coerce	f:1e-3	["0.1e-2", "0.3e1"]
BigDecimal#+ mixed 3 r:1/3	d:3	@arith	r:1/3	["0.333333333333333333333333333333333e1", "0.266666666666666666666666666666667e1", "0.99999999999999999999999999999999e0", "0.900000000000000000000000000000009e1"]
BigDecimal#<=> mixed 3 r:1/3	d:3	@cmp	r:1/3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 r:1/3	d:3	@modops	r:1/3	["0.3e-31", "0.3e-31", "0.3e-31", [9, "0.3e-31"], 9, "0.900000000000000000000000000000009e1"]
BigDecimal#coerce mixed 3 r:1/3	d:3	coerce	r:1/3	["0.33333333333333333333333333333333e0", "0.3e1"]
BigDecimal#+ mixed 3 r:-5/2	d:3	@arith	r:-5/2	["0.5e0", "0.55e1", "-0.75e1", "-0.12e1"]
BigDecimal#<=> mixed 3 r:-5/2	d:3	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 r:-5/2	d:3	@modops	r:-5/2	["-0.2e1", "-0.2e1", "0.5e0", [-2, "-0.2e1"], -2, "-0.12e1"]
BigDecimal#coerce mixed 3 r:-5/2	d:3	coerce	r:-5/2	["-0.25e1", "0.3e1"]
BigDecimal#+ mixed 3 r:3/1	d:3	@arith	r:3/1	["0.6e1", "0.0", "0.9e1", "0.1e1"]
BigDecimal#<=> mixed 3 r:3/1	d:3	@cmp	r:3/1	[0, true, true, true, false, true, false, true]
BigDecimal#% mixed 3 r:3/1	d:3	@modops	r:3/1	["0.0", "0.0", "0.0", [1, "0.0"], 1, "0.1e1"]
BigDecimal#coerce mixed 3 r:3/1	d:3	coerce	r:3/1	["0.3e1", "0.3e1"]
BigDecimal#+ mixed 3 i:1000000000000000000000000000000	d:3	@arith	i:1000000000000000000000000000000	["0.1000000000000000000000000000003e31", "-0.999999999999999999999999999997e30", "0.3e31", "0.3e-29"]
BigDecimal#<=> mixed 3 i:1000000000000000000000000000000	d:3	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 3 i:1000000000000000000000000000000	d:3	@modops	i:1000000000000000000000000000000	["0.3e1", "0.3e1", "0.3e1", [0, "0.3e1"], 0, "0.3e-29"]
BigDecimal#coerce mixed 3 i:1000000000000000000000000000000	d:3	coerce	i:1000000000000000000000000000000	["0.1e31", "0.3e1"]
BigDecimal#+ mixed 3 i:-1000000000000000000000000000000	d:3	@arith	i:-1000000000000000000000000000000	["-0.999999999999999999999999999997e30", "0.1000000000000000000000000000003e31", "-0.3e31", "-0.3e-29"]
BigDecimal#<=> mixed 3 i:-1000000000000000000000000000000	d:3	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 3 i:-1000000000000000000000000000000	d:3	@modops	i:-1000000000000000000000000000000	["-0.999999999999999999999999999997e30", "-0.999999999999999999999999999997e30", "0.3e1", [-1, "-0.999999999999999999999999999997e30"], -1, "-0.3e-29"]
BigDecimal#coerce mixed 3 i:-1000000000000000000000000000000	d:3	coerce	i:-1000000000000000000000000000000	["-0.1e31", "0.3e1"]
BigDecimal#+ mixed 3 f:1e20	d:3	@arith	f:1e20	["0.100000000000000000003e21", "-0.99999999999999999997e20", "0.3e21", "0.3e-19"]
BigDecimal#<=> mixed 3 f:1e20	d:3	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 3 f:1e20	d:3	@modops	f:1e20	["0.3e1", "0.3e1", "0.3e1", [0, "0.3e1"], 0, "0.3e-19"]
BigDecimal#coerce mixed 3 f:1e20	d:3	coerce	f:1e20	["0.1e21", "0.3e1"]
BigDecimal#+ mixed 3 i:1180591620717411303424	d:3	@arith	i:1180591620717411303424	["0.1180591620717411303427e22", "-0.1180591620717411303421e22", "0.3541774862152233910272e22", "0.25410988417629010172049675020389258862e-20"]
BigDecimal#<=> mixed 3 i:1180591620717411303424	d:3	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 3 i:1180591620717411303424	d:3	@modops	i:1180591620717411303424	["0.3e1", "0.3e1", "0.3e1", [0, "0.3e1"], 0, "0.25410988417629010172049675020389258862e-20"]
BigDecimal#coerce mixed 3 i:1180591620717411303424	d:3	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "0.3e1"]
BigDecimal#+ mixed 3 f:inf	d:3	@arith	f:inf	["Infinity", "-Infinity", "Infinity", "0.0"]
BigDecimal#<=> mixed 3 f:inf	d:3	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 3 f:inf	d:3	@modops	f:inf	["0.3e1", "0.3e1", "0.3e1", [0, "0.3e1"], 0, "0.0"]
BigDecimal#coerce mixed 3 f:inf	d:3	coerce	f:inf	["Infinity", "0.3e1"]
BigDecimal#+ mixed 3 f:nan	d:3	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed 3 f:nan	d:3	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed 3 f:nan	d:3	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed 3 f:nan	d:3	coerce	f:nan	["NaN", "0.3e1"]
BigDecimal#+ mixed 1e-5 i:1	d:1e-5	@arith	i:1	["0.100001e1", "-0.99999e0", "0.1e-4", "0.1e-4"]
BigDecimal#<=> mixed 1e-5 i:1	d:1e-5	@cmp	i:1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 i:1	d:1e-5	@modops	i:1	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.1e-4"]
BigDecimal#coerce mixed 1e-5 i:1	d:1e-5	coerce	i:1	["0.1e1", "0.1e-4"]
BigDecimal#+ mixed 1e-5 i:-2	d:1e-5	@arith	i:-2	["-0.199999e1", "0.200001e1", "-0.2e-4", "-0.5e-5"]
BigDecimal#<=> mixed 1e-5 i:-2	d:1e-5	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1e-5 i:-2	d:1e-5	@modops	i:-2	["-0.199999e1", "-0.199999e1", "0.1e-4", [-1, "-0.199999e1"], -1, "-0.5e-5"]
BigDecimal#coerce mixed 1e-5 i:-2	d:1e-5	coerce	i:-2	["-0.2e1", "0.1e-4"]
BigDecimal#+ mixed 1e-5 i:0	d:1e-5	@arith	i:0	["0.1e-4", "0.1e-4", "0.0", "Infinity"]
BigDecimal#<=> mixed 1e-5 i:0	d:1e-5	@cmp	i:0	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1e-5 i:0	d:1e-5	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce mixed 1e-5 i:0	d:1e-5	coerce	i:0	["0.0", "0.1e-4"]
BigDecimal#+ mixed 1e-5 i:7	d:1e-5	@arith	i:7	["0.700001e1", "-0.699999e1", "0.7e-4", "0.14285714285714285714285714285714e-5"]
BigDecimal#<=> mixed 1e-5 i:7	d:1e-5	@cmp	i:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 i:7	d:1e-5	@modops	i:7	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.14285714285714285714285714285714e-5"]
BigDecimal#coerce mixed 1e-5 i:7	d:1e-5	coerce	i:7	["0.7e1", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:2.5	d:1e-5	@arith	f:2.5	["0.250001e1", "-0.249999e1", "0.25e-4", "0.4e-5"]
BigDecimal#<=> mixed 1e-5 f:2.5	d:1e-5	@cmp	f:2.5	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 f:2.5	d:1e-5	@modops	f:2.5	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.4e-5"]
BigDecimal#coerce mixed 1e-5 f:2.5	d:1e-5	coerce	f:2.5	["0.25e1", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:-0.5	d:1e-5	@arith	f:-0.5	["-0.49999e0", "0.50001e0", "-0.5e-5", "-0.2e-4"]
BigDecimal#<=> mixed 1e-5 f:-0.5	d:1e-5	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1e-5 f:-0.5	d:1e-5	@modops	f:-0.5	["-0.49999e0", "-0.49999e0", "0.1e-4", [-1, "-0.49999e0"], -1, "-0.2e-4"]
BigDecimal#coerce mixed 1e-5 f:-0.5	d:1e-5	coerce	f:-0.5	["-0.5e0", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:0.1	d:1e-5	@arith	f:0.1	["0.10001e0", "-0.9999e-1", "0.1e-5", "0.1e-3"]
BigDecimal#<=> mixed 1e-5 f:0.1	d:1e-5	@cmp	f:0.1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 f:0.1	d:1e-5	@modops	f:0.1	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.1e-3"]
BigDecimal#coerce mixed 1e-5 f:0.1	d:1e-5	coerce	f:0.1	["0.1e0", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:1e-3	d:1e-5	@arith	f:1e-3	["0.101e-2", "-0.99e-3", "0.1e-7", "0.1e-1"]
BigDecimal#<=> mixed 1e-5 f:1e-3	d:1e-5	@cmp	f:1e-3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 f:1e-3	d:1e-5	@modops	f:1e-3	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.1e-1"]
BigDecimal#coerce mixed 1e-5 f:1e-3	d:1e-5	coerce	f:1e-3	["0.1e-2", "0.1e-4"]
BigDecimal#+ mixed 1e-5 r:1/3	d:1e-5	@arith	r:1/3	["0.33334333333333333333333333333333e0", "-0.33332333333333333333333333333333e0", "0.33333333333333333333333333333333e-5", "0.300000000000000000000000000000003e-4"]
BigDecimal#<=> mixed 1e-5 r:1/3	d:1e-5	@cmp	r:1/3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 r:1/3	d:1e-5	@modops	r:1/3	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.300000000000000000000000000000003e-4"]
BigDecimal#coerce mixed 1e-5 r:1/3	d:1e-5	coerce	r:1/3	["0.33333333333333333333333333333333e0", "0.1e-4"]
BigDecimal#+ mixed 1e-5 r:-5/2	d:1e-5	@arith	r:-5/2	["-0.249999e1", "0.250001e1", "-0.25e-4", "-0.4e-5"]
BigDecimal#<=> mixed 1e-5 r:-5/2	d:1e-5	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1e-5 r:-5/2	d:1e-5	@modops	r:-5/2	["-0.249999e1", "-0.249999e1", "0.1e-4", [-1, "-0.249999e1"], -1, "-0.4e-5"]
BigDecimal#coerce mixed 1e-5 r:-5/2	d:1e-5	coerce	r:-5/2	["-0.25e1", "0.1e-4"]
BigDecimal#+ mixed 1e-5 r:3/1	d:1e-5	@arith	r:3/1	["0.300001e1", "-0.299999e1", "0.3e-4", "0.33333333333333333333333333333333e-5"]
BigDecimal#<=> mixed 1e-5 r:3/1	d:1e-5	@cmp	r:3/1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 r:3/1	d:1e-5	@modops	r:3/1	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.33333333333333333333333333333333e-5"]
BigDecimal#coerce mixed 1e-5 r:3/1	d:1e-5	coerce	r:3/1	["0.3e1", "0.1e-4"]
BigDecimal#+ mixed 1e-5 i:1000000000000000000000000000000	d:1e-5	@arith	i:1000000000000000000000000000000	["0.100000000000000000000000000000000001e31", "-0.99999999999999999999999999999999999e30", "0.1e26", "0.1e-34"]
BigDecimal#<=> mixed 1e-5 i:1000000000000000000000000000000	d:1e-5	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 i:1000000000000000000000000000000	d:1e-5	@modops	i:1000000000000000000000000000000	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.1e-34"]
BigDecimal#coerce mixed 1e-5 i:1000000000000000000000000000000	d:1e-5	coerce	i:1000000000000000000000000000000	["0.1e31", "0.1e-4"]
BigDecimal#+ mixed 1e-5 i:-1000000000000000000000000000000	d:1e-5	@arith	i:-1000000000000000000000000000000	["-0.99999999999999999999999999999999999e30", "0.100000000000000000000000000000000001e31", "-0.1e26", "-0.1e-34"]
BigDecimal#<=> mixed 1e-5 i:-1000000000000000000000000000000	d:1e-5	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 1e-5 i:-1000000000000000000000000000000	d:1e-5	@modops	i:-1000000000000000000000000000000	["-0.99999999999999999999999999999999999e30", "-0.99999999999999999999999999999999999e30", "0.1e-4", [-1, "-0.99999999999999999999999999999999999e30"], -1, "-0.1e-34"]
BigDecimal#coerce mixed 1e-5 i:-1000000000000000000000000000000	d:1e-5	coerce	i:-1000000000000000000000000000000	["-0.1e31", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:1e20	d:1e-5	@arith	f:1e20	["0.10000000000000000000000001e21", "-0.9999999999999999999999999e20", "0.1e16", "0.1e-24"]
BigDecimal#<=> mixed 1e-5 f:1e20	d:1e-5	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 f:1e20	d:1e-5	@modops	f:1e20	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.1e-24"]
BigDecimal#coerce mixed 1e-5 f:1e20	d:1e-5	coerce	f:1e20	["0.1e21", "0.1e-4"]
BigDecimal#+ mixed 1e-5 i:1180591620717411303424	d:1e-5	@arith	i:1180591620717411303424	["0.118059162071741130342400001e22", "-0.118059162071741130342399999e22", "0.1180591620717411303424e17", "0.84703294725430033906832250067964196205e-26"]
BigDecimal#<=> mixed 1e-5 i:1180591620717411303424	d:1e-5	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 i:1180591620717411303424	d:1e-5	@modops	i:1180591620717411303424	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.84703294725430033906832250067964196205e-26"]
BigDecimal#coerce mixed 1e-5 i:1180591620717411303424	d:1e-5	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:inf	d:1e-5	@arith	f:inf	["Infinity", "-Infinity", "Infinity", "0.0"]
BigDecimal#<=> mixed 1e-5 f:inf	d:1e-5	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 1e-5 f:inf	d:1e-5	@modops	f:inf	["0.1e-4", "0.1e-4", "0.1e-4", [0, "0.1e-4"], 0, "0.0"]
BigDecimal#coerce mixed 1e-5 f:inf	d:1e-5	coerce	f:inf	["Infinity", "0.1e-4"]
BigDecimal#+ mixed 1e-5 f:nan	d:1e-5	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed 1e-5 f:nan	d:1e-5	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed 1e-5 f:nan	d:1e-5	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed 1e-5 f:nan	d:1e-5	coerce	f:nan	["NaN", "0.1e-4"]
BigDecimal#+ mixed 123456789.123456789 i:1	d:123456789.123456789	@arith	i:1	["0.123456790123456789e9", "0.123456788123456789e9", "0.123456789123456789e9", "0.123456789123456789e9"]
BigDecimal#<=> mixed 123456789.123456789 i:1	d:123456789.123456789	@cmp	i:1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 i:1	d:123456789.123456789	@modops	i:1	["0.123456789e0", "0.123456789e0", "0.123456789e0", [123456789, "0.123456789e0"], 123456789, "0.123456789123456789e9"]
BigDecimal#coerce mixed 123456789.123456789 i:1	d:123456789.123456789	coerce	i:1	["0.1e1", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 i:-2	d:123456789.123456789	@arith	i:-2	["0.123456787123456789e9", "0.123456791123456789e9", "-0.246913578246913578e9", "-0.617283945617283945e8"]
BigDecimal#<=> mixed 123456789.123456789 i:-2	d:123456789.123456789	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 i:-2	d:123456789.123456789	@modops	i:-2	["-0.876543211e0", "-0.876543211e0", "0.1123456789e1", [-61728395, "-0.876543211e0"], -61728395, "-0.617283945617283945e8"]
BigDecimal#coerce mixed 123456789.123456789 i:-2	d:123456789.123456789	coerce	i:-2	["-0.2e1", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 i:0	d:123456789.123456789	@arith	i:0	["0.123456789123456789e9", "0.123456789123456789e9", "0.0", "Infinity"]
BigDecimal#<=> mixed 123456789.123456789 i:0	d:123456789.123456789	@cmp	i:0	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 i:0	d:123456789.123456789	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce mixed 123456789.123456789 i:0	d:123456789.123456789	coerce	i:0	["0.0", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 i:7	d:123456789.123456789	@arith	i:7	["0.123456796123456789e9", "0.123456782123456789e9", "0.864197523864197523e9", "0.17636684160493827e8"]
BigDecimal#<=> mixed 123456789.123456789 i:7	d:123456789.123456789	@cmp	i:7	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 i:7	d:123456789.123456789	@modops	i:7	["0.1123456789e1", "0.1123456789e1", "0.1123456789e1", [17636684, "0.1123456789e1"], 17636684, "0.17636684160493827e8"]
BigDecimal#coerce mixed 123456789.123456789 i:7	d:123456789.123456789	coerce	i:7	["0.7e1", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:2.5	d:123456789.123456789	@arith	f:2.5	["0.123456791623456789e9", "0.123456786623456789e9", "0.3086419728086419725e9", "0.493827156493827156e8"]
BigDecimal#<=> mixed 123456789.123456789 f:2.5	d:123456789.123456789	@cmp	f:2.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 f:2.5	d:123456789.123456789	@modops	f:2.5	["0.1623456789e1", "0.1623456789e1", "0.1623456789e1", [49382715, "0.1623456789e1"], 49382715, "0.493827156493827156e8"]
BigDecimal#coerce mixed 123456789.123456789 f:2.5	d:123456789.123456789	coerce	f:2.5	["0.25e1", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:-0.5	d:123456789.123456789	@arith	f:-0.5	["0.123456788623456789e9", "0.123456789623456789e9", "-0.617283945617283945e8", "-0.246913578246913578e9"]
BigDecimal#<=> mixed 123456789.123456789 f:-0.5	d:123456789.123456789	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 f:-0.5	d:123456789.123456789	@modops	f:-0.5	["-0.376543211e0", "-0.376543211e0", "0.123456789e0", [-246913579, "-0.376543211e0"], -246913579, "-0.246913578246913578e9"]
BigDecimal#coerce mixed 123456789.123456789 f:-0.5	d:123456789.123456789	coerce	f:-0.5	["-0.5e0", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:0.1	d:123456789.123456789	@arith	f:0.1	["0.123456789223456789e9", "0.123456789023456789e9", "0.123456789123456789e8", "0.123456789123456789e10"]
BigDecimal#<=> mixed 123456789.123456789 f:0.1	d:123456789.123456789	@cmp	f:0.1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 f:0.1	d:123456789.123456789	@modops	f:0.1	["0.23456789e-1", "0.23456789e-1", "0.23456789e-1", [1234567891, "0.23456789e-1"], 1234567891, "0.123456789123456789e10"]
BigDecimal#coerce mixed 123456789.123456789 f:0.1	d:123456789.123456789	coerce	f:0.1	["0.1e0", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:1e-3	d:123456789.123456789	@arith	f:1e-3	["0.123456789124456789e9", "0.123456789122456789e9", "0.123456789123456789e6", "0.123456789123456789e12"]
BigDecimal#<=> mixed 123456789.123456789 f:1e-3	d:123456789.123456789	@cmp	f:1e-3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 f:1e-3	d:123456789.123456789	@modops	f:1e-3	["0.456789e-3", "0.456789e-3", "0.456789e-3", [123456789123, "0.456789e-3"], 123456789123, "0.123456789123456789e12"]
BigDecimal#coerce mixed 123456789.123456789 f:1e-3	d:123456789.123456789	coerce	f:1e-3	["0.1e-2", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 r:1/3	d:123456789.123456789	@arith	r:1/3	["0.12345678945679012233333333333333333333333e9", "0.12345678879012345566666666666666666666667e9", "0.4115226304115226299999999999999958847736958847737e8", "0.370370367370370367000000000000003703703673703704e9"]
BigDecimal#<=> mixed 123456789.123456789 r:1/3	d:123456789.123456789	@cmp	r:1/3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 r:1/3	d:123456789.123456789	@modops	r:1/3	["0.12345678900000000000000123456789e0", "0.12345678900000000000000123456789e0", "0.12345678900000000000000123456789e0", [370370367, "0.12345678900000000000000123456789e0"], 370370367, "0.370370367370370367000000000000003703703673703704e9"]
BigDecimal#coerce mixed 123456789.123456789 r:1/3	d:123456789.123456789	coerce	r:1/3	["0.33333333333333333333333333333333e0", "0.123456789123456789e9"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#+ mixed 123456789.123456789 r:-5/2	d:123456789.123456789	@arith	r:-5/2	["0.123456786623456789e9", "0.123456791623456789e9", "-0.3086419728086419725e9", "-0.493827156493827156e8"]
BigDecimal#<=> mixed 123456789.123456789 r:-5/2	d:123456789.123456789	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 r:-5/2	d:123456789.123456789	@modops	r:-5/2	["-0.876543211e0", "-0.876543211e0", "0.1623456789e1", [-49382716, "-0.876543211e0"], -49382716, "-0.493827156493827156e8"]
BigDecimal#coerce mixed 123456789.123456789 r:-5/2	d:123456789.123456789	coerce	r:-5/2	["-0.25e1", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 r:3/1	d:123456789.123456789	@arith	r:3/1	["0.123456792123456789e9", "0.123456786123456789e9", "0.370370367370370367e9", "0.41152263041152263e8"]
BigDecimal#<=> mixed 123456789.123456789 r:3/1	d:123456789.123456789	@cmp	r:3/1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 r:3/1	d:123456789.123456789	@modops	r:3/1	["0.123456789e0", "0.123456789e0", "0.123456789e0", [41152263, "0.123456789e0"], 41152263, "0.41152263041152263e8"]
BigDecimal#coerce mixed 123456789.123456789 r:3/1	d:123456789.123456789	coerce	r:3/1	["0.3e1", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 i:1000000000000000000000000000000	d:123456789.123456789	@arith	i:1000000000000000000000000000000	["0.1000000000000000000000123456789123456789e31", "-0.999999999999999999999876543210876543211e30", "0.123456789123456789e39", "0.123456789123456789e-21"]
BigDecimal#<=> mixed 123456789.123456789 i:1000000000000000000000000000000	d:123456789.123456789	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 123456789.123456789 i:1000000000000000000000000000000	d:123456789.123456789	@modops	i:1000000000000000000000000000000	["0.123456789123456789e9", "0.123456789123456789e9", "0.123456789123456789e9", [0, "0.123456789123456789e9"], 0, "0.123456789123456789e-21"]
BigDecimal#coerce mixed 123456789.123456789 i:1000000000000000000000000000000	d:123456789.123456789	coerce	i:1000000000000000000000000000000	["0.1e31", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 i:-1000000000000000000000000000000	d:123456789.123456789	@arith	i:-1000000000000000000000000000000	["-0.999999999999999999999876543210876543211e30", "0.1000000000000000000000123456789123456789e31", "-0.123456789123456789e39", "-0.123456789123456789e-21"]
BigDecimal#<=> mixed 123456789.123456789 i:-1000000000000000000000000000000	d:123456789.123456789	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed 123456789.123456789 i:-1000000000000000000000000000000	d:123456789.123456789	@modops	i:-1000000000000000000000000000000	["-0.999999999999999999999876543210876543211e30", "-0.999999999999999999999876543210876543211e30", "0.123456789123456789e9", [-1, "-0.999999999999999999999876543210876543211e30"], -1, "-0.123456789123456789e-21"]
BigDecimal#coerce mixed 123456789.123456789 i:-1000000000000000000000000000000	d:123456789.123456789	coerce	i:-1000000000000000000000000000000	["-0.1e31", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:1e20	d:123456789.123456789	@arith	f:1e20	["0.100000000000123456789123456789e21", "-0.99999999999876543210876543211e20", "0.123456789123456789e29", "0.123456789123456789e-11"]
BigDecimal#<=> mixed 123456789.123456789 f:1e20	d:123456789.123456789	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 123456789.123456789 f:1e20	d:123456789.123456789	@modops	f:1e20	["0.123456789123456789e9", "0.123456789123456789e9", "0.123456789123456789e9", [0, "0.123456789123456789e9"], 0, "0.123456789123456789e-11"]
BigDecimal#coerce mixed 123456789.123456789 f:1e20	d:123456789.123456789	coerce	f:1e20	["0.1e21", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 i:1180591620717411303424	d:123456789.123456789	@arith	i:1180591620717411303424	["0.1180591620717534760213123456789e22", "-0.1180591620717287846634876543211e22", "0.145752050759829526527109221449031745536e30", "0.10457196794979425414820863385334526185e-12"]
BigDecimal#<=> mixed 123456789.123456789 i:1180591620717411303424	d:123456789.123456789	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 123456789.123456789 i:1180591620717411303424	d:123456789.123456789	@modops	i:1180591620717411303424	["0.123456789123456789e9", "0.123456789123456789e9", "0.123456789123456789e9", [0, "0.123456789123456789e9"], 0, "0.10457196794979425414820863385334526185e-12"]
BigDecimal#coerce mixed 123456789.123456789 i:1180591620717411303424	d:123456789.123456789	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:inf	d:123456789.123456789	@arith	f:inf	["Infinity", "-Infinity", "Infinity", "0.0"]
BigDecimal#<=> mixed 123456789.123456789 f:inf	d:123456789.123456789	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed 123456789.123456789 f:inf	d:123456789.123456789	@modops	f:inf	["0.123456789123456789e9", "0.123456789123456789e9", "0.123456789123456789e9", [0, "0.123456789123456789e9"], 0, "0.0"]
BigDecimal#coerce mixed 123456789.123456789 f:inf	d:123456789.123456789	coerce	f:inf	["Infinity", "0.123456789123456789e9"]
BigDecimal#+ mixed 123456789.123456789 f:nan	d:123456789.123456789	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed 123456789.123456789 f:nan	d:123456789.123456789	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed 123456789.123456789 f:nan	d:123456789.123456789	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed 123456789.123456789 f:nan	d:123456789.123456789	coerce	f:nan	["NaN", "0.123456789123456789e9"]
BigDecimal#+ mixed NaN i:1	d:NaN	@arith	i:1	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:1	d:NaN	@cmp	i:1	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:1	d:NaN	@modops	i:1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:1	d:NaN	coerce	i:1	["0.1e1", "NaN"]
BigDecimal#+ mixed NaN i:-2	d:NaN	@arith	i:-2	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:-2	d:NaN	@cmp	i:-2	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:-2	d:NaN	@modops	i:-2	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:-2	d:NaN	coerce	i:-2	["-0.2e1", "NaN"]
BigDecimal#+ mixed NaN i:0	d:NaN	@arith	i:0	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:0	d:NaN	@cmp	i:0	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:0	d:NaN	@modops	i:0	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:0	d:NaN	coerce	i:0	["0.0", "NaN"]
BigDecimal#+ mixed NaN i:7	d:NaN	@arith	i:7	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:7	d:NaN	@cmp	i:7	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:7	d:NaN	@modops	i:7	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:7	d:NaN	coerce	i:7	["0.7e1", "NaN"]
BigDecimal#+ mixed NaN f:2.5	d:NaN	@arith	f:2.5	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:2.5	d:NaN	@cmp	f:2.5	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:2.5	d:NaN	@modops	f:2.5	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:2.5	d:NaN	coerce	f:2.5	["0.25e1", "NaN"]
BigDecimal#+ mixed NaN f:-0.5	d:NaN	@arith	f:-0.5	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:-0.5	d:NaN	@cmp	f:-0.5	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:-0.5	d:NaN	@modops	f:-0.5	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:-0.5	d:NaN	coerce	f:-0.5	["-0.5e0", "NaN"]
BigDecimal#+ mixed NaN f:0.1	d:NaN	@arith	f:0.1	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:0.1	d:NaN	@cmp	f:0.1	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:0.1	d:NaN	@modops	f:0.1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:0.1	d:NaN	coerce	f:0.1	["0.1e0", "NaN"]
BigDecimal#+ mixed NaN f:1e-3	d:NaN	@arith	f:1e-3	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:1e-3	d:NaN	@cmp	f:1e-3	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:1e-3	d:NaN	@modops	f:1e-3	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:1e-3	d:NaN	coerce	f:1e-3	["0.1e-2", "NaN"]
BigDecimal#+ mixed NaN r:1/3	d:NaN	@arith	r:1/3	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN r:1/3	d:NaN	@cmp	r:1/3	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN r:1/3	d:NaN	@modops	r:1/3	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN r:1/3	d:NaN	coerce	r:1/3	["0.33333333333333333333333333333333e0", "NaN"]
BigDecimal#+ mixed NaN r:-5/2	d:NaN	@arith	r:-5/2	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN r:-5/2	d:NaN	@cmp	r:-5/2	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN r:-5/2	d:NaN	@modops	r:-5/2	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN r:-5/2	d:NaN	coerce	r:-5/2	["-0.25e1", "NaN"]
BigDecimal#+ mixed NaN r:3/1	d:NaN	@arith	r:3/1	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN r:3/1	d:NaN	@cmp	r:3/1	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN r:3/1	d:NaN	@modops	r:3/1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN r:3/1	d:NaN	coerce	r:3/1	["0.3e1", "NaN"]
BigDecimal#+ mixed NaN i:1000000000000000000000000000000	d:NaN	@arith	i:1000000000000000000000000000000	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:1000000000000000000000000000000	d:NaN	@cmp	i:1000000000000000000000000000000	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:1000000000000000000000000000000	d:NaN	@modops	i:1000000000000000000000000000000	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:1000000000000000000000000000000	d:NaN	coerce	i:1000000000000000000000000000000	["0.1e31", "NaN"]
BigDecimal#+ mixed NaN i:-1000000000000000000000000000000	d:NaN	@arith	i:-1000000000000000000000000000000	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:-1000000000000000000000000000000	d:NaN	@cmp	i:-1000000000000000000000000000000	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:-1000000000000000000000000000000	d:NaN	@modops	i:-1000000000000000000000000000000	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:-1000000000000000000000000000000	d:NaN	coerce	i:-1000000000000000000000000000000	["-0.1e31", "NaN"]
BigDecimal#+ mixed NaN f:1e20	d:NaN	@arith	f:1e20	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:1e20	d:NaN	@cmp	f:1e20	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:1e20	d:NaN	@modops	f:1e20	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:1e20	d:NaN	coerce	f:1e20	["0.1e21", "NaN"]
BigDecimal#+ mixed NaN i:1180591620717411303424	d:NaN	@arith	i:1180591620717411303424	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN i:1180591620717411303424	d:NaN	@cmp	i:1180591620717411303424	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN i:1180591620717411303424	d:NaN	@modops	i:1180591620717411303424	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN i:1180591620717411303424	d:NaN	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "NaN"]
BigDecimal#+ mixed NaN f:inf	d:NaN	@arith	f:inf	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:inf	d:NaN	@cmp	f:inf	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:inf	d:NaN	@modops	f:inf	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:inf	d:NaN	coerce	f:inf	["Infinity", "NaN"]
BigDecimal#+ mixed NaN f:nan	d:NaN	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed NaN f:nan	d:NaN	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed NaN f:nan	d:NaN	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed NaN f:nan	d:NaN	coerce	f:nan	["NaN", "NaN"]
BigDecimal#+ mixed Infinity i:1	d:Infinity	@arith	i:1	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity i:1	d:Infinity	@cmp	i:1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:1	d:Infinity	@modops	i:1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity i:1	d:Infinity	coerce	i:1	["0.1e1", "Infinity"]
BigDecimal#+ mixed Infinity i:-2	d:Infinity	@arith	i:-2	["Infinity", "Infinity", "-Infinity", "-Infinity"]
BigDecimal#<=> mixed Infinity i:-2	d:Infinity	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:-2	d:Infinity	@modops	i:-2	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "-Infinity"]
BigDecimal#coerce mixed Infinity i:-2	d:Infinity	coerce	i:-2	["-0.2e1", "Infinity"]
BigDecimal#+ mixed Infinity i:0	d:Infinity	@arith	i:0	["Infinity", "Infinity", "NaN", "Infinity"]
BigDecimal#<=> mixed Infinity i:0	d:Infinity	@cmp	i:0	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:0	d:Infinity	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "Infinity"]
BigDecimal#coerce mixed Infinity i:0	d:Infinity	coerce	i:0	["0.0", "Infinity"]
BigDecimal#+ mixed Infinity i:7	d:Infinity	@arith	i:7	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity i:7	d:Infinity	@cmp	i:7	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:7	d:Infinity	@modops	i:7	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity i:7	d:Infinity	coerce	i:7	["0.7e1", "Infinity"]
BigDecimal#+ mixed Infinity f:2.5	d:Infinity	@arith	f:2.5	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity f:2.5	d:Infinity	@cmp	f:2.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity f:2.5	d:Infinity	@modops	f:2.5	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity f:2.5	d:Infinity	coerce	f:2.5	["0.25e1", "Infinity"]
BigDecimal#+ mixed Infinity f:-0.5	d:Infinity	@arith	f:-0.5	["Infinity", "Infinity", "-Infinity", "-Infinity"]
BigDecimal#<=> mixed Infinity f:-0.5	d:Infinity	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity f:-0.5	d:Infinity	@modops	f:-0.5	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "-Infinity"]
BigDecimal#coerce mixed Infinity f:-0.5	d:Infinity	coerce	f:-0.5	["-0.5e0", "Infinity"]
BigDecimal#+ mixed Infinity f:0.1	d:Infinity	@arith	f:0.1	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity f:0.1	d:Infinity	@cmp	f:0.1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity f:0.1	d:Infinity	@modops	f:0.1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity f:0.1	d:Infinity	coerce	f:0.1	["0.1e0", "Infinity"]
BigDecimal#+ mixed Infinity f:1e-3	d:Infinity	@arith	f:1e-3	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity f:1e-3	d:Infinity	@cmp	f:1e-3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity f:1e-3	d:Infinity	@modops	f:1e-3	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity f:1e-3	d:Infinity	coerce	f:1e-3	["0.1e-2", "Infinity"]
BigDecimal#+ mixed Infinity r:1/3	d:Infinity	@arith	r:1/3	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity r:1/3	d:Infinity	@cmp	r:1/3	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity r:1/3	d:Infinity	@modops	r:1/3	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity r:1/3	d:Infinity	coerce	r:1/3	["0.33333333333333333333333333333333e0", "Infinity"]
BigDecimal#+ mixed Infinity r:-5/2	d:Infinity	@arith	r:-5/2	["Infinity", "Infinity", "-Infinity", "-Infinity"]
BigDecimal#<=> mixed Infinity r:-5/2	d:Infinity	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity r:-5/2	d:Infinity	@modops	r:-5/2	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "-Infinity"]
BigDecimal#coerce mixed Infinity r:-5/2	d:Infinity	coerce	r:-5/2	["-0.25e1", "Infinity"]
BigDecimal#+ mixed Infinity r:3/1	d:Infinity	@arith	r:3/1	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity r:3/1	d:Infinity	@cmp	r:3/1	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity r:3/1	d:Infinity	@modops	r:3/1	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity r:3/1	d:Infinity	coerce	r:3/1	["0.3e1", "Infinity"]
BigDecimal#+ mixed Infinity i:1000000000000000000000000000000	d:Infinity	@arith	i:1000000000000000000000000000000	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity i:1000000000000000000000000000000	d:Infinity	@cmp	i:1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:1000000000000000000000000000000	d:Infinity	@modops	i:1000000000000000000000000000000	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity i:1000000000000000000000000000000	d:Infinity	coerce	i:1000000000000000000000000000000	["0.1e31", "Infinity"]
BigDecimal#+ mixed Infinity i:-1000000000000000000000000000000	d:Infinity	@arith	i:-1000000000000000000000000000000	["Infinity", "Infinity", "-Infinity", "-Infinity"]
BigDecimal#<=> mixed Infinity i:-1000000000000000000000000000000	d:Infinity	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:-1000000000000000000000000000000	d:Infinity	@modops	i:-1000000000000000000000000000000	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "-Infinity"]
BigDecimal#coerce mixed Infinity i:-1000000000000000000000000000000	d:Infinity	coerce	i:-1000000000000000000000000000000	["-0.1e31", "Infinity"]
BigDecimal#+ mixed Infinity f:1e20	d:Infinity	@arith	f:1e20	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity f:1e20	d:Infinity	@cmp	f:1e20	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity f:1e20	d:Infinity	@modops	f:1e20	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity f:1e20	d:Infinity	coerce	f:1e20	["0.1e21", "Infinity"]
BigDecimal#+ mixed Infinity i:1180591620717411303424	d:Infinity	@arith	i:1180591620717411303424	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#<=> mixed Infinity i:1180591620717411303424	d:Infinity	@cmp	i:1180591620717411303424	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed Infinity i:1180591620717411303424	d:Infinity	@modops	i:1180591620717411303424	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "Infinity"]
BigDecimal#coerce mixed Infinity i:1180591620717411303424	d:Infinity	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "Infinity"]
BigDecimal#+ mixed Infinity f:inf	d:Infinity	@arith	f:inf	["Infinity", "NaN", "Infinity", "NaN"]
BigDecimal#<=> mixed Infinity f:inf	d:Infinity	@cmp	f:inf	[0, true, true, true, false, true, false, true]
BigDecimal#% mixed Infinity f:inf	d:Infinity	@modops	f:inf	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed Infinity f:inf	d:Infinity	coerce	f:inf	["Infinity", "Infinity"]
BigDecimal#+ mixed Infinity f:nan	d:Infinity	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed Infinity f:nan	d:Infinity	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed Infinity f:nan	d:Infinity	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed Infinity f:nan	d:Infinity	coerce	f:nan	["NaN", "Infinity"]
BigDecimal#+ mixed -0 i:1	d:-0	@arith	i:1	["0.1e1", "-0.1e1", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 i:1	d:-0	@cmp	i:1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 i:1	d:-0	@modops	i:1	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 i:1	d:-0	coerce	i:1	["0.1e1", "-0.0"]
BigDecimal#+ mixed -0 i:-2	d:-0	@arith	i:-2	["-0.2e1", "0.2e1", "0.0", "0.0"]
BigDecimal#<=> mixed -0 i:-2	d:-0	@cmp	i:-2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed -0 i:-2	d:-0	@modops	i:-2	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "0.0"]
BigDecimal#coerce mixed -0 i:-2	d:-0	coerce	i:-2	["-0.2e1", "-0.0"]
BigDecimal#+ mixed -0 i:0	d:-0	@arith	i:0	["0.0", "-0.0", "-0.0", "NaN"]
BigDecimal#<=> mixed -0 i:0	d:-0	@cmp	i:0	[0, true, true, true, false, true, false, true]
BigDecimal#% mixed -0 i:0	d:-0	@modops	i:0	["!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "!ZeroDivisionError: divided by 0", "NaN"]
BigDecimal#coerce mixed -0 i:0	d:-0	coerce	i:0	["0.0", "-0.0"]
BigDecimal#+ mixed -0 i:7	d:-0	@arith	i:7	["0.7e1", "-0.7e1", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 i:7	d:-0	@cmp	i:7	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 i:7	d:-0	@modops	i:7	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 i:7	d:-0	coerce	i:7	["0.7e1", "-0.0"]
BigDecimal#+ mixed -0 f:2.5	d:-0	@arith	f:2.5	["0.25e1", "-0.25e1", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 f:2.5	d:-0	@cmp	f:2.5	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 f:2.5	d:-0	@modops	f:2.5	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 f:2.5	d:-0	coerce	f:2.5	["0.25e1", "-0.0"]
BigDecimal#+ mixed -0 f:-0.5	d:-0	@arith	f:-0.5	["-0.5e0", "0.5e0", "0.0", "0.0"]
BigDecimal#<=> mixed -0 f:-0.5	d:-0	@cmp	f:-0.5	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed -0 f:-0.5	d:-0	@modops	f:-0.5	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "0.0"]
BigDecimal#coerce mixed -0 f:-0.5	d:-0	coerce	f:-0.5	["-0.5e0", "-0.0"]
BigDecimal#+ mixed -0 f:0.1	d:-0	@arith	f:0.1	["0.1e0", "-0.1e0", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 f:0.1	d:-0	@cmp	f:0.1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 f:0.1	d:-0	@modops	f:0.1	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 f:0.1	d:-0	coerce	f:0.1	["0.1e0", "-0.0"]
BigDecimal#+ mixed -0 f:1e-3	d:-0	@arith	f:1e-3	["0.1e-2", "-0.1e-2", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 f:1e-3	d:-0	@cmp	f:1e-3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 f:1e-3	d:-0	@modops	f:1e-3	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 f:1e-3	d:-0	coerce	f:1e-3	["0.1e-2", "-0.0"]
BigDecimal#+ mixed -0 r:1/3	d:-0	@arith	r:1/3	["0.33333333333333333333333333333333e0", "-0.33333333333333333333333333333333e0", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 r:1/3	d:-0	@cmp	r:1/3	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 r:1/3	d:-0	@modops	r:1/3	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 r:1/3	d:-0	coerce	r:1/3	["0.33333333333333333333333333333333e0", "-0.0"]
BigDecimal#+ mixed -0 r:-5/2	d:-0	@arith	r:-5/2	["-0.25e1", "0.25e1", "0.0", "0.0"]
BigDecimal#<=> mixed -0 r:-5/2	d:-0	@cmp	r:-5/2	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed -0 r:-5/2	d:-0	@modops	r:-5/2	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "0.0"]
BigDecimal#coerce mixed -0 r:-5/2	d:-0	coerce	r:-5/2	["-0.25e1", "-0.0"]
BigDecimal#+ mixed -0 r:3/1	d:-0	@arith	r:3/1	["0.3e1", "-0.3e1", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 r:3/1	d:-0	@cmp	r:3/1	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 r:3/1	d:-0	@modops	r:3/1	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 r:3/1	d:-0	coerce	r:3/1	["0.3e1", "-0.0"]
BigDecimal#+ mixed -0 i:1000000000000000000000000000000	d:-0	@arith	i:1000000000000000000000000000000	["0.1e31", "-0.1e31", "-0.0", "-0.0"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#<=> mixed -0 i:1000000000000000000000000000000	d:-0	@cmp	i:1000000000000000000000000000000	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 i:1000000000000000000000000000000	d:-0	@modops	i:1000000000000000000000000000000	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 i:1000000000000000000000000000000	d:-0	coerce	i:1000000000000000000000000000000	["0.1e31", "-0.0"]
BigDecimal#+ mixed -0 i:-1000000000000000000000000000000	d:-0	@arith	i:-1000000000000000000000000000000	["-0.1e31", "0.1e31", "0.0", "0.0"]
BigDecimal#<=> mixed -0 i:-1000000000000000000000000000000	d:-0	@cmp	i:-1000000000000000000000000000000	[1, false, false, false, false, false, true, true]
BigDecimal#% mixed -0 i:-1000000000000000000000000000000	d:-0	@modops	i:-1000000000000000000000000000000	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "0.0"]
BigDecimal#coerce mixed -0 i:-1000000000000000000000000000000	d:-0	coerce	i:-1000000000000000000000000000000	["-0.1e31", "-0.0"]
BigDecimal#+ mixed -0 f:1e20	d:-0	@arith	f:1e20	["0.1e21", "-0.1e21", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 f:1e20	d:-0	@cmp	f:1e20	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 f:1e20	d:-0	@modops	f:1e20	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 f:1e20	d:-0	coerce	f:1e20	["0.1e21", "-0.0"]
BigDecimal#+ mixed -0 i:1180591620717411303424	d:-0	@arith	i:1180591620717411303424	["0.1180591620717411303424e22", "-0.1180591620717411303424e22", "-0.0", "-0.0"]
BigDecimal#<=> mixed -0 i:1180591620717411303424	d:-0	@cmp	i:1180591620717411303424	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 i:1180591620717411303424	d:-0	@modops	i:1180591620717411303424	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 i:1180591620717411303424	d:-0	coerce	i:1180591620717411303424	["0.1180591620717411303424e22", "-0.0"]
BigDecimal#+ mixed -0 f:inf	d:-0	@arith	f:inf	["Infinity", "-Infinity", "NaN", "-0.0"]
BigDecimal#<=> mixed -0 f:inf	d:-0	@cmp	f:inf	[-1, false, false, false, true, true, false, false]
BigDecimal#% mixed -0 f:inf	d:-0	@modops	f:inf	["-0.0", "-0.0", "-0.0", [0, "-0.0"], 0, "-0.0"]
BigDecimal#coerce mixed -0 f:inf	d:-0	coerce	f:inf	["Infinity", "-0.0"]
BigDecimal#+ mixed -0 f:nan	d:-0	@arith	f:nan	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#<=> mixed -0 f:nan	d:-0	@cmp	f:nan	[nil, false, false, false, false, false, false, false]
BigDecimal#% mixed -0 f:nan	d:-0	@modops	f:nan	["NaN", "NaN", "NaN", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN"]
BigDecimal#coerce mixed -0 f:nan	d:-0	coerce	f:nan	["NaN", "-0.0"]
BigDecimal#+ operand on the left i:1 1.5	i:1	+	d:1.5	"0.25e1"
BigDecimal#- operand on the left i:1 1.5	i:1	-	d:1.5	"-0.5e0"
BigDecimal#* operand on the left i:1 1.5	i:1	*	d:1.5	"0.15e1"
BigDecimal#/ operand on the left i:1 1.5	i:1	/	d:1.5	"0.66666666666666666666666666666667e0"
BigDecimal#<=> operand on the left i:1 1.5	i:1	<=>	d:1.5	-1
BigDecimal#< operand on the left i:1 1.5	i:1	<	d:1.5	true
BigDecimal#>= operand on the left i:1 1.5	i:1	>=	d:1.5	false
BigDecimal#% operand on the left i:1 1.5	i:1	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left i:1 -2.5	i:1	+	d:-2.5	"-0.15e1"
BigDecimal#- operand on the left i:1 -2.5	i:1	-	d:-2.5	"0.35e1"
BigDecimal#* operand on the left i:1 -2.5	i:1	*	d:-2.5	"-0.25e1"
BigDecimal#/ operand on the left i:1 -2.5	i:1	/	d:-2.5	"-0.4e0"
BigDecimal#<=> operand on the left i:1 -2.5	i:1	<=>	d:-2.5	1
BigDecimal#< operand on the left i:1 -2.5	i:1	<	d:-2.5	false
BigDecimal#>= operand on the left i:1 -2.5	i:1	>=	d:-2.5	true
BigDecimal#% operand on the left i:1 -2.5	i:1	%	d:-2.5	"-0.15e1"
BigDecimal#+ operand on the left i:1 3	i:1	+	d:3	"0.4e1"
BigDecimal#- operand on the left i:1 3	i:1	-	d:3	"-0.2e1"
BigDecimal#* operand on the left i:1 3	i:1	*	d:3	"0.3e1"
BigDecimal#/ operand on the left i:1 3	i:1	/	d:3	"0.33333333333333333333333333333333e0"
BigDecimal#<=> operand on the left i:1 3	i:1	<=>	d:3	-1
BigDecimal#< operand on the left i:1 3	i:1	<	d:3	true
BigDecimal#>= operand on the left i:1 3	i:1	>=	d:3	false
BigDecimal#% operand on the left i:1 3	i:1	%	d:3	"0.1e1"
BigDecimal#+ operand on the left i:1 1e-5	i:1	+	d:1e-5	"0.100001e1"
BigDecimal#- operand on the left i:1 1e-5	i:1	-	d:1e-5	"0.99999e0"
BigDecimal#* operand on the left i:1 1e-5	i:1	*	d:1e-5	"0.1e-4"
BigDecimal#/ operand on the left i:1 1e-5	i:1	/	d:1e-5	"0.1e6"
BigDecimal#<=> operand on the left i:1 1e-5	i:1	<=>	d:1e-5	1
BigDecimal#< operand on the left i:1 1e-5	i:1	<	d:1e-5	false
BigDecimal#>= operand on the left i:1 1e-5	i:1	>=	d:1e-5	true
BigDecimal#% operand on the left i:1 1e-5	i:1	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left i:1 123456789.123456789	i:1	+	d:123456789.123456789	"0.123456790123456789e9"
BigDecimal#- operand on the left i:1 123456789.123456789	i:1	-	d:123456789.123456789	"-0.123456788123456789e9"
BigDecimal#* operand on the left i:1 123456789.123456789	i:1	*	d:123456789.123456789	"0.123456789123456789e9"
BigDecimal#/ operand on the left i:1 123456789.123456789	i:1	/	d:123456789.123456789	"0.810000006561000060515100549877415e-8"
BigDecimal#<=> operand on the left i:1 123456789.123456789	i:1	<=>	d:123456789.123456789	-1
BigDecimal#< operand on the left i:1 123456789.123456789	i:1	<	d:123456789.123456789	true
BigDecimal#>= operand on the left i:1 123456789.123456789	i:1	>=	d:123456789.123456789	false
BigDecimal#% operand on the left i:1 123456789.123456789	i:1	%	d:123456789.123456789	"0.1e1"
BigDecimal#+ operand on the left i:1 Infinity	i:1	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left i:1 Infinity	i:1	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left i:1 Infinity	i:1	*	d:Infinity	"Infinity"
BigDecimal#/ operand on the left i:1 Infinity	i:1	/	d:Infinity	"0.0"
BigDecimal#<=> operand on the left i:1 Infinity	i:1	<=>	d:Infinity	-1
BigDecimal#< operand on the left i:1 Infinity	i:1	<	d:Infinity	true
BigDecimal#>= operand on the left i:1 Infinity	i:1	>=	d:Infinity	false
BigDecimal#% operand on the left i:1 Infinity	i:1	%	d:Infinity	"0.1e1"
BigDecimal#+ operand on the left i:1 NaN	i:1	+	d:NaN	"NaN"
BigDecimal#- operand on the left i:1 NaN	i:1	-	d:NaN	"NaN"
BigDecimal#* operand on the left i:1 NaN	i:1	*	d:NaN	"NaN"
BigDecimal#/ operand on the left i:1 NaN	i:1	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left i:1 NaN	i:1	<=>	d:NaN	nil
BigDecimal#< operand on the left i:1 NaN	i:1	<	d:NaN	false
BigDecimal#>= operand on the left i:1 NaN	i:1	>=	d:NaN	false
BigDecimal#% operand on the left i:1 NaN	i:1	%	d:NaN	"NaN"
BigDecimal#+ operand on the left i:1 0	i:1	+	d:0	"0.1e1"
BigDecimal#- operand on the left i:1 0	i:1	-	d:0	"0.1e1"
BigDecimal#* operand on the left i:1 0	i:1	*	d:0	"0.0"
BigDecimal#/ operand on the left i:1 0	i:1	/	d:0	"Infinity"
BigDecimal#<=> operand on the left i:1 0	i:1	<=>	d:0	1
BigDecimal#< operand on the left i:1 0	i:1	<	d:0	false
BigDecimal#>= operand on the left i:1 0	i:1	>=	d:0	true
BigDecimal#% operand on the left i:1 0	i:1	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left i:-2 1.5	i:-2	+	d:1.5	"-0.5e0"
BigDecimal#- operand on the left i:-2 1.5	i:-2	-	d:1.5	"-0.35e1"
BigDecimal#* operand on the left i:-2 1.5	i:-2	*	d:1.5	"-0.3e1"
BigDecimal#/ operand on the left i:-2 1.5	i:-2	/	d:1.5	"-0.13333333333333333333333333333333e1"
BigDecimal#<=> operand on the left i:-2 1.5	i:-2	<=>	d:1.5	-1
BigDecimal#< operand on the left i:-2 1.5	i:-2	<	d:1.5	true
BigDecimal#>= operand on the left i:-2 1.5	i:-2	>=	d:1.5	false
BigDecimal#% operand on the left i:-2 1.5	i:-2	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left i:-2 -2.5	i:-2	+	d:-2.5	"-0.45e1"
BigDecimal#- operand on the left i:-2 -2.5	i:-2	-	d:-2.5	"0.5e0"
BigDecimal#* operand on the left i:-2 -2.5	i:-2	*	d:-2.5	"0.5e1"
BigDecimal#/ operand on the left i:-2 -2.5	i:-2	/	d:-2.5	"0.8e0"
BigDecimal#<=> operand on the left i:-2 -2.5	i:-2	<=>	d:-2.5	1
BigDecimal#< operand on the left i:-2 -2.5	i:-2	<	d:-2.5	false
BigDecimal#>= operand on the left i:-2 -2.5	i:-2	>=	d:-2.5	true
BigDecimal#% operand on the left i:-2 -2.5	i:-2	%	d:-2.5	"-0.2e1"
BigDecimal#+ operand on the left i:-2 3	i:-2	+	d:3	"0.1e1"
BigDecimal#- operand on the left i:-2 3	i:-2	-	d:3	"-0.5e1"
BigDecimal#* operand on the left i:-2 3	i:-2	*	d:3	"-0.6e1"
BigDecimal#/ operand on the left i:-2 3	i:-2	/	d:3	"-0.66666666666666666666666666666667e0"
BigDecimal#<=> operand on the left i:-2 3	i:-2	<=>	d:3	-1
BigDecimal#< operand on the left i:-2 3	i:-2	<	d:3	true
BigDecimal#>= operand on the left i:-2 3	i:-2	>=	d:3	false
BigDecimal#% operand on the left i:-2 3	i:-2	%	d:3	"0.1e1"
BigDecimal#+ operand on the left i:-2 1e-5	i:-2	+	d:1e-5	"-0.199999e1"
BigDecimal#- operand on the left i:-2 1e-5	i:-2	-	d:1e-5	"-0.200001e1"
BigDecimal#* operand on the left i:-2 1e-5	i:-2	*	d:1e-5	"-0.2e-4"
BigDecimal#/ operand on the left i:-2 1e-5	i:-2	/	d:1e-5	"-0.2e6"
BigDecimal#<=> operand on the left i:-2 1e-5	i:-2	<=>	d:1e-5	-1
BigDecimal#< operand on the left i:-2 1e-5	i:-2	<	d:1e-5	true
BigDecimal#>= operand on the left i:-2 1e-5	i:-2	>=	d:1e-5	false
BigDecimal#% operand on the left i:-2 1e-5	i:-2	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left i:-2 123456789.123456789	i:-2	+	d:123456789.123456789	"0.123456787123456789e9"
BigDecimal#- operand on the left i:-2 123456789.123456789	i:-2	-	d:123456789.123456789	"-0.123456791123456789e9"
BigDecimal#* operand on the left i:-2 123456789.123456789	i:-2	*	d:123456789.123456789	"-0.246913578246913578e9"
BigDecimal#/ operand on the left i:-2 123456789.123456789	i:-2	/	d:123456789.123456789	"-0.162000001312200012103020109975483e-7"
BigDecimal#<=> operand on the left i:-2 123456789.123456789	i:-2	<=>	d:123456789.123456789	-1
BigDecimal#< operand on the left i:-2 123456789.123456789	i:-2	<	d:123456789.123456789	true
BigDecimal#>= operand on the left i:-2 123456789.123456789	i:-2	>=	d:123456789.123456789	false
BigDecimal#% operand on the left i:-2 123456789.123456789	i:-2	%	d:123456789.123456789	"0.123456787123456789e9"
BigDecimal#+ operand on the left i:-2 Infinity	i:-2	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left i:-2 Infinity	i:-2	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left i:-2 Infinity	i:-2	*	d:Infinity	"-Infinity"
BigDecimal#/ operand on the left i:-2 Infinity	i:-2	/	d:Infinity	"-0.0"
BigDecimal#<=> operand on the left i:-2 Infinity	i:-2	<=>	d:Infinity	-1
BigDecimal#< operand on the left i:-2 Infinity	i:-2	<	d:Infinity	true
BigDecimal#>= operand on the left i:-2 Infinity	i:-2	>=	d:Infinity	false
BigDecimal#% operand on the left i:-2 Infinity	i:-2	%	d:Infinity	"Infinity"
BigDecimal#+ operand on the left i:-2 NaN	i:-2	+	d:NaN	"NaN"
BigDecimal#- operand on the left i:-2 NaN	i:-2	-	d:NaN	"NaN"
BigDecimal#* operand on the left i:-2 NaN	i:-2	*	d:NaN	"NaN"
BigDecimal#/ operand on the left i:-2 NaN	i:-2	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left i:-2 NaN	i:-2	<=>	d:NaN	nil
BigDecimal#< operand on the left i:-2 NaN	i:-2	<	d:NaN	false
BigDecimal#>= operand on the left i:-2 NaN	i:-2	>=	d:NaN	false
BigDecimal#% operand on the left i:-2 NaN	i:-2	%	d:NaN	"NaN"
BigDecimal#+ operand on the left i:-2 0	i:-2	+	d:0	"-0.2e1"
BigDecimal#- operand on the left i:-2 0	i:-2	-	d:0	"-0.2e1"
BigDecimal#* operand on the left i:-2 0	i:-2	*	d:0	"-0.0"
BigDecimal#/ operand on the left i:-2 0	i:-2	/	d:0	"-Infinity"
BigDecimal#<=> operand on the left i:-2 0	i:-2	<=>	d:0	-1
BigDecimal#< operand on the left i:-2 0	i:-2	<	d:0	true
BigDecimal#>= operand on the left i:-2 0	i:-2	>=	d:0	false
BigDecimal#% operand on the left i:-2 0	i:-2	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left i:7 1.5	i:7	+	d:1.5	"0.85e1"
BigDecimal#- operand on the left i:7 1.5	i:7	-	d:1.5	"0.55e1"
BigDecimal#* operand on the left i:7 1.5	i:7	*	d:1.5	"0.105e2"
BigDecimal#/ operand on the left i:7 1.5	i:7	/	d:1.5	"0.46666666666666666666666666666667e1"
BigDecimal#<=> operand on the left i:7 1.5	i:7	<=>	d:1.5	1
BigDecimal#< operand on the left i:7 1.5	i:7	<	d:1.5	false
BigDecimal#>= operand on the left i:7 1.5	i:7	>=	d:1.5	true
BigDecimal#% operand on the left i:7 1.5	i:7	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left i:7 -2.5	i:7	+	d:-2.5	"0.45e1"
BigDecimal#- operand on the left i:7 -2.5	i:7	-	d:-2.5	"0.95e1"
BigDecimal#* operand on the left i:7 -2.5	i:7	*	d:-2.5	"-0.175e2"
BigDecimal#/ operand on the left i:7 -2.5	i:7	/	d:-2.5	"-0.28e1"
BigDecimal#<=> operand on the left i:7 -2.5	i:7	<=>	d:-2.5	1
BigDecimal#< operand on the left i:7 -2.5	i:7	<	d:-2.5	false
BigDecimal#>= operand on the left i:7 -2.5	i:7	>=	d:-2.5	true
BigDecimal#% operand on the left i:7 -2.5	i:7	%	d:-2.5	"-0.5e0"
BigDecimal#+ operand on the left i:7 3	i:7	+	d:3	"0.1e2"
BigDecimal#- operand on the left i:7 3	i:7	-	d:3	"0.4e1"
BigDecimal#* operand on the left i:7 3	i:7	*	d:3	"0.21e2"
BigDecimal#/ operand on the left i:7 3	i:7	/	d:3	"0.23333333333333333333333333333333e1"
BigDecimal#<=> operand on the left i:7 3	i:7	<=>	d:3	1
BigDecimal#< operand on the left i:7 3	i:7	<	d:3	false
BigDecimal#>= operand on the left i:7 3	i:7	>=	d:3	true
BigDecimal#% operand on the left i:7 3	i:7	%	d:3	"0.1e1"
BigDecimal#+ operand on the left i:7 1e-5	i:7	+	d:1e-5	"0.700001e1"
BigDecimal#- operand on the left i:7 1e-5	i:7	-	d:1e-5	"0.699999e1"
BigDecimal#* operand on the left i:7 1e-5	i:7	*	d:1e-5	"0.7e-4"
BigDecimal#/ operand on the left i:7 1e-5	i:7	/	d:1e-5	"0.7e6"
BigDecimal#<=> operand on the left i:7 1e-5	i:7	<=>	d:1e-5	1
BigDecimal#< operand on the left i:7 1e-5	i:7	<	d:1e-5	false
BigDecimal#>= operand on the left i:7 1e-5	i:7	>=	d:1e-5	true
BigDecimal#% operand on the left i:7 1e-5	i:7	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left i:7 123456789.123456789	i:7	+	d:123456789.123456789	"0.123456796123456789e9"
BigDecimal#- operand on the left i:7 123456789.123456789	i:7	-	d:123456789.123456789	"-0.123456782123456789e9"
BigDecimal#* operand on the left i:7 123456789.123456789	i:7	*	d:123456789.123456789	"0.864197523864197523e9"
BigDecimal#/ operand on the left i:7 123456789.123456789	i:7	/	d:123456789.123456789	"0.5670000045927000423605703849141905e-7"
BigDecimal#<=> operand on the left i:7 123456789.123456789	i:7	<=>	d:123456789.123456789	-1
BigDecimal#< operand on the left i:7 123456789.123456789	i:7	<	d:123456789.123456789	true
BigDecimal#>= operand on the left i:7 123456789.123456789	i:7	>=	d:123456789.123456789	false
BigDecimal#% operand on the left i:7 123456789.123456789	i:7	%	d:123456789.123456789	"0.7e1"
BigDecimal#+ operand on the left i:7 Infinity	i:7	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left i:7 Infinity	i:7	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left i:7 Infinity	i:7	*	d:Infinity	"Infinity"
BigDecimal#/ operand on the left i:7 Infinity	i:7	/	d:Infinity	"0.0"
BigDecimal#<=> operand on the left i:7 Infinity	i:7	<=>	d:Infinity	-1
BigDecimal#< operand on the left i:7 Infinity	i:7	<	d:Infinity	true
BigDecimal#>= operand on the left i:7 Infinity	i:7	>=	d:Infinity	false
BigDecimal#% operand on the left i:7 Infinity	i:7	%	d:Infinity	"0.7e1"
BigDecimal#+ operand on the left i:7 NaN	i:7	+	d:NaN	"NaN"
BigDecimal#- operand on the left i:7 NaN	i:7	-	d:NaN	"NaN"
BigDecimal#* operand on the left i:7 NaN	i:7	*	d:NaN	"NaN"
BigDecimal#/ operand on the left i:7 NaN	i:7	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left i:7 NaN	i:7	<=>	d:NaN	nil
BigDecimal#< operand on the left i:7 NaN	i:7	<	d:NaN	false
BigDecimal#>= operand on the left i:7 NaN	i:7	>=	d:NaN	false
BigDecimal#% operand on the left i:7 NaN	i:7	%	d:NaN	"NaN"
BigDecimal#+ operand on the left i:7 0	i:7	+	d:0	"0.7e1"
BigDecimal#- operand on the left i:7 0	i:7	-	d:0	"0.7e1"
BigDecimal#* operand on the left i:7 0	i:7	*	d:0	"0.0"
BigDecimal#/ operand on the left i:7 0	i:7	/	d:0	"Infinity"
BigDecimal#<=> operand on the left i:7 0	i:7	<=>	d:0	1
BigDecimal#< operand on the left i:7 0	i:7	<	d:0	false
BigDecimal#>= operand on the left i:7 0	i:7	>=	d:0	true
BigDecimal#% operand on the left i:7 0	i:7	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left f:2.5 1.5	f:2.5	+	d:1.5	"0.4e1"
BigDecimal#- operand on the left f:2.5 1.5	f:2.5	-	d:1.5	"0.1e1"
BigDecimal#* operand on the left f:2.5 1.5	f:2.5	*	d:1.5	"0.375e1"
BigDecimal#/ operand on the left f:2.5 1.5	f:2.5	/	d:1.5	"0.16666666666666666666666666666667e1"
BigDecimal#<=> operand on the left f:2.5 1.5	f:2.5	<=>	d:1.5	1
BigDecimal#< operand on the left f:2.5 1.5	f:2.5	<	d:1.5	false
BigDecimal#>= operand on the left f:2.5 1.5	f:2.5	>=	d:1.5	true
BigDecimal#% operand on the left f:2.5 1.5	f:2.5	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left f:2.5 -2.5	f:2.5	+	d:-2.5	"0.0"
BigDecimal#- operand on the left f:2.5 -2.5	f:2.5	-	d:-2.5	"0.5e1"
BigDecimal#* operand on the left f:2.5 -2.5	f:2.5	*	d:-2.5	"-0.625e1"
BigDecimal#/ operand on the left f:2.5 -2.5	f:2.5	/	d:-2.5	"-0.1e1"
BigDecimal#<=> operand on the left f:2.5 -2.5	f:2.5	<=>	d:-2.5	1
BigDecimal#< operand on the left f:2.5 -2.5	f:2.5	<	d:-2.5	false
BigDecimal#>= operand on the left f:2.5 -2.5	f:2.5	>=	d:-2.5	true
BigDecimal#% operand on the left f:2.5 -2.5	f:2.5	%	d:-2.5	"0.0"
BigDecimal#+ operand on the left f:2.5 3	f:2.5	+	d:3	"0.55e1"
BigDecimal#- operand on the left f:2.5 3	f:2.5	-	d:3	"-0.5e0"
BigDecimal#* operand on the left f:2.5 3	f:2.5	*	d:3	"0.75e1"
BigDecimal#/ operand on the left f:2.5 3	f:2.5	/	d:3	"0.83333333333333333333333333333333e0"
BigDecimal#<=> operand on the left f:2.5 3	f:2.5	<=>	d:3	-1
BigDecimal#< operand on the left f:2.5 3	f:2.5	<	d:3	true
BigDecimal#>= operand on the left f:2.5 3	f:2.5	>=	d:3	false
BigDecimal#% operand on the left f:2.5 3	f:2.5	%	d:3	"0.25e1"
BigDecimal#+ operand on the left f:2.5 1e-5	f:2.5	+	d:1e-5	"0.250001e1"
BigDecimal#- operand on the left f:2.5 1e-5	f:2.5	-	d:1e-5	"0.249999e1"
BigDecimal#* operand on the left f:2.5 1e-5	f:2.5	*	d:1e-5	"0.25e-4"
BigDecimal#/ operand on the left f:2.5 1e-5	f:2.5	/	d:1e-5	"0.25e6"
BigDecimal#<=> operand on the left f:2.5 1e-5	f:2.5	<=>	d:1e-5	1
BigDecimal#< operand on the left f:2.5 1e-5	f:2.5	<	d:1e-5	false
BigDecimal#>= operand on the left f:2.5 1e-5	f:2.5	>=	d:1e-5	true
BigDecimal#% operand on the left f:2.5 1e-5	f:2.5	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left f:2.5 123456789.123456789	f:2.5	+	d:123456789.123456789	"0.123456791623456789e9"
BigDecimal#- operand on the left f:2.5 123456789.123456789	f:2.5	-	d:123456789.123456789	"-0.123456786623456789e9"
BigDecimal#* operand on the left f:2.5 123456789.123456789	f:2.5	*	d:123456789.123456789	"0.3086419728086419725e9"
BigDecimal#/ operand on the left f:2.5 123456789.123456789	f:2.5	/	d:123456789.123456789	"0.2025000016402500151287751374693538e-7"
BigDecimal#<=> operand on the left f:2.5 123456789.123456789	f:2.5	<=>	d:123456789.123456789	-1
BigDecimal#< operand on the left f:2.5 123456789.123456789	f:2.5	<	d:123456789.123456789	true
BigDecimal#>= operand on the left f:2.5 123456789.123456789	f:2.5	>=	d:123456789.123456789	false
BigDecimal#% operand on the left f:2.5 123456789.123456789	f:2.5	%	d:123456789.123456789	"0.25e1"
BigDecimal#+ operand on the left f:2.5 Infinity	f:2.5	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left f:2.5 Infinity	f:2.5	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left f:2.5 Infinity	f:2.5	*	d:Infinity	"Infinity"
BigDecimal#/ operand on the left f:2.5 Infinity	f:2.5	/	d:Infinity	"0.0"
BigDecimal#<=> operand on the left f:2.5 Infinity	f:2.5	<=>	d:Infinity	-1
BigDecimal#< operand on the left f:2.5 Infinity	f:2.5	<	d:Infinity	true
BigDecimal#>= operand on the left f:2.5 Infinity	f:2.5	>=	d:Infinity	false
BigDecimal#% operand on the left f:2.5 Infinity	f:2.5	%	d:Infinity	"0.25e1"
BigDecimal#+ operand on the left f:2.5 NaN	f:2.5	+	d:NaN	"NaN"
BigDecimal#- operand on the left f:2.5 NaN	f:2.5	-	d:NaN	"NaN"
BigDecimal#* operand on the left f:2.5 NaN	f:2.5	*	d:NaN	"NaN"
BigDecimal#/ operand on the left f:2.5 NaN	f:2.5	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left f:2.5 NaN	f:2.5	<=>	d:NaN	nil
BigDecimal#< operand on the left f:2.5 NaN	f:2.5	<	d:NaN	false
BigDecimal#>= operand on the left f:2.5 NaN	f:2.5	>=	d:NaN	false
BigDecimal#% operand on the left f:2.5 NaN	f:2.5	%	d:NaN	"NaN"
BigDecimal#+ operand on the left f:2.5 0	f:2.5	+	d:0	"0.25e1"
BigDecimal#- operand on the left f:2.5 0	f:2.5	-	d:0	"0.25e1"
BigDecimal#* operand on the left f:2.5 0	f:2.5	*	d:0	"0.0"
BigDecimal#/ operand on the left f:2.5 0	f:2.5	/	d:0	"Infinity"
BigDecimal#<=> operand on the left f:2.5 0	f:2.5	<=>	d:0	1
BigDecimal#< operand on the left f:2.5 0	f:2.5	<	d:0	false
BigDecimal#>= operand on the left f:2.5 0	f:2.5	>=	d:0	true
BigDecimal#% operand on the left f:2.5 0	f:2.5	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left f:-0.5 1.5	f:-0.5	+	d:1.5	"0.1e1"
BigDecimal#- operand on the left f:-0.5 1.5	f:-0.5	-	d:1.5	"-0.2e1"
BigDecimal#* operand on the left f:-0.5 1.5	f:-0.5	*	d:1.5	"-0.75e0"
BigDecimal#/ operand on the left f:-0.5 1.5	f:-0.5	/	d:1.5	"-0.33333333333333333333333333333333e0"
BigDecimal#<=> operand on the left f:-0.5 1.5	f:-0.5	<=>	d:1.5	-1
BigDecimal#< operand on the left f:-0.5 1.5	f:-0.5	<	d:1.5	true
BigDecimal#>= operand on the left f:-0.5 1.5	f:-0.5	>=	d:1.5	false
BigDecimal#% operand on the left f:-0.5 1.5	f:-0.5	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left f:-0.5 -2.5	f:-0.5	+	d:-2.5	"-0.3e1"
BigDecimal#- operand on the left f:-0.5 -2.5	f:-0.5	-	d:-2.5	"0.2e1"
BigDecimal#* operand on the left f:-0.5 -2.5	f:-0.5	*	d:-2.5	"0.125e1"
BigDecimal#/ operand on the left f:-0.5 -2.5	f:-0.5	/	d:-2.5	"0.2e0"
BigDecimal#<=> operand on the left f:-0.5 -2.5	f:-0.5	<=>	d:-2.5	1
BigDecimal#< operand on the left f:-0.5 -2.5	f:-0.5	<	d:-2.5	false
BigDecimal#>= operand on the left f:-0.5 -2.5	f:-0.5	>=	d:-2.5	true
BigDecimal#% operand on the left f:-0.5 -2.5	f:-0.5	%	d:-2.5	"-0.5e0"
BigDecimal#+ operand on the left f:-0.5 3	f:-0.5	+	d:3	"0.25e1"
BigDecimal#- operand on the left f:-0.5 3	f:-0.5	-	d:3	"-0.35e1"
BigDecimal#* operand on the left f:-0.5 3	f:-0.5	*	d:3	"-0.15e1"
BigDecimal#/ operand on the left f:-0.5 3	f:-0.5	/	d:3	"-0.16666666666666666666666666666667e0"
BigDecimal#<=> operand on the left f:-0.5 3	f:-0.5	<=>	d:3	-1
BigDecimal#< operand on the left f:-0.5 3	f:-0.5	<	d:3	true
BigDecimal#>= operand on the left f:-0.5 3	f:-0.5	>=	d:3	false
BigDecimal#% operand on the left f:-0.5 3	f:-0.5	%	d:3	"0.25e1"
BigDecimal#+ operand on the left f:-0.5 1e-5	f:-0.5	+	d:1e-5	"-0.49999e0"
BigDecimal#- operand on the left f:-0.5 1e-5	f:-0.5	-	d:1e-5	"-0.50001e0"
BigDecimal#* operand on the left f:-0.5 1e-5	f:-0.5	*	d:1e-5	"-0.5e-5"
BigDecimal#/ operand on the left f:-0.5 1e-5	f:-0.5	/	d:1e-5	"-0.5e5"
BigDecimal#<=> operand on the left f:-0.5 1e-5	f:-0.5	<=>	d:1e-5	-1
BigDecimal#< operand on the left f:-0.5 1e-5	f:-0.5	<	d:1e-5	true
BigDecimal#>= operand on the left f:-0.5 1e-5	f:-0.5	>=	d:1e-5	false
BigDecimal#% operand on the left f:-0.5 1e-5	f:-0.5	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left f:-0.5 123456789.123456789	f:-0.5	+	d:123456789.123456789	"0.123456788623456789e9"
BigDecimal#- operand on the left f:-0.5 123456789.123456789	f:-0.5	-	d:123456789.123456789	"-0.123456789623456789e9"
BigDecimal#* operand on the left f:-0.5 123456789.123456789	f:-0.5	*	d:123456789.123456789	"-0.617283945617283945e8"
BigDecimal#/ operand on the left f:-0.5 123456789.123456789	f:-0.5	/	d:123456789.123456789	"-0.4050000032805000302575502749387075e-8"
BigDecimal#<=> operand on the left f:-0.5 123456789.123456789	f:-0.5	<=>	d:123456789.123456789	-1
BigDecimal#< operand on the left f:-0.5 123456789.123456789	f:-0.5	<	d:123456789.123456789	true
BigDecimal#>= operand on the left f:-0.5 123456789.123456789	f:-0.5	>=	d:123456789.123456789	false
BigDecimal#% operand on the left f:-0.5 123456789.123456789	f:-0.5	%	d:123456789.123456789	"0.123456788623456789e9"
BigDecimal#+ operand on the left f:-0.5 Infinity	f:-0.5	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left f:-0.5 Infinity	f:-0.5	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left f:-0.5 Infinity	f:-0.5	*	d:Infinity	"-Infinity"
BigDecimal#/ operand on the left f:-0.5 Infinity	f:-0.5	/	d:Infinity	"-0.0"
BigDecimal#<=> operand on the left f:-0.5 Infinity	f:-0.5	<=>	d:Infinity	-1
BigDecimal#< operand on the left f:-0.5 Infinity	f:-0.5	<	d:Infinity	true
BigDecimal#>= operand on the left f:-0.5 Infinity	f:-0.5	>=	d:Infinity	false
BigDecimal#% operand on the left f:-0.5 Infinity	f:-0.5	%	d:Infinity	"Infinity"
BigDecimal#+ operand on the left f:-0.5 NaN	f:-0.5	+	d:NaN	"NaN"
BigDecimal#- operand on the left f:-0.5 NaN	f:-0.5	-	d:NaN	"NaN"
BigDecimal#* operand on the left f:-0.5 NaN	f:-0.5	*	d:NaN	"NaN"
BigDecimal#/ operand on the left f:-0.5 NaN	f:-0.5	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left f:-0.5 NaN	f:-0.5	<=>	d:NaN	nil
BigDecimal#< operand on the left f:-0.5 NaN	f:-0.5	<	d:NaN	false
BigDecimal#>= operand on the left f:-0.5 NaN	f:-0.5	>=	d:NaN	false
BigDecimal#% operand on the left f:-0.5 NaN	f:-0.5	%	d:NaN	"NaN"
BigDecimal#+ operand on the left f:-0.5 0	f:-0.5	+	d:0	"-0.5e0"
BigDecimal#- operand on the left f:-0.5 0	f:-0.5	-	d:0	"-0.5e0"
BigDecimal#* operand on the left f:-0.5 0	f:-0.5	*	d:0	"-0.0"
BigDecimal#/ operand on the left f:-0.5 0	f:-0.5	/	d:0	"-Infinity"
BigDecimal#<=> operand on the left f:-0.5 0	f:-0.5	<=>	d:0	-1
BigDecimal#< operand on the left f:-0.5 0	f:-0.5	<	d:0	true
BigDecimal#>= operand on the left f:-0.5 0	f:-0.5	>=	d:0	false
BigDecimal#% operand on the left f:-0.5 0	f:-0.5	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left f:0.1 1.5	f:0.1	+	d:1.5	"0.16e1"
BigDecimal#- operand on the left f:0.1 1.5	f:0.1	-	d:1.5	"-0.14e1"
BigDecimal#* operand on the left f:0.1 1.5	f:0.1	*	d:1.5	"0.15e0"
BigDecimal#/ operand on the left f:0.1 1.5	f:0.1	/	d:1.5	"0.66666666666666666666666666666667e-1"
BigDecimal#<=> operand on the left f:0.1 1.5	f:0.1	<=>	d:1.5	-1
BigDecimal#< operand on the left f:0.1 1.5	f:0.1	<	d:1.5	true
BigDecimal#>= operand on the left f:0.1 1.5	f:0.1	>=	d:1.5	false
BigDecimal#% operand on the left f:0.1 1.5	f:0.1	%	d:1.5	"0.1e0"
BigDecimal#+ operand on the left f:0.1 -2.5	f:0.1	+	d:-2.5	"-0.24e1"
BigDecimal#- operand on the left f:0.1 -2.5	f:0.1	-	d:-2.5	"0.26e1"
BigDecimal#* operand on the left f:0.1 -2.5	f:0.1	*	d:-2.5	"-0.25e0"
BigDecimal#/ operand on the left f:0.1 -2.5	f:0.1	/	d:-2.5	"-0.4e-1"
BigDecimal#<=> operand on the left f:0.1 -2.5	f:0.1	<=>	d:-2.5	1
BigDecimal#< operand on the left f:0.1 -2.5	f:0.1	<	d:-2.5	false
BigDecimal#>= operand on the left f:0.1 -2.5	f:0.1	>=	d:-2.5	true
BigDecimal#% operand on the left f:0.1 -2.5	f:0.1	%	d:-2.5	"-0.24e1"
BigDecimal#+ operand on the left f:0.1 3	f:0.1	+	d:3	"0.31e1"
BigDecimal#- operand on the left f:0.1 3	f:0.1	-	d:3	"-0.29e1"
BigDecimal#* operand on the left f:0.1 3	f:0.1	*	d:3	"0.3e0"
BigDecimal#/ operand on the left f:0.1 3	f:0.1	/	d:3	"0.33333333333333333333333333333333e-1"
BigDecimal#<=> operand on the left f:0.1 3	f:0.1	<=>	d:3	-1
BigDecimal#< operand on the left f:0.1 3	f:0.1	<	d:3	true
BigDecimal#>= operand on the left f:0.1 3	f:0.1	>=	d:3	false
BigDecimal#% operand on the left f:0.1 3	f:0.1	%	d:3	"0.1e0"
BigDecimal#+ operand on the left f:0.1 1e-5	f:0.1	+	d:1e-5	"0.10001e0"
BigDecimal#- operand on the left f:0.1 1e-5	f:0.1	-	d:1e-5	"0.9999e-1"
BigDecimal#* operand on the left f:0.1 1e-5	f:0.1	*	d:1e-5	"0.1e-5"
BigDecimal#/ operand on the left f:0.1 1e-5	f:0.1	/	d:1e-5	"0.1e5"
BigDecimal#<=> operand on the left f:0.1 1e-5	f:0.1	<=>	d:1e-5	1
BigDecimal#< operand on the left f:0.1 1e-5	f:0.1	<	d:1e-5	false
BigDecimal#>= operand on the left f:0.1 1e-5	f:0.1	>=	d:1e-5	true
BigDecimal#% operand on the left f:0.1 1e-5	f:0.1	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left f:0.1 123456789.123456789	f:0.1	+	d:123456789.123456789	"0.123456789223456789e9"
BigDecimal#- operand on the left f:0.1 123456789.123456789	f:0.1	-	d:123456789.123456789	"-0.123456789023456789e9"
BigDecimal#* operand on the left f:0.1 123456789.123456789	f:0.1	*	d:123456789.123456789	"0.123456789123456789e8"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#/ operand on the left f:0.1 123456789.123456789	f:0.1	/	d:123456789.123456789	"0.810000006561000060515100549877415e-9"
BigDecimal#<=> operand on the left f:0.1 123456789.123456789	f:0.1	<=>	d:123456789.123456789	-1
BigDecimal#< operand on the left f:0.1 123456789.123456789	f:0.1	<	d:123456789.123456789	true
BigDecimal#>= operand on the left f:0.1 123456789.123456789	f:0.1	>=	d:123456789.123456789	false
BigDecimal#% operand on the left f:0.1 123456789.123456789	f:0.1	%	d:123456789.123456789	"0.1e0"
BigDecimal#+ operand on the left f:0.1 Infinity	f:0.1	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left f:0.1 Infinity	f:0.1	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left f:0.1 Infinity	f:0.1	*	d:Infinity	"Infinity"
BigDecimal#/ operand on the left f:0.1 Infinity	f:0.1	/	d:Infinity	"0.0"
BigDecimal#<=> operand on the left f:0.1 Infinity	f:0.1	<=>	d:Infinity	-1
BigDecimal#< operand on the left f:0.1 Infinity	f:0.1	<	d:Infinity	true
BigDecimal#>= operand on the left f:0.1 Infinity	f:0.1	>=	d:Infinity	false
BigDecimal#% operand on the left f:0.1 Infinity	f:0.1	%	d:Infinity	"0.1e0"
BigDecimal#+ operand on the left f:0.1 NaN	f:0.1	+	d:NaN	"NaN"
BigDecimal#- operand on the left f:0.1 NaN	f:0.1	-	d:NaN	"NaN"
BigDecimal#* operand on the left f:0.1 NaN	f:0.1	*	d:NaN	"NaN"
BigDecimal#/ operand on the left f:0.1 NaN	f:0.1	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left f:0.1 NaN	f:0.1	<=>	d:NaN	nil
BigDecimal#< operand on the left f:0.1 NaN	f:0.1	<	d:NaN	false
BigDecimal#>= operand on the left f:0.1 NaN	f:0.1	>=	d:NaN	false
BigDecimal#% operand on the left f:0.1 NaN	f:0.1	%	d:NaN	"NaN"
BigDecimal#+ operand on the left f:0.1 0	f:0.1	+	d:0	"0.1e0"
BigDecimal#- operand on the left f:0.1 0	f:0.1	-	d:0	"0.1e0"
BigDecimal#* operand on the left f:0.1 0	f:0.1	*	d:0	"0.0"
BigDecimal#/ operand on the left f:0.1 0	f:0.1	/	d:0	"Infinity"
BigDecimal#<=> operand on the left f:0.1 0	f:0.1	<=>	d:0	1
BigDecimal#< operand on the left f:0.1 0	f:0.1	<	d:0	false
BigDecimal#>= operand on the left f:0.1 0	f:0.1	>=	d:0	true
BigDecimal#% operand on the left f:0.1 0	f:0.1	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	+	d:1.5	"0.10000000000000000000000000000015e31"
BigDecimal#- operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	-	d:1.5	"0.9999999999999999999999999999985e30"
BigDecimal#* operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	*	d:1.5	"0.15e31"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	/	d:1.5	"0.66666666666666666666666666666666666666666666667e30"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	<=>	d:1.5	1
BigDecimal#< operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	<	d:1.5	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	>=	d:1.5	true
BigDecimal#% operand on the left i:1000000000000000000000000000000 1.5	i:1000000000000000000000000000000	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	+	d:-2.5	"0.9999999999999999999999999999975e30"
BigDecimal#- operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	-	d:-2.5	"0.10000000000000000000000000000025e31"
BigDecimal#* operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	*	d:-2.5	"-0.25e31"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	/	d:-2.5	"-0.4e30"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	<=>	d:-2.5	1
BigDecimal#< operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	<	d:-2.5	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	>=	d:-2.5	true
BigDecimal#% operand on the left i:1000000000000000000000000000000 -2.5	i:1000000000000000000000000000000	%	d:-2.5	"0.0"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	+	d:3	"0.1000000000000000000000000000003e31"
BigDecimal#- operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	-	d:3	"0.999999999999999999999999999997e30"
BigDecimal#* operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	*	d:3	"0.3e31"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	/	d:3	"0.33333333333333333333333333333333333333333333333e30"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	<=>	d:3	1
BigDecimal#< operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	<	d:3	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	>=	d:3	true
BigDecimal#% operand on the left i:1000000000000000000000000000000 3	i:1000000000000000000000000000000	%	d:3	"0.1e1"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	+	d:1e-5	"0.100000000000000000000000000000000001e31"
BigDecimal#- operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	-	d:1e-5	"0.99999999999999999999999999999999999e30"
BigDecimal#* operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	*	d:1e-5	"0.1e26"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	/	d:1e-5	"0.1e36"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	<=>	d:1e-5	1
BigDecimal#< operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	<	d:1e-5	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	>=	d:1e-5	true
BigDecimal#% operand on the left i:1000000000000000000000000000000 1e-5	i:1000000000000000000000000000000	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	+	d:123456789.123456789	"0.1000000000000000000000123456789123456789e31"
BigDecimal#- operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	-	d:123456789.123456789	"0.999999999999999999999876543210876543211e30"
BigDecimal#* operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	*	d:123456789.123456789	"0.123456789123456789e39"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	/	d:123456789.123456789	"0.81000000656100006051510054987741500469447654191e22"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	<=>	d:123456789.123456789	1
BigDecimal#< operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	<	d:123456789.123456789	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	>=	d:123456789.123456789	true
BigDecimal#% operand on the left i:1000000000000000000000000000000 123456789.123456789	i:1000000000000000000000000000000	%	d:123456789.123456789	"0.678861000679861e6"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	*	d:Infinity	"Infinity"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	/	d:Infinity	"0.0"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	<=>	d:Infinity	-1
BigDecimal#< operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	<	d:Infinity	true
BigDecimal#>= operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	>=	d:Infinity	false
BigDecimal#% operand on the left i:1000000000000000000000000000000 Infinity	i:1000000000000000000000000000000	%	d:Infinity	"0.1e31"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	+	d:NaN	"NaN"
BigDecimal#- operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	-	d:NaN	"NaN"
BigDecimal#* operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	*	d:NaN	"NaN"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	<=>	d:NaN	nil
BigDecimal#< operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	<	d:NaN	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	>=	d:NaN	false
BigDecimal#% operand on the left i:1000000000000000000000000000000 NaN	i:1000000000000000000000000000000	%	d:NaN	"NaN"
BigDecimal#+ operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	+	d:0	"0.1e31"
BigDecimal#- operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	-	d:0	"0.1e31"
BigDecimal#* operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	*	d:0	"0.0"
BigDecimal#/ operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	/	d:0	"Infinity"
BigDecimal#<=> operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	<=>	d:0	1
BigDecimal#< operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	<	d:0	false
BigDecimal#>= operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	>=	d:0	true
BigDecimal#% operand on the left i:1000000000000000000000000000000 0	i:1000000000000000000000000000000	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ operand on the left f:1e20 1.5	f:1e20	+	d:1.5	"0.1000000000000000000015e21"
BigDecimal#- operand on the left f:1e20 1.5	f:1e20	-	d:1.5	"0.999999999999999999985e20"
BigDecimal#* operand on the left f:1e20 1.5	f:1e20	*	d:1.5	"0.15e21"
BigDecimal#/ operand on the left f:1e20 1.5	f:1e20	/	d:1.5	"0.6666666666666666666666666666666666667e20"
BigDecimal#<=> operand on the left f:1e20 1.5	f:1e20	<=>	d:1.5	1
BigDecimal#< operand on the left f:1e20 1.5	f:1e20	<	d:1.5	false
BigDecimal#>= operand on the left f:1e20 1.5	f:1e20	>=	d:1.5	true
BigDecimal#% operand on the left f:1e20 1.5	f:1e20	%	d:1.5	"0.1e1"
BigDecimal#+ operand on the left f:1e20 -2.5	f:1e20	+	d:-2.5	"0.999999999999999999975e20"
BigDecimal#- operand on the left f:1e20 -2.5	f:1e20	-	d:-2.5	"0.1000000000000000000025e21"
BigDecimal#* operand on the left f:1e20 -2.5	f:1e20	*	d:-2.5	"-0.25e21"
BigDecimal#/ operand on the left f:1e20 -2.5	f:1e20	/	d:-2.5	"-0.4e20"
BigDecimal#<=> operand on the left f:1e20 -2.5	f:1e20	<=>	d:-2.5	1
BigDecimal#< operand on the left f:1e20 -2.5	f:1e20	<	d:-2.5	false
BigDecimal#>= operand on the left f:1e20 -2.5	f:1e20	>=	d:-2.5	true
BigDecimal#% operand on the left f:1e20 -2.5	f:1e20	%	d:-2.5	"0.0"
BigDecimal#+ operand on the left f:1e20 3	f:1e20	+	d:3	"0.100000000000000000003e21"
BigDecimal#- operand on the left f:1e20 3	f:1e20	-	d:3	"0.99999999999999999997e20"
BigDecimal#* operand on the left f:1e20 3	f:1e20	*	d:3	"0.3e21"
BigDecimal#/ operand on the left f:1e20 3	f:1e20	/	d:3	"0.3333333333333333333333333333333333333e20"
BigDecimal#<=> operand on the left f:1e20 3	f:1e20	<=>	d:3	1
BigDecimal#< operand on the left f:1e20 3	f:1e20	<	d:3	false
BigDecimal#>= operand on the left f:1e20 3	f:1e20	>=	d:3	true
BigDecimal#% operand on the left f:1e20 3	f:1e20	%	d:3	"0.1e1"
BigDecimal#+ operand on the left f:1e20 1e-5	f:1e20	+	d:1e-5	"0.10000000000000000000000001e21"
BigDecimal#- operand on the left f:1e20 1e-5	f:1e20	-	d:1e-5	"0.9999999999999999999999999e20"
BigDecimal#* operand on the left f:1e20 1e-5	f:1e20	*	d:1e-5	"0.1e16"
BigDecimal#/ operand on the left f:1e20 1e-5	f:1e20	/	d:1e-5	"0.1e26"
BigDecimal#<=> operand on the left f:1e20 1e-5	f:1e20	<=>	d:1e-5	1
BigDecimal#< operand on the left f:1e20 1e-5	f:1e20	<	d:1e-5	false
BigDecimal#>= operand on the left f:1e20 1e-5	f:1e20	>=	d:1e-5	true
BigDecimal#% operand on the left f:1e20 1e-5	f:1e20	%	d:1e-5	"0.0"
BigDecimal#+ operand on the left f:1e20 123456789.123456789	f:1e20	+	d:123456789.123456789	"0.100000000000123456789123456789e21"
BigDecimal#- operand on the left f:1e20 123456789.123456789	f:1e20	-	d:123456789.123456789	"0.99999999999876543210876543211e20"
BigDecimal#* operand on the left f:1e20 123456789.123456789	f:1e20	*	d:123456789.123456789	"0.123456789123456789e29"
BigDecimal#/ operand on the left f:1e20 123456789.123456789	f:1e20	/	d:123456789.123456789	"0.8100000065610000605151005498774150047e12"
BigDecimal#<=> operand on the left f:1e20 123456789.123456789	f:1e20	<=>	d:123456789.123456789	1
BigDecimal#< operand on the left f:1e20 123456789.123456789	f:1e20	<	d:123456789.123456789	false
BigDecimal#>= operand on the left f:1e20 123456789.123456789	f:1e20	>=	d:123456789.123456789	true
BigDecimal#% operand on the left f:1e20 123456789.123456789	f:1e20	%	d:123456789.123456789	"0.7471000007371e4"
BigDecimal#+ operand on the left f:1e20 Infinity	f:1e20	+	d:Infinity	"Infinity"
BigDecimal#- operand on the left f:1e20 Infinity	f:1e20	-	d:Infinity	"-Infinity"
BigDecimal#* operand on the left f:1e20 Infinity	f:1e20	*	d:Infinity	"Infinity"
BigDecimal#/ operand on the left f:1e20 Infinity	f:1e20	/	d:Infinity	"0.0"
BigDecimal#<=> operand on the left f:1e20 Infinity	f:1e20	<=>	d:Infinity	-1
BigDecimal#< operand on the left f:1e20 Infinity	f:1e20	<	d:Infinity	true
BigDecimal#>= operand on the left f:1e20 Infinity	f:1e20	>=	d:Infinity	false
BigDecimal#% operand on the left f:1e20 Infinity	f:1e20	%	d:Infinity	"0.1e21"
BigDecimal#+ operand on the left f:1e20 NaN	f:1e20	+	d:NaN	"NaN"
BigDecimal#- operand on the left f:1e20 NaN	f:1e20	-	d:NaN	"NaN"
BigDecimal#* operand on the left f:1e20 NaN	f:1e20	*	d:NaN	"NaN"
BigDecimal#/ operand on the left f:1e20 NaN	f:1e20	/	d:NaN	"NaN"
BigDecimal#<=> operand on the left f:1e20 NaN	f:1e20	<=>	d:NaN	nil
BigDecimal#< operand on the left f:1e20 NaN	f:1e20	<	d:NaN	false
BigDecimal#>= operand on the left f:1e20 NaN	f:1e20	>=	d:NaN	false
BigDecimal#% operand on the left f:1e20 NaN	f:1e20	%	d:NaN	"NaN"
BigDecimal#+ operand on the left f:1e20 0	f:1e20	+	d:0	"0.1e21"
BigDecimal#- operand on the left f:1e20 0	f:1e20	-	d:0	"0.1e21"
BigDecimal#* operand on the left f:1e20 0	f:1e20	*	d:0	"0.0"
BigDecimal#/ operand on the left f:1e20 0	f:1e20	/	d:0	"Infinity"
BigDecimal#<=> operand on the left f:1e20 0	f:1e20	<=>	d:0	1
BigDecimal#< operand on the left f:1e20 0	f:1e20	<	d:0	false
BigDecimal#>= operand on the left f:1e20 0	f:1e20	>=	d:0	true
BigDecimal#% operand on the left f:1e20 0	f:1e20	%	d:0	!ZeroDivisionError: divided by 0
BigDecimal#+ rational on the left r:1/3 1.5	r:1/3	+	d:1.5	"0.183333333333333333333333333333333e1"
BigDecimal#* rational on the left r:1/3 1.5	r:1/3	*	d:1.5	"0.499999999999999999999999999999995e0"
BigDecimal#<=> rational on the left r:1/3 1.5	r:1/3	<=>	d:1.5	-1
BigDecimal#+ rational on the left r:1/3 -2.5	r:1/3	+	d:-2.5	"-0.216666666666666666666666666666667e1"
BigDecimal#* rational on the left r:1/3 -2.5	r:1/3	*	d:-2.5	"-0.833333333333333333333333333333325e0"
BigDecimal#<=> rational on the left r:1/3 -2.5	r:1/3	<=>	d:-2.5	1
BigDecimal#+ rational on the left r:1/3 3	r:1/3	+	d:3	"0.333333333333333333333333333333333e1"
BigDecimal#* rational on the left r:1/3 3	r:1/3	*	d:3	"0.99999999999999999999999999999999e0"
BigDecimal#<=> rational on the left r:1/3 3	r:1/3	<=>	d:3	-1
BigDecimal#+ rational on the left r:1/3 123456789.123456789	r:1/3	+	d:123456789.123456789	"0.12345678945679012233333333333333333333333e9"
BigDecimal#* rational on the left r:1/3 123456789.123456789	r:1/3	*	d:123456789.123456789	"0.4115226304115226299999999999999958847736958847737e8"
BigDecimal#<=> rational on the left r:1/3 123456789.123456789	r:1/3	<=>	d:123456789.123456789	-1
BigDecimal#+ rational on the left r:-5/2 1.5	r:-5/2	+	d:1.5	"-0.1e1"
BigDecimal#* rational on the left r:-5/2 1.5	r:-5/2	*	d:1.5	"-0.375e1"
BigDecimal#<=> rational on the left r:-5/2 1.5	r:-5/2	<=>	d:1.5	-1
BigDecimal#+ rational on the left r:-5/2 -2.5	r:-5/2	+	d:-2.5	"-0.5e1"
BigDecimal#* rational on the left r:-5/2 -2.5	r:-5/2	*	d:-2.5	"0.625e1"
BigDecimal#<=> rational on the left r:-5/2 -2.5	r:-5/2	<=>	d:-2.5	0
BigDecimal#+ rational on the left r:-5/2 3	r:-5/2	+	d:3	"0.5e0"
BigDecimal#* rational on the left r:-5/2 3	r:-5/2	*	d:3	"-0.75e1"
BigDecimal#<=> rational on the left r:-5/2 3	r:-5/2	<=>	d:3	-1
BigDecimal#+ rational on the left r:-5/2 123456789.123456789	r:-5/2	+	d:123456789.123456789	"0.123456786623456789e9"
BigDecimal#* rational on the left r:-5/2 123456789.123456789	r:-5/2	*	d:123456789.123456789	"-0.3086419728086419725e9"
BigDecimal#<=> rational on the left r:-5/2 123456789.123456789	r:-5/2	<=>	d:123456789.123456789	-1
BigDecimal#+ invalid operand s:a	d:1	+	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#- invalid operand s:a	d:1	-	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#* invalid operand s:a	d:1	*	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#/ invalid operand s:a	d:1	/	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#% invalid operand s:a	d:1	%	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#divmod invalid operand s:a	d:1	divmod	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#remainder invalid operand s:a	d:1	remainder	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#div invalid operand s:a	d:1	div	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#quo invalid operand s:a	d:1	quo	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#coerce invalid operand s:a	d:1	coerce	s:a	!TypeError: String can't be coerced into BigDecimal
BigDecimal#< invalid operand s:a	d:1	<	s:a	!ArgumentError: comparison of BigDecimal with String failed
BigDecimal#> invalid operand s:a	d:1	>	s:a	!ArgumentError: comparison of BigDecimal with String failed
BigDecimal#<= invalid operand s:a	d:1	<=	s:a	!ArgumentError: comparison of BigDecimal with String failed
BigDecimal#>= invalid operand s:a	d:1	>=	s:a	!ArgumentError: comparison of BigDecimal with String failed
BigDecimal#== invalid operand s:a	d:1	==	s:a	false
BigDecimal#<=> invalid operand s:a	d:1	<=>	s:a	nil
BigDecimal#eql? invalid operand s:a	d:1	eql?	s:a	false
BigDecimal#=== invalid operand s:a	d:1	===	s:a	false
BigDecimal#+ invalid operand N	d:1	+	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#- invalid operand N	d:1	-	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#* invalid operand N	d:1	*	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#/ invalid operand N	d:1	/	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#% invalid operand N	d:1	%	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#divmod invalid operand N	d:1	divmod	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#remainder invalid operand N	d:1	remainder	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#div invalid operand N	d:1	div	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#quo invalid operand N	d:1	quo	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#coerce invalid operand N	d:1	coerce	N	!TypeError: nil can't be coerced into BigDecimal
BigDecimal#< invalid operand N	d:1	<	N	!ArgumentError: comparison of BigDecimal with nil failed
BigDecimal#> invalid operand N	d:1	>	N	!ArgumentError: comparison of BigDecimal with nil failed
BigDecimal#<= invalid operand N	d:1	<=	N	!ArgumentError: comparison of BigDecimal with nil failed
BigDecimal#>= invalid operand N	d:1	>=	N	!ArgumentError: comparison of BigDecimal with nil failed
BigDecimal#== invalid operand N	d:1	==	N	false
BigDecimal#<=> invalid operand N	d:1	<=>	N	nil
BigDecimal#eql? invalid operand N	d:1	eql?	N	false
BigDecimal#=== invalid operand N	d:1	===	N	false
BigDecimal#+ invalid operand y:a	d:1	+	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#- invalid operand y:a	d:1	-	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#* invalid operand y:a	d:1	*	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#/ invalid operand y:a	d:1	/	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#% invalid operand y:a	d:1	%	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#divmod invalid operand y:a	d:1	divmod	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#remainder invalid operand y:a	d:1	remainder	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#div invalid operand y:a	d:1	div	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#quo invalid operand y:a	d:1	quo	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#coerce invalid operand y:a	d:1	coerce	y:a	!TypeError: :a can't be coerced into BigDecimal
BigDecimal#< invalid operand y:a	d:1	<	y:a	!ArgumentError: comparison of BigDecimal with :a failed
BigDecimal#> invalid operand y:a	d:1	>	y:a	!ArgumentError: comparison of BigDecimal with :a failed
BigDecimal#<= invalid operand y:a	d:1	<=	y:a	!ArgumentError: comparison of BigDecimal with :a failed
BigDecimal#>= invalid operand y:a	d:1	>=	y:a	!ArgumentError: comparison of BigDecimal with :a failed
BigDecimal#== invalid operand y:a	d:1	==	y:a	false
BigDecimal#<=> invalid operand y:a	d:1	<=>	y:a	nil
BigDecimal#eql? invalid operand y:a	d:1	eql?	y:a	false
BigDecimal#=== invalid operand y:a	d:1	===	y:a	false
BigDecimal#+ invalid operand o:plain	d:1	+	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#- invalid operand o:plain	d:1	-	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#* invalid operand o:plain	d:1	*	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#/ invalid operand o:plain	d:1	/	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#% invalid operand o:plain	d:1	%	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#divmod invalid operand o:plain	d:1	divmod	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#remainder invalid operand o:plain	d:1	remainder	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#div invalid operand o:plain	d:1	div	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#quo invalid operand o:plain	d:1	quo	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#coerce invalid operand o:plain	d:1	coerce	o:plain	!TypeError: Object can't be coerced into BigDecimal
BigDecimal#< invalid operand o:plain	d:1	<	o:plain	!ArgumentError: comparison of BigDecimal with Object failed
BigDecimal#> invalid operand o:plain	d:1	>	o:plain	!ArgumentError: comparison of BigDecimal with Object failed
BigDecimal#<= invalid operand o:plain	d:1	<=	o:plain	!ArgumentError: comparison of BigDecimal with Object failed
BigDecimal#>= invalid operand o:plain	d:1	>=	o:plain	!ArgumentError: comparison of BigDecimal with Object failed
BigDecimal#== invalid operand o:plain	d:1	==	o:plain	false
BigDecimal#<=> invalid operand o:plain	d:1	<=>	o:plain	nil
BigDecimal#eql? invalid operand o:plain	d:1	eql?	o:plain	false
BigDecimal#=== invalid operand o:plain	d:1	===	o:plain	false
BigDecimal#+ custom coerce seven	d:2	+	o:seven	"0.9e1"
BigDecimal#* custom coerce seven	d:2	*	o:seven	"0.14e2"
BigDecimal#<=> custom coerce seven	d:2	<=>	o:seven	-1
BigDecimal#== custom coerce seven	d:2	==	o:seven	false
BigDecimal#< custom coerce seven	d:2	<	o:seven	true
BigDecimal#coerce custom coerce seven	d:2	coerce	o:seven	!TypeError: CoerceSeven can't be coerced into BigDecimal
BigDecimal#+ custom coerce two	d:2	+	o:two	"0.4e1"
BigDecimal#* custom coerce two	d:2	*	o:two	"0.4e1"
BigDecimal#<=> custom coerce two	d:2	<=>	o:two	0
BigDecimal#== custom coerce two	d:2	==	o:two	true
BigDecimal#< custom coerce two	d:2	<	o:two	false
BigDecimal#coerce custom coerce two	d:2	coerce	o:two	!TypeError: CoerceTwo can't be coerced into BigDecimal
BigDecimal#+ custom coerce nope	d:2	+	o:nope	!TypeError: coerce must return [x, y]
BigDecimal#* custom coerce nope	d:2	*	o:nope	!TypeError: coerce must return [x, y]
BigDecimal#<=> custom coerce nope	d:2	<=>	o:nope	!TypeError: coerce must return [x, y]
BigDecimal#== custom coerce nope	d:2	==	o:nope	!TypeError: coerce must return [x, y]
BigDecimal#< custom coerce nope	d:2	<	o:nope	!TypeError: coerce must return [x, y]
BigDecimal#coerce custom coerce nope	d:2	coerce	o:nope	!TypeError: CoerceNope can't be coerced into BigDecimal
BigDecimal#+ custom coerce nil	d:2	+	o:nil	!TypeError: coerce must return [x, y]
BigDecimal#* custom coerce nil	d:2	*	o:nil	!TypeError: coerce must return [x, y]
BigDecimal#<=> custom coerce nil	d:2	<=>	o:nil	nil
BigDecimal#== custom coerce nil	d:2	==	o:nil	false
BigDecimal#< custom coerce nil	d:2	<	o:nil	!ArgumentError: comparison of BigDecimal with CoerceNil failed
BigDecimal#coerce custom coerce nil	d:2	coerce	o:nil	!TypeError: CoerceNil can't be coerced into BigDecimal
BigDecimal#/ negative zero	d:-0	/	i:5	"-0.0"
BigDecimal#/ zero by zero	d:0	/	i:0	"NaN"
BigDecimal#/ zero divide exception mode	%exc=i:16	d:1	/	d:0	!FloatDomainError: Divide by zero
BigDecimal#/ zero by zero NaN exception mode	%exc=i:2	d:0	/	d:0	!FloatDomainError: Computation results to 'NaN'
BigDecimal#/ zero by zero zerodivide exception mode	%exc=i:16	d:0	/	d:0	"NaN"
BigDecimal#+ infinity exception mode	%exc=i:1	d:1	+	d:Infinity	!FloatDomainError: Computation results to 'Infinity'
BigDecimal#+ NaN exception mode	%exc=i:2	d:1	+	d:NaN	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#* zero infinity exception mode	%exc=i:2	d:0	*	d:Infinity	!FloatDomainError: Computation results to 'NaN'
BigDecimal#- infinity infinity exception mode	%exc=i:2	d:Infinity	-	d:Infinity	!FloatDomainError: Computation results to 'NaN'
BigDecimal#/ by infinity exception mode	%exc=i:1	d:1	/	d:Infinity	!FloatDomainError: Computation results to '-Infinity'
BigDecimal#abs infinity exception mode	%exc=i:1	d:Infinity	abs	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#-@ NaN exception mode	%exc=i:2	d:NaN	-@	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#frac infinity exception mode	%exc=i:1	d:Infinity	frac	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#floor NaN exception mode	%exc=i:2	d:NaN	floor	i:2	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#add NaN exception mode	%exc=i:2	d:NaN	add	i:1	i:3	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#coerce NaN exception mode	%exc=i:2	d:1	coerce	f:nan	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#<=> NaN float exception mode	%exc=i:2	d:1	<=>	f:nan	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#+ other exception mode	%exc=i:16	d:1	@arith	d:Infinity	["Infinity", "-Infinity", "Infinity", "0.0"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#add precops 111111.111 1 0	d:111111.111	@precops	d:1	i:0	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#add precops 111111.111 1 1	d:111111.111	@precops	d:1	i:1	["0.1e6", "0.1e6", "0.1e6", "0.1e6", "0.1e6"]
BigDecimal#add precops 111111.111 1 2	d:111111.111	@precops	d:1	i:2	["0.11e6", "0.11e6", "0.11e6", "0.11e6", "0.11e6"]
BigDecimal#add precops 111111.111 1 3	d:111111.111	@precops	d:1	i:3	["0.111e6", "0.111e6", "0.111e6", "0.111e6", "0.111e6"]
BigDecimal#add precops 111111.111 1 5	d:111111.111	@precops	d:1	i:5	["0.11111e6", "0.11111e6", "0.11111e6", "0.11111e6", "0.11111e6"]
BigDecimal#add precops 111111.111 1 10	d:111111.111	@precops	d:1	i:10	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#add precops 111111.111 1 16	d:111111.111	@precops	d:1	i:16	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#add precops 111111.111 1 20	d:111111.111	@precops	d:1	i:20	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#add precops 111111.111 1 40	d:111111.111	@precops	d:1	i:40	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#add precops 555555.555 3 0	d:555555.555	@precops	d:3	i:0	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#add precops 555555.555 3 1	d:555555.555	@precops	d:3	i:1	["0.6e6", "0.6e6", "0.2e7", "0.2e6", "0.2e6"]
BigDecimal#add precops 555555.555 3 2	d:555555.555	@precops	d:3	i:2	["0.56e6", "0.56e6", "0.17e7", "0.19e6", "0.19e6"]
BigDecimal#add precops 555555.555 3 3	d:555555.555	@precops	d:3	i:3	["0.556e6", "0.556e6", "0.167e7", "0.185e6", "0.185e6"]
BigDecimal#add precops 555555.555 3 5	d:555555.555	@precops	d:3	i:5	["0.55556e6", "0.55555e6", "0.16667e7", "0.18519e6", "0.18519e6"]
BigDecimal#add precops 555555.555 3 10	d:555555.555	@precops	d:3	i:10	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#add precops 555555.555 3 16	d:555555.555	@precops	d:3	i:16	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#add precops 555555.555 3 20	d:555555.555	@precops	d:3	i:20	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#add precops 555555.555 3 40	d:555555.555	@precops	d:3	i:40	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#add precops 1.23456789 9.87654321 0	d:1.23456789	@precops	d:9.87654321	i:0	["0.111111111e2", "-0.864197532e1", "0.121932631112635269e2", "0.12499999886093750001423828124982e0", "0.12499999886093750001423828124982e0"]
BigDecimal#add precops 1.23456789 9.87654321 1	d:1.23456789	@precops	d:9.87654321	i:1	["0.1e2", "-0.9e1", "0.1e2", "0.1e0", "0.1e0"]
BigDecimal#add precops 1.23456789 9.87654321 2	d:1.23456789	@precops	d:9.87654321	i:2	["0.11e2", "-0.86e1", "0.12e2", "0.12e0", "0.12e0"]
BigDecimal#add precops 1.23456789 9.87654321 3	d:1.23456789	@precops	d:9.87654321	i:3	["0.111e2", "-0.864e1", "0.122e2", "0.125e0", "0.125e0"]
BigDecimal#add precops 1.23456789 9.87654321 5	d:1.23456789	@precops	d:9.87654321	i:5	["0.11111e2", "-0.8642e1", "0.12193e2", "0.125e0", "0.125e0"]
BigDecimal#add precops 1.23456789 9.87654321 10	d:1.23456789	@precops	d:9.87654321	i:10	["0.111111111e2", "-0.864197532e1", "0.1219326311e2", "0.1249999989e0", "0.1249999989e0"]
BigDecimal#add precops 1.23456789 9.87654321 16	d:1.23456789	@precops	d:9.87654321	i:16	["0.111111111e2", "-0.864197532e1", "0.1219326311126353e2", "0.1249999988609375e0", "0.1249999988609375e0"]
BigDecimal#add precops 1.23456789 9.87654321 20	d:1.23456789	@precops	d:9.87654321	i:20	["0.111111111e2", "-0.864197532e1", "0.121932631112635269e2", "0.12499999886093750001e0", "0.12499999886093750001e0"]
BigDecimal#add precops 1.23456789 9.87654321 40	d:1.23456789	@precops	d:9.87654321	i:40	["0.111111111e2", "-0.864197532e1", "0.121932631112635269e2", "0.1249999988609375000142382812498220214844e0", "0.1249999988609375000142382812498220214844e0"]
BigDecimal#add precops 1 3 0	d:1	@precops	d:3	i:0	["0.4e1", "-0.2e1", "0.3e1", "0.33333333333333333333333333333333e0", "0.33333333333333333333333333333333e0"]
BigDecimal#add precops 1 3 1	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.3e0"]
BigDecimal#add precops 1 3 2	d:1	@precops	d:3	i:2	["0.4e1", "-0.2e1", "0.3e1", "0.33e0", "0.33e0"]
BigDecimal#add precops 1 3 3	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.333e0"]
BigDecimal#add precops 1 3 5	d:1	@precops	d:3	i:5	["0.4e1", "-0.2e1", "0.3e1", "0.33333e0", "0.33333e0"]
BigDecimal#add precops 1 3 10	d:1	@precops	d:3	i:10	["0.4e1", "-0.2e1", "0.3e1", "0.3333333333e0", "0.3333333333e0"]
BigDecimal#add precops 1 3 16	d:1	@precops	d:3	i:16	["0.4e1", "-0.2e1", "0.3e1", "0.3333333333333333e0", "0.3333333333333333e0"]
BigDecimal#add precops 1 3 20	d:1	@precops	d:3	i:20	["0.4e1", "-0.2e1", "0.3e1", "0.33333333333333333333e0", "0.33333333333333333333e0"]
BigDecimal#add precops 1 3 40	d:1	@precops	d:3	i:40	["0.4e1", "-0.2e1", "0.3e1", "0.3333333333333333333333333333333333333333e0", "0.3333333333333333333333333333333333333333e0"]
BigDecimal#add precops 2 3 0	d:2	@precops	d:3	i:0	["0.5e1", "-0.1e1", "0.6e1", "0.66666666666666666666666666666667e0", "0.66666666666666666666666666666667e0"]
BigDecimal#add precops 2 3 1	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.7e0"]
BigDecimal#add precops 2 3 2	d:2	@precops	d:3	i:2	["0.5e1", "-0.1e1", "0.6e1", "0.67e0", "0.67e0"]
BigDecimal#add precops 2 3 3	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.667e0"]
BigDecimal#add precops 2 3 5	d:2	@precops	d:3	i:5	["0.5e1", "-0.1e1", "0.6e1", "0.66667e0", "0.66667e0"]
BigDecimal#add precops 2 3 10	d:2	@precops	d:3	i:10	["0.5e1", "-0.1e1", "0.6e1", "0.6666666667e0", "0.6666666667e0"]
BigDecimal#add precops 2 3 16	d:2	@precops	d:3	i:16	["0.5e1", "-0.1e1", "0.6e1", "0.6666666666666667e0", "0.6666666666666667e0"]
BigDecimal#add precops 2 3 20	d:2	@precops	d:3	i:20	["0.5e1", "-0.1e1", "0.6e1", "0.66666666666666666667e0", "0.66666666666666666667e0"]
BigDecimal#add precops 2 3 40	d:2	@precops	d:3	i:40	["0.5e1", "-0.1e1", "0.6e1", "0.6666666666666666666666666666666666666667e0", "0.6666666666666666666666666666666666666667e0"]
BigDecimal#add precops -1 3 0	d:-1	@precops	d:3	i:0	["0.2e1", "-0.4e1", "-0.3e1", "-0.33333333333333333333333333333333e0", "-0.33333333333333333333333333333333e0"]
BigDecimal#add precops -1 3 1	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.3e0", "-0.3e0"]
BigDecimal#add precops -1 3 2	d:-1	@precops	d:3	i:2	["0.2e1", "-0.4e1", "-0.3e1", "-0.33e0", "-0.33e0"]
BigDecimal#add precops -1 3 3	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.333e0", "-0.333e0"]
BigDecimal#add precops -1 3 5	d:-1	@precops	d:3	i:5	["0.2e1", "-0.4e1", "-0.3e1", "-0.33333e0", "-0.33333e0"]
BigDecimal#add precops -1 3 10	d:-1	@precops	d:3	i:10	["0.2e1", "-0.4e1", "-0.3e1", "-0.3333333333e0", "-0.3333333333e0"]
BigDecimal#add precops -1 3 16	d:-1	@precops	d:3	i:16	["0.2e1", "-0.4e1", "-0.3e1", "-0.3333333333333333e0", "-0.3333333333333333e0"]
BigDecimal#add precops -1 3 20	d:-1	@precops	d:3	i:20	["0.2e1", "-0.4e1", "-0.3e1", "-0.33333333333333333333e0", "-0.33333333333333333333e0"]
BigDecimal#add precops -1 3 40	d:-1	@precops	d:3	i:40	["0.2e1", "-0.4e1", "-0.3e1", "-0.3333333333333333333333333333333333333333e0", "-0.3333333333333333333333333333333333333333e0"]
BigDecimal#add precops 22 7 0	d:22	@precops	d:7	i:0	["0.29e2", "0.15e2", "0.154e3", "0.31428571428571428571428571428571e1", "0.31428571428571428571428571428571e1"]
BigDecimal#add precops 22 7 1	d:22	@precops	d:7	i:1	["0.3e2", "0.2e2", "0.2e3", "0.3e1", "0.3e1"]
BigDecimal#add precops 22 7 2	d:22	@precops	d:7	i:2	["0.29e2", "0.15e2", "0.15e3", "0.31e1", "0.31e1"]
BigDecimal#add precops 22 7 3	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.314e1", "0.314e1"]
BigDecimal#add precops 22 7 5	d:22	@precops	d:7	i:5	["0.29e2", "0.15e2", "0.154e3", "0.31429e1", "0.31429e1"]
BigDecimal#add precops 22 7 10	d:22	@precops	d:7	i:10	["0.29e2", "0.15e2", "0.154e3", "0.3142857143e1", "0.3142857143e1"]
BigDecimal#add precops 22 7 16	d:22	@precops	d:7	i:16	["0.29e2", "0.15e2", "0.154e3", "0.3142857142857143e1", "0.3142857142857143e1"]
BigDecimal#add precops 22 7 20	d:22	@precops	d:7	i:20	["0.29e2", "0.15e2", "0.154e3", "0.31428571428571428571e1", "0.31428571428571428571e1"]
BigDecimal#add precops 22 7 40	d:22	@precops	d:7	i:40	["0.29e2", "0.15e2", "0.154e3", "0.3142857142857142857142857142857142857143e1", "0.3142857142857142857142857142857142857143e1"]
BigDecimal#add precops 1e30 1e-30 0	d:1e30	@precops	d:1e-30	i:0	["0.1000000000000000000000000000000000000000000000000000000000001e31", "0.999999999999999999999999999999999999999999999999999999999999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 1	d:1e30	@precops	d:1e-30	i:1	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 2	d:1e30	@precops	d:1e-30	i:2	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 3	d:1e30	@precops	d:1e-30	i:3	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 5	d:1e30	@precops	d:1e-30	i:5	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 10	d:1e30	@precops	d:1e-30	i:10	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 16	d:1e30	@precops	d:1e-30	i:16	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 20	d:1e30	@precops	d:1e-30	i:20	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 1e30 1e-30 40	d:1e30	@precops	d:1e-30	i:40	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add precops 123456789.123456789 0.000000001 0	d:123456789.123456789	@precops	d:0.000000001	i:0	["0.12345678912345679e9", "0.123456789123456788e9", "0.123456789123456789e0", "0.123456789123456789e18", "0.123456789123456789e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 1	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.1e9", "0.1e9", "0.1e0", "0.1e18", "0.1e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 2	d:123456789.123456789	@precops	d:0.000000001	i:2	["0.12e9", "0.12e9", "0.12e0", "0.12e18", "0.12e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 3	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.123e9", "0.123e9", "0.123e0", "0.123e18", "0.123e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 5	d:123456789.123456789	@precops	d:0.000000001	i:5	["0.12346e9", "0.12346e9", "0.12346e0", "0.12346e18", "0.12346e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 10	d:123456789.123456789	@precops	d:0.000000001	i:10	["0.1234567891e9", "0.1234567891e9", "0.1234567891e0", "0.1234567891e18", "0.1234567891e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 16	d:123456789.123456789	@precops	d:0.000000001	i:16	["0.1234567891234568e9", "0.1234567891234568e9", "0.1234567891234568e0", "0.1234567891234568e18", "0.1234567891234568e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 20	d:123456789.123456789	@precops	d:0.000000001	i:20	["0.12345678912345679e9", "0.123456789123456788e9", "0.123456789123456789e0", "0.123456789123456789e18", "0.123456789123456789e18"]
BigDecimal#add precops 123456789.123456789 0.000000001 40	d:123456789.123456789	@precops	d:0.000000001	i:40	["0.12345678912345679e9", "0.123456789123456788e9", "0.123456789123456789e0", "0.123456789123456789e18", "0.123456789123456789e18"]
BigDecimal#add precops 0.5 0.25 0	d:0.5	@precops	d:0.25	i:0	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 1	d:0.5	@precops	d:0.25	i:1	["0.8e0", "0.3e0", "0.1e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 2	d:0.5	@precops	d:0.25	i:2	["0.75e0", "0.25e0", "0.13e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 3	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 5	d:0.5	@precops	d:0.25	i:5	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 10	d:0.5	@precops	d:0.25	i:10	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 16	d:0.5	@precops	d:0.25	i:16	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 20	d:0.5	@precops	d:0.25	i:20	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 0.5 0.25 40	d:0.5	@precops	d:0.25	i:40	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add precops 9.99 0.01 0	d:9.99	@precops	d:0.01	i:0	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops 9.99 0.01 1	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add precops 9.99 0.01 2	d:9.99	@precops	d:0.01	i:2	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add precops 9.99 0.01 3	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops 9.99 0.01 5	d:9.99	@precops	d:0.01	i:5	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops 9.99 0.01 10	d:9.99	@precops	d:0.01	i:10	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops 9.99 0.01 16	d:9.99	@precops	d:0.01	i:16	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops 9.99 0.01 20	d:9.99	@precops	d:0.01	i:20	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops 9.99 0.01 40	d:9.99	@precops	d:0.01	i:40	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add precops -9.99 0.01 0	d:-9.99	@precops	d:0.01	i:0	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops -9.99 0.01 1	d:-9.99	@precops	d:0.01	i:1	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add precops -9.99 0.01 2	d:-9.99	@precops	d:0.01	i:2	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add precops -9.99 0.01 3	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops -9.99 0.01 5	d:-9.99	@precops	d:0.01	i:5	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops -9.99 0.01 10	d:-9.99	@precops	d:0.01	i:10	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops -9.99 0.01 16	d:-9.99	@precops	d:0.01	i:16	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops -9.99 0.01 20	d:-9.99	@precops	d:0.01	i:20	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops -9.99 0.01 40	d:-9.99	@precops	d:0.01	i:40	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add precops 1e100 1 0	d:1e100	@precops	d:1	i:0	["0.10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001e101", "0.9999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999e100", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 1	d:1e100	@precops	d:1	i:1	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 2	d:1e100	@precops	d:1	i:2	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 3	d:1e100	@precops	d:1	i:3	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 5	d:1e100	@precops	d:1	i:5	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 10	d:1e100	@precops	d:1	i:10	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 16	d:1e100	@precops	d:1	i:16	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 20	d:1e100	@precops	d:1	i:20	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1e100 1 40	d:1e100	@precops	d:1	i:40	["0.1e101", "0.1e101", "0.1e101", "0.1e101", "0.1e101"]
BigDecimal#add precops 1 1e100 0	d:1	@precops	d:1e100	i:0	["0.10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001e101", "-0.9999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999e100", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 1	d:1	@precops	d:1e100	i:1	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 2	d:1	@precops	d:1e100	i:2	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 3	d:1	@precops	d:1e100	i:3	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 5	d:1	@precops	d:1e100	i:5	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 10	d:1	@precops	d:1e100	i:10	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 16	d:1	@precops	d:1e100	i:16	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 20	d:1	@precops	d:1e100	i:20	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 1e100 40	d:1	@precops	d:1e100	i:40	["0.1e101", "-0.1e101", "0.1e101", "0.1e-99", "0.1e-99"]
BigDecimal#add precops 1 -1e-100 0	d:1	@precops	d:-1e-100	i:0	["0.9999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999e0", "0.10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 1	d:1	@precops	d:-1e-100	i:1	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 2	d:1	@precops	d:-1e-100	i:2	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 3	d:1	@precops	d:-1e-100	i:3	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 5	d:1	@precops	d:-1e-100	i:5	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 10	d:1	@precops	d:-1e-100	i:10	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 16	d:1	@precops	d:-1e-100	i:16	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 20	d:1	@precops	d:-1e-100	i:20	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 1 -1e-100 40	d:1	@precops	d:-1e-100	i:40	["0.1e1", "0.1e1", "-0.1e-99", "-0.1e101", "-0.1e101"]
BigDecimal#add precops 12345.6789 -12345.6788 0	d:12345.6789	@precops	d:-12345.6788	i:0	["0.1e-3", "0.246913577e5", "-0.15241578626733732e9", "-0.1000000008100000139320002396304e1", "-0.1000000008100000139320002396304e1"]
BigDecimal#add precops 12345.6789 -12345.6788 1	d:12345.6789	@precops	d:-12345.6788	i:1	["0.1e-3", "0.2e5", "-0.2e9", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 12345.6789 -12345.6788 2	d:12345.6789	@precops	d:-12345.6788	i:2	["0.1e-3", "0.25e5", "-0.15e9", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 12345.6789 -12345.6788 3	d:12345.6789	@precops	d:-12345.6788	i:3	["0.1e-3", "0.247e5", "-0.152e9", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 12345.6789 -12345.6788 5	d:12345.6789	@precops	d:-12345.6788	i:5	["0.1e-3", "0.24691e5", "-0.15242e9", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 12345.6789 -12345.6788 10	d:12345.6789	@precops	d:-12345.6788	i:10	["0.1e-3", "0.246913577e5", "-0.1524157863e9", "-0.1000000008e1", "-0.1000000008e1"]
BigDecimal#add precops 12345.6789 -12345.6788 16	d:12345.6789	@precops	d:-12345.6788	i:16	["0.1e-3", "0.246913577e5", "-0.1524157862673373e9", "-0.10000000081e1", "-0.10000000081e1"]
BigDecimal#add precops 12345.6789 -12345.6788 20	d:12345.6789	@precops	d:-12345.6788	i:20	["0.1e-3", "0.246913577e5", "-0.15241578626733732e9", "-0.10000000081000001393e1", "-0.10000000081000001393e1"]
BigDecimal#add precops 12345.6789 -12345.6788 40	d:12345.6789	@precops	d:-12345.6788	i:40	["0.1e-3", "0.246913577e5", "-0.15241578626733732e9", "-0.100000000810000013932000239630404121643e1", "-0.100000000810000013932000239630404121643e1"]
BigDecimal#add precops 0 5 0	d:0	@precops	d:5	i:0	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 1	d:0	@precops	d:5	i:1	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 2	d:0	@precops	d:5	i:2	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 3	d:0	@precops	d:5	i:3	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 5	d:0	@precops	d:5	i:5	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 10	d:0	@precops	d:5	i:10	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 16	d:0	@precops	d:5	i:16	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 20	d:0	@precops	d:5	i:20	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 0 5 40	d:0	@precops	d:5	i:40	["0.5e1", "-0.5e1", "0.0", "0.0", "0.0"]
BigDecimal#add precops 5 0 0	d:5	@precops	d:0	i:0	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 1	d:5	@precops	d:0	i:1	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 2	d:5	@precops	d:0	i:2	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 3	d:5	@precops	d:0	i:3	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 5	d:5	@precops	d:0	i:5	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 10	d:5	@precops	d:0	i:10	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 16	d:5	@precops	d:0	i:16	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 20	d:5	@precops	d:0	i:20	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 5 0 40	d:5	@precops	d:0	i:40	["0.5e1", "0.5e1", "0.0", "Infinity", "Infinity"]
BigDecimal#add precops 99999999999 1 0	d:99999999999	@precops	d:1	i:0	["0.1e12", "0.99999999998e11", "0.99999999999e11", "0.99999999999e11", "0.99999999999e11"]
BigDecimal#add precops 99999999999 1 1	d:99999999999	@precops	d:1	i:1	["0.1e12", "0.1e12", "0.1e12", "0.1e12", "0.1e12"]
BigDecimal#add precops 99999999999 1 2	d:99999999999	@precops	d:1	i:2	["0.1e12", "0.1e12", "0.1e12", "0.1e12", "0.1e12"]
BigDecimal#add precops 99999999999 1 3	d:99999999999	@precops	d:1	i:3	["0.1e12", "0.1e12", "0.1e12", "0.1e12", "0.1e12"]
BigDecimal#add precops 99999999999 1 5	d:99999999999	@precops	d:1	i:5	["0.1e12", "0.1e12", "0.1e12", "0.1e12", "0.1e12"]
BigDecimal#add precops 99999999999 1 10	d:99999999999	@precops	d:1	i:10	["0.1e12", "0.1e12", "0.1e12", "0.1e12", "0.1e12"]
BigDecimal#add precops 99999999999 1 16	d:99999999999	@precops	d:1	i:16	["0.1e12", "0.99999999998e11", "0.99999999999e11", "0.99999999999e11", "0.99999999999e11"]
BigDecimal#add precops 99999999999 1 20	d:99999999999	@precops	d:1	i:20	["0.1e12", "0.99999999998e11", "0.99999999999e11", "0.99999999999e11", "0.99999999999e11"]
BigDecimal#add precops 99999999999 1 40	d:99999999999	@precops	d:1	i:40	["0.1e12", "0.99999999998e11", "0.99999999999e11", "0.99999999999e11", "0.99999999999e11"]
BigDecimal#add precops 5.5 -5.5 0	d:5.5	@precops	d:-5.5	i:0	["0.0", "0.11e2", "-0.3025e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 1	d:5.5	@precops	d:-5.5	i:1	["0.0", "0.1e2", "-0.3e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 2	d:5.5	@precops	d:-5.5	i:2	["0.0", "0.11e2", "-0.3e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 3	d:5.5	@precops	d:-5.5	i:3	["0.0", "0.11e2", "-0.303e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 5	d:5.5	@precops	d:-5.5	i:5	["0.0", "0.11e2", "-0.3025e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 10	d:5.5	@precops	d:-5.5	i:10	["0.0", "0.11e2", "-0.3025e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 16	d:5.5	@precops	d:-5.5	i:16	["0.0", "0.11e2", "-0.3025e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 20	d:5.5	@precops	d:-5.5	i:20	["0.0", "0.11e2", "-0.3025e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops 5.5 -5.5 40	d:5.5	@precops	d:-5.5	i:40	["0.0", "0.11e2", "-0.3025e2", "-0.1e1", "-0.1e1"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 0	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:0	["-0.652874703551855999999999999971428571428571428571428571428571e28", "-0.652874703551856000000000000028571428571428571428571428571429e28", "-0.18653562958624457142857142857143136946301522224e28", "-0.228506146243149599999999999999996572407806352756e29", "-0.228506146243149599999999999999996572407806352756e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 1	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:1	["-0.7e28", "-0.7e28", "-0.2e28", "-0.2e29", "-0.2e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 2	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:2	["-0.65e28", "-0.65e28", "-0.19e28", "-0.23e29", "-0.23e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 3	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:3	["-0.653e28", "-0.653e28", "-0.187e28", "-0.229e29", "-0.229e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 5	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:5	["-0.65287e28", "-0.65287e28", "-0.18654e28", "-0.22851e29", "-0.22851e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 10	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:10	["-0.6528747036e28", "-0.6528747036e28", "-0.1865356296e28", "-0.2285061462e29", "-0.2285061462e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 16	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:16	["-0.652874703551856e28", "-0.652874703551856e28", "-0.1865356295862446e28", "-0.2285061462431496e29", "-0.2285061462431496e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 20	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:20	["-0.652874703551856e28", "-0.652874703551856e28", "-0.18653562958624457143e28", "-0.2285061462431496e29", "-0.2285061462431496e29"]
BigDecimal#add precops -65287470355.18560e17 0.28571428571428571428571428571429 40	d:-65287470355.18560e17	@precops	d:0.28571428571428571428571428571429	i:40	["-0.6528747035518559999999999999714285714286e28", "-0.6528747035518560000000000000285714285714e28", "-0.186535629586244571428571428571431369463e28", "-0.2285061462431495999999999999999965724078e29", "-0.2285061462431495999999999999999965724078e29"]
BigDecimal#add rounding mode 1 111111.111 1 1	%mode=i:1	d:111111.111	@precops	d:1	i:1	["0.2e6", "0.2e6", "0.2e6", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 1 111111.111 1 3	%mode=i:1	d:111111.111	@precops	d:1	i:3	["0.112e6", "0.112e6", "0.112e6", "0.112e6", "0.112e6"]
BigDecimal#add rounding mode 1 111111.111 1 6	%mode=i:1	d:111111.111	@precops	d:1	i:6	["0.111113e6", "0.111111e6", "0.111112e6", "0.111112e6", "0.111112e6"]
BigDecimal#add rounding mode 1 111111.111 1 12	%mode=i:1	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 1 111111.111 1	%mode=i:1	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 1 555555.555 3 1	%mode=i:1	d:555555.555	@precops	d:3	i:1	["0.6e6", "0.6e6", "0.2e7", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 1 555555.555 3 3	%mode=i:1	d:555555.555	@precops	d:3	i:3	["0.556e6", "0.556e6", "0.167e7", "0.186e6", "0.186e6"]
BigDecimal#add rounding mode 1 555555.555 3 6	%mode=i:1	d:555555.555	@precops	d:3	i:6	["0.555559e6", "0.555553e6", "0.166667e7", "0.185186e6", "0.185186e6"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#add rounding mode 1 555555.555 3 12	%mode=i:1	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 1 555555.555 3	%mode=i:1	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 1 1.23456789 9.87654321 1	%mode=i:1	d:1.23456789	@precops	d:9.87654321	i:1	["0.2e2", "-0.9e1", "0.2e2", "0.2e0", "0.2e0"]
BigDecimal#add rounding mode 1 1.23456789 9.87654321 3	%mode=i:1	d:1.23456789	@precops	d:9.87654321	i:3	["0.112e2", "-0.865e1", "0.122e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 1 1.23456789 9.87654321 6	%mode=i:1	d:1.23456789	@precops	d:9.87654321	i:6	["0.111112e2", "-0.864198e1", "0.121933e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 1 1.23456789 9.87654321 12	%mode=i:1	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631113e2", "0.124999998861e0", "0.124999998861e0"]
BigDecimal#/ rounding mode 1 1.23456789 9.87654321	%mode=i:1	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124983e0"
BigDecimal#add rounding mode 1 1 3 1	%mode=i:1	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.4e0", "0.4e0"]
BigDecimal#add rounding mode 1 1 3 3	%mode=i:1	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.334e0", "0.334e0"]
BigDecimal#add rounding mode 1 1 3 6	%mode=i:1	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333334e0", "0.333334e0"]
BigDecimal#add rounding mode 1 1 3 12	%mode=i:1	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333334e0", "0.333333333334e0"]
BigDecimal#/ rounding mode 1 1 3	%mode=i:1	d:1	/	d:3	"0.33333333333333333333333333333334e0"
BigDecimal#add rounding mode 1 2 3 1	%mode=i:1	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.7e0"]
BigDecimal#add rounding mode 1 2 3 3	%mode=i:1	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.667e0"]
BigDecimal#add rounding mode 1 2 3 6	%mode=i:1	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666667e0", "0.666667e0"]
BigDecimal#add rounding mode 1 2 3 12	%mode=i:1	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666667e0", "0.666666666667e0"]
BigDecimal#/ rounding mode 1 2 3	%mode=i:1	d:2	/	d:3	"0.66666666666666666666666666666667e0"
BigDecimal#add rounding mode 1 -1 3 1	%mode=i:1	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.4e0", "-0.4e0"]
BigDecimal#add rounding mode 1 -1 3 3	%mode=i:1	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.334e0", "-0.334e0"]
BigDecimal#add rounding mode 1 -1 3 6	%mode=i:1	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333334e0", "-0.333334e0"]
BigDecimal#add rounding mode 1 -1 3 12	%mode=i:1	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333334e0", "-0.333333333334e0"]
BigDecimal#/ rounding mode 1 -1 3	%mode=i:1	d:-1	/	d:3	"-0.33333333333333333333333333333334e0"
BigDecimal#add rounding mode 1 22 7 1	%mode=i:1	d:22	@precops	d:7	i:1	["0.3e2", "0.2e2", "0.2e3", "0.4e1", "0.4e1"]
BigDecimal#add rounding mode 1 22 7 3	%mode=i:1	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.315e1", "0.315e1"]
BigDecimal#add rounding mode 1 22 7 6	%mode=i:1	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314286e1", "0.314286e1"]
BigDecimal#add rounding mode 1 22 7 12	%mode=i:1	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714286e1", "0.314285714286e1"]
BigDecimal#/ rounding mode 1 22 7	%mode=i:1	d:22	/	d:7	"0.31428571428571428571428571428572e1"
BigDecimal#add rounding mode 1 1e30 1e-30 1	%mode=i:1	d:1e30	@precops	d:1e-30	i:1	["0.2e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 1 1e30 1e-30 3	%mode=i:1	d:1e30	@precops	d:1e-30	i:3	["0.101e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 1 1e30 1e-30 6	%mode=i:1	d:1e30	@precops	d:1e-30	i:6	["0.100001e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 1 1e30 1e-30 12	%mode=i:1	d:1e30	@precops	d:1e-30	i:12	["0.100000000001e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 1 1e30 1e-30	%mode=i:1	d:1e30	/	d:1e-30	"0.1e61"
BigDecimal#add rounding mode 1 123456789.123456789 0.000000001 1	%mode=i:1	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.2e9", "0.2e9", "0.2e0", "0.2e18", "0.2e18"]
BigDecimal#add rounding mode 1 123456789.123456789 0.000000001 3	%mode=i:1	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.124e9", "0.124e9", "0.124e0", "0.124e18", "0.124e18"]
BigDecimal#add rounding mode 1 123456789.123456789 0.000000001 6	%mode=i:1	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123457e9", "0.123457e9", "0.123457e0", "0.123457e18", "0.123457e18"]
BigDecimal#add rounding mode 1 123456789.123456789 0.000000001 12	%mode=i:1	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789124e9", "0.123456789124e9", "0.123456789124e0", "0.123456789124e18", "0.123456789124e18"]
BigDecimal#/ rounding mode 1 123456789.123456789 0.000000001	%mode=i:1	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 1 0.5 0.25 1	%mode=i:1	d:0.5	@precops	d:0.25	i:1	["0.8e0", "0.3e0", "0.2e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 1 0.5 0.25 3	%mode=i:1	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 1 0.5 0.25 6	%mode=i:1	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 1 0.5 0.25 12	%mode=i:1	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 1 0.5 0.25	%mode=i:1	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 1 9.99 0.01 1	%mode=i:1	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add rounding mode 1 9.99 0.01 3	%mode=i:1	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 1 9.99 0.01 6	%mode=i:1	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 1 9.99 0.01 12	%mode=i:1	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 1 9.99 0.01	%mode=i:1	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 1 -9.99 0.01 1	%mode=i:1	d:-9.99	@precops	d:0.01	i:1	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add rounding mode 1 -9.99 0.01 3	%mode=i:1	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 1 -9.99 0.01 6	%mode=i:1	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 1 -9.99 0.01 12	%mode=i:1	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 1 -9.99 0.01	%mode=i:1	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#add rounding mode 2 111111.111 1 1	%mode=i:2	d:111111.111	@precops	d:1	i:1	["0.1e6", "0.1e6", "0.1e6", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 2 111111.111 1 3	%mode=i:2	d:111111.111	@precops	d:1	i:3	["0.111e6", "0.111e6", "0.111e6", "0.111e6", "0.111e6"]
BigDecimal#add rounding mode 2 111111.111 1 6	%mode=i:2	d:111111.111	@precops	d:1	i:6	["0.111112e6", "0.11111e6", "0.111111e6", "0.111111e6", "0.111111e6"]
BigDecimal#add rounding mode 2 111111.111 1 12	%mode=i:2	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 2 111111.111 1	%mode=i:2	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 2 555555.555 3 1	%mode=i:2	d:555555.555	@precops	d:3	i:1	["0.5e6", "0.5e6", "0.1e7", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 2 555555.555 3 3	%mode=i:2	d:555555.555	@precops	d:3	i:3	["0.555e6", "0.555e6", "0.166e7", "0.185e6", "0.185e6"]
BigDecimal#add rounding mode 2 555555.555 3 6	%mode=i:2	d:555555.555	@precops	d:3	i:6	["0.555558e6", "0.555552e6", "0.166666e7", "0.185185e6", "0.185185e6"]
BigDecimal#add rounding mode 2 555555.555 3 12	%mode=i:2	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 2 555555.555 3	%mode=i:2	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 2 1.23456789 9.87654321 1	%mode=i:2	d:1.23456789	@precops	d:9.87654321	i:1	["0.1e2", "-0.8e1", "0.1e2", "0.1e0", "0.1e0"]
BigDecimal#add rounding mode 2 1.23456789 9.87654321 3	%mode=i:2	d:1.23456789	@precops	d:9.87654321	i:3	["0.111e2", "-0.864e1", "0.121e2", "0.124e0", "0.124e0"]
BigDecimal#add rounding mode 2 1.23456789 9.87654321 6	%mode=i:2	d:1.23456789	@precops	d:9.87654321	i:6	["0.111111e2", "-0.864197e1", "0.121932e2", "0.124999e0", "0.124999e0"]
BigDecimal#add rounding mode 2 1.23456789 9.87654321 12	%mode=i:2	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631112e2", "0.12499999886e0", "0.12499999886e0"]
BigDecimal#/ rounding mode 2 1.23456789 9.87654321	%mode=i:2	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124982e0"
BigDecimal#add rounding mode 2 1 3 1	%mode=i:2	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.3e0"]
BigDecimal#add rounding mode 2 1 3 3	%mode=i:2	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.333e0"]
BigDecimal#add rounding mode 2 1 3 6	%mode=i:2	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333333e0", "0.333333e0"]
BigDecimal#add rounding mode 2 1 3 12	%mode=i:2	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333333e0", "0.333333333333e0"]
BigDecimal#/ rounding mode 2 1 3	%mode=i:2	d:1	/	d:3	"0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 2 2 3 1	%mode=i:2	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.6e0", "0.6e0"]
BigDecimal#add rounding mode 2 2 3 3	%mode=i:2	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.666e0", "0.666e0"]
BigDecimal#add rounding mode 2 2 3 6	%mode=i:2	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666666e0", "0.666666e0"]
BigDecimal#add rounding mode 2 2 3 12	%mode=i:2	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666666e0", "0.666666666666e0"]
BigDecimal#/ rounding mode 2 2 3	%mode=i:2	d:2	/	d:3	"0.66666666666666666666666666666666e0"
BigDecimal#add rounding mode 2 -1 3 1	%mode=i:2	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.3e0", "-0.3e0"]
BigDecimal#add rounding mode 2 -1 3 3	%mode=i:2	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.333e0", "-0.333e0"]
BigDecimal#add rounding mode 2 -1 3 6	%mode=i:2	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333e0", "-0.333333e0"]
BigDecimal#add rounding mode 2 -1 3 12	%mode=i:2	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333333e0", "-0.333333333333e0"]
BigDecimal#/ rounding mode 2 -1 3	%mode=i:2	d:-1	/	d:3	"-0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 2 22 7 1	%mode=i:2	d:22	@precops	d:7	i:1	["0.2e2", "0.1e2", "0.1e3", "0.3e1", "0.3e1"]
BigDecimal#add rounding mode 2 22 7 3	%mode=i:2	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.314e1", "0.314e1"]
BigDecimal#add rounding mode 2 22 7 6	%mode=i:2	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314285e1", "0.314285e1"]
BigDecimal#add rounding mode 2 22 7 12	%mode=i:2	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714285e1", "0.314285714285e1"]
BigDecimal#/ rounding mode 2 22 7	%mode=i:2	d:22	/	d:7	"0.31428571428571428571428571428571e1"
BigDecimal#add rounding mode 2 1e30 1e-30 1	%mode=i:2	d:1e30	@precops	d:1e-30	i:1	["0.1e31", "0.9e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 2 1e30 1e-30 3	%mode=i:2	d:1e30	@precops	d:1e-30	i:3	["0.1e31", "0.999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 2 1e30 1e-30 6	%mode=i:2	d:1e30	@precops	d:1e-30	i:6	["0.1e31", "0.999999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 2 1e30 1e-30 12	%mode=i:2	d:1e30	@precops	d:1e-30	i:12	["0.1e31", "0.999999999999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 2 1e30 1e-30	%mode=i:2	d:1e30	/	d:1e-30	"0.1e61"
BigDecimal#add rounding mode 2 123456789.123456789 0.000000001 1	%mode=i:2	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.1e9", "0.1e9", "0.1e0", "0.1e18", "0.1e18"]
BigDecimal#add rounding mode 2 123456789.123456789 0.000000001 3	%mode=i:2	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.123e9", "0.123e9", "0.123e0", "0.123e18", "0.123e18"]
BigDecimal#add rounding mode 2 123456789.123456789 0.000000001 6	%mode=i:2	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123456e9", "0.123456e9", "0.123456e0", "0.123456e18", "0.123456e18"]
BigDecimal#add rounding mode 2 123456789.123456789 0.000000001 12	%mode=i:2	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789123e9", "0.123456789123e9", "0.123456789123e0", "0.123456789123e18", "0.123456789123e18"]
BigDecimal#/ rounding mode 2 123456789.123456789 0.000000001	%mode=i:2	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 2 0.5 0.25 1	%mode=i:2	d:0.5	@precops	d:0.25	i:1	["0.7e0", "0.2e0", "0.1e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 2 0.5 0.25 3	%mode=i:2	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 2 0.5 0.25 6	%mode=i:2	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 2 0.5 0.25 12	%mode=i:2	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 2 0.5 0.25	%mode=i:2	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 2 9.99 0.01 1	%mode=i:2	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.9e1", "0.9e-1", "0.9e3", "0.9e3"]
BigDecimal#add rounding mode 2 9.99 0.01 3	%mode=i:2	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 2 9.99 0.01 6	%mode=i:2	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 2 9.99 0.01 12	%mode=i:2	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 2 9.99 0.01	%mode=i:2	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 2 -9.99 0.01 1	%mode=i:2	d:-9.99	@precops	d:0.01	i:1	["-0.9e1", "-0.1e2", "-0.9e-1", "-0.9e3", "-0.9e3"]
BigDecimal#add rounding mode 2 -9.99 0.01 3	%mode=i:2	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 2 -9.99 0.01 6	%mode=i:2	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 2 -9.99 0.01 12	%mode=i:2	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 2 -9.99 0.01	%mode=i:2	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#add rounding mode 3 111111.111 1 1	%mode=i:3	d:111111.111	@precops	d:1	i:1	["0.1e6", "0.1e6", "0.1e6", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 3 111111.111 1 3	%mode=i:3	d:111111.111	@precops	d:1	i:3	["0.111e6", "0.111e6", "0.111e6", "0.111e6", "0.111e6"]
BigDecimal#add rounding mode 3 111111.111 1 6	%mode=i:3	d:111111.111	@precops	d:1	i:6	["0.111112e6", "0.11111e6", "0.111111e6", "0.111111e6", "0.111111e6"]
BigDecimal#add rounding mode 3 111111.111 1 12	%mode=i:3	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 3 111111.111 1	%mode=i:3	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 3 555555.555 3 1	%mode=i:3	d:555555.555	@precops	d:3	i:1	["0.6e6", "0.6e6", "0.2e7", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 3 555555.555 3 3	%mode=i:3	d:555555.555	@precops	d:3	i:3	["0.556e6", "0.556e6", "0.167e7", "0.185e6", "0.185e6"]
BigDecimal#add rounding mode 3 555555.555 3 6	%mode=i:3	d:555555.555	@precops	d:3	i:6	["0.555559e6", "0.555553e6", "0.166667e7", "0.185185e6", "0.185185e6"]
BigDecimal#add rounding mode 3 555555.555 3 12	%mode=i:3	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 3 555555.555 3	%mode=i:3	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 3 1.23456789 9.87654321 1	%mode=i:3	d:1.23456789	@precops	d:9.87654321	i:1	["0.1e2", "-0.9e1", "0.1e2", "0.1e0", "0.1e0"]
BigDecimal#add rounding mode 3 1.23456789 9.87654321 3	%mode=i:3	d:1.23456789	@precops	d:9.87654321	i:3	["0.111e2", "-0.864e1", "0.122e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 3 1.23456789 9.87654321 6	%mode=i:3	d:1.23456789	@precops	d:9.87654321	i:6	["0.111111e2", "-0.864198e1", "0.121933e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 3 1.23456789 9.87654321 12	%mode=i:3	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631113e2", "0.124999998861e0", "0.124999998861e0"]
BigDecimal#/ rounding mode 3 1.23456789 9.87654321	%mode=i:3	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124982e0"
BigDecimal#add rounding mode 3 1 3 1	%mode=i:3	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.3e0"]
BigDecimal#add rounding mode 3 1 3 3	%mode=i:3	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.333e0"]
BigDecimal#add rounding mode 3 1 3 6	%mode=i:3	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333333e0", "0.333333e0"]
BigDecimal#add rounding mode 3 1 3 12	%mode=i:3	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333333e0", "0.333333333333e0"]
BigDecimal#/ rounding mode 3 1 3	%mode=i:3	d:1	/	d:3	"0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 3 2 3 1	%mode=i:3	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.7e0"]
BigDecimal#add rounding mode 3 2 3 3	%mode=i:3	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.667e0"]
BigDecimal#add rounding mode 3 2 3 6	%mode=i:3	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666667e0", "0.666667e0"]
BigDecimal#add rounding mode 3 2 3 12	%mode=i:3	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666667e0", "0.666666666667e0"]
BigDecimal#/ rounding mode 3 2 3	%mode=i:3	d:2	/	d:3	"0.66666666666666666666666666666667e0"
BigDecimal#add rounding mode 3 -1 3 1	%mode=i:3	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.3e0", "-0.3e0"]
BigDecimal#add rounding mode 3 -1 3 3	%mode=i:3	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.333e0", "-0.333e0"]
BigDecimal#add rounding mode 3 -1 3 6	%mode=i:3	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333e0", "-0.333333e0"]
BigDecimal#add rounding mode 3 -1 3 12	%mode=i:3	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333333e0", "-0.333333333333e0"]
BigDecimal#/ rounding mode 3 -1 3	%mode=i:3	d:-1	/	d:3	"-0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 3 22 7 1	%mode=i:3	d:22	@precops	d:7	i:1	["0.3e2", "0.2e2", "0.2e3", "0.3e1", "0.3e1"]
BigDecimal#add rounding mode 3 22 7 3	%mode=i:3	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.314e1", "0.314e1"]
BigDecimal#add rounding mode 3 22 7 6	%mode=i:3	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314286e1", "0.314286e1"]
BigDecimal#add rounding mode 3 22 7 12	%mode=i:3	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714286e1", "0.314285714286e1"]
BigDecimal#/ rounding mode 3 22 7	%mode=i:3	d:22	/	d:7	"0.31428571428571428571428571428571e1"
BigDecimal#add rounding mode 3 1e30 1e-30 1	%mode=i:3	d:1e30	@precops	d:1e-30	i:1	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 3 1e30 1e-30 3	%mode=i:3	d:1e30	@precops	d:1e-30	i:3	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 3 1e30 1e-30 6	%mode=i:3	d:1e30	@precops	d:1e-30	i:6	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 3 1e30 1e-30 12	%mode=i:3	d:1e30	@precops	d:1e-30	i:12	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 3 1e30 1e-30	%mode=i:3	d:1e30	/	d:1e-30	"0.1e61"
BigDecimal#add rounding mode 3 123456789.123456789 0.000000001 1	%mode=i:3	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.1e9", "0.1e9", "0.1e0", "0.1e18", "0.1e18"]
BigDecimal#add rounding mode 3 123456789.123456789 0.000000001 3	%mode=i:3	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.123e9", "0.123e9", "0.123e0", "0.123e18", "0.123e18"]
BigDecimal#add rounding mode 3 123456789.123456789 0.000000001 6	%mode=i:3	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123457e9", "0.123457e9", "0.123457e0", "0.123457e18", "0.123457e18"]
BigDecimal#add rounding mode 3 123456789.123456789 0.000000001 12	%mode=i:3	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789123e9", "0.123456789123e9", "0.123456789123e0", "0.123456789123e18", "0.123456789123e18"]
BigDecimal#/ rounding mode 3 123456789.123456789 0.000000001	%mode=i:3	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 3 0.5 0.25 1	%mode=i:3	d:0.5	@precops	d:0.25	i:1	["0.8e0", "0.3e0", "0.1e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 3 0.5 0.25 3	%mode=i:3	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 3 0.5 0.25 6	%mode=i:3	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 3 0.5 0.25 12	%mode=i:3	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 3 0.5 0.25	%mode=i:3	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 3 9.99 0.01 1	%mode=i:3	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add rounding mode 3 9.99 0.01 3	%mode=i:3	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 3 9.99 0.01 6	%mode=i:3	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 3 9.99 0.01 12	%mode=i:3	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 3 9.99 0.01	%mode=i:3	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 3 -9.99 0.01 1	%mode=i:3	d:-9.99	@precops	d:0.01	i:1	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add rounding mode 3 -9.99 0.01 3	%mode=i:3	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 3 -9.99 0.01 6	%mode=i:3	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 3 -9.99 0.01 12	%mode=i:3	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 3 -9.99 0.01	%mode=i:3	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#add rounding mode 4 111111.111 1 1	%mode=i:4	d:111111.111	@precops	d:1	i:1	["0.1e6", "0.1e6", "0.1e6", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 4 111111.111 1 3	%mode=i:4	d:111111.111	@precops	d:1	i:3	["0.111e6", "0.111e6", "0.111e6", "0.111e6", "0.111e6"]
BigDecimal#add rounding mode 4 111111.111 1 6	%mode=i:4	d:111111.111	@precops	d:1	i:6	["0.111112e6", "0.11111e6", "0.111111e6", "0.111111e6", "0.111111e6"]
BigDecimal#add rounding mode 4 111111.111 1 12	%mode=i:4	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 4 111111.111 1	%mode=i:4	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 4 555555.555 3 1	%mode=i:4	d:555555.555	@precops	d:3	i:1	["0.6e6", "0.6e6", "0.2e7", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 4 555555.555 3 3	%mode=i:4	d:555555.555	@precops	d:3	i:3	["0.556e6", "0.556e6", "0.167e7", "0.185e6", "0.185e6"]
BigDecimal#add rounding mode 4 555555.555 3 6	%mode=i:4	d:555555.555	@precops	d:3	i:6	["0.555559e6", "0.555553e6", "0.166667e7", "0.185185e6", "0.185185e6"]
BigDecimal#add rounding mode 4 555555.555 3 12	%mode=i:4	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 4 555555.555 3	%mode=i:4	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 4 1.23456789 9.87654321 1	%mode=i:4	d:1.23456789	@precops	d:9.87654321	i:1	["0.1e2", "-0.9e1", "0.1e2", "0.1e0", "0.1e0"]
BigDecimal#add rounding mode 4 1.23456789 9.87654321 3	%mode=i:4	d:1.23456789	@precops	d:9.87654321	i:3	["0.111e2", "-0.864e1", "0.122e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 4 1.23456789 9.87654321 6	%mode=i:4	d:1.23456789	@precops	d:9.87654321	i:6	["0.111111e2", "-0.864198e1", "0.121933e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 4 1.23456789 9.87654321 12	%mode=i:4	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631113e2", "0.124999998861e0", "0.124999998861e0"]
BigDecimal#/ rounding mode 4 1.23456789 9.87654321	%mode=i:4	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124982e0"
BigDecimal#add rounding mode 4 1 3 1	%mode=i:4	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.3e0"]
BigDecimal#add rounding mode 4 1 3 3	%mode=i:4	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.333e0"]
BigDecimal#add rounding mode 4 1 3 6	%mode=i:4	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333333e0", "0.333333e0"]
BigDecimal#add rounding mode 4 1 3 12	%mode=i:4	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333333e0", "0.333333333333e0"]
BigDecimal#/ rounding mode 4 1 3	%mode=i:4	d:1	/	d:3	"0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 4 2 3 1	%mode=i:4	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.7e0"]
BigDecimal#add rounding mode 4 2 3 3	%mode=i:4	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.667e0"]
BigDecimal#add rounding mode 4 2 3 6	%mode=i:4	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666667e0", "0.666667e0"]
BigDecimal#add rounding mode 4 2 3 12	%mode=i:4	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666667e0", "0.666666666667e0"]
BigDecimal#/ rounding mode 4 2 3	%mode=i:4	d:2	/	d:3	"0.66666666666666666666666666666667e0"
BigDecimal#add rounding mode 4 -1 3 1	%mode=i:4	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.3e0", "-0.3e0"]
BigDecimal#add rounding mode 4 -1 3 3	%mode=i:4	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.333e0", "-0.333e0"]
BigDecimal#add rounding mode 4 -1 3 6	%mode=i:4	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333e0", "-0.333333e0"]
BigDecimal#add rounding mode 4 -1 3 12	%mode=i:4	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333333e0", "-0.333333333333e0"]
BigDecimal#/ rounding mode 4 -1 3	%mode=i:4	d:-1	/	d:3	"-0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 4 22 7 1	%mode=i:4	d:22	@precops	d:7	i:1	["0.3e2", "0.1e2", "0.2e3", "0.3e1", "0.3e1"]
BigDecimal#add rounding mode 4 22 7 3	%mode=i:4	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.314e1", "0.314e1"]
BigDecimal#add rounding mode 4 22 7 6	%mode=i:4	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314286e1", "0.314286e1"]
BigDecimal#add rounding mode 4 22 7 12	%mode=i:4	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714286e1", "0.314285714286e1"]
BigDecimal#/ rounding mode 4 22 7	%mode=i:4	d:22	/	d:7	"0.31428571428571428571428571428571e1"
BigDecimal#add rounding mode 4 1e30 1e-30 1	%mode=i:4	d:1e30	@precops	d:1e-30	i:1	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 4 1e30 1e-30 3	%mode=i:4	d:1e30	@precops	d:1e-30	i:3	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 4 1e30 1e-30 6	%mode=i:4	d:1e30	@precops	d:1e-30	i:6	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 4 1e30 1e-30 12	%mode=i:4	d:1e30	@precops	d:1e-30	i:12	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 4 1e30 1e-30	%mode=i:4	d:1e30	/	d:1e-30	"0.1e61"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#add rounding mode 4 123456789.123456789 0.000000001 1	%mode=i:4	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.1e9", "0.1e9", "0.1e0", "0.1e18", "0.1e18"]
BigDecimal#add rounding mode 4 123456789.123456789 0.000000001 3	%mode=i:4	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.123e9", "0.123e9", "0.123e0", "0.123e18", "0.123e18"]
BigDecimal#add rounding mode 4 123456789.123456789 0.000000001 6	%mode=i:4	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123457e9", "0.123457e9", "0.123457e0", "0.123457e18", "0.123457e18"]
BigDecimal#add rounding mode 4 123456789.123456789 0.000000001 12	%mode=i:4	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789123e9", "0.123456789123e9", "0.123456789123e0", "0.123456789123e18", "0.123456789123e18"]
BigDecimal#/ rounding mode 4 123456789.123456789 0.000000001	%mode=i:4	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 4 0.5 0.25 1	%mode=i:4	d:0.5	@precops	d:0.25	i:1	["0.7e0", "0.2e0", "0.1e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 4 0.5 0.25 3	%mode=i:4	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 4 0.5 0.25 6	%mode=i:4	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 4 0.5 0.25 12	%mode=i:4	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 4 0.5 0.25	%mode=i:4	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 4 9.99 0.01 1	%mode=i:4	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add rounding mode 4 9.99 0.01 3	%mode=i:4	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 4 9.99 0.01 6	%mode=i:4	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 4 9.99 0.01 12	%mode=i:4	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 4 9.99 0.01	%mode=i:4	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 4 -9.99 0.01 1	%mode=i:4	d:-9.99	@precops	d:0.01	i:1	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add rounding mode 4 -9.99 0.01 3	%mode=i:4	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 4 -9.99 0.01 6	%mode=i:4	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 4 -9.99 0.01 12	%mode=i:4	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 4 -9.99 0.01	%mode=i:4	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#add rounding mode 5 111111.111 1 1	%mode=i:5	d:111111.111	@precops	d:1	i:1	["0.2e6", "0.2e6", "0.2e6", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 5 111111.111 1 3	%mode=i:5	d:111111.111	@precops	d:1	i:3	["0.112e6", "0.112e6", "0.112e6", "0.112e6", "0.112e6"]
BigDecimal#add rounding mode 5 111111.111 1 6	%mode=i:5	d:111111.111	@precops	d:1	i:6	["0.111113e6", "0.111111e6", "0.111112e6", "0.111112e6", "0.111112e6"]
BigDecimal#add rounding mode 5 111111.111 1 12	%mode=i:5	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 5 111111.111 1	%mode=i:5	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 5 555555.555 3 1	%mode=i:5	d:555555.555	@precops	d:3	i:1	["0.6e6", "0.6e6", "0.2e7", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 5 555555.555 3 3	%mode=i:5	d:555555.555	@precops	d:3	i:3	["0.556e6", "0.556e6", "0.167e7", "0.186e6", "0.186e6"]
BigDecimal#add rounding mode 5 555555.555 3 6	%mode=i:5	d:555555.555	@precops	d:3	i:6	["0.555559e6", "0.555553e6", "0.166667e7", "0.185186e6", "0.185186e6"]
BigDecimal#add rounding mode 5 555555.555 3 12	%mode=i:5	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 5 555555.555 3	%mode=i:5	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 5 1.23456789 9.87654321 1	%mode=i:5	d:1.23456789	@precops	d:9.87654321	i:1	["0.2e2", "-0.8e1", "0.2e2", "0.2e0", "0.2e0"]
BigDecimal#add rounding mode 5 1.23456789 9.87654321 3	%mode=i:5	d:1.23456789	@precops	d:9.87654321	i:3	["0.112e2", "-0.864e1", "0.122e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 5 1.23456789 9.87654321 6	%mode=i:5	d:1.23456789	@precops	d:9.87654321	i:6	["0.111112e2", "-0.864197e1", "0.121933e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 5 1.23456789 9.87654321 12	%mode=i:5	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631113e2", "0.124999998861e0", "0.124999998861e0"]
BigDecimal#/ rounding mode 5 1.23456789 9.87654321	%mode=i:5	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124983e0"
BigDecimal#add rounding mode 5 1 3 1	%mode=i:5	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.4e0", "0.4e0"]
BigDecimal#add rounding mode 5 1 3 3	%mode=i:5	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.334e0", "0.334e0"]
BigDecimal#add rounding mode 5 1 3 6	%mode=i:5	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333334e0", "0.333334e0"]
BigDecimal#add rounding mode 5 1 3 12	%mode=i:5	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333334e0", "0.333333333334e0"]
BigDecimal#/ rounding mode 5 1 3	%mode=i:5	d:1	/	d:3	"0.33333333333333333333333333333334e0"
BigDecimal#add rounding mode 5 2 3 1	%mode=i:5	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.7e0"]
BigDecimal#add rounding mode 5 2 3 3	%mode=i:5	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.667e0"]
BigDecimal#add rounding mode 5 2 3 6	%mode=i:5	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666667e0", "0.666667e0"]
BigDecimal#add rounding mode 5 2 3 12	%mode=i:5	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666667e0", "0.666666666667e0"]
BigDecimal#/ rounding mode 5 2 3	%mode=i:5	d:2	/	d:3	"0.66666666666666666666666666666667e0"
BigDecimal#add rounding mode 5 -1 3 1	%mode=i:5	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.3e0", "-0.3e0"]
BigDecimal#add rounding mode 5 -1 3 3	%mode=i:5	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.333e0", "-0.333e0"]
BigDecimal#add rounding mode 5 -1 3 6	%mode=i:5	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333e0", "-0.333333e0"]
BigDecimal#add rounding mode 5 -1 3 12	%mode=i:5	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333333e0", "-0.333333333333e0"]
BigDecimal#/ rounding mode 5 -1 3	%mode=i:5	d:-1	/	d:3	"-0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 5 22 7 1	%mode=i:5	d:22	@precops	d:7	i:1	["0.3e2", "0.2e2", "0.2e3", "0.4e1", "0.4e1"]
BigDecimal#add rounding mode 5 22 7 3	%mode=i:5	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.315e1", "0.315e1"]
BigDecimal#add rounding mode 5 22 7 6	%mode=i:5	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314286e1", "0.314286e1"]
BigDecimal#add rounding mode 5 22 7 12	%mode=i:5	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714286e1", "0.314285714286e1"]
BigDecimal#/ rounding mode 5 22 7	%mode=i:5	d:22	/	d:7	"0.31428571428571428571428571428572e1"
BigDecimal#add rounding mode 5 1e30 1e-30 1	%mode=i:5	d:1e30	@precops	d:1e-30	i:1	["0.2e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 5 1e30 1e-30 3	%mode=i:5	d:1e30	@precops	d:1e-30	i:3	["0.101e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 5 1e30 1e-30 6	%mode=i:5	d:1e30	@precops	d:1e-30	i:6	["0.100001e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 5 1e30 1e-30 12	%mode=i:5	d:1e30	@precops	d:1e-30	i:12	["0.100000000001e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 5 1e30 1e-30	%mode=i:5	d:1e30	/	d:1e-30	"0.1e61"
BigDecimal#add rounding mode 5 123456789.123456789 0.000000001 1	%mode=i:5	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.2e9", "0.2e9", "0.2e0", "0.2e18", "0.2e18"]
BigDecimal#add rounding mode 5 123456789.123456789 0.000000001 3	%mode=i:5	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.124e9", "0.124e9", "0.124e0", "0.124e18", "0.124e18"]
BigDecimal#add rounding mode 5 123456789.123456789 0.000000001 6	%mode=i:5	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123457e9", "0.123457e9", "0.123457e0", "0.123457e18", "0.123457e18"]
BigDecimal#add rounding mode 5 123456789.123456789 0.000000001 12	%mode=i:5	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789124e9", "0.123456789124e9", "0.123456789124e0", "0.123456789124e18", "0.123456789124e18"]
BigDecimal#/ rounding mode 5 123456789.123456789 0.000000001	%mode=i:5	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 5 0.5 0.25 1	%mode=i:5	d:0.5	@precops	d:0.25	i:1	["0.8e0", "0.3e0", "0.2e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 5 0.5 0.25 3	%mode=i:5	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 5 0.5 0.25 6	%mode=i:5	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 5 0.5 0.25 12	%mode=i:5	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 5 0.5 0.25	%mode=i:5	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 5 9.99 0.01 1	%mode=i:5	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add rounding mode 5 9.99 0.01 3	%mode=i:5	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 5 9.99 0.01 6	%mode=i:5	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 5 9.99 0.01 12	%mode=i:5	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 5 9.99 0.01	%mode=i:5	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 5 -9.99 0.01 1	%mode=i:5	d:-9.99	@precops	d:0.01	i:1	["-0.9e1", "-0.1e2", "-0.9e-1", "-0.9e3", "-0.9e3"]
BigDecimal#add rounding mode 5 -9.99 0.01 3	%mode=i:5	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 5 -9.99 0.01 6	%mode=i:5	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 5 -9.99 0.01 12	%mode=i:5	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 5 -9.99 0.01	%mode=i:5	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#add rounding mode 6 111111.111 1 1	%mode=i:6	d:111111.111	@precops	d:1	i:1	["0.1e6", "0.1e6", "0.1e6", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 6 111111.111 1 3	%mode=i:6	d:111111.111	@precops	d:1	i:3	["0.111e6", "0.111e6", "0.111e6", "0.111e6", "0.111e6"]
BigDecimal#add rounding mode 6 111111.111 1 6	%mode=i:6	d:111111.111	@precops	d:1	i:6	["0.111112e6", "0.11111e6", "0.111111e6", "0.111111e6", "0.111111e6"]
BigDecimal#add rounding mode 6 111111.111 1 12	%mode=i:6	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 6 111111.111 1	%mode=i:6	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 6 555555.555 3 1	%mode=i:6	d:555555.555	@precops	d:3	i:1	["0.5e6", "0.5e6", "0.1e7", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 6 555555.555 3 3	%mode=i:6	d:555555.555	@precops	d:3	i:3	["0.555e6", "0.555e6", "0.166e7", "0.185e6", "0.185e6"]
BigDecimal#add rounding mode 6 555555.555 3 6	%mode=i:6	d:555555.555	@precops	d:3	i:6	["0.555558e6", "0.555552e6", "0.166666e7", "0.185185e6", "0.185185e6"]
BigDecimal#add rounding mode 6 555555.555 3 12	%mode=i:6	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 6 555555.555 3	%mode=i:6	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 6 1.23456789 9.87654321 1	%mode=i:6	d:1.23456789	@precops	d:9.87654321	i:1	["0.1e2", "-0.9e1", "0.1e2", "0.1e0", "0.1e0"]
BigDecimal#add rounding mode 6 1.23456789 9.87654321 3	%mode=i:6	d:1.23456789	@precops	d:9.87654321	i:3	["0.111e2", "-0.865e1", "0.121e2", "0.124e0", "0.124e0"]
BigDecimal#add rounding mode 6 1.23456789 9.87654321 6	%mode=i:6	d:1.23456789	@precops	d:9.87654321	i:6	["0.111111e2", "-0.864198e1", "0.121932e2", "0.124999e0", "0.124999e0"]
BigDecimal#add rounding mode 6 1.23456789 9.87654321 12	%mode=i:6	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631112e2", "0.12499999886e0", "0.12499999886e0"]
BigDecimal#/ rounding mode 6 1.23456789 9.87654321	%mode=i:6	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124982e0"
BigDecimal#add rounding mode 6 1 3 1	%mode=i:6	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.3e0"]
BigDecimal#add rounding mode 6 1 3 3	%mode=i:6	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.333e0"]
BigDecimal#add rounding mode 6 1 3 6	%mode=i:6	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333333e0", "0.333333e0"]
BigDecimal#add rounding mode 6 1 3 12	%mode=i:6	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333333e0", "0.333333333333e0"]
BigDecimal#/ rounding mode 6 1 3	%mode=i:6	d:1	/	d:3	"0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 6 2 3 1	%mode=i:6	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.6e0", "0.6e0"]
BigDecimal#add rounding mode 6 2 3 3	%mode=i:6	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.666e0", "0.666e0"]
BigDecimal#add rounding mode 6 2 3 6	%mode=i:6	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666666e0", "0.666666e0"]
BigDecimal#add rounding mode 6 2 3 12	%mode=i:6	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666666e0", "0.666666666666e0"]
BigDecimal#/ rounding mode 6 2 3	%mode=i:6	d:2	/	d:3	"0.66666666666666666666666666666666e0"
BigDecimal#add rounding mode 6 -1 3 1	%mode=i:6	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.4e0", "-0.4e0"]
BigDecimal#add rounding mode 6 -1 3 3	%mode=i:6	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.334e0", "-0.334e0"]
BigDecimal#add rounding mode 6 -1 3 6	%mode=i:6	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333334e0", "-0.333334e0"]
BigDecimal#add rounding mode 6 -1 3 12	%mode=i:6	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333334e0", "-0.333333333334e0"]
BigDecimal#/ rounding mode 6 -1 3	%mode=i:6	d:-1	/	d:3	"-0.33333333333333333333333333333334e0"
BigDecimal#add rounding mode 6 22 7 1	%mode=i:6	d:22	@precops	d:7	i:1	["0.2e2", "0.1e2", "0.1e3", "0.3e1", "0.3e1"]
BigDecimal#add rounding mode 6 22 7 3	%mode=i:6	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.314e1", "0.314e1"]
BigDecimal#add rounding mode 6 22 7 6	%mode=i:6	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314285e1", "0.314285e1"]
BigDecimal#add rounding mode 6 22 7 12	%mode=i:6	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714285e1", "0.314285714285e1"]
BigDecimal#/ rounding mode 6 22 7	%mode=i:6	d:22	/	d:7	"0.31428571428571428571428571428571e1"
BigDecimal#add rounding mode 6 1e30 1e-30 1	%mode=i:6	d:1e30	@precops	d:1e-30	i:1	["0.1e31", "0.9e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 6 1e30 1e-30 3	%mode=i:6	d:1e30	@precops	d:1e-30	i:3	["0.1e31", "0.999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 6 1e30 1e-30 6	%mode=i:6	d:1e30	@precops	d:1e-30	i:6	["0.1e31", "0.999999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 6 1e30 1e-30 12	%mode=i:6	d:1e30	@precops	d:1e-30	i:12	["0.1e31", "0.999999999999e30", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 6 1e30 1e-30	%mode=i:6	d:1e30	/	d:1e-30	"0.1e61"
BigDecimal#add rounding mode 6 123456789.123456789 0.000000001 1	%mode=i:6	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.1e9", "0.1e9", "0.1e0", "0.1e18", "0.1e18"]
BigDecimal#add rounding mode 6 123456789.123456789 0.000000001 3	%mode=i:6	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.123e9", "0.123e9", "0.123e0", "0.123e18", "0.123e18"]
BigDecimal#add rounding mode 6 123456789.123456789 0.000000001 6	%mode=i:6	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123456e9", "0.123456e9", "0.123456e0", "0.123456e18", "0.123456e18"]
BigDecimal#add rounding mode 6 123456789.123456789 0.000000001 12	%mode=i:6	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789123e9", "0.123456789123e9", "0.123456789123e0", "0.123456789123e18", "0.123456789123e18"]
BigDecimal#/ rounding mode 6 123456789.123456789 0.000000001	%mode=i:6	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 6 0.5 0.25 1	%mode=i:6	d:0.5	@precops	d:0.25	i:1	["0.7e0", "0.2e0", "0.1e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 6 0.5 0.25 3	%mode=i:6	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 6 0.5 0.25 6	%mode=i:6	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 6 0.5 0.25 12	%mode=i:6	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 6 0.5 0.25	%mode=i:6	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 6 9.99 0.01 1	%mode=i:6	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.9e1", "0.9e-1", "0.9e3", "0.9e3"]
BigDecimal#add rounding mode 6 9.99 0.01 3	%mode=i:6	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 6 9.99 0.01 6	%mode=i:6	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 6 9.99 0.01 12	%mode=i:6	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 6 9.99 0.01	%mode=i:6	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 6 -9.99 0.01 1	%mode=i:6	d:-9.99	@precops	d:0.01	i:1	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add rounding mode 6 -9.99 0.01 3	%mode=i:6	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 6 -9.99 0.01 6	%mode=i:6	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 6 -9.99 0.01 12	%mode=i:6	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 6 -9.99 0.01	%mode=i:6	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#add rounding mode 7 111111.111 1 1	%mode=i:7	d:111111.111	@precops	d:1	i:1	["0.1e6", "0.1e6", "0.1e6", "0.1e6", "0.1e6"]
BigDecimal#add rounding mode 7 111111.111 1 3	%mode=i:7	d:111111.111	@precops	d:1	i:3	["0.111e6", "0.111e6", "0.111e6", "0.111e6", "0.111e6"]
BigDecimal#add rounding mode 7 111111.111 1 6	%mode=i:7	d:111111.111	@precops	d:1	i:6	["0.111112e6", "0.11111e6", "0.111111e6", "0.111111e6", "0.111111e6"]
BigDecimal#add rounding mode 7 111111.111 1 12	%mode=i:7	d:111111.111	@precops	d:1	i:12	["0.111112111e6", "0.111110111e6", "0.111111111e6", "0.111111111e6", "0.111111111e6"]
BigDecimal#/ rounding mode 7 111111.111 1	%mode=i:7	d:111111.111	/	d:1	"0.111111111e6"
BigDecimal#add rounding mode 7 555555.555 3 1	%mode=i:7	d:555555.555	@precops	d:3	i:1	["0.6e6", "0.6e6", "0.2e7", "0.2e6", "0.2e6"]
BigDecimal#add rounding mode 7 555555.555 3 3	%mode=i:7	d:555555.555	@precops	d:3	i:3	["0.556e6", "0.556e6", "0.167e7", "0.185e6", "0.185e6"]
BigDecimal#add rounding mode 7 555555.555 3 6	%mode=i:7	d:555555.555	@precops	d:3	i:6	["0.555559e6", "0.555553e6", "0.166667e7", "0.185185e6", "0.185185e6"]
BigDecimal#add rounding mode 7 555555.555 3 12	%mode=i:7	d:555555.555	@precops	d:3	i:12	["0.555558555e6", "0.555552555e6", "0.1666666665e7", "0.185185185e6", "0.185185185e6"]
BigDecimal#/ rounding mode 7 555555.555 3	%mode=i:7	d:555555.555	/	d:3	"0.185185185e6"
BigDecimal#add rounding mode 7 1.23456789 9.87654321 1	%mode=i:7	d:1.23456789	@precops	d:9.87654321	i:1	["0.1e2", "-0.9e1", "0.1e2", "0.1e0", "0.1e0"]
BigDecimal#add rounding mode 7 1.23456789 9.87654321 3	%mode=i:7	d:1.23456789	@precops	d:9.87654321	i:3	["0.111e2", "-0.864e1", "0.122e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 7 1.23456789 9.87654321 6	%mode=i:7	d:1.23456789	@precops	d:9.87654321	i:6	["0.111111e2", "-0.864198e1", "0.121933e2", "0.125e0", "0.125e0"]
BigDecimal#add rounding mode 7 1.23456789 9.87654321 12	%mode=i:7	d:1.23456789	@precops	d:9.87654321	i:12	["0.111111111e2", "-0.864197532e1", "0.121932631113e2", "0.124999998861e0", "0.124999998861e0"]
BigDecimal#/ rounding mode 7 1.23456789 9.87654321	%mode=i:7	d:1.23456789	/	d:9.87654321	"0.12499999886093750001423828124982e0"
BigDecimal#add rounding mode 7 1 3 1	%mode=i:7	d:1	@precops	d:3	i:1	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.3e0"]
BigDecimal#add rounding mode 7 1 3 3	%mode=i:7	d:1	@precops	d:3	i:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.333e0"]
BigDecimal#add rounding mode 7 1 3 6	%mode=i:7	d:1	@precops	d:3	i:6	["0.4e1", "-0.2e1", "0.3e1", "0.333333e0", "0.333333e0"]
BigDecimal#add rounding mode 7 1 3 12	%mode=i:7	d:1	@precops	d:3	i:12	["0.4e1", "-0.2e1", "0.3e1", "0.333333333333e0", "0.333333333333e0"]
BigDecimal#/ rounding mode 7 1 3	%mode=i:7	d:1	/	d:3	"0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 7 2 3 1	%mode=i:7	d:2	@precops	d:3	i:1	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.7e0"]
BigDecimal#add rounding mode 7 2 3 3	%mode=i:7	d:2	@precops	d:3	i:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.667e0"]
BigDecimal#add rounding mode 7 2 3 6	%mode=i:7	d:2	@precops	d:3	i:6	["0.5e1", "-0.1e1", "0.6e1", "0.666667e0", "0.666667e0"]
BigDecimal#add rounding mode 7 2 3 12	%mode=i:7	d:2	@precops	d:3	i:12	["0.5e1", "-0.1e1", "0.6e1", "0.666666666667e0", "0.666666666667e0"]
BigDecimal#/ rounding mode 7 2 3	%mode=i:7	d:2	/	d:3	"0.66666666666666666666666666666667e0"
BigDecimal#add rounding mode 7 -1 3 1	%mode=i:7	d:-1	@precops	d:3	i:1	["0.2e1", "-0.4e1", "-0.3e1", "-0.3e0", "-0.3e0"]
BigDecimal#add rounding mode 7 -1 3 3	%mode=i:7	d:-1	@precops	d:3	i:3	["0.2e1", "-0.4e1", "-0.3e1", "-0.333e0", "-0.333e0"]
BigDecimal#add rounding mode 7 -1 3 6	%mode=i:7	d:-1	@precops	d:3	i:6	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333e0", "-0.333333e0"]
BigDecimal#add rounding mode 7 -1 3 12	%mode=i:7	d:-1	@precops	d:3	i:12	["0.2e1", "-0.4e1", "-0.3e1", "-0.333333333333e0", "-0.333333333333e0"]
BigDecimal#/ rounding mode 7 -1 3	%mode=i:7	d:-1	/	d:3	"-0.33333333333333333333333333333333e0"
BigDecimal#add rounding mode 7 22 7 1	%mode=i:7	d:22	@precops	d:7	i:1	["0.3e2", "0.2e2", "0.2e3", "0.3e1", "0.3e1"]
BigDecimal#add rounding mode 7 22 7 3	%mode=i:7	d:22	@precops	d:7	i:3	["0.29e2", "0.15e2", "0.154e3", "0.314e1", "0.314e1"]
BigDecimal#add rounding mode 7 22 7 6	%mode=i:7	d:22	@precops	d:7	i:6	["0.29e2", "0.15e2", "0.154e3", "0.314286e1", "0.314286e1"]
BigDecimal#add rounding mode 7 22 7 12	%mode=i:7	d:22	@precops	d:7	i:12	["0.29e2", "0.15e2", "0.154e3", "0.314285714286e1", "0.314285714286e1"]
BigDecimal#/ rounding mode 7 22 7	%mode=i:7	d:22	/	d:7	"0.31428571428571428571428571428571e1"
BigDecimal#add rounding mode 7 1e30 1e-30 1	%mode=i:7	d:1e30	@precops	d:1e-30	i:1	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 7 1e30 1e-30 3	%mode=i:7	d:1e30	@precops	d:1e-30	i:3	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 7 1e30 1e-30 6	%mode=i:7	d:1e30	@precops	d:1e-30	i:6	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#add rounding mode 7 1e30 1e-30 12	%mode=i:7	d:1e30	@precops	d:1e-30	i:12	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e61"]
BigDecimal#/ rounding mode 7 1e30 1e-30	%mode=i:7	d:1e30	/	d:1e-30	"0.1e61"
BigDecimal#add rounding mode 7 123456789.123456789 0.000000001 1	%mode=i:7	d:123456789.123456789	@precops	d:0.000000001	i:1	["0.1e9", "0.1e9", "0.1e0", "0.1e18", "0.1e18"]
BigDecimal#add rounding mode 7 123456789.123456789 0.000000001 3	%mode=i:7	d:123456789.123456789	@precops	d:0.000000001	i:3	["0.123e9", "0.123e9", "0.123e0", "0.123e18", "0.123e18"]
BigDecimal#add rounding mode 7 123456789.123456789 0.000000001 6	%mode=i:7	d:123456789.123456789	@precops	d:0.000000001	i:6	["0.123457e9", "0.123457e9", "0.123457e0", "0.123457e18", "0.123457e18"]
BigDecimal#add rounding mode 7 123456789.123456789 0.000000001 12	%mode=i:7	d:123456789.123456789	@precops	d:0.000000001	i:12	["0.123456789123e9", "0.123456789123e9", "0.123456789123e0", "0.123456789123e18", "0.123456789123e18"]
BigDecimal#/ rounding mode 7 123456789.123456789 0.000000001	%mode=i:7	d:123456789.123456789	/	d:0.000000001	"0.123456789123456789e18"
BigDecimal#add rounding mode 7 0.5 0.25 1	%mode=i:7	d:0.5	@precops	d:0.25	i:1	["0.8e0", "0.2e0", "0.1e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 7 0.5 0.25 3	%mode=i:7	d:0.5	@precops	d:0.25	i:3	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 7 0.5 0.25 6	%mode=i:7	d:0.5	@precops	d:0.25	i:6	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#add rounding mode 7 0.5 0.25 12	%mode=i:7	d:0.5	@precops	d:0.25	i:12	["0.75e0", "0.25e0", "0.125e0", "0.2e1", "0.2e1"]
BigDecimal#/ rounding mode 7 0.5 0.25	%mode=i:7	d:0.5	/	d:0.25	"0.2e1"
BigDecimal#add rounding mode 7 9.99 0.01 1	%mode=i:7	d:9.99	@precops	d:0.01	i:1	["0.1e2", "0.1e2", "0.1e0", "0.1e4", "0.1e4"]
BigDecimal#add rounding mode 7 9.99 0.01 3	%mode=i:7	d:9.99	@precops	d:0.01	i:3	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 7 9.99 0.01 6	%mode=i:7	d:9.99	@precops	d:0.01	i:6	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#add rounding mode 7 9.99 0.01 12	%mode=i:7	d:9.99	@precops	d:0.01	i:12	["0.1e2", "0.998e1", "0.999e-1", "0.999e3", "0.999e3"]
BigDecimal#/ rounding mode 7 9.99 0.01	%mode=i:7	d:9.99	/	d:0.01	"0.999e3"
BigDecimal#add rounding mode 7 -9.99 0.01 1	%mode=i:7	d:-9.99	@precops	d:0.01	i:1	["-0.1e2", "-0.1e2", "-0.1e0", "-0.1e4", "-0.1e4"]
BigDecimal#add rounding mode 7 -9.99 0.01 3	%mode=i:7	d:-9.99	@precops	d:0.01	i:3	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 7 -9.99 0.01 6	%mode=i:7	d:-9.99	@precops	d:0.01	i:6	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#add rounding mode 7 -9.99 0.01 12	%mode=i:7	d:-9.99	@precops	d:0.01	i:12	["-0.998e1", "-0.1e2", "-0.999e-1", "-0.999e3", "-0.999e3"]
BigDecimal#/ rounding mode 7 -9.99 0.01	%mode=i:7	d:-9.99	/	d:0.01	"-0.999e3"
BigDecimal#/ quotient words quirk mode 1	%mode=i:1	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#div quotient words quirk mode 1	%mode=i:1	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#/ quotient words quirk mode 2	%mode=i:2	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149600000000000000004570122924862992e29"
BigDecimal#div quotient words quirk mode 2	%mode=i:2	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#/ quotient words quirk mode 3	%mode=i:3	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#div quotient words quirk mode 3	%mode=i:3	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#/ quotient words quirk mode 4	%mode=i:4	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#div quotient words quirk mode 4	%mode=i:4	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#/ quotient words quirk mode 5	%mode=i:5	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#div quotient words quirk mode 5	%mode=i:5	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#/ quotient words quirk mode 6	%mode=i:6	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149600000000000000004570122924862992e29"
BigDecimal#div quotient words quirk mode 6	%mode=i:6	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#/ quotient words quirk mode 7	%mode=i:7	d:-65287470355.18560e17	/	r:2/7	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#div quotient words quirk mode 7	%mode=i:7	d:-65287470355.18560e17	div	d:0.28571428571428571428571428571429	i:48	"-0.228506146243149599999999999999996572407806352756e29"
BigDecimal#add negative digits	d:1	add	i:1	i:-1	!ArgumentError: negative precision
BigDecimal#add nil digits	d:1	add	i:1	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#add string operand	d:1	add	s:1	i:3	!TypeError: String can't be coerced into BigDecimal
BigDecimal#add integer operand	d:1.5	add	i:2	i:3	"0.35e1"
BigDecimal#add float operand	d:1.5	add	f:2.25	i:3	"0.375e1"
BigDecimal#add rational operand	d:1.5	add	r:1/3	i:5	"0.18333e1"
BigDecimal#add NaN	d:NaN	add	i:1	i:3	"NaN"
BigDecimal#add infinity	d:Infinity	add	i:0	i:3	"Infinity"
BigDecimal#sub negative digits	d:1	sub	i:1	i:-1	!ArgumentError: negative precision
BigDecimal#sub nil digits	d:1	sub	i:1	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#sub string operand	d:1	sub	s:1	i:3	!TypeError: String can't be coerced into BigDecimal
BigDecimal#sub integer operand	d:1.5	sub	i:2	i:3	"-0.5e0"
BigDecimal#sub float operand	d:1.5	sub	f:2.25	i:3	"-0.75e0"
BigDecimal#sub rational operand	d:1.5	sub	r:1/3	i:5	"0.11667e1"
BigDecimal#sub NaN	d:NaN	sub	i:1	i:3	"NaN"
BigDecimal#sub infinity	d:Infinity	sub	i:0	i:3	"Infinity"
BigDecimal#mult negative digits	d:1	mult	i:1	i:-1	!ArgumentError: negative precision
BigDecimal#mult nil digits	d:1	mult	i:1	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#mult string operand	d:1	mult	s:1	i:3	!TypeError: String can't be coerced into BigDecimal
BigDecimal#mult integer operand	d:1.5	mult	i:2	i:3	"0.3e1"
BigDecimal#mult float operand	d:1.5	mult	f:2.25	i:3	"0.338e1"
BigDecimal#mult rational operand	d:1.5	mult	r:1/3	i:5	"0.5e0"
BigDecimal#mult NaN	d:NaN	mult	i:1	i:3	"NaN"
BigDecimal#mult infinity	d:Infinity	mult	i:0	i:3	"NaN"
BigDecimal#div negative digits	d:1	div	i:1	i:-1	!ArgumentError: negative precision
BigDecimal#div nil digits	d:1	div	i:1	N	1
BigDecimal#div string operand	d:1	div	s:1	i:3	!TypeError: String can't be coerced into BigDecimal
BigDecimal#div integer operand	d:1.5	div	i:2	i:3	"0.75e0"
BigDecimal#div float operand	d:1.5	div	f:2.25	i:3	"0.667e0"
BigDecimal#div rational operand	d:1.5	div	r:1/3	i:5	"0.45e1"
BigDecimal#div NaN	d:NaN	div	i:1	i:3	"NaN"
BigDecimal#div infinity	d:Infinity	div	i:0	i:3	"Infinity"
BigDecimal#quo negative digits	d:1	quo	i:1	i:-1	!ArgumentError: negative precision
BigDecimal#quo nil digits	d:1	quo	i:1	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#quo string operand	d:1	quo	s:1	i:3	!TypeError: String can't be coerced into BigDecimal
BigDecimal#quo integer operand	d:1.5	quo	i:2	i:3	"0.75e0"
BigDecimal#quo float operand	d:1.5	quo	f:2.25	i:3	"0.667e0"
BigDecimal#quo rational operand	d:1.5	quo	r:1/3	i:5	"0.45e1"
BigDecimal#quo NaN	d:NaN	quo	i:1	i:3	"NaN"
BigDecimal#quo infinity	d:Infinity	quo	i:0	i:3	"Infinity"
BigDecimal#add far apart exponents	d:1.234e+1000	@precops	d:5.678e-1000	i:10	["0.1234e1001", "0.1234e1001", "0.7006652e1", "0.2173300458e2000", "0.2173300458e2000"]
BigDecimal#add far apart exponents reversed	d:5.678e-1000	@precops	d:1.234e+1000	i:10	["0.1234e1001", "-0.1234e1001", "0.7006652e1", "0.4601296596e-1999", "0.4601296596e-1999"]
BigDecimal#add far apart exponents mode 1 1.234e+1000 5.678e-1000	%mode=i:1	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1235e1001", "0.1234e1001", "0.7007e1", "0.2174e2000", "0.2174e2000"]
BigDecimal#add far apart exponents mode 1 1.234e+1000 -5.678e-1000	%mode=i:1	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1234e1001", "0.1235e1001", "-0.7007e1", "-0.2174e2000", "-0.2174e2000"]
BigDecimal#add far apart exponents mode 1 -1.234e+1000 5.678e-1000	%mode=i:1	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1234e1001", "-0.1235e1001", "-0.7007e1", "-0.2174e2000", "-0.2174e2000"]
BigDecimal#add far apart exponents mode 1 1 -1e-50	%mode=i:1	d:1	@precops	d:-1e-50	i:4	["0.1e1", "0.1001e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 1 1 1e-50	%mode=i:1	d:1	@precops	d:1e-50	i:4	["0.1001e1", "0.1e1", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#add far apart exponents mode 2 1.234e+1000 5.678e-1000	%mode=i:2	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1234e1001", "0.1233e1001", "0.7006e1", "0.2173e2000", "0.2173e2000"]
BigDecimal#add far apart exponents mode 2 1.234e+1000 -5.678e-1000	%mode=i:2	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1233e1001", "0.1234e1001", "-0.7006e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 2 -1.234e+1000 5.678e-1000	%mode=i:2	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1233e1001", "-0.1234e1001", "-0.7006e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 2 1 -1e-50	%mode=i:2	d:1	@precops	d:-1e-50	i:4	["0.9999e0", "0.1e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 2 1 1e-50	%mode=i:2	d:1	@precops	d:1e-50	i:4	["0.1e1", "0.9999e0", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#add far apart exponents mode 3 1.234e+1000 5.678e-1000	%mode=i:3	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1234e1001", "0.1234e1001", "0.7007e1", "0.2173e2000", "0.2173e2000"]
BigDecimal#add far apart exponents mode 3 1.234e+1000 -5.678e-1000	%mode=i:3	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1234e1001", "0.1234e1001", "-0.7007e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 3 -1.234e+1000 5.678e-1000	%mode=i:3	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1234e1001", "-0.1234e1001", "-0.7007e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 3 1 -1e-50	%mode=i:3	d:1	@precops	d:-1e-50	i:4	["0.1e1", "0.1e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 3 1 1e-50	%mode=i:3	d:1	@precops	d:1e-50	i:4	["0.1e1", "0.1e1", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#add far apart exponents mode 4 1.234e+1000 5.678e-1000	%mode=i:4	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1234e1001", "0.1234e1001", "0.7007e1", "0.2173e2000", "0.2173e2000"]
BigDecimal#add far apart exponents mode 4 1.234e+1000 -5.678e-1000	%mode=i:4	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1234e1001", "0.1234e1001", "-0.7007e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 4 -1.234e+1000 5.678e-1000	%mode=i:4	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1234e1001", "-0.1234e1001", "-0.7007e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 4 1 -1e-50	%mode=i:4	d:1	@precops	d:-1e-50	i:4	["0.1e1", "0.1e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 4 1 1e-50	%mode=i:4	d:1	@precops	d:1e-50	i:4	["0.1e1", "0.1e1", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#add far apart exponents mode 5 1.234e+1000 5.678e-1000	%mode=i:5	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1235e1001", "0.1234e1001", "0.7007e1", "0.2174e2000", "0.2174e2000"]
BigDecimal#add far apart exponents mode 5 1.234e+1000 -5.678e-1000	%mode=i:5	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1234e1001", "0.1235e1001", "-0.7006e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 5 -1.234e+1000 5.678e-1000	%mode=i:5	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1233e1001", "-0.1234e1001", "-0.7006e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 5 1 -1e-50	%mode=i:5	d:1	@precops	d:-1e-50	i:4	["0.1e1", "0.1001e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 5 1 1e-50	%mode=i:5	d:1	@precops	d:1e-50	i:4	["0.1001e1", "0.1e1", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#add far apart exponents mode 6 1.234e+1000 5.678e-1000	%mode=i:6	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1234e1001", "0.1233e1001", "0.7006e1", "0.2173e2000", "0.2173e2000"]
BigDecimal#add far apart exponents mode 6 1.234e+1000 -5.678e-1000	%mode=i:6	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1233e1001", "0.1234e1001", "-0.7007e1", "-0.2174e2000", "-0.2174e2000"]
BigDecimal#add far apart exponents mode 6 -1.234e+1000 5.678e-1000	%mode=i:6	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1234e1001", "-0.1235e1001", "-0.7007e1", "-0.2174e2000", "-0.2174e2000"]
BigDecimal#add far apart exponents mode 6 1 -1e-50	%mode=i:6	d:1	@precops	d:-1e-50	i:4	["0.9999e0", "0.1e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 6 1 1e-50	%mode=i:6	d:1	@precops	d:1e-50	i:4	["0.1e1", "0.9999e0", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#add far apart exponents mode 7 1.234e+1000 5.678e-1000	%mode=i:7	d:1.234e+1000	@precops	d:5.678e-1000	i:4	["0.1234e1001", "0.1234e1001", "0.7007e1", "0.2173e2000", "0.2173e2000"]
BigDecimal#add far apart exponents mode 7 1.234e+1000 -5.678e-1000	%mode=i:7	d:1.234e+1000	@precops	d:-5.678e-1000	i:4	["0.1234e1001", "0.1234e1001", "-0.7007e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 7 -1.234e+1000 5.678e-1000	%mode=i:7	d:-1.234e+1000	@precops	d:5.678e-1000	i:4	["-0.1234e1001", "-0.1234e1001", "-0.7007e1", "-0.2173e2000", "-0.2173e2000"]
BigDecimal#add far apart exponents mode 7 1 -1e-50	%mode=i:7	d:1	@precops	d:-1e-50	i:4	["0.1e1", "0.1e1", "-0.1e-49", "-0.1e51", "-0.1e51"]
BigDecimal#add far apart exponents mode 7 1 1e-50	%mode=i:7	d:1	@precops	d:1e-50	i:4	["0.1e1", "0.1e1", "0.1e-49", "0.1e51", "0.1e51"]
BigDecimal#div integer 7 2	d:7	div	d:2	3
BigDecimal#div integer -7 2	d:-7	div	d:2	-4
BigDecimal#div integer 7 -2	d:7	div	d:-2	-4
BigDecimal#div integer 7.5 0.5	d:7.5	div	d:0.5	15
BigDecimal#div integer 1e20 3	d:1e20	div	d:3	33333333333333333333
BigDecimal#div integer -1e20 3	d:-1e20	div	d:3	-33333333333333333334
BigDecimal#div integer 123456789.123456789 1000	d:123456789.123456789	div	d:1000	123456
BigDecimal#div integer 0.001 5	d:0.001	div	d:5	0
BigDecimal#div integer 5 Infinity	d:5	div	d:Infinity	0
BigDecimal#div integer -5 Infinity	d:-5	div	d:Infinity	-1
BigDecimal#div digits zero 1 3	d:1	div	d:3	i:0	"0.33333333333333333333333333333333e0"
BigDecimal#div digits zero 2 3	d:2	div	d:3	i:0	"0.66666666666666666666666666666667e0"
BigDecimal#div digits zero 1 7	d:1	div	d:7	i:0	"0.14285714285714285714285714285714e0"
BigDecimal#div digits zero 100 7	d:100	div	d:7	i:0	"0.14285714285714285714285714285714e2"
BigDecimal#div rational	d:7.5	div	r:1/2	15
BigDecimal#div zero	d:1	div	i:0	!ZeroDivisionError: divided by 0
BigDecimal#div nan	d:NaN	div	i:1	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#div infinity	d:Infinity	div	i:1	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#quo no digits	d:1	quo	i:3	"0.33333333333333333333333333333333e0"
BigDecimal#quo digits nil	d:1	quo	i:3	N	!TypeError: no implicit conversion from nil to integer
BigDecimal.limit with ops 1.23456789 2 1	%limit=i:1	d:1.23456789	@limitops	d:2	["0.3e1", "-0.8e0", "0.2e1", "0.6e0", "0.3e1", "0.2e1", "0.6e0", "0.24691358e1", "0.32345679e1"]
BigDecimal.limit with ops 1 3 1	%limit=i:1	d:1	@limitops	d:3	["0.4e1", "-0.2e1", "0.3e1", "0.3e0", "0.4e1", "0.3e1", "0.3e0", "0.3e1", "0.4e1"]
BigDecimal.limit with ops 123456789.123456789 0.5 1	%limit=i:1	d:123456789.123456789	@limitops	d:0.5	["0.1e9", "0.1e9", "0.6e8", "0.2e9", "0.1e9", "0.6e8", "0.2e9", "0.61728395e8", "0.12345679e9"]
BigDecimal.limit with ops 2 3 1	%limit=i:1	d:2	@limitops	d:3	["0.5e1", "-0.1e1", "0.6e1", "0.7e0", "0.5e1", "0.6e1", "0.7e0", "0.6e1", "0.5e1"]
BigDecimal.limit with ops 1e30 1e-30 1	%limit=i:1	d:1e30	@limitops	d:1e-30	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e31", "0.1e1", "0.1e61", "0.1e1", "0.1e31"]
BigDecimal.limit with ops 9.9999 0.0002 1	%limit=i:1	d:9.9999	@limitops	d:0.0002	["0.1e2", "0.1e2", "0.2e-2", "0.5e5", "0.1e2", "0.2e-2", "0.5e5", "0.199998e-2", "0.100001e2"]
BigDecimal.limit with ops 1.23456789 2 3	%limit=i:3	d:1.23456789	@limitops	d:2	["0.323e1", "-0.765e0", "0.247e1", "0.617e0", "0.323e1", "0.247e1", "0.617e0", "0.24691358e1", "0.32345679e1"]
BigDecimal.limit with ops 1 3 3	%limit=i:3	d:1	@limitops	d:3	["0.4e1", "-0.2e1", "0.3e1", "0.333e0", "0.4e1", "0.3e1", "0.333e0", "0.3e1", "0.4e1"]
BigDecimal.limit with ops 123456789.123456789 0.5 3	%limit=i:3	d:123456789.123456789	@limitops	d:0.5	["0.123e9", "0.123e9", "0.617e8", "0.247e9", "0.123e9", "0.617e8", "0.247e9", "0.61728395e8", "0.12345679e9"]
BigDecimal.limit with ops 2 3 3	%limit=i:3	d:2	@limitops	d:3	["0.5e1", "-0.1e1", "0.6e1", "0.667e0", "0.5e1", "0.6e1", "0.667e0", "0.6e1", "0.5e1"]
BigDecimal.limit with ops 1e30 1e-30 3	%limit=i:3	d:1e30	@limitops	d:1e-30	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e31", "0.1e1", "0.1e61", "0.1e1", "0.1e31"]
BigDecimal.limit with ops 9.9999 0.0002 3	%limit=i:3	d:9.9999	@limitops	d:0.0002	["0.1e2", "0.1e2", "0.2e-2", "0.5e5", "0.1e2", "0.2e-2", "0.5e5", "0.199998e-2", "0.100001e2"]
BigDecimal.limit with ops 1.23456789 2 5	%limit=i:5	d:1.23456789	@limitops	d:2	["0.32346e1", "-0.76543e0", "0.24691e1", "0.61728e0", "0.32346e1", "0.24691e1", "0.61728e0", "0.24691358e1", "0.32345679e1"]
BigDecimal.limit with ops 1 3 5	%limit=i:5	d:1	@limitops	d:3	["0.4e1", "-0.2e1", "0.3e1", "0.33333e0", "0.4e1", "0.3e1", "0.33333e0", "0.3e1", "0.4e1"]
BigDecimal.limit with ops 123456789.123456789 0.5 5	%limit=i:5	d:123456789.123456789	@limitops	d:0.5	["0.12346e9", "0.12346e9", "0.61728e8", "0.24691e9", "0.12346e9", "0.61728e8", "0.24691e9", "0.61728395e8", "0.12345679e9"]
BigDecimal.limit with ops 2 3 5	%limit=i:5	d:2	@limitops	d:3	["0.5e1", "-0.1e1", "0.6e1", "0.66667e0", "0.5e1", "0.6e1", "0.66667e0", "0.6e1", "0.5e1"]
BigDecimal.limit with ops 1e30 1e-30 5	%limit=i:5	d:1e30	@limitops	d:1e-30	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e31", "0.1e1", "0.1e61", "0.1e1", "0.1e31"]
BigDecimal.limit with ops 9.9999 0.0002 5	%limit=i:5	d:9.9999	@limitops	d:0.0002	["0.1e2", "0.99997e1", "0.2e-2", "0.5e5", "0.1e2", "0.2e-2", "0.5e5", "0.199998e-2", "0.100001e2"]
BigDecimal.limit with ops 1.23456789 2 10	%limit=i:10	d:1.23456789	@limitops	d:2	["0.323456789e1", "-0.76543211e0", "0.246913578e1", "0.617283945e0", "0.323456789e1", "0.246913578e1", "0.617283945e0", "0.24691358e1", "0.32345679e1"]
BigDecimal.limit with ops 1 3 10	%limit=i:10	d:1	@limitops	d:3	["0.4e1", "-0.2e1", "0.3e1", "0.3333333333e0", "0.4e1", "0.3e1", "0.3333333333e0", "0.3e1", "0.4e1"]
BigDecimal.limit with ops 123456789.123456789 0.5 10	%limit=i:10	d:123456789.123456789	@limitops	d:0.5	["0.1234567896e9", "0.1234567886e9", "0.6172839456e8", "0.2469135782e9", "0.1234567896e9", "0.6172839456e8", "0.2469135782e9", "0.61728395e8", "0.12345679e9"]
BigDecimal.limit with ops 2 3 10	%limit=i:10	d:2	@limitops	d:3	["0.5e1", "-0.1e1", "0.6e1", "0.6666666667e0", "0.5e1", "0.6e1", "0.6666666667e0", "0.6e1", "0.5e1"]
BigDecimal.limit with ops 1e30 1e-30 10	%limit=i:10	d:1e30	@limitops	d:1e-30	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e31", "0.1e1", "0.1e61", "0.1e1", "0.1e31"]
BigDecimal.limit with ops 9.9999 0.0002 10	%limit=i:10	d:9.9999	@limitops	d:0.0002	["0.100001e2", "0.99997e1", "0.199998e-2", "0.499995e5", "0.100001e2", "0.199998e-2", "0.499995e5", "0.199998e-2", "0.100001e2"]
BigDecimal.limit with ops 1.23456789 2 20	%limit=i:20	d:1.23456789	@limitops	d:2	["0.323456789e1", "-0.76543211e0", "0.246913578e1", "0.617283945e0", "0.323456789e1", "0.246913578e1", "0.617283945e0", "0.24691358e1", "0.32345679e1"]
BigDecimal.limit with ops 1 3 20	%limit=i:20	d:1	@limitops	d:3	["0.4e1", "-0.2e1", "0.3e1", "0.33333333333333333333e0", "0.4e1", "0.3e1", "0.33333333333333333333e0", "0.3e1", "0.4e1"]
BigDecimal.limit with ops 123456789.123456789 0.5 20	%limit=i:20	d:123456789.123456789	@limitops	d:0.5	["0.123456789623456789e9", "0.123456788623456789e9", "0.617283945617283945e8", "0.246913578246913578e9", "0.123456789623456789e9", "0.617283945617283945e8", "0.246913578246913578e9", "0.61728395e8", "0.12345679e9"]
BigDecimal.limit with ops 2 3 20	%limit=i:20	d:2	@limitops	d:3	["0.5e1", "-0.1e1", "0.6e1", "0.66666666666666666667e0", "0.5e1", "0.6e1", "0.66666666666666666667e0", "0.6e1", "0.5e1"]
BigDecimal.limit with ops 1e30 1e-30 20	%limit=i:20	d:1e30	@limitops	d:1e-30	["0.1e31", "0.1e31", "0.1e1", "0.1e61", "0.1e31", "0.1e1", "0.1e61", "0.1e1", "0.1e31"]
BigDecimal.limit with ops 9.9999 0.0002 20	%limit=i:20	d:9.9999	@limitops	d:0.0002	["0.100001e2", "0.99997e1", "0.199998e-2", "0.499995e5", "0.100001e2", "0.199998e-2", "0.499995e5", "0.199998e-2", "0.100001e2"]
BigDecimal.limit default	$B	limit	0
BigDecimal.limit negative	$B	limit	i:-1	!ArgumentError: argument must be positive
BigDecimal.limit string	$B	limit	s:a	!TypeError: no implicit conversion of String into Integer
BigDecimal.limit nil	$B	limit	N	0
BigDecimal#-@ unary 0	d:0	@unary	["-0.0", "0.0", "0.0", true, true, true]
BigDecimal#-@ 0	d:0	-@	"-0.0"
BigDecimal#+@ 0	d:0	+@	"0.0"
BigDecimal#abs 0	d:0	abs	"0.0"
BigDecimal#-@ unary -0	d:-0	@unary	["0.0", "-0.0", "0.0", true, true, true]
BigDecimal#-@ -0	d:-0	-@	"0.0"
BigDecimal#+@ -0	d:-0	+@	"-0.0"
BigDecimal#abs -0	d:-0	abs	"0.0"
BigDecimal#-@ unary 1	d:1	@unary	["-0.1e1", "0.1e1", "0.1e1", true, true, true]
BigDecimal#-@ 1	d:1	-@	"-0.1e1"
BigDecimal#+@ 1	d:1	+@	"0.1e1"
BigDecimal#abs 1	d:1	abs	"0.1e1"
BigDecimal#-@ unary -1	d:-1	@unary	["0.1e1", "-0.1e1", "0.1e1", true, true, true]
BigDecimal#-@ -1	d:-1	-@	"0.1e1"
BigDecimal#+@ -1	d:-1	+@	"-0.1e1"
BigDecimal#abs -1	d:-1	abs	"0.1e1"
BigDecimal#-@ unary 1.5	d:1.5	@unary	["-0.15e1", "0.15e1", "0.15e1", true, true, true]
BigDecimal#-@ 1.5	d:1.5	-@	"-0.15e1"
BigDecimal#+@ 1.5	d:1.5	+@	"0.15e1"
BigDecimal#abs 1.5	d:1.5	abs	"0.15e1"
BigDecimal#-@ unary -1.5	d:-1.5	@unary	["0.15e1", "-0.15e1", "0.15e1", true, true, true]
BigDecimal#-@ -1.5	d:-1.5	-@	"0.15e1"
BigDecimal#+@ -1.5	d:-1.5	+@	"-0.15e1"
BigDecimal#abs -1.5	d:-1.5	abs	"0.15e1"
BigDecimal#-@ unary 123456789012345678901234567890.5	d:123456789012345678901234567890.5	@unary	["-0.1234567890123456789012345678905e30", "0.1234567890123456789012345678905e30", "0.1234567890123456789012345678905e30", true, true, true]
BigDecimal#-@ 123456789012345678901234567890.5	d:123456789012345678901234567890.5	-@	"-0.1234567890123456789012345678905e30"
BigDecimal#+@ 123456789012345678901234567890.5	d:123456789012345678901234567890.5	+@	"0.1234567890123456789012345678905e30"
BigDecimal#abs 123456789012345678901234567890.5	d:123456789012345678901234567890.5	abs	"0.1234567890123456789012345678905e30"
BigDecimal#-@ unary 1e-20	d:1e-20	@unary	["-0.1e-19", "0.1e-19", "0.1e-19", true, true, true]
BigDecimal#-@ 1e-20	d:1e-20	-@	"-0.1e-19"
BigDecimal#+@ 1e-20	d:1e-20	+@	"0.1e-19"
BigDecimal#abs 1e-20	d:1e-20	abs	"0.1e-19"
BigDecimal#-@ unary NaN	d:NaN	@unary	["NaN", "NaN", "NaN", true, true, true]
BigDecimal#-@ NaN	d:NaN	-@	"NaN"
BigDecimal#+@ NaN	d:NaN	+@	"NaN"
BigDecimal#abs NaN	d:NaN	abs	"NaN"
BigDecimal#-@ unary Infinity	d:Infinity	@unary	["-Infinity", "Infinity", "Infinity", true, true, true]
BigDecimal#-@ Infinity	d:Infinity	-@	"-Infinity"
BigDecimal#+@ Infinity	d:Infinity	+@	"Infinity"
BigDecimal#abs Infinity	d:Infinity	abs	"Infinity"
BigDecimal#-@ unary -Infinity	d:-Infinity	@unary	["Infinity", "-Infinity", "Infinity", true, true, true]
BigDecimal#-@ -Infinity	d:-Infinity	-@	"Infinity"
BigDecimal#+@ -Infinity	d:-Infinity	+@	"-Infinity"
BigDecimal#abs -Infinity	d:-Infinity	abs	"Infinity"
BigDecimal#clone same object	d:1.5	@unary	["-0.15e1", "0.15e1", "0.15e1", true, true, true]
BigDecimal#dup same object	d:1.5	@unary	["-0.15e1", "0.15e1", "0.15e1", true, true, true]
BigDecimal#hash class	d:1.5	@unary	["-0.15e1", "0.15e1", "0.15e1", true, true, true]
BigDecimal#hash equal values 1 1.0	d:1	@samehash	d:1.0	true
BigDecimal#hash equal values 1 2	d:1	@samehash	d:2	false
BigDecimal#hash equal values 0 -0	d:0	@samehash	d:-0	false
BigDecimal#hash equal values NaN NaN	d:NaN	@samehash	d:NaN	true
BigDecimal#hash equal values 1e20 100000000000000000000	d:1e20	@samehash	d:100000000000000000000	true
BigDecimal#hash equal values 0.5 -0.5	d:0.5	@samehash	d:-0.5	false
BigDecimal#hash equal values 1.5 1.50	d:1.5	@samehash	d:1.50	true
BigDecimal#eql? i:1	d:1.5	eql?	i:1	false
BigDecimal#=== i:1	d:1	===	i:1	true
BigDecimal#eql? f:1.5	d:1.5	eql?	f:1.5	true
BigDecimal#=== f:1.5	d:1	===	f:1.5	false
BigDecimal#eql? r:3/2	d:1.5	eql?	r:3/2	true
BigDecimal#=== r:3/2	d:1	===	r:3/2	false
BigDecimal#eql? s:1	d:1.5	eql?	s:1	false
BigDecimal#=== s:1	d:1	===	s:1	false
BigDecimal#round all 0 N	d:0	@roundall	N	[0, 0, 0, 0]
BigDecimal#round all 0 i:0	d:0	@roundall	i:0	[0, "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:1	d:0	@roundall	i:1	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:2	d:0	@roundall	i:2	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:3	d:0	@roundall	i:3	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:9	d:0	@roundall	i:9	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:-1	d:0	@roundall	i:-1	[0, "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:-2	d:0	@roundall	i:-2	[0, "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:-5	d:0	@roundall	i:-5	[0, "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:-10	d:0	@roundall	i:-10	[0, "0.0", "0.0", "0.0"]
BigDecimal#round all 0 i:-20	d:0	@roundall	i:-20	[0, "0.0", "0.0", "0.0"]
BigDecimal#fix 0	d:0	fix	"0.0"
BigDecimal#frac 0	d:0	frac	"0.0"
BigDecimal#round 0	d:0	round	0
BigDecimal#round 0 2	d:0	round	i:2	"0.0"
BigDecimal#round 0 -2	d:0	round	i:-2	0
BigDecimal#truncate 0	d:0	truncate	0
BigDecimal#truncate 0 2	d:0	truncate	i:2	"0.0"
BigDecimal#truncate 0 -2	d:0	truncate	i:-2	"0.0"
BigDecimal#floor 0	d:0	floor	0
BigDecimal#floor 0 2	d:0	floor	i:2	"0.0"
BigDecimal#floor 0 -2	d:0	floor	i:-2	"0.0"
BigDecimal#ceil 0	d:0	ceil	0
BigDecimal#ceil 0 2	d:0	ceil	i:2	"0.0"
BigDecimal#ceil 0 -2	d:0	ceil	i:-2	"0.0"
BigDecimal#round all -0 N	d:-0	@roundall	N	[0, 0, 0, 0]
BigDecimal#round all -0 i:0	d:-0	@roundall	i:0	[0, "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:1	d:-0	@roundall	i:1	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:2	d:-0	@roundall	i:2	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:3	d:-0	@roundall	i:3	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:9	d:-0	@roundall	i:9	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:-1	d:-0	@roundall	i:-1	[0, "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:-2	d:-0	@roundall	i:-2	[0, "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:-5	d:-0	@roundall	i:-5	[0, "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:-10	d:-0	@roundall	i:-10	[0, "-0.0", "-0.0", "-0.0"]
BigDecimal#round all -0 i:-20	d:-0	@roundall	i:-20	[0, "-0.0", "-0.0", "-0.0"]
BigDecimal#fix -0	d:-0	fix	"-0.0"
BigDecimal#frac -0	d:-0	frac	"-0.0"
BigDecimal#round -0	d:-0	round	0
BigDecimal#round -0 2	d:-0	round	i:2	"-0.0"
BigDecimal#round -0 -2	d:-0	round	i:-2	0
BigDecimal#truncate -0	d:-0	truncate	0
BigDecimal#truncate -0 2	d:-0	truncate	i:2	"-0.0"
BigDecimal#truncate -0 -2	d:-0	truncate	i:-2	"-0.0"
BigDecimal#floor -0	d:-0	floor	0
BigDecimal#floor -0 2	d:-0	floor	i:2	"-0.0"
BigDecimal#floor -0 -2	d:-0	floor	i:-2	"-0.0"
BigDecimal#ceil -0	d:-0	ceil	0
BigDecimal#ceil -0 2	d:-0	ceil	i:2	"-0.0"
BigDecimal#ceil -0 -2	d:-0	ceil	i:-2	"-0.0"
BigDecimal#round all 1 N	d:1	@roundall	N	[1, 1, 1, 1]
BigDecimal#round all 1 i:0	d:1	@roundall	i:0	[1, "0.1e1", "0.1e1", "0.1e1"]
BigDecimal#round all 1 i:1	d:1	@roundall	i:1	["0.1e1", "0.1e1", "0.1e1", "0.1e1"]
BigDecimal#round all 1 i:2	d:1	@roundall	i:2	["0.1e1", "0.1e1", "0.1e1", "0.1e1"]
BigDecimal#round all 1 i:3	d:1	@roundall	i:3	["0.1e1", "0.1e1", "0.1e1", "0.1e1"]
BigDecimal#round all 1 i:9	d:1	@roundall	i:9	["0.1e1", "0.1e1", "0.1e1", "0.1e1"]
BigDecimal#round all 1 i:-1	d:1	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 1 i:-2	d:1	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 1 i:-5	d:1	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 1 i:-10	d:1	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 1 i:-20	d:1	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 1	d:1	fix	"0.1e1"
BigDecimal#frac 1	d:1	frac	"0.0"
BigDecimal#round 1	d:1	round	1
BigDecimal#round 1 2	d:1	round	i:2	"0.1e1"
BigDecimal#round 1 -2	d:1	round	i:-2	0
BigDecimal#truncate 1	d:1	truncate	1
BigDecimal#truncate 1 2	d:1	truncate	i:2	"0.1e1"
BigDecimal#truncate 1 -2	d:1	truncate	i:-2	"0.0"
BigDecimal#floor 1	d:1	floor	1
BigDecimal#floor 1 2	d:1	floor	i:2	"0.1e1"
BigDecimal#floor 1 -2	d:1	floor	i:-2	"0.0"
BigDecimal#ceil 1	d:1	ceil	1
BigDecimal#ceil 1 2	d:1	ceil	i:2	"0.1e1"
BigDecimal#ceil 1 -2	d:1	ceil	i:-2	"0.1e3"
BigDecimal#round all -1 N	d:-1	@roundall	N	[-1, -1, -1, -1]
BigDecimal#round all -1 i:0	d:-1	@roundall	i:0	[-1, "-0.1e1", "-0.1e1", "-0.1e1"]
BigDecimal#round all -1 i:1	d:-1	@roundall	i:1	["-0.1e1", "-0.1e1", "-0.1e1", "-0.1e1"]
BigDecimal#round all -1 i:2	d:-1	@roundall	i:2	["-0.1e1", "-0.1e1", "-0.1e1", "-0.1e1"]
BigDecimal#round all -1 i:3	d:-1	@roundall	i:3	["-0.1e1", "-0.1e1", "-0.1e1", "-0.1e1"]
BigDecimal#round all -1 i:9	d:-1	@roundall	i:9	["-0.1e1", "-0.1e1", "-0.1e1", "-0.1e1"]
BigDecimal#round all -1 i:-1	d:-1	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -1 i:-2	d:-1	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -1 i:-5	d:-1	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -1 i:-10	d:-1	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -1 i:-20	d:-1	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -1	d:-1	fix	"-0.1e1"
BigDecimal#frac -1	d:-1	frac	"-0.0"
BigDecimal#round -1	d:-1	round	-1
BigDecimal#round -1 2	d:-1	round	i:2	"-0.1e1"
BigDecimal#round -1 -2	d:-1	round	i:-2	0
BigDecimal#truncate -1	d:-1	truncate	-1
BigDecimal#truncate -1 2	d:-1	truncate	i:2	"-0.1e1"
BigDecimal#truncate -1 -2	d:-1	truncate	i:-2	"-0.0"
BigDecimal#floor -1	d:-1	floor	-1
BigDecimal#floor -1 2	d:-1	floor	i:2	"-0.1e1"
BigDecimal#floor -1 -2	d:-1	floor	i:-2	"-0.1e3"
BigDecimal#ceil -1	d:-1	ceil	-1
BigDecimal#ceil -1 2	d:-1	ceil	i:2	"-0.1e1"
BigDecimal#ceil -1 -2	d:-1	ceil	i:-2	"-0.0"
BigDecimal#round all 0.5 N	d:0.5	@roundall	N	[1, 0, 0, 1]
BigDecimal#round all 0.5 i:0	d:0.5	@roundall	i:0	[1, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 0.5 i:1	d:0.5	@roundall	i:1	["0.5e0", "0.5e0", "0.5e0", "0.5e0"]
BigDecimal#round all 0.5 i:2	d:0.5	@roundall	i:2	["0.5e0", "0.5e0", "0.5e0", "0.5e0"]
BigDecimal#round all 0.5 i:3	d:0.5	@roundall	i:3	["0.5e0", "0.5e0", "0.5e0", "0.5e0"]
BigDecimal#round all 0.5 i:9	d:0.5	@roundall	i:9	["0.5e0", "0.5e0", "0.5e0", "0.5e0"]
BigDecimal#round all 0.5 i:-1	d:0.5	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 0.5 i:-2	d:0.5	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 0.5 i:-5	d:0.5	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 0.5 i:-10	d:0.5	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 0.5 i:-20	d:0.5	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 0.5	d:0.5	fix	"0.0"
BigDecimal#frac 0.5	d:0.5	frac	"0.5e0"
BigDecimal#round 0.5	d:0.5	round	1
BigDecimal#round 0.5 2	d:0.5	round	i:2	"0.5e0"
BigDecimal#round 0.5 -2	d:0.5	round	i:-2	0
BigDecimal#truncate 0.5	d:0.5	truncate	0
BigDecimal#truncate 0.5 2	d:0.5	truncate	i:2	"0.5e0"
BigDecimal#truncate 0.5 -2	d:0.5	truncate	i:-2	"0.0"
BigDecimal#floor 0.5	d:0.5	floor	0
BigDecimal#floor 0.5 2	d:0.5	floor	i:2	"0.5e0"
BigDecimal#floor 0.5 -2	d:0.5	floor	i:-2	"0.0"
BigDecimal#ceil 0.5	d:0.5	ceil	1
BigDecimal#ceil 0.5 2	d:0.5	ceil	i:2	"0.5e0"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#ceil 0.5 -2	d:0.5	ceil	i:-2	"0.1e3"
BigDecimal#round all -0.5 N	d:-0.5	@roundall	N	[-1, 0, -1, 0]
BigDecimal#round all -0.5 i:0	d:-0.5	@roundall	i:0	[-1, "-0.0", "-0.1e1", "-0.0"]
BigDecimal#round all -0.5 i:1	d:-0.5	@roundall	i:1	["-0.5e0", "-0.5e0", "-0.5e0", "-0.5e0"]
BigDecimal#round all -0.5 i:2	d:-0.5	@roundall	i:2	["-0.5e0", "-0.5e0", "-0.5e0", "-0.5e0"]
BigDecimal#round all -0.5 i:3	d:-0.5	@roundall	i:3	["-0.5e0", "-0.5e0", "-0.5e0", "-0.5e0"]
BigDecimal#round all -0.5 i:9	d:-0.5	@roundall	i:9	["-0.5e0", "-0.5e0", "-0.5e0", "-0.5e0"]
BigDecimal#round all -0.5 i:-1	d:-0.5	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -0.5 i:-2	d:-0.5	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -0.5 i:-5	d:-0.5	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -0.5 i:-10	d:-0.5	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -0.5 i:-20	d:-0.5	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -0.5	d:-0.5	fix	"-0.0"
BigDecimal#frac -0.5	d:-0.5	frac	"-0.5e0"
BigDecimal#round -0.5	d:-0.5	round	-1
BigDecimal#round -0.5 2	d:-0.5	round	i:2	"-0.5e0"
BigDecimal#round -0.5 -2	d:-0.5	round	i:-2	0
BigDecimal#truncate -0.5	d:-0.5	truncate	0
BigDecimal#truncate -0.5 2	d:-0.5	truncate	i:2	"-0.5e0"
BigDecimal#truncate -0.5 -2	d:-0.5	truncate	i:-2	"-0.0"
BigDecimal#floor -0.5	d:-0.5	floor	-1
BigDecimal#floor -0.5 2	d:-0.5	floor	i:2	"-0.5e0"
BigDecimal#floor -0.5 -2	d:-0.5	floor	i:-2	"-0.1e3"
BigDecimal#ceil -0.5	d:-0.5	ceil	0
BigDecimal#ceil -0.5 2	d:-0.5	ceil	i:2	"-0.5e0"
BigDecimal#ceil -0.5 -2	d:-0.5	ceil	i:-2	"-0.0"
BigDecimal#round all 1.5 N	d:1.5	@roundall	N	[2, 1, 1, 2]
BigDecimal#round all 1.5 i:0	d:1.5	@roundall	i:0	[2, "0.1e1", "0.1e1", "0.2e1"]
BigDecimal#round all 1.5 i:1	d:1.5	@roundall	i:1	["0.15e1", "0.15e1", "0.15e1", "0.15e1"]
BigDecimal#round all 1.5 i:2	d:1.5	@roundall	i:2	["0.15e1", "0.15e1", "0.15e1", "0.15e1"]
BigDecimal#round all 1.5 i:3	d:1.5	@roundall	i:3	["0.15e1", "0.15e1", "0.15e1", "0.15e1"]
BigDecimal#round all 1.5 i:9	d:1.5	@roundall	i:9	["0.15e1", "0.15e1", "0.15e1", "0.15e1"]
BigDecimal#round all 1.5 i:-1	d:1.5	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 1.5 i:-2	d:1.5	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 1.5 i:-5	d:1.5	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 1.5 i:-10	d:1.5	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 1.5 i:-20	d:1.5	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 1.5	d:1.5	fix	"0.1e1"
BigDecimal#frac 1.5	d:1.5	frac	"0.5e0"
BigDecimal#round 1.5	d:1.5	round	2
BigDecimal#round 1.5 2	d:1.5	round	i:2	"0.15e1"
BigDecimal#round 1.5 -2	d:1.5	round	i:-2	0
BigDecimal#truncate 1.5	d:1.5	truncate	1
BigDecimal#truncate 1.5 2	d:1.5	truncate	i:2	"0.15e1"
BigDecimal#truncate 1.5 -2	d:1.5	truncate	i:-2	"0.0"
BigDecimal#floor 1.5	d:1.5	floor	1
BigDecimal#floor 1.5 2	d:1.5	floor	i:2	"0.15e1"
BigDecimal#floor 1.5 -2	d:1.5	floor	i:-2	"0.0"
BigDecimal#ceil 1.5	d:1.5	ceil	2
BigDecimal#ceil 1.5 2	d:1.5	ceil	i:2	"0.15e1"
BigDecimal#ceil 1.5 -2	d:1.5	ceil	i:-2	"0.1e3"
BigDecimal#round all -1.5 N	d:-1.5	@roundall	N	[-2, -1, -2, -1]
BigDecimal#round all -1.5 i:0	d:-1.5	@roundall	i:0	[-2, "-0.1e1", "-0.2e1", "-0.1e1"]
BigDecimal#round all -1.5 i:1	d:-1.5	@roundall	i:1	["-0.15e1", "-0.15e1", "-0.15e1", "-0.15e1"]
BigDecimal#round all -1.5 i:2	d:-1.5	@roundall	i:2	["-0.15e1", "-0.15e1", "-0.15e1", "-0.15e1"]
BigDecimal#round all -1.5 i:3	d:-1.5	@roundall	i:3	["-0.15e1", "-0.15e1", "-0.15e1", "-0.15e1"]
BigDecimal#round all -1.5 i:9	d:-1.5	@roundall	i:9	["-0.15e1", "-0.15e1", "-0.15e1", "-0.15e1"]
BigDecimal#round all -1.5 i:-1	d:-1.5	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -1.5 i:-2	d:-1.5	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -1.5 i:-5	d:-1.5	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -1.5 i:-10	d:-1.5	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -1.5 i:-20	d:-1.5	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -1.5	d:-1.5	fix	"-0.1e1"
BigDecimal#frac -1.5	d:-1.5	frac	"-0.5e0"
BigDecimal#round -1.5	d:-1.5	round	-2
BigDecimal#round -1.5 2	d:-1.5	round	i:2	"-0.15e1"
BigDecimal#round -1.5 -2	d:-1.5	round	i:-2	0
BigDecimal#truncate -1.5	d:-1.5	truncate	-1
BigDecimal#truncate -1.5 2	d:-1.5	truncate	i:2	"-0.15e1"
BigDecimal#truncate -1.5 -2	d:-1.5	truncate	i:-2	"-0.0"
BigDecimal#floor -1.5	d:-1.5	floor	-2
BigDecimal#floor -1.5 2	d:-1.5	floor	i:2	"-0.15e1"
BigDecimal#floor -1.5 -2	d:-1.5	floor	i:-2	"-0.1e3"
BigDecimal#ceil -1.5	d:-1.5	ceil	-1
BigDecimal#ceil -1.5 2	d:-1.5	ceil	i:2	"-0.15e1"
BigDecimal#ceil -1.5 -2	d:-1.5	ceil	i:-2	"-0.0"
BigDecimal#round all 2.5 N	d:2.5	@roundall	N	[3, 2, 2, 3]
BigDecimal#round all 2.5 i:0	d:2.5	@roundall	i:0	[3, "0.2e1", "0.2e1", "0.3e1"]
BigDecimal#round all 2.5 i:1	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round all 2.5 i:2	d:2.5	@roundall	i:2	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round all 2.5 i:3	d:2.5	@roundall	i:3	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round all 2.5 i:9	d:2.5	@roundall	i:9	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round all 2.5 i:-1	d:2.5	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 2.5 i:-2	d:2.5	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 2.5 i:-5	d:2.5	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 2.5 i:-10	d:2.5	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 2.5 i:-20	d:2.5	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 2.5	d:2.5	fix	"0.2e1"
BigDecimal#frac 2.5	d:2.5	frac	"0.5e0"
BigDecimal#round 2.5	d:2.5	round	3
BigDecimal#round 2.5 2	d:2.5	round	i:2	"0.25e1"
BigDecimal#round 2.5 -2	d:2.5	round	i:-2	0
BigDecimal#truncate 2.5	d:2.5	truncate	2
BigDecimal#truncate 2.5 2	d:2.5	truncate	i:2	"0.25e1"
BigDecimal#truncate 2.5 -2	d:2.5	truncate	i:-2	"0.0"
BigDecimal#floor 2.5	d:2.5	floor	2
BigDecimal#floor 2.5 2	d:2.5	floor	i:2	"0.25e1"
BigDecimal#floor 2.5 -2	d:2.5	floor	i:-2	"0.0"
BigDecimal#ceil 2.5	d:2.5	ceil	3
BigDecimal#ceil 2.5 2	d:2.5	ceil	i:2	"0.25e1"
BigDecimal#ceil 2.5 -2	d:2.5	ceil	i:-2	"0.1e3"
BigDecimal#round all -2.5 N	d:-2.5	@roundall	N	[-3, -2, -3, -2]
BigDecimal#round all -2.5 i:0	d:-2.5	@roundall	i:0	[-3, "-0.2e1", "-0.3e1", "-0.2e1"]
BigDecimal#round all -2.5 i:1	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round all -2.5 i:2	d:-2.5	@roundall	i:2	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round all -2.5 i:3	d:-2.5	@roundall	i:3	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round all -2.5 i:9	d:-2.5	@roundall	i:9	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round all -2.5 i:-1	d:-2.5	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -2.5 i:-2	d:-2.5	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -2.5 i:-5	d:-2.5	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -2.5 i:-10	d:-2.5	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -2.5 i:-20	d:-2.5	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -2.5	d:-2.5	fix	"-0.2e1"
BigDecimal#frac -2.5	d:-2.5	frac	"-0.5e0"
BigDecimal#round -2.5	d:-2.5	round	-3
BigDecimal#round -2.5 2	d:-2.5	round	i:2	"-0.25e1"
BigDecimal#round -2.5 -2	d:-2.5	round	i:-2	0
BigDecimal#truncate -2.5	d:-2.5	truncate	-2
BigDecimal#truncate -2.5 2	d:-2.5	truncate	i:2	"-0.25e1"
BigDecimal#truncate -2.5 -2	d:-2.5	truncate	i:-2	"-0.0"
BigDecimal#floor -2.5	d:-2.5	floor	-3
BigDecimal#floor -2.5 2	d:-2.5	floor	i:2	"-0.25e1"
BigDecimal#floor -2.5 -2	d:-2.5	floor	i:-2	"-0.1e3"
BigDecimal#ceil -2.5	d:-2.5	ceil	-2
BigDecimal#ceil -2.5 2	d:-2.5	ceil	i:2	"-0.25e1"
BigDecimal#ceil -2.5 -2	d:-2.5	ceil	i:-2	"-0.0"
BigDecimal#round all 3.14159 N	d:3.14159	@roundall	N	[3, 3, 3, 4]
BigDecimal#round all 3.14159 i:0	d:3.14159	@roundall	i:0	[3, "0.3e1", "0.3e1", "0.4e1"]
BigDecimal#round all 3.14159 i:1	d:3.14159	@roundall	i:1	["0.31e1", "0.31e1", "0.31e1", "0.32e1"]
BigDecimal#round all 3.14159 i:2	d:3.14159	@roundall	i:2	["0.314e1", "0.314e1", "0.314e1", "0.315e1"]
BigDecimal#round all 3.14159 i:3	d:3.14159	@roundall	i:3	["0.3142e1", "0.3141e1", "0.3141e1", "0.3142e1"]
BigDecimal#round all 3.14159 i:9	d:3.14159	@roundall	i:9	["0.314159e1", "0.314159e1", "0.314159e1", "0.314159e1"]
BigDecimal#round all 3.14159 i:-1	d:3.14159	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 3.14159 i:-2	d:3.14159	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 3.14159 i:-5	d:3.14159	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 3.14159 i:-10	d:3.14159	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 3.14159 i:-20	d:3.14159	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 3.14159	d:3.14159	fix	"0.3e1"
BigDecimal#frac 3.14159	d:3.14159	frac	"0.14159e0"
BigDecimal#round 3.14159	d:3.14159	round	3
BigDecimal#round 3.14159 2	d:3.14159	round	i:2	"0.314e1"
BigDecimal#round 3.14159 -2	d:3.14159	round	i:-2	0
BigDecimal#truncate 3.14159	d:3.14159	truncate	3
BigDecimal#truncate 3.14159 2	d:3.14159	truncate	i:2	"0.314e1"
BigDecimal#truncate 3.14159 -2	d:3.14159	truncate	i:-2	"0.0"
BigDecimal#floor 3.14159	d:3.14159	floor	3
BigDecimal#floor 3.14159 2	d:3.14159	floor	i:2	"0.314e1"
BigDecimal#floor 3.14159 -2	d:3.14159	floor	i:-2	"0.0"
BigDecimal#ceil 3.14159	d:3.14159	ceil	4
BigDecimal#ceil 3.14159 2	d:3.14159	ceil	i:2	"0.315e1"
BigDecimal#ceil 3.14159 -2	d:3.14159	ceil	i:-2	"0.1e3"
BigDecimal#round all -3.14159 N	d:-3.14159	@roundall	N	[-3, -3, -4, -3]
BigDecimal#round all -3.14159 i:0	d:-3.14159	@roundall	i:0	[-3, "-0.3e1", "-0.4e1", "-0.3e1"]
BigDecimal#round all -3.14159 i:1	d:-3.14159	@roundall	i:1	["-0.31e1", "-0.31e1", "-0.32e1", "-0.31e1"]
BigDecimal#round all -3.14159 i:2	d:-3.14159	@roundall	i:2	["-0.314e1", "-0.314e1", "-0.315e1", "-0.314e1"]
BigDecimal#round all -3.14159 i:3	d:-3.14159	@roundall	i:3	["-0.3142e1", "-0.3141e1", "-0.3142e1", "-0.3141e1"]
BigDecimal#round all -3.14159 i:9	d:-3.14159	@roundall	i:9	["-0.314159e1", "-0.314159e1", "-0.314159e1", "-0.314159e1"]
BigDecimal#round all -3.14159 i:-1	d:-3.14159	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -3.14159 i:-2	d:-3.14159	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -3.14159 i:-5	d:-3.14159	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -3.14159 i:-10	d:-3.14159	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -3.14159 i:-20	d:-3.14159	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -3.14159	d:-3.14159	fix	"-0.3e1"
BigDecimal#frac -3.14159	d:-3.14159	frac	"-0.14159e0"
BigDecimal#round -3.14159	d:-3.14159	round	-3
BigDecimal#round -3.14159 2	d:-3.14159	round	i:2	"-0.314e1"
BigDecimal#round -3.14159 -2	d:-3.14159	round	i:-2	0
BigDecimal#truncate -3.14159	d:-3.14159	truncate	-3
BigDecimal#truncate -3.14159 2	d:-3.14159	truncate	i:2	"-0.314e1"
BigDecimal#truncate -3.14159 -2	d:-3.14159	truncate	i:-2	"-0.0"
BigDecimal#floor -3.14159	d:-3.14159	floor	-4
BigDecimal#floor -3.14159 2	d:-3.14159	floor	i:2	"-0.315e1"
BigDecimal#floor -3.14159 -2	d:-3.14159	floor	i:-2	"-0.1e3"
BigDecimal#ceil -3.14159	d:-3.14159	ceil	-3
BigDecimal#ceil -3.14159 2	d:-3.14159	ceil	i:2	"-0.314e1"
BigDecimal#ceil -3.14159 -2	d:-3.14159	ceil	i:-2	"-0.0"
BigDecimal#round all 13345.234 N	d:13345.234	@roundall	N	[13345, 13345, 13345, 13346]
BigDecimal#round all 13345.234 i:0	d:13345.234	@roundall	i:0	[13345, "0.13345e5", "0.13345e5", "0.13346e5"]
BigDecimal#round all 13345.234 i:1	d:13345.234	@roundall	i:1	["0.133452e5", "0.133452e5", "0.133452e5", "0.133453e5"]
BigDecimal#round all 13345.234 i:2	d:13345.234	@roundall	i:2	["0.1334523e5", "0.1334523e5", "0.1334523e5", "0.1334524e5"]
BigDecimal#round all 13345.234 i:3	d:13345.234	@roundall	i:3	["0.13345234e5", "0.13345234e5", "0.13345234e5", "0.13345234e5"]
BigDecimal#round all 13345.234 i:9	d:13345.234	@roundall	i:9	["0.13345234e5", "0.13345234e5", "0.13345234e5", "0.13345234e5"]
BigDecimal#round all 13345.234 i:-1	d:13345.234	@roundall	i:-1	[13350, "0.1334e5", "0.1334e5", "0.1335e5"]
BigDecimal#round all 13345.234 i:-2	d:13345.234	@roundall	i:-2	[13300, "0.133e5", "0.133e5", "0.134e5"]
BigDecimal#round all 13345.234 i:-5	d:13345.234	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 13345.234 i:-10	d:13345.234	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 13345.234 i:-20	d:13345.234	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 13345.234	d:13345.234	fix	"0.13345e5"
BigDecimal#frac 13345.234	d:13345.234	frac	"0.234e0"
BigDecimal#round 13345.234	d:13345.234	round	13345
BigDecimal#round 13345.234 2	d:13345.234	round	i:2	"0.1334523e5"
BigDecimal#round 13345.234 -2	d:13345.234	round	i:-2	13300
BigDecimal#truncate 13345.234	d:13345.234	truncate	13345
BigDecimal#truncate 13345.234 2	d:13345.234	truncate	i:2	"0.1334523e5"
BigDecimal#truncate 13345.234 -2	d:13345.234	truncate	i:-2	"0.133e5"
BigDecimal#floor 13345.234	d:13345.234	floor	13345
BigDecimal#floor 13345.234 2	d:13345.234	floor	i:2	"0.1334523e5"
BigDecimal#floor 13345.234 -2	d:13345.234	floor	i:-2	"0.133e5"
BigDecimal#ceil 13345.234	d:13345.234	ceil	13346
BigDecimal#ceil 13345.234 2	d:13345.234	ceil	i:2	"0.1334524e5"
BigDecimal#ceil 13345.234 -2	d:13345.234	ceil	i:-2	"0.134e5"
BigDecimal#round all -13345.234 N	d:-13345.234	@roundall	N	[-13345, -13345, -13346, -13345]
BigDecimal#round all -13345.234 i:0	d:-13345.234	@roundall	i:0	[-13345, "-0.13345e5", "-0.13346e5", "-0.13345e5"]
BigDecimal#round all -13345.234 i:1	d:-13345.234	@roundall	i:1	["-0.133452e5", "-0.133452e5", "-0.133453e5", "-0.133452e5"]
BigDecimal#round all -13345.234 i:2	d:-13345.234	@roundall	i:2	["-0.1334523e5", "-0.1334523e5", "-0.1334524e5", "-0.1334523e5"]
BigDecimal#round all -13345.234 i:3	d:-13345.234	@roundall	i:3	["-0.13345234e5", "-0.13345234e5", "-0.13345234e5", "-0.13345234e5"]
BigDecimal#round all -13345.234 i:9	d:-13345.234	@roundall	i:9	["-0.13345234e5", "-0.13345234e5", "-0.13345234e5", "-0.13345234e5"]
BigDecimal#round all -13345.234 i:-1	d:-13345.234	@roundall	i:-1	[-13350, "-0.1334e5", "-0.1335e5", "-0.1334e5"]
BigDecimal#round all -13345.234 i:-2	d:-13345.234	@roundall	i:-2	[-13300, "-0.133e5", "-0.134e5", "-0.133e5"]
BigDecimal#round all -13345.234 i:-5	d:-13345.234	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -13345.234 i:-10	d:-13345.234	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -13345.234 i:-20	d:-13345.234	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -13345.234	d:-13345.234	fix	"-0.13345e5"
BigDecimal#frac -13345.234	d:-13345.234	frac	"-0.234e0"
BigDecimal#round -13345.234	d:-13345.234	round	-13345
BigDecimal#round -13345.234 2	d:-13345.234	round	i:2	"-0.1334523e5"
BigDecimal#round -13345.234 -2	d:-13345.234	round	i:-2	-13300
BigDecimal#truncate -13345.234	d:-13345.234	truncate	-13345
BigDecimal#truncate -13345.234 2	d:-13345.234	truncate	i:2	"-0.1334523e5"
BigDecimal#truncate -13345.234 -2	d:-13345.234	truncate	i:-2	"-0.133e5"
BigDecimal#floor -13345.234	d:-13345.234	floor	-13346
BigDecimal#floor -13345.234 2	d:-13345.234	floor	i:2	"-0.1334524e5"
BigDecimal#floor -13345.234 -2	d:-13345.234	floor	i:-2	"-0.134e5"
BigDecimal#ceil -13345.234	d:-13345.234	ceil	-13345
BigDecimal#ceil -13345.234 2	d:-13345.234	ceil	i:2	"-0.1334523e5"
BigDecimal#ceil -13345.234 -2	d:-13345.234	ceil	i:-2	"-0.133e5"
BigDecimal#round all 999.999 N	d:999.999	@roundall	N	[1000, 999, 999, 1000]
BigDecimal#round all 999.999 i:0	d:999.999	@roundall	i:0	[1000, "0.999e3", "0.999e3", "0.1e4"]
BigDecimal#round all 999.999 i:1	d:999.999	@roundall	i:1	["0.1e4", "0.9999e3", "0.9999e3", "0.1e4"]
BigDecimal#round all 999.999 i:2	d:999.999	@roundall	i:2	["0.1e4", "0.99999e3", "0.99999e3", "0.1e4"]
BigDecimal#round all 999.999 i:3	d:999.999	@roundall	i:3	["0.999999e3", "0.999999e3", "0.999999e3", "0.999999e3"]
BigDecimal#round all 999.999 i:9	d:999.999	@roundall	i:9	["0.999999e3", "0.999999e3", "0.999999e3", "0.999999e3"]
BigDecimal#round all 999.999 i:-1	d:999.999	@roundall	i:-1	[1000, "0.99e3", "0.99e3", "0.1e4"]
BigDecimal#round all 999.999 i:-2	d:999.999	@roundall	i:-2	[1000, "0.9e3", "0.9e3", "0.1e4"]
BigDecimal#round all 999.999 i:-5	d:999.999	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 999.999 i:-10	d:999.999	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 999.999 i:-20	d:999.999	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 999.999	d:999.999	fix	"0.999e3"
BigDecimal#frac 999.999	d:999.999	frac	"0.999e0"
BigDecimal#round 999.999	d:999.999	round	1000
BigDecimal#round 999.999 2	d:999.999	round	i:2	"0.1e4"
BigDecimal#round 999.999 -2	d:999.999	round	i:-2	1000
BigDecimal#truncate 999.999	d:999.999	truncate	999
BigDecimal#truncate 999.999 2	d:999.999	truncate	i:2	"0.99999e3"
BigDecimal#truncate 999.999 -2	d:999.999	truncate	i:-2	"0.9e3"
BigDecimal#floor 999.999	d:999.999	floor	999
BigDecimal#floor 999.999 2	d:999.999	floor	i:2	"0.99999e3"
BigDecimal#floor 999.999 -2	d:999.999	floor	i:-2	"0.9e3"
BigDecimal#ceil 999.999	d:999.999	ceil	1000
BigDecimal#ceil 999.999 2	d:999.999	ceil	i:2	"0.1e4"
BigDecimal#ceil 999.999 -2	d:999.999	ceil	i:-2	"0.1e4"
BigDecimal#round all -999.999 N	d:-999.999	@roundall	N	[-1000, -999, -1000, -999]
BigDecimal#round all -999.999 i:0	d:-999.999	@roundall	i:0	[-1000, "-0.999e3", "-0.1e4", "-0.999e3"]
BigDecimal#round all -999.999 i:1	d:-999.999	@roundall	i:1	["-0.1e4", "-0.9999e3", "-0.1e4", "-0.9999e3"]
BigDecimal#round all -999.999 i:2	d:-999.999	@roundall	i:2	["-0.1e4", "-0.99999e3", "-0.1e4", "-0.99999e3"]
BigDecimal#round all -999.999 i:3	d:-999.999	@roundall	i:3	["-0.999999e3", "-0.999999e3", "-0.999999e3", "-0.999999e3"]
BigDecimal#round all -999.999 i:9	d:-999.999	@roundall	i:9	["-0.999999e3", "-0.999999e3", "-0.999999e3", "-0.999999e3"]
BigDecimal#round all -999.999 i:-1	d:-999.999	@roundall	i:-1	[-1000, "-0.99e3", "-0.1e4", "-0.99e3"]
BigDecimal#round all -999.999 i:-2	d:-999.999	@roundall	i:-2	[-1000, "-0.9e3", "-0.1e4", "-0.9e3"]
BigDecimal#round all -999.999 i:-5	d:-999.999	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -999.999 i:-10	d:-999.999	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -999.999 i:-20	d:-999.999	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -999.999	d:-999.999	fix	"-0.999e3"
BigDecimal#frac -999.999	d:-999.999	frac	"-0.999e0"
BigDecimal#round -999.999	d:-999.999	round	-1000
BigDecimal#round -999.999 2	d:-999.999	round	i:2	"-0.1e4"
BigDecimal#round -999.999 -2	d:-999.999	round	i:-2	-1000
BigDecimal#truncate -999.999	d:-999.999	truncate	-999
BigDecimal#truncate -999.999 2	d:-999.999	truncate	i:2	"-0.99999e3"
BigDecimal#truncate -999.999 -2	d:-999.999	truncate	i:-2	"-0.9e3"
BigDecimal#floor -999.999	d:-999.999	floor	-1000
BigDecimal#floor -999.999 2	d:-999.999	floor	i:2	"-0.1e4"
BigDecimal#floor -999.999 -2	d:-999.999	floor	i:-2	"-0.1e4"
BigDecimal#ceil -999.999	d:-999.999	ceil	-999
BigDecimal#ceil -999.999 2	d:-999.999	ceil	i:2	"-0.99999e3"
BigDecimal#ceil -999.999 -2	d:-999.999	ceil	i:-2	"-0.9e3"
BigDecimal#round all 0.0005 N	d:0.0005	@roundall	N	[0, 0, 0, 1]
BigDecimal#round all 0.0005 i:0	d:0.0005	@roundall	i:0	[0, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 0.0005 i:1	d:0.0005	@roundall	i:1	["0.0", "0.0", "0.0", "0.1e0"]
BigDecimal#round all 0.0005 i:2	d:0.0005	@roundall	i:2	["0.0", "0.0", "0.0", "0.1e-1"]
BigDecimal#round all 0.0005 i:3	d:0.0005	@roundall	i:3	["0.1e-2", "0.0", "0.0", "0.1e-2"]
BigDecimal#round all 0.0005 i:9	d:0.0005	@roundall	i:9	["0.5e-3", "0.5e-3", "0.5e-3", "0.5e-3"]
BigDecimal#round all 0.0005 i:-1	d:0.0005	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 0.0005 i:-2	d:0.0005	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 0.0005 i:-5	d:0.0005	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 0.0005 i:-10	d:0.0005	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 0.0005 i:-20	d:0.0005	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 0.0005	d:0.0005	fix	"0.0"
BigDecimal#frac 0.0005	d:0.0005	frac	"0.5e-3"
BigDecimal#round 0.0005	d:0.0005	round	0
BigDecimal#round 0.0005 2	d:0.0005	round	i:2	"0.0"
BigDecimal#round 0.0005 -2	d:0.0005	round	i:-2	0
BigDecimal#truncate 0.0005	d:0.0005	truncate	0
BigDecimal#truncate 0.0005 2	d:0.0005	truncate	i:2	"0.0"
BigDecimal#truncate 0.0005 -2	d:0.0005	truncate	i:-2	"0.0"
BigDecimal#floor 0.0005	d:0.0005	floor	0
BigDecimal#floor 0.0005 2	d:0.0005	floor	i:2	"0.0"
BigDecimal#floor 0.0005 -2	d:0.0005	floor	i:-2	"0.0"
BigDecimal#ceil 0.0005	d:0.0005	ceil	1
BigDecimal#ceil 0.0005 2	d:0.0005	ceil	i:2	"0.1e-1"
BigDecimal#ceil 0.0005 -2	d:0.0005	ceil	i:-2	"0.1e3"
BigDecimal#round all -0.0005 N	d:-0.0005	@roundall	N	[0, 0, -1, 0]
BigDecimal#round all -0.0005 i:0	d:-0.0005	@roundall	i:0	[0, "-0.0", "-0.1e1", "-0.0"]
BigDecimal#round all -0.0005 i:1	d:-0.0005	@roundall	i:1	["-0.0", "-0.0", "-0.1e0", "-0.0"]
BigDecimal#round all -0.0005 i:2	d:-0.0005	@roundall	i:2	["-0.0", "-0.0", "-0.1e-1", "-0.0"]
BigDecimal#round all -0.0005 i:3	d:-0.0005	@roundall	i:3	["-0.1e-2", "-0.0", "-0.1e-2", "-0.0"]
BigDecimal#round all -0.0005 i:9	d:-0.0005	@roundall	i:9	["-0.5e-3", "-0.5e-3", "-0.5e-3", "-0.5e-3"]
BigDecimal#round all -0.0005 i:-1	d:-0.0005	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -0.0005 i:-2	d:-0.0005	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -0.0005 i:-5	d:-0.0005	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -0.0005 i:-10	d:-0.0005	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -0.0005 i:-20	d:-0.0005	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -0.0005	d:-0.0005	fix	"-0.0"
BigDecimal#frac -0.0005	d:-0.0005	frac	"-0.5e-3"
BigDecimal#round -0.0005	d:-0.0005	round	0
BigDecimal#round -0.0005 2	d:-0.0005	round	i:2	"-0.0"
BigDecimal#round -0.0005 -2	d:-0.0005	round	i:-2	0
BigDecimal#truncate -0.0005	d:-0.0005	truncate	0
BigDecimal#truncate -0.0005 2	d:-0.0005	truncate	i:2	"-0.0"
BigDecimal#truncate -0.0005 -2	d:-0.0005	truncate	i:-2	"-0.0"
BigDecimal#floor -0.0005	d:-0.0005	floor	-1
BigDecimal#floor -0.0005 2	d:-0.0005	floor	i:2	"-0.1e-1"
BigDecimal#floor -0.0005 -2	d:-0.0005	floor	i:-2	"-0.1e3"
BigDecimal#ceil -0.0005	d:-0.0005	ceil	0
BigDecimal#ceil -0.0005 2	d:-0.0005	ceil	i:2	"-0.0"
BigDecimal#ceil -0.0005 -2	d:-0.0005	ceil	i:-2	"-0.0"
BigDecimal#round all 123456789012345678901234567890.123456789 N	d:123456789012345678901234567890.123456789	@roundall	N	[123456789012345678901234567890, 123456789012345678901234567890, 123456789012345678901234567890, 123456789012345678901234567891]
BigDecimal#round all 123456789012345678901234567890.123456789 i:0	d:123456789012345678901234567890.123456789	@roundall	i:0	[123456789012345678901234567890, "0.12345678901234567890123456789e30", "0.12345678901234567890123456789e30", "0.123456789012345678901234567891e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:1	d:123456789012345678901234567890.123456789	@roundall	i:1	["0.1234567890123456789012345678901e30", "0.1234567890123456789012345678901e30", "0.1234567890123456789012345678901e30", "0.1234567890123456789012345678902e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:2	d:123456789012345678901234567890.123456789	@roundall	i:2	["0.12345678901234567890123456789012e30", "0.12345678901234567890123456789012e30", "0.12345678901234567890123456789012e30", "0.12345678901234567890123456789013e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:3	d:123456789012345678901234567890.123456789	@roundall	i:3	["0.123456789012345678901234567890123e30", "0.123456789012345678901234567890123e30", "0.123456789012345678901234567890123e30", "0.123456789012345678901234567890124e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:9	d:123456789012345678901234567890.123456789	@roundall	i:9	["0.123456789012345678901234567890123456789e30", "0.123456789012345678901234567890123456789e30", "0.123456789012345678901234567890123456789e30", "0.123456789012345678901234567890123456789e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:-1	d:123456789012345678901234567890.123456789	@roundall	i:-1	[123456789012345678901234567890, "0.12345678901234567890123456789e30", "0.12345678901234567890123456789e30", "0.1234567890123456789012345679e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:-2	d:123456789012345678901234567890.123456789	@roundall	i:-2	[123456789012345678901234567900, "0.1234567890123456789012345678e30", "0.1234567890123456789012345678e30", "0.1234567890123456789012345679e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:-5	d:123456789012345678901234567890.123456789	@roundall	i:-5	[123456789012345678901234600000, "0.1234567890123456789012345e30", "0.1234567890123456789012345e30", "0.1234567890123456789012346e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:-10	d:123456789012345678901234567890.123456789	@roundall	i:-10	[123456789012345678900000000000, "0.1234567890123456789e30", "0.1234567890123456789e30", "0.12345678901234567891e30"]
BigDecimal#round all 123456789012345678901234567890.123456789 i:-20	d:123456789012345678901234567890.123456789	@roundall	i:-20	[123456789000000000000000000000, "0.123456789e30", "0.123456789e30", "0.1234567891e30"]
BigDecimal#fix 123456789012345678901234567890.123456789	d:123456789012345678901234567890.123456789	fix	"0.12345678901234567890123456789e30"
BigDecimal#frac 123456789012345678901234567890.123456789	d:123456789012345678901234567890.123456789	frac	"0.123456789e0"
BigDecimal#round 123456789012345678901234567890.123456789	d:123456789012345678901234567890.123456789	round	123456789012345678901234567890
BigDecimal#round 123456789012345678901234567890.123456789 2	d:123456789012345678901234567890.123456789	round	i:2	"0.12345678901234567890123456789012e30"
BigDecimal#round 123456789012345678901234567890.123456789 -2	d:123456789012345678901234567890.123456789	round	i:-2	123456789012345678901234567900
BigDecimal#truncate 123456789012345678901234567890.123456789	d:123456789012345678901234567890.123456789	truncate	123456789012345678901234567890
BigDecimal#truncate 123456789012345678901234567890.123456789 2	d:123456789012345678901234567890.123456789	truncate	i:2	"0.12345678901234567890123456789012e30"
BigDecimal#truncate 123456789012345678901234567890.123456789 -2	d:123456789012345678901234567890.123456789	truncate	i:-2	"0.1234567890123456789012345678e30"
BigDecimal#floor 123456789012345678901234567890.123456789	d:123456789012345678901234567890.123456789	floor	123456789012345678901234567890
BigDecimal#floor 123456789012345678901234567890.123456789 2	d:123456789012345678901234567890.123456789	floor	i:2	"0.12345678901234567890123456789012e30"
BigDecimal#floor 123456789012345678901234567890.123456789 -2	d:123456789012345678901234567890.123456789	floor	i:-2	"0.1234567890123456789012345678e30"
BigDecimal#ceil 123456789012345678901234567890.123456789	d:123456789012345678901234567890.123456789	ceil	123456789012345678901234567891
BigDecimal#ceil 123456789012345678901234567890.123456789 2	d:123456789012345678901234567890.123456789	ceil	i:2	"0.12345678901234567890123456789013e30"
BigDecimal#ceil 123456789012345678901234567890.123456789 -2	d:123456789012345678901234567890.123456789	ceil	i:-2	"0.1234567890123456789012345679e30"
BigDecimal#round all 1e-20 N	d:1e-20	@roundall	N	[0, 0, 0, 1]
BigDecimal#round all 1e-20 i:0	d:1e-20	@roundall	i:0	[0, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 1e-20 i:1	d:1e-20	@roundall	i:1	["0.0", "0.0", "0.0", "0.1e0"]
BigDecimal#round all 1e-20 i:2	d:1e-20	@roundall	i:2	["0.0", "0.0", "0.0", "0.1e-1"]
BigDecimal#round all 1e-20 i:3	d:1e-20	@roundall	i:3	["0.0", "0.0", "0.0", "0.1e-2"]
BigDecimal#round all 1e-20 i:9	d:1e-20	@roundall	i:9	["0.0", "0.0", "0.0", "0.1e-8"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#round all 1e-20 i:-1	d:1e-20	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 1e-20 i:-2	d:1e-20	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 1e-20 i:-5	d:1e-20	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 1e-20 i:-10	d:1e-20	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 1e-20 i:-20	d:1e-20	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 1e-20	d:1e-20	fix	"0.0"
BigDecimal#frac 1e-20	d:1e-20	frac	"0.1e-19"
BigDecimal#round 1e-20	d:1e-20	round	0
BigDecimal#round 1e-20 2	d:1e-20	round	i:2	"0.0"
BigDecimal#round 1e-20 -2	d:1e-20	round	i:-2	0
BigDecimal#truncate 1e-20	d:1e-20	truncate	0
BigDecimal#truncate 1e-20 2	d:1e-20	truncate	i:2	"0.0"
BigDecimal#truncate 1e-20 -2	d:1e-20	truncate	i:-2	"0.0"
BigDecimal#floor 1e-20	d:1e-20	floor	0
BigDecimal#floor 1e-20 2	d:1e-20	floor	i:2	"0.0"
BigDecimal#floor 1e-20 -2	d:1e-20	floor	i:-2	"0.0"
BigDecimal#ceil 1e-20	d:1e-20	ceil	1
BigDecimal#ceil 1e-20 2	d:1e-20	ceil	i:2	"0.1e-1"
BigDecimal#ceil 1e-20 -2	d:1e-20	ceil	i:-2	"0.1e3"
BigDecimal#round all -1e-20 N	d:-1e-20	@roundall	N	[0, 0, -1, 0]
BigDecimal#round all -1e-20 i:0	d:-1e-20	@roundall	i:0	[0, "-0.0", "-0.1e1", "-0.0"]
BigDecimal#round all -1e-20 i:1	d:-1e-20	@roundall	i:1	["-0.0", "-0.0", "-0.1e0", "-0.0"]
BigDecimal#round all -1e-20 i:2	d:-1e-20	@roundall	i:2	["-0.0", "-0.0", "-0.1e-1", "-0.0"]
BigDecimal#round all -1e-20 i:3	d:-1e-20	@roundall	i:3	["-0.0", "-0.0", "-0.1e-2", "-0.0"]
BigDecimal#round all -1e-20 i:9	d:-1e-20	@roundall	i:9	["-0.0", "-0.0", "-0.1e-8", "-0.0"]
BigDecimal#round all -1e-20 i:-1	d:-1e-20	@roundall	i:-1	[0, "-0.0", "-0.1e2", "-0.0"]
BigDecimal#round all -1e-20 i:-2	d:-1e-20	@roundall	i:-2	[0, "-0.0", "-0.1e3", "-0.0"]
BigDecimal#round all -1e-20 i:-5	d:-1e-20	@roundall	i:-5	[0, "-0.0", "-0.1e6", "-0.0"]
BigDecimal#round all -1e-20 i:-10	d:-1e-20	@roundall	i:-10	[0, "-0.0", "-0.1e11", "-0.0"]
BigDecimal#round all -1e-20 i:-20	d:-1e-20	@roundall	i:-20	[0, "-0.0", "-0.1e21", "-0.0"]
BigDecimal#fix -1e-20	d:-1e-20	fix	"-0.0"
BigDecimal#frac -1e-20	d:-1e-20	frac	"-0.1e-19"
BigDecimal#round -1e-20	d:-1e-20	round	0
BigDecimal#round -1e-20 2	d:-1e-20	round	i:2	"-0.0"
BigDecimal#round -1e-20 -2	d:-1e-20	round	i:-2	0
BigDecimal#truncate -1e-20	d:-1e-20	truncate	0
BigDecimal#truncate -1e-20 2	d:-1e-20	truncate	i:2	"-0.0"
BigDecimal#truncate -1e-20 -2	d:-1e-20	truncate	i:-2	"-0.0"
BigDecimal#floor -1e-20	d:-1e-20	floor	-1
BigDecimal#floor -1e-20 2	d:-1e-20	floor	i:2	"-0.1e-1"
BigDecimal#floor -1e-20 -2	d:-1e-20	floor	i:-2	"-0.1e3"
BigDecimal#ceil -1e-20	d:-1e-20	ceil	0
BigDecimal#ceil -1e-20 2	d:-1e-20	ceil	i:2	"-0.0"
BigDecimal#ceil -1e-20 -2	d:-1e-20	ceil	i:-2	"-0.0"
BigDecimal#round all 1e20 N	d:1e20	@roundall	N	[100000000000000000000, 100000000000000000000, 100000000000000000000, 100000000000000000000]
BigDecimal#round all 1e20 i:0	d:1e20	@roundall	i:0	[100000000000000000000, "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:1	d:1e20	@roundall	i:1	["0.1e21", "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:2	d:1e20	@roundall	i:2	["0.1e21", "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:3	d:1e20	@roundall	i:3	["0.1e21", "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:9	d:1e20	@roundall	i:9	["0.1e21", "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:-1	d:1e20	@roundall	i:-1	[100000000000000000000, "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:-2	d:1e20	@roundall	i:-2	[100000000000000000000, "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:-5	d:1e20	@roundall	i:-5	[100000000000000000000, "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:-10	d:1e20	@roundall	i:-10	[100000000000000000000, "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#round all 1e20 i:-20	d:1e20	@roundall	i:-20	[100000000000000000000, "0.1e21", "0.1e21", "0.1e21"]
BigDecimal#fix 1e20	d:1e20	fix	"0.1e21"
BigDecimal#frac 1e20	d:1e20	frac	"0.0"
BigDecimal#round 1e20	d:1e20	round	100000000000000000000
BigDecimal#round 1e20 2	d:1e20	round	i:2	"0.1e21"
BigDecimal#round 1e20 -2	d:1e20	round	i:-2	100000000000000000000
BigDecimal#truncate 1e20	d:1e20	truncate	100000000000000000000
BigDecimal#truncate 1e20 2	d:1e20	truncate	i:2	"0.1e21"
BigDecimal#truncate 1e20 -2	d:1e20	truncate	i:-2	"0.1e21"
BigDecimal#floor 1e20	d:1e20	floor	100000000000000000000
BigDecimal#floor 1e20 2	d:1e20	floor	i:2	"0.1e21"
BigDecimal#floor 1e20 -2	d:1e20	floor	i:-2	"0.1e21"
BigDecimal#ceil 1e20	d:1e20	ceil	100000000000000000000
BigDecimal#ceil 1e20 2	d:1e20	ceil	i:2	"0.1e21"
BigDecimal#ceil 1e20 -2	d:1e20	ceil	i:-2	"0.1e21"
BigDecimal#round all 5e-10 N	d:5e-10	@roundall	N	[0, 0, 0, 1]
BigDecimal#round all 5e-10 i:0	d:5e-10	@roundall	i:0	[0, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 5e-10 i:1	d:5e-10	@roundall	i:1	["0.0", "0.0", "0.0", "0.1e0"]
BigDecimal#round all 5e-10 i:2	d:5e-10	@roundall	i:2	["0.0", "0.0", "0.0", "0.1e-1"]
BigDecimal#round all 5e-10 i:3	d:5e-10	@roundall	i:3	["0.0", "0.0", "0.0", "0.1e-2"]
BigDecimal#round all 5e-10 i:9	d:5e-10	@roundall	i:9	["0.1e-8", "0.0", "0.0", "0.1e-8"]
BigDecimal#round all 5e-10 i:-1	d:5e-10	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 5e-10 i:-2	d:5e-10	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 5e-10 i:-5	d:5e-10	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 5e-10 i:-10	d:5e-10	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 5e-10 i:-20	d:5e-10	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 5e-10	d:5e-10	fix	"0.0"
BigDecimal#frac 5e-10	d:5e-10	frac	"0.5e-9"
BigDecimal#round 5e-10	d:5e-10	round	0
BigDecimal#round 5e-10 2	d:5e-10	round	i:2	"0.0"
BigDecimal#round 5e-10 -2	d:5e-10	round	i:-2	0
BigDecimal#truncate 5e-10	d:5e-10	truncate	0
BigDecimal#truncate 5e-10 2	d:5e-10	truncate	i:2	"0.0"
BigDecimal#truncate 5e-10 -2	d:5e-10	truncate	i:-2	"0.0"
BigDecimal#floor 5e-10	d:5e-10	floor	0
BigDecimal#floor 5e-10 2	d:5e-10	floor	i:2	"0.0"
BigDecimal#floor 5e-10 -2	d:5e-10	floor	i:-2	"0.0"
BigDecimal#ceil 5e-10	d:5e-10	ceil	1
BigDecimal#ceil 5e-10 2	d:5e-10	ceil	i:2	"0.1e-1"
BigDecimal#ceil 5e-10 -2	d:5e-10	ceil	i:-2	"0.1e3"
BigDecimal#round all 9.5 N	d:9.5	@roundall	N	[10, 9, 9, 10]
BigDecimal#round all 9.5 i:0	d:9.5	@roundall	i:0	[10, "0.9e1", "0.9e1", "0.1e2"]
BigDecimal#round all 9.5 i:1	d:9.5	@roundall	i:1	["0.95e1", "0.95e1", "0.95e1", "0.95e1"]
BigDecimal#round all 9.5 i:2	d:9.5	@roundall	i:2	["0.95e1", "0.95e1", "0.95e1", "0.95e1"]
BigDecimal#round all 9.5 i:3	d:9.5	@roundall	i:3	["0.95e1", "0.95e1", "0.95e1", "0.95e1"]
BigDecimal#round all 9.5 i:9	d:9.5	@roundall	i:9	["0.95e1", "0.95e1", "0.95e1", "0.95e1"]
BigDecimal#round all 9.5 i:-1	d:9.5	@roundall	i:-1	[10, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 9.5 i:-2	d:9.5	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 9.5 i:-5	d:9.5	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 9.5 i:-10	d:9.5	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 9.5 i:-20	d:9.5	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 9.5	d:9.5	fix	"0.9e1"
BigDecimal#frac 9.5	d:9.5	frac	"0.5e0"
BigDecimal#round 9.5	d:9.5	round	10
BigDecimal#round 9.5 2	d:9.5	round	i:2	"0.95e1"
BigDecimal#round 9.5 -2	d:9.5	round	i:-2	0
BigDecimal#truncate 9.5	d:9.5	truncate	9
BigDecimal#truncate 9.5 2	d:9.5	truncate	i:2	"0.95e1"
BigDecimal#truncate 9.5 -2	d:9.5	truncate	i:-2	"0.0"
BigDecimal#floor 9.5	d:9.5	floor	9
BigDecimal#floor 9.5 2	d:9.5	floor	i:2	"0.95e1"
BigDecimal#floor 9.5 -2	d:9.5	floor	i:-2	"0.0"
BigDecimal#ceil 9.5	d:9.5	ceil	10
BigDecimal#ceil 9.5 2	d:9.5	ceil	i:2	"0.95e1"
BigDecimal#ceil 9.5 -2	d:9.5	ceil	i:-2	"0.1e3"
BigDecimal#round all 99.5 N	d:99.5	@roundall	N	[100, 99, 99, 100]
BigDecimal#round all 99.5 i:0	d:99.5	@roundall	i:0	[100, "0.99e2", "0.99e2", "0.1e3"]
BigDecimal#round all 99.5 i:1	d:99.5	@roundall	i:1	["0.995e2", "0.995e2", "0.995e2", "0.995e2"]
BigDecimal#round all 99.5 i:2	d:99.5	@roundall	i:2	["0.995e2", "0.995e2", "0.995e2", "0.995e2"]
BigDecimal#round all 99.5 i:3	d:99.5	@roundall	i:3	["0.995e2", "0.995e2", "0.995e2", "0.995e2"]
BigDecimal#round all 99.5 i:9	d:99.5	@roundall	i:9	["0.995e2", "0.995e2", "0.995e2", "0.995e2"]
BigDecimal#round all 99.5 i:-1	d:99.5	@roundall	i:-1	[100, "0.9e2", "0.9e2", "0.1e3"]
BigDecimal#round all 99.5 i:-2	d:99.5	@roundall	i:-2	[100, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 99.5 i:-5	d:99.5	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 99.5 i:-10	d:99.5	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 99.5 i:-20	d:99.5	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 99.5	d:99.5	fix	"0.99e2"
BigDecimal#frac 99.5	d:99.5	frac	"0.5e0"
BigDecimal#round 99.5	d:99.5	round	100
BigDecimal#round 99.5 2	d:99.5	round	i:2	"0.995e2"
BigDecimal#round 99.5 -2	d:99.5	round	i:-2	100
BigDecimal#truncate 99.5	d:99.5	truncate	99
BigDecimal#truncate 99.5 2	d:99.5	truncate	i:2	"0.995e2"
BigDecimal#truncate 99.5 -2	d:99.5	truncate	i:-2	"0.0"
BigDecimal#floor 99.5	d:99.5	floor	99
BigDecimal#floor 99.5 2	d:99.5	floor	i:2	"0.995e2"
BigDecimal#floor 99.5 -2	d:99.5	floor	i:-2	"0.0"
BigDecimal#ceil 99.5	d:99.5	ceil	100
BigDecimal#ceil 99.5 2	d:99.5	ceil	i:2	"0.995e2"
BigDecimal#ceil 99.5 -2	d:99.5	ceil	i:-2	"0.1e3"
BigDecimal#round all 0.99999 N	d:0.99999	@roundall	N	[1, 0, 0, 1]
BigDecimal#round all 0.99999 i:0	d:0.99999	@roundall	i:0	[1, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 0.99999 i:1	d:0.99999	@roundall	i:1	["0.1e1", "0.9e0", "0.9e0", "0.1e1"]
BigDecimal#round all 0.99999 i:2	d:0.99999	@roundall	i:2	["0.1e1", "0.99e0", "0.99e0", "0.1e1"]
BigDecimal#round all 0.99999 i:3	d:0.99999	@roundall	i:3	["0.1e1", "0.999e0", "0.999e0", "0.1e1"]
BigDecimal#round all 0.99999 i:9	d:0.99999	@roundall	i:9	["0.99999e0", "0.99999e0", "0.99999e0", "0.99999e0"]
BigDecimal#round all 0.99999 i:-1	d:0.99999	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 0.99999 i:-2	d:0.99999	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 0.99999 i:-5	d:0.99999	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 0.99999 i:-10	d:0.99999	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 0.99999 i:-20	d:0.99999	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 0.99999	d:0.99999	fix	"0.0"
BigDecimal#frac 0.99999	d:0.99999	frac	"0.99999e0"
BigDecimal#round 0.99999	d:0.99999	round	1
BigDecimal#round 0.99999 2	d:0.99999	round	i:2	"0.1e1"
BigDecimal#round 0.99999 -2	d:0.99999	round	i:-2	0
BigDecimal#truncate 0.99999	d:0.99999	truncate	0
BigDecimal#truncate 0.99999 2	d:0.99999	truncate	i:2	"0.99e0"
BigDecimal#truncate 0.99999 -2	d:0.99999	truncate	i:-2	"0.0"
BigDecimal#floor 0.99999	d:0.99999	floor	0
BigDecimal#floor 0.99999 2	d:0.99999	floor	i:2	"0.99e0"
BigDecimal#floor 0.99999 -2	d:0.99999	floor	i:-2	"0.0"
BigDecimal#ceil 0.99999	d:0.99999	ceil	1
BigDecimal#ceil 0.99999 2	d:0.99999	ceil	i:2	"0.1e1"
BigDecimal#ceil 0.99999 -2	d:0.99999	ceil	i:-2	"0.1e3"
BigDecimal#round all 12345678901234567890 N	d:12345678901234567890	@roundall	N	[12345678901234567890, 12345678901234567890, 12345678901234567890, 12345678901234567890]
BigDecimal#round all 12345678901234567890 i:0	d:12345678901234567890	@roundall	i:0	[12345678901234567890, "0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20"]
BigDecimal#round all 12345678901234567890 i:1	d:12345678901234567890	@roundall	i:1	["0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20"]
BigDecimal#round all 12345678901234567890 i:2	d:12345678901234567890	@roundall	i:2	["0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20"]
BigDecimal#round all 12345678901234567890 i:3	d:12345678901234567890	@roundall	i:3	["0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20"]
BigDecimal#round all 12345678901234567890 i:9	d:12345678901234567890	@roundall	i:9	["0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20"]
BigDecimal#round all 12345678901234567890 i:-1	d:12345678901234567890	@roundall	i:-1	[12345678901234567890, "0.1234567890123456789e20", "0.1234567890123456789e20", "0.1234567890123456789e20"]
BigDecimal#round all 12345678901234567890 i:-2	d:12345678901234567890	@roundall	i:-2	[12345678901234567900, "0.123456789012345678e20", "0.123456789012345678e20", "0.123456789012345679e20"]
BigDecimal#round all 12345678901234567890 i:-5	d:12345678901234567890	@roundall	i:-5	[12345678901234600000, "0.123456789012345e20", "0.123456789012345e20", "0.123456789012346e20"]
BigDecimal#round all 12345678901234567890 i:-10	d:12345678901234567890	@roundall	i:-10	[12345678900000000000, "0.123456789e20", "0.123456789e20", "0.1234567891e20"]
BigDecimal#round all 12345678901234567890 i:-20	d:12345678901234567890	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 12345678901234567890	d:12345678901234567890	fix	"0.1234567890123456789e20"
BigDecimal#frac 12345678901234567890	d:12345678901234567890	frac	"0.0"
BigDecimal#round 12345678901234567890	d:12345678901234567890	round	12345678901234567890
BigDecimal#round 12345678901234567890 2	d:12345678901234567890	round	i:2	"0.1234567890123456789e20"
BigDecimal#round 12345678901234567890 -2	d:12345678901234567890	round	i:-2	12345678901234567900
BigDecimal#truncate 12345678901234567890	d:12345678901234567890	truncate	12345678901234567890
BigDecimal#truncate 12345678901234567890 2	d:12345678901234567890	truncate	i:2	"0.1234567890123456789e20"
BigDecimal#truncate 12345678901234567890 -2	d:12345678901234567890	truncate	i:-2	"0.123456789012345678e20"
BigDecimal#floor 12345678901234567890	d:12345678901234567890	floor	12345678901234567890
BigDecimal#floor 12345678901234567890 2	d:12345678901234567890	floor	i:2	"0.1234567890123456789e20"
BigDecimal#floor 12345678901234567890 -2	d:12345678901234567890	floor	i:-2	"0.123456789012345678e20"
BigDecimal#ceil 12345678901234567890	d:12345678901234567890	ceil	12345678901234567890
BigDecimal#ceil 12345678901234567890 2	d:12345678901234567890	ceil	i:2	"0.1234567890123456789e20"
BigDecimal#ceil 12345678901234567890 -2	d:12345678901234567890	ceil	i:-2	"0.123456789012345679e20"
BigDecimal#round all NaN N	d:NaN	@roundall	N	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)", "!FloatDomainError: Computation results in 'NaN' (Not a Number)"]
BigDecimal#round all NaN i:0	d:NaN	@roundall	i:0	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:1	d:NaN	@roundall	i:1	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:2	d:NaN	@roundall	i:2	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:3	d:NaN	@roundall	i:3	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:9	d:NaN	@roundall	i:9	["NaN", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:-1	d:NaN	@roundall	i:-1	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:-2	d:NaN	@roundall	i:-2	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:-5	d:NaN	@roundall	i:-5	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:-10	d:NaN	@roundall	i:-10	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN", "NaN", "NaN"]
BigDecimal#round all NaN i:-20	d:NaN	@roundall	i:-20	["!FloatDomainError: Computation results in 'NaN' (Not a Number)", "NaN", "NaN", "NaN"]
BigDecimal#fix NaN	d:NaN	fix	"NaN"
BigDecimal#frac NaN	d:NaN	frac	"NaN"
BigDecimal#round NaN	d:NaN	round	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#round NaN 2	d:NaN	round	i:2	"NaN"
BigDecimal#round NaN -2	d:NaN	round	i:-2	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#truncate NaN	d:NaN	truncate	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#truncate NaN 2	d:NaN	truncate	i:2	"NaN"
BigDecimal#truncate NaN -2	d:NaN	truncate	i:-2	"NaN"
BigDecimal#floor NaN	d:NaN	floor	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#floor NaN 2	d:NaN	floor	i:2	"NaN"
BigDecimal#floor NaN -2	d:NaN	floor	i:-2	"NaN"
BigDecimal#ceil NaN	d:NaN	ceil	!FloatDomainError: Computation results in 'NaN' (Not a Number)
BigDecimal#ceil NaN 2	d:NaN	ceil	i:2	"NaN"
BigDecimal#ceil NaN -2	d:NaN	ceil	i:-2	"NaN"
BigDecimal#round all Infinity N	d:Infinity	@roundall	N	["!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'", "!FloatDomainError: Computation results in 'Infinity'"]
BigDecimal#round all Infinity i:0	d:Infinity	@roundall	i:0	["!FloatDomainError: Computation results in 'Infinity'", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:1	d:Infinity	@roundall	i:1	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:2	d:Infinity	@roundall	i:2	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:3	d:Infinity	@roundall	i:3	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:9	d:Infinity	@roundall	i:9	["Infinity", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:-1	d:Infinity	@roundall	i:-1	["!FloatDomainError: Computation results in 'Infinity'", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:-2	d:Infinity	@roundall	i:-2	["!FloatDomainError: Computation results in 'Infinity'", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:-5	d:Infinity	@roundall	i:-5	["!FloatDomainError: Computation results in 'Infinity'", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:-10	d:Infinity	@roundall	i:-10	["!FloatDomainError: Computation results in 'Infinity'", "Infinity", "Infinity", "Infinity"]
BigDecimal#round all Infinity i:-20	d:Infinity	@roundall	i:-20	["!FloatDomainError: Computation results in 'Infinity'", "Infinity", "Infinity", "Infinity"]
BigDecimal#fix Infinity	d:Infinity	fix	"Infinity"
BigDecimal#frac Infinity	d:Infinity	frac	"Infinity"
BigDecimal#round Infinity	d:Infinity	round	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#round Infinity 2	d:Infinity	round	i:2	"Infinity"
BigDecimal#round Infinity -2	d:Infinity	round	i:-2	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#truncate Infinity	d:Infinity	truncate	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#truncate Infinity 2	d:Infinity	truncate	i:2	"Infinity"
BigDecimal#truncate Infinity -2	d:Infinity	truncate	i:-2	"Infinity"
BigDecimal#floor Infinity	d:Infinity	floor	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#floor Infinity 2	d:Infinity	floor	i:2	"Infinity"
BigDecimal#floor Infinity -2	d:Infinity	floor	i:-2	"Infinity"
BigDecimal#ceil Infinity	d:Infinity	ceil	!FloatDomainError: Computation results in 'Infinity'
BigDecimal#ceil Infinity 2	d:Infinity	ceil	i:2	"Infinity"
BigDecimal#ceil Infinity -2	d:Infinity	ceil	i:-2	"Infinity"
BigDecimal#round all -Infinity N	d:-Infinity	@roundall	N	["!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'", "!FloatDomainError: Computation results in '-Infinity'"]
BigDecimal#round all -Infinity i:0	d:-Infinity	@roundall	i:0	["!FloatDomainError: Computation results in '-Infinity'", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:1	d:-Infinity	@roundall	i:1	["-Infinity", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:2	d:-Infinity	@roundall	i:2	["-Infinity", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:3	d:-Infinity	@roundall	i:3	["-Infinity", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:9	d:-Infinity	@roundall	i:9	["-Infinity", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:-1	d:-Infinity	@roundall	i:-1	["!FloatDomainError: Computation results in '-Infinity'", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:-2	d:-Infinity	@roundall	i:-2	["!FloatDomainError: Computation results in '-Infinity'", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:-5	d:-Infinity	@roundall	i:-5	["!FloatDomainError: Computation results in '-Infinity'", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:-10	d:-Infinity	@roundall	i:-10	["!FloatDomainError: Computation results in '-Infinity'", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#round all -Infinity i:-20	d:-Infinity	@roundall	i:-20	["!FloatDomainError: Computation results in '-Infinity'", "-Infinity", "-Infinity", "-Infinity"]
BigDecimal#fix -Infinity	d:-Infinity	fix	"-Infinity"
BigDecimal#frac -Infinity	d:-Infinity	frac	"-Infinity"
BigDecimal#round -Infinity	d:-Infinity	round	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#round -Infinity 2	d:-Infinity	round	i:2	"-Infinity"
BigDecimal#round -Infinity -2	d:-Infinity	round	i:-2	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#truncate -Infinity	d:-Infinity	truncate	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#truncate -Infinity 2	d:-Infinity	truncate	i:2	"-Infinity"
BigDecimal#truncate -Infinity -2	d:-Infinity	truncate	i:-2	"-Infinity"
BigDecimal#floor -Infinity	d:-Infinity	floor	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#floor -Infinity 2	d:-Infinity	floor	i:2	"-Infinity"
BigDecimal#floor -Infinity -2	d:-Infinity	floor	i:-2	"-Infinity"
BigDecimal#ceil -Infinity	d:-Infinity	ceil	!FloatDomainError: Computation results in '-Infinity'
BigDecimal#ceil -Infinity 2	d:-Infinity	ceil	i:2	"-Infinity"
BigDecimal#ceil -Infinity -2	d:-Infinity	ceil	i:-2	"-Infinity"
BigDecimal#round all 0.15 N	d:0.15	@roundall	N	[0, 0, 0, 1]
BigDecimal#round all 0.15 i:0	d:0.15	@roundall	i:0	[0, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 0.15 i:1	d:0.15	@roundall	i:1	["0.2e0", "0.1e0", "0.1e0", "0.2e0"]
BigDecimal#round all 0.15 i:2	d:0.15	@roundall	i:2	["0.15e0", "0.15e0", "0.15e0", "0.15e0"]
BigDecimal#round all 0.15 i:3	d:0.15	@roundall	i:3	["0.15e0", "0.15e0", "0.15e0", "0.15e0"]
BigDecimal#round all 0.15 i:9	d:0.15	@roundall	i:9	["0.15e0", "0.15e0", "0.15e0", "0.15e0"]
BigDecimal#round all 0.15 i:-1	d:0.15	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 0.15 i:-2	d:0.15	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 0.15 i:-5	d:0.15	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 0.15 i:-10	d:0.15	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 0.15 i:-20	d:0.15	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 0.15	d:0.15	fix	"0.0"
BigDecimal#frac 0.15	d:0.15	frac	"0.15e0"
BigDecimal#round 0.15	d:0.15	round	0
BigDecimal#round 0.15 2	d:0.15	round	i:2	"0.15e0"
BigDecimal#round 0.15 -2	d:0.15	round	i:-2	0
BigDecimal#truncate 0.15	d:0.15	truncate	0
BigDecimal#truncate 0.15 2	d:0.15	truncate	i:2	"0.15e0"
BigDecimal#truncate 0.15 -2	d:0.15	truncate	i:-2	"0.0"
BigDecimal#floor 0.15	d:0.15	floor	0
BigDecimal#floor 0.15 2	d:0.15	floor	i:2	"0.15e0"
BigDecimal#floor 0.15 -2	d:0.15	floor	i:-2	"0.0"
BigDecimal#ceil 0.15	d:0.15	ceil	1
BigDecimal#ceil 0.15 2	d:0.15	ceil	i:2	"0.15e0"
BigDecimal#ceil 0.15 -2	d:0.15	ceil	i:-2	"0.1e3"
BigDecimal#round all 0.25 N	d:0.25	@roundall	N	[0, 0, 0, 1]
BigDecimal#round all 0.25 i:0	d:0.25	@roundall	i:0	[0, "0.0", "0.0", "0.1e1"]
BigDecimal#round all 0.25 i:1	d:0.25	@roundall	i:1	["0.3e0", "0.2e0", "0.2e0", "0.3e0"]
BigDecimal#round all 0.25 i:2	d:0.25	@roundall	i:2	["0.25e0", "0.25e0", "0.25e0", "0.25e0"]
BigDecimal#round all 0.25 i:3	d:0.25	@roundall	i:3	["0.25e0", "0.25e0", "0.25e0", "0.25e0"]
BigDecimal#round all 0.25 i:9	d:0.25	@roundall	i:9	["0.25e0", "0.25e0", "0.25e0", "0.25e0"]
BigDecimal#round all 0.25 i:-1	d:0.25	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 0.25 i:-2	d:0.25	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 0.25 i:-5	d:0.25	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 0.25 i:-10	d:0.25	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 0.25 i:-20	d:0.25	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 0.25	d:0.25	fix	"0.0"
BigDecimal#frac 0.25	d:0.25	frac	"0.25e0"
BigDecimal#round 0.25	d:0.25	round	0
BigDecimal#round 0.25 2	d:0.25	round	i:2	"0.25e0"
BigDecimal#round 0.25 -2	d:0.25	round	i:-2	0
BigDecimal#truncate 0.25	d:0.25	truncate	0
BigDecimal#truncate 0.25 2	d:0.25	truncate	i:2	"0.25e0"
BigDecimal#truncate 0.25 -2	d:0.25	truncate	i:-2	"0.0"
BigDecimal#floor 0.25	d:0.25	floor	0
BigDecimal#floor 0.25 2	d:0.25	floor	i:2	"0.25e0"
BigDecimal#floor 0.25 -2	d:0.25	floor	i:-2	"0.0"
BigDecimal#ceil 0.25	d:0.25	ceil	1
BigDecimal#ceil 0.25 2	d:0.25	ceil	i:2	"0.25e0"
BigDecimal#ceil 0.25 -2	d:0.25	ceil	i:-2	"0.1e3"
BigDecimal#round all 1.005 N	d:1.005	@roundall	N	[1, 1, 1, 2]
BigDecimal#round all 1.005 i:0	d:1.005	@roundall	i:0	[1, "0.1e1", "0.1e1", "0.2e1"]
BigDecimal#round all 1.005 i:1	d:1.005	@roundall	i:1	["0.1e1", "0.1e1", "0.1e1", "0.11e1"]
BigDecimal#round all 1.005 i:2	d:1.005	@roundall	i:2	["0.101e1", "0.1e1", "0.1e1", "0.101e1"]
BigDecimal#round all 1.005 i:3	d:1.005	@roundall	i:3	["0.1005e1", "0.1005e1", "0.1005e1", "0.1005e1"]
BigDecimal#round all 1.005 i:9	d:1.005	@roundall	i:9	["0.1005e1", "0.1005e1", "0.1005e1", "0.1005e1"]
BigDecimal#round all 1.005 i:-1	d:1.005	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 1.005 i:-2	d:1.005	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 1.005 i:-5	d:1.005	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 1.005 i:-10	d:1.005	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 1.005 i:-20	d:1.005	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 1.005	d:1.005	fix	"0.1e1"
BigDecimal#frac 1.005	d:1.005	frac	"0.5e-2"
BigDecimal#round 1.005	d:1.005	round	1
BigDecimal#round 1.005 2	d:1.005	round	i:2	"0.101e1"
BigDecimal#round 1.005 -2	d:1.005	round	i:-2	0
BigDecimal#truncate 1.005	d:1.005	truncate	1
BigDecimal#truncate 1.005 2	d:1.005	truncate	i:2	"0.1e1"
BigDecimal#truncate 1.005 -2	d:1.005	truncate	i:-2	"0.0"
BigDecimal#floor 1.005	d:1.005	floor	1
BigDecimal#floor 1.005 2	d:1.005	floor	i:2	"0.1e1"
BigDecimal#floor 1.005 -2	d:1.005	floor	i:-2	"0.0"
BigDecimal#ceil 1.005	d:1.005	ceil	2
BigDecimal#ceil 1.005 2	d:1.005	ceil	i:2	"0.101e1"
BigDecimal#ceil 1.005 -2	d:1.005	ceil	i:-2	"0.1e3"
BigDecimal#round all 2.675 N	d:2.675	@roundall	N	[3, 2, 2, 3]
BigDecimal#round all 2.675 i:0	d:2.675	@roundall	i:0	[3, "0.2e1", "0.2e1", "0.3e1"]
BigDecimal#round all 2.675 i:1	d:2.675	@roundall	i:1	["0.27e1", "0.26e1", "0.26e1", "0.27e1"]
BigDecimal#round all 2.675 i:2	d:2.675	@roundall	i:2	["0.268e1", "0.267e1", "0.267e1", "0.268e1"]
BigDecimal#round all 2.675 i:3	d:2.675	@roundall	i:3	["0.2675e1", "0.2675e1", "0.2675e1", "0.2675e1"]
BigDecimal#round all 2.675 i:9	d:2.675	@roundall	i:9	["0.2675e1", "0.2675e1", "0.2675e1", "0.2675e1"]
BigDecimal#round all 2.675 i:-1	d:2.675	@roundall	i:-1	[0, "0.0", "0.0", "0.1e2"]
BigDecimal#round all 2.675 i:-2	d:2.675	@roundall	i:-2	[0, "0.0", "0.0", "0.1e3"]
BigDecimal#round all 2.675 i:-5	d:2.675	@roundall	i:-5	[0, "0.0", "0.0", "0.1e6"]
BigDecimal#round all 2.675 i:-10	d:2.675	@roundall	i:-10	[0, "0.0", "0.0", "0.1e11"]
BigDecimal#round all 2.675 i:-20	d:2.675	@roundall	i:-20	[0, "0.0", "0.0", "0.1e21"]
BigDecimal#fix 2.675	d:2.675	fix	"0.2e1"
BigDecimal#frac 2.675	d:2.675	frac	"0.675e0"
BigDecimal#round 2.675	d:2.675	round	3
BigDecimal#round 2.675 2	d:2.675	round	i:2	"0.268e1"
BigDecimal#round 2.675 -2	d:2.675	round	i:-2	0
BigDecimal#truncate 2.675	d:2.675	truncate	2
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#truncate 2.675 2	d:2.675	truncate	i:2	"0.267e1"
BigDecimal#truncate 2.675 -2	d:2.675	truncate	i:-2	"0.0"
BigDecimal#floor 2.675	d:2.675	floor	2
BigDecimal#floor 2.675 2	d:2.675	floor	i:2	"0.267e1"
BigDecimal#floor 2.675 -2	d:2.675	floor	i:-2	"0.0"
BigDecimal#ceil 2.675	d:2.675	ceil	3
BigDecimal#ceil 2.675 2	d:2.675	ceil	i:2	"0.268e1"
BigDecimal#ceil 2.675 -2	d:2.675	ceil	i:-2	"0.1e3"
BigDecimal#round mode y:up 2.5	d:2.5	@roundmodes	y:up	["0.3e1", "0.25e1", "0.25e1", "0.1e2", "0.1e3", "0.0", "0.25e1"]
BigDecimal#round mode y:down 2.5	d:2.5	@roundmodes	y:down	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:truncate 2.5	d:2.5	@roundmodes	y:truncate	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:half_up 2.5	d:2.5	@roundmodes	y:half_up	["0.3e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:default 2.5	d:2.5	@roundmodes	y:default	["0.3e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:half_down 2.5	d:2.5	@roundmodes	y:half_down	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:half_even 2.5	d:2.5	@roundmodes	y:half_even	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:banker 2.5	d:2.5	@roundmodes	y:banker	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode y:ceiling 2.5	d:2.5	@roundmodes	y:ceiling	["0.3e1", "0.25e1", "0.25e1", "0.1e2", "0.1e3", "0.1e21", "0.25e1"]
BigDecimal#round mode y:ceil 2.5	d:2.5	@roundmodes	y:ceil	["0.3e1", "0.25e1", "0.25e1", "0.1e2", "0.1e3", "0.1e21", "0.25e1"]
BigDecimal#round mode y:floor 2.5	d:2.5	@roundmodes	y:floor	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode i:1 2.5	d:2.5	@roundmodes	i:1	["0.3e1", "0.25e1", "0.25e1", "0.1e2", "0.1e3", "0.0", "0.25e1"]
BigDecimal#round mode i:2 2.5	d:2.5	@roundmodes	i:2	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode i:3 2.5	d:2.5	@roundmodes	i:3	["0.3e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode i:4 2.5	d:2.5	@roundmodes	i:4	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode i:5 2.5	d:2.5	@roundmodes	i:5	["0.3e1", "0.25e1", "0.25e1", "0.1e2", "0.1e3", "0.1e21", "0.25e1"]
BigDecimal#round mode i:6 2.5	d:2.5	@roundmodes	i:6	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round mode i:7 2.5	d:2.5	@roundmodes	i:7	["0.2e1", "0.25e1", "0.25e1", "0.0", "0.0", "0.0", "0.25e1"]
BigDecimal#round half option y:up 2.5	d:2.5	@halfopts	y:up	["0.3e1", "0.3e1", "0.25e1", "0.0"]
BigDecimal#round half option y:even 2.5	d:2.5	@halfopts	y:even	["0.2e1", "0.2e1", "0.25e1", "0.0"]
BigDecimal#round half option y:down 2.5	d:2.5	@halfopts	y:down	["0.2e1", "0.2e1", "0.25e1", "0.0"]
BigDecimal#round half option s:up 2.5	d:2.5	@halfopts	s:up	["0.3e1", "0.3e1", "0.25e1", "0.0"]
BigDecimal#round half option s:even 2.5	d:2.5	@halfopts	s:even	["0.2e1", "0.2e1", "0.25e1", "0.0"]
BigDecimal#round half option s:down 2.5	d:2.5	@halfopts	s:down	["0.2e1", "0.2e1", "0.25e1", "0.0"]
BigDecimal#round half option s:UP 2.5	d:2.5	@halfopts	s:UP	["0.3e1", "0.3e1", "0.25e1", "0.0"]
BigDecimal#round half option s:Even 2.5	d:2.5	@halfopts	s:Even	["0.2e1", "0.2e1", "0.25e1", "0.0"]
BigDecimal#round half option N 2.5	d:2.5	@halfopts	N	["0.3e1", "0.3e1", "0.25e1", "0.0"]
BigDecimal#round mode y:up -2.5	d:-2.5	@roundmodes	y:up	["-0.3e1", "-0.25e1", "-0.25e1", "-0.1e2", "-0.1e3", "-0.0", "-0.25e1"]
BigDecimal#round mode y:down -2.5	d:-2.5	@roundmodes	y:down	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:truncate -2.5	d:-2.5	@roundmodes	y:truncate	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:half_up -2.5	d:-2.5	@roundmodes	y:half_up	["-0.3e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:default -2.5	d:-2.5	@roundmodes	y:default	["-0.3e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:half_down -2.5	d:-2.5	@roundmodes	y:half_down	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:half_even -2.5	d:-2.5	@roundmodes	y:half_even	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:banker -2.5	d:-2.5	@roundmodes	y:banker	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:ceiling -2.5	d:-2.5	@roundmodes	y:ceiling	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:ceil -2.5	d:-2.5	@roundmodes	y:ceil	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode y:floor -2.5	d:-2.5	@roundmodes	y:floor	["-0.3e1", "-0.25e1", "-0.25e1", "-0.1e2", "-0.1e3", "-0.1e21", "-0.25e1"]
BigDecimal#round mode i:1 -2.5	d:-2.5	@roundmodes	i:1	["-0.3e1", "-0.25e1", "-0.25e1", "-0.1e2", "-0.1e3", "-0.0", "-0.25e1"]
BigDecimal#round mode i:2 -2.5	d:-2.5	@roundmodes	i:2	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode i:3 -2.5	d:-2.5	@roundmodes	i:3	["-0.3e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode i:4 -2.5	d:-2.5	@roundmodes	i:4	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode i:5 -2.5	d:-2.5	@roundmodes	i:5	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round mode i:6 -2.5	d:-2.5	@roundmodes	i:6	["-0.3e1", "-0.25e1", "-0.25e1", "-0.1e2", "-0.1e3", "-0.1e21", "-0.25e1"]
BigDecimal#round mode i:7 -2.5	d:-2.5	@roundmodes	i:7	["-0.2e1", "-0.25e1", "-0.25e1", "-0.0", "-0.0", "-0.0", "-0.25e1"]
BigDecimal#round half option y:up -2.5	d:-2.5	@halfopts	y:up	["-0.3e1", "-0.3e1", "-0.25e1", "-0.0"]
BigDecimal#round half option y:even -2.5	d:-2.5	@halfopts	y:even	["-0.2e1", "-0.2e1", "-0.25e1", "-0.0"]
BigDecimal#round half option y:down -2.5	d:-2.5	@halfopts	y:down	["-0.2e1", "-0.2e1", "-0.25e1", "-0.0"]
BigDecimal#round half option s:up -2.5	d:-2.5	@halfopts	s:up	["-0.3e1", "-0.3e1", "-0.25e1", "-0.0"]
BigDecimal#round half option s:even -2.5	d:-2.5	@halfopts	s:even	["-0.2e1", "-0.2e1", "-0.25e1", "-0.0"]
BigDecimal#round half option s:down -2.5	d:-2.5	@halfopts	s:down	["-0.2e1", "-0.2e1", "-0.25e1", "-0.0"]
BigDecimal#round half option s:UP -2.5	d:-2.5	@halfopts	s:UP	["-0.3e1", "-0.3e1", "-0.25e1", "-0.0"]
BigDecimal#round half option s:Even -2.5	d:-2.5	@halfopts	s:Even	["-0.2e1", "-0.2e1", "-0.25e1", "-0.0"]
BigDecimal#round half option N -2.5	d:-2.5	@halfopts	N	["-0.3e1", "-0.3e1", "-0.25e1", "-0.0"]
BigDecimal#round mode y:up 1.5	d:1.5	@roundmodes	y:up	["0.2e1", "0.15e1", "0.15e1", "0.1e2", "0.1e3", "0.0", "0.15e1"]
BigDecimal#round mode y:down 1.5	d:1.5	@roundmodes	y:down	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:truncate 1.5	d:1.5	@roundmodes	y:truncate	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:half_up 1.5	d:1.5	@roundmodes	y:half_up	["0.2e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:default 1.5	d:1.5	@roundmodes	y:default	["0.2e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:half_down 1.5	d:1.5	@roundmodes	y:half_down	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:half_even 1.5	d:1.5	@roundmodes	y:half_even	["0.2e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:banker 1.5	d:1.5	@roundmodes	y:banker	["0.2e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode y:ceiling 1.5	d:1.5	@roundmodes	y:ceiling	["0.2e1", "0.15e1", "0.15e1", "0.1e2", "0.1e3", "0.1e21", "0.15e1"]
BigDecimal#round mode y:ceil 1.5	d:1.5	@roundmodes	y:ceil	["0.2e1", "0.15e1", "0.15e1", "0.1e2", "0.1e3", "0.1e21", "0.15e1"]
BigDecimal#round mode y:floor 1.5	d:1.5	@roundmodes	y:floor	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode i:1 1.5	d:1.5	@roundmodes	i:1	["0.2e1", "0.15e1", "0.15e1", "0.1e2", "0.1e3", "0.0", "0.15e1"]
BigDecimal#round mode i:2 1.5	d:1.5	@roundmodes	i:2	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode i:3 1.5	d:1.5	@roundmodes	i:3	["0.2e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode i:4 1.5	d:1.5	@roundmodes	i:4	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode i:5 1.5	d:1.5	@roundmodes	i:5	["0.2e1", "0.15e1", "0.15e1", "0.1e2", "0.1e3", "0.1e21", "0.15e1"]
BigDecimal#round mode i:6 1.5	d:1.5	@roundmodes	i:6	["0.1e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round mode i:7 1.5	d:1.5	@roundmodes	i:7	["0.2e1", "0.15e1", "0.15e1", "0.0", "0.0", "0.0", "0.15e1"]
BigDecimal#round half option y:up 1.5	d:1.5	@halfopts	y:up	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round half option y:even 1.5	d:1.5	@halfopts	y:even	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round half option y:down 1.5	d:1.5	@halfopts	y:down	["0.1e1", "0.1e1", "0.15e1", "0.0"]
BigDecimal#round half option s:up 1.5	d:1.5	@halfopts	s:up	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round half option s:even 1.5	d:1.5	@halfopts	s:even	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round half option s:down 1.5	d:1.5	@halfopts	s:down	["0.1e1", "0.1e1", "0.15e1", "0.0"]
BigDecimal#round half option s:UP 1.5	d:1.5	@halfopts	s:UP	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round half option s:Even 1.5	d:1.5	@halfopts	s:Even	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round half option N 1.5	d:1.5	@halfopts	N	["0.2e1", "0.2e1", "0.15e1", "0.0"]
BigDecimal#round mode y:up -1.5	d:-1.5	@roundmodes	y:up	["-0.2e1", "-0.15e1", "-0.15e1", "-0.1e2", "-0.1e3", "-0.0", "-0.15e1"]
BigDecimal#round mode y:down -1.5	d:-1.5	@roundmodes	y:down	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:truncate -1.5	d:-1.5	@roundmodes	y:truncate	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:half_up -1.5	d:-1.5	@roundmodes	y:half_up	["-0.2e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:default -1.5	d:-1.5	@roundmodes	y:default	["-0.2e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:half_down -1.5	d:-1.5	@roundmodes	y:half_down	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:half_even -1.5	d:-1.5	@roundmodes	y:half_even	["-0.2e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:banker -1.5	d:-1.5	@roundmodes	y:banker	["-0.2e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:ceiling -1.5	d:-1.5	@roundmodes	y:ceiling	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:ceil -1.5	d:-1.5	@roundmodes	y:ceil	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode y:floor -1.5	d:-1.5	@roundmodes	y:floor	["-0.2e1", "-0.15e1", "-0.15e1", "-0.1e2", "-0.1e3", "-0.1e21", "-0.15e1"]
BigDecimal#round mode i:1 -1.5	d:-1.5	@roundmodes	i:1	["-0.2e1", "-0.15e1", "-0.15e1", "-0.1e2", "-0.1e3", "-0.0", "-0.15e1"]
BigDecimal#round mode i:2 -1.5	d:-1.5	@roundmodes	i:2	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode i:3 -1.5	d:-1.5	@roundmodes	i:3	["-0.2e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode i:4 -1.5	d:-1.5	@roundmodes	i:4	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode i:5 -1.5	d:-1.5	@roundmodes	i:5	["-0.1e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round mode i:6 -1.5	d:-1.5	@roundmodes	i:6	["-0.2e1", "-0.15e1", "-0.15e1", "-0.1e2", "-0.1e3", "-0.1e21", "-0.15e1"]
BigDecimal#round mode i:7 -1.5	d:-1.5	@roundmodes	i:7	["-0.2e1", "-0.15e1", "-0.15e1", "-0.0", "-0.0", "-0.0", "-0.15e1"]
BigDecimal#round half option y:up -1.5	d:-1.5	@halfopts	y:up	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round half option y:even -1.5	d:-1.5	@halfopts	y:even	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round half option y:down -1.5	d:-1.5	@halfopts	y:down	["-0.1e1", "-0.1e1", "-0.15e1", "-0.0"]
BigDecimal#round half option s:up -1.5	d:-1.5	@halfopts	s:up	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round half option s:even -1.5	d:-1.5	@halfopts	s:even	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round half option s:down -1.5	d:-1.5	@halfopts	s:down	["-0.1e1", "-0.1e1", "-0.15e1", "-0.0"]
BigDecimal#round half option s:UP -1.5	d:-1.5	@halfopts	s:UP	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round half option s:Even -1.5	d:-1.5	@halfopts	s:Even	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round half option N -1.5	d:-1.5	@halfopts	N	["-0.2e1", "-0.2e1", "-0.15e1", "-0.0"]
BigDecimal#round mode y:up 0.55	d:0.55	@roundmodes	y:up	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:down 0.55	d:0.55	@roundmodes	y:down	["0.0", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:truncate 0.55	d:0.55	@roundmodes	y:truncate	["0.0", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:half_up 0.55	d:0.55	@roundmodes	y:half_up	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:default 0.55	d:0.55	@roundmodes	y:default	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:half_down 0.55	d:0.55	@roundmodes	y:half_down	["0.1e1", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:half_even 0.55	d:0.55	@roundmodes	y:half_even	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:banker 0.55	d:0.55	@roundmodes	y:banker	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode y:ceiling 0.55	d:0.55	@roundmodes	y:ceiling	["0.1e1", "0.6e0", "0.55e0", "0.1e2", "0.1e3", "0.1e21", "0.55e0"]
BigDecimal#round mode y:ceil 0.55	d:0.55	@roundmodes	y:ceil	["0.1e1", "0.6e0", "0.55e0", "0.1e2", "0.1e3", "0.1e21", "0.55e0"]
BigDecimal#round mode y:floor 0.55	d:0.55	@roundmodes	y:floor	["0.0", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode i:1 0.55	d:0.55	@roundmodes	i:1	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode i:2 0.55	d:0.55	@roundmodes	i:2	["0.0", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode i:3 0.55	d:0.55	@roundmodes	i:3	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode i:4 0.55	d:0.55	@roundmodes	i:4	["0.1e1", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode i:5 0.55	d:0.55	@roundmodes	i:5	["0.1e1", "0.6e0", "0.55e0", "0.1e2", "0.1e3", "0.1e21", "0.55e0"]
BigDecimal#round mode i:6 0.55	d:0.55	@roundmodes	i:6	["0.0", "0.5e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round mode i:7 0.55	d:0.55	@roundmodes	i:7	["0.1e1", "0.6e0", "0.55e0", "0.0", "0.0", "0.0", "0.55e0"]
BigDecimal#round half option y:up 0.55	d:0.55	@halfopts	y:up	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round half option y:even 0.55	d:0.55	@halfopts	y:even	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round half option y:down 0.55	d:0.55	@halfopts	y:down	["0.1e1", "0.1e1", "0.5e0", "0.0"]
BigDecimal#round half option s:up 0.55	d:0.55	@halfopts	s:up	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round half option s:even 0.55	d:0.55	@halfopts	s:even	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round half option s:down 0.55	d:0.55	@halfopts	s:down	["0.1e1", "0.1e1", "0.5e0", "0.0"]
BigDecimal#round half option s:UP 0.55	d:0.55	@halfopts	s:UP	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round half option s:Even 0.55	d:0.55	@halfopts	s:Even	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round half option N 0.55	d:0.55	@halfopts	N	["0.1e1", "0.1e1", "0.6e0", "0.0"]
BigDecimal#round mode y:up -0.55	d:-0.55	@roundmodes	y:up	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:down -0.55	d:-0.55	@roundmodes	y:down	["-0.0", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:truncate -0.55	d:-0.55	@roundmodes	y:truncate	["-0.0", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:half_up -0.55	d:-0.55	@roundmodes	y:half_up	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:default -0.55	d:-0.55	@roundmodes	y:default	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:half_down -0.55	d:-0.55	@roundmodes	y:half_down	["-0.1e1", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:half_even -0.55	d:-0.55	@roundmodes	y:half_even	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:banker -0.55	d:-0.55	@roundmodes	y:banker	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:ceiling -0.55	d:-0.55	@roundmodes	y:ceiling	["-0.0", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:ceil -0.55	d:-0.55	@roundmodes	y:ceil	["-0.0", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode y:floor -0.55	d:-0.55	@roundmodes	y:floor	["-0.1e1", "-0.6e0", "-0.55e0", "-0.1e2", "-0.1e3", "-0.1e21", "-0.55e0"]
BigDecimal#round mode i:1 -0.55	d:-0.55	@roundmodes	i:1	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode i:2 -0.55	d:-0.55	@roundmodes	i:2	["-0.0", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode i:3 -0.55	d:-0.55	@roundmodes	i:3	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode i:4 -0.55	d:-0.55	@roundmodes	i:4	["-0.1e1", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode i:5 -0.55	d:-0.55	@roundmodes	i:5	["-0.0", "-0.5e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round mode i:6 -0.55	d:-0.55	@roundmodes	i:6	["-0.1e1", "-0.6e0", "-0.55e0", "-0.1e2", "-0.1e3", "-0.1e21", "-0.55e0"]
BigDecimal#round mode i:7 -0.55	d:-0.55	@roundmodes	i:7	["-0.1e1", "-0.6e0", "-0.55e0", "-0.0", "-0.0", "-0.0", "-0.55e0"]
BigDecimal#round half option y:up -0.55	d:-0.55	@halfopts	y:up	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round half option y:even -0.55	d:-0.55	@halfopts	y:even	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round half option y:down -0.55	d:-0.55	@halfopts	y:down	["-0.1e1", "-0.1e1", "-0.5e0", "-0.0"]
BigDecimal#round half option s:up -0.55	d:-0.55	@halfopts	s:up	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round half option s:even -0.55	d:-0.55	@halfopts	s:even	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round half option s:down -0.55	d:-0.55	@halfopts	s:down	["-0.1e1", "-0.1e1", "-0.5e0", "-0.0"]
BigDecimal#round half option s:UP -0.55	d:-0.55	@halfopts	s:UP	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round half option s:Even -0.55	d:-0.55	@halfopts	s:Even	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round half option N -0.55	d:-0.55	@halfopts	N	["-0.1e1", "-0.1e1", "-0.6e0", "-0.0"]
BigDecimal#round mode y:up 0.45	d:0.45	@roundmodes	y:up	["0.1e1", "0.5e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:down 0.45	d:0.45	@roundmodes	y:down	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:truncate 0.45	d:0.45	@roundmodes	y:truncate	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:half_up 0.45	d:0.45	@roundmodes	y:half_up	["0.0", "0.5e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:default 0.45	d:0.45	@roundmodes	y:default	["0.0", "0.5e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:half_down 0.45	d:0.45	@roundmodes	y:half_down	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:half_even 0.45	d:0.45	@roundmodes	y:half_even	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:banker 0.45	d:0.45	@roundmodes	y:banker	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode y:ceiling 0.45	d:0.45	@roundmodes	y:ceiling	["0.1e1", "0.5e0", "0.45e0", "0.1e2", "0.1e3", "0.1e21", "0.45e0"]
BigDecimal#round mode y:ceil 0.45	d:0.45	@roundmodes	y:ceil	["0.1e1", "0.5e0", "0.45e0", "0.1e2", "0.1e3", "0.1e21", "0.45e0"]
BigDecimal#round mode y:floor 0.45	d:0.45	@roundmodes	y:floor	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode i:1 0.45	d:0.45	@roundmodes	i:1	["0.1e1", "0.5e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode i:2 0.45	d:0.45	@roundmodes	i:2	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode i:3 0.45	d:0.45	@roundmodes	i:3	["0.0", "0.5e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode i:4 0.45	d:0.45	@roundmodes	i:4	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode i:5 0.45	d:0.45	@roundmodes	i:5	["0.1e1", "0.5e0", "0.45e0", "0.1e2", "0.1e3", "0.1e21", "0.45e0"]
BigDecimal#round mode i:6 0.45	d:0.45	@roundmodes	i:6	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round mode i:7 0.45	d:0.45	@roundmodes	i:7	["0.0", "0.4e0", "0.45e0", "0.0", "0.0", "0.0", "0.45e0"]
BigDecimal#round half option y:up 0.45	d:0.45	@halfopts	y:up	["0.0", "0.0", "0.5e0", "0.0"]
BigDecimal#round half option y:even 0.45	d:0.45	@halfopts	y:even	["0.0", "0.0", "0.4e0", "0.0"]
BigDecimal#round half option y:down 0.45	d:0.45	@halfopts	y:down	["0.0", "0.0", "0.4e0", "0.0"]
BigDecimal#round half option s:up 0.45	d:0.45	@halfopts	s:up	["0.0", "0.0", "0.5e0", "0.0"]
BigDecimal#round half option s:even 0.45	d:0.45	@halfopts	s:even	["0.0", "0.0", "0.4e0", "0.0"]
BigDecimal#round half option s:down 0.45	d:0.45	@halfopts	s:down	["0.0", "0.0", "0.4e0", "0.0"]
BigDecimal#round half option s:UP 0.45	d:0.45	@halfopts	s:UP	["0.0", "0.0", "0.5e0", "0.0"]
BigDecimal#round half option s:Even 0.45	d:0.45	@halfopts	s:Even	["0.0", "0.0", "0.4e0", "0.0"]
BigDecimal#round half option N 0.45	d:0.45	@halfopts	N	["0.0", "0.0", "0.5e0", "0.0"]
BigDecimal#round mode y:up 1.2345	d:1.2345	@roundmodes	y:up	["0.2e1", "0.13e1", "0.124e1", "0.1e2", "0.1e3", "0.0", "0.12345e1"]
BigDecimal#round mode y:down 1.2345	d:1.2345	@roundmodes	y:down	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:truncate 1.2345	d:1.2345	@roundmodes	y:truncate	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:half_up 1.2345	d:1.2345	@roundmodes	y:half_up	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:default 1.2345	d:1.2345	@roundmodes	y:default	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:half_down 1.2345	d:1.2345	@roundmodes	y:half_down	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:half_even 1.2345	d:1.2345	@roundmodes	y:half_even	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:banker 1.2345	d:1.2345	@roundmodes	y:banker	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode y:ceiling 1.2345	d:1.2345	@roundmodes	y:ceiling	["0.2e1", "0.13e1", "0.124e1", "0.1e2", "0.1e3", "0.1e21", "0.12345e1"]
BigDecimal#round mode y:ceil 1.2345	d:1.2345	@roundmodes	y:ceil	["0.2e1", "0.13e1", "0.124e1", "0.1e2", "0.1e3", "0.1e21", "0.12345e1"]
BigDecimal#round mode y:floor 1.2345	d:1.2345	@roundmodes	y:floor	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode i:1 1.2345	d:1.2345	@roundmodes	i:1	["0.2e1", "0.13e1", "0.124e1", "0.1e2", "0.1e3", "0.0", "0.12345e1"]
BigDecimal#round mode i:2 1.2345	d:1.2345	@roundmodes	i:2	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode i:3 1.2345	d:1.2345	@roundmodes	i:3	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode i:4 1.2345	d:1.2345	@roundmodes	i:4	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode i:5 1.2345	d:1.2345	@roundmodes	i:5	["0.2e1", "0.13e1", "0.124e1", "0.1e2", "0.1e3", "0.1e21", "0.12345e1"]
BigDecimal#round mode i:6 1.2345	d:1.2345	@roundmodes	i:6	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round mode i:7 1.2345	d:1.2345	@roundmodes	i:7	["0.1e1", "0.12e1", "0.123e1", "0.0", "0.0", "0.0", "0.12345e1"]
BigDecimal#round half option y:up 1.2345	d:1.2345	@halfopts	y:up	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option y:even 1.2345	d:1.2345	@halfopts	y:even	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option y:down 1.2345	d:1.2345	@halfopts	y:down	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option s:up 1.2345	d:1.2345	@halfopts	s:up	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option s:even 1.2345	d:1.2345	@halfopts	s:even	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option s:down 1.2345	d:1.2345	@halfopts	s:down	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option s:UP 1.2345	d:1.2345	@halfopts	s:UP	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option s:Even 1.2345	d:1.2345	@halfopts	s:Even	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round half option N 1.2345	d:1.2345	@halfopts	N	["0.1e1", "0.1e1", "0.12e1", "0.0"]
BigDecimal#round mode y:up -1.2345	d:-1.2345	@roundmodes	y:up	["-0.2e1", "-0.13e1", "-0.124e1", "-0.1e2", "-0.1e3", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:down -1.2345	d:-1.2345	@roundmodes	y:down	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:truncate -1.2345	d:-1.2345	@roundmodes	y:truncate	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:half_up -1.2345	d:-1.2345	@roundmodes	y:half_up	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:default -1.2345	d:-1.2345	@roundmodes	y:default	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:half_down -1.2345	d:-1.2345	@roundmodes	y:half_down	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:half_even -1.2345	d:-1.2345	@roundmodes	y:half_even	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:banker -1.2345	d:-1.2345	@roundmodes	y:banker	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:ceiling -1.2345	d:-1.2345	@roundmodes	y:ceiling	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:ceil -1.2345	d:-1.2345	@roundmodes	y:ceil	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode y:floor -1.2345	d:-1.2345	@roundmodes	y:floor	["-0.2e1", "-0.13e1", "-0.124e1", "-0.1e2", "-0.1e3", "-0.1e21", "-0.12345e1"]
BigDecimal#round mode i:1 -1.2345	d:-1.2345	@roundmodes	i:1	["-0.2e1", "-0.13e1", "-0.124e1", "-0.1e2", "-0.1e3", "-0.0", "-0.12345e1"]
BigDecimal#round mode i:2 -1.2345	d:-1.2345	@roundmodes	i:2	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode i:3 -1.2345	d:-1.2345	@roundmodes	i:3	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode i:4 -1.2345	d:-1.2345	@roundmodes	i:4	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode i:5 -1.2345	d:-1.2345	@roundmodes	i:5	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round mode i:6 -1.2345	d:-1.2345	@roundmodes	i:6	["-0.2e1", "-0.13e1", "-0.124e1", "-0.1e2", "-0.1e3", "-0.1e21", "-0.12345e1"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#round mode i:7 -1.2345	d:-1.2345	@roundmodes	i:7	["-0.1e1", "-0.12e1", "-0.123e1", "-0.0", "-0.0", "-0.0", "-0.12345e1"]
BigDecimal#round half option y:up -1.2345	d:-1.2345	@halfopts	y:up	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option y:even -1.2345	d:-1.2345	@halfopts	y:even	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option y:down -1.2345	d:-1.2345	@halfopts	y:down	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option s:up -1.2345	d:-1.2345	@halfopts	s:up	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option s:even -1.2345	d:-1.2345	@halfopts	s:even	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option s:down -1.2345	d:-1.2345	@halfopts	s:down	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option s:UP -1.2345	d:-1.2345	@halfopts	s:UP	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option s:Even -1.2345	d:-1.2345	@halfopts	s:Even	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round half option N -1.2345	d:-1.2345	@halfopts	N	["-0.1e1", "-0.1e1", "-0.12e1", "-0.0"]
BigDecimal#round mode y:up 1234.5678	d:1234.5678	@roundmodes	y:up	["0.1235e4", "0.12346e4", "0.123457e4", "0.124e4", "0.13e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:down 1234.5678	d:1234.5678	@roundmodes	y:down	["0.1234e4", "0.12345e4", "0.123456e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:truncate 1234.5678	d:1234.5678	@roundmodes	y:truncate	["0.1234e4", "0.12345e4", "0.123456e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:half_up 1234.5678	d:1234.5678	@roundmodes	y:half_up	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:default 1234.5678	d:1234.5678	@roundmodes	y:default	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:half_down 1234.5678	d:1234.5678	@roundmodes	y:half_down	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:half_even 1234.5678	d:1234.5678	@roundmodes	y:half_even	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:banker 1234.5678	d:1234.5678	@roundmodes	y:banker	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode y:ceiling 1234.5678	d:1234.5678	@roundmodes	y:ceiling	["0.1235e4", "0.12346e4", "0.123457e4", "0.124e4", "0.13e4", "0.1e21", "0.12345678e4"]
BigDecimal#round mode y:ceil 1234.5678	d:1234.5678	@roundmodes	y:ceil	["0.1235e4", "0.12346e4", "0.123457e4", "0.124e4", "0.13e4", "0.1e21", "0.12345678e4"]
BigDecimal#round mode y:floor 1234.5678	d:1234.5678	@roundmodes	y:floor	["0.1234e4", "0.12345e4", "0.123456e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode i:1 1234.5678	d:1234.5678	@roundmodes	i:1	["0.1235e4", "0.12346e4", "0.123457e4", "0.124e4", "0.13e4", "0.0", "0.12345678e4"]
BigDecimal#round mode i:2 1234.5678	d:1234.5678	@roundmodes	i:2	["0.1234e4", "0.12345e4", "0.123456e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode i:3 1234.5678	d:1234.5678	@roundmodes	i:3	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode i:4 1234.5678	d:1234.5678	@roundmodes	i:4	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode i:5 1234.5678	d:1234.5678	@roundmodes	i:5	["0.1235e4", "0.12346e4", "0.123457e4", "0.124e4", "0.13e4", "0.1e21", "0.12345678e4"]
BigDecimal#round mode i:6 1234.5678	d:1234.5678	@roundmodes	i:6	["0.1234e4", "0.12345e4", "0.123456e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round mode i:7 1234.5678	d:1234.5678	@roundmodes	i:7	["0.1235e4", "0.12346e4", "0.123457e4", "0.123e4", "0.12e4", "0.0", "0.12345678e4"]
BigDecimal#round half option y:up 1234.5678	d:1234.5678	@halfopts	y:up	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option y:even 1234.5678	d:1234.5678	@halfopts	y:even	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option y:down 1234.5678	d:1234.5678	@halfopts	y:down	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option s:up 1234.5678	d:1234.5678	@halfopts	s:up	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option s:even 1234.5678	d:1234.5678	@halfopts	s:even	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option s:down 1234.5678	d:1234.5678	@halfopts	s:down	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option s:UP 1234.5678	d:1234.5678	@halfopts	s:UP	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option s:Even 1234.5678	d:1234.5678	@halfopts	s:Even	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round half option N 1234.5678	d:1234.5678	@halfopts	N	["0.1235e4", "0.1235e4", "0.12346e4", "0.123e4"]
BigDecimal#round mode y:up 0	d:0	@roundmodes	y:up	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:down 0	d:0	@roundmodes	y:down	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:truncate 0	d:0	@roundmodes	y:truncate	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:half_up 0	d:0	@roundmodes	y:half_up	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:default 0	d:0	@roundmodes	y:default	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:half_down 0	d:0	@roundmodes	y:half_down	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:half_even 0	d:0	@roundmodes	y:half_even	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:banker 0	d:0	@roundmodes	y:banker	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:ceiling 0	d:0	@roundmodes	y:ceiling	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:ceil 0	d:0	@roundmodes	y:ceil	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:floor 0	d:0	@roundmodes	y:floor	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:1 0	d:0	@roundmodes	i:1	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:2 0	d:0	@roundmodes	i:2	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:3 0	d:0	@roundmodes	i:3	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:4 0	d:0	@roundmodes	i:4	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:5 0	d:0	@roundmodes	i:5	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:6 0	d:0	@roundmodes	i:6	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode i:7 0	d:0	@roundmodes	i:7	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option y:up 0	d:0	@halfopts	y:up	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option y:even 0	d:0	@halfopts	y:even	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option y:down 0	d:0	@halfopts	y:down	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:up 0	d:0	@halfopts	s:up	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:even 0	d:0	@halfopts	s:even	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:down 0	d:0	@halfopts	s:down	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:UP 0	d:0	@halfopts	s:UP	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:Even 0	d:0	@halfopts	s:Even	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option N 0	d:0	@halfopts	N	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:up -0	d:-0	@roundmodes	y:up	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:down -0	d:-0	@roundmodes	y:down	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:truncate -0	d:-0	@roundmodes	y:truncate	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:half_up -0	d:-0	@roundmodes	y:half_up	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:default -0	d:-0	@roundmodes	y:default	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:half_down -0	d:-0	@roundmodes	y:half_down	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:half_even -0	d:-0	@roundmodes	y:half_even	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:banker -0	d:-0	@roundmodes	y:banker	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:ceiling -0	d:-0	@roundmodes	y:ceiling	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:ceil -0	d:-0	@roundmodes	y:ceil	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:floor -0	d:-0	@roundmodes	y:floor	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:1 -0	d:-0	@roundmodes	i:1	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:2 -0	d:-0	@roundmodes	i:2	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:3 -0	d:-0	@roundmodes	i:3	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:4 -0	d:-0	@roundmodes	i:4	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:5 -0	d:-0	@roundmodes	i:5	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:6 -0	d:-0	@roundmodes	i:6	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode i:7 -0	d:-0	@roundmodes	i:7	["-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option y:up -0	d:-0	@halfopts	y:up	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option y:even -0	d:-0	@halfopts	y:even	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option y:down -0	d:-0	@halfopts	y:down	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option s:up -0	d:-0	@halfopts	s:up	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option s:even -0	d:-0	@halfopts	s:even	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option s:down -0	d:-0	@halfopts	s:down	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option s:UP -0	d:-0	@halfopts	s:UP	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option s:Even -0	d:-0	@halfopts	s:Even	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round half option N -0	d:-0	@halfopts	N	["-0.0", "-0.0", "-0.0", "-0.0"]
BigDecimal#round mode y:up 5	d:5	@roundmodes	y:up	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.1e3", "0.0", "0.5e1"]
BigDecimal#round mode y:down 5	d:5	@roundmodes	y:down	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:truncate 5	d:5	@roundmodes	y:truncate	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:half_up 5	d:5	@roundmodes	y:half_up	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:default 5	d:5	@roundmodes	y:default	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:half_down 5	d:5	@roundmodes	y:half_down	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:half_even 5	d:5	@roundmodes	y:half_even	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:banker 5	d:5	@roundmodes	y:banker	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode y:ceiling 5	d:5	@roundmodes	y:ceiling	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.1e3", "0.1e21", "0.5e1"]
BigDecimal#round mode y:ceil 5	d:5	@roundmodes	y:ceil	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.1e3", "0.1e21", "0.5e1"]
BigDecimal#round mode y:floor 5	d:5	@roundmodes	y:floor	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode i:1 5	d:5	@roundmodes	i:1	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.1e3", "0.0", "0.5e1"]
BigDecimal#round mode i:2 5	d:5	@roundmodes	i:2	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode i:3 5	d:5	@roundmodes	i:3	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode i:4 5	d:5	@roundmodes	i:4	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode i:5 5	d:5	@roundmodes	i:5	["0.5e1", "0.5e1", "0.5e1", "0.1e2", "0.1e3", "0.1e21", "0.5e1"]
BigDecimal#round mode i:6 5	d:5	@roundmodes	i:6	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round mode i:7 5	d:5	@roundmodes	i:7	["0.5e1", "0.5e1", "0.5e1", "0.0", "0.0", "0.0", "0.5e1"]
BigDecimal#round half option y:up 5	d:5	@halfopts	y:up	["0.5e1", "0.5e1", "0.5e1", "0.1e2"]
BigDecimal#round half option y:even 5	d:5	@halfopts	y:even	["0.5e1", "0.5e1", "0.5e1", "0.0"]
BigDecimal#round half option y:down 5	d:5	@halfopts	y:down	["0.5e1", "0.5e1", "0.5e1", "0.0"]
BigDecimal#round half option s:up 5	d:5	@halfopts	s:up	["0.5e1", "0.5e1", "0.5e1", "0.1e2"]
BigDecimal#round half option s:even 5	d:5	@halfopts	s:even	["0.5e1", "0.5e1", "0.5e1", "0.0"]
BigDecimal#round half option s:down 5	d:5	@halfopts	s:down	["0.5e1", "0.5e1", "0.5e1", "0.0"]
BigDecimal#round half option s:UP 5	d:5	@halfopts	s:UP	["0.5e1", "0.5e1", "0.5e1", "0.1e2"]
BigDecimal#round half option s:Even 5	d:5	@halfopts	s:Even	["0.5e1", "0.5e1", "0.5e1", "0.0"]
BigDecimal#round half option N 5	d:5	@halfopts	N	["0.5e1", "0.5e1", "0.5e1", "0.1e2"]
BigDecimal#round mode y:up 15	d:15	@roundmodes	y:up	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.1e3", "0.0", "0.15e2"]
BigDecimal#round mode y:down 15	d:15	@roundmodes	y:down	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:truncate 15	d:15	@roundmodes	y:truncate	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:half_up 15	d:15	@roundmodes	y:half_up	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:default 15	d:15	@roundmodes	y:default	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:half_down 15	d:15	@roundmodes	y:half_down	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:half_even 15	d:15	@roundmodes	y:half_even	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:banker 15	d:15	@roundmodes	y:banker	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode y:ceiling 15	d:15	@roundmodes	y:ceiling	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.1e3", "0.1e21", "0.15e2"]
BigDecimal#round mode y:ceil 15	d:15	@roundmodes	y:ceil	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.1e3", "0.1e21", "0.15e2"]
BigDecimal#round mode y:floor 15	d:15	@roundmodes	y:floor	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode i:1 15	d:15	@roundmodes	i:1	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.1e3", "0.0", "0.15e2"]
BigDecimal#round mode i:2 15	d:15	@roundmodes	i:2	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode i:3 15	d:15	@roundmodes	i:3	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode i:4 15	d:15	@roundmodes	i:4	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode i:5 15	d:15	@roundmodes	i:5	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.1e3", "0.1e21", "0.15e2"]
BigDecimal#round mode i:6 15	d:15	@roundmodes	i:6	["0.15e2", "0.15e2", "0.15e2", "0.1e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round mode i:7 15	d:15	@roundmodes	i:7	["0.15e2", "0.15e2", "0.15e2", "0.2e2", "0.0", "0.0", "0.15e2"]
BigDecimal#round half option y:up 15	d:15	@halfopts	y:up	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round half option y:even 15	d:15	@halfopts	y:even	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round half option y:down 15	d:15	@halfopts	y:down	["0.15e2", "0.15e2", "0.15e2", "0.1e2"]
BigDecimal#round half option s:up 15	d:15	@halfopts	s:up	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round half option s:even 15	d:15	@halfopts	s:even	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round half option s:down 15	d:15	@halfopts	s:down	["0.15e2", "0.15e2", "0.15e2", "0.1e2"]
BigDecimal#round half option s:UP 15	d:15	@halfopts	s:UP	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round half option s:Even 15	d:15	@halfopts	s:Even	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round half option N 15	d:15	@halfopts	N	["0.15e2", "0.15e2", "0.15e2", "0.2e2"]
BigDecimal#round mode y:up 25	d:25	@roundmodes	y:up	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.1e3", "0.0", "0.25e2"]
BigDecimal#round mode y:down 25	d:25	@roundmodes	y:down	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:truncate 25	d:25	@roundmodes	y:truncate	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:half_up 25	d:25	@roundmodes	y:half_up	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:default 25	d:25	@roundmodes	y:default	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:half_down 25	d:25	@roundmodes	y:half_down	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:half_even 25	d:25	@roundmodes	y:half_even	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:banker 25	d:25	@roundmodes	y:banker	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode y:ceiling 25	d:25	@roundmodes	y:ceiling	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.1e3", "0.1e21", "0.25e2"]
BigDecimal#round mode y:ceil 25	d:25	@roundmodes	y:ceil	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.1e3", "0.1e21", "0.25e2"]
BigDecimal#round mode y:floor 25	d:25	@roundmodes	y:floor	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode i:1 25	d:25	@roundmodes	i:1	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.1e3", "0.0", "0.25e2"]
BigDecimal#round mode i:2 25	d:25	@roundmodes	i:2	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode i:3 25	d:25	@roundmodes	i:3	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode i:4 25	d:25	@roundmodes	i:4	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode i:5 25	d:25	@roundmodes	i:5	["0.25e2", "0.25e2", "0.25e2", "0.3e2", "0.1e3", "0.1e21", "0.25e2"]
BigDecimal#round mode i:6 25	d:25	@roundmodes	i:6	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round mode i:7 25	d:25	@roundmodes	i:7	["0.25e2", "0.25e2", "0.25e2", "0.2e2", "0.0", "0.0", "0.25e2"]
BigDecimal#round half option y:up 25	d:25	@halfopts	y:up	["0.25e2", "0.25e2", "0.25e2", "0.3e2"]
BigDecimal#round half option y:even 25	d:25	@halfopts	y:even	["0.25e2", "0.25e2", "0.25e2", "0.2e2"]
BigDecimal#round half option y:down 25	d:25	@halfopts	y:down	["0.25e2", "0.25e2", "0.25e2", "0.2e2"]
BigDecimal#round half option s:up 25	d:25	@halfopts	s:up	["0.25e2", "0.25e2", "0.25e2", "0.3e2"]
BigDecimal#round half option s:even 25	d:25	@halfopts	s:even	["0.25e2", "0.25e2", "0.25e2", "0.2e2"]
BigDecimal#round half option s:down 25	d:25	@halfopts	s:down	["0.25e2", "0.25e2", "0.25e2", "0.2e2"]
BigDecimal#round half option s:UP 25	d:25	@halfopts	s:UP	["0.25e2", "0.25e2", "0.25e2", "0.3e2"]
BigDecimal#round half option s:Even 25	d:25	@halfopts	s:Even	["0.25e2", "0.25e2", "0.25e2", "0.2e2"]
BigDecimal#round half option N 25	d:25	@halfopts	N	["0.25e2", "0.25e2", "0.25e2", "0.3e2"]
BigDecimal#round mode y:up -15	d:-15	@roundmodes	y:up	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.1e3", "-0.0", "-0.15e2"]
BigDecimal#round mode y:down -15	d:-15	@roundmodes	y:down	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:truncate -15	d:-15	@roundmodes	y:truncate	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:half_up -15	d:-15	@roundmodes	y:half_up	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:default -15	d:-15	@roundmodes	y:default	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:half_down -15	d:-15	@roundmodes	y:half_down	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:half_even -15	d:-15	@roundmodes	y:half_even	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:banker -15	d:-15	@roundmodes	y:banker	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:ceiling -15	d:-15	@roundmodes	y:ceiling	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:ceil -15	d:-15	@roundmodes	y:ceil	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode y:floor -15	d:-15	@roundmodes	y:floor	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.1e3", "-0.1e21", "-0.15e2"]
BigDecimal#round mode i:1 -15	d:-15	@roundmodes	i:1	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.1e3", "-0.0", "-0.15e2"]
BigDecimal#round mode i:2 -15	d:-15	@roundmodes	i:2	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode i:3 -15	d:-15	@roundmodes	i:3	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode i:4 -15	d:-15	@roundmodes	i:4	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode i:5 -15	d:-15	@roundmodes	i:5	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round mode i:6 -15	d:-15	@roundmodes	i:6	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.1e3", "-0.1e21", "-0.15e2"]
BigDecimal#round mode i:7 -15	d:-15	@roundmodes	i:7	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2", "-0.0", "-0.0", "-0.15e2"]
BigDecimal#round half option y:up -15	d:-15	@halfopts	y:up	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round half option y:even -15	d:-15	@halfopts	y:even	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round half option y:down -15	d:-15	@halfopts	y:down	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2"]
BigDecimal#round half option s:up -15	d:-15	@halfopts	s:up	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round half option s:even -15	d:-15	@halfopts	s:even	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round half option s:down -15	d:-15	@halfopts	s:down	["-0.15e2", "-0.15e2", "-0.15e2", "-0.1e2"]
BigDecimal#round half option s:UP -15	d:-15	@halfopts	s:UP	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round half option s:Even -15	d:-15	@halfopts	s:Even	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round half option N -15	d:-15	@halfopts	N	["-0.15e2", "-0.15e2", "-0.15e2", "-0.2e2"]
BigDecimal#round mode y:up -25	d:-25	@roundmodes	y:up	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.1e3", "-0.0", "-0.25e2"]
BigDecimal#round mode y:down -25	d:-25	@roundmodes	y:down	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:truncate -25	d:-25	@roundmodes	y:truncate	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:half_up -25	d:-25	@roundmodes	y:half_up	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:default -25	d:-25	@roundmodes	y:default	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:half_down -25	d:-25	@roundmodes	y:half_down	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:half_even -25	d:-25	@roundmodes	y:half_even	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:banker -25	d:-25	@roundmodes	y:banker	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:ceiling -25	d:-25	@roundmodes	y:ceiling	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:ceil -25	d:-25	@roundmodes	y:ceil	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode y:floor -25	d:-25	@roundmodes	y:floor	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.1e3", "-0.1e21", "-0.25e2"]
BigDecimal#round mode i:1 -25	d:-25	@roundmodes	i:1	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.1e3", "-0.0", "-0.25e2"]
BigDecimal#round mode i:2 -25	d:-25	@roundmodes	i:2	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode i:3 -25	d:-25	@roundmodes	i:3	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode i:4 -25	d:-25	@roundmodes	i:4	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode i:5 -25	d:-25	@roundmodes	i:5	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round mode i:6 -25	d:-25	@roundmodes	i:6	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2", "-0.1e3", "-0.1e21", "-0.25e2"]
BigDecimal#round mode i:7 -25	d:-25	@roundmodes	i:7	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2", "-0.0", "-0.0", "-0.25e2"]
BigDecimal#round half option y:up -25	d:-25	@halfopts	y:up	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2"]
BigDecimal#round half option y:even -25	d:-25	@halfopts	y:even	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2"]
BigDecimal#round half option y:down -25	d:-25	@halfopts	y:down	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2"]
BigDecimal#round half option s:up -25	d:-25	@halfopts	s:up	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2"]
BigDecimal#round half option s:even -25	d:-25	@halfopts	s:even	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2"]
BigDecimal#round half option s:down -25	d:-25	@halfopts	s:down	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2"]
BigDecimal#round half option s:UP -25	d:-25	@halfopts	s:UP	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2"]
BigDecimal#round half option s:Even -25	d:-25	@halfopts	s:Even	["-0.25e2", "-0.25e2", "-0.25e2", "-0.2e2"]
BigDecimal#round half option N -25	d:-25	@halfopts	N	["-0.25e2", "-0.25e2", "-0.25e2", "-0.3e2"]
BigDecimal#round mode y:up 0.00005	d:0.00005	@roundmodes	y:up	["0.1e1", "0.1e0", "0.1e-1", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:down 0.00005	d:0.00005	@roundmodes	y:down	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:truncate 0.00005	d:0.00005	@roundmodes	y:truncate	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:half_up 0.00005	d:0.00005	@roundmodes	y:half_up	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:default 0.00005	d:0.00005	@roundmodes	y:default	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:half_down 0.00005	d:0.00005	@roundmodes	y:half_down	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:half_even 0.00005	d:0.00005	@roundmodes	y:half_even	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:banker 0.00005	d:0.00005	@roundmodes	y:banker	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode y:ceiling 0.00005	d:0.00005	@roundmodes	y:ceiling	["0.1e1", "0.1e0", "0.1e-1", "0.1e2", "0.1e3", "0.1e21", "0.5e-4"]
BigDecimal#round mode y:ceil 0.00005	d:0.00005	@roundmodes	y:ceil	["0.1e1", "0.1e0", "0.1e-1", "0.1e2", "0.1e3", "0.1e21", "0.5e-4"]
BigDecimal#round mode y:floor 0.00005	d:0.00005	@roundmodes	y:floor	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode i:1 0.00005	d:0.00005	@roundmodes	i:1	["0.1e1", "0.1e0", "0.1e-1", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode i:2 0.00005	d:0.00005	@roundmodes	i:2	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode i:3 0.00005	d:0.00005	@roundmodes	i:3	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode i:4 0.00005	d:0.00005	@roundmodes	i:4	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#round mode i:5 0.00005	d:0.00005	@roundmodes	i:5	["0.1e1", "0.1e0", "0.1e-1", "0.1e2", "0.1e3", "0.1e21", "0.5e-4"]
BigDecimal#round mode i:6 0.00005	d:0.00005	@roundmodes	i:6	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round mode i:7 0.00005	d:0.00005	@roundmodes	i:7	["0.0", "0.0", "0.0", "0.0", "0.0", "0.0", "0.5e-4"]
BigDecimal#round half option y:up 0.00005	d:0.00005	@halfopts	y:up	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option y:even 0.00005	d:0.00005	@halfopts	y:even	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option y:down 0.00005	d:0.00005	@halfopts	y:down	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:up 0.00005	d:0.00005	@halfopts	s:up	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:even 0.00005	d:0.00005	@halfopts	s:even	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:down 0.00005	d:0.00005	@halfopts	s:down	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:UP 0.00005	d:0.00005	@halfopts	s:UP	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option s:Even 0.00005	d:0.00005	@halfopts	s:Even	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round half option N 0.00005	d:0.00005	@halfopts	N	["0.0", "0.0", "0.0", "0.0"]
BigDecimal#round mode y:up 99.99	d:99.99	@roundmodes	y:up	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode y:down 99.99	d:99.99	@roundmodes	y:down	["0.99e2", "0.999e2", "0.9999e2", "0.9e2", "0.0", "0.0", "0.9999e2"]
BigDecimal#round mode y:truncate 99.99	d:99.99	@roundmodes	y:truncate	["0.99e2", "0.999e2", "0.9999e2", "0.9e2", "0.0", "0.0", "0.9999e2"]
BigDecimal#round mode y:half_up 99.99	d:99.99	@roundmodes	y:half_up	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode y:default 99.99	d:99.99	@roundmodes	y:default	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode y:half_down 99.99	d:99.99	@roundmodes	y:half_down	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode y:half_even 99.99	d:99.99	@roundmodes	y:half_even	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode y:banker 99.99	d:99.99	@roundmodes	y:banker	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode y:ceiling 99.99	d:99.99	@roundmodes	y:ceiling	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.1e21", "0.9999e2"]
BigDecimal#round mode y:ceil 99.99	d:99.99	@roundmodes	y:ceil	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.1e21", "0.9999e2"]
BigDecimal#round mode y:floor 99.99	d:99.99	@roundmodes	y:floor	["0.99e2", "0.999e2", "0.9999e2", "0.9e2", "0.0", "0.0", "0.9999e2"]
BigDecimal#round mode i:1 99.99	d:99.99	@roundmodes	i:1	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode i:2 99.99	d:99.99	@roundmodes	i:2	["0.99e2", "0.999e2", "0.9999e2", "0.9e2", "0.0", "0.0", "0.9999e2"]
BigDecimal#round mode i:3 99.99	d:99.99	@roundmodes	i:3	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode i:4 99.99	d:99.99	@roundmodes	i:4	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round mode i:5 99.99	d:99.99	@roundmodes	i:5	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.1e21", "0.9999e2"]
BigDecimal#round mode i:6 99.99	d:99.99	@roundmodes	i:6	["0.99e2", "0.999e2", "0.9999e2", "0.9e2", "0.0", "0.0", "0.9999e2"]
BigDecimal#round mode i:7 99.99	d:99.99	@roundmodes	i:7	["0.1e3", "0.1e3", "0.9999e2", "0.1e3", "0.1e3", "0.0", "0.9999e2"]
BigDecimal#round half option y:up 99.99	d:99.99	@halfopts	y:up	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option y:even 99.99	d:99.99	@halfopts	y:even	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option y:down 99.99	d:99.99	@halfopts	y:down	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option s:up 99.99	d:99.99	@halfopts	s:up	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option s:even 99.99	d:99.99	@halfopts	s:even	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option s:down 99.99	d:99.99	@halfopts	s:down	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option s:UP 99.99	d:99.99	@halfopts	s:UP	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option s:Even 99.99	d:99.99	@halfopts	s:Even	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option N 99.99	d:99.99	@halfopts	N	["0.1e3", "0.1e3", "0.1e3", "0.1e3"]
BigDecimal#round half option invalid y:foo	d:2.5	round	h:half=y:foo	!ArgumentError: invalid rounding mode (foo)
BigDecimal#round half option invalid s:foo	d:2.5	round	h:half=s:foo	!ArgumentError: invalid rounding mode (foo)
BigDecimal#round half option invalid i:1	d:2.5	round	h:half=i:1	!ArgumentError: invalid rounding mode (1)
BigDecimal#round mode invalid y:foo	d:2.5	round	i:1	y:foo	!ArgumentError: invalid rounding mode (foo)
BigDecimal#round mode invalid i:8	d:2.5	round	i:1	i:8	!ArgumentError: invalid rounding mode (8)
BigDecimal#round mode invalid i:0	d:2.5	round	i:1	i:0	!ArgumentError: invalid rounding mode (0)
BigDecimal#round mode invalid N	d:2.5	round	i:1	N	!TypeError: no implicit conversion of nil into Integer
BigDecimal#round mode invalid s:a	d:2.5	round	i:1	s:a	!TypeError: no implicit conversion of String into Integer
BigDecimal#round too many arguments	d:2.5	round	i:1	i:2	i:3	!ArgumentError: wrong number of arguments (given 3, expected 0..2)
BigDecimal#round nil	d:2.5	round	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#round string	d:2.5	round	s:a	!TypeError: no implicit conversion of String into Integer
BigDecimal#round float argument	d:1234.5678	round	f:2.9	"0.123457e4"
BigDecimal#round negative float argument	d:1234.5678	round	f:-1.9	1230
BigDecimal#floor float argument	d:1234.5678	floor	f:1.5	"0.12345e4"
BigDecimal#ceil float argument	d:1234.5678	ceil	f:0.5	"0.1235e4"
BigDecimal#floor too many arguments	d:2.5	floor	i:1	i:2	!ArgumentError: wrong number of arguments (given 2, expected 0..1)
BigDecimal#ceil nil	d:2.5	ceil	N	!TypeError: no implicit conversion from nil to integer
BigDecimal#truncate string	d:2.5	truncate	s:a	!TypeError: no implicit conversion of String into Integer
BigDecimal#round global mode 1 2.5	%mode=i:1	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 1 2.5 integer	%mode=i:1	d:2.5	round	3
BigDecimal#round global mode 1 -2.5	%mode=i:1	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 1 -2.5 integer	%mode=i:1	d:-2.5	round	-3
BigDecimal#round global mode 1 1.25	%mode=i:1	d:1.25	@roundall	i:1	["0.13e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 1 1.25 integer	%mode=i:1	d:1.25	round	2
BigDecimal#round global mode 1 -1.25	%mode=i:1	d:-1.25	@roundall	i:1	["-0.13e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 1 -1.25 integer	%mode=i:1	d:-1.25	round	-2
BigDecimal#round global mode 2 2.5	%mode=i:2	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 2 2.5 integer	%mode=i:2	d:2.5	round	2
BigDecimal#round global mode 2 -2.5	%mode=i:2	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 2 -2.5 integer	%mode=i:2	d:-2.5	round	-2
BigDecimal#round global mode 2 1.25	%mode=i:2	d:1.25	@roundall	i:1	["0.12e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 2 1.25 integer	%mode=i:2	d:1.25	round	1
BigDecimal#round global mode 2 -1.25	%mode=i:2	d:-1.25	@roundall	i:1	["-0.12e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 2 -1.25 integer	%mode=i:2	d:-1.25	round	-1
BigDecimal#round global mode 3 2.5	%mode=i:3	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 3 2.5 integer	%mode=i:3	d:2.5	round	3
BigDecimal#round global mode 3 -2.5	%mode=i:3	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 3 -2.5 integer	%mode=i:3	d:-2.5	round	-3
BigDecimal#round global mode 3 1.25	%mode=i:3	d:1.25	@roundall	i:1	["0.13e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 3 1.25 integer	%mode=i:3	d:1.25	round	1
BigDecimal#round global mode 3 -1.25	%mode=i:3	d:-1.25	@roundall	i:1	["-0.13e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 3 -1.25 integer	%mode=i:3	d:-1.25	round	-1
BigDecimal#round global mode 4 2.5	%mode=i:4	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 4 2.5 integer	%mode=i:4	d:2.5	round	2
BigDecimal#round global mode 4 -2.5	%mode=i:4	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 4 -2.5 integer	%mode=i:4	d:-2.5	round	-2
BigDecimal#round global mode 4 1.25	%mode=i:4	d:1.25	@roundall	i:1	["0.12e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 4 1.25 integer	%mode=i:4	d:1.25	round	1
BigDecimal#round global mode 4 -1.25	%mode=i:4	d:-1.25	@roundall	i:1	["-0.12e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 4 -1.25 integer	%mode=i:4	d:-1.25	round	-1
BigDecimal#round global mode 5 2.5	%mode=i:5	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 5 2.5 integer	%mode=i:5	d:2.5	round	3
BigDecimal#round global mode 5 -2.5	%mode=i:5	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 5 -2.5 integer	%mode=i:5	d:-2.5	round	-2
BigDecimal#round global mode 5 1.25	%mode=i:5	d:1.25	@roundall	i:1	["0.13e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 5 1.25 integer	%mode=i:5	d:1.25	round	2
BigDecimal#round global mode 5 -1.25	%mode=i:5	d:-1.25	@roundall	i:1	["-0.12e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 5 -1.25 integer	%mode=i:5	d:-1.25	round	-1
BigDecimal#round global mode 6 2.5	%mode=i:6	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 6 2.5 integer	%mode=i:6	d:2.5	round	2
BigDecimal#round global mode 6 -2.5	%mode=i:6	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 6 -2.5 integer	%mode=i:6	d:-2.5	round	-3
BigDecimal#round global mode 6 1.25	%mode=i:6	d:1.25	@roundall	i:1	["0.12e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 6 1.25 integer	%mode=i:6	d:1.25	round	1
BigDecimal#round global mode 6 -1.25	%mode=i:6	d:-1.25	@roundall	i:1	["-0.13e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 6 -1.25 integer	%mode=i:6	d:-1.25	round	-2
BigDecimal#round global mode 7 2.5	%mode=i:7	d:2.5	@roundall	i:1	["0.25e1", "0.25e1", "0.25e1", "0.25e1"]
BigDecimal#round global mode 7 2.5 integer	%mode=i:7	d:2.5	round	2
BigDecimal#round global mode 7 -2.5	%mode=i:7	d:-2.5	@roundall	i:1	["-0.25e1", "-0.25e1", "-0.25e1", "-0.25e1"]
BigDecimal#round global mode 7 -2.5 integer	%mode=i:7	d:-2.5	round	-2
BigDecimal#round global mode 7 1.25	%mode=i:7	d:1.25	@roundall	i:1	["0.12e1", "0.12e1", "0.12e1", "0.13e1"]
BigDecimal#round global mode 7 1.25 integer	%mode=i:7	d:1.25	round	1
BigDecimal#round global mode 7 -1.25	%mode=i:7	d:-1.25	@roundall	i:1	["-0.12e1", "-0.12e1", "-0.13e1", "-0.12e1"]
BigDecimal#round global mode 7 -1.25 integer	%mode=i:7	d:-1.25	round	-1
BigDecimal#_decimal_shift 1 0	d:1	_decimal_shift	i:0	"0.1e1"
BigDecimal#_decimal_shift 1 1	d:1	_decimal_shift	i:1	"0.1e2"
BigDecimal#_decimal_shift 1 3	d:1	_decimal_shift	i:3	"0.1e4"
BigDecimal#_decimal_shift 1 -1	d:1	_decimal_shift	i:-1	"0.1e0"
BigDecimal#_decimal_shift 1 -3	d:1	_decimal_shift	i:-3	"0.1e-2"
BigDecimal#_decimal_shift 1 9	d:1	_decimal_shift	i:9	"0.1e10"
BigDecimal#_decimal_shift 1 -9	d:1	_decimal_shift	i:-9	"0.1e-8"
BigDecimal#_decimal_shift 1 10	d:1	_decimal_shift	i:10	"0.1e11"
BigDecimal#_decimal_shift 1 -10	d:1	_decimal_shift	i:-10	"0.1e-9"
BigDecimal#_decimal_shift 1 20	d:1	_decimal_shift	i:20	"0.1e21"
BigDecimal#_decimal_shift 1 -25	d:1	_decimal_shift	i:-25	"0.1e-24"
BigDecimal#_decimal_shift 1 100	d:1	_decimal_shift	i:100	"0.1e101"
BigDecimal#_decimal_shift 1 -100	d:1	_decimal_shift	i:-100	"0.1e-99"
BigDecimal#_decimal_shift -1 0	d:-1	_decimal_shift	i:0	"-0.1e1"
BigDecimal#_decimal_shift -1 1	d:-1	_decimal_shift	i:1	"-0.1e2"
BigDecimal#_decimal_shift -1 3	d:-1	_decimal_shift	i:3	"-0.1e4"
BigDecimal#_decimal_shift -1 -1	d:-1	_decimal_shift	i:-1	"-0.1e0"
BigDecimal#_decimal_shift -1 -3	d:-1	_decimal_shift	i:-3	"-0.1e-2"
BigDecimal#_decimal_shift -1 9	d:-1	_decimal_shift	i:9	"-0.1e10"
BigDecimal#_decimal_shift -1 -9	d:-1	_decimal_shift	i:-9	"-0.1e-8"
BigDecimal#_decimal_shift -1 10	d:-1	_decimal_shift	i:10	"-0.1e11"
BigDecimal#_decimal_shift -1 -10	d:-1	_decimal_shift	i:-10	"-0.1e-9"
BigDecimal#_decimal_shift -1 20	d:-1	_decimal_shift	i:20	"-0.1e21"
BigDecimal#_decimal_shift -1 -25	d:-1	_decimal_shift	i:-25	"-0.1e-24"
BigDecimal#_decimal_shift -1 100	d:-1	_decimal_shift	i:100	"-0.1e101"
BigDecimal#_decimal_shift -1 -100	d:-1	_decimal_shift	i:-100	"-0.1e-99"
BigDecimal#_decimal_shift 0.5 0	d:0.5	_decimal_shift	i:0	"0.5e0"
BigDecimal#_decimal_shift 0.5 1	d:0.5	_decimal_shift	i:1	"0.5e1"
BigDecimal#_decimal_shift 0.5 3	d:0.5	_decimal_shift	i:3	"0.5e3"
BigDecimal#_decimal_shift 0.5 -1	d:0.5	_decimal_shift	i:-1	"0.5e-1"
BigDecimal#_decimal_shift 0.5 -3	d:0.5	_decimal_shift	i:-3	"0.5e-3"
BigDecimal#_decimal_shift 0.5 9	d:0.5	_decimal_shift	i:9	"0.5e9"
BigDecimal#_decimal_shift 0.5 -9	d:0.5	_decimal_shift	i:-9	"0.5e-9"
BigDecimal#_decimal_shift 0.5 10	d:0.5	_decimal_shift	i:10	"0.5e10"
BigDecimal#_decimal_shift 0.5 -10	d:0.5	_decimal_shift	i:-10	"0.5e-10"
BigDecimal#_decimal_shift 0.5 20	d:0.5	_decimal_shift	i:20	"0.5e20"
BigDecimal#_decimal_shift 0.5 -25	d:0.5	_decimal_shift	i:-25	"0.5e-25"
BigDecimal#_decimal_shift 0.5 100	d:0.5	_decimal_shift	i:100	"0.5e100"
BigDecimal#_decimal_shift 0.5 -100	d:0.5	_decimal_shift	i:-100	"0.5e-100"
BigDecimal#_decimal_shift 123.456 0	d:123.456	_decimal_shift	i:0	"0.123456e3"
BigDecimal#_decimal_shift 123.456 1	d:123.456	_decimal_shift	i:1	"0.123456e4"
BigDecimal#_decimal_shift 123.456 3	d:123.456	_decimal_shift	i:3	"0.123456e6"
BigDecimal#_decimal_shift 123.456 -1	d:123.456	_decimal_shift	i:-1	"0.123456e2"
BigDecimal#_decimal_shift 123.456 -3	d:123.456	_decimal_shift	i:-3	"0.123456e0"
BigDecimal#_decimal_shift 123.456 9	d:123.456	_decimal_shift	i:9	"0.123456e12"
BigDecimal#_decimal_shift 123.456 -9	d:123.456	_decimal_shift	i:-9	"0.123456e-6"
BigDecimal#_decimal_shift 123.456 10	d:123.456	_decimal_shift	i:10	"0.123456e13"
BigDecimal#_decimal_shift 123.456 -10	d:123.456	_decimal_shift	i:-10	"0.123456e-7"
BigDecimal#_decimal_shift 123.456 20	d:123.456	_decimal_shift	i:20	"0.123456e23"
BigDecimal#_decimal_shift 123.456 -25	d:123.456	_decimal_shift	i:-25	"0.123456e-22"
BigDecimal#_decimal_shift 123.456 100	d:123.456	_decimal_shift	i:100	"0.123456e103"
BigDecimal#_decimal_shift 123.456 -100	d:123.456	_decimal_shift	i:-100	"0.123456e-97"
BigDecimal#_decimal_shift 1e20 0	d:1e20	_decimal_shift	i:0	"0.1e21"
BigDecimal#_decimal_shift 1e20 1	d:1e20	_decimal_shift	i:1	"0.1e22"
BigDecimal#_decimal_shift 1e20 3	d:1e20	_decimal_shift	i:3	"0.1e24"
BigDecimal#_decimal_shift 1e20 -1	d:1e20	_decimal_shift	i:-1	"0.1e20"
BigDecimal#_decimal_shift 1e20 -3	d:1e20	_decimal_shift	i:-3	"0.1e18"
BigDecimal#_decimal_shift 1e20 9	d:1e20	_decimal_shift	i:9	"0.1e30"
BigDecimal#_decimal_shift 1e20 -9	d:1e20	_decimal_shift	i:-9	"0.1e12"
BigDecimal#_decimal_shift 1e20 10	d:1e20	_decimal_shift	i:10	"0.1e31"
BigDecimal#_decimal_shift 1e20 -10	d:1e20	_decimal_shift	i:-10	"0.1e11"
BigDecimal#_decimal_shift 1e20 20	d:1e20	_decimal_shift	i:20	"0.1e41"
BigDecimal#_decimal_shift 1e20 -25	d:1e20	_decimal_shift	i:-25	"0.1e-4"
BigDecimal#_decimal_shift 1e20 100	d:1e20	_decimal_shift	i:100	"0.1e121"
BigDecimal#_decimal_shift 1e20 -100	d:1e20	_decimal_shift	i:-100	"0.1e-79"
BigDecimal#_decimal_shift 0 0	d:0	_decimal_shift	i:0	"0.0"
BigDecimal#_decimal_shift 0 1	d:0	_decimal_shift	i:1	"0.0"
BigDecimal#_decimal_shift 0 3	d:0	_decimal_shift	i:3	"0.0"
BigDecimal#_decimal_shift 0 -1	d:0	_decimal_shift	i:-1	"0.0"
BigDecimal#_decimal_shift 0 -3	d:0	_decimal_shift	i:-3	"0.0"
BigDecimal#_decimal_shift 0 9	d:0	_decimal_shift	i:9	"0.0"
BigDecimal#_decimal_shift 0 -9	d:0	_decimal_shift	i:-9	"0.0"
BigDecimal#_decimal_shift 0 10	d:0	_decimal_shift	i:10	"0.0"
BigDecimal#_decimal_shift 0 -10	d:0	_decimal_shift	i:-10	"0.0"
BigDecimal#_decimal_shift 0 20	d:0	_decimal_shift	i:20	"0.0"
BigDecimal#_decimal_shift 0 -25	d:0	_decimal_shift	i:-25	"0.0"
BigDecimal#_decimal_shift 0 100	d:0	_decimal_shift	i:100	"0.0"
BigDecimal#_decimal_shift 0 -100	d:0	_decimal_shift	i:-100	"0.0"
BigDecimal#_decimal_shift -0 0	d:-0	_decimal_shift	i:0	"-0.0"
BigDecimal#_decimal_shift -0 1	d:-0	_decimal_shift	i:1	"-0.0"
BigDecimal#_decimal_shift -0 3	d:-0	_decimal_shift	i:3	"-0.0"
BigDecimal#_decimal_shift -0 -1	d:-0	_decimal_shift	i:-1	"-0.0"
BigDecimal#_decimal_shift -0 -3	d:-0	_decimal_shift	i:-3	"-0.0"
BigDecimal#_decimal_shift -0 9	d:-0	_decimal_shift	i:9	"-0.0"
BigDecimal#_decimal_shift -0 -9	d:-0	_decimal_shift	i:-9	"-0.0"
BigDecimal#_decimal_shift -0 10	d:-0	_decimal_shift	i:10	"-0.0"
BigDecimal#_decimal_shift -0 -10	d:-0	_decimal_shift	i:-10	"-0.0"
BigDecimal#_decimal_shift -0 20	d:-0	_decimal_shift	i:20	"-0.0"
BigDecimal#_decimal_shift -0 -25	d:-0	_decimal_shift	i:-25	"-0.0"
BigDecimal#_decimal_shift -0 100	d:-0	_decimal_shift	i:100	"-0.0"
BigDecimal#_decimal_shift -0 -100	d:-0	_decimal_shift	i:-100	"-0.0"
BigDecimal#_decimal_shift NaN 0	d:NaN	_decimal_shift	i:0	"NaN"
BigDecimal#_decimal_shift NaN 1	d:NaN	_decimal_shift	i:1	"NaN"
BigDecimal#_decimal_shift NaN 3	d:NaN	_decimal_shift	i:3	"NaN"
BigDecimal#_decimal_shift NaN -1	d:NaN	_decimal_shift	i:-1	"NaN"
BigDecimal#_decimal_shift NaN -3	d:NaN	_decimal_shift	i:-3	"NaN"
BigDecimal#_decimal_shift NaN 9	d:NaN	_decimal_shift	i:9	"NaN"
BigDecimal#_decimal_shift NaN -9	d:NaN	_decimal_shift	i:-9	"NaN"
BigDecimal#_decimal_shift NaN 10	d:NaN	_decimal_shift	i:10	"NaN"
BigDecimal#_decimal_shift NaN -10	d:NaN	_decimal_shift	i:-10	"NaN"
BigDecimal#_decimal_shift NaN 20	d:NaN	_decimal_shift	i:20	"NaN"
BigDecimal#_decimal_shift NaN -25	d:NaN	_decimal_shift	i:-25	"NaN"
BigDecimal#_decimal_shift NaN 100	d:NaN	_decimal_shift	i:100	"NaN"
BigDecimal#_decimal_shift NaN -100	d:NaN	_decimal_shift	i:-100	"NaN"
BigDecimal#_decimal_shift Infinity 0	d:Infinity	_decimal_shift	i:0	"Infinity"
BigDecimal#_decimal_shift Infinity 1	d:Infinity	_decimal_shift	i:1	"Infinity"
BigDecimal#_decimal_shift Infinity 3	d:Infinity	_decimal_shift	i:3	"Infinity"
BigDecimal#_decimal_shift Infinity -1	d:Infinity	_decimal_shift	i:-1	"Infinity"
BigDecimal#_decimal_shift Infinity -3	d:Infinity	_decimal_shift	i:-3	"Infinity"
BigDecimal#_decimal_shift Infinity 9	d:Infinity	_decimal_shift	i:9	"Infinity"
BigDecimal#_decimal_shift Infinity -9	d:Infinity	_decimal_shift	i:-9	"Infinity"
BigDecimal#_decimal_shift Infinity 10	d:Infinity	_decimal_shift	i:10	"Infinity"
BigDecimal#_decimal_shift Infinity -10	d:Infinity	_decimal_shift	i:-10	"Infinity"
BigDecimal#_decimal_shift Infinity 20	d:Infinity	_decimal_shift	i:20	"Infinity"
BigDecimal#_decimal_shift Infinity -25	d:Infinity	_decimal_shift	i:-25	"Infinity"
BigDecimal#_decimal_shift Infinity 100	d:Infinity	_decimal_shift	i:100	"Infinity"
BigDecimal#_decimal_shift Infinity -100	d:Infinity	_decimal_shift	i:-100	"Infinity"
BigDecimal#_decimal_shift -Infinity 0	d:-Infinity	_decimal_shift	i:0	"-Infinity"
BigDecimal#_decimal_shift -Infinity 1	d:-Infinity	_decimal_shift	i:1	"-Infinity"
BigDecimal#_decimal_shift -Infinity 3	d:-Infinity	_decimal_shift	i:3	"-Infinity"
BigDecimal#_decimal_shift -Infinity -1	d:-Infinity	_decimal_shift	i:-1	"-Infinity"
BigDecimal#_decimal_shift -Infinity -3	d:-Infinity	_decimal_shift	i:-3	"-Infinity"
BigDecimal#_decimal_shift -Infinity 9	d:-Infinity	_decimal_shift	i:9	"-Infinity"
BigDecimal#_decimal_shift -Infinity -9	d:-Infinity	_decimal_shift	i:-9	"-Infinity"
BigDecimal#_decimal_shift -Infinity 10	d:-Infinity	_decimal_shift	i:10	"-Infinity"
BigDecimal#_decimal_shift -Infinity -10	d:-Infinity	_decimal_shift	i:-10	"-Infinity"
BigDecimal#_decimal_shift -Infinity 20	d:-Infinity	_decimal_shift	i:20	"-Infinity"
BigDecimal#_decimal_shift -Infinity -25	d:-Infinity	_decimal_shift	i:-25	"-Infinity"
BigDecimal#_decimal_shift -Infinity 100	d:-Infinity	_decimal_shift	i:100	"-Infinity"
BigDecimal#_decimal_shift -Infinity -100	d:-Infinity	_decimal_shift	i:-100	"-Infinity"
BigDecimal#_decimal_shift 1e-20 0	d:1e-20	_decimal_shift	i:0	"0.1e-19"
BigDecimal#_decimal_shift 1e-20 1	d:1e-20	_decimal_shift	i:1	"0.1e-18"
BigDecimal#_decimal_shift 1e-20 3	d:1e-20	_decimal_shift	i:3	"0.1e-16"
BigDecimal#_decimal_shift 1e-20 -1	d:1e-20	_decimal_shift	i:-1	"0.1e-20"
BigDecimal#_decimal_shift 1e-20 -3	d:1e-20	_decimal_shift	i:-3	"0.1e-22"
BigDecimal#_decimal_shift 1e-20 9	d:1e-20	_decimal_shift	i:9	"0.1e-10"
BigDecimal#_decimal_shift 1e-20 -9	d:1e-20	_decimal_shift	i:-9	"0.1e-28"
BigDecimal#_decimal_shift 1e-20 10	d:1e-20	_decimal_shift	i:10	"0.1e-9"
BigDecimal#_decimal_shift 1e-20 -10	d:1e-20	_decimal_shift	i:-10	"0.1e-29"
BigDecimal#_decimal_shift 1e-20 20	d:1e-20	_decimal_shift	i:20	"0.1e1"
BigDecimal#_decimal_shift 1e-20 -25	d:1e-20	_decimal_shift	i:-25	"0.1e-44"
BigDecimal#_decimal_shift 1e-20 100	d:1e-20	_decimal_shift	i:100	"0.1e81"
BigDecimal#_decimal_shift 1e-20 -100	d:1e-20	_decimal_shift	i:-100	"0.1e-119"
BigDecimal#_decimal_shift invalid N	d:1	_decimal_shift	N	!TypeError: no implicit conversion of nil into Integer
BigDecimal#_decimal_shift invalid s:a	d:1	_decimal_shift	s:a	!TypeError: no implicit conversion of String into Integer
BigDecimal#_decimal_shift float	d:1	_decimal_shift	f:2.5	"0.1e3"
BigDecimal#_decimal_shift overflow	d:1e9223372036854775000	_decimal_shift	i:9000000000000000000	"Infinity"
BigDecimal#_decimal_shift underflow	d:1	_decimal_shift	i:-9000000000000000000	"0.1e-8999999999999999999"
BigDecimal#_decimal_shift out of range	d:1	_decimal_shift	i:1000000000000000000000000000000	!RangeError: bignum too big to convert into 'long long'
BigDecimal.mode exception default	$B	mode	k:EXCEPTION_ALL	0
BigDecimal.mode rounding default	$B	mode	k:ROUND_MODE	3
BigDecimal.mode second argument	$B	mode	k:EXCEPTION_NaN	i:1	!ArgumentError: second argument must be true or false
BigDecimal.mode first argument	$B	mode	i:512	T	!TypeError: first argument for BigDecimal.mode invalid
BigDecimal.mode zero	$B	mode	i:0	!TypeError: first argument for BigDecimal.mode invalid
BigDecimal.mode nil	$B	mode	N	!TypeError: no implicit conversion from nil to integer
BigDecimal.mode string	$B	mode	s:a	!TypeError: no implicit conversion of String into Integer
BigDecimal.mode invalid symbol	$B	mode	k:ROUND_MODE	y:foo	!ArgumentError: invalid rounding mode (foo)
BigDecimal.mode invalid integer	$B	mode	k:ROUND_MODE	i:8	!ArgumentError: invalid rounding mode (8)
BigDecimal.mode query 1	%exc=i:2	$B	mode	i:1	2
BigDecimal.mode query 2	%exc=i:2	$B	mode	i:2	2
BigDecimal.mode query 4	%exc=i:2	$B	mode	i:4	2
BigDecimal.mode query 16	%exc=i:2	$B	mode	i:16	2
BigDecimal.mode query 255	%exc=i:2	$B	mode	i:255	2
BigDecimal.mode query 3	%exc=i:2	$B	mode	i:3	2
BigDecimal.mode query 5	%exc=i:2	$B	mode	i:5	2
BigDecimal.mode query 6	%exc=i:2	$B	mode	i:6	2
BigDecimal.mode query 8	%exc=i:2	$B	mode	i:8	2
BigDecimal.mode query 20	%exc=i:2	$B	mode	i:20	2
BigDecimal.mode query 23	%exc=i:2	$B	mode	i:23	2
BigDecimal.mode rounding set y:up	%mode=i:3	$B	mode	k:ROUND_MODE	y:up	1
BigDecimal.mode rounding set y:down	%mode=i:3	$B	mode	k:ROUND_MODE	y:down	2
BigDecimal.mode rounding set y:truncate	%mode=i:3	$B	mode	k:ROUND_MODE	y:truncate	2
BigDecimal.mode rounding set y:half_up	%mode=i:3	$B	mode	k:ROUND_MODE	y:half_up	3
BigDecimal.mode rounding set y:default	%mode=i:3	$B	mode	k:ROUND_MODE	y:default	3
BigDecimal.mode rounding set y:half_down	%mode=i:3	$B	mode	k:ROUND_MODE	y:half_down	4
BigDecimal.mode rounding set y:half_even	%mode=i:3	$B	mode	k:ROUND_MODE	y:half_even	7
BigDecimal.mode rounding set y:banker	%mode=i:3	$B	mode	k:ROUND_MODE	y:banker	7
BigDecimal.mode rounding set y:ceiling	%mode=i:3	$B	mode	k:ROUND_MODE	y:ceiling	5
BigDecimal.mode rounding set y:ceil	%mode=i:3	$B	mode	k:ROUND_MODE	y:ceil	5
BigDecimal.mode rounding set y:floor	%mode=i:3	$B	mode	k:ROUND_MODE	y:floor	6
BigDecimal.mode rounding set i:1	%mode=i:3	$B	mode	k:ROUND_MODE	i:1	1
BigDecimal.mode rounding set i:2	%mode=i:3	$B	mode	k:ROUND_MODE	i:2	2
BigDecimal.mode rounding set i:3	%mode=i:3	$B	mode	k:ROUND_MODE	i:3	3
BigDecimal.mode rounding set i:4	%mode=i:3	$B	mode	k:ROUND_MODE	i:4	4
BigDecimal.mode rounding set i:5	%mode=i:3	$B	mode	k:ROUND_MODE	i:5	5
BigDecimal.mode rounding set i:6	%mode=i:3	$B	mode	k:ROUND_MODE	i:6	6
BigDecimal.mode rounding set i:7	%mode=i:3	$B	mode	k:ROUND_MODE	i:7	7
BigDecimal.mode constants	k:EXCEPTION_ALL	+	k:EXCEPTION_NaN	257
BigDecimal#** 2 10	d:2	**	i:10	"0.1024e4"
BigDecimal#power 2 10	d:2	power	i:10	"0.1024e4"
BigDecimal#power digits 2 10	d:2	power	i:10	i:6	"0.1024e4"
BigDecimal#** 2 -2	d:2	**	i:-2	"0.25e0"
BigDecimal#power 2 -2	d:2	power	i:-2	"0.25e0"
BigDecimal#power digits 2 -2	d:2	power	i:-2	i:6	"0.25e0"
BigDecimal#** 2 0	d:2	**	i:0	"0.1e1"
BigDecimal#power 2 0	d:2	power	i:0	"0.1e1"
BigDecimal#power digits 2 0	d:2	power	i:0	i:6	"0.1e1"
BigDecimal#** 0 0	d:0	**	i:0	"0.1e1"
BigDecimal#power 0 0	d:0	power	i:0	"0.1e1"
BigDecimal#power digits 0 0	d:0	power	i:0	i:6	"0.1e1"
BigDecimal#** -2 3	d:-2	**	i:3	"-0.8e1"
BigDecimal#power -2 3	d:-2	power	i:3	"-0.8e1"
BigDecimal#power digits -2 3	d:-2	power	i:3	i:6	"-0.8e1"
BigDecimal#** -2 4	d:-2	**	i:4	"0.16e2"
BigDecimal#power -2 4	d:-2	power	i:4	"0.16e2"
BigDecimal#power digits -2 4	d:-2	power	i:4	i:6	"0.16e2"
BigDecimal#** 1.5 2	d:1.5	**	i:2	"0.225e1"
BigDecimal#power 1.5 2	d:1.5	power	i:2	"0.225e1"
BigDecimal#power digits 1.5 2	d:1.5	power	i:2	i:6	"0.225e1"
BigDecimal#** 1.1 20	d:1.1	**	i:20	"0.672749994932560009201e1"
BigDecimal#power 1.1 20	d:1.1	power	i:20	"0.672749994932560009201e1"
BigDecimal#power digits 1.1 20	d:1.1	power	i:20	i:6	"0.67275e1"
BigDecimal#** 0.5 10	d:0.5	**	i:10	"0.9765625e-3"
BigDecimal#power 0.5 10	d:0.5	power	i:10	"0.9765625e-3"
BigDecimal#power digits 0.5 10	d:0.5	power	i:10	i:6	"0.976563e-3"
BigDecimal#** 10 30	d:10	**	i:30	"0.1e31"
BigDecimal#power 10 30	d:10	power	i:30	"0.1e31"
BigDecimal#power digits 10 30	d:10	power	i:30	i:6	"0.1e31"
BigDecimal#** 3 100	d:3	**	i:100	"0.515377520732011331036461129765621272702107522001e48"
BigDecimal#power 3 100	d:3	power	i:100	"0.515377520732011331036461129765621272702107522001e48"
BigDecimal#power digits 3 100	d:3	power	i:100	i:6	"0.515378e48"
BigDecimal#** 1.0001 100	d:1.0001	**	i:100	"0.10100496620928765688550188629072566948229834795798171809198011591764084313199829882640623326832146986946148473585358041023840966646503051098715521496784440299528103346442659097295063722556372080480283928714809559383264156674294774496944057868571577046246337940256374542832068126246297674775584243860007926405310901136249608361653538261862847793206260269356814817349506800059928791212411700495001000001e1"
BigDecimal#power 1.0001 100	d:1.0001	power	i:100	"0.10100496620928765688550188629072566948229834795798171809198011591764084313199829882640623326832146986946148473585358041023840966646503051098715521496784440299528103346442659097295063722556372080480283928714809559383264156674294774496944057868571577046246337940256374542832068126246297674775584243860007926405310901136249608361653538261862847793206260269356814817349506800059928791212411700495001000001e1"
BigDecimal#power digits 1.0001 100	d:1.0001	power	i:100	i:6	"0.101005e1"
BigDecimal#** 0 5	d:0	**	i:5	"0.0"
BigDecimal#power 0 5	d:0	power	i:5	"0.0"
BigDecimal#power digits 0 5	d:0	power	i:5	i:6	"0.0"
BigDecimal#** 1 1000	d:1	**	i:1000	"0.1e1"
BigDecimal#power 1 1000	d:1	power	i:1000	"0.1e1"
BigDecimal#power digits 1 1000	d:1	power	i:1000	i:6	"0.1e1"
BigDecimal#** -1 1001	d:-1	**	i:1001	"-0.1e1"
BigDecimal#power -1 1001	d:-1	power	i:1001	"-0.1e1"
BigDecimal#power digits -1 1001	d:-1	power	i:1001	i:6	"-0.1e1"
ROWS_DATA
ROWS << <<'ROWS_DATA'
BigDecimal#** 12.5 7	d:12.5	**	i:7	"0.476837158203125e8"
BigDecimal#power 12.5 7	d:12.5	power	i:7	"0.476837158203125e8"
BigDecimal#power digits 12.5 7	d:12.5	power	i:7	i:6	"0.476837e8"
BigDecimal#** 7 -3	d:7	**	i:-3	"0.29154518950437317784256559766764e-2"
BigDecimal#power 7 -3	d:7	power	i:-3	"0.29154518950437317784256559766764e-2"
BigDecimal#power digits 7 -3	d:7	power	i:-3	i:6	"0.291545e-2"
BigDecimal#** special 2 d:3	d:2	**	d:3	"0.8e1"
BigDecimal#** special 2 r:3/1	d:2	**	r:3/1	"0.8e1"
BigDecimal#** special 0 i:-1	d:0	**	i:-1	"Infinity"
BigDecimal#** special Infinity i:2	d:Infinity	**	i:2	"Infinity"
BigDecimal#** special Infinity i:-1	d:Infinity	**	i:-1	"0.0"
BigDecimal#** special NaN i:2	d:NaN	**	i:2	"NaN"
BigDecimal#** special 2 d:Infinity	d:2	**	d:Infinity	"Infinity"
BigDecimal#** special 0.5 d:Infinity	d:0.5	**	d:Infinity	"0.0"
BigDecimal#** special 2 d:-Infinity	d:2	**	d:-Infinity	"0.0"
BigDecimal#** special -2 d:0.5	d:-2	**	d:0.5	!Math::DomainError: Computation results in complex number
BigDecimal#** special 2 N	d:2	**	N	!TypeError: wrong argument type NilClass
BigDecimal#sqrt 2 1	d:2	sqrt	i:1	"0.1e1"
BigDecimal#sqrt 2 5	d:2	sqrt	i:5	"0.14142e1"
BigDecimal#sqrt 2 10	d:2	sqrt	i:10	"0.1414213562e1"
BigDecimal#sqrt 2 30	d:2	sqrt	i:30	"0.141421356237309504880168872421e1"
BigDecimal#sqrt 16 1	d:16	sqrt	i:1	"0.4e1"
BigDecimal#sqrt 16 5	d:16	sqrt	i:5	"0.4e1"
BigDecimal#sqrt 16 10	d:16	sqrt	i:10	"0.4e1"
BigDecimal#sqrt 16 30	d:16	sqrt	i:30	"0.4e1"
BigDecimal#sqrt 0 1	d:0	sqrt	i:1	"0.0"
BigDecimal#sqrt 0 5	d:0	sqrt	i:5	"0.0"
BigDecimal#sqrt 0 10	d:0	sqrt	i:10	"0.0"
BigDecimal#sqrt 0 30	d:0	sqrt	i:30	"0.0"
BigDecimal#sqrt 0.0001 1	d:0.0001	sqrt	i:1	"0.1e-1"
BigDecimal#sqrt 0.0001 5	d:0.0001	sqrt	i:5	"0.1e-1"
BigDecimal#sqrt 0.0001 10	d:0.0001	sqrt	i:10	"0.1e-1"
BigDecimal#sqrt 0.0001 30	d:0.0001	sqrt	i:30	"0.1e-1"
BigDecimal#sqrt 1e100 1	d:1e100	sqrt	i:1	"0.1e51"
BigDecimal#sqrt 1e100 5	d:1e100	sqrt	i:5	"0.1e51"
BigDecimal#sqrt 1e100 10	d:1e100	sqrt	i:10	"0.1e51"
BigDecimal#sqrt 1e100 30	d:1e100	sqrt	i:30	"0.1e51"
BigDecimal#sqrt 1e-100 1	d:1e-100	sqrt	i:1	"0.1e-49"
BigDecimal#sqrt 1e-100 5	d:1e-100	sqrt	i:5	"0.1e-49"
BigDecimal#sqrt 1e-100 10	d:1e-100	sqrt	i:10	"0.1e-49"
BigDecimal#sqrt 1e-100 30	d:1e-100	sqrt	i:30	"0.1e-49"
BigDecimal#sqrt 123456789.123456789 1	d:123456789.123456789	sqrt	i:1	"0.1e5"
BigDecimal#sqrt 123456789.123456789 5	d:123456789.123456789	sqrt	i:5	"0.11111e5"
BigDecimal#sqrt 123456789.123456789 10	d:123456789.123456789	sqrt	i:10	"0.1111111107e5"
BigDecimal#sqrt 123456789.123456789 30	d:123456789.123456789	sqrt	i:30	"0.111111110661111109694305549817e5"
BigDecimal#sqrt 3 1	d:3	sqrt	i:1	"0.2e1"
BigDecimal#sqrt 3 5	d:3	sqrt	i:5	"0.17321e1"
BigDecimal#sqrt 3 10	d:3	sqrt	i:10	"0.1732050808e1"
BigDecimal#sqrt 3 30	d:3	sqrt	i:30	"0.173205080756887729352744634151e1"
BigDecimal#sqrt 0.5 1	d:0.5	sqrt	i:1	"0.7e0"
BigDecimal#sqrt 0.5 5	d:0.5	sqrt	i:5	"0.70711e0"
BigDecimal#sqrt 0.5 10	d:0.5	sqrt	i:10	"0.7071067812e0"
BigDecimal#sqrt 0.5 30	d:0.5	sqrt	i:30	"0.707106781186547524400844362105e0"
BigDecimal#sqrt 1000000 1	d:1000000	sqrt	i:1	"0.1e4"
BigDecimal#sqrt 1000000 5	d:1000000	sqrt	i:5	"0.1e4"
BigDecimal#sqrt 1000000 10	d:1000000	sqrt	i:10	"0.1e4"
BigDecimal#sqrt 1000000 30	d:1000000	sqrt	i:30	"0.1e4"
BigDecimal#sqrt 7 1	d:7	sqrt	i:1	"0.3e1"
BigDecimal#sqrt 7 5	d:7	sqrt	i:5	"0.26458e1"
BigDecimal#sqrt 7 10	d:7	sqrt	i:10	"0.2645751311e1"
BigDecimal#sqrt 7 30	d:7	sqrt	i:30	"0.264575131106459059050161575364e1"
BigDecimal#sqrt 2.25 1	d:2.25	sqrt	i:1	"0.2e1"
BigDecimal#sqrt 2.25 5	d:2.25	sqrt	i:5	"0.15e1"
BigDecimal#sqrt 2.25 10	d:2.25	sqrt	i:10	"0.15e1"
BigDecimal#sqrt 2.25 30	d:2.25	sqrt	i:30	"0.15e1"
BigDecimal#sqrt negative	d:-1	sqrt	i:5	!FloatDomainError: sqrt of negative value
BigDecimal#sqrt infinity	d:Infinity	sqrt	i:5	"Infinity"
BigDecimal#sqrt nan	d:NaN	sqrt	i:5	!FloatDomainError: sqrt of 'NaN'(Not a Number)
BigDecimal#sqrt negative digits	d:2	sqrt	i:-1	!ArgumentError: Negative precision for sqrt
BigDecimal#to_digits 3.14	d:3.14	to_digits	"3.14"
BigDecimal#to_d 3.14	d:3.14	to_d	"0.314e1"
BigDecimal#to_digits 0	d:0	to_digits	"0.0"
BigDecimal#to_d 0	d:0	to_d	"0.0"
BigDecimal#to_digits -0.0001	d:-0.0001	to_digits	"0.0001"
BigDecimal#to_d -0.0001	d:-0.0001	to_d	"-0.1e-3"
BigDecimal#to_digits 1e20	d:1e20	to_digits	"100000000000000000000.0"
BigDecimal#to_d 1e20	d:1e20	to_d	"0.1e21"
BigDecimal#to_digits 1.5e-10	d:1.5e-10	to_digits	"0.00000000015"
BigDecimal#to_d 1.5e-10	d:1.5e-10	to_d	"0.15e-9"
BigDecimal#to_digits NaN	d:NaN	to_digits	"NaN"
BigDecimal#to_d NaN	d:NaN	to_d	"NaN"
BigDecimal#to_digits Infinity	d:Infinity	to_digits	"Infinity"
BigDecimal#to_d Infinity	d:Infinity	to_d	"Infinity"
BigDecimal#to_digits -123.456	d:-123.456	to_digits	"-123.456"
BigDecimal#to_d -123.456	d:-123.456	to_d	"-0.123456e3"
BigDecimal#to_digits 100	d:100	to_digits	"100.0"
BigDecimal#to_d 100	d:100	to_d	"0.1e3"
BigDecimal#to_digits 0.5	d:0.5	to_digits	"0.5"
BigDecimal#to_d 0.5	d:0.5	to_d	"0.5e0"
Integer#to_d 0	i:0	to_d	"0.0"
Integer#to_d 1	i:1	to_d	"0.1e1"
Integer#to_d -1	i:-1	to_d	"-0.1e1"
Integer#to_d 123	i:123	to_d	"0.123e3"
Integer#to_d 100000000000000000000	i:100000000000000000000	to_d	"0.1e21"
Integer#to_d -100000000000000000000	i:-100000000000000000000	to_d	"-0.1e21"
Float#to_d 0.0	f:0.0	to_d	"0.0"
Float#to_d 0.0 digits 0	f:0.0	to_d	i:0	"0.0"
Float#to_d 0.0 digits 2	f:0.0	to_d	i:2	"0.0"
Float#to_d 0.0 digits 5	f:0.0	to_d	i:5	"0.0"
Float#to_d 0.5	f:0.5	to_d	"0.5e0"
Float#to_d 0.5 digits 0	f:0.5	to_d	i:0	"0.5e0"
Float#to_d 0.5 digits 2	f:0.5	to_d	i:2	"0.5e0"
Float#to_d 0.5 digits 5	f:0.5	to_d	i:5	"0.5e0"
Float#to_d -1.25	f:-1.25	to_d	"-0.125e1"
Float#to_d -1.25 digits 0	f:-1.25	to_d	i:0	"-0.125e1"
Float#to_d -1.25 digits 2	f:-1.25	to_d	i:2	"-0.12e1"
Float#to_d -1.25 digits 5	f:-1.25	to_d	i:5	"-0.125e1"
Float#to_d 3.14159	f:3.14159	to_d	"0.314159e1"
Float#to_d 3.14159 digits 0	f:3.14159	to_d	i:0	"0.314159e1"
Float#to_d 3.14159 digits 2	f:3.14159	to_d	i:2	"0.31e1"
Float#to_d 3.14159 digits 5	f:3.14159	to_d	i:5	"0.31416e1"
Float#to_d 1e20	f:1e20	to_d	"0.1e21"
Float#to_d 1e20 digits 0	f:1e20	to_d	i:0	"0.1e21"
Float#to_d 1e20 digits 2	f:1e20	to_d	i:2	"0.1e21"
Float#to_d 1e20 digits 5	f:1e20	to_d	i:5	"0.1e21"
Float#to_d 0.3333333333333333	f:0.3333333333333333	to_d	"0.3333333333333333e0"
Float#to_d 0.3333333333333333 digits 0	f:0.3333333333333333	to_d	i:0	"0.3333333333333333e0"
Float#to_d 0.3333333333333333 digits 2	f:0.3333333333333333	to_d	i:2	"0.33e0"
Float#to_d 0.3333333333333333 digits 5	f:0.3333333333333333	to_d	i:5	"0.33333e0"
Rational#to_d 1/3 digits 0	r:1/3	to_d	i:0	"0.33333333333333333333333333333333e0"
Rational#to_d 1/3 digits 3	r:1/3	to_d	i:3	"0.333e0"
Rational#to_d 1/3 digits 10	r:1/3	to_d	i:10	"0.3333333333e0"
Rational#to_d 22/7 digits 0	r:22/7	to_d	i:0	"0.31428571428571428571428571428571e1"
Rational#to_d 22/7 digits 3	r:22/7	to_d	i:3	"0.314e1"
Rational#to_d 22/7 digits 10	r:22/7	to_d	i:10	"0.3142857143e1"
Rational#to_d -5/2 digits 0	r:-5/2	to_d	i:0	"-0.25e1"
Rational#to_d -5/2 digits 3	r:-5/2	to_d	i:3	"-0.25e1"
Rational#to_d -5/2 digits 10	r:-5/2	to_d	i:10	"-0.25e1"
NilClass#to_d	N	to_d	"0.0"
Complex#to_d real	c:1.5,0	to_d	"0.15e1"
Complex#to_d rational	c:1,0	to_d	i:3	"0.1e1"
Complex#to_d imaginary	c:1,1	to_d	!ArgumentError: Unable to make a BigDecimal from non-zero imaginary number
ROWS_DATA

ROWS.each do |chunk|
  chunk.each_line do |line|
    fields = line.chomp.split("\t")
    label = fields.shift
    expected = fields.pop
    actual = run_row(fields)
    check(label, expected) { actual }
  end
end

check("BigDecimal.save_exception_mode restores", [2, 0]) { s(((r = BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_NaN, true); BigDecimal.mode(BigDecimal::EXCEPTION_ALL) }; [r, BigDecimal.mode(BigDecimal::EXCEPTION_ALL)]))) }
check("BigDecimal.save_exception_mode returns block value", :value) { s((BigDecimal.save_exception_mode { :value })) }
check("BigDecimal.save_exception_mode restores on raise", 0) { s(((begin; BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_NaN, true); raise 'x' }; rescue RuntimeError; end; BigDecimal.mode(BigDecimal::EXCEPTION_ALL)))) }
check("BigDecimal.save_rounding_mode restores", [1, 3]) { s(((r = BigDecimal.save_rounding_mode { BigDecimal.mode(BigDecimal::ROUND_MODE, :up); BigDecimal.mode(BigDecimal::ROUND_MODE) }; [r, BigDecimal.mode(BigDecimal::ROUND_MODE)]))) }
check("BigDecimal.save_rounding_mode returns block value", :value) { s((BigDecimal.save_rounding_mode { :value })) }
check("BigDecimal.save_rounding_mode restores on raise", 3) { s(((begin; BigDecimal.save_rounding_mode { BigDecimal.mode(BigDecimal::ROUND_MODE, :up); raise 'x' }; rescue RuntimeError; end; BigDecimal.mode(BigDecimal::ROUND_MODE)))) }
check("BigDecimal.save_limit restores", [3, 0]) { s(((r = BigDecimal.save_limit { BigDecimal.limit(3); BigDecimal.limit }; [r, BigDecimal.limit]))) }
check("BigDecimal.save_limit returns block value", :value) { s((BigDecimal.save_limit { :value })) }
check("BigDecimal.save_limit restores on raise", 0) { s(((begin; BigDecimal.save_limit { BigDecimal.limit(3); raise 'x' }; rescue RuntimeError; end; BigDecimal.limit))) }
check("BigDecimal.limit set returns previous", [0, 5, 5, 5, 0]) { s((BigDecimal.save_limit { [BigDecimal.limit(5), BigDecimal.limit, BigDecimal.limit(nil), BigDecimal.limit(0), BigDecimal.limit] })) }
check("BigDecimal.limit float argument", 2) { s((BigDecimal.save_limit { BigDecimal.limit(2.9); BigDecimal.limit })) }
check("BigDecimal.mode set 1", [1, 1, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(1, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(1, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 2", [2, 2, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(2, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(2, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 4", [4, 4, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(4, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(4, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 16", [16, 16, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(16, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(16, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 255", [23, 23, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(255, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(255, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 3", [3, 3, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(3, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(3, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 5", [5, 5, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(5, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(5, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 6", [6, 6, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(6, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(6, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 8", [0, 0, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(8, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(8, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 20", [20, 20, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(20, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(20, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode set 23", [23, 23, 0, 0]) { s((BigDecimal.save_exception_mode { BigDecimal.mode(BigDecimal::EXCEPTION_ALL, false); [BigDecimal.mode(23, true), BigDecimal.mode(BigDecimal::EXCEPTION_ALL), BigDecimal.mode(23, false), BigDecimal.mode(BigDecimal::EXCEPTION_ALL)] })) }
check("BigDecimal.mode rounding kept after invalid", 1) { s((BigDecimal.save_rounding_mode { BigDecimal.mode(BigDecimal::ROUND_MODE, :up); (BigDecimal.mode(BigDecimal::ROUND_MODE, :foo) rescue nil); BigDecimal.mode(BigDecimal::ROUND_MODE) })) }
check("BigDecimal.mode constants all", [255, 2, 1, 4, 1, 16, 256, 1, 2, 3, 4, 5, 6, 7, 1000000000, "4.1.3", 0, 1, -1, 2, -2, 3, -3]) { s(([BigDecimal::EXCEPTION_ALL, BigDecimal::EXCEPTION_NaN, BigDecimal::EXCEPTION_INFINITY, BigDecimal::EXCEPTION_UNDERFLOW, BigDecimal::EXCEPTION_OVERFLOW, BigDecimal::EXCEPTION_ZERODIVIDE, BigDecimal::ROUND_MODE, BigDecimal::ROUND_UP, BigDecimal::ROUND_DOWN, BigDecimal::ROUND_HALF_UP, BigDecimal::ROUND_HALF_DOWN, BigDecimal::ROUND_CEILING, BigDecimal::ROUND_FLOOR, BigDecimal::ROUND_HALF_EVEN, BigDecimal::BASE, BigDecimal::VERSION, BigDecimal::SIGN_NaN, BigDecimal::SIGN_POSITIVE_ZERO, BigDecimal::SIGN_NEGATIVE_ZERO, BigDecimal::SIGN_POSITIVE_FINITE, BigDecimal::SIGN_NEGATIVE_FINITE, BigDecimal::SIGN_POSITIVE_INFINITE, BigDecimal::SIGN_NEGATIVE_INFINITE])) }
check("BigDecimal#frozen", [true, true]) { s(([d('1').frozen?, d('NaN').frozen?])) }
check("BigDecimal#nonzero? returns self", true) { s(((x = d('2.5'); x.nonzero?.equal?(x)))) }
check("BigDecimal#hash as hash key", [:a, nil, true]) { s(((h = { d('1.0') => :a }; [h[d('1')], h[d('2')], h.key?(d('1.00'))]))) }
check("BigDecimal#hash uniq", 3) { s(([d('1'), d('1.0'), d('2'), d('2.00'), d('0')].uniq.size)) }
check("Kernel#BigDecimal identity", true) { s(((x = d('1.5'); x.equal?(BigDecimal(x))))) }
check("BigDecimal#<=> integer operand on both sides", [1, 1, "0.35e1", "0.5e1", "0.99e1", "0.25e0"]) { s(([d('2') <=> 1, 3 <=> d('2'), 1 + d('2.5'), 2.5 * d('2'), 10 - d('0.1'), 1 / d('4')])) }

check_finish
