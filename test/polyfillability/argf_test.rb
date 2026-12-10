require_relative "check"

BASE = File.expand_path("../../tmp", File.dirname(File.expand_path(__FILE__)))
DIR = File.join(BASE, "argf_test_dir")
system("rm", "-rf", DIR)
Dir.mkdir(DIR)
A = File.join(DIR, "a.txt")
B = File.join(DIR, "b.txt")
C = File.join(DIR, "c.txt")
E = File.join(DIR, "empty.txt")
M = File.join(DIR, "missing.txt")
File.write(A, "a1\na2\n")
File.write(B, "b1\nb2")
File.write(C, "c1\r\nc2\n\nc3\n")
File.write(E, "")

def drain
  ARGV.clear
  ARGF.skip
  ARGF.close
  ARGF.lineno = 0
end

observe("class") { ARGF.class.to_s }
observe("inspect") { [ARGF.to_s, ARGF.inspect] }
observe("equal $<") { $<.equal?(ARGF) }
observe("argv") { ARGF.argv.equal?(ARGV) }
observe("filename initial") { ARGF.filename }
observe("$FILENAME") { $FILENAME }
observe("file initial") { ARGF.file.equal?($stdin) }
observe("lineno initial") { ARGF.lineno }
observe("binmode?") { ARGF.binmode? }
observe("inplace_mode") { ARGF.inplace_mode }
observe("eof? initial") { ARGF.eof? }
observe("closed? initial") { ARGF.closed? }
observe("external_encoding") { ARGF.external_encoding.to_s }
observe("internal_encoding") { ARGF.internal_encoding.inspect }
observe("gets stdin eof") { ARGF.gets }
observe("read stdin eof") { ARGF.read }
observe("readlines stdin eof") { ARGF.readlines }
observe("readline stdin eof") { ARGF.readline }
observe("getc stdin eof") { ARGF.getc }
observe("getbyte stdin eof") { ARGF.getbyte }
observe("readchar stdin eof") { ARGF.readchar }
observe("readbyte stdin eof") { ARGF.readbyte }
observe("read(3) stdin eof") { ARGF.read(3) }
observe("readpartial stdin eof") { ARGF.readpartial(3) }
observe("read_nonblock stdin eof") { ARGF.read_nonblock(3) }
observe("read_nonblock noexc stdin eof") { ARGF.read_nonblock(3, exception: false) }
observe("each_line stdin eof") { r = []; ARGF.each_line { |l| r << l }; r }
observe("Kernel#gets stdin eof") { gets }
observe("Kernel#readlines stdin eof") { readlines }
observe("Kernel#readline stdin eof") { readline }

drain
ARGV.replace([A, B])
observe("filename after replace") { ARGF.filename }
observe("$FILENAME after replace") { $FILENAME }
observe("argv after open") { ARGV.map { |x| x.sub(DIR, "DIR") } }
observe("file class") { ARGF.file.class }
observe("gets 1") { ARGF.gets }
observe("lineno 1") { [ARGF.lineno, $.] }
observe("gets 2") { [ARGF.gets, ARGF.filename.sub(DIR, "DIR")] }
observe("eof? at end of a") { ARGF.eof? }
observe("gets 3") { [ARGF.gets, ARGF.filename.sub(DIR, "DIR")] }
observe("lineno 3") { ARGF.lineno }
observe("gets 4") { ARGF.gets }
observe("eof? at end of b") { ARGF.eof? }
observe("gets 5") { ARGF.gets }
observe("gets 6") { ARGF.gets }
observe("lineno end") { ARGF.lineno }
observe("filename end") { ARGF.filename.sub(DIR, "DIR") }
observe("argv end") { ARGV }
observe("$_ after nil gets") { $_ }
observe("$. end") { $. }

drain
ARGV.replace([A, B])
observe("readlines all") { ARGF.readlines }
observe("lineno after readlines") { ARGF.lineno }
observe("readlines again") { ARGF.readlines }
observe("filename after readlines") { ARGF.filename }

drain
ARGV.replace([A, B])
observe("to_a") { ARGF.to_a }
drain
ARGV.replace([A, B])
observe("read all") { ARGF.read }
observe("read again") { ARGF.read }
observe("read(2) again") { ARGF.read(2) }
drain
ARGV.replace([A, B])
observe("read(2) x4") { [ARGF.read(2), ARGF.read(2), ARGF.read(2), ARGF.read(2)] }
observe("read(4) spans") { drain; ARGV.replace([A, B]); [ARGF.read(4), ARGF.read(4), ARGF.read(4), ARGF.read(4), ARGF.read(4)] }
observe("read(100) spans all") { drain; ARGV.replace([A, B]); [ARGF.read(100), ARGF.read(100)] }
observe("read with buffer") { drain; ARGV.replace([A]); b = +"zzz"; r = ARGF.read(3, b); [r, b, r.equal?(b)] }
observe("read(0)") { drain; ARGV.replace([A]); ARGF.read(0) }
observe("read bad length") { drain; ARGV.replace([A]); ARGF.read("x") }
observe("read neg length") { drain; ARGV.replace([A]); ARGF.read(-1) }
observe("each_line") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line { |l| r << [l, ARGF.lineno, ARGF.filename.sub(DIR, "DIR")] }; r }
observe("each_line chomp") { drain; ARGV.replace([A, B, C]); r = []; ARGF.each_line(chomp: true) { |l| r << l }; r }
observe("each_line enum") { drain; ARGV.replace([A, B]); ARGF.each_line.to_a }
observe("each_line enum class") { drain; ARGV.replace([A]); ARGF.each_line.class }
observe("each") { drain; ARGV.replace([A, B]); r = []; ARGF.each { |l| r << l }; r }
observe("each returns") { drain; ARGV.replace([A]); ARGF.each { }.equal?(ARGF) }
observe("each_line sep") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line("1") { |l| r << l }; r }
observe("each_line limit") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line(2) { |l| r << l }; r }
observe("each_line break") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line { |l| r << l; break if r.size == 2 }; [r, ARGV.size, ARGF.filename.sub(DIR, "DIR")] }
observe("each_line skip") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line { |l| r << l; ARGF.skip }; r }
observe("each_line close") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line { |l| r << l; ARGF.close }; [r, ARGF.lineno] }
observe("each_byte") { drain; ARGV.replace([A, B]); r = []; ARGF.each_byte { |b| r << b }; r.size }
observe("each_char") { drain; ARGV.replace([A, B]); r = []; ARGF.each_char { |b| r << b }; r.join }
observe("each_codepoint") { drain; ARGV.replace([B]); r = []; ARGF.each_codepoint { |b| r << b }; r }
observe("each_byte enum") { drain; ARGV.replace([B]); ARGF.each_byte.first(3) }
observe("each_char enum") { drain; ARGV.replace([B]); ARGF.each_char.first(3) }
observe("each_codepoint enum") { drain; ARGV.replace([B]); ARGF.each_codepoint.first(3) }
observe("getc") { drain; ARGV.replace([A, B]); r = []; 20.times { r << ARGF.getc }; r }
observe("getbyte") { drain; ARGV.replace([B, A]); r = []; 20.times { r << ARGF.getbyte }; r }
observe("readchar") { drain; ARGV.replace([B]); r = []; 7.times { r << (ARGF.readchar rescue $!.class) }; r }
observe("readbyte") { drain; ARGV.replace([B]); r = []; 7.times { r << (ARGF.readbyte rescue $!.class) }; r }
observe("readline") { drain; ARGV.replace([A]); r = []; 3.times { r << (ARGF.readline rescue [$!.class, $!.message]) }; r }
observe("readline chomp") { drain; ARGV.replace([A]); ARGF.readline(chomp: true) }
observe("readline sep") { drain; ARGV.replace([A]); ARGF.readline("2") }
observe("gets chomp") { drain; ARGV.replace([C]); [ARGF.gets(chomp: true), ARGF.gets(chomp: true), ARGF.gets(chomp: true), ARGF.gets(chomp: true)] }
observe("gets nil") { drain; ARGV.replace([A, B]); [ARGF.gets(nil), ARGF.gets(nil), ARGF.gets(nil)] }
observe("gets para") { drain; ARGV.replace([C]); [ARGF.gets(""), ARGF.gets(""), ARGF.gets("")] }
observe("gets limit") { drain; ARGV.replace([A, B]); [ARGF.gets(1), ARGF.gets(1), ARGF.gets(100), ARGF.gets(100)] }
observe("gets sep limit") { drain; ARGV.replace([A, B]); [ARGF.gets("2", 3), ARGF.gets("2", 3), ARGF.gets("2", 3), ARGF.gets("2", 3)] }
observe("$_ set by gets") { drain; ARGV.replace([A]); ARGF.gets; $_ }
observe("$_ set by Kernel#gets") { drain; ARGV.replace([A]); gets; $_ }
observe("Kernel#gets") { drain; ARGV.replace([A, B]); [gets, gets, gets, gets, gets] }
observe("Kernel#gets chomp") { drain; ARGV.replace([A]); gets(chomp: true) }
observe("Kernel#readlines") { drain; ARGV.replace([A, B]); readlines }
observe("Kernel#readlines chomp") { drain; ARGV.replace([A, B]); readlines(chomp: true) }
observe("Kernel#readline") { drain; ARGV.replace([A]); [readline, readline, (readline rescue $!.class)] }
observe("Kernel#readline $_") { drain; ARGV.replace([A]); readline; $_ }
observe("$. via Kernel#gets") { drain; ARGV.replace([A, B]); gets; gets; gets; $. }
observe("readlines chomp") { drain; ARGV.replace([A, B]); ARGF.readlines(chomp: true) }
observe("readlines limit") { drain; ARGV.replace([A, B]); ARGF.readlines(2) }
observe("readlines sep") { drain; ARGV.replace([A, B]); ARGF.readlines("1") }
observe("readlines nil") { drain; ARGV.replace([A, B]); ARGF.readlines(nil) }
observe("readlines para") { drain; ARGV.replace([C]); ARGF.readlines("") }
observe("readlines in each_line cross") { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.readlines }
observe("missing file") { drain; ARGV.replace([M]); ARGF.gets }
observe("missing file argv") { drain; ARGV.replace([M, A]); (ARGF.gets rescue nil); ARGV.map { |x| x.sub(DIR, "DIR") } }
observe("missing then ok") { drain; ARGV.replace([M, A]); (ARGF.gets rescue nil); ARGF.gets }
observe("missing filename") { drain; ARGV.replace([M]); ARGF.filename }
observe("missing readlines") { drain; ARGV.replace([A, M]); ARGF.readlines }
observe("missing read") { drain; ARGV.replace([A, M]); ARGF.read }
observe("missing each_line") { drain; ARGV.replace([A, M]); r = []; (ARGF.each_line { |l| r << l } rescue r << $!.class); r }
observe("empty file") { drain; ARGV.replace([E, A]); [ARGF.gets, ARGF.filename.sub(DIR, "DIR")] }
observe("empty only") { drain; ARGV.replace([E]); [ARGF.gets, ARGF.read, ARGF.eof?] }
observe("empty read") { drain; ARGV.replace([E]); [ARGF.read, ARGF.read] }
observe("empty read(3)") { drain; ARGV.replace([E]); [ARGF.read(3), ARGF.read(3)] }
observe("dash is stdin") { drain; ARGV.replace(["-", A]); [ARGF.gets, ARGF.filename, ARGF.gets] }
observe("dash file") { drain; ARGV.replace(["-"]); ARGF.file.equal?($stdin) }
observe("to_io") { drain; ARGV.replace([A]); ARGF.to_io.class }
observe("to_i") { drain; ARGV.replace([A]); ARGF.to_i.class }
observe("fileno") { drain; ARGV.replace([A]); ARGF.fileno.class }
observe("to_i none") { drain; ARGF.to_i.class }
observe("eof?") { drain; ARGV.replace([A]); r = [ARGF.eof?]; ARGF.read; r << ARGF.eof?; r }
observe("eof") { drain; ARGV.replace([A]); ARGF.eof }
observe("eof? mid") { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.gets; ARGF.eof? }
observe("skip") { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.skip; [ARGF.gets, ARGF.filename.sub(DIR, "DIR")] }
observe("skip returns") { drain; ARGV.replace([A]); ARGF.skip.equal?(ARGF) }
observe("skip at start") { drain; ARGV.replace([A, B]); ARGF.skip; ARGF.gets }
observe("close") { drain; ARGV.replace([A, B]); ARGF.gets; r = [ARGF.close.equal?(ARGF), ARGF.lineno]; r << ARGF.gets; r }
observe("close lineno") { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.gets; ARGF.close; ARGF.lineno }
observe("closed?") { drain; ARGV.replace([A]); [ARGF.closed?, (ARGF.close; ARGF.closed?)] }
observe("lineno=") { drain; ARGV.replace([A]); ARGF.lineno = 10; ARGF.gets; [ARGF.lineno, $.] }
observe("lineno= returns") { (ARGF.lineno = 5) }
observe("rewind") { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.gets; ARGF.gets; r = ARGF.rewind; [r, ARGF.gets, ARGF.lineno] }
observe("rewind none") { drain; ARGF.rewind }
observe("pos") { drain; ARGV.replace([A]); ARGF.gets; [ARGF.pos, ARGF.tell] }
observe("pos none") { drain; ARGF.pos }
observe("tell none") { drain; ARGF.tell }
observe("pos=") { drain; ARGV.replace([A]); ARGF.pos = 3; ARGF.gets }
observe("pos= none") { drain; ARGF.pos = 3 }
observe("seek") { drain; ARGV.replace([A]); ARGF.seek(3); ARGF.gets }
observe("seek cur") { drain; ARGV.replace([A]); ARGF.gets; ARGF.seek(1, IO::SEEK_CUR); ARGF.gets }
observe("seek none") { drain; ARGF.seek(1) }
observe("readpartial") { drain; ARGV.replace([A, B]); [ARGF.readpartial(4), ARGF.readpartial(4), ARGF.readpartial(4), (ARGF.readpartial(4) rescue $!.class)] }
observe("readpartial buf") { drain; ARGV.replace([A]); b = +"x"; r = ARGF.readpartial(2, b); [r, b, r.equal?(b)] }
observe("readpartial none") { drain; ARGF.readpartial(2) }
observe("read_nonblock") { drain; ARGV.replace([A, B]); [ARGF.read_nonblock(4), ARGF.read_nonblock(4), ARGF.read_nonblock(4), (ARGF.read_nonblock(4) rescue $!.class)] }
observe("read_nonblock noexc") { drain; ARGV.replace([A]); [ARGF.read_nonblock(100), ARGF.read_nonblock(100, exception: false)] }
observe("write") { drain; ARGV.replace([A]); ARGF.gets; ARGF.write("x") }
observe("write none") { drain; ARGF.write("x") }
observe("puts none") { drain; ARGF.puts("x") }
observe("print none") { drain; ARGF.print("x") }
observe("printf none") { drain; ARGF.printf("x") }
observe("putc none") { drain; ARGF.putc("x") }
observe("puts open") { drain; ARGV.replace([A]); ARGF.gets; ARGF.puts("x") }
observe("to_write_io none") { drain; ARGF.to_write_io }
observe("to_write_io") { drain; ARGV.replace([A]); ARGF.gets; ARGF.to_write_io.class }
observe("binmode") { drain; ARGV.replace([A]); [ARGF.binmode.equal?(ARGF), ARGF.binmode?] }
observe("binmode after") { ARGF.binmode? }
observe("set_encoding none") { drain; ARGF.set_encoding("UTF-8") }
observe("set_encoding") { drain; ARGV.replace([A]); [ARGF.set_encoding("UTF-8").equal?(ARGF), ARGF.external_encoding.to_s, ARGF.internal_encoding] }
observe("set_encoding ext:int") { drain; ARGV.replace([A]); ARGF.set_encoding("ISO-8859-1:UTF-8"); [ARGF.external_encoding.to_s, ARGF.internal_encoding.to_s] }
observe("set_encoding two") { drain; ARGV.replace([A]); ARGF.set_encoding("ISO-8859-1", "UTF-8"); [ARGF.external_encoding.to_s, ARGF.internal_encoding.to_s] }
observe("argv modified while reading") { drain; ARGV.replace([A]); ARGF.gets; ARGV.push(B); [ARGF.gets, ARGF.gets, ARGF.gets] }
observe("ARGV appended after end") { drain; ARGV.replace([A]); ARGF.read; ARGV.replace([B]); ARGF.read }
observe("filename sequence") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line { |l| r << ARGF.filename.sub(DIR, "DIR") }; r }
observe("each_line lineno sequence") { drain; ARGV.replace([A, B]); r = []; ARGF.each_line { |l| r << ARGF.lineno }; r }
observe("lineno across readlines") { drain; ARGV.replace([A]); ARGF.gets; ARGF.readlines; ARGF.lineno }
observe("enumerable") { drain; ARGV.replace([A, B]); ARGF.map { |l| l.chomp } }
observe("enumerable first") { drain; ARGV.replace([A, B]); ARGF.first }
observe("enumerable first 3") { drain; ARGV.replace([A, B]); ARGF.first(3) }
observe("enumerable select") { drain; ARGV.replace([A, B]); ARGF.select { |l| l.start_with?("b") } }
observe("enumerable each_with_index") { drain; ARGV.replace([A, B]); r = []; ARGF.each_with_index { |l, i| r << [l, i] }; r }
observe("enumerable count") { drain; ARGV.replace([A, B]); ARGF.count }
observe("enumerable lazy") { drain; ARGV.replace([A, B]); ARGF.lazy.map(&:chomp).first(2) }
observe("each_line after eof") { drain; ARGV.replace([A]); ARGF.each_line { }; ARGF.each_line { |l| } .equal?(ARGF) }
observe("$FILENAME end") { $FILENAME.sub(DIR, "DIR") }
observe("Kernel gets owner") { method(:gets).owner }
observe("Kernel gets arity") { method(:gets).arity }
observe("Enumerable") { ARGF.is_a?(Enumerable) }

observe("ARGF.class instance methods") { ARGF.class.instance_methods(false).sort - [:inplace_mode=] }
observe("ARGF.class name") { ARGF.class.name }
observe("ARGF.class ancestors") { ARGF.class.ancestors.include?(Enumerable) }
observe("$< is ARGF") { $<.equal?(ARGF) }
observe("$FILENAME") { drain; ARGV.replace([A]); ARGF.gets; $FILENAME == A }
observe("Kernel#gets is private") { [Object.new.respond_to?(:gets), Object.new.respond_to?(:gets, true), Kernel.respond_to?(:gets)] }
observe("Kernel#readline is private") { [Object.new.respond_to?(:readline), Object.new.respond_to?(:readline, true), Kernel.respond_to?(:readline)] }
observe("Kernel#readlines is private") { [Object.new.respond_to?(:readlines), Object.new.respond_to?(:readlines, true), Kernel.respond_to?(:readlines)] }
observe("Kernel#gets with no files") { drain; gets }

{
  "argv" => -> { ARGF.argv.equal?(ARGV) },
  "binmode" => -> { drain; ARGV.replace([A]); ARGF.binmode.equal?(ARGF) },
  "binmode?" => -> { ARGF.binmode? },
  "close" => -> { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.close.equal?(ARGF) },
  "closed?" => -> { drain; ARGV.replace([A]); ARGF.closed? },
  "each" => -> { drain; ARGV.replace([A, B]); ARGF.each.to_a },
  "each_byte" => -> { drain; ARGV.replace([B]); ARGF.each_byte.to_a },
  "each_char" => -> { drain; ARGV.replace([B]); ARGF.each_char.to_a },
  "each_codepoint" => -> { drain; ARGV.replace([B]); ARGF.each_codepoint.to_a },
  "each_line" => -> { drain; ARGV.replace([A, B]); ARGF.each_line.to_a },
  "eof" => -> { drain; ARGV.replace([A]); ARGF.eof },
  "eof?" => -> { drain; ARGV.replace([A]); ARGF.eof? },
  "external_encoding" => -> { ARGF.external_encoding.to_s },
  "file" => -> { drain; ARGV.replace([A]); ARGF.file.class },
  "filename" => -> { drain; ARGV.replace([A]); ARGF.filename == A },
  "fileno" => -> { drain; ARGV.replace([A]); ARGF.fileno.class },
  "getbyte" => -> { drain; ARGV.replace([A]); ARGF.getbyte },
  "getc" => -> { drain; ARGV.replace([A]); ARGF.getc },
  "gets" => -> { drain; ARGV.replace([A]); ARGF.gets },
  "inplace_mode" => -> { ARGF.inplace_mode },
  "inspect" => -> { ARGF.inspect },
  "internal_encoding" => -> { ARGF.internal_encoding.to_s },
  "lineno" => -> { ARGF.lineno },
  "lineno=" => -> { ARGF.lineno = 7 },
  "path" => -> { drain; ARGV.replace([A]); ARGF.path == A },
  "pos" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.pos },
  "pos=" => -> { drain; ARGV.replace([A]); ARGF.pos = 3; ARGF.gets },
  "print" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.print("x") },
  "printf" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.printf("x") },
  "putc" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.putc("x") },
  "puts" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.puts("x") },
  "read" => -> { drain; ARGV.replace([A, B]); ARGF.read },
  "read_nonblock" => -> { drain; ARGV.replace([A]); ARGF.read_nonblock(3) },
  "readbyte" => -> { drain; ARGV.replace([A]); ARGF.readbyte },
  "readchar" => -> { drain; ARGV.replace([A]); ARGF.readchar },
  "readline" => -> { drain; ARGV.replace([A]); ARGF.readline },
  "readlines" => -> { drain; ARGV.replace([A, B]); ARGF.readlines },
  "readpartial" => -> { drain; ARGV.replace([A]); ARGF.readpartial(3) },
  "rewind" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.rewind },
  "seek" => -> { drain; ARGV.replace([A]); ARGF.seek(3); ARGF.gets },
  "set_encoding" => -> { drain; ARGV.replace([A]); ARGF.set_encoding("UTF-8").equal?(ARGF) },
  "skip" => -> { drain; ARGV.replace([A, B]); ARGF.gets; ARGF.skip.equal?(ARGF); ARGF.gets },
  "tell" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.tell },
  "to_a" => -> { drain; ARGV.replace([A, B]); ARGF.to_a },
  "to_i" => -> { drain; ARGV.replace([A]); ARGF.to_i.class },
  "to_io" => -> { drain; ARGV.replace([A]); ARGF.to_io.class },
  "to_s" => -> { ARGF.to_s },
  "to_write_io" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.to_write_io.class },
  "write" => -> { drain; ARGV.replace([A]); ARGF.gets; ARGF.write("x") }
}.each { |name, body| observe("ARGF.#{name}") { body.call } }

drain
system("rm", "-rf", DIR)
check_finish
