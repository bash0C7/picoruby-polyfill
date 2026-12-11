require_relative "check"
require "open3"
require "rbconfig"
require "stringio"

INTERPRETER = RUBY_ENGINE == "ruby" ? RbConfig.ruby : ENV.fetch("PICORUBY", "picoruby")
PRELUDE = RUBY_ENGINE == "ruby" ? "" : "load ENV[\"PICO_SETUP\"]; "

def run_child(source)
  path = File.join(ENV["TMPDIR"] || "/tmp", "picoruby_polyfill_exit_#{$$}.rb")
  File.write(path, PRELUDE + source)
  out, err, status = Open3.capture3(INTERPRETER, path)
  [out, err.gsub(path, "SCRIPT"), status.exitstatus]
ensure
  File.delete(path) if File.exist?(path)
end

def ending
  yield
  :returned
rescue SystemExit => e
  [e.status, e.success?, e.message]
end

def failing
  yield
  :returned
rescue Exception => e
  [e.class, e.message]
end

def capture_stderr
  saved = $stderr
  $stderr = StringIO.new
  begin
    yield
  ensure
    text = $stderr.string
    $stderr = saved
  end
  text
end

module ExitProbe
  def self.exit_with(*args)
    exit(*args)
  end

  def self.abort_with(*args)
    abort(*args)
  end
end

class ExitProbeClass
  def exit_with(*args)
    exit(*args)
  end

  def abort_with(*args)
    abort(*args)
  end

  def self.exit_with(*args)
    exit(*args)
  end

  def self.abort_with(*args)
    abort(*args)
  end
end

class ExitStatus
  def to_int
    4
  end
end

class ExitMessage
  def to_str
    "from to_str"
  end
end

check("Kernel#exit without a status", [0, true, "exit"]) { ending { exit } }
check("Kernel#exit with true", [0, true, "exit"]) { ending { exit true } }
check("Kernel#exit with false", [1, false, "exit"]) { ending { exit false } }
check("Kernel#exit with an Integer", [[3, false, "exit"], [0, true, "exit"], [256, false, "exit"], [-1, false, "exit"]]) { [3, 0, 256, -1].map { |status| ending { exit status } } }
check("Kernel#exit with an object that has to_int", [4, false, "exit"]) { ending { exit ExitStatus.new } }
check("Kernel#exit with a Float", [2, false, "exit"]) { ending { exit 2.7 } }
check("Kernel#exit with nil", [TypeError, "no implicit conversion from nil to integer"]) { failing { exit nil } }
check("Kernel#exit with a String", [TypeError, "no implicit conversion of String into Integer"]) { failing { exit "a" } }
check("Kernel#exit with two arguments", [ArgumentError, "wrong number of arguments (given 2, expected 0..1)"]) { failing { exit 1, 2 } }
check("Kernel#exit is a SystemExit that rescue => does not catch", :passed) do
  begin
    begin
      exit 1
    rescue => e
      :caught
    end
  rescue SystemExit
    :passed
  end
end
check("Kernel#exit runs ensure", [:ensure, [2, false, "exit"]]) do
  order = []
  result = ending do
    begin
      exit 2
    ensure
      order << :ensure
    end
  end
  [order.first, result]
end
check("Kernel#exit from a module method", [[0, true, "exit"], [2, false, "exit"]]) { [ending { ExitProbe.exit_with }, ending { ExitProbe.exit_with 2 }] }
check("Kernel#exit from an instance method", [0, true, "exit"]) { ending { ExitProbeClass.new.exit_with } }
check("Kernel#exit from a class method", [4, false, "exit"]) { ending { ExitProbeClass.exit_with 4 } }
check("Kernel#exit is private", [NoMethodError, true]) do
  error = begin
    Object.new.exit
  rescue NoMethodError => e
    e
  end
  [error.class, error.message.start_with?("private method 'exit' called for")]
end
check("Kernel#exit as a module function", [5, false, "exit"]) { ending { Kernel.exit 5 } }
check("Kernel#exit with the status in SystemExit#status", [9, "exit", [SystemExit, Exception]]) do
  begin
    exit 9
  rescue SystemExit => e
    [e.status, e.message, e.class.ancestors.first(2)]
  end
end

check("Process.exit without a status", [0, true, "exit"]) { ending { Process.exit } }
check("Process.exit with a status", [[6, false, "exit"], [0, true, "exit"], [1, false, "exit"]]) { [ending { Process.exit(6) }, ending { Process.exit(true) }, ending { Process.exit(false) }] }
check("Process.exit with a String", [TypeError, "no implicit conversion of String into Integer"]) { failing { Process.exit "a" } }
check("Process.exit! is defined", true) { Process.respond_to?(:exit!) }
check("Process.abort is defined", true) { Process.respond_to?(:abort) }
check("Process.abort with a message", [[1, false, "p"], "p\n"]) do
  result = nil
  text = capture_stderr { result = ending { Process.abort "p" } }
  [result, text]
end
check("Process.abort without a message", [1, false, "exit"]) { ending { Process.abort } }

check("Kernel#abort with a message", [[1, false, "bye"], "bye\n"]) do
  result = nil
  text = capture_stderr { result = ending { abort "bye" } }
  [result, text]
end
check("Kernel#abort without a message", [[1, false, "exit"], ""]) do
  result = nil
  text = capture_stderr { result = ending { abort } }
  [result, text]
end
check("Kernel#abort with a message that ends in a newline", [[1, false, "bye\n"], "bye\n"]) do
  result = nil
  text = capture_stderr { result = ending { abort "bye\n" } }
  [result, text]
end
check("Kernel#abort with an object that has to_str", [[1, false, "from to_str"], "from to_str\n"]) do
  result = nil
  text = capture_stderr { result = ending { abort ExitMessage.new } }
  [result, text]
end
check("Kernel#abort with nil", [TypeError, "no implicit conversion of nil into String"]) { failing { abort nil } }
check("Kernel#abort with an Integer", [TypeError, "no implicit conversion of Integer into String"]) { failing { abort 1 } }
check("Kernel#abort with two arguments", [ArgumentError, "wrong number of arguments (given 2, expected 0..1)"]) { failing { abort "a", "b" } }
check("Kernel#abort from a module method", [[1, false, "in module"], "in module\n"]) do
  result = nil
  text = capture_stderr { result = ending { ExitProbe.abort_with "in module" } }
  [result, text]
end
check("Kernel#abort from an instance method", [[1, false, "i"], "i\n"]) do
  result = nil
  text = capture_stderr { result = ending { ExitProbeClass.new.abort_with "i" } }
  [result, text]
end
check("Kernel#abort from a class method", [[1, false, "c"], "c\n"]) do
  result = nil
  text = capture_stderr { result = ending { ExitProbeClass.abort_with "c" } }
  [result, text]
end
check("Kernel#abort as a module function", [[1, false, "k"], "k\n"]) do
  result = nil
  text = capture_stderr { result = ending { Kernel.abort "k" } }
  [result, text]
end
check("Kernel#abort is private", [NoMethodError, true]) do
  error = begin
    Object.new.abort("o")
  rescue NoMethodError => e
    e
  end
  [error.class, error.message.start_with?("private method 'abort' called for")]
end
check("Kernel#abort is defined by Kernel", [Kernel, Kernel, Kernel, Kernel]) do
  [:abort, :exit, :exit!, :at_exit].map { |name| Kernel.instance_method(name).owner }
end
check("Kernel#abort without a message prints the error in $!", [true, [1, false, "exit"]]) do
  result = nil
  text = capture_stderr do
    begin
      raise "boom"
    rescue
      result = ending { abort }
    end
  end
  [text.lines.first.end_with?(": boom (RuntimeError)\n"), result]
end
check("Kernel#abort with a message while $! is set prints only the message", ["x\n", [1, false, "x"]]) do
  result = nil
  text = capture_stderr do
    begin
      raise "boom"
    rescue
      result = ending { abort "x" }
    end
  end
  [text, result]
end

check("Kernel#exit! is defined", [true, true]) { [respond_to?(:exit!, true), Kernel.respond_to?(:exit!)] }
check("Kernel#exit! with two arguments", [ArgumentError, "wrong number of arguments (given 2, expected 0..1)"]) { failing { exit! 1, 2 } }
check("Kernel#exit! with a String", [TypeError, "no implicit conversion of String into Integer"]) { failing { exit! "a" } }
check("Kernel#at_exit returns the block", Proc) { at_exit { }.class }
check("Kernel#at_exit without a block", [ArgumentError, "called without a block"]) { failing { at_exit } }
check("Kernel#at_exit from a module method", Proc) { Kernel.at_exit { }.class }

check("SystemExit.new without arguments", [0, true, "SystemExit"]) { e = SystemExit.new; [e.status, e.success?, e.message] }
check("SystemExit.new with a status", [[3, false, "SystemExit"], [0, true, "SystemExit"], [0, true, "SystemExit"], [1, false, "SystemExit"], [0, true, "SystemExit"]]) do
  [3, 0, true, false, nil].map { |status| e = SystemExit.new(status); [e.status, e.success?, e.message] }
end
check("SystemExit.new with a message", [0, true, "bye"]) { e = SystemExit.new("bye"); [e.status, e.success?, e.message] }
check("SystemExit.new with a status and a message", [[2, false, "bye"], [0, true, "bye"], [1, false, "bye"]]) do
  [2, true, false].map { |status| e = SystemExit.new(status, "bye"); [e.status, e.success?, e.message] }
end
check("SystemExit.new with three arguments", [ArgumentError, "wrong number of arguments (given 2, expected 0..1)"]) { failing { SystemExit.new(1, "a", "b") } }
check("SystemExit.new with two non-status arguments", [ArgumentError, "wrong number of arguments (given 2, expected 0..1)"]) { failing { SystemExit.new("a", "b") } }
check("SystemExit.new is not a StandardError", false) { SystemExit.new.is_a?(StandardError) }
check("SystemExit#status of a raised SystemExit", [[0, true, "SystemExit"], [3, false, "x"]]) do
  [ending { raise SystemExit }, ending { raise SystemExit.new(3, "x") }]
end
check("SystemExit#success? of a subclass", [[4, false, "MyExit"], true]) do
  klass = Class.new(SystemExit) { def self.name; "MyExit"; end }
  e = klass.new(4, "MyExit")
  [[e.status, e.success?, e.message], klass.new.success?]
end

CHILDREN = [
  ["Kernel#exit in a script ends it with the status", "exit 3", ["", "", 3]],
  ["Kernel#exit with true in a script", "puts 'a'; exit true", ["a\n", "", 0]],
  ["Kernel#exit with false in a script", "exit false", ["", "", 1]],
  ["Kernel#exit without a status in a script", "exit", ["", "", 0]],
  ["Kernel#exit runs ensure in a script", "begin; exit 3; ensure; puts 'ens'; end", ["ens\n", "", 3]],
  ["Kernel#exit in a Thread reaches the main thread", "t = Thread.new { exit 9 }; begin; t.join; rescue SystemExit => e; puts \"caught \#{e.status}\"; end; puts 'after'", ["caught 9\nafter\n", "", 0]],
  ["Kernel#exit! in a script", "exit! 4", ["", "", 4]],
  ["Kernel#exit! without a status in a script", "exit!", ["", "", 1]],
  ["Kernel#exit! with true in a script", "exit! true", ["", "", 0]],
  ["Kernel#exit! with false in a script", "exit! false", ["", "", 1]],
  ["Kernel#exit! skips at_exit blocks", "at_exit { puts 'never' }; exit! 4", ["", "", 4]],
  ["Process.exit in a script", "Process.exit 3", ["", "", 3]],
  ["Process.exit! in a script", "Process.exit! 3", ["", "", 3]],
  ["Kernel#exit as a module function in a script", "Kernel.exit 3", ["", "", 3]],
  ["Kernel#exit! as a module function in a script", "Kernel.exit! 3", ["", "", 3]],
  ["Kernel#abort without a message in a script", "abort", ["", "", 1]],
  ["Kernel#abort with a message in a script", "abort 'bye'", ["", "bye\n", 1]],
  ["Kernel#abort writes to $stderr as reassigned", "$stderr = $stdout; abort 'reassigned'", ["reassigned\n", "", 1]],
  ["Kernel#abort keeps the order of stdout and stderr", "$stdout.puts 'before'; abort 'after'", ["before\n", "after\n", 1]],
  ["Kernel#abort from a module method in a script", "module M; def self.go; abort 'in module'; end; end; M.go", ["", "in module\n", 1]],
  ["Kernel#abort rescued as SystemExit in a script", "module M; def self.go; abort 'in module'; end; end; begin; M.go; rescue SystemExit => e; puts \"r \#{e.status} \#{e.message}\"; end", ["r 1 in module\n", "in module\n", 0]],
  ["Process.abort in a script", "Process.abort 'pa'", ["", "pa\n", 1]],
  ["Kernel#abort as a module function in a script", "Kernel.abort 'ka'", ["", "ka\n", 1]],
  ["Kernel#abort without a message prints $! in a script", "begin; raise 'boom'; rescue; abort; end", ["", "SCRIPT:1:in '<main>': boom (RuntimeError)\n", 1]],
  ["Kernel#abort sets the status for at_exit", "at_exit { puts \"ae \#{$!.class} \#{$!.status} \#{$!.message}\" }; abort 'bye'", ["ae SystemExit 1 bye\n", "bye\n", 1]],
  ["Kernel#abort in an at_exit block", "at_exit { abort 'from ae' }; puts 'm'", ["m\n", "from ae\n", 1]],
  ["Kernel#at_exit runs the last block first", "at_exit { puts 'a' }; at_exit { puts 'b' }; at_exit { puts 'c' }; puts 'main'", ["main\nc\nb\na\n", "", 0]],
  ["Kernel#at_exit runs the blocks a block registers", "at_exit { puts 'outer'; at_exit { puts 'inner' } }", ["outer\ninner\n", "", 0]],
  ["Kernel#at_exit sees the exception that ended the script", "at_exit { puts \"ae \#{$!.inspect}\" }; exit 2", ["ae #<SystemExit: exit>\n", "", 2]],
  ["Kernel#at_exit with exit sets the status", "at_exit { exit 7 }; exit 2", ["", "", 7]],
  ["Kernel#at_exit with exit in an earlier block", "at_exit { puts 'later' }; at_exit { exit 3 }; puts 'm'", ["m\nlater\n", "", 3]],
  ["Kernel#at_exit with exit 0 overrides a failure", "at_exit { exit 0 }; exit 3", ["", "", 0]],
  ["SystemExit raised in a script ends it with its status", "raise SystemExit.new(5, 'five')", ["", "", 5]],
  ["SystemExit raised without a status in a script", "raise SystemExit", ["", "", 0]],
  ["SystemExit with false raised in a script", "raise SystemExit.new(false)", ["", "", 1]],
  ["SystemExit with a message raised in a script", "raise SystemExit, 'hi'", ["", "", 0]],
  ["SystemExit exception raised in a script", "raise SystemExit.exception(6)", ["", "", 6]]
]

CHILDREN.each do |label, source, expected|
  check(label, expected) { run_child(source) }
end

check_finish
