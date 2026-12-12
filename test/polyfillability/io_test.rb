require_relative "check"

BASE = File.expand_path("../../tmp", File.dirname(File.expand_path(__FILE__)))
DIR = File.join(BASE, "io_test_dir")
system("rm", "-rf", DIR)
Dir.mkdir(DIR)
MIXED = File.join(DIR, "mixed.txt")
LINES = File.join(DIR, "lines.txt")
EMPTY = File.join(DIR, "empty.txt")
WIDE = File.join(DIR, "wide.txt")
PARA = File.join(DIR, "para.txt")
OUT = File.join(DIR, "out.txt")
File.write(MIXED, "a1\r\na2\n\n\nb1 b2\r\n\nlastéx")
File.write(LINES, "l1\nl2\nl3\n")
File.write(EMPTY, "")
File.write(WIDE, "café ééé x\n")
File.write(PARA, "\n\n\nx\n\ny\n\n\n\nz")

def gets_four(path, *args, **options)
  File.open(path, "rb:utf-8") do |file|
    result = []
    4.times { result << file.gets(*args, **options) }
    result
  end
end

observe("IO#gets default") { gets_four(MIXED) }
observe("IO#gets chomp") { gets_four(MIXED, chomp: true) }
observe("IO#gets nil") { gets_four(MIXED, nil) }
observe("IO#gets nil chomp") { gets_four(MIXED, nil, chomp: true) }
observe("IO#gets paragraph") { gets_four(MIXED, "") }
observe("IO#gets paragraph chomp") { gets_four(MIXED, "", chomp: true) }
observe("IO#gets separator") { gets_four(MIXED, "a") }
observe("IO#gets separator chomp") { gets_four(MIXED, "a", chomp: true) }
observe("IO#gets newline separator chomp") { gets_four(MIXED, "\n", chomp: true) }
observe("IO#gets crlf separator chomp") { gets_four(MIXED, "\r\n", chomp: true) }
observe("IO#gets long separator chomp") { gets_four(MIXED, "b1", chomp: true) }
observe("IO#gets multibyte separator") { gets_four(MIXED, "é") }
observe("IO#gets limit") { gets_four(MIXED, 2) }
observe("IO#gets limit chomp") { gets_four(MIXED, 2, chomp: true) }
observe("IO#gets limit zero") { gets_four(MIXED, 0) }
observe("IO#gets limit one") { gets_four(MIXED, 1) }
observe("IO#gets negative limit") { gets_four(MIXED, -1) }
observe("IO#gets separator and limit") { gets_four(MIXED, "\n", 3) }
observe("IO#gets separator and limit chomp") { gets_four(MIXED, "\n", 3, chomp: true) }
observe("IO#gets nil and limit") { gets_four(MIXED, nil, 5) }
observe("IO#gets paragraph and limit") { gets_four(MIXED, "", 4) }
observe("IO#gets paragraph and limit chomp") { gets_four(PARA, "", 3, chomp: true) }
observe("IO#gets multibyte limit") { gets_four(WIDE, 4) + gets_four(WIDE, 5) }
observe("IO#gets with #to_str separator") do
  holder = Object.new
  holder.define_singleton_method(:to_str) { "a" }
  gets_four(MIXED, holder)
end
observe("IO#gets with #to_int limit") do
  holder = Object.new
  holder.define_singleton_method(:to_int) { 2 }
  gets_four(MIXED, holder)
end
observe("IO#gets with a Float limit") { gets_four(MIXED, 1.5) }
observe("IO#gets with a Symbol") { gets_four(MIXED, :a) }
observe("IO#gets with three arguments") { gets_four(MIXED, "a", 1, 2) }
observe("IO#gets empty file") { gets_four(EMPTY) }
observe("IO#gets empty file limit zero") { gets_four(EMPTY, 0) }
observe("IO#gets leading newlines paragraph") { gets_four(PARA, "") }
observe("IO#gets leading newlines paragraph chomp") { gets_four(PARA, "", chomp: true) }
observe("IO#gets on a closed file") { file = File.open(LINES); file.close; file.gets }

observe("IO#readline") { File.open(LINES) { |file| [file.readline, file.readline, file.readline, (file.readline rescue [$!.class, $!.message])] } }
observe("IO#readline chomp") { File.open(LINES) { |file| file.readline(chomp: true) } }
observe("IO#readline separator limit") { File.open(LINES) { |file| file.readline("2", 100) } }
observe("IO#readline limit zero") { File.open(LINES) { |file| file.readline(0) } }

observe("IO#readlines") { File.open(MIXED) { |file| file.readlines } }
observe("IO#readlines chomp") { File.open(MIXED) { |file| file.readlines(chomp: true) } }
observe("IO#readlines separator") { File.open(MIXED) { |file| file.readlines("b") } }
observe("IO#readlines limit") { File.open(MIXED) { |file| file.readlines(3) } }
observe("IO#readlines separator limit") { File.open(MIXED) { |file| file.readlines("\n", 3) } }
observe("IO#readlines separator limit chomp") { File.open(MIXED) { |file| file.readlines("\n", 3, chomp: true) } }
observe("IO#readlines nil") { File.open(MIXED) { |file| file.readlines(nil) } }
observe("IO#readlines paragraph") { File.open(MIXED) { |file| file.readlines("") } }
observe("IO#readlines paragraph chomp") { File.open(MIXED) { |file| file.readlines("", chomp: true) } }
observe("IO#readlines limit zero") { File.open(MIXED) { |file| file.readlines(0) } }
observe("IO#readlines at the end") { File.open(LINES) { |file| file.read; file.readlines } }
observe("IO#readlines multibyte limit") { File.open(WIDE) { |file| file.readlines(4) } }
observe("IO#readlines after gets") { File.open(LINES) { |file| file.gets; file.readlines } }
observe("IO#readlines with a Symbol") { File.open(MIXED) { |file| file.readlines(:a) } }

observe("IO#each_line") { File.open(MIXED) { |file| lines = []; file.each_line { |line| lines << line }; lines } }
observe("IO#each_line chomp") { File.open(MIXED) { |file| lines = []; file.each_line(chomp: true) { |line| lines << line }; lines } }
observe("IO#each_line separator") { File.open(MIXED) { |file| lines = []; file.each_line("b") { |line| lines << line }; lines } }
observe("IO#each_line limit") { File.open(MIXED) { |file| lines = []; file.each_line(4) { |line| lines << line }; lines } }
observe("IO#each_line separator limit chomp") { File.open(MIXED) { |file| lines = []; file.each_line("\n", 3, chomp: true) { |line| lines << line }; lines } }
observe("IO#each_line paragraph chomp") { File.open(MIXED) { |file| lines = []; file.each_line("", chomp: true) { |line| lines << line }; lines } }
observe("IO#each_line limit zero") { File.open(MIXED) { |file| file.each_line(0) { } } }
observe("IO#each_line without a block") { File.open(MIXED) { |file| [file.each_line.class, file.each_line.to_a.size] } }
observe("IO#each_line without a block and chomp") { File.open(MIXED) { |file| file.each_line(chomp: true).to_a } }
observe("IO#each_line returns the IO") { File.open(LINES) { |file| file.each_line { }.equal?(file) } }
observe("IO#each_line break") { File.open(LINES) { |file| file.each_line { |line| break line } } }
observe("IO#each") { File.open(MIXED) { |file| lines = []; file.each(chomp: true) { |line| lines << line }; lines } }
observe("IO#each without a block") { File.open(LINES) { |file| file.each.to_a } }
observe("IO#each_line enumerable") { File.open(LINES) { |file| [file.map { |line| line.chomp }, file.first] } }
observe("IO#each_line lazy") { File.open(LINES) { |file| file.lazy.map(&:chomp).first(2) } }

observe("IO#lineno") { File.open(LINES) { |file| r = [file.lineno]; file.gets; r << file.lineno; file.gets; r << file.lineno; r } }
observe("IO#lineno after readlines") { File.open(LINES) { |file| file.readlines; file.lineno } }
observe("IO#lineno after each_line") { File.open(LINES) { |file| file.each_line { }; file.lineno } }
observe("IO#lineno after read") { File.open(LINES) { |file| file.read; file.lineno } }
observe("IO#lineno after getc") { File.open(LINES) { |file| file.getc; file.lineno } }
observe("IO#lineno at the end") { File.open(LINES) { |file| 5.times { file.gets }; file.lineno } }
observe("IO#lineno after a limit zero gets") { File.open(LINES) { |file| file.gets(0); file.lineno } }
observe("IO#lineno after a limited gets") { File.open(LINES) { |file| file.gets(1); file.gets(1); file.lineno } }
observe("IO#lineno= ") { File.open(LINES) { |file| file.lineno = 10; file.gets; file.lineno } }
observe("IO#lineno= returns") { File.open(LINES) { |file| (file.lineno = 4) } }
observe("IO#lineno= with a String") { File.open(LINES) { |file| file.lineno = "x" } }
observe("IO#lineno= with #to_int") do
  holder = Object.new
  holder.define_singleton_method(:to_int) { 6 }
  File.open(LINES) { |file| file.lineno = holder; file.lineno }
end
observe("IO#lineno on a closed file") { file = File.open(LINES); file.close; file.lineno }
observe("IO#lineno= on a closed file") { file = File.open(LINES); file.close; file.lineno = 1 }
observe("IO#rewind resets lineno") { File.open(LINES) { |file| file.gets; file.gets; r = file.rewind; [r, file.lineno, file.gets] } }
observe("IO#seek keeps lineno") { File.open(LINES) { |file| file.gets; file.seek(0); [file.lineno, file.gets, file.lineno] } }
observe("IO#pos= keeps lineno") { File.open(LINES) { |file| file.gets; file.pos = 0; file.lineno } }
observe("IO#lineno is per file") { File.open(LINES) { |a| File.open(MIXED) { |b| a.gets; a.gets; b.gets; [a.lineno, b.lineno] } } }

observe("$. after IO#gets") { File.open(LINES) { |file| file.gets; file.gets; $. } }
observe("$. after IO#gets on another file") { File.open(LINES) { |a| File.open(MIXED) { |b| a.gets; a.gets; b.gets; $. } } }
observe("$. after IO#readlines") { File.open(LINES) { |file| file.readlines; $. } }
observe("$. after IO#each_line") { File.open(LINES) { |file| file.each_line { |line| }; $. } }
observe("$. inside IO#each_line") { File.open(LINES) { |file| seen = []; file.each_line { |line| seen << $. }; seen } }
observe("$. after IO#readline") { File.open(LINES) { |file| file.readline; $. } }
observe("$. after IO#gets at the end") { File.open(LINES) { |file| 5.times { file.gets }; $. } }
observe("$. after lineno=") { File.open(LINES) { |file| file.gets; file.lineno = 9; $. } }
observe("$. after rewind") { File.open(LINES) { |file| file.gets; file.rewind; $. } }
observe("$_ after IO#gets") { File.open(LINES) { |file| file.gets; $_ } }
observe("$_ after IO#gets at the end") { File.open(LINES) { |file| 4.times { file.gets }; $_ } }
observe("$_ after IO#readline") { File.open(LINES) { |file| file.readline; file.readline; $_ } }
observe("$_ after IO#readlines") { File.open(LINES) { |file| file.gets; file.readlines; $_ } }
observe("$_ after IO#each_line") { File.open(LINES) { |file| file.gets; file.each_line { }; $_ } }

observe("IO#each_codepoint") { File.open(WIDE) { |file| codes = []; file.each_codepoint { |code| codes << code }; codes } }
observe("IO#each_codepoint without a block") { File.open(WIDE) { |file| file.each_codepoint.first(6) } }
observe("IO#each_codepoint returns the IO") { File.open(WIDE) { |file| file.each_codepoint { }.equal?(file) } }
observe("IO#each_codepoint after a read") { File.open(WIDE) { |file| file.getc; file.each_codepoint.first(3) } }

observe("IO#readpartial") { File.open(LINES) { |file| [file.readpartial(4), file.readpartial(100), (file.readpartial(4) rescue [$!.class, $!.message])] } }
observe("IO#readpartial after gets") { File.open(LINES) { |file| file.gets; file.readpartial(100) } }
observe("IO#readpartial with a buffer") { File.open(LINES) { |file| buffer = +"zzz"; result = file.readpartial(4, buffer); [result, buffer, result.equal?(buffer)] } }
observe("IO#readpartial zero") { File.open(LINES) { |file| [file.readpartial(0), file.pos] } }
observe("IO#readpartial zero with a buffer") { File.open(LINES) { |file| buffer = +"zzz"; [file.readpartial(0, buffer), buffer] } }
observe("IO#readpartial negative") { File.open(LINES) { |file| file.readpartial(-1) } }
observe("IO#readpartial with a String length") { File.open(LINES) { |file| file.readpartial("x") } }
observe("IO#readpartial at the end of an empty file") { File.open(EMPTY) { |file| file.readpartial(4) } }
observe("IO#readpartial on a pipe") do
  reader, writer = IO.pipe
  writer.write("abcdef")
  writer.close
  result = [reader.readpartial(4), reader.readpartial(100), (reader.readpartial(4) rescue [$!.class, $!.message])]
  reader.close
  result
end
observe("IO#readpartial on a pipe returns what is there") do
  reader, writer = IO.pipe
  writer.write("ab")
  result = reader.readpartial(100)
  writer.close
  reader.close
  result
end
observe("IO#readpartial_after_buffered_reads returns what the buffer holds") do
  reader, writer = IO.pipe
  writer.write("abcdef")
  result = [reader.getc, reader.readpartial(100)]
  writer.write("gh")
  result << reader.readpartial(100)
  writer.close
  reader.close
  result
end
observe("IO#readpartial_after_buffered_reads takes no more than asked") do
  reader, writer = IO.pipe
  writer.write("abcdef\nxyz")
  line = reader.gets
  result = [line, reader.readpartial(2), reader.readpartial(100)]
  writer.close
  reader.close
  result
end

observe("IO#external_encoding read") { File.open(LINES, "r") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding binary read") { File.open(LINES, "rb") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding write") { File.open(OUT, "w") { |file| file.external_encoding.inspect } }
observe("IO#external_encoding binary write") { File.open(OUT, "wb") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding read write") { File.open(OUT, "r+") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding append") { File.open(OUT, "a") { |file| file.external_encoding.inspect } }
observe("IO#external_encoding with a mode encoding") { File.open(LINES, "r:ISO-8859-1") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding with a write mode encoding") { File.open(OUT, "w:ISO-8859-1") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding with an encoding option") { File.open(LINES, "r", encoding: "ISO-8859-1") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding with an external_encoding option") { File.open(LINES, "r", external_encoding: "Shift_JIS") { |file| file.external_encoding.to_s } }
observe("IO#external_encoding after binmode") { File.open(LINES, "r") { |file| file.binmode; file.external_encoding.to_s } }
observe("IO#external_encoding after set_encoding") { File.open(LINES, "r") { |file| file.set_encoding("ISO-8859-1"); file.external_encoding.to_s } }
observe("IO#external_encoding with a default_external") do
  Encoding.default_external = "Windows-31J"
  result = File.open(LINES, "r") { |file| file.external_encoding.to_s }
  Encoding.default_external = "UTF-8"
  result
end
observe("IO#external_encoding of the standard streams") { [$stdin.external_encoding.to_s, $stdout.external_encoding.inspect, $stderr.external_encoding.inspect] }
observe("IO#internal_encoding") { File.open(LINES, "r") { |file| file.internal_encoding.inspect } }
observe("IO#internal_encoding with a mode") { File.open(LINES, "r:ISO-8859-1:UTF-8") { |file| [file.external_encoding.to_s, file.internal_encoding.to_s] } }
observe("IO#internal_encoding with an option") { File.open(LINES, "r", internal_encoding: "UTF-8", external_encoding: "ISO-8859-1") { |file| [file.external_encoding.to_s, file.internal_encoding.to_s] } }
observe("IO#internal_encoding with the same encoding") { File.open(LINES, "r:UTF-8:UTF-8") { |file| file.internal_encoding.inspect } }
observe("IO#internal_encoding with a default_internal") do
  Encoding.default_internal = "UTF-8"
  result = File.open(LINES, "r:ISO-8859-1") { |file| file.internal_encoding.to_s }
  Encoding.default_internal = nil
  result
end
observe("IO#set_encoding returns the IO") { File.open(LINES) { |file| file.set_encoding("UTF-8").equal?(file) } }
observe("IO#set_encoding with two names") { File.open(LINES) { |file| file.set_encoding("ISO-8859-1", "UTF-8"); [file.external_encoding.to_s, file.internal_encoding.to_s] } }
observe("IO#set_encoding with a combined name") { File.open(LINES) { |file| file.set_encoding("ISO-8859-1:UTF-8"); [file.external_encoding.to_s, file.internal_encoding.to_s] } }
observe("IO#set_encoding with an Encoding") { File.open(LINES) { |file| file.set_encoding(Encoding::Shift_JIS); file.external_encoding.to_s } }
observe("IO#set_encoding with nil") { File.open(LINES, "r:ISO-8859-1") { |file| file.set_encoding(nil); file.external_encoding.to_s } }
observe("IO#set_encoding with an unknown name") { File.open(LINES) { |file| file.set_encoding("nonesuch") } }
observe("IO#set_encoding with an option hash") { File.open(LINES) { |file| file.set_encoding("ISO-8859-1", "UTF-8", {}); file.external_encoding.to_s } }
observe("IO#set_encoding with the same encoding") { File.open(LINES) { |file| file.set_encoding("UTF-8", "UTF-8"); file.internal_encoding.inspect } }

observe("IO#stat") { File.open(LINES) { |file| stat = file.stat; [stat.class, stat.size, stat.file?, stat.directory?, stat.mtime == File.mtime(LINES)] } }
observe("IO#stat of a pipe") do
  reader, writer = IO.pipe
  result = [reader.stat.pipe?, writer.stat.pipe?, reader.stat.file?]
  reader.close
  writer.close
  result
end
observe("IO#stat of the standard input") { $stdin.stat.class }
observe("IO#stat of a closed file") { file = File.open(LINES); file.close; file.stat }
observe("IO#stat_of_an_unlinked_file answers from the descriptor") do
  File.write(OUT, "hello")
  file = File.open(OUT)
  File.delete(OUT)
  stat = file.stat
  file.close
  [stat.file?, stat.size, stat.nlink]
end

observe("IO#to_io") { File.open(LINES) { |file| file.to_io.equal?(file) } }
observe("IO#to_io of a pipe") { reader, writer = IO.pipe; result = reader.to_io.equal?(reader); reader.close; writer.close; result }

observe("IO.foreach") { lines = []; IO.foreach(MIXED) { |line| lines << line }; lines }
observe("IO.foreach chomp") { lines = []; IO.foreach(MIXED, chomp: true) { |line| lines << line }; lines }
observe("IO.foreach separator limit") { lines = []; IO.foreach(MIXED, "\n", 3) { |line| lines << line }; lines }
observe("IO.foreach paragraph chomp") { lines = []; IO.foreach(MIXED, "", chomp: true) { |line| lines << line }; lines }
observe("IO.foreach returns nil") { IO.foreach(LINES) { } }
observe("IO.foreach without a block") { enum = IO.foreach(LINES); [enum.class, enum.to_a] }
observe("IO.foreach without a block and chomp") { IO.foreach(LINES, chomp: true).to_a }
observe("IO.foreach with a mode") { lines = []; IO.foreach(LINES, mode: "rb") { |line| lines << line }; lines }
observe("IO.foreach limit zero") { IO.foreach(LINES, 0) { } }
observe("IO.foreach with a missing file") { IO.foreach(File.join(DIR, "missing")) { } }
observe("IO.readlines") { IO.readlines(MIXED) }
observe("IO.readlines chomp") { IO.readlines(MIXED, chomp: true) }
observe("IO.readlines separator limit chomp") { IO.readlines(MIXED, "\n", 3, chomp: true) }
observe("IO.readlines paragraph chomp") { IO.readlines(MIXED, "", chomp: true) }
observe("IO.readlines nil") { IO.readlines(MIXED, nil) }
observe("IO.readlines limit") { IO.readlines(MIXED, 4) }
observe("IO.readlines limit zero") { IO.readlines(LINES, 0) }
observe("IO.readlines with a missing file") { IO.readlines(File.join(DIR, "missing")) }
observe("File.foreach") { lines = []; File.foreach(LINES, chomp: true) { |line| lines << line }; lines }
observe("File.foreach without a block") { enum = File.foreach(LINES); [enum.class, enum.to_a] }
observe("File.readlines") { File.readlines(MIXED, chomp: true) }
observe("File.readlines limit") { File.readlines(MIXED, 4) }

observe("IO.copy_stream between paths") { File.delete(OUT) if File.exist?(OUT); [IO.copy_stream(LINES, OUT), File.read(OUT)] }
observe("IO.copy_stream with a length") { [IO.copy_stream(LINES, OUT, 5), File.read(OUT)] }
observe("IO.copy_stream with a length and an offset") { [IO.copy_stream(LINES, OUT, 4, 3), File.read(OUT)] }
observe("IO.copy_stream with an offset") { [IO.copy_stream(LINES, OUT, nil, 3), File.read(OUT)] }
observe("IO.copy_stream with a length beyond the end") { [IO.copy_stream(LINES, OUT, 1000), File.read(OUT)] }
observe("IO.copy_stream from an empty file") { [IO.copy_stream(EMPTY, OUT), File.read(OUT)] }
observe("IO.copy_stream from an IO") { File.open(LINES) { |source| [IO.copy_stream(source, OUT), File.read(OUT)] } }
observe("IO.copy_stream from an IO keeps the position") { File.open(LINES) { |source| source.gets; [IO.copy_stream(source, OUT), File.read(OUT)] } }
observe("IO.copy_stream from an IO with an offset keeps the position") { File.open(LINES) { |source| source.gets; [IO.copy_stream(source, OUT, 3, 0), source.pos, File.read(OUT)] } }
observe("IO.copy_stream to an IO") { File.open(OUT, "w") { |destination| IO.copy_stream(LINES, destination); destination.write("!") }; File.read(OUT) }
observe("IO.copy_stream between pipes") do
  reader, writer = IO.pipe
  writer.write("pipe data")
  writer.close
  target = File.open(OUT, "w")
  count = IO.copy_stream(reader, target)
  target.close
  reader.close
  [count, File.read(OUT)]
end
observe("IO.copy_stream with a missing source") { IO.copy_stream(File.join(DIR, "missing"), OUT) }
observe("IO.copy_stream with a Pathname-like") do
  holder = Object.new
  holder.define_singleton_method(:to_path) { LINES }
  [IO.copy_stream(holder, OUT), File.read(OUT)]
end
observe("File.copy_stream") { [File.copy_stream(LINES, OUT), File.read(OUT)] }
observe("IO.copy_stream with a StringIO") do
  require "stringio"
  source = StringIO.new("stringio data")
  destination = StringIO.new
  [IO.copy_stream(source, destination), destination.string]
end

system("rm", "-rf", DIR)
check_finish
