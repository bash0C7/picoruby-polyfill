require_relative "check"

check("io/nonblock require returns true the first time", true) { require "io/nonblock" }
check("io/nonblock require returns false the second time", false) { require "io/nonblock" }

reader, writer = IO.pipe
check("IO#nonblock? after nonblock = false", false) { reader.nonblock = false; reader.nonblock? }
check("IO#nonblock? after nonblock = true", true) { reader.nonblock = true; reader.nonblock? }
check("IO#nonblock? of a file", false) { File.open(__FILE__) { |file| file.nonblock? } }
check_raises("IO#nonblock? of a closed IO", IOError, "closed stream") { closed, other = IO.pipe; closed.close; closed.nonblock? }
check("IO#nonblock= returns the IO", true) { reader.send(:nonblock=, false).equal?(reader) }
check("IO#nonblock= takes any truthy value", true) { reader.nonblock = 1; reader.nonblock? }
check("IO#nonblock= leaves the other flags", "x") do
  writer.nonblock = true
  writer.nonblock = false
  writer.write("x")
  reader.nonblock = false
  reader.read(1)
end
check("IO#nonblock(false) sets the flag for the block and restores it", [false, true]) do
  reader.nonblock = true
  [reader.nonblock(false) { reader.nonblock? }, reader.nonblock?]
end
check("IO#nonblock(true) sets the flag for the block and restores it", [true, false]) do
  reader.nonblock = false
  [reader.nonblock(true) { reader.nonblock? }, reader.nonblock?]
end
check("IO#nonblock without an argument sets the flag", [true, false]) do
  reader.nonblock = false
  [reader.nonblock { reader.nonblock? }, reader.nonblock?]
end
check("IO#nonblock yields the IO and returns the block's value", [true, :value]) do
  seen = nil
  value = reader.nonblock { |io| seen = io.equal?(reader); :value }
  [seen, value]
end
check("IO#nonblock restores the flag when the block raises", false) do
  reader.nonblock = false
  begin
    reader.nonblock(true) { raise "stop" }
  rescue RuntimeError
  end
  reader.nonblock?
end

check_finish
