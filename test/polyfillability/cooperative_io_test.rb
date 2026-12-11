require_relative "check"

Thread.report_on_exception = false

BIG = 200000

def read_in_thread(payload)
  reader, writer = IO.pipe
  thread = Thread.new { yield reader }
  sleep 0.05
  alive = thread.alive?
  writer.write(payload)
  writer.close
  [alive, thread.value]
end

def write_in_thread
  reader, writer = IO.pipe
  thread = Thread.new do
    yield writer
    writer.close
  end
  size = reader.read.bytesize
  thread.join
  size
end

check("Thread#join with a timeout while a Thread reads an empty pipe", [nil, "late"]) do
  reader, writer = IO.pipe
  thread = Thread.new { reader.read }
  early = thread.join(0.2)
  writer.write("late")
  writer.close
  [early, thread.value]
end
check("Thread#join with a timeout while a Thread waits in gets", [nil, "line\n"]) do
  reader, writer = IO.pipe
  thread = Thread.new { reader.gets }
  early = thread.join(0.2)
  writer.write("line\n")
  writer.close
  [early, thread.value]
end

check("IO#read in a Thread drains a pipe while the main thread writes", BIG) do
  reader, writer = IO.pipe
  thread = Thread.new { reader.read.bytesize }
  writer.write("x" * BIG)
  writer.close
  thread.value
end
check("IO#read with a length waits for the writer", [true, "abc", "def"]) do
  alive, text = read_in_thread("abcdef") { |io| [io.read(3), io.read(3)] }
  [alive, text[0], text[1]]
end
check("IO#read with a length and a buffer", [true, "abc", "abc"]) do
  alive, text = read_in_thread("abcdef") do |io|
    buffer = "zzz"
    [io.read(3, buffer), buffer]
  end
  [alive, text[0], text[1]]
end
check("IO#read returns nil at the end with a length", [true, nil]) do
  read_in_thread("") { |io| io.read(3) }
end
check("IO#read encodings", [true, ["ASCII-8BIT", "UTF-8", "ASCII-8BIT"]]) do
  read_in_thread("abcdefghi") do |io|
    [io.read(3).encoding.to_s, io.read.encoding.to_s, io.binmode.read.encoding.to_s]
  end
end
check("IO#read after gets returns the buffered bytes without waiting", ["a\n", "b\nc"]) do
  reader, writer = IO.pipe
  other = Thread.new { sleep 5 }
  writer.write("a\nb\nc")
  first = reader.gets
  rest = reader.read(3)
  other.kill
  [first, rest]
end
check("IO#read spans buffered and later bytes", ["a", "bcd"]) do
  reader, writer = IO.pipe
  writer.write("ab")
  first = reader.getc
  thread = Thread.new do
    sleep 0.05
    writer.write("cd")
    writer.close
  end
  rest = reader.read
  thread.join
  [first, rest]
end
check("IO#read on a File while another Thread exists", ["abc", "def"]) do
  path = File.join(Dir.pwd, "cooperative_io_probe.tmp")
  File.write(path, "abcdef")
  other = Thread.new { sleep 5 }
  text = File.open(path) { |file| [file.read(3), file.read] }
  other.kill
  File.delete(path)
  text
end
check("IO#write on a File while another Thread exists", ["abcdef", 6]) do
  path = File.join(Dir.pwd, "cooperative_io_probe.tmp")
  other = Thread.new { sleep 5 }
  size = File.open(path, "w") { |file| file.write("abc", "def") }
  other.kill
  text = File.read(path)
  File.delete(path)
  [text, size]
end

check("IO#readpartial in a Thread drains a pipe while the main thread writes", BIG) do
  reader, writer = IO.pipe
  thread = Thread.new do
    total = 0
    begin
      loop { total += reader.readpartial(4096).bytesize }
    rescue EOFError
    end
    total
  end
  writer.write("x" * BIG)
  writer.close
  thread.value
end
check("IO#readpartial in two drain Threads with a child process", [BIG, BIG, true]) do
  out_reader, out_writer = IO.pipe
  err_reader, err_writer = IO.pipe
  pid = Process.spawn("sh", "-c", "head -c #{BIG} /dev/zero; head -c #{BIG} /dev/zero >&2", out: out_writer, err: err_writer)
  out_writer.close
  err_writer.close
  drains = [out_reader, err_reader].map do |io|
    Thread.new do
      total = 0
      begin
        loop { total += io.readpartial(4096).bytesize }
      rescue EOFError
      end
      total
    end
  end
  waiter = Process.detach(pid)
  finished = waiter.join(30)
  [drains[0].value, drains[1].value, !finished.nil?]
end
check("IO#readpartial waits for the writer", [true, "abc"]) do
  read_in_thread("abc") { |io| io.readpartial(10) }
end
check("IO#sysread waits for the writer", [true, "hello"]) do
  read_in_thread("hello") { |io| io.sysread(5) }
end

check("IO#gets waits for the writer", [true, "one\n", "two"]) do
  alive, lines = read_in_thread("one\ntwo") { |io| [io.gets, io.gets] }
  [alive, lines[0], lines[1]]
end
check("IO#gets with a separator, a limit and a paragraph", [true, ["ab--", "c", "d\n", "e\n\n", "tail"]]) do
  read_in_thread("ab--cd\ne\n\n\n\ntail") { |io| [io.gets("--"), io.gets(1), io.gets(3), io.gets(""), io.gets(nil)] }
end
check("IO#gets with chomp", [true, ["one", "two"]]) do
  read_in_thread("one\r\ntwo\n") { |io| [io.gets(chomp: true), io.gets(chomp: true)] }
end
check("IO#gets keeps UTF-8 characters whole", [true, "é日\n"]) do
  read_in_thread("é日\n") { |io| io.gets }
end
check("IO#gets in binmode returns binary", [true, "ASCII-8BIT", "a\xC3\xA9\n".b]) do
  alive, line = read_in_thread("a\xC3\xA9\n") { |io| io.binmode.gets }
  [alive, line.encoding.to_s, line]
end
check("IO#gets returns nil at the end", [true, nil]) do
  read_in_thread("") { |io| io.gets }
end
check("IO#readline waits for the writer", [true, "x\n"]) do
  read_in_thread("x\n") { |io| io.readline }
end
check("IO#readlines waits for the writer", [true, ["a\n", "b\n", "c"]]) do
  read_in_thread("a\nb\nc") { |io| io.readlines }
end
check("IO#each_line waits for the writer", [true, ["a", "b"]]) do
  read_in_thread("a\nb\n") do |io|
    lines = []
    io.each_line(chomp: true) { |line| lines << line }
    lines
  end
end
check("IO#each_line in a Thread counts the lines of a large write", 40000) do
  reader, writer = IO.pipe
  thread = Thread.new do
    count = 0
    reader.each_line { count += 1 }
    count
  end
  writer.write("line\n" * 40000)
  writer.close
  thread.value
end

check("IO#getc waits for the writer", [true, "é"]) { read_in_thread("é") { |io| io.getc } }
check("IO#readchar waits for the writer", [true, "日"]) { read_in_thread("日") { |io| io.readchar } }
check("IO#getbyte waits for the writer", [true, 65]) { read_in_thread("A") { |io| io.getbyte } }
check("IO#readbyte waits for the writer", [true, 66]) { read_in_thread("B") { |io| io.readbyte } }
check("IO#eof? waits for the writer", [true, false, true]) do
  alive, flags = read_in_thread("a") { |io| [io.eof?, (io.getc; io.eof?)] }
  [alive, flags[0], flags[1]]
end
check("IO#each_char waits for the writer", [true, ["a", "é", "b"]]) do
  read_in_thread("aéb") do |io|
    chars = []
    io.each_char { |char| chars << char }
    chars
  end
end
check("IO#each_byte waits for the writer", [true, [97, 98]]) do
  read_in_thread("ab") do |io|
    bytes = []
    io.each_byte { |byte| bytes << byte }
    bytes
  end
end
check_raises("IO#readchar raises EOFError at the end", EOFError, "end of file reached") do
  reader, writer = IO.pipe
  writer.close
  Thread.new { reader.readchar }.value
end

check("IO#write in a Thread fills a pipe while the main thread reads", BIG) { write_in_thread { |io| io.write("x" * BIG) } }
check("IO#write with several arguments", [3, 6]) do
  reader, writer = IO.pipe
  thread = Thread.new { reader.read.bytesize }
  count = writer.write("a", "b", "c")
  writer.close
  [count, thread.value * 2]
end
check("IO#syswrite in a Thread fills a pipe while the main thread reads", BIG) do
  write_in_thread do |io|
    rest = "x" * BIG
    rest = rest.byteslice(io.syswrite(rest), rest.bytesize) until rest.empty?
  end
end
check("IO#print in a Thread fills a pipe while the main thread reads", BIG) { write_in_thread { |io| io.print("x" * (BIG / 2), "y" * (BIG / 2)) } }
check("IO#puts in a Thread fills a pipe while the main thread reads", BIG + 1) { write_in_thread { |io| io.puts("x" * BIG) } }
check("IO#puts with arrays, nil and a trailing newline", "1\n2\n3\n\nlast\n") do
  reader, writer = IO.pipe
  thread = Thread.new { reader.read }
  writer.puts([1, [2, [3]]], nil, "last\n")
  writer.close
  thread.value
end
check("IO#puts without arguments", "\n") do
  reader, writer = IO.pipe
  thread = Thread.new { reader.read }
  writer.puts
  writer.close
  thread.value
end
check("IO#<< in a Thread fills a pipe while the main thread reads", BIG) { write_in_thread { |io| io << "x" * BIG } }
check("IO#<< returns the stream", true) do
  reader, writer = IO.pipe
  thread = Thread.new { reader.read }
  result = writer << "a"
  same = result.equal?(writer)
  writer.close
  thread.join
  same
end
check("IO#putc in a Thread fills a pipe while the main thread reads", 100000) { write_in_thread { |io| 100000.times { io.putc("x") } } }
check("IO#printf in a Thread fills a pipe while the main thread reads", 5) { write_in_thread { |io| io.printf("%05d", 7) } }
check_raises("IO#write to a stream not opened for writing", IOError, "not opened for writing") do
  reader, writer = IO.pipe
  Thread.new { reader.write("x") }.value
end
check_raises("IO#read from a stream not opened for reading", IOError, "not opened for reading") do
  reader, writer = IO.pipe
  Thread.new { writer.read }.value
end

check("IO.select waits for the writer", [true, true]) do
  reader, writer = IO.pipe
  thread = Thread.new do
    sleep 0.05
    writer.write("x")
  end
  ready = IO.select([reader])
  thread.join
  [ready[0][0].equal?(reader), ready[1].empty?]
end
check("IO.select times out while another Thread exists", nil) do
  reader, writer = IO.pipe
  other = Thread.new { sleep 5 }
  result = IO.select([reader], nil, nil, 0.1)
  other.kill
  result
end

check("IO#read lets main finish while a Thread stays blocked in read", true) do
  reader, writer = IO.pipe
  Thread.new { reader.read }
  true
end

check_finish
