require_relative "check"

check("io/wait require returns true the first time", true) { require "io/wait" }
check("io/wait require returns false the second time", false) { require "io/wait" }

check("IO::READABLE value", 1) { IO::READABLE }
check("IO::PRIORITY value", 2) { IO::PRIORITY }
check("IO::WRITABLE value", 4) { IO::WRITABLE }

r, w = IO.pipe

check("IO#wait_readable times out with 0", nil) { r.wait_readable(0) }
check("IO#wait_readable times out with a Float", nil) { r.wait_readable(0.01) }
check("IO#wait_readable times out with a zero Float", nil) { r.wait_readable(0.0) }
check("IO#wait_readable times out with a negative zero Float", nil) { r.wait_readable(-0.0) }
check("IO#wait_readable waits for the timeout", true) do
  started = Time.now
  r.wait_readable(0.05)
  Time.now - started >= 0.04
end
check("IO#wait_readable returns the receiver once data arrives", true) do
  w.write("x")
  r.wait_readable(0).equal?(r)
end
check("IO#wait_readable without a timeout returns the receiver", true) { r.wait_readable.equal?(r) }
check("IO#wait_readable with nil returns the receiver", true) { r.wait_readable(nil).equal?(r) }
check("IO#wait_readable with a timeout returns the receiver", true) { r.wait_readable(2).equal?(r) }
check("IO#wait_readable does not consume data", "x") { r.sysread(1) }
check("IO#wait_readable is nil again once the data is read", nil) { r.wait_readable(0) }
check("IO#wait_readable waits for another thread to write", true) do
  writer = Thread.new { sleep 0.05; w.write("y") }
  ready = r.wait_readable(5).equal?(r)
  writer.join
  r.sysread(1)
  ready
end
check_raises("IO#wait_readable on a write only stream", IOError, "not opened for reading") { w.wait_readable(0) }
check_raises("IO#wait_readable with two arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { r.wait_readable(0, 1) }
check_raises("IO#wait_readable with a negative timeout", ArgumentError, "time interval must not be negative") { r.wait_readable(-1) }
check_raises("IO#wait_readable with a negative Float timeout", ArgumentError, "time interval must not be negative") { r.wait_readable(-0.5) }
check_raises("IO#wait_readable with a negative infinite timeout", ArgumentError, "time interval must not be negative") { r.wait_readable(-Float::INFINITY) }
check_raises("IO#wait_readable with an infinite timeout", RangeError, "Inf out of Time range") { r.wait_readable(Float::INFINITY) }
check_raises("IO#wait_readable with a NaN timeout", RangeError, "NaN out of Time range") { r.wait_readable(Float::NAN) }
check_raises("IO#wait_readable with a timeout too large for time_t", RangeError) { r.wait_readable(1e30) }
check_raises("IO#wait_readable with a String timeout", TypeError, "can't convert String into time interval") { r.wait_readable("a") }
check_raises("IO#wait_readable with a Symbol timeout", TypeError, "can't convert Symbol into time interval") { r.wait_readable(:a) }
check_raises("IO#wait_readable with a true timeout", TypeError, "can't convert TrueClass into time interval") { r.wait_readable(true) }
check_raises("IO#wait_readable with an Array timeout", TypeError, "can't convert Array into time interval") { r.wait_readable([]) }

check("IO#wait_writable returns the receiver", true) { w.wait_writable(0).equal?(w) }
check("IO#wait_writable without a timeout returns the receiver", true) { w.wait_writable.equal?(w) }
check("IO#wait_writable with nil returns the receiver", true) { w.wait_writable(nil).equal?(w) }
check("IO#wait_writable with a Float returns the receiver", true) { w.wait_writable(0.01).equal?(w) }
check_raises("IO#wait_writable on a read only stream", IOError, "not opened for writing") { r.wait_writable(0) }
check_raises("IO#wait_writable on a read only stream with a bad timeout", IOError, "not opened for writing") { r.wait_writable(-1) }
check_raises("IO#wait_writable with two arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { w.wait_writable(1, 2) }
check_raises("IO#wait_writable with a negative timeout", ArgumentError, "time interval must not be negative") { w.wait_writable(-1) }
check_raises("IO#wait_writable with a String timeout", TypeError, "can't convert String into time interval") { w.wait_writable("a") }

check("IO#wait_priority times out", nil) { r.wait_priority(0) }
check("IO#wait_priority times out with a Float", nil) { r.wait_priority(0.01) }
check_raises("IO#wait_priority on a write only stream", IOError, "not opened for reading") { w.wait_priority(0) }
check_raises("IO#wait_priority with two arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { r.wait_priority(0, 1) }
check_raises("IO#wait_priority with a negative timeout", ArgumentError, "time interval must not be negative") { r.wait_priority(-1) }

check("IO#wait times out with a timeout only", nil) { r.wait(0) }
check("IO#wait times out with a Float timeout only", nil) { r.wait(0.01) }
check("IO#wait reads by default", nil) { w.wait(0) }
check("IO#wait with a read mode times out", nil) { r.wait(0, :read) }
check("IO#wait with a timeout after the mode times out", nil) { r.wait(:read, 0) }
check("IO#wait with the :r mode times out", nil) { r.wait(0, :r) }
check("IO#wait with the :readable mode times out", nil) { r.wait(0, :readable) }
check("IO#wait with a repeated mode times out", nil) { r.wait(0, :read, :read) }
check("IO#wait with the :write mode returns the receiver", true) { w.wait(0, :write).equal?(w) }
check("IO#wait with the :w mode returns the receiver", true) { w.wait(0, :w).equal?(w) }
check("IO#wait with the :writable mode returns the receiver", true) { w.wait(0, :writable).equal?(w) }
check("IO#wait with the mode first returns the receiver", true) { w.wait(:write, 0).equal?(w) }
check("IO#wait with the mode only returns the receiver", true) { w.wait(:write).equal?(w) }
check("IO#wait with the :read_write mode returns the receiver", true) { w.wait(0, :read_write).equal?(w) }
check("IO#wait with the :rw mode returns the receiver", true) { w.wait(0, :rw).equal?(w) }
check("IO#wait with the :readable_writable mode returns the receiver", true) { w.wait(:readable_writable, 0).equal?(w) }
check("IO#wait with two modes returns the receiver", true) { w.wait(:write, :read, 0).equal?(w) }
check("IO#wait with a mode on both sides returns the receiver", true) { w.wait(:write, :write, 0).equal?(w) }
check("IO#wait with an event mask returns the ready events", 4) { w.wait(IO::WRITABLE, 0) }
check("IO#wait with an event mask times out", nil) { w.wait(IO::READABLE, 0) }
check("IO#wait with a combined event mask returns the ready events", 4) { w.wait(IO::READABLE | IO::WRITABLE, 0) }
check("IO#wait with a combined event mask and no timeout", 4) { w.wait(IO::READABLE | IO::WRITABLE, nil) }
check("IO#wait with an event mask and a Float timeout", 4) { w.wait(IO::WRITABLE, 0.5) }
check("IO#wait with a priority mask times out", nil) { w.wait(IO::PRIORITY, 0) }
check("IO#wait with an unknown event times out", nil) { w.wait(8, 0) }
check("IO#wait truncates a Float event mask", 4) { w.wait(4.5, 0) }
check("IO#wait with the largest event mask", 4) { w.wait(2147483647, 0) }
check("IO#wait returns the readable event for data", 1) do
  w.write("z")
  r.wait(IO::READABLE, 0)
end
check("IO#wait with a timeout only returns the receiver for data", true) { r.wait(2).equal?(r) }
check("IO#wait with the :read mode returns the receiver for data", true) { r.wait(0, :read).equal?(r) }
check("IO#wait with the :r mode returns the receiver for data", true) { r.wait(:r).equal?(r) }
check("IO#wait with a mask and no data to read times out", nil) do
  r.sysread(1)
  r.wait(IO::READABLE, 0)
end
check_raises("IO#wait with an unknown mode", ArgumentError, "unsupported mode: bogus") { r.wait(0, :bogus) }
check_raises("IO#wait with :priority as a mode", ArgumentError, "unsupported mode: priority") { r.wait(0, :priority) }
check_raises("IO#wait with a mode only", ArgumentError, "unsupported mode: bogus") { r.wait(:bogus) }
check_raises("IO#wait with a String after a timeout", ArgumentError, "Events must be positive integer!") { w.wait(0.01, "r") }
check_raises("IO#wait with a String as the event mask", TypeError, "no implicit conversion of String into Integer") { w.wait("r", 0) }
check_raises("IO#wait with nil as the event mask", TypeError, "no implicit conversion from nil to integer") { r.wait(nil, 0) }
check_raises("IO#wait with true as the event mask", TypeError, "no implicit conversion of true into Integer") { r.wait(true, 0) }
check_raises("IO#wait with an Array as the event mask", TypeError, "no implicit conversion of Array into Integer") { r.wait([], 0) }
check_raises("IO#wait with a zero event mask", ArgumentError, "Events must be positive integer!") { w.wait(0, 0) }
check_raises("IO#wait with a zero event mask and nil", ArgumentError, "Events must be positive integer!") { w.wait(0, nil) }
check_raises("IO#wait with a negative event mask", ArgumentError, "Events must be positive integer!") { w.wait(-1, 0) }
check_raises("IO#wait with a negative Float event mask", ArgumentError, "Events must be positive integer!") { w.wait(-0.5, 0) }
check_raises("IO#wait with an event mask too large for int", RangeError, "integer 2147483648 too big to convert to 'int'") { w.wait(2**31, 0) }
check_raises("IO#wait with an event mask too small for int", RangeError, "integer -2147483649 too small to convert to 'int'") { w.wait(-2**31 - 1, 0) }
check_raises("IO#wait with a negative timeout after an event mask", ArgumentError, "time interval must not be negative") { r.wait(IO::READABLE, -1) }
check_raises("IO#wait with a negative timeout only", ArgumentError, "time interval must not be negative") { r.wait(-1) }
check_raises("IO#wait with a negative timeout after a mode", ArgumentError, "time interval must not be negative") { r.wait(:read, -1) }
check_raises("IO#wait with a String timeout after an event mask", TypeError, "can't convert String into time interval") { r.wait(1, "x") }
check_raises("IO#wait with a true timeout after an event mask", TypeError, "can't convert TrueClass into time interval") { r.wait(1, true) }
check_raises("IO#wait with a String timeout after a mode", TypeError, "can't convert String into time interval") { r.wait(:read, "x") }
check_raises("IO#wait with a NaN timeout", RangeError, "NaN out of Time range") { r.wait(:read, Float::NAN) }
check_raises("IO#wait with an infinite timeout", RangeError, "Inf out of Time range") { r.wait(:read, Float::INFINITY) }
check_raises("IO#wait with a timeout given twice", ArgumentError, "timeout given more than once") { r.wait(1, 2, 3) }
check_raises("IO#wait with a timeout and a mode given twice", ArgumentError, "timeout given more than once") { r.wait(IO::READABLE, 0, :x) }
check_raises("IO#wait with four arguments", ArgumentError, "timeout given more than once") { r.wait(1, 2, 3, 4) }

w.close
check("IO#wait_readable returns the receiver at end of file", true) { r.wait_readable(0).equal?(r) }
check("IO#wait returns the readable event at end of file", 1) { r.wait(IO::READABLE, 0) }
check("IO#wait with a timeout only returns the receiver at end of file", true) { r.wait(0).equal?(r) }

check_raises("IO#wait_writable on a closed stream", IOError, "closed stream") { w.wait_writable(0) }
check_raises("IO#wait_writable on a closed stream with two arguments", IOError, "closed stream") { w.wait_writable(1, 2) }
check_raises("IO#wait on a closed stream", IOError, "closed stream") { w.wait(0) }
check_raises("IO#wait with an event mask on a closed stream", IOError, "closed stream") { w.wait(IO::WRITABLE, 0) }
check_raises("IO#wait with a bad timeout on a closed stream", IOError, "closed stream") { w.wait(IO::WRITABLE, -1) }
check_raises("IO#wait_readable on a closed stream", IOError, "closed stream") { w.wait_readable }
check_raises("IO#wait_priority on a closed stream", IOError, "closed stream") { w.wait_priority(0) }
check_raises("IO#wait with a bad event mask on a closed stream", ArgumentError, "Events must be positive integer!") { w.wait(-1, 0) }
check_raises("IO#wait with a bad timeout and a mode on a closed stream", ArgumentError, "time interval must not be negative") { w.wait(:read, -1) }
check_raises("IO#wait with a bad mode on a closed stream", ArgumentError, "unsupported mode: bogus") { w.wait(:bogus) }
r.close
check_raises("IO#wait_readable on a closed read stream", IOError, "closed stream") { r.wait_readable(0) }
check_raises("IO#wait on a closed read stream", IOError, "closed stream") { r.wait(0, :read) }
check_raises("IO#wait_readable on a closed read stream with two arguments", IOError, "closed stream") { r.wait_readable(1, 2) }

reader, writer = IO.pipe
reader.close
check("IO#wait_writable returns the receiver when the reader is gone", true) { writer.wait_writable(0).equal?(writer) }
check("IO#wait returns the writable event when the reader is gone", 4) { writer.wait(IO::WRITABLE, 0) }
writer.close

check("IO#wait_readable on a regular file", true) { File.open(__FILE__) { |f| f.wait_readable(0).equal?(f) } }
check("IO#wait_writable on a regular file", true) { File.open("/dev/null", "w") { |f| f.wait_writable(0).equal?(f) } }
check("IO#wait on a regular file", 1) { File.open(__FILE__) { |f| f.wait(IO::READABLE, 0) } }
check_raises("IO#wait_writable on a read only file", IOError, "not opened for writing") { File.open(__FILE__) { |f| f.wait_writable(0) } }

check("IO#wait_readable on a child process pipe", true) do
  IO.popen("echo hi") { |io| io.wait_readable(10).equal?(io) }
end

def buffered_pipe
  reader, writer = IO.pipe
  writer.write("abc")
  reader.getc
  yield reader
ensure
  reader.close
  writer.close
end

check("IO#wait_readable_buffered wait_readable(0) is true", true) { buffered_pipe { |io| io.wait_readable(0) } }
check("IO#wait_readable_buffered wait_priority(0) is true", true) { buffered_pipe { |io| io.wait_priority(0) } }
check("IO#wait_readable_buffered wait(:r, 0) is true", true) { buffered_pipe { |io| io.wait(:r, 0) } }
check("IO#wait_readable_buffered wait(:read) is true", true) { buffered_pipe { |io| io.wait(:read) } }
check("IO#wait_readable_buffered wait(IO::READABLE, 0) is READABLE", 1) { buffered_pipe { |io| io.wait(IO::READABLE, 0) } }
check("IO#wait_readable_buffered wait(IO::READABLE | IO::WRITABLE, 0) is READABLE", 1) { buffered_pipe { |io| io.wait(IO::READABLE | IO::WRITABLE, 0) } }
check("IO#wait_readable_buffered wait_readable takes any argument count", true) { buffered_pipe { |io| io.wait_readable(0, 1) } }
check("IO#wait_readable_buffered wait_readable after the buffer is read waits again", nil) do
  buffered_pipe { |io| io.read(2); io.wait_readable(0) }
end
check_raises("IO#wait_readable_buffered wait_readable on a closed IO", IOError, "closed stream") do
  reader, writer = IO.pipe
  reader.close
  writer.close
  reader.wait_readable(0)
end

check_finish
