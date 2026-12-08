require_relative "check"
require "stringio"

def sio(s = "", *args)
  StringIO.new(s.dup, *args)
end

check("StringIO.new default", ["", "UTF-8", false]) { io = StringIO.new; [io.string, io.external_encoding.to_s, io.closed?] }
check("StringIO.new string identity", true) { s = +"abc"; StringIO.new(s).string.equal?(s) }
check("StringIO.new mode r", [false, true]) { io = sio("abc", "r"); [io.closed_read?, io.closed_write?] }
check("StringIO.new mode w truncates", "") { s = +"abc"; StringIO.new(s, "w"); s }
check("StringIO.new mode a appends", ["abcdef", 6]) { s = +"abc"; io = StringIO.new(s, "a"); io.write("de"); io.pos = 0; io.write("f"); [s, io.pos] }
check("StringIO.new mode a+", ["abc", 1, 4, "abcd"]) { s = +"abc"; io = StringIO.new(s, "a+"); [io.read, io.write("d"), io.pos, s] }
check("StringIO.new mode w+", ["", 1, 0, "d"]) { s = +"abc"; io = StringIO.new(s, "w+"); [s.dup, io.write("d"), io.rewind, io.read] }
check("StringIO.new mode rb", ["ASCII-8BIT", "ASCII-8BIT"]) { io = sio("abc", "rb"); [io.external_encoding.to_s, io.read.encoding.to_s] }
check("StringIO.new mode integer", [false, true]) { io = sio("abc", File::RDONLY); [io.closed_read?, io.closed_write?] }
check("StringIO.new mode encoding", "ASCII-8BIT") { sio("abc", "r:ascii-8bit").external_encoding.to_s }
check("StringIO.new binmode keyword", "ASCII-8BIT") { StringIO.new(+"abc", "r", binmode: true).external_encoding.to_s }
check_raises("StringIO.new invalid mode", ArgumentError, "invalid access mode z") { sio("abc", "z") }
check_raises("StringIO.new frozen with w", Errno::EACCES) { StringIO.new("abc".freeze, "w") }
check_raises("StringIO.new frozen with r+", Errno::EACCES) { StringIO.new("abc".freeze, "r+") }
check("StringIO.new frozen is read only", [true, false]) { io = StringIO.new("abc".freeze); [io.closed_write?, io.closed_read?] }
check_raises("StringIO.new non string", TypeError, "no implicit conversion of Integer into String") { StringIO.new(1) }
check_raises("StringIO.new too many args", ArgumentError, "wrong number of arguments (given 3, expected 0..2)") { StringIO.new("a", "r", 1) }

check("StringIO.open with block", "abc") { StringIO.open(+"abc") { |io| io.read } }
check("StringIO.open without block", StringIO) { StringIO.open(+"abc").class }
check("StringIO.open closes after block", [true, nil]) { x = nil; StringIO.open(+"abc") { |io| x = io }; [x.closed?, x.string] }

check("StringIO#string identity", true) { io = sio("abc"); io.string.equal?(io.string) }
check("StringIO#string= resets", ["xyz", 0, 0, "xyz", "xyz"]) { io = sio("abc"); io.read(2); io.gets; r = (io.string = +"xyz"); [r, io.pos, io.lineno, io.read, io.string] }
check_raises("StringIO#string= frozen is read only", IOError, "not opened for writing") { io = sio("abc"); io.string = "xyz".freeze; io.write("a") }
check_raises("StringIO#string= keeps closed", IOError, "not opened for reading") { io = sio("abc"); io.close; io.string = +"xyz"; io.read }

check("StringIO#reopen string", [true, 0, "xyz"]) { io = sio("abc"); io.read(2); r = io.reopen(+"xyz"); [r.equal?(io), io.pos, io.read] }
check_raises("StringIO#reopen mode", IOError, "not opened for writing") { io = sio("abc"); io.reopen(+"xyz", "r"); io.write("a") }
check("StringIO#reopen with io shares state", [1, "abc", "bc", 3]) { a = sio("abc"); a.read(1); b = sio("x"); b.reopen(a); [b.pos, b.string, b.read, a.pos] }
check("StringIO#reopen no args", [0, ""]) { io = sio("abc"); io.read(1); io.reopen; [io.pos, io.string] }

check("StringIO#close", [nil, true, true, true]) { io = sio("abc"); [io.close, io.closed?, io.closed_read?, io.closed_write?] }
check("StringIO#close twice", [nil, nil]) { io = sio("abc"); [io.close, io.close] }
check_raises("StringIO#close then read", IOError, "not opened for reading") { io = sio("abc"); io.close; io.read }
check_raises("StringIO#close then write", IOError, "not opened for writing") { io = sio("abc"); io.close; io.write("x") }
check("StringIO#close_read", [nil, true, false, false, nil, true]) { io = sio("abc"); [io.close_read, io.closed_read?, io.closed?, io.closed_write?, io.close_write, io.closed?] }
check_raises("StringIO#close_read on write only", IOError, "closing non-duplex IO for reading") { sio("abc", "w").close_read }
check("StringIO#close_write", [nil, true, false, true]) { io = sio("abc"); [io.close_write, io.closed_write?, io.closed_read?, io.closed_write?] }
check_raises("StringIO#close_write on read only", IOError, "closing non-duplex IO for writing") { sio("abc", "r").close_write }
check("StringIO#closed?", [false, false, true]) { io = sio("abc"); a = io.closed?; io.close_read; b = io.closed?; io.close_write; [a, b, io.closed?] }
check("StringIO#closed_read?", [false, true]) { io = sio("abc"); a = io.closed_read?; io.close_read; [a, io.closed_read?] }
check("StringIO#closed_write?", [false, true]) { io = sio("abc"); a = io.closed_write?; io.close_write; [a, io.closed_write?] }
check("StringIO#closed state keeps pos size lineno string", [0, 3, 0, "abc"]) { io = sio("abc"); io.close; [io.pos, io.size, io.lineno, io.string] }
check("StringIO#closed state rewind", 0) { io = sio("abc"); io.close; io.rewind }

check("StringIO#read all", ["ab", "cdef", "", nil, "", 6]) { io = sio("abcdef"); [io.read(2), io.read, io.read, io.read(1), io.read(0), io.pos] }
check("StringIO#read encodings", ["UTF-8", "ASCII-8BIT", "ASCII-8BIT"]) { io = sio("あ"); a = io.read.encoding.to_s; io.rewind; b = io.read(3).encoding.to_s; io.rewind; [a, b, io.read(0).encoding.to_s] }
check_raises("StringIO#read negative length", ArgumentError, "negative length -1 given") { sio("abc").read(-1) }
check("StringIO#read with outbuf", ["ab", "ab", true]) { io = sio("abcdef"); b = +"zzz"; r = io.read(2, b); [r.dup, b.dup, r.equal?(b)] }
check("StringIO#read outbuf at eof", [nil, ""]) { io = sio("a"); io.read; b = +"zzz"; [io.read(1, b), b] }
check("StringIO#read outbuf without length", ["cdef", "cdef"]) { io = sio("abcdef"); b = +"zzz"; io.read(2); [io.read(nil, b).dup, b.dup] }
check("StringIO#read outbuf zero length", ["", ""]) { io = sio("abc"); b = +"zzz"; [io.read(0, b).dup, b.dup] }
check("StringIO#read longer than rest", "abc") { sio("abc").read(100) }
check("StringIO#read past end", ["", nil, true, nil, nil]) { io = sio("abc"); io.pos = 10; [io.read, io.read(1), io.eof?, io.getc, io.gets] }
check_raises("StringIO#read write only", IOError, "not opened for reading") { sio("abc", "w").read }

check("StringIO#pread", ["bc", 0, "", "ef"]) { io = sio("abcdef"); [io.pread(2, 1), io.pos, io.pread(0, 99), io.pread(10, 4)] }
check_raises("StringIO#pread at eof", EOFError, "end of file reached") { sio("abc").pread(1, 3) }
check_raises("StringIO#pread negative length", ArgumentError, "negative string size (or size too big): -1") { sio("abc").pread(-1, 0) }
check_raises("StringIO#pread negative offset", Errno::EINVAL) { sio("abc").pread(1, -1) }
check("StringIO#pread outbuf", ["cd", "cd"]) { b = +"zz"; r = sio("abcdef").pread(2, 2, b); [r.dup, b.dup] }
check("StringIO#pread encoding", "ASCII-8BIT") { sio("abc").pread(2, 0).encoding.to_s }

check("StringIO#sysread", ["ab", "cdef", ""]) { io = sio("abcdef"); [io.sysread(2), io.sysread, io.sysread] }
check_raises("StringIO#sysread at eof", EOFError, "end of file reached") { io = sio("abc"); io.read; io.sysread(1) }
check("StringIO#readpartial", ["ab", "cdef"]) { io = sio("abcdef"); [io.readpartial(2), io.readpartial(10)] }
check_raises("StringIO#readpartial at eof", EOFError, "end of file reached") { io = sio("abc"); io.read; io.readpartial(1) }
check("StringIO#read_nonblock", ["ab", "cdef"]) { io = sio("abcdef"); [io.read_nonblock(2), io.read_nonblock(10)] }
check_raises("StringIO#read_nonblock at eof", EOFError, "end of file reached") { io = sio("abc"); io.read; io.read_nonblock(1) }
check("StringIO#read_nonblock exception false", nil) { io = sio("abc"); io.read; io.read_nonblock(1, exception: false) }
check("StringIO#read_nonblock outbuf", ["ab", "ab"]) { io = sio("abc"); b = +""; [io.read_nonblock(2, b).dup, b.dup] }

check("StringIO#getc", ["a", "あ", 4, "b", nil, nil]) { io = sio("aあb"); [io.getc, io.getc, io.pos, io.getc, io.getc, io.getc] }
check("StringIO#getc encoding", "UTF-8") { sio("あ").getc.encoding.to_s }
check_raises("StringIO#getc closed", IOError, "not opened for reading") { io = sio("abc"); io.close; io.getc }
check("StringIO#getbyte", [97, 227, 2, nil]) { io = sio("aあ"); a = io.getbyte; b = io.getbyte; [a, b, io.pos, sio("").getbyte] }
check("StringIO#readchar", ["あ", "b"]) { io = sio("あb"); [io.readchar, io.readchar] }
check_raises("StringIO#readchar at eof", EOFError, "end of file reached") { sio("").readchar }
check("StringIO#readbyte", [97, 98]) { io = sio("ab"); [io.readbyte, io.readbyte] }
check_raises("StringIO#readbyte at eof", EOFError, "end of file reached") { sio("").readbyte }

check("StringIO#ungetc", [nil, "aXc", 1, "Xc"]) { io = sio("abc"); io.getc; io.getc; [io.ungetc("X"), io.string.dup, io.pos, io.read] }
check("StringIO#ungetc at start grows", [nil, "XYabc", 0, "XYabc"]) { io = sio("abc"); [io.ungetc("XY"), io.string.dup, io.pos, io.read] }
check("StringIO#ungetc longer than consumed", [nil, "XYbc", 0]) { io = sio("abc"); io.getc; [io.ungetc("XY"), io.string.dup, io.pos] }
check("StringIO#ungetc integer", [nil, "Abc"]) { io = sio("abc"); io.getc; [io.ungetc(65), io.string.dup] }
check("StringIO#ungetc nil", [nil, "abc", 1]) { io = sio("abc"); io.getc; [io.ungetc(nil), io.string.dup, io.pos] }
check("StringIO#ungetc multibyte", [nil, "あbc", 0]) { io = sio("abc"); io.getc; [io.ungetc("あ"), io.string.dup, io.pos] }
check("StringIO#ungetc past end pads", [nil, "abc\u0000X", 4]) { io = sio("abc"); io.pos = 5; [io.ungetc("X"), io.string.dup, io.pos] }
check("StringIO#ungetc empty", [nil, "abc"]) { io = sio("abc"); [io.ungetc(""), io.string.dup] }
check_raises("StringIO#ungetc frozen", IOError, "not modifiable string") { io = StringIO.new("abc".freeze); io.getc; io.ungetc("X") }
check_raises("StringIO#ungetc write only", IOError, "not opened for reading") { sio("abc", "w").ungetc("X") }
check_raises("StringIO#ungetc float", TypeError, "no implicit conversion of Float into String") { sio("abc").ungetc(1.5) }

check("StringIO#ungetbyte", [nil, "Abc", 0]) { io = sio("abc"); io.getc; [io.ungetbyte(0x41), io.string.dup, io.pos] }
check("StringIO#ungetbyte masks to byte", [nil, "Abc"]) { io = sio("abc"); io.getc; [io.ungetbyte(0x141), io.string.dup] }
check("StringIO#ungetbyte string", [nil, "XYbc", 0]) { io = sio("abc"); io.getc; [io.ungetbyte("XY"), io.string.dup, io.pos] }
check("StringIO#ungetbyte nil", [nil, "abc", 1]) { io = sio("abc"); io.getc; [io.ungetbyte(nil), io.string.dup, io.pos] }
check("StringIO#ungetbyte at start", [nil, "Aabc", 0]) { io = sio("abc"); [io.ungetbyte(0x41), io.string.dup, io.pos] }

check("StringIO#gets", ["a\n", "b\n", "c", nil, 3]) { io = sio("a\nb\nc"); [io.gets, io.gets, io.gets, io.gets, io.lineno] }
check("StringIO#gets chomp", ["a", "b", nil]) { io = sio("a\nb"); [io.gets(chomp: true), io.gets(chomp: true), io.gets(chomp: true)] }
check("StringIO#gets chomp crlf", ["a", "b"]) { io = sio("a\r\nb\r\n"); [io.gets(chomp: true), io.gets(chomp: true)] }
check("StringIO#gets with separator", ["a", "bxx", "c"]) { io = sio("axxbxxc"); [io.gets("xx", chomp: true), io.gets("xx"), io.gets("xx", chomp: true)] }
check("StringIO#gets with nil separator", ["abc", nil]) { io = sio("abc"); [io.gets(nil), io.gets(nil)] }
check("StringIO#gets with limit", ["abc", "def", "\n", "xyz", nil, 4]) { io = sio("abcdef\nxyz"); [io.gets(3), io.gets(3), io.gets(3), io.gets(10), io.gets, io.lineno] }
check("StringIO#gets limit does not split a character", ["あ", 3, "いう", 9, "", 2, "え"]) { io = sio("あいうえ"); [io.gets(1), io.pos, io.gets(4), io.pos, io.gets(0), io.lineno, io.gets(nil, 100)] }
check("StringIO#gets paragraph mode", ["a\n\n\n", 4, "b\nc\n\n", 9, nil, 2]) { io = sio("a\n\n\nb\nc\n\n"); [io.gets(""), io.pos, io.gets(""), io.pos, io.gets(""), io.lineno] }
check("StringIO#gets paragraph mode skips leading newlines", ["a\n\n\n", 6, "b"]) { io = sio("\n\na\n\n\nb"); [io.gets(""), io.pos, io.gets("")] }
check("StringIO#gets paragraph mode chomp", ["a", 4, "b\nc", nil]) { io = sio("a\n\n\nb\nc\n\n"); [io.gets("", chomp: true), io.pos, io.gets("", chomp: true), io.gets("", chomp: true)] }
check("StringIO#gets separator and limit", ["a,", "bc", "d,", "c"]) { io = sio("a,bcd,c"); [io.gets(",", 2), io.gets(",", 2), io.gets(",", 2), io.gets(",", 2)] }

check("StringIO#readline", ["a\n", "b", 2]) { io = sio("a\nb"); [io.readline, io.readline, io.lineno] }
check("StringIO#readline chomp", "a") { sio("a\nb").readline(chomp: true) }
check_raises("StringIO#readline at eof", EOFError, "end of file reached") { sio("").readline }

check("StringIO#readlines", [["a\n", "b\n", "c"], [], 5]) { io = sio("a\nb\nc"); [io.readlines, io.readlines, io.pos] }
check("StringIO#readlines chomp", ["a", "b", "c"]) { sio("a\nb\nc").readlines(chomp: true) }
check("StringIO#readlines limit", ["abcd", "ef\n", "gh"]) { sio("abcdef\ngh").readlines(4) }
check("StringIO#readlines separator", ["a,", "b,", "c"]) { sio("a,b,c").readlines(",") }
check("StringIO#readlines separator and limit", ["a,", "bc", "d,", "c"]) { sio("a,bcd,c").readlines(",", 2) }
check_raises("StringIO#readlines zero limit", ArgumentError, "invalid limit: 0 for readlines") { sio("a").readlines(0) }

check("StringIO#each_line", [["a\n", "b"], true, 2]) { r = []; io = sio("a\nb"); ret = io.each_line { |l| r << l }; [r, ret.equal?(io), io.lineno] }
check("StringIO#each_line enumerator", ["a\n", "b"]) { sio("a\nb").each_line.to_a }
check("StringIO#each_line chomp", ["a", "b"]) { r = []; sio("a\nb\n").each_line(chomp: true) { |l| r << l }; r }
check("StringIO#each_line separator", ["a--", "b--", "c"]) { r = []; sio("a--b--c").each_line("--") { |l| r << l }; r }
check("StringIO#each_line limit", ["ab", "cd", "e\n", "f"]) { r = []; sio("abcde\nf").each_line(2) { |l| r << l }; r }
check_raises("StringIO#each_line zero limit", ArgumentError, "invalid limit: 0 for each_line") { sio("a").each_line(0) { } }
check("StringIO#each", ["a\n", "b"]) { sio("a\nb").each.to_a }
check("StringIO#each with block", ["a", "b"]) { r = []; sio("a\nb").each(chomp: true) { |l| r << l }; r }

check("StringIO#each_byte", [[97, 227, 129, 130], true, 4]) { r = []; io = sio("aあ"); ret = io.each_byte { |b| r << b }; [r, ret.equal?(io), io.pos] }
check("StringIO#each_byte enumerator", [97, 98]) { sio("ab").each_byte.to_a }
check("StringIO#each_byte from position", [98, 99]) { io = sio("abc"); io.getc; io.each_byte.to_a }
check("StringIO#each_char", ["a", "あ", "b"]) { r = []; sio("aあb").each_char { |c| r << c }; r }
check("StringIO#each_char enumerator", ["a", "あ", "b"]) { sio("aあb").each_char.to_a }
check("StringIO#each_codepoint", [97, 12354, 98]) { r = []; sio("aあb").each_codepoint { |c| r << c }; r }
check("StringIO#each_codepoint enumerator", [97, 12354, 98]) { sio("aあb").each_codepoint.to_a }

check("StringIO includes Enumerable", [["a", "b", "c"], "a\n", true, ["a\n", "b\n"], 3]) { io = sio("a\nb\nc"); m = io.map(&:chomp); io.rewind; f = io.first; io.rewind; i = io.include?("a\n"); io.rewind; [m, f, i, io.first(2), (io.rewind; io.count)] }

check("StringIO#write", [5, 5, "abcd1"]) { s = +""; io = StringIO.new(s); [io.write("ab", "cd", 1), io.pos, s.dup] }
check("StringIO#write returns bytes", 3) { sio("").write("あ") }
check("StringIO#write in the middle", ["abXYef", 4]) { s = +"abcdef"; io = StringIO.new(s); io.pos = 2; io.write("XY"); [s.dup, io.pos] }
check("StringIO#write past end pads with NUL", [[97, 98, 0, 0, 0, 88], 6]) { s = +"ab"; io = StringIO.new(s); io.pos = 5; io.write("X"); [s.bytes, io.pos] }
check("StringIO#write over the end", ["abXYZ", 5]) { s = +"abc"; io = StringIO.new(s); io.pos = 2; io.write("XYZ"); [s.dup, io.pos] }
check("StringIO#write empty string", [0, "abc"]) { s = +"abc"; io = StringIO.new(s); io.pos = 10; [io.write(""), s.dup] }
check("StringIO#write keeps string encoding", ["UTF-8", "あ"]) { s = +"abc"; io = StringIO.new(s); io.write("あ"); [s.encoding.to_s, s.dup] }
check("StringIO#write binary data", ["UTF-8", true, [227, 129, 130]]) { s = +"abc"; io = StringIO.new(s); io.pos = 3; io.write("\xE3\x81\x82".b); [s.encoding.to_s, s.valid_encoding?, s.bytes[3, 3]] }
check_raises("StringIO#write read only", IOError, "not opened for writing") { sio("abc", "r").write("x") }
check_raises("StringIO#write frozen string", IOError, "not opened for writing") { StringIO.new("abc".freeze).write("x") }

check("StringIO#<<", [true, "a1b"]) { io = sio(""); [(io << "a" << 1 << :b).equal?(io), io.string.dup] }
check("StringIO#syswrite", [3, "abc"]) { io = sio(""); [io.syswrite("abc"), io.string.dup] }
check("StringIO#write_nonblock", [3, "abc"]) { io = sio(""); [io.write_nonblock("abc"), io.string.dup] }
check("StringIO#write_nonblock exception false", [3, "abc"]) { io = sio(""); [io.write_nonblock("abc", exception: false), io.string.dup] }
check("StringIO#putc", ["abc", 66, "あ", 321, "aBあA"]) { io = sio(""); [io.putc("abc"), io.putc(66), io.putc("あ"), io.putc(0x141), io.string.dup] }
check("StringIO#print", [nil, "a1b"]) { io = sio(""); [io.print("a", 1, nil, :b), io.string.dup] }
check("StringIO#puts", [nil, "a\n1\n\nb\nc\nd\ne\n"]) { io = sio(""); [io.puts("a", 1, nil, :b, ["c", ["d"]], "e\n"), io.string.dup] }
check("StringIO#puts without arguments", "\n") { io = sio(""); io.puts; io.string.dup }
check("StringIO#puts empty array", "") { io = sio(""); io.puts([]); io.string.dup }
check("StringIO#puts array with nil", "\n") { io = sio(""); io.puts([nil]); io.string.dup }
check("StringIO#puts uses to_s", "OBJ\n") { o = Object.new; def o.to_s; "OBJ"; end; io = sio(""); io.puts(o); io.string.dup }
check("StringIO#printf", [nil, "00042|a  |ff\n"]) { io = sio(""); [io.printf("%05d|%-3s|%x\n", 42, "a", 255), io.string.dup] }
check_raises("StringIO#printf without arguments", ArgumentError, "too few arguments") { sio("").printf }

check("StringIO#truncate", [0, "ab", 4, [97, 98, 0, 0, 88]]) { s = +"abcdef"; io = StringIO.new(s); io.pos = 4; r = io.truncate(2); a = [r, s.dup, io.pos]; io.write("X"); a + [s.bytes] }
check("StringIO#truncate pads with NUL", [0, [97, 98, 0, 0, 0]]) { s = +"abcdef"; io = StringIO.new(s); io.truncate(2); r = io.truncate(5); [r, s.bytes] }
check("StringIO#truncate zero", "") { s = +"abc"; StringIO.new(s).truncate(0); s }
check_raises("StringIO#truncate negative", Errno::EINVAL) { sio("abc").truncate(-1) }
check_raises("StringIO#truncate read only", IOError, "not opened for writing") { sio("abc", "r").truncate(1) }

check("StringIO#seek", [0, 2, 0, 3, 0, 5, 0, 1]) { io = sio("abcdef"); [io.seek(2), io.pos, io.seek(1, IO::SEEK_CUR), io.pos, io.seek(-1, IO::SEEK_END), io.pos, io.seek(1, 0), io.pos] }
check("StringIO#seek past end", [0, 10, "", true]) { io = sio("abc"); [io.seek(10), io.pos, io.read, io.eof?] }
check_raises("StringIO#seek negative", Errno::EINVAL) { sio("abc").seek(-1) }
check_raises("StringIO#seek invalid whence", Errno::EINVAL) { sio("abc").seek(0, 7) }
check_raises("StringIO#seek symbol whence", TypeError, "no implicit conversion of Symbol into Integer") { sio("abc").seek(1, :SET) }
check_raises("StringIO#seek closed", IOError, "closed stream") { io = sio("abc"); io.close; io.seek(0) }

check("StringIO#pos", [0, 2, 2]) { io = sio("abc"); a = io.pos; io.getc; io.getc; [a, io.pos, io.tell] }
check("StringIO#tell", 1) { io = sio("abc"); io.getc; io.tell }
check("StringIO#pos=", [2, 2, 2, "c"]) { io = sio("abc"); [(io.pos = 2), io.pos, io.tell, io.read] }
check_raises("StringIO#pos= negative", Errno::EINVAL) { sio("abc").pos = -1 }
check("StringIO#rewind", [0, 0, 0]) { io = sio("a\nb"); io.gets; [io.rewind, io.lineno, io.pos] }
check("StringIO#lineno", [0, 1, 2]) { io = sio("a\nb"); [io.lineno, (io.gets; io.lineno), (io.gets; io.lineno)] }
check("StringIO#lineno=", [11, 3]) { io = sio("a\nb"); io.lineno = 10; io.gets; [io.lineno, (io.lineno = 3)] }
check("StringIO#size", [4, 4, 3]) { io = sio("あb"); a = [io.size, io.length]; w = sio(""); w.write("abc"); a + [w.size] }
check("StringIO#length", [3, 3]) { io = sio(""); io.write("abc"); [io.length, io.size] }
check("StringIO#eof?", [false, false, "a", true]) { io = sio("a"); [io.eof?, io.eof, io.read, io.eof?] }
check("StringIO#eof", [false, true]) { io = sio("a"); a = io.eof; io.read; [a, io.eof] }
check_raises("StringIO#eof? write only", IOError, "not opened for reading") { sio("a", "w").eof? }

check("StringIO#sync", [true, false, true]) { io = sio("a"); [io.sync, (io.sync = false), io.sync] }
check("StringIO#sync=", false) { sio("a").sync = false }
check("StringIO#fsync", 0) { sio("a").fsync }
check("StringIO#flush", true) { io = sio("a"); io.flush.equal?(io) }
check("StringIO#fileno", nil) { sio("a").fileno }
check("StringIO#isatty", false) { sio("a").isatty }
check("StringIO#tty?", false) { sio("a").tty? }
check("StringIO#pid", nil) { sio("a").pid }
check_raises("StringIO#fcntl", NotImplementedError, "fcntl() function is unimplemented on this machine") { sio("a").fcntl }
check("StringIO#binmode", [true, "ASCII-8BIT", "ASCII-8BIT", "ASCII-8BIT"]) { s = +"abc"; io = StringIO.new(s); r = io.binmode; [r.equal?(io), io.external_encoding.to_s, s.encoding.to_s, io.read.encoding.to_s] }
check("StringIO#external_encoding", ["UTF-8", "ASCII-8BIT"]) { [sio("a").external_encoding.to_s, sio("a".b).external_encoding.to_s] }
check("StringIO#internal_encoding", nil) { sio("a").internal_encoding }
check("StringIO#set_encoding", [true, "ASCII-8BIT", "ASCII-8BIT", "ASCII-8BIT", 3]) { s = +"あ"; io = StringIO.new(s); r = io.set_encoding("BINARY"); a = io.read; [r.equal?(io), io.external_encoding.to_s, s.encoding.to_s, a.encoding.to_s, a.size] }
check("StringIO#set_encoding on frozen string", ["ASCII-8BIT", "UTF-8", "\xE3".b]) { io = StringIO.new("あ".freeze); io.set_encoding("BINARY"); [io.external_encoding.to_s, io.string.encoding.to_s, io.getc.b] }
check("StringIO#set_encoding nil", ["UTF-8", "UTF-8"]) { s = "a".b; io = StringIO.new(s); io.set_encoding(nil); [io.external_encoding.to_s, s.encoding.to_s] }
check("StringIO#set_encoding to utf-8", ["UTF-8", "UTF-8"]) { s = "a".b; io = StringIO.new(s); io.set_encoding("UTF-8"); [io.external_encoding.to_s, s.encoding.to_s] }
check("StringIO#set_encoding_by_bom", ["UTF-8", 3, "ab"]) { io = sio("\xEF\xBB\xBFab"); [io.set_encoding_by_bom.to_s, io.pos, io.read] }
check("StringIO#set_encoding_by_bom without bom", [nil, 0]) { io = sio("ab"); [io.set_encoding_by_bom, io.pos] }

check("Enumerable on StringIO#each_line lineno", 3) { io = sio("a\nb\nc"); io.to_a; io.lineno }
check("StringIO dup shares position", 1) { a = sio("abc"); b = a.dup; a.read(1); b.pos }

check_finish
