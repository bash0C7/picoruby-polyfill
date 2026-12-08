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
