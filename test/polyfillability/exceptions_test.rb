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

check_finish
