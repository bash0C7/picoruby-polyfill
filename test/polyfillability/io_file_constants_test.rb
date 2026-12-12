require_relative "check"

SAME_VALUE = <<END_GRID
File::ALT_SEPARATOR
IO::APPEND
File::APPEND
File::Constants::APPEND
IO::FNM_CASEFOLD
File::FNM_CASEFOLD
File::Constants::FNM_CASEFOLD
IO::FNM_DOTMATCH
File::FNM_DOTMATCH
File::Constants::FNM_DOTMATCH
IO::FNM_EXTGLOB
File::FNM_EXTGLOB
File::Constants::FNM_EXTGLOB
IO::FNM_NOESCAPE
File::FNM_NOESCAPE
File::Constants::FNM_NOESCAPE
IO::FNM_PATHNAME
File::FNM_PATHNAME
File::Constants::FNM_PATHNAME
IO::FNM_SHORTNAME
File::FNM_SHORTNAME
File::Constants::FNM_SHORTNAME
IO::FNM_SYSCASE
File::FNM_SYSCASE
File::Constants::FNM_SYSCASE
IO::LOCK_EX
File::LOCK_EX
File::Constants::LOCK_EX
IO::LOCK_NB
File::LOCK_NB
File::Constants::LOCK_NB
IO::LOCK_SH
File::LOCK_SH
File::Constants::LOCK_SH
IO::LOCK_UN
File::LOCK_UN
File::Constants::LOCK_UN
IO::NONBLOCK
File::NONBLOCK
File::Constants::NONBLOCK
IO::NULL
File::NULL
File::Constants::NULL
File::PATH_SEPARATOR
IO::PRIORITY
File::PRIORITY
IO::RDONLY
File::RDONLY
File::Constants::RDONLY
IO::RDWR
File::RDWR
File::Constants::RDWR
IO::READABLE
File::READABLE
IO::SEEK_CUR
File::SEEK_CUR
IO::SEEK_END
File::SEEK_END
IO::SEEK_SET
File::SEEK_SET
File::SEPARATOR
File::Separator
IO::WRITABLE
File::WRITABLE
IO::WRONLY
File::WRONLY
File::Constants::WRONLY
IO::SHARE_DELETE
File::SHARE_DELETE
File::Constants::SHARE_DELETE
IO::BINARY
File::BINARY
File::Constants::BINARY
IO::SEEK_DATA
File::SEEK_DATA
IO::SEEK_HOLE
File::SEEK_HOLE
IO::CREAT
File::CREAT
File::Constants::CREAT
IO::DSYNC
File::DSYNC
File::Constants::DSYNC
IO::EXCL
File::EXCL
File::Constants::EXCL
IO::NOCTTY
File::NOCTTY
File::Constants::NOCTTY
IO::NOFOLLOW
File::NOFOLLOW
File::Constants::NOFOLLOW
IO::SYNC
File::SYNC
File::Constants::SYNC
IO::TRUNC
File::TRUNC
File::Constants::TRUNC
END_GRID

def lookup(path)
  path.split("::").inject(Object) { |mod, name| mod.const_get(name) }
end

SAME_VALUE.lines.each do |line|
  token = line.chomp
  begin
    puts "ok #{token} #{lookup(token).inspect}"
  rescue Exception => e
    puts "NG #{token}: raised #{e.class}: #{e.message}"
    $check_failures += 1
  end
end

observe("File::Constants of the open flags only some platforms have") do
  %w[DIRECT NOATIME RSYNC TMPFILE].select { |name| File::Constants.const_defined?(name) }.map { |name| [name, File::Constants.const_get(name)] }
end
check("File::Stat is a class", true) { Class === File::Stat }

check("IO::RDWR by constant syntax", 2) { IO::RDWR }
check("IO::SEEK_END by constant syntax", 2) { IO::SEEK_END }
check("File::Constants is included in IO", true) { IO.include?(File::Constants) }
check("File::Constants is included in File", true) { File.include?(File::Constants) }
check("File::Separator equals File::SEPARATOR", true) { File::Separator == File::SEPARATOR }
check_raises("IO::SEPARATOR is not defined", NameError, "uninitialized constant IO::SEPARATOR") { IO::SEPARATOR }
check_raises("IO::PATH_SEPARATOR is not defined", NameError, "uninitialized constant IO::PATH_SEPARATOR") { IO::PATH_SEPARATOR }
check_raises("IO::ALT_SEPARATOR is not defined", NameError, "uninitialized constant IO::ALT_SEPARATOR") { IO::ALT_SEPARATOR }
check_raises("File::Constants::SEPARATOR is not defined", NameError, "uninitialized constant File::Constants::SEPARATOR") { File::Constants::SEPARATOR }
check_raises("File::Constants::PATH_SEPARATOR is not defined", NameError, "uninitialized constant File::Constants::PATH_SEPARATOR") { File::Constants::PATH_SEPARATOR }
check_raises("File::Constants::ALT_SEPARATOR is not defined", NameError, "uninitialized constant File::Constants::ALT_SEPARATOR") { File::Constants::ALT_SEPARATOR }

path = File.join(File.dirname(__FILE__), "..", "..", "tmp", "io_file_constants_test.bin")
File.delete(path) if File.exist?(path)

check("File.new with IO::RDWR | IO::CREAT | IO::BINARY and mode:", "abc") do
  f = File.new(path, mode: IO::RDWR | IO::CREAT | IO::BINARY, encoding: Encoding::ASCII_8BIT)
  f.write("abc")
  f.close
  File.read(path)
end
check("File.new with IO::RDONLY | IO::BINARY and mode:", "abc") do
  f = File.new(path, mode: IO::RDONLY | IO::BINARY, encoding: Encoding::ASCII_8BIT)
  s = f.read
  f.close
  s
end
check("File.new with IO::WRONLY | IO::CREAT | IO::TRUNC | IO::BINARY and mode:", "z") do
  f = File.new(path, mode: IO::WRONLY | IO::CREAT | IO::TRUNC | IO::BINARY, encoding: Encoding::ASCII_8BIT)
  f.write("z")
  f.close
  File.read(path)
end
check("File.new with IO::APPEND", "zd") do
  f = File.new(path, IO::WRONLY | IO::APPEND)
  f.write("d")
  f.close
  File.read(path)
end
check_raises("File.new with IO::EXCL on an existing file", Errno::EEXIST) { File.new(path, IO::WRONLY | IO::CREAT | IO::EXCL) }
check("File.new with File::TRUNC", 0) do
  f = File.new(path, File::WRONLY | File::TRUNC)
  f.close
  File.size(path)
end
check("File#flock with IO::LOCK_*", [0, 0, 0, 0]) do
  f = File.new(path, IO::RDWR)
  r = [f.flock(IO::LOCK_SH), f.flock(IO::LOCK_EX), f.flock(IO::LOCK_UN), f.flock(IO::LOCK_EX | IO::LOCK_NB)]
  f.close
  r
end
check("File#seek with IO::SEEK_END", [2, "c"]) do
  File.write(path, "abc")
  f = File.new(path)
  f.seek(-1, IO::SEEK_END)
  r = [f.pos, f.read]
  f.close
  r
end
check("File.fnmatch with IO::FNM_DOTMATCH", true) { File.fnmatch("*", ".a", IO::FNM_DOTMATCH) }

File.write(path, "0123456789")

def with_file(path)
  f = File.new(path)
  yield f
ensure
  f.close if f
end

check("File.new with File::RDONLY | File::BINARY reads UTF-8", "UTF-8") do
  f = File.new(path, File::RDONLY | File::BINARY)
  s = f.read
  f.close
  s.encoding.to_s
end
check("File.new with File::RDONLY | File::BINARY is not binmode", false) do
  f = File.new(path, File::RDONLY | File::BINARY)
  r = f.binmode?
  f.close
  r
end
check("File.open with rb reads ASCII-8BIT", "ASCII-8BIT") { File.open(path, "rb") { |f| f.read.encoding.to_s } }
check("File.open with rb is binmode", true) { File.open(path, "rb") { |f| f.binmode? } }
check("File.open with r reads UTF-8", "UTF-8") { File.open(path, "r") { |f| f.read.encoding.to_s } }
check("IO#binmode makes reads ASCII-8BIT", [true, "ASCII-8BIT"]) { File.open(path) { |f| f.binmode; [f.binmode?, f.read.encoding.to_s] } }
check("File.binread reads ASCII-8BIT", "ASCII-8BIT") { File.binread(path).encoding.to_s }
check("File.new with IO::RDONLY | IO::BINARY and encoding: reads ASCII-8BIT", "ASCII-8BIT") do
  f = File.new(path, mode: IO::RDONLY | IO::BINARY, encoding: Encoding::ASCII_8BIT)
  s = f.read
  f.close
  s.encoding.to_s
end

check("IO#seek returns 0", [0, 3]) { with_file(path) { |f| [f.seek(3), f.pos] } }
check("IO#seek with :SET", [0, 3]) { with_file(path) { |f| [f.seek(3, :SET), f.pos] } }
check("IO#seek with :CUR", [0, 5]) { with_file(path) { |f| f.seek(2); [f.seek(3, :CUR), f.pos] } }
check("IO#seek with :END", [0, 8, "89"]) { with_file(path) { |f| [f.seek(-2, :END), f.pos, f.read] } }
check("IO#seek with IO::SEEK_CUR", [0, 5]) { with_file(path) { |f| f.seek(2); [f.seek(3, IO::SEEK_CUR), f.pos] } }
check_raises("IO#seek with an unknown symbol", TypeError, "no implicit conversion of Symbol into Integer") { with_file(path) { |f| f.seek(0, :BAD) } }
check_raises("IO#seek with three arguments", ArgumentError, "wrong number of arguments (given 3, expected 1..2)") { with_file(path) { |f| f.seek(0, :SET, 1) } }
check_raises("IO#seek without arguments", ArgumentError, "wrong number of arguments (given 0, expected 1..2)") { with_file(path) { |f| f.seek } }
check_raises("IO#seek on a closed stream", IOError, "closed stream") { f = File.new(path); f.close; f.seek(0, :SET) }
check("IO#sysseek returns the position", 3) { with_file(path) { |f| f.sysseek(3) } }
check("IO#sysseek with :SET", 3) { with_file(path) { |f| f.sysseek(3, :SET) } }
check("IO#sysseek with :CUR", 5) { with_file(path) { |f| f.sysseek(2); f.sysseek(3, :CUR) } }
check("IO#sysseek with :END", 8) { with_file(path) { |f| f.sysseek(-2, :END) } }
check_raises("IO#sysseek with an unknown symbol", TypeError, "no implicit conversion of Symbol into Integer") { with_file(path) { |f| f.sysseek(0, :BAD) } }
check("IO#pos= returns the position", [4, 4]) { with_file(path) { |f| [f.send(:pos=, 4), f.pos] } }
check("IO#pos= seeks", "456789") { with_file(path) { |f| f.pos = 4; f.read } }
check("IO#rewind returns 0", [0, 0]) { with_file(path) { |f| f.read(3); [f.rewind, f.pos] } }
File.delete(path)

check("File.new with WRONLY | CREAT creates the file", true) do
  File.new(path, File::WRONLY | File::CREAT).close
  File.exist?(path)
end
check("File.new with WRONLY | TRUNC truncates", 1) do
  File.write(path, "abc\n")
  f = File.new(path, File::WRONLY | File::TRUNC)
  f.write("z")
  f.close
  File.size(path)
end
check("IO.sysopen with CREAT | EXCL on an existing file", Errno::EEXIST) do
  begin
    IO.sysopen(path, File::WRONLY | File::CREAT | File::EXCL)
  rescue SystemCallError => e
    e.class
  end
end
check("File.open with mode: CREAT | TRUNC", "q") do
  File.open(path, mode: File::WRONLY | File::CREAT | File::TRUNC) { |f| f.write("q") }
  File.read(path)
end
check("File.open with NOFOLLOW on a symlink", Errno::ELOOP) do
  link = path + ".link"
  File.delete(link) if File.symlink?(link)
  File.symlink(path, link)
  begin
    File.open(link, File::RDONLY | File::NOFOLLOW) { :opened }
  rescue SystemCallError => e
    e.class
  ensure
    File.delete(link)
  end
end
check("IO.popen with an integer mode", "hi") { IO.popen("cat", File::RDWR) { |io| io.write("hi"); io.close_write; io.read } }
check("File.new with WRONLY | APPEND appends", "qd") do
  f = File.new(path, File::WRONLY | File::APPEND)
  f.write("d")
  f.close
  File.read(path)
end
File.delete(path)

def sparse(path)
  File.delete(path) if File.exist?(path)
  f = File.new(path, File::RDWR | File::CREAT)
  f.write("a")
  f.seek(1048576)
  f.write("b")
  f.flush
  yield f
ensure
  f.close
  File.delete(path)
end

observe("IO#seek:DATA with IO::SEEK_DATA") { sparse(path) { |f| [f.seek(0, IO::SEEK_DATA), f.pos] } }
observe("IO#seek:DATA with :DATA") { sparse(path) { |f| [f.seek(0, :DATA), f.pos, f.read(1)] } }
observe("IO#seek:DATA beyond the data") { sparse(path) { |f| f.seek(2_000_000, :DATA) } }
observe("IO#seek:DATA with sysseek") { sparse(path) { |f| f.sysseek(1, :DATA) } }
observe("IO#seek:HOLE with IO::SEEK_HOLE") { sparse(path) { |f| [f.seek(0, IO::SEEK_HOLE), f.pos] } }
observe("IO#seek:HOLE with :HOLE") { sparse(path) { |f| [f.seek(0, :HOLE), f.pos] } }
observe("IO#seek:HOLE with sysseek") { sparse(path) { |f| f.sysseek(0, :HOLE) } }
observe("IO#seek:HOLE on a closed stream") { sparse(path) { |f| g = File.new(path); g.close; g.seek(0, :HOLE) } }

check_finish
