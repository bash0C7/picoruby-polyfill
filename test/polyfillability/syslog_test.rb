require_relative "check"
require "rbconfig"

gems = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems")
%w[syslog logger].each do |name|
  dir = Dir.children(gems).select { |n| n.start_with?("#{name}-") }.sort.last
  $LOAD_PATH << File.join(gems, dir, "lib")
end

require "syslog"
require "syslog/logger"

def show(label, value)
  puts "#{label} #{value.inspect}"
end

def values_of(mod)
  mod.constants.sort.map { |c| [c, mod.const_get(c)] }
end

check("Syslog::VERSION", "0.3.0") { Syslog::VERSION }
check("Syslog::Option constants", [:LOG_CONS, :LOG_NDELAY, :LOG_NOWAIT, :LOG_ODELAY, :LOG_PERROR, :LOG_PID]) { Syslog::Option.constants.sort }
check("Syslog::Facility constants", [:LOG_AUTH, :LOG_AUTHPRIV, :LOG_CRON, :LOG_DAEMON, :LOG_FTP, :LOG_KERN, :LOG_LOCAL0, :LOG_LOCAL1, :LOG_LOCAL2, :LOG_LOCAL3, :LOG_LOCAL4, :LOG_LOCAL5, :LOG_LOCAL6, :LOG_LOCAL7, :LOG_LPR, :LOG_MAIL, :LOG_NEWS, :LOG_SYSLOG, :LOG_USER, :LOG_UUCP]) { Syslog::Facility.constants.sort }
check("Syslog::Level constants", [:LOG_ALERT, :LOG_CRIT, :LOG_DEBUG, :LOG_EMERG, :LOG_ERR, :LOG_INFO, :LOG_NOTICE, :LOG_WARNING]) { Syslog::Level.constants.sort }
show("Syslog::Option values", values_of(Syslog::Option))
show("Syslog::Facility values", values_of(Syslog::Facility))
show("Syslog::Level values", values_of(Syslog::Level))
check("Syslog::Constants constants", (Syslog::Option.constants + Syslog::Facility.constants + Syslog::Level.constants).sort) { Syslog::Constants.constants.sort }
check("Syslog::Constants values", (values_of(Syslog::Option) + values_of(Syslog::Facility) + values_of(Syslog::Level)).sort) { values_of(Syslog::Constants) }
check("Syslog constants", (Syslog::Option.constants + Syslog::Facility.constants + Syslog::Level.constants + [:Constants, :Facility, :Level, :Logger, :Macros, :Option, :VERSION]).sort) { Syslog.constants.sort }
check("Syslog::Option is a module", Module) { Syslog::Option.class }
check("Syslog::Constants ancestors", [Syslog::Constants, Syslog::Macros, Syslog::Level, Syslog::Facility, Syslog::Option]) { Syslog::Constants.ancestors }
check("Syslog ancestors", [Syslog, Syslog::Constants, Syslog::Macros, Syslog::Level, Syslog::Facility, Syslog::Option]) { Syslog.ancestors }
check("Syslog LOG_ERR", 3) { Syslog::LOG_ERR }
check("Syslog LOG_LOCAL7", Syslog::Facility::LOG_LOCAL7) { Syslog::LOG_LOCAL7 }
check("Syslog LOG_PID", Syslog::Option::LOG_PID) { Syslog::LOG_PID }

check("Syslog.singleton_methods", [:LOG_MASK, :LOG_UPTO, :alert, :close, :crit, :debug, :emerg, :err, :facility, :ident, :info, :inspect, :instance, :log, :mask, :mask=, :notice, :open, :open!, :opened?, :options, :reopen, :warning]) { Syslog.singleton_methods.sort }
check("Syslog private instance methods", [:alert, :close, :crit, :debug, :emerg, :err, :facility, :ident, :info, :instance, :log, :mask, :mask=, :notice, :open, :open!, :opened?, :options, :reopen, :warning]) { Syslog.private_instance_methods(false).sort }
check("Syslog public instance methods", []) { Syslog.public_instance_methods(false) }
check("Syslog::Macros instance methods", [:LOG_MASK, :LOG_UPTO]) { Syslog::Macros.instance_methods(false).sort }
check("Syslog::Macros singleton methods", [:included]) { Syslog::Macros.singleton_methods.sort }
check("Syslog::Constants singleton methods", [:LOG_MASK, :LOG_UPTO, :included]) { Syslog::Constants.singleton_methods.sort }
check("Syslog arity", [-1, -1, -1, -1, 1, 0, 1, 0]) do
  [Syslog.method(:open).arity, Syslog.method(:open!).arity, Syslog.method(:log).arity, Syslog.method(:err).arity,
   Syslog.method(:mask=).arity, Syslog.method(:close).arity, Syslog.method(:LOG_MASK).arity, Syslog.method(:opened?).arity]
end

check("Syslog::Macros#LOG_MASK", [1, 2, 4, 8, 1073741824, -2147483648, 1, 2, -2147483648, 16]) { [0, 1, 2, 3, 30, 31, 32, 33, -1, 100].map { |i| Syslog::LOG_MASK(i) } }
check("Syslog::Macros#LOG_UPTO", [1, 3, 7, 15, 1073741823, 2147483647, 0, 1, 3, 0, 31]) { [0, 1, 2, 3, 29, 30, 31, 32, 33, -1, 100].map { |i| Syslog::LOG_UPTO(i) } }
check("Syslog::Macros#LOG_MASK float", 2) { Syslog::LOG_MASK(1.9) }
check("Syslog::Macros#LOG_UPTO levels", [1, 3, 7, 15, 31, 63, 127, 255]) { (0..7).map { |i| Syslog::LOG_UPTO(i) } }
check("Syslog::Macros#LOG_MASK to_int", 8) do
  o = Object.new
  def o.to_int
    3
  end
  Syslog::LOG_MASK(o)
end
check_raises("Syslog::Macros#LOG_MASK nil", TypeError, "no implicit conversion from nil to integer") { Syslog::LOG_MASK(nil) }
check_raises("Syslog::Macros#LOG_MASK string", TypeError, "no implicit conversion of String into Integer") { Syslog::LOG_MASK("1") }
check_raises("Syslog::Macros#LOG_MASK true", TypeError, "no implicit conversion of true into Integer") { Syslog::LOG_MASK(true) }
check_raises("Syslog::Macros#LOG_MASK object", TypeError, "no implicit conversion of Object into Integer") { Syslog::LOG_MASK(Object.new) }
check_raises("Syslog::Macros#LOG_MASK too big", RangeError, "integer 2147483648 too big to convert to 'int'") { Syslog::LOG_MASK(2**31) }
check_raises("Syslog::Macros#LOG_MASK too small", RangeError, "integer -2147483649 too small to convert to 'int'") { Syslog::LOG_MASK(-2**31 - 1) }
check_raises("Syslog::Macros#LOG_MASK bignum", RangeError, "bignum too big to convert into 'long'") { Syslog::LOG_MASK(2**64) }
check_raises("Syslog::Macros#LOG_MASK float range", RangeError, "float 1e+20 out of range of integer") { Syslog::LOG_MASK(1e20) }
check_raises("Syslog::Macros#LOG_MASK NaN", RangeError, "float NaN out of range of integer") { Syslog::LOG_MASK(Float::NAN) }
check_raises("Syslog::Macros#LOG_MASK no argument", ArgumentError, "wrong number of arguments (given 0, expected 1)") { Syslog::LOG_MASK() }
check_raises("Syslog::Macros#LOG_UPTO nil", TypeError, "no implicit conversion from nil to integer") { Syslog::LOG_UPTO(nil) }

module IncludesConstants
  include Syslog::Constants
end

class IncludesMacros
  include Syslog::Macros
end

check("Syslog::Macros.included extends the includer", 7) { IncludesMacros.LOG_UPTO(2) }
check("Syslog::Macros.included keeps the instance methods", 7) { IncludesMacros.new.LOG_UPTO(2) }
check("Syslog::Macros.included returns the module", Syslog::Macros) { Syslog::Macros.included(Object.new) }
check("Syslog::Constants.included extends the includer", 4) { IncludesConstants.LOG_MASK(2) }
check("Syslog::Constants.included gives the constants", 3) { IncludesConstants::LOG_ERR }
check("Syslog::Constants.included returns the module", Syslog::Constants) { Syslog::Constants.included(Object.new) }
check("Syslog.LOG_UPTO", 7) { Syslog.LOG_UPTO(2) }
check("Syslog.LOG_MASK", 4) { Syslog.LOG_MASK(2) }
check("Syslog::Constants.LOG_MASK", 4) { Syslog::Constants.LOG_MASK(2) }
check("Syslog::Constants.LOG_UPTO", 7) { Syslog::Constants.LOG_UPTO(2) }

check("Syslog.opened? initially", false) { Syslog.opened? }
check("Syslog.ident initially", nil) { Syslog.ident }
check("Syslog.options initially", nil) { Syslog.options }
check("Syslog.facility initially", nil) { Syslog.facility }
check("Syslog.mask initially", nil) { Syslog.mask }
check("Syslog.inspect initially", "<#Syslog: opened=false>") { Syslog.inspect }
check("Syslog.instance", true) { Syslog.instance.equal?(Syslog) }
check_raises("Syslog.close not opened", RuntimeError, "syslog not opened") { Syslog.close }
check_raises("Syslog.reopen not opened", RuntimeError, "syslog not opened") { Syslog.reopen("x") }
check_raises("Syslog.open! not opened", RuntimeError, "syslog not opened") { Syslog.open!("x") }
check_raises("Syslog.log not opened", RuntimeError, "must open syslog before write") { Syslog.log(Syslog::LOG_ERR, "x") }
check_raises("Syslog.err not opened", RuntimeError, "must open syslog before write") { Syslog.err("x") }
check_raises("Syslog.err without a message", ArgumentError, "no log message supplied") { Syslog.err }
check_raises("Syslog.mask= not opened", RuntimeError, "must open syslog before setting log mask") { Syslog.mask = 1 }
check_raises("Syslog.log with one argument", ArgumentError, "wrong number of arguments (given 1, expected 2+)") { Syslog.log(1) }
check_raises("Syslog.log without arguments", ArgumentError, "wrong number of arguments (given 0, expected 2+)") { Syslog.log }
check_raises("Syslog.log string priority", TypeError, "type mismatch: String given") { Syslog.log("1", "x") }
check_raises("Syslog.log float priority", TypeError, "type mismatch: Float given") { Syslog.log(1.0, "x") }
check_raises("Syslog.log nil priority", TypeError, "type mismatch: NilClass given") { Syslog.log(nil, "x") }
check_raises("Syslog.log bignum priority", TypeError, "type mismatch: Integer given") { Syslog.log(2**62, "x") }
check_raises("Syslog.open four arguments", ArgumentError, "wrong number of arguments (given 4, expected 0..3)") { Syslog.open(1, 2, 3, 4) }
check_raises("Syslog.open integer ident", TypeError, "no implicit conversion of Integer into String") { Syslog.open(1) }
check_raises("Syslog.open ident with a null byte", ArgumentError, "string contains null byte") { Syslog.open("a\0b") }
check_raises("Syslog.open string options", TypeError, "no implicit conversion of String into Integer") { Syslog.open("a", "1") }
check_raises("Syslog.open string facility", TypeError, "no implicit conversion of String into Integer") { Syslog.open("a", 1, "1") }
check_raises("Syslog.open options out of range", RangeError, "integer 2147483648 too big to convert to 'int'") { Syslog.open("a", 2**31) }
check("Syslog.opened? after failed opens", false) { Syslog.opened? }

check("Syslog.open default arguments", [Syslog, true, $0, 3, 8, 255]) do
  r = Syslog.open
  s = [r, Syslog.opened?, Syslog.ident, Syslog.options, Syslog.facility, Syslog.mask]
  Syslog.close
  s
end
check("Syslog.open nil arguments", [$0, 3, 8]) do
  Syslog.open(nil, nil, nil)
  s = [Syslog.ident, Syslog.options, Syslog.facility]
  Syslog.close
  s
end
check("Syslog.open given arguments", [Syslog, "polyfill-test", 33, 152, 255]) do
  r = Syslog.open("polyfill-test", Syslog::LOG_PID | Syslog::LOG_PERROR, Syslog::LOG_LOCAL3)
  s = [r, Syslog.ident, Syslog.options, Syslog.facility, Syslog.mask]
  Syslog.close
  s
end
check("Syslog.open float arguments", ["a", 1, 2]) do
  Syslog.open("a", 1.5, 2.5)
  s = [Syslog.ident, Syslog.options, Syslog.facility]
  Syslog.close
  s
end
check("Syslog.ident returns a copy", ["polyfill-test", false]) do
  Syslog.open("polyfill-test", 0, Syslog::LOG_USER)
  a = Syslog.ident
  a << "x"
  s = [Syslog.ident, Syslog.ident.equal?(Syslog.ident)]
  Syslog.close
  s
end
check("Syslog.inspect opened", "<#Syslog: opened=true, ident=\"d\", options=5, facility=16, mask=255>") do
  Syslog.open("d", 5, 16)
  s = Syslog.inspect
  Syslog.close
  s
end
check("Syslog.open while open", [RuntimeError, "syslog already open"]) do
  Syslog.open("a")
  begin
    Syslog.open("b")
  rescue => e
    [e.class, e.message]
  ensure
    Syslog.close
  end
end
check("Syslog.open checks open before arguments", [RuntimeError, "syslog already open"]) do
  Syslog.open("a")
  begin
    Syslog.open(1, 2, 3, 4)
  rescue => e
    [e.class, e.message]
  ensure
    Syslog.close
  end
end
check("Syslog.open with a block", [Syslog, [true, true, "blk"], false]) do
  seen = nil
  r = Syslog.open("blk", 1, 8) { |s| seen = [s.equal?(Syslog), Syslog.opened?, Syslog.ident] }
  [r, seen, Syslog.opened?]
end
check("Syslog.open block raising", [RuntimeError, "boom", false]) do
  begin
    Syslog.open("blk") { raise "boom" }
  rescue => e
    [e.class, e.message, Syslog.opened?]
  end
end
check("Syslog.open block closing itself", [RuntimeError, "syslog not opened", false]) do
  begin
    Syslog.open("blk") { Syslog.close }
  rescue => e
    [e.class, e.message, Syslog.opened?]
  end
end
check("Syslog.open block break", [5, false]) do
  r = Syslog.open("blk") { break 5 }
  [r, Syslog.opened?]
end
check("Syslog.reopen", [Syslog, "e", 3, 8, 255]) do
  Syslog.open("a", 5, 16)
  r = Syslog.reopen("e")
  s = [r, Syslog.ident, Syslog.options, Syslog.facility, Syslog.mask]
  Syslog.close
  s
end
check("Syslog.reopen without arguments", [$0, 3, 8]) do
  Syslog.open("a", 5, 16)
  Syslog.reopen
  s = [Syslog.ident, Syslog.options, Syslog.facility]
  Syslog.close
  s
end
check("Syslog.reopen with a block", [Syslog, false]) do
  Syslog.open("a")
  r = Syslog.reopen("blk") { 1 }
  [r, Syslog.opened?]
end
check("Syslog.open!", [Syslog, "d", 5, 16]) do
  Syslog.open("a")
  r = Syslog.open!("d", 5, 16)
  s = [r, Syslog.ident, Syslog.options, Syslog.facility]
  Syslog.close
  s
end
check("Syslog.open! with a block", [Syslog, false]) do
  Syslog.open("a")
  r = Syslog.open!("blk") { 1 }
  [r, Syslog.opened?]
end
check("Syslog.close", [nil, false, nil, nil, nil, nil]) do
  Syslog.open("a")
  r = Syslog.close
  [r, Syslog.opened?, Syslog.ident, Syslog.options, Syslog.facility, Syslog.mask]
end
check("Syslog.mask=", [5.7, 5, 0, 0, 511, 511]) do
  Syslog.open("a", 0, Syslog::LOG_USER)
  a = (Syslog.mask = 5.7)
  b = Syslog.mask
  c = (Syslog.mask = 0)
  d = Syslog.mask
  e = (Syslog.mask = 0x1ff)
  f = Syslog.mask
  Syslog.close
  [a, b, c, d, e, f].then { |l| [l[0], l[1], l[2], l[3], l[4], l[5]] }
end
check("Syslog.mask after close and open", 255) do
  Syslog.open("a")
  Syslog.mask = Syslog::LOG_UPTO(Syslog::LOG_ERR)
  Syslog.close
  Syslog.open("a")
  m = Syslog.mask
  Syslog.close
  m
end
check_raises("Syslog.mask= nil", TypeError, "no implicit conversion from nil to integer") do
  Syslog.open("a")
  begin
    Syslog.mask = nil
  ensure
    Syslog.close
  end
end
check_raises("Syslog.mask= string", TypeError, "no implicit conversion of String into Integer") do
  Syslog.open("a")
  begin
    Syslog.mask = "1"
  ensure
    Syslog.close
  end
end
check_raises("Syslog.err without a message opened", ArgumentError, "no log message supplied") do
  Syslog.open("a")
  begin
    Syslog.err
  ensure
    Syslog.close
  end
end
check_raises("Syslog.log too few format arguments", ArgumentError, "too few arguments") do
  Syslog.open("a")
  begin
    Syslog.err("%s %s", "a")
  ensure
    Syslog.close
  end
end
check_raises("Syslog.log integer format", TypeError, "no implicit conversion of Integer into String") do
  Syslog.open("a")
  begin
    Syslog.err(5)
  ensure
    Syslog.close
  end
end
check_raises("Syslog.log nil format", TypeError, "no implicit conversion of nil into String") do
  Syslog.open("a")
  begin
    Syslog.err(nil)
  ensure
    Syslog.close
  end
end

def decode_json_string(text, start)
  out = +""
  i = start
  while (c = text[i]) != "\""
    if c == "\\"
      i += 1
      d = text[i]
      case d
      when "n" then out << "\n"
      when "t" then out << "\t"
      else out << d
      end
    else
      out << c
    end
    i += 1
  end
  out
end

def delivered(marker, count)
  rows = []
  12.times do
    out = `/usr/bin/log show --last 5m --info --debug --style ndjson --predicate 'eventMessage CONTAINS "#{marker}"' 2>/dev/null`
    rows = out.lines.filter_map do |line|
      i = line.index("\"messageType\":\"")
      j = line.index("\"eventMessage\":\"")
      next unless i && j
      type = line[i + 15, 20][/\A[A-Za-z]+/]
      text = decode_json_string(line, j + 16).gsub(marker, "<m>")
      next if text.start_with?("log run noninteractively")
      [type, text.sub(/x{50,}/) { |run| "x*#{run.size}" }]
    end
    break if rows.size >= count
    sleep 2
  end
  rows
end

marker = format("polyfill-syslog-%07d-%013d", Process.pid, (Time.now.to_f * 1000).to_i)

Syslog.open("polyfill-test", Syslog::LOG_PID, Syslog::LOG_LOCAL3)
check("Syslog.emerg returns the module", Syslog) { Syslog.emerg("#{marker} 00 %s", "emerg") }
check("Syslog.alert returns the module", Syslog) { Syslog.alert("#{marker} 01 %s", "alert") }
check("Syslog.crit returns the module", Syslog) { Syslog.crit("#{marker} 02 %s", "crit") }
check("Syslog.err returns the module", Syslog) { Syslog.err("#{marker} 03 %s", "err") }
check("Syslog.warning returns the module", Syslog) { Syslog.warning("#{marker} 04 %s", "warning") }
check("Syslog.notice returns the module", Syslog) { Syslog.notice("#{marker} 05 %s", "notice") }
check("Syslog.info returns the module", Syslog) { Syslog.info("#{marker} 06 %s", "info") }
check("Syslog.debug returns the module", Syslog) { Syslog.debug("#{marker} 07 %s", "debug") }
check("Syslog.log returns the module", Syslog) { Syslog.log(Syslog::LOG_ERR, "#{marker} 08 log %d%% %05.1f %-4s|", 50, 2.5, "ab") }
check("Syslog.log with a facility in the priority", Syslog) { Syslog.log(Syslog::LOG_LOCAL5 | Syslog::LOG_WARNING, "#{marker} 09 facility") }
check("Syslog.err with a newline", Syslog) { Syslog.err("#{marker} 10 two\nlines") }
check("Syslog.err with quotes", Syslog) { Syslog.err("#{marker} 11 it's \"q\" $HOME `date` \\ back") }
check("Syslog.err with multibyte text", Syslog) { Syslog.err("#{marker} 12 日本語 é") }
check("Syslog.err with a percent in an argument", Syslog) { Syslog.err("#{marker} 13 %s", "100% %s") }
check("Syslog.err with a long message", Syslog) { Syslog.err("#{marker} 14 " + "x" * 3000) }
check("Syslog.err starting with a dash", Syslog) { Syslog.err("-dash #{marker} 15") }
check("Syslog.err with a trailing newline", Syslog) { Syslog.err("#{marker} 16 trail\n") }
check("Syslog.err with a null byte", Syslog) { Syslog.err("#{marker} 17 before\0after") }
check("Syslog.err with an empty message", Syslog) { Syslog.err("") }
check("Syslog.mask= does not filter", Syslog) do
  Syslog.mask = Syslog::LOG_MASK(Syslog::LOG_CRIT)
  Syslog.err("#{marker} 18 under a crit-only mask")
end
Syslog.mask = Syslog::LOG_UPTO(Syslog::LOG_DEBUG)
Syslog.close

logger = Syslog::Logger.new("polyfill-logger", Syslog::LOG_LOCAL3)
check("Syslog::Logger::VERSION", "2.1.0") { Syslog::Logger::VERSION }
check("Syslog::Logger::LEVEL_MAP", {5 => 1, 4 => 3, 3 => 4, 2 => 5, 1 => 6, 0 => 7}) { Syslog::Logger::LEVEL_MAP }
check("Syslog::Logger#facility", Syslog::LOG_LOCAL3) { logger.facility }
check("Syslog::Logger opens syslog", true) { Syslog.opened? }
check("Syslog::Logger.syslog", Syslog) { Syslog::Logger.syslog }
check("Syslog::Logger#info", true) { logger.info("#{marker} 20 logger info") }
check("Syslog::Logger#warn", true) { logger.warn("#{marker} 21 logger warn") }
check("Syslog::Logger#error", true) { logger.error("#{marker} 22 logger error") }
check("Syslog::Logger#fatal", true) { logger.fatal("#{marker} 23 logger fatal") }
check("Syslog::Logger#unknown", true) { logger.unknown("#{marker} 24 logger unknown") }
check("Syslog::Logger#debug with a block", true) { logger.debug { "#{marker} 25 logger debug" } }
check("Syslog::Logger#add", true) { logger.add(::Logger::INFO, "#{marker} 26 logger add") }
logger.level = ::Logger::ERROR
check("Syslog::Logger#level=", false) { logger.info?  }
check("Syslog::Logger#info below the level", true) { logger.info("#{marker} 27 logger below level") }
logger.level = ::Logger::DEBUG
logger.formatter = proc { |severity, _time, _progname, msg| "#{severity}: #{msg}" }
check("Syslog::Logger#formatter=", true) { logger.info("#{marker} 28 logger formatter") }

rows = delivered(marker, 25).sort_by { |r| r[1][/<m> (\d\d)/, 1].to_i }
check("Syslog.log delivered to the log", [
  ["Default", "<m> 00 emerg"],
  ["Default", "<m> 01 alert"],
  ["Default", "<m> 02 crit"],
  ["Default", "<m> 03 err"],
  ["Default", "<m> 04 warning"],
  ["Default", "<m> 05 notice"],
  ["Info", "<m> 06 info"],
  ["Default", "<m> 08 log 50% 002.5 ab  |"],
  ["Default", "<m> 09 facility"],
  ["Default", "<m> 10 two\nlines"],
  ["Default", "<m> 11 it's \"q\" $HOME `date` \\ back"],
  ["Default", "<m> 12 日本語 é"],
  ["Default", "<m> 13 100% %s"],
  ["Default", "<m> 14 x*974<…>"],
  ["Default", "-dash <m> 15"],
  ["Default", "<m> 16 trail"],
  ["Default", "<m> 17 before"],
  ["Default", "<m> 18 under a crit-only mask"],
  ["Info", "<m> 20 logger info"],
  ["Default", "<m> 21 logger warn"],
  ["Default", "<m> 22 logger error"],
  ["Default", "<m> 23 logger fatal"],
  ["Default", "<m> 24 logger unknown"],
  ["Info", "<m> 26 logger add"],
  ["Info", "1: <m> 28 logger formatter"]
]) { rows }

check_finish
