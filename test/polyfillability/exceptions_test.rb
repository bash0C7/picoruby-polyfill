require_relative "check"

GRID = <<END_GRID
ArgumentError < StandardError
ClosedQueueError < StopIteration
EOFError < IOError
Encoding::CompatibilityError < EncodingError
Encoding::ConverterNotFoundError < EncodingError
Encoding::InvalidByteSequenceError < EncodingError
Encoding::UndefinedConversionError < EncodingError
EncodingError < StandardError
Errno::E2BIG < SystemCallError
Errno::EACCES < SystemCallError
Errno::EADDRINUSE < SystemCallError
Errno::EADDRNOTAVAIL < SystemCallError
Errno::EADV < SystemCallError
Errno::EAFNOSUPPORT < SystemCallError
Errno::EAGAIN < SystemCallError
Errno::EALREADY < SystemCallError
Errno::EAUTH < SystemCallError
Errno::EBADARCH < SystemCallError
Errno::EBADE < SystemCallError
Errno::EBADEXEC < SystemCallError
Errno::EBADF < SystemCallError
Errno::EBADFD < SystemCallError
Errno::EBADMACHO < SystemCallError
Errno::EBADMSG < SystemCallError
Errno::EBADR < SystemCallError
Errno::EBADRPC < SystemCallError
Errno::EBADRQC < SystemCallError
Errno::EBADSLT < SystemCallError
Errno::EBFONT < SystemCallError
Errno::EBUSY < SystemCallError
Errno::ECANCELED < SystemCallError
Errno::ECAPMODE < SystemCallError
Errno::ECHILD < SystemCallError
Errno::ECHRNG < SystemCallError
Errno::ECOMM < SystemCallError
Errno::ECONNABORTED < SystemCallError
Errno::ECONNREFUSED < SystemCallError
Errno::ECONNRESET < SystemCallError
Errno::EDEADLK < SystemCallError
Errno::EDEADLOCK < SystemCallError
Errno::EDESTADDRREQ < SystemCallError
Errno::EDEVERR < SystemCallError
Errno::EDOM < SystemCallError
Errno::EDOOFUS < SystemCallError
Errno::EDOTDOT < SystemCallError
Errno::EDQUOT < SystemCallError
Errno::EEXIST < SystemCallError
Errno::EFAULT < SystemCallError
Errno::EFBIG < SystemCallError
Errno::EFTYPE < SystemCallError
Errno::EHOSTDOWN < SystemCallError
Errno::EHOSTUNREACH < SystemCallError
Errno::EHWPOISON < SystemCallError
Errno::EIDRM < SystemCallError
Errno::EILSEQ < SystemCallError
Errno::EINPROGRESS < SystemCallError
Errno::EINTR < SystemCallError
Errno::EINVAL < SystemCallError
Errno::EIO < SystemCallError
Errno::EIPSEC < SystemCallError
Errno::EISCONN < SystemCallError
Errno::EISDIR < SystemCallError
Errno::EISNAM < SystemCallError
Errno::EKEYEXPIRED < SystemCallError
Errno::EKEYREJECTED < SystemCallError
Errno::EKEYREVOKED < SystemCallError
Errno::EL2HLT < SystemCallError
Errno::EL2NSYNC < SystemCallError
Errno::EL3HLT < SystemCallError
Errno::EL3RST < SystemCallError
Errno::ELAST < SystemCallError
Errno::ELIBACC < SystemCallError
Errno::ELIBBAD < SystemCallError
Errno::ELIBEXEC < SystemCallError
Errno::ELIBMAX < SystemCallError
Errno::ELIBSCN < SystemCallError
Errno::ELNRNG < SystemCallError
Errno::ELOOP < SystemCallError
Errno::EMEDIUMTYPE < SystemCallError
Errno::EMFILE < SystemCallError
Errno::EMLINK < SystemCallError
Errno::EMSGSIZE < SystemCallError
Errno::EMULTIHOP < SystemCallError
Errno::ENAMETOOLONG < SystemCallError
Errno::ENAVAIL < SystemCallError
Errno::ENEEDAUTH < SystemCallError
Errno::ENETDOWN < SystemCallError
Errno::ENETRESET < SystemCallError
Errno::ENETUNREACH < SystemCallError
Errno::ENFILE < SystemCallError
Errno::ENOANO < SystemCallError
Errno::ENOATTR < SystemCallError
Errno::ENOBUFS < SystemCallError
Errno::ENOCSI < SystemCallError
Errno::ENODATA < SystemCallError
Errno::ENODEV < SystemCallError
Errno::ENOENT < SystemCallError
Errno::ENOEXEC < SystemCallError
Errno::ENOKEY < SystemCallError
Errno::ENOLCK < SystemCallError
Errno::ENOLINK < SystemCallError
Errno::ENOMEDIUM < SystemCallError
Errno::ENOMEM < SystemCallError
Errno::ENOMSG < SystemCallError
Errno::ENONET < SystemCallError
Errno::ENOPKG < SystemCallError
Errno::ENOPOLICY < SystemCallError
Errno::ENOPROTOOPT < SystemCallError
Errno::ENOSPC < SystemCallError
Errno::ENOSR < SystemCallError
Errno::ENOSTR < SystemCallError
Errno::ENOSYS < SystemCallError
Errno::ENOTBLK < SystemCallError
Errno::ENOTCAPABLE < SystemCallError
Errno::ENOTCONN < SystemCallError
Errno::ENOTDIR < SystemCallError
Errno::ENOTEMPTY < SystemCallError
Errno::ENOTNAM < SystemCallError
Errno::ENOTRECOVERABLE < SystemCallError
Errno::ENOTSOCK < SystemCallError
Errno::ENOTSUP < SystemCallError
Errno::ENOTTY < SystemCallError
Errno::ENOTUNIQ < SystemCallError
Errno::ENXIO < SystemCallError
Errno::EOPNOTSUPP < SystemCallError
Errno::EOVERFLOW < SystemCallError
Errno::EOWNERDEAD < SystemCallError
Errno::EPERM < SystemCallError
Errno::EPFNOSUPPORT < SystemCallError
Errno::EPIPE < SystemCallError
Errno::EPROCLIM < SystemCallError
Errno::EPROCUNAVAIL < SystemCallError
Errno::EPROGMISMATCH < SystemCallError
Errno::EPROGUNAVAIL < SystemCallError
Errno::EPROTO < SystemCallError
Errno::EPROTONOSUPPORT < SystemCallError
Errno::EPROTOTYPE < SystemCallError
Errno::EPWROFF < SystemCallError
Errno::EQFULL < SystemCallError
Errno::ERANGE < SystemCallError
Errno::EREMCHG < SystemCallError
Errno::EREMOTE < SystemCallError
Errno::EREMOTEIO < SystemCallError
Errno::ERESTART < SystemCallError
Errno::ERFKILL < SystemCallError
Errno::EROFS < SystemCallError
Errno::ERPCMISMATCH < SystemCallError
Errno::ESHLIBVERS < SystemCallError
Errno::ESHUTDOWN < SystemCallError
Errno::ESOCKTNOSUPPORT < SystemCallError
Errno::ESPIPE < SystemCallError
Errno::ESRCH < SystemCallError
Errno::ESRMNT < SystemCallError
Errno::ESTALE < SystemCallError
Errno::ESTRPIPE < SystemCallError
Errno::ETIME < SystemCallError
Errno::ETIMEDOUT < SystemCallError
Errno::ETOOMANYREFS < SystemCallError
Errno::ETXTBSY < SystemCallError
Errno::EUCLEAN < SystemCallError
Errno::EUNATCH < SystemCallError
Errno::EUSERS < SystemCallError
Errno::EWOULDBLOCK < SystemCallError
Errno::EXDEV < SystemCallError
Errno::EXFULL < SystemCallError
Errno::NOERROR < SystemCallError
Exception < Object
FiberError < StandardError
FloatDomainError < RangeError
FrozenError < RuntimeError
IO::EAGAINWaitReadable < Errno::EAGAIN
IO::EAGAINWaitWritable < Errno::EAGAIN
IO::EINPROGRESSWaitReadable < Errno::EINPROGRESS
IO::EINPROGRESSWaitWritable < Errno::EINPROGRESS
IO::EWOULDBLOCKWaitReadable < Errno::EAGAIN
IO::EWOULDBLOCKWaitWritable < Errno::EAGAIN
IO::TimeoutError < IOError
IOError < StandardError
IndexError < StandardError
Interrupt < SignalException
KeyError < IndexError
LocalJumpError < StandardError
Math::DomainError < StandardError
NameError < StandardError
NoMatchingPatternError < StandardError
NoMatchingPatternKeyError < NoMatchingPatternError
NoMemoryError < Exception
NoMethodError < NameError
NotImplementedError < ScriptError
RangeError < StandardError
Regexp::TimeoutError < RegexpError
RegexpError < StandardError
RuntimeError < StandardError
ScriptError < Exception
SecurityError < Exception
SignalException < Exception
StandardError < Exception
StopIteration < IndexError
SyntaxError < ScriptError
SystemCallError < StandardError
SystemExit < Exception
SystemStackError < Exception
ThreadError < StandardError
TypeError < StandardError
UncaughtThrowError < ArgumentError
ZeroDivisionError < StandardError
END_GRID

def lookup(path)
  path.split("::").inject(Object) { |mod, name| mod.const_get(name) }
end

GRID.lines.each do |line|
  name, superclass = line.chomp.split(" < ")
  check(name, superclass) { lookup(name).superclass.to_s }
  next unless name.start_with?("Errno::")
  begin
    klass = lookup(name)
    puts "ok #{name} #{klass.name} #{klass::Errno}"
  rescue Exception => e
    puts "NG #{name} class and value: raised #{e.class}: #{e.message}"
    $check_failures += 1
  end
end

check("Errno::EWOULDBLOCK is Errno::EAGAIN", true) { Errno::EWOULDBLOCK.equal?(Errno::EAGAIN) }
check("Errno::EAGAIN rescues Errno::EWOULDBLOCK", "Errno::EAGAIN") do
  begin
    raise Errno::EWOULDBLOCK
  rescue Errno::EAGAIN => e
    e.class.name
  end
end
check("Errno::EAGAIN#errno", Errno::EAGAIN::Errno) { Errno::EAGAIN.new.errno }

{
  "IO::EAGAINWaitReadable" => ["IO::EAGAINWaitReadable", "IO::WaitReadable", "Errno::EAGAIN"],
  "IO::EAGAINWaitWritable" => ["IO::EAGAINWaitWritable", "IO::WaitWritable", "Errno::EAGAIN"],
  "IO::EINPROGRESSWaitReadable" => ["IO::EINPROGRESSWaitReadable", "IO::WaitReadable", "Errno::EINPROGRESS"],
  "IO::EINPROGRESSWaitWritable" => ["IO::EINPROGRESSWaitWritable", "IO::WaitWritable", "Errno::EINPROGRESS"]
}.each do |name, expected|
  check("#{name} ancestors", expected) { lookup(name).ancestors.take(3).map { |mod| mod.to_s } }
end
check("IO::EWOULDBLOCKWaitReadable is IO::EAGAINWaitReadable", true) do
  IO::EWOULDBLOCKWaitReadable.equal?(IO::EAGAINWaitReadable)
end
check("IO::EWOULDBLOCKWaitWritable is IO::EAGAINWaitWritable", true) do
  IO::EWOULDBLOCKWaitWritable.equal?(IO::EAGAINWaitWritable)
end
check("IO::WaitReadable is a module", ["Module", "Module"]) { [IO::WaitReadable.class.to_s, IO::WaitWritable.class.to_s] }
check("IO::EAGAINWaitReadable#errno", Errno::EAGAIN::Errno) { IO::EAGAINWaitReadable.new.errno }
check("IO::EAGAINWaitWritable#errno", Errno::EAGAIN::Errno) { IO::EAGAINWaitWritable.new.errno }
check("IO::EINPROGRESSWaitReadable#errno", Errno::EINPROGRESS::Errno) { IO::EINPROGRESSWaitReadable.new.errno }
check("IO::EINPROGRESSWaitWritable#errno", Errno::EINPROGRESS::Errno) { IO::EINPROGRESSWaitWritable.new.errno }
check("IO::EAGAINWaitReadable is a IO::WaitReadable", [true, false]) do
  error = IO::EAGAINWaitReadable.new
  [IO::WaitReadable === error, IO::WaitWritable === error]
end
check("IO::EAGAINWaitReadable rescued as Errno::EAGAIN", "IO::EAGAINWaitReadable") do
  begin
    raise IO::EAGAINWaitReadable
  rescue Errno::EAGAIN => e
    e.class.to_s
  end
end

check("SecurityError message", "SecurityError") { SecurityError.new.message }
check("SecurityError rescued as Exception", "denied") do
  begin
    raise SecurityError, "denied"
  rescue Exception => e
    e.message
  end
end
check("SecurityError is not a StandardError", false) { SecurityError.new.is_a?(StandardError) }
check("Regexp::TimeoutError message", "slow") { Regexp::TimeoutError.new("slow").message }
check("Regexp::TimeoutError rescued as RegexpError", "Regexp::TimeoutError") do
  begin
    raise Regexp::TimeoutError, "slow"
  rescue RegexpError => e
    e.class.to_s
  end
end
check("IO::TimeoutError message", "IO::TimeoutError") { IO::TimeoutError.new.message }
check("IO::TimeoutError rescued as IOError", "IO::TimeoutError") do
  begin
    raise IO::TimeoutError, "slow"
  rescue IOError => e
    e.class.to_s
  end
end

check("NoMatchingPatternKeyError message", "NoMatchingPatternKeyError") { NoMatchingPatternKeyError.new.message }
check("NoMatchingPatternKeyError with message", "missing") { NoMatchingPatternKeyError.new("missing").message }
check("NoMatchingPatternKeyError with nil message", "NoMatchingPatternKeyError") do
  NoMatchingPatternKeyError.new(nil, matchee: 1, key: 2).message
end
check("NoMatchingPatternKeyError#matchee", {a: 1}) { NoMatchingPatternKeyError.new("m", matchee: {a: 1}, key: :b).matchee }
check("NoMatchingPatternKeyError#key", :b) { NoMatchingPatternKeyError.new("m", matchee: {a: 1}, key: :b).key }
check("NoMatchingPatternKeyError#matchee holds nil", nil) { NoMatchingPatternKeyError.new(matchee: nil, key: nil).matchee }
check("NoMatchingPatternKeyError#key holds nil", nil) { NoMatchingPatternKeyError.new(matchee: nil, key: nil).key }
check_raises("NoMatchingPatternKeyError#matchee unset", ArgumentError, "no matchee is available") do
  NoMatchingPatternKeyError.new.matchee
end
check_raises("NoMatchingPatternKeyError#key unset", ArgumentError, "no key is available") do
  NoMatchingPatternKeyError.new.key
end
check("NoMatchingPatternKeyError#key with only key", :k) { NoMatchingPatternKeyError.new("x", key: :k).key }
check_raises("NoMatchingPatternKeyError#matchee with only key", ArgumentError, "no matchee is available") do
  NoMatchingPatternKeyError.new("x", key: :k).matchee
end
check_raises("NoMatchingPatternKeyError#key with only matchee", ArgumentError, "no key is available") do
  NoMatchingPatternKeyError.new("x", matchee: 1).key
end
check_raises("NoMatchingPatternKeyError.new with two positional arguments", ArgumentError) do
  NoMatchingPatternKeyError.new("a", "b")
end
check("NoMatchingPatternKeyError rescued as NoMatchingPatternError", "NoMatchingPatternKeyError") do
  begin
    raise NoMatchingPatternKeyError.new("m", matchee: 1, key: 2)
  rescue NoMatchingPatternError => e
    e.class.to_s
  end
end

def exc(klass, message, trace)
  e = message.nil? ? klass.new : klass.new(message)
  e.set_backtrace(trace) if trace
  e
end

def anon(text)
  text.gsub(/#<Class:[^>]*>/, "ANON")
end

class ExceptionConvertible
  def exception
    RuntimeError.new("E")
  end
end

class ExceptionSub < RuntimeError
end

TRACE = ["a.rb:1:in 'x'", "b.rb:2:in 'y'"]

check("Exception#== with the same object", true) { e = exc(RuntimeError, "E", ["a:1"]); e == e }
check("Exception#== with equal parts", true) { exc(RuntimeError, "E", ["a:1"]) == exc(RuntimeError, "E", ["a:1"]) }
check("Exception#== with another message", false) { exc(RuntimeError, "E", ["a:1"]) == exc(RuntimeError, "F", ["a:1"]) }
check("Exception#== with another backtrace", false) { exc(RuntimeError, "E", ["a:1"]) == exc(RuntimeError, "E", ["a:2"]) }
check("Exception#== with another class", false) { exc(RuntimeError, "E", ["a:1"]) == exc(StandardError, "E", ["a:1"]) }
check("Exception#== with a subclass", false) { exc(RuntimeError, "E", nil) == exc(ExceptionSub, "E", nil) }
check("Exception#== with a string", false) { exc(RuntimeError, "E", ["a:1"]) == "E" }
check("Exception#== with nil", false) { exc(RuntimeError, "E", ["a:1"]) == nil }
check("Exception#== without backtraces", true) { exc(RuntimeError, "E", nil) == exc(RuntimeError, "E", nil) }
check("Exception#== with a raised exception and itself", true) do
  e = begin
    raise "E"
  rescue => x
    x
  end
  e == e && e == e.dup
end
check("Exception#== with the same exception raised twice", true) do
  e = RuntimeError.new("E")
  first = begin
    raise e
  rescue => x
    x
  end
  e == first
end
check("Exception#== with an object that converts by #exception", true) { exc(RuntimeError, "E", nil) == ExceptionConvertible.new }
check("Exception#== with default messages", true) { exc(RuntimeError, nil, nil) == exc(RuntimeError, nil, nil) }
check("Exception#!= with equal parts", false) { exc(RuntimeError, "E", nil) != exc(RuntimeError, "E", nil) }
check("Exception#== is owned by Exception", "Exception") { RuntimeError.new("E").method(:==).owner.to_s }
check("Exception#== compares a raised exception with a rebuilt one", true) do
  raised = begin
    raise RuntimeError, "E", ["a:1"]
  rescue => x
    x
  end
  raised == exc(RuntimeError, "E", ["a:1"])
end

check("Exception#message calls #to_s", "tos") do
  klass = Class.new(StandardError) { def to_s; "tos"; end }
  klass.new("x").message
end
check("Exception#message with a raised exception", "y") do
  begin
    raise "y"
  rescue => e
    e.message
  end
end
check("Exception#message with the default message", "ArgumentError") { ArgumentError.new.message }
check("Exception#inspect with a message", "#<RuntimeError: m>") { RuntimeError.new("m").inspect }
check("Exception#inspect with an empty message", "RuntimeError") { RuntimeError.new("").inspect }
check("Exception#inspect with the default message", "#<RuntimeError: RuntimeError>") { RuntimeError.new.inspect }
check("Exception#inspect with a multi-line message", "#<RuntimeError:\"a\\nb\">") { RuntimeError.new("a\nb").inspect }
check("Exception#inspect calls #to_s", "#<ExceptionToS: tos>") do
  Object.const_set(:ExceptionToS, Class.new(StandardError) { def to_s; "tos"; end })
  ExceptionToS.new("x").inspect
end
check("Exception#inspect with a namespaced class", "#<Encoding::CompatibilityError: ns>") { Encoding::CompatibilityError.new("ns").inspect }

check("Exception#detailed_message", "msg (RuntimeError)") { exc(RuntimeError, "msg", nil).detailed_message }
check("Exception#detailed_message with highlight false", "msg (RuntimeError)") { exc(RuntimeError, "msg", nil).detailed_message(highlight: false) }
check("Exception#detailed_message with highlight true", "\e[1mmsg (\e[1;4mRuntimeError\e[m\e[1m)\e[m") { exc(RuntimeError, "msg", nil).detailed_message(highlight: true) }
check("Exception#detailed_message with highlight nil", "msg (RuntimeError)") { exc(RuntimeError, "msg", nil).detailed_message(highlight: nil) }
check_raises("Exception#detailed_message with a non-boolean highlight", ArgumentError, "expected true or false as highlight: 1") { exc(RuntimeError, "msg", nil).detailed_message(highlight: 1) }
check("Exception#detailed_message with an unknown keyword", "msg (RuntimeError)") { exc(RuntimeError, "msg", nil).detailed_message(foo: 1) }
check_raises("Exception#detailed_message with a positional argument", ArgumentError) { exc(RuntimeError, "msg", nil).detailed_message(true) }
check("Exception#detailed_message with an empty RuntimeError message", "unhandled exception") { exc(RuntimeError, "", nil).detailed_message }
check("Exception#detailed_message with an empty message", "ArgumentError") { exc(ArgumentError, "", nil).detailed_message }
check("Exception#detailed_message with the default message", "ArgumentError (ArgumentError)") { exc(ArgumentError, nil, nil).detailed_message }
check("Exception#detailed_message with an empty message highlighted", "\e[1;4mArgumentError\e[m") { exc(ArgumentError, "", nil).detailed_message(highlight: true) }
check("Exception#detailed_message with an empty RuntimeError message highlighted", "\e[1;4munhandled exception\e[m") { exc(RuntimeError, "", nil).detailed_message(highlight: true) }
check("Exception#detailed_message with a multi-line message", "line1 (RuntimeError)\nline2\nline3") { exc(RuntimeError, "line1\nline2\nline3", nil).detailed_message }
check("Exception#detailed_message with a multi-line message highlighted", "\e[1mline1 (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n\e[1mline2\e[m\n\e[1mline3\e[m") do
  exc(RuntimeError, "line1\nline2\nline3", nil).detailed_message(highlight: true)
end
check("Exception#detailed_message with a trailing newline", "line1 (RuntimeError)") { exc(RuntimeError, "line1\n", nil).detailed_message }
check("Exception#detailed_message with a trailing newline highlighted", "\e[1mline1 (\e[1;4mRuntimeError\e[m\e[1m)\e[m") { exc(RuntimeError, "line1\n", nil).detailed_message(highlight: true) }
check("Exception#detailed_message with blank lines highlighted", "\e[1ma (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n\n\e[1mb\e[m\n\n\n\e[1mc\e[m") do
  exc(RuntimeError, "a\n\nb\n\n\nc", nil).detailed_message(highlight: true)
end
check("Exception#detailed_message with a leading newline", " (RuntimeError)\nrest") { exc(RuntimeError, "\nrest", nil).detailed_message }
check("Exception#detailed_message with a leading newline highlighted", "\e[1m (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n\e[1mrest\e[m") { exc(RuntimeError, "\nrest", nil).detailed_message(highlight: true) }
check("Exception#detailed_message with an anonymous class", "anon") { exc(Class.new(StandardError), "anon", nil).detailed_message }
check("Exception#detailed_message with an anonymous class and an empty message", "ANON") { anon(exc(Class.new(StandardError), "", nil).detailed_message) }
check("Exception#detailed_message with an anonymous class highlighted", "\e[1manon") { exc(Class.new(StandardError), "anon", nil).detailed_message(highlight: true) }
check("Exception#detailed_message with a namespaced class", "ns (Encoding::CompatibilityError)") { exc(Encoding::CompatibilityError, "ns", nil).detailed_message }
check("Exception#detailed_message uses #message", "overridden") do
  klass = Class.new(StandardError) { def message; "overridden"; end }
  klass.new("x").detailed_message
end
check("Exception#detailed_message uses #to_s", "tos") do
  klass = Class.new(StandardError) { def to_s; "tos"; end }
  klass.new("x").detailed_message
end
check("Exception#detailed_message with a nil message", "ANON") do
  klass = Class.new(StandardError) { def message; nil; end }
  anon(klass.new("x").detailed_message)
end
check("Exception#detailed_message with a non-string message", "ANON") do
  klass = Class.new(StandardError) { def message; 42; end }
  anon(klass.new("x").detailed_message)
end
check("Exception#detailed_message is owned by Exception", "Exception") { RuntimeError.new("E").method(:detailed_message).owner.to_s }

check("Exception#full_message", "a.rb:1:in 'x': msg (RuntimeError)\n\tfrom b.rb:2:in 'y'\n") { exc(RuntimeError, "msg", TRACE).full_message(highlight: false) }
check("Exception#full_message with order top", "a.rb:1:in 'x': msg (RuntimeError)\n\tfrom b.rb:2:in 'y'\n") { exc(RuntimeError, "msg", TRACE).full_message(highlight: false, order: :top) }
check("Exception#full_message with order bottom", "Traceback (most recent call last):\n\t2: from c.rb:3\n\t1: from b.rb:2:in 'y'\na.rb:1:in 'x': msg (RuntimeError)\n") do
  exc(RuntimeError, "msg", TRACE + ["c.rb:3"]).full_message(highlight: false, order: :bottom)
end
check("Exception#full_message with order bottom and many frames", "Traceback (most recent call last):\n\t11: from f12.rb:12\n\t10: from f11.rb:11\n\t 9: from f10.rb:10\n\t 8: from f9.rb:9\n\t 7: from f8.rb:8\n\t 6: from f7.rb:7\n\t 5: from f6.rb:6\n\t 4: from f5.rb:5\n\t 3: from f4.rb:4\n\t 2: from f3.rb:3\n\t 1: from f2.rb:2\nf1.rb:1: m (RuntimeError)\n") do
  exc(RuntimeError, "m", (1..12).map { |i| "f#{i}.rb:#{i}" }).full_message(highlight: false, order: :bottom)
end
check("Exception#full_message with order bottom and one frame", "Traceback (most recent call last):\na:1: m (RuntimeError)\n") { exc(RuntimeError, "m", ["a:1"]).full_message(highlight: false, order: :bottom) }
check_raises("Exception#full_message with an unknown order", ArgumentError, "expected :top or :bottom as order: :sideways") { exc(RuntimeError, "msg", ["a.rb:1"]).full_message(highlight: false, order: :sideways) }
check("Exception#full_message with order nil", "a.rb:1: msg (RuntimeError)\n") { exc(RuntimeError, "msg", ["a.rb:1"]).full_message(highlight: false, order: nil) }
check_raises("Exception#full_message with a non-boolean highlight", ArgumentError, "expected true or false as highlight: 1") { exc(RuntimeError, "msg", ["a.rb:1"]).full_message(highlight: 1) }
check("Exception#full_message with highlight true", "a.rb:1:in 'x': \e[1mmsg (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n\tfrom b.rb:2:in 'y'\n") { exc(RuntimeError, "msg", TRACE).full_message(highlight: true) }
check("Exception#full_message with highlight true and order bottom", "\e[1mTraceback\e[m (most recent call last):\n\t1: from b.rb:2:in 'y'\na.rb:1:in 'x': \e[1mmsg (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n") do
  exc(RuntimeError, "msg", TRACE).full_message(highlight: true, order: :bottom)
end
check("Exception#full_message with the default highlight", [Exception.to_tty?, true]) do
  text = exc(RuntimeError, "msg", ["a.rb:1"]).full_message
  [text.include?("\e["), text == "a.rb:1: msg (RuntimeError)\n" || text == "a.rb:1: \e[1mmsg (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n"]
end
check("Exception#full_message with an empty RuntimeError message", "a.rb:1: unhandled exception\n") { exc(RuntimeError, "", ["a.rb:1"]).full_message(highlight: false) }
check("Exception#full_message with an empty message", "a.rb:1: ArgumentError\n") { exc(ArgumentError, "", ["a.rb:1"]).full_message(highlight: false) }
check("Exception#full_message with an empty message highlighted", "a.rb:1: \e[1;4mArgumentError\e[m\n") { exc(ArgumentError, "", ["a.rb:1"]).full_message(highlight: true) }
check("Exception#full_message with a multi-line message", "a.rb:1: l1 (RuntimeError)\nl2\n\tfrom b.rb:2\n") { exc(RuntimeError, "l1\nl2", ["a.rb:1", "b.rb:2"]).full_message(highlight: false) }
check("Exception#full_message with a multi-line message highlighted", "a.rb:1: \e[1ml1 (\e[1;4mRuntimeError\e[m\e[1m)\e[m\n\e[1ml2\e[m\n\tfrom b.rb:2\n") do
  exc(RuntimeError, "l1\nl2", ["a.rb:1", "b.rb:2"]).full_message(highlight: true)
end
check("Exception#full_message with an unknown keyword", "a.rb:1: msg (RuntimeError)\n") { exc(RuntimeError, "msg", ["a.rb:1"]).full_message(highlight: false, foo: 1) }
check_raises("Exception#full_message with a positional argument", ArgumentError) { exc(RuntimeError, "msg", ["a.rb:1"]).full_message(true) }
check("Exception#full_message with a cause", "o.rb:1:in 'z': outer (RuntimeError)\ni.rb:1:in 'x': inner (ArgumentError)\n\tfrom j.rb:2\n") do
  cause = exc(ArgumentError, "inner", ["i.rb:1:in 'x'", "j.rb:2"])
  e = begin
    raise RuntimeError, "outer", ["o.rb:1:in 'z'"], cause: cause
  rescue => x
    x
  end
  e.full_message(highlight: false)
end
check("Exception#full_message with a cause highlighted", "o.rb:1:in 'z': \e[1mouter (\e[1;4mRuntimeError\e[m\e[1m)\e[m\ni.rb:1:in 'x': \e[1minner (\e[1;4mArgumentError\e[m\e[1m)\e[m\n\tfrom j.rb:2\n") do
  cause = exc(ArgumentError, "inner", ["i.rb:1:in 'x'", "j.rb:2"])
  e = begin
    raise RuntimeError, "outer", ["o.rb:1:in 'z'"], cause: cause
  rescue => x
    x
  end
  e.full_message(highlight: true)
end
check("Exception#full_message with a cause and order bottom", "Traceback (most recent call last):\n\t1: from j.rb:2\ni.rb:1:in 'x': inner (ArgumentError)\no.rb:1:in 'z': outer (RuntimeError)\n") do
  cause = exc(ArgumentError, "inner", ["i.rb:1:in 'x'", "j.rb:2"])
  e = begin
    raise RuntimeError, "outer", ["o.rb:1:in 'z'"], cause: cause
  rescue => x
    x
  end
  e.full_message(highlight: false, order: :bottom)
end
check("Exception#full_message with a chain of causes", "o.rb:1: outer (RuntimeError)\nc1.rb:1: c1 (ArgumentError)\nc2.rb:1: c2 (TypeError)\n") do
  c2 = exc(TypeError, "c2", ["c2.rb:1"])
  c1 = begin
    raise ArgumentError, "c1", ["c1.rb:1"], cause: c2
  rescue => x
    x
  end
  e = begin
    raise RuntimeError, "outer", ["o.rb:1"], cause: c1
  rescue => x
    x
  end
  e.full_message(highlight: false)
end
check("Exception#full_message passes the other keywords to #detailed_message", "a.rb:1: DM(false,{foo: 1})\n") do
  klass = Class.new(StandardError) { def detailed_message(highlight: false, **opts); "DM(#{highlight},#{opts.inspect})"; end }
  e = klass.new("x")
  e.set_backtrace(["a.rb:1"])
  e.full_message(highlight: false, foo: 1)
end
check("Exception#full_message with a #detailed_message that returns nil", "ANON") do
  klass = Class.new(StandardError) { def detailed_message(**opts); nil; end }
  e = klass.new("x")
  e.set_backtrace(["a.rb:1"])
  anon(e.full_message(highlight: false).sub(/\Aa\.rb:1: /, "").chomp)
end
check("Exception#full_message with an overridden #message", "a.rb:1: msgo\n") do
  klass = Class.new(StandardError) { def message; "msgo"; end }
  e = klass.new("x")
  e.set_backtrace(["a.rb:1"])
  e.full_message(highlight: false)
end
check("Exception#full_message with a frame that holds a newline", "a:1: m (RuntimeError)\n\tfrom b\n:2\n") { exc(RuntimeError, "m", ["a:1", "b\n:2"]).full_message(highlight: false) }
check("Exception#full_message is owned by Exception", "Exception") { RuntimeError.new("E").method(:full_message).owner.to_s }
check("Exception.to_tty?", [true, true]) { [Exception.to_tty? == true || Exception.to_tty? == false, Exception.method(:to_tty?).owner.to_s.include?("Exception")] }

check("KeyError#receiver", {a: 1}) { KeyError.new("m", receiver: {a: 1}, key: :b).receiver }
check("KeyError#key", :b) { KeyError.new("m", receiver: {a: 1}, key: :b).key }
check("KeyError#receiver holds nil", nil) { KeyError.new("m", receiver: nil, key: nil).receiver }
check("KeyError#key holds nil", nil) { KeyError.new("m", receiver: nil, key: nil).key }
check_raises("KeyError#receiver unset", ArgumentError, "no receiver is available") { KeyError.new("m").receiver }
check_raises("KeyError#key unset", ArgumentError, "no key is available") { KeyError.new("m").key }
check("KeyError#key with only a key", :k) { KeyError.new("m", key: :k).key }
check_raises("KeyError#receiver with only a key", ArgumentError, "no receiver is available") { KeyError.new("m", key: :k).receiver }
check("SyntaxError#path", [nil, "a.rb"]) do
  error = SyntaxError.new("m")
  before = error.path
  error.instance_variable_set(:@path, "a.rb")
  [before, error.path]
end
check("KeyError message", "key not found") { KeyError.new("key not found").message }
check("KeyError default message", "KeyError") { KeyError.new.message }
check("KeyError raised with receiver and key", ["x", true]) do
  begin
    raise KeyError.new("x", receiver: ENV, key: "k")
  rescue KeyError => e
    [e.message, e.receiver.equal?(ENV)]
  end
end

check_finish
