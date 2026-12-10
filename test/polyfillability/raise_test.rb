require_relative "check"

class RaiseProbeError < StandardError
  def initialize(message = "default message")
    super
  end
end

class RaiseProbeSource
  def exception(*args)
    RuntimeError.new("from source #{args.inspect}")
  end
end

class RaiseProbeBadSource
  def exception(*args)
    "not an exception"
  end
end

def outcome
  yield
  "no raise"
rescue Exception => e
  [e.class.to_s, e.message, e.cause ? e.cause.message : nil]
end

def where
  yield
  "no raise"
rescue Exception => e
  e.backtrace.map { |line| line[/[^\/]+:\d+/] }.first
end

def trace
  yield
  "no raise"
rescue Exception => e
  e.backtrace
end

RAISING_METHOD_LINE = __LINE__ + 2
def raising_method
  raise "in method"
end

RAISING_CLASS_LINE = __LINE__ + 2
def raising_class_method
  raise RaiseProbeError, "in class form"
end

RAISING_CAUSE_LINE = __LINE__ + 2
def raising_with_cause
  raise ArgumentError, "with cause", cause: nil
end

NESTED_LINE = __LINE__ + 2
def nested_raise
  raising_method
end

check("Kernel#raise with a string",["RuntimeError", "m", nil]) { outcome { raise "m" } }
check("Kernel#raise with a class", ["RuntimeError", "RuntimeError", nil]) { outcome { raise RuntimeError } }
check("Kernel#raise with a class and a message", ["RuntimeError", "m", nil]) { outcome { raise RuntimeError, "m" } }
check("Kernel#raise with a class that has a default message", ["RaiseProbeError", "default message", nil]) { outcome { raise RaiseProbeError } }
check("Kernel#raise with a class that has a default message and a message", ["RaiseProbeError", "mm", nil]) { outcome { raise RaiseProbeError, "mm" } }
check("Kernel#raise with an exception", ["RuntimeError", "inst", nil]) { outcome { raise RuntimeError.new("inst") } }
check("Kernel#raise with an exception and a message", ["RuntimeError", "new", nil]) { outcome { raise RuntimeError.new("inst"), "new" } }
check("Kernel#raise with a message and an array backtrace", [["RuntimeError", "m", nil], ["a.rb:1", "b.rb:2"]]) do
  [outcome { raise RuntimeError, "m", ["a.rb:1", "b.rb:2"] }, trace { raise RuntimeError, "m", ["a.rb:1", "b.rb:2"] }]
end
check("Kernel#raise with a string backtrace", ["a.rb:1"]) { trace { raise RuntimeError, "m", "a.rb:1" } }
check("Kernel#raise with an exception, a message and a backtrace", [["RuntimeError", "new", nil], ["z.rb:3"]]) do
  [outcome { raise RuntimeError.new("inst"), "new", ["z.rb:3"] }, trace { raise RuntimeError.new("inst"), "new", ["z.rb:3"] }]
end
check("Kernel#raise with a nil backtrace names the raising line", "raise_test.rb:#{__LINE__}") { where { raise RuntimeError, "m", nil } }
check("Kernel#raise with a string names the raising line", "raise_test.rb:#{__LINE__}") { where { raise "m" } }
check("Kernel#raise with a class and a message names the raising line", "raise_test.rb:#{__LINE__}") { where { raise RuntimeError, "m" } }
check("Kernel#raise with an exception names the raising line", "raise_test.rb:#{__LINE__}") { where { raise RuntimeError.new("m") } }
check("Kernel#raise with a backtrace and a cause", [["RuntimeError", "m", "c"], ["a.rb:1"]]) do
  [outcome { raise RuntimeError, "m", ["a.rb:1"], cause: ArgumentError.new("c") }, trace { raise RuntimeError, "m", ["a.rb:1"], cause: ArgumentError.new("c") }]
end
check("Kernel#raise with a non-array backtrace", ["TypeError", "backtrace must be an Array of String or an Array of Thread::Backtrace::Location", nil]) { outcome { raise RuntimeError, "m", 3 } }
check("Kernel#raise with a backtrace array of non-strings", ["TypeError", "backtrace must be an Array of String or an Array of Thread::Backtrace::Location", nil]) { outcome { raise RuntimeError, "m", [1] } }
check("Kernel#raise with a cause", ["RuntimeError", "m", "c"]) { outcome { raise RuntimeError, "m", cause: ArgumentError.new("c") } }
check("Kernel#raise with a nil cause", ["RuntimeError", "m", nil]) { outcome { raise RuntimeError, "m", cause: nil } }
check("Kernel#raise with a nil cause inside a rescue", ["RuntimeError", "m", nil]) do
  begin
    raise "outer"
  rescue
    outcome { raise RuntimeError, "m", cause: nil }
  end
end
check("Kernel#raise inside a rescue takes the rescued exception as the cause", ["RuntimeError", "inner", "outer"]) do
  begin
    raise "outer"
  rescue
    outcome { raise "inner" }
  end
end
check("Kernel#raise with only a cause", ["ArgumentError", "only cause is given with no arguments", nil]) { outcome { raise cause: ArgumentError.new("c") } }
check("Kernel#raise with a string and a cause", ["RuntimeError", "s", "c"]) { outcome { raise "s", cause: ArgumentError.new("c") } }
check("Kernel#raise with an integer", ["TypeError", "exception class/object expected", nil]) { outcome { raise 1 } }
check("Kernel#raise with an integer and a message", ["TypeError", "exception class/object expected", nil]) { outcome { raise 1, "m" } }
check("Kernel#raise with nil", ["TypeError", "exception class/object expected", nil]) { outcome { raise nil } }
check("Kernel#raise with two strings", ["TypeError", "exception class/object expected", nil]) { outcome { raise "a", "b" } }
check("Kernel#raise with a symbol", ["TypeError", "exception class/object expected", nil]) { outcome { raise :sym } }
check("Kernel#raise with a class that is not an exception", ["TypeError", "exception class/object expected", nil]) { outcome { raise String } }
check("Kernel#raise with an object that has #exception", ["RuntimeError", "from source []", nil]) { outcome { raise RaiseProbeSource.new } }
check("Kernel#raise with an object that has #exception and a message", ["RuntimeError", "from source [\"mm\"]", nil]) { outcome { raise RaiseProbeSource.new, "mm" } }
check("Kernel#raise with an object that has #exception, a message and a backtrace", ["q.rb:1"]) { trace { raise RaiseProbeSource.new, "mm", ["q.rb:1"] } }
check("Kernel#raise with an object whose #exception is not an exception", ["TypeError", "exception object expected", nil]) { outcome { raise RaiseProbeBadSource.new } }
check("Kernel#raise with a class whose .exception returns another exception", ["RuntimeError", "viaclass", nil]) do
  klass = Class.new(StandardError) do
    def self.exception(*args)
      RuntimeError.new("viaclass")
    end
  end
  outcome { raise klass }
end
check("Kernel#raise outside a rescue", ["RuntimeError", "", nil]) { outcome { raise } }
check("Kernel#raise without arguments re-raises the rescued exception", ["RuntimeError", "orig", nil]) do
  outcome do
    begin
      raise "orig"
    rescue
      raise
    end
  end
end
check("Kernel#raise without arguments keeps the first backtrace", true) do
  first = nil
  second = nil
  begin
    begin
      raise "orig"
    rescue => e
      first = e.backtrace.dup
      raise
    end
  rescue => e
    second = e.backtrace
  end
  first == second
end
check("Kernel#raise of a raised exception keeps its backtrace", true) do
  e = begin
    raise "orig"
  rescue => x
    x
  end
  before = e.backtrace.dup
  after = begin
    raise e
  rescue => y
    y.backtrace
  end
  before == after
end
check("Kernel#raise with a hash as the message", ["RuntimeError", "{a: 1}", nil]) { outcome { raise RuntimeError, a: 1 } }
check("Kernel#raise with a hash and a cause", ["RuntimeError", "{a: 1}", nil]) { outcome { raise RuntimeError, a: 1, cause: nil } }
check("Kernel#raise with a hash after a message", ["TypeError", "backtrace must be an Array of String or an Array of Thread::Backtrace::Location", nil]) { outcome { raise RuntimeError, "m", a: 1 } }
check("Kernel#raise with four arguments", ["ArgumentError", "wrong number of arguments (given 4, expected 0..3)", nil]) { outcome { raise RuntimeError, "m", ["a:1"], 4 } }
check("Kernel#raise is private", [false, true]) { [Object.new.respond_to?(:raise), Object.new.respond_to?(:raise, true)] }
check("Kernel#raise has an arity of -1", -1) { method(:raise).arity }
check("Kernel#raise is owned by Kernel", "Kernel") { method(:raise).owner.to_s }
check("Kernel#raise in a method names the raise line", "raise_test.rb:#{RAISING_METHOD_LINE}") { where { raising_method } }
check("Kernel#raise with a class and a message in a method names the raise line", "raise_test.rb:#{RAISING_CLASS_LINE}") { where { raising_class_method } }
check("Kernel#raise with a cause keyword in a method names the raise line", "raise_test.rb:#{RAISING_CAUSE_LINE}") { where { raising_with_cause } }
check("Kernel#raise in a nested call names the callers", ["raise_test.rb:#{RAISING_METHOD_LINE}", "raise_test.rb:#{NESTED_LINE}"]) do
  trace { nested_raise }.map { |line| line[/[^\/]+:\d+/] }.first(2)
end

check("Kernel#fail with a string", ["RuntimeError", "ff", nil]) { outcome { fail "ff" } }
check("Kernel#fail with a backtrace", [["RuntimeError", "ff", nil], ["f.rb:1"]]) do
  [outcome { fail RuntimeError, "ff", ["f.rb:1"] }, trace { fail RuntimeError, "ff", ["f.rb:1"] }]
end
check("Kernel#fail with a cause", ["RuntimeError", "ff", "c"]) { outcome { fail "ff", cause: ArgumentError.new("c") } }
check("Kernel#fail names the raising line", "raise_test.rb:#{__LINE__}") { where { fail "ff" } }
check("Kernel#fail is private", [false, true]) { [Object.new.respond_to?(:fail), Object.new.respond_to?(:fail, true)] }

check("Kernel.raise with a string", ["RuntimeError", "kr", nil]) { outcome { Kernel.raise "kr" } }
check("Kernel.raise with a backtrace", [["RuntimeError", "kr", nil], ["k.rb:1"]]) do
  [outcome { Kernel.raise RuntimeError, "kr", ["k.rb:1"] }, trace { Kernel.raise RuntimeError, "kr", ["k.rb:1"] }]
end
check("Kernel.raise with a cause", ["RuntimeError", "kr", "c"]) { outcome { Kernel.raise "kr", cause: ArgumentError.new("c") } }
check("Kernel.raise names the raising line", "raise_test.rb:#{__LINE__}") { where { Kernel.raise "kr" } }
check("Kernel.fail with a backtrace", [["RuntimeError", "kf", nil], ["k.rb:2"]]) do
  [outcome { Kernel.fail RuntimeError, "kf", ["k.rb:2"] }, trace { Kernel.fail RuntimeError, "kf", ["k.rb:2"] }]
end
check("Kernel.fail with a string", ["RuntimeError", "kf", nil]) { outcome { Kernel.fail "kf" } }
check("Kernel.raise is public", [true, true]) { [Kernel.respond_to?(:raise), Kernel.respond_to?(:fail)] }

check("Exception#set_backtrace with an array", ["a.rb:1", "b.rb:2"]) do
  e = RuntimeError.new("x")
  e.set_backtrace(["a.rb:1", "b.rb:2"])
  e.backtrace
end
check("Exception#set_backtrace with a string", [["a.rb:1"], ["a.rb:1"]]) do
  e = RuntimeError.new("x")
  returned = e.set_backtrace("a.rb:1")
  [returned, e.backtrace]
end
check("Exception#set_backtrace with an empty array", []) do
  e = RuntimeError.new("x")
  e.set_backtrace([])
  e.backtrace
end
check("Exception#set_backtrace with nil on an exception never raised", [nil, nil]) do
  e = RuntimeError.new("x")
  [e.set_backtrace(nil), e.backtrace]
end
check("Exception#set_backtrace with an integer", ["TypeError", "backtrace must be an Array of String or an Array of Thread::Backtrace::Location", nil]) { outcome { RuntimeError.new("x").set_backtrace(3) } }
check("Exception#set_backtrace with an array of non-strings", ["TypeError", "backtrace must be an Array of String or an Array of Thread::Backtrace::Location", nil]) { outcome { RuntimeError.new("x").set_backtrace(["a", 1]) } }
check("Exception#set_backtrace names the calling line", "raise_test.rb:#{__LINE__}") { where { RuntimeError.new("x").set_backtrace(3) } }

check_finish
