require_relative "check"
require_relative "pathname_cases"
require "pathname"

UNARY_INPUTS.each_with_index do |i, n|
  pn = Pathname.new(i)
  check("Pathname#cleanpath #{i.inspect}", UNARY[:cleanpath][n]) { pn.cleanpath.to_s }
  check("Pathname#cleanpath consider_symlink #{i.inspect}", UNARY[:cleanpath_symlink][n]) { pn.cleanpath(true).to_s }
  check("Pathname#parent #{i.inspect}", UNARY[:parent][n]) { pn.parent.to_s }
  check("Pathname#basename #{i.inspect}", UNARY[:basename][n]) { pn.basename.to_s }
  check("Pathname#basename suffix #{i.inspect}", UNARY[:basename_ext][n]) { pn.basename(".rb").to_s }
  check("Pathname#dirname #{i.inspect}", UNARY[:dirname][n]) { pn.dirname.to_s }
  check("Pathname#extname #{i.inspect}", UNARY[:extname][n]) { pn.extname }
  check("Pathname#root? #{i.inspect}", UNARY[:root][n]) { pn.root? }
  check("Pathname#absolute? #{i.inspect}", UNARY[:absolute][n]) { pn.absolute? }
  check("Pathname#relative? #{i.inspect}", UNARY[:relative][n]) { pn.relative? }
  check("Pathname#each_filename #{i.inspect}", UNARY[:each_filename][n]) { pn.each_filename.to_a }
  check("Pathname#ascend #{i.inspect}", UNARY[:ascend][n]) { pn.ascend.to_a.map(&:to_s) }
  check("Pathname#descend #{i.inspect}", UNARY[:descend][n]) { pn.descend.to_a.map(&:to_s) }
  check("Pathname#sub_ext #{i.inspect}", UNARY[:sub_ext][n]) { pn.sub_ext(".x").to_s }
  check("Pathname#sub_ext remove #{i.inspect}", UNARY[:sub_ext_empty][n]) { pn.sub_ext("").to_s }
  check("Pathname#split #{i.inspect}", UNARY[:split][n]) { pn.split.map(&:to_s) }
  unless i.start_with?("//")
    check("Pathname#expand_path #{i.inspect}", UNARY[:expand_path][n]) { pn.expand_path("/r").to_s }
  end
  check("Pathname#inspect #{i.inspect}", UNARY[:inspect][n]) { pn.inspect }
  check("Pathname#sub string #{i.inspect}", UNARY[:sub][n]) { pn.sub("a", "Z").to_s }
  check("Pathname#join two args #{i.inspect}", UNARY[:join][n]) { pn.join("a", "../b").to_s }
  check("Pathname#to_s #{i.inspect}", i) { pn.to_s }
  check("Pathname#to_path #{i.inspect}", i) { pn.to_path }
  check("Pathname#to_s copy #{i.inspect}", false) { pn.to_s.equal?(pn.to_s) }
  check("Pathname#hash #{i.inspect}", true) { pn.hash == Pathname.new(i.dup).hash }
  check("Pathname#eql? #{i.inspect}", true) { pn.eql?(Pathname.new(i.dup)) }
  check("Pathname#== string #{i.inspect}", false) { pn == i }
end

BINARY_INPUTS.each_with_index do |a, x|
  BINARY_INPUTS.each_with_index do |b, y|
    pa = Pathname.new(a)
    pb = Pathname.new(b)
    check("Pathname#+ #{a.inspect} #{b.inspect}", BINARY[:plus][x][y]) { (pa + b).to_s }
    check("Pathname#/ #{a.inspect} #{b.inspect}", BINARY[:slash][x][y]) { (pa / pb).to_s }
    check("Pathname#join #{a.inspect} #{b.inspect}", BINARY[:join][x][y]) { pa.join(b).to_s }
    check("Pathname#relative_path_from #{a.inspect} #{b.inspect}", BINARY[:relative_path_from][x][y]) do
      begin
        pa.relative_path_from(pb).to_s
      rescue ArgumentError => e
        "ERR #{e.message}"
      end
    end
    check("Pathname#<=> #{a.inspect} #{b.inspect}", BINARY[:compare][x][y]) { pa <=> pb }
    check("Pathname#== #{a.inspect} #{b.inspect}", BINARY[:equal][x][y]) { pa == pb }
    check("Pathname#=== #{a.inspect} #{b.inspect}", BINARY[:equal][x][y]) { pa === pb }
  end
end

check("Pathname#<=> non pathname", nil) { Pathname.new("a") <=> "a" }
check("Pathname#join no args", "a/b") { Pathname.new("a/b").join.to_s }
check("Pathname#join absolute wins", "/z") { Pathname.new("a").join("b", "/z").to_s }
check("Pathname#join pathname args", "a/b/c") { Pathname.new("a").join(Pathname.new("b"), "c").to_s }
check("Pathname#+ pathname", "a/b") { (Pathname.new("a") + Pathname.new("b")).to_s }
check("Pathname#/ string", "a/b") { (Pathname.new("a") / "b").to_s }
check("Pathname#ascend no block class", Array) { Pathname.new("a/b").ascend.to_a.class }
check("Pathname#ascend block returns", nil) { Pathname.new("a/b").ascend { |x| x } }
check("Pathname#descend block returns", nil) { Pathname.new("a/b").descend { |x| x } }
check("Pathname#each_filename block returns", nil) { Pathname.new("a/b").each_filename { |x| x } }
check("Pathname#ascend trailing slash", ["a/b/", "a"]) { Pathname.new("a/b/").ascend.map(&:to_s) }
check("Pathname#hash as hash key", 1) { {Pathname.new("a") => 1}[Pathname.new("a")] }
check("Pathname#cleanpath returns pathname", Pathname) { Pathname.new("a/../b").cleanpath.class }
check("Pathname#freeze frozen", true) { Pathname.new("a").freeze.frozen? }
check("Pathname#freeze copy not frozen", false) { Pathname.new("a").freeze.to_s.frozen? }
check("Pathname#freeze returns self", true) do
  pn = Pathname.new("a")
  pn.freeze.equal?(pn)
end
check("Pathname#sub block", "a/B") { Pathname.new("a/b").sub(/b/) { |m| m.upcase }.to_s }
check("Pathname#sub regexp", "a/-") { Pathname.new("a/b").sub(/b/, "-").to_s }
check("Pathname#sub returns pathname", Pathname) { Pathname.new("a/b").sub("b", "c").class }
check("Pathname#sub_ext class", Pathname) { Pathname.new("a.rb").sub_ext(".py").class }
check("Pathname#sub_ext replace", "dir/a.py") { Pathname.new("dir/a.rb").sub_ext(".py").to_s }
check("Pathname#sub_ext multi", "a.tar.x") { Pathname.new("a.tar.gz").sub_ext(".x").to_s }
check("Pathname#to_path pathname arg", "x/y") { Pathname.new(Pathname.new("x/y")).to_path }
check("Pathname#to_path to_path object", "p/q") do
  obj = Object.new
  def obj.to_path
    "p/q"
  end
  Pathname.new(obj).to_s
end
check_raises("Pathname#to_s new rejects integer", TypeError) { Pathname.new(1) }
check_raises("Pathname#to_s new rejects nil", TypeError) { Pathname.new(nil) }
check_raises("Pathname#to_s new rejects null byte", ArgumentError) { Pathname.new("a\0b") }
check("Pathname#path protected", "a/b") { Pathname.new("a/b").instance_eval { path } }
check_raises("Pathname#path private from outside", NoMethodError) { Pathname.new("a").path }
check("Pathname#inspect nested", "#<Pathname:a b/c>") { Pathname.new("a b/c").inspect }
check("Pathname#fnmatch match", true) { Pathname.new("a/b.rb").fnmatch("*.rb") }
check("Pathname#fnmatch pathname flag", false) { Pathname.new("a/b.rb").fnmatch("*.rb", File::FNM_PATHNAME) }
check("Pathname#fnmatch? match", true) { Pathname.new("a/b.rb").fnmatch?("a/*") }
check("Pathname#fnmatch? no match", false) { Pathname.new("a/b.rb").fnmatch?("b/*") }
check("Pathname#relative_path_from string arg", "../c") { Pathname.new("a/c").relative_path_from("a/b").to_s }
check("Pathname#relative_path_from returns pathname", Pathname) { Pathname.new("a").relative_path_from(Pathname.new("b")).class }
check("Pathname#cleanpath double dots", "../../x") { Pathname.new("a/../../../x").cleanpath.to_s }
check("Pathname#root? slash", true) { Pathname.new("/").root? }
check("Kernel#Pathname string", Pathname) { Pathname("a").class }
check("Kernel#Pathname value", "a/b") { Pathname("a/b").to_s }
check("Kernel#Pathname same object", true) do
  pn = Pathname.new("a")
  Pathname(pn).equal?(pn)
end
check_raises("Kernel#Pathname rejects integer", TypeError) { Pathname(1) }
check("Kernel#Pathname private", false) { Object.new.respond_to?(:Pathname) }
check("Pathname.pwd", true) { Pathname.pwd == Pathname.new(Dir.pwd) }
check("Pathname.getwd", true) { Pathname.getwd == Pathname.new(Dir.getwd) }
check("Pathname.pwd class", Pathname) { Pathname.pwd.class }
check("Pathname::VERSION", String) { Pathname::VERSION.class }
check("Pathname::SEPARATOR_PAT", true) { Pathname::SEPARATOR_PAT.match?("/") }

def rm_tree(path)
  if File.symlink?(path) || !File.directory?(path)
    File.delete(path) if File.symlink?(path) || File.exist?(path)
  else
    Dir.children(path).each { |c| rm_tree(File.join(path, c)) }
    Dir.rmdir(path)
  end
end

TMP_ROOT = File.expand_path("../../tmp", __dir__)
Dir.mkdir(TMP_ROOT) unless File.directory?(TMP_ROOT)
BASE = File.join(TMP_ROOT, "pathname_test_#{Random.rand(1000000)}")
Dir.mkdir(BASE)

begin
  d = Pathname.new(BASE)
  f = d + "f.txt"

  check("Pathname#write", 12) { f.write("hello\nworld\n") }
  check("Pathname#read", "hello\nworld\n") { f.read }
  check("Pathname#read length", "hello") { f.read(5) }
  check("Pathname#binwrite", 2) { f.binwrite("ab") }
  check("Pathname#binread", "ab") { f.binread }
  check("Pathname#write second", 4) { f.write("x\ny\n") }
  check("Pathname#readlines", ["x\n", "y\n"]) { f.readlines }
  check("Pathname#each_line block", ["x\n", "y\n"]) do
    lines = []
    f.each_line { |l| lines << l }
    lines
  end
  check("Pathname#each_line returns", nil) { f.each_line { |l| l } }
  check("Pathname#each_line enumerator", ["x\n", "y\n"]) { f.each_line.to_a }
  check("Pathname#size", 4) { f.size }
  check("Pathname#size? present", 4) { f.size? }
  check("Pathname#size? missing", nil) { (d + "missing").size? }
  check("Pathname#zero? false", false) { f.zero? }
  check("Pathname#zero? missing", false) { (d + "missing").zero? }
  check("Pathname#empty? file", false) { f.empty? }
  check("Pathname#empty? directory", false) { d.empty? }
  check("Pathname#exist? file", true) { f.exist? }
  check("Pathname#exist? missing", false) { (d + "missing").exist? }
  check("Pathname#file? file", true) { f.file? }
  check("Pathname#file? directory", false) { d.file? }
  check("Pathname#directory? directory", true) { d.directory? }
  check("Pathname#directory? file", false) { f.directory? }
  check("Pathname#chmod", 1) { f.chmod(0600) }
  check("Pathname#world_readable? private", nil) { f.world_readable? }
  check("Pathname#world_writable? private", nil) { f.world_writable? }
  check("Pathname#chmod again", 1) { f.chmod(0644) }
  check("Pathname#world_readable? public", 420) { f.world_readable? }
  check("Pathname#readable?", true) { f.readable? }
  check("Pathname#readable_real?", true) { f.readable_real? }
  check("Pathname#writable?", true) { f.writable? }
  check("Pathname#writable_real?", true) { f.writable_real? }
  check("Pathname#executable?", false) { f.executable? }
  check("Pathname#executable_real?", false) { f.executable_real? }
  check("Pathname#owned?", true) { f.owned? }
  check("Pathname#grpowned?", true) { f.grpowned? }
  check("Pathname#setuid?", false) { f.setuid? }
  check("Pathname#setgid?", false) { f.setgid? }
  check("Pathname#sticky?", false) { f.sticky? }
  check("Pathname#pipe?", false) { f.pipe? }
  check("Pathname#socket?", false) { f.socket? }
  check("Pathname#blockdev?", false) { f.blockdev? }
  check("Pathname#chardev? file", false) { f.chardev? }
  check("Pathname#chardev? null", true) { Pathname.new("/dev/null").chardev? }
  check("Pathname#ftype file", "file") { f.ftype }
  check("Pathname#ftype directory", "directory") { d.ftype }
  check("Pathname#utime", 1) { f.utime(Time.at(0), Time.at(100)) }
  check("Pathname#mtime", 100) { f.mtime.to_i }
  check("Pathname#atime", 0) { f.atime.to_i }
  check("Pathname#ctime", Time) { f.ctime.class }
  check("Pathname#birthtime", Time) { f.birthtime.class }
  check("Pathname#truncate", 0) { f.truncate(2) }
  check("Pathname#truncate result", "x\n") { f.read }

  g = d + "g"
  check("Pathname#mkdir", 0) { g.mkdir }
  check_raises("Pathname#mkdir exists", Errno::EEXIST) { g.mkdir }
  check("Pathname#empty? empty directory", true) { g.empty? }
  check("Pathname#rmdir", 0) { g.rmdir }
  check("Pathname#rmdir gone", false) { g.exist? }
  check("Pathname#mkpath returns self", true) { g.mkpath.equal?(g) }
  g.rmdir
  check("Pathname#mkpath nested", true) { (d + "h/i/j").mkpath.directory? }
  check("Pathname#mkpath existing", true) { (d + "h/i/j").mkpath.directory? }
  check("Pathname#rmtree returns self", [true, false]) do
    h = d + "h"
    r = h.rmtree
    [r.equal?(h), h.exist?]
  end
  check("Pathname#rmtree missing", Pathname) { (d + "h").rmtree.class }
  check("Pathname#rmtree noop", true) do
    (d + "k/l").mkpath
    (d + "k").rmtree(noop: true)
    (d + "k/l").directory?
  end
  check("Pathname#rmtree removes tree", false) do
    (d + "k/f").write("1")
    (d + "k").rmtree
    (d + "k").exist?
  end

  f2 = d + "f2.txt"
  check("Pathname#rename", 0) { f.rename(f2) }
  check("Pathname#rename source gone", false) { f.exist? }
  check("Pathname#rename target", true) { f2.file? }
  check("Pathname#rename string", 0) { f2.rename(f.to_s) }
  check("Pathname#unlink file", 1) { f2.write("1") && f2.unlink }
  check("Pathname#unlink directory", 0) { g.mkdir && g.unlink }
  check("Pathname#delete file", 1) { f2.write("1") && f2.delete }
  check("Pathname#delete directory", 0) { g.mkdir && g.delete }
  check_raises("Pathname#unlink missing", Errno::ENOENT) { (d + "missing").unlink }
  check_raises("Pathname#mtime missing", Errno::ENOENT) { (d + "missing").mtime }
  check_raises("Pathname#read missing", Errno::ENOENT) { (d + "missing").read }

  (d + "a.txt").write("a")
  (d + "b.rb").write("b")
  (d + "sub").mkdir
  (d + "sub/c.txt").write("c")
  (d + "sub/.hidden").write("h")

  check("Pathname#entries", [".", "..", "a.txt", "b.rb", "f.txt", "sub"]) { d.entries.map(&:to_s).sort }
  check("Pathname#entries class", Pathname) { d.entries.first.class }
  check("Pathname#children", %w[a.txt b.rb f.txt sub].map { |n| File.join(BASE, n) }) { d.children.map(&:to_s).sort }
  check("Pathname#children without directory", %w[a.txt b.rb f.txt sub]) { d.children(false).map(&:to_s).sort }
  check("Pathname#each_child", %w[a.txt b.rb f.txt sub]) do
    names = []
    d.each_child(false) { |c| names << c.to_s }
    names.sort
  end
  check("Pathname#each_child with directory", %w[a.txt b.rb f.txt sub].map { |n| File.join(BASE, n) }) { d.each_child.map(&:to_s).sort }
  check("Pathname#each_entry", [".", "..", "a.txt", "b.rb", "f.txt", "sub"]) do
    names = []
    d.each_entry { |e| names << e.to_s }
    names.sort
  end
  check("Pathname#each_entry returns", nil) { d.each_entry { |e| e } }
  check("Pathname#each_entry enumerator", [".", "..", "a.txt", "b.rb", "f.txt", "sub"]) { d.each_entry.map(&:to_s).sort }
  check("Pathname#glob", %w[a.txt f.txt sub/c.txt]) { d.glob("**/*.txt").map { |p| p.relative_path_from(d).to_s }.sort }
  check("Pathname#glob class", Pathname) { d.glob("*.rb").first.class }
  check("Pathname#glob block", ["b.rb"]) do
    found = []
    d.glob("*.rb") { |p| found << p.basename.to_s }
    found
  end
  check("Pathname#glob block returns", nil) { d.glob("*.rb") { |p| p } }
  check("Pathname#glob dotmatch", ["sub", "sub/.hidden", "sub/c.txt"]) do
    d.glob("sub/*", File::FNM_DOTMATCH).map { |p| p.relative_path_from(d).to_s }.sort
  end
  check("Pathname.glob", [File.join(BASE, "a.txt"), File.join(BASE, "f.txt")]) { Pathname.glob(File.join(BASE, "*.txt")).map(&:to_s).sort }
  check("Pathname.glob class", Pathname) { Pathname.glob(File.join(BASE, "*.txt")).first.class }
  check("Pathname.glob block", [File.join(BASE, "b.rb")]) do
    found = []
    Pathname.glob(File.join(BASE, "*.rb")) { |p| found << p.to_s }
    found
  end
  check("Pathname.glob block returns", nil) { Pathname.glob(File.join(BASE, "*.rb")) { |p| p } }
  check("Pathname#find", %w[. a.txt b.rb f.txt sub sub/.hidden sub/c.txt]) { d.find.map { |p| p.relative_path_from(d).to_s } }
  check("Pathname#find block", %w[. a.txt b.rb f.txt sub sub/.hidden sub/c.txt]) do
    found = []
    d.find { |p| found << p.relative_path_from(d).to_s }
    found
  end
  check("Pathname#find block returns", nil) { d.find { |p| p } }
  check("Pathname#find first is self", d.to_s) { d.find.first.to_s }
  check_raises("Pathname#find missing root", Errno::ENOENT) { Pathname.new("nowhere").find.map(&:to_s) }

  lnk = d + "lnk"
  check("Pathname#make_symlink", 0) { lnk.make_symlink("f.txt") }
  check("Pathname#symlink?", true) { lnk.symlink? }
  check("Pathname#symlink? plain", false) { f.symlink? }
  check("Pathname#readlink", "f.txt") { lnk.readlink.to_s }
  check("Pathname#readlink class", Pathname) { lnk.readlink.class }
  check("Pathname#ftype link", "link") { lnk.ftype }
  check("Pathname#stat follows the link", [File::Stat, "file", File.size(f.to_s)]) { stat = lnk.stat; [stat.class, stat.ftype, stat.size] }
  check_raises("Pathname#stat missing", Errno::ENOENT) { (d + "nope").stat }
  check("Pathname#lstat of the link", [File::Stat, "link", true]) { stat = lnk.lstat; [stat.class, stat.ftype, stat.symlink?] }
  check("Pathname#lstat of a file", "file") { f.lstat.ftype }
  check("Pathname#mountpoint? of the root", true) { Pathname.new("/").mountpoint? }
  check("Pathname#mountpoint? of a directory", false) { d.mountpoint? }
  check("Pathname#mountpoint? missing", false) { (d + "nope").mountpoint? }
  check("Pathname#realpath", File.realpath(f.to_s)) { lnk.realpath.to_s }
  check("Pathname#realpath class", Pathname) { f.realpath.class }
  check_raises("Pathname#realpath missing", Errno::ENOENT) { (d + "nope").realpath }
  check("Pathname#realdirpath missing last", File.join(File.realpath(BASE), "nope")) { (d + "nope").realdirpath.to_s }
  check("Pathname#realdirpath existing", File.realpath(f.to_s)) { lnk.realdirpath.to_s }
  check("Pathname#unlink symlink", 1) { lnk.unlink }
  check("Pathname#unlink symlink target stays", true) { f.exist? }

  check("Pathname#open block", "x\n") { f.open("r") { |io| io.read } }
  check("Pathname#open write", 3) { f.open("w") { |io| io.write("abc") } }
  check("Pathname#open read", "abc") { f.open { |io| io.read } }
  check("Pathname#sysopen", Integer) do
    fd = f.sysopen
    IO.for_fd(fd).close
    fd.class
  end
  check("Pathname#opendir", Dir) { d.opendir { |x| x.class } }
  check("Pathname#opendir entries", [".", "..", "a.txt", "b.rb", "f.txt", "sub"]) { d.opendir { |x| x.each_child.to_a + [".", ".."] }.sort }

  check("Pathname.mktmpdir block", [true, BASE, false]) do
    ENV["TMPDIR"] = BASE
    inner = nil
    seen = Pathname.mktmpdir do |t|
      inner = t
      [t.directory?, t.dirname.to_s, false]
    end
    seen[2] = inner.exist?
    seen
  end
  check("Pathname.mktmpdir no block", [true, Pathname]) do
    ENV["TMPDIR"] = BASE
    t = Pathname.mktmpdir
    r = [t.directory?, t.class]
    t.rmtree
    r
  end
ensure
  rm_tree(BASE)
end

check("Pathname cleanup", false) { File.exist?(BASE) }

check_finish
