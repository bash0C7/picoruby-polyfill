require_relative "check"
require "rbconfig"
require "etc"

def show(label, value)
  puts "#{label} #{value.inspect}"
end

def digest(lines)
  sum = 0
  lines.each do |line|
    "#{line}\n".each_byte { |b| sum = (sum * 131 + b) % 1_000_000_007 }
  end
  "#{lines.size} #{sum}"
end

def constants_with(prefix)
  Etc.constants.select { |c| c.to_s.start_with?(prefix) }.sort
end

check("Etc::VERSION", "1.4.6") { Etc::VERSION }
check("Etc::SC constants", 121) { constants_with("SC_").size }
check("Etc::PC constants", 20) { constants_with("PC_").size }
check("Etc::CS constants", 14) { constants_with("CS_").size }
show("Etc::SC", digest(constants_with("SC_").map { |c| "#{c}=#{Etc.const_get(c)}" }))
show("Etc::PC", digest(constants_with("PC_").map { |c| "#{c}=#{Etc.const_get(c)}" }))
show("Etc::CS", digest(constants_with("CS_").map { |c| "#{c}=#{Etc.const_get(c)}" }))
check("Etc::SC_ARG_MAX", 1) { Etc::SC_ARG_MAX }
check("Etc::SC_PAGESIZE", Etc::SC_PAGE_SIZE) { Etc::SC_PAGESIZE }
check("Etc::PC_PATH_MAX", 5) { Etc::PC_PATH_MAX }
check("Etc::CS_PATH", 1) { Etc::CS_PATH }

check("Etc.nprocessors", `sysctl -n hw.ncpu`.to_i) { Etc.nprocessors }
show("Etc.nprocessors", Etc.nprocessors)

check("Etc.getlogin", `id -un`.chomp) { Etc.getlogin }
show("Etc.getlogin", Etc.getlogin)

check("Etc.sysconfdir", RbConfig::CONFIG["sysconfdir"]) { Etc.sysconfdir }
show("Etc.sysconfdir", Etc.sysconfdir)

check("Etc.systmpdir is a directory", true) { File.directory?(Etc.systmpdir) }
check("Etc.systmpdir ends with a slash", "/") { Etc.systmpdir[-1] }
show("Etc.systmpdir", Etc.systmpdir)

check("Etc.uname keys", [:sysname, :nodename, :release, :version, :machine]) { Etc.uname.keys }
check("Etc.uname sysname", `uname -s`.chomp) { Etc.uname[:sysname] }
check("Etc.uname nodename", `uname -n`.chomp) { Etc.uname[:nodename] }
check("Etc.uname release", `uname -r`.chomp) { Etc.uname[:release] }
check("Etc.uname version", `uname -v`.chomp) { Etc.uname[:version] }
check("Etc.uname machine", `uname -m`.chomp) { Etc.uname[:machine] }
show("Etc.uname", Etc.uname)
nodename = `uname -n`.chomp
ENV["UNAME_NODENAME"] = "picoruby-polyfill"
check("Etc.uname ignores UNAME_NODENAME", nodename) { Etc.uname[:nodename] }
ENV.delete("UNAME_NODENAME")

def listed_names(category)
  `dscacheutil -q #{category}`.lines.select { |l| l.start_with?("name: ") }.map { |l| l.chomp.sub("name: ", "") }
end

check("Etc.getpwuid current user", [Process.uid, Process.gid]) { pw = Etc.getpwuid; [pw.uid, pw.gid] }
check("Etc.getpwuid root", ["root", 0, 0, "/var/root", "/bin/sh"]) do
  pw = Etc.getpwuid(0)
  [pw.name, pw.uid, pw.gid, pw.dir, pw.shell]
end
check("Etc.getpwuid class", Etc::Passwd) { Etc.getpwuid(0).class }
check("Etc.getpwuid nobody", ["nobody", 4294967294, 4294967294]) do
  pw = Etc.getpwuid(4294967294)
  [pw.name, pw.uid, pw.gid]
end
check("Etc.getpwuid negative uid", "nobody") { Etc.getpwuid(-2).name }
check("Etc.getpwuid float uid", "daemon") { Etc.getpwuid(1.5).name }
show("Etc.getpwuid", Etc.getpwuid)
show("Etc.getpwuid root", Etc.getpwuid(0))
check_raises("Etc.getpwuid unknown uid", ArgumentError, "can't find user for 99999") { Etc.getpwuid(99999) }
check_raises("Etc.getpwuid uid -1", ArgumentError, "can't find user for -1") { Etc.getpwuid(-1) }
check_raises("Etc.getpwuid string", TypeError, "no implicit conversion of String into Integer") { Etc.getpwuid("0") }
check_raises("Etc.getpwuid nil", TypeError, "no implicit conversion of nil into Integer") { Etc.getpwuid(nil) }

check("Etc.getpwnam root", ["root", 0, "/var/root"]) do
  pw = Etc.getpwnam("root")
  [pw.name, pw.uid, pw.dir]
end
check("Etc.getpwnam current user", Process.uid) { Etc.getpwnam(Etc.getlogin).uid }
check("Etc.getpwnam equals getpwuid", Etc.getpwuid(0)) { Etc.getpwnam("root") }
check_raises("Etc.getpwnam quote in name", ArgumentError, "can't find user for a'b; echo") { Etc.getpwnam("a'b; echo") }
show("Etc.getpwnam _krbfast", Etc.getpwnam("_krbfast"))
check_raises("Etc.getpwnam unknown", ArgumentError, "can't find user for nonexistentxyz") { Etc.getpwnam("nonexistentxyz") }
check_raises("Etc.getpwnam empty", ArgumentError, "can't find user for ") { Etc.getpwnam("") }
check_raises("Etc.getpwnam integer", TypeError, "no implicit conversion of Integer into String") { Etc.getpwnam(1) }
check_raises("Etc.getpwnam nil", TypeError, "no implicit conversion of nil into String") { Etc.getpwnam(nil) }
check_raises("Etc.getpwnam null byte", ArgumentError, "string contains null byte") { Etc.getpwnam("a\0b") }

check("Etc.getgrgid current group", Process.gid) { Etc.getgrgid.gid }
check("Etc.getgrgid wheel", ["wheel", 0, ["root"]]) do
  gr = Etc.getgrgid(0)
  [gr.name, gr.gid, gr.mem]
end
check("Etc.getgrgid class", Etc::Group) { Etc.getgrgid(0).class }
check("Etc.getgrgid nobody", ["nobody", 4294967294, []]) do
  gr = Etc.getgrgid(-2)
  [gr.name, gr.gid, gr.mem]
end
check("Etc.getgrgid nogroup", ["nogroup", 4294967295]) do
  gr = Etc.getgrgid(-1)
  [gr.name, gr.gid]
end
show("Etc.getgrgid", Etc.getgrgid)
show("Etc.getgrgid staff", Etc.getgrgid(20))
check_raises("Etc.getgrgid unknown", ArgumentError, "can't find group for 99999") { Etc.getgrgid(99999) }
check_raises("Etc.getgrgid string", TypeError, "no implicit conversion of String into Integer") { Etc.getgrgid("0") }
check_raises("Etc.getgrgid nil", TypeError, "no implicit conversion of nil into Integer") { Etc.getgrgid(nil) }

check("Etc.getgrnam wheel", ["wheel", 0]) do
  gr = Etc.getgrnam("wheel")
  [gr.name, gr.gid]
end
check("Etc.getgrnam equals getgrgid", Etc.getgrgid(20)) { Etc.getgrnam("staff") }
show("Etc.getgrnam admin", Etc.getgrnam("admin"))
check_raises("Etc.getgrnam unknown", ArgumentError, "can't find group for nonexistentxyz") { Etc.getgrnam("nonexistentxyz") }
check_raises("Etc.getgrnam integer", TypeError, "no implicit conversion of Integer into String") { Etc.getgrnam(0) }

Etc.endpwent
first_pw = Etc.getpwent
second_pw = Etc.getpwent
check("Etc.getpwent class", Etc::Passwd) { first_pw.class }
check("Etc.getpwent sequence", listed_names("user")[0, 2]) { [first_pw.name, second_pw.name] }
show("Etc.getpwent first", first_pw)
check("Etc.setpwent returns nil", nil) { Etc.setpwent }
check("Etc.setpwent restarts", first_pw) { Etc.getpwent }
check("Etc.endpwent returns nil", nil) { Etc.endpwent }
check("Etc.endpwent restarts", first_pw) { Etc.getpwent }
check("Etc.getpwent end of list", nil) do
  Etc.setpwent
  nil while Etc.getpwent
  Etc.getpwent
end
Etc.endpwent
pw_names = []
Etc.setpwent
while (pw = Etc.getpwent)
  pw_names << pw.name
end
Etc.endpwent
show("Etc.getpwent all", digest(pw_names))

Etc.endgrent
first_gr = Etc.getgrent
second_gr = Etc.getgrent
check("Etc.getgrent class", Etc::Group) { first_gr.class }
check("Etc.getgrent sequence", listed_names("group")[0, 2]) { [first_gr.name, second_gr.name] }
show("Etc.getgrent first", first_gr)
check("Etc.setgrent returns nil", nil) { Etc.setgrent }
check("Etc.setgrent restarts", first_gr) { Etc.getgrent }
check("Etc.endgrent returns nil", nil) { Etc.endgrent }
check("Etc.endgrent restarts", first_gr) { Etc.getgrent }
check("Etc.getgrent end of list", nil) do
  Etc.setgrent
  nil while Etc.getgrent
  Etc.getgrent
end
Etc.endgrent

all_pw = []
check("Etc.passwd returns nil with a block", nil) { Etc.passwd { |pw| all_pw << pw } }
check("Etc.passwd yields Passwd", true) { all_pw.all? { |pw| pw.is_a?(Etc::Passwd) } }
check("Etc.passwd names", listed_names("user")) { all_pw.map(&:name) }
show("Etc.passwd", digest(all_pw.map(&:inspect)))
check("Etc.passwd without a block", Etc::Passwd) { Etc.passwd.class }
Etc.endpwent
check("Etc.passwd without a block is the next entry", all_pw[0]) { Etc.passwd }
Etc.endpwent
check("Etc.passwd break value", 5) { Etc.passwd { break 5 } }
check("Etc.passwd after break restarts", all_pw[0]) { Etc.getpwent }
Etc.endpwent
check_raises("Etc.passwd parallel iteration", RuntimeError, "parallel passwd iteration") { Etc.passwd { Etc.passwd { } } }
check("Etc.passwd usable after a parallel iteration error", nil) { Etc.passwd { } }

all_gr = []
check("Etc.group returns nil with a block", nil) { Etc.group { |gr| all_gr << gr } }
check("Etc.group yields Group", true) { all_gr.all? { |gr| gr.is_a?(Etc::Group) } }
check("Etc.group names", listed_names("group")) { all_gr.map(&:name) }
show("Etc.group", digest(all_gr.map(&:inspect)))
check("Etc.group without a block", Etc::Group) { Etc.group.class }
Etc.endgrent
check("Etc.group without a block is the next entry", all_gr[0]) { Etc.group }
Etc.endgrent
check("Etc.group break value", 5) { Etc.group { break 5 } }
check("Etc.group after break restarts", all_gr[0]) { Etc.getgrent }
Etc.endgrent
check_raises("Etc.group parallel iteration", RuntimeError, "parallel group iteration") { Etc.group { Etc.group { } } }
check("Etc.group usable after a parallel iteration error", nil) { Etc.group { } }

check("Etc::Passwd.each returns the class", Etc::Passwd) { Etc::Passwd.each { } }
check("Etc::Passwd.each yields every entry", all_pw) do
  seen = []
  Etc::Passwd.each { |pw| seen << pw }
  seen
end
check("Etc::Passwd.each without a block", Enumerator) { Etc::Passwd.each.class }
check("Etc::Passwd Enumerable", all_pw[0]) { Etc::Passwd.first }
check("Etc::Passwd Enumerable map", all_pw.size) { Etc::Passwd.map(&:uid).size }
check("Etc::Group.each returns the class", Etc::Group) { Etc::Group.each { } }
check("Etc::Group.each yields every entry", all_gr) do
  seen = []
  Etc::Group.each { |gr| seen << gr }
  seen
end
check("Etc::Group.each without a block", Enumerator) { Etc::Group.each.class }
check("Etc::Group Enumerable", all_gr[0]) { Etc::Group.first }
check_raises("Etc::Passwd.each parallel iteration", RuntimeError, "parallel passwd iteration") { Etc::Passwd.each { Etc::Passwd.each { } } }
check_raises("Etc::Group.each parallel iteration", RuntimeError, "parallel group iteration") { Etc::Group.each { Etc::Group.each { } } }

check("Etc.sysconf SC_ARG_MAX", `getconf ARG_MAX`.to_i) { Etc.sysconf(Etc::SC_ARG_MAX) }
check("Etc.sysconf SC_PAGESIZE", `getconf PAGESIZE`.to_i) { Etc.sysconf(Etc::SC_PAGESIZE) }
check("Etc.sysconf SC_NPROCESSORS_CONF", `sysctl -n hw.ncpu`.to_i) { Etc.sysconf(Etc::SC_NPROCESSORS_CONF) }
check("Etc.sysconf SC_PHYS_PAGES", `sysctl -n hw.memsize`.to_i) { Etc.sysconf(Etc::SC_PHYS_PAGES) * Etc.sysconf(Etc::SC_PAGESIZE) }
check("Etc.sysconf SC_THREAD_KEYS_MAX", 512) { Etc.sysconf(Etc::SC_THREAD_KEYS_MAX) }
check("Etc.sysconf SC_THREAD_STACK_MIN", 16384) { Etc.sysconf(Etc::SC_THREAD_STACK_MIN) }
check("Etc.sysconf SC_THREAD_THREADS_MAX", nil) { Etc.sysconf(Etc::SC_THREAD_THREADS_MAX) }
check("Etc.sysconf undefined option", nil) { Etc.sysconf(Etc::SC_TIMERS) }
check("Etc.sysconf SC_VERSION", 200112) { Etc.sysconf(Etc::SC_VERSION) }
sysconf_lines = constants_with("SC_").map { |c| "#{c}=#{Etc.sysconf(Etc.const_get(c)).inspect}" }
check("Etc.sysconf every SC constant", constants_with("SC_").size) { sysconf_lines.size }
show("Etc.sysconf", digest(sysconf_lines))
check_raises("Etc.sysconf unknown name", Errno::EINVAL, "Invalid argument - sysconf") { Etc.sysconf(99999) }
check_raises("Etc.sysconf negative name", Errno::EINVAL, "Invalid argument - sysconf") { Etc.sysconf(-1) }
check_raises("Etc.sysconf string", TypeError, "no implicit conversion of String into Integer") { Etc.sysconf("a") }
check_raises("Etc.sysconf nil", TypeError, "no implicit conversion from nil to integer") { Etc.sysconf(nil) }

check("Etc.confstr CS_PATH", "/usr/bin:/bin:/usr/sbin:/sbin") { Etc.confstr(Etc::CS_PATH) }
check("Etc.confstr empty value", "") { Etc.confstr(Etc::CS_POSIX_V6_ILP32_OFF32_CFLAGS) }
check("Etc.confstr CS_POSIX_V6_LP64_OFF64_CFLAGS", "-W 64") { Etc.confstr(Etc::CS_POSIX_V6_LP64_OFF64_CFLAGS) }
confstr_lines = constants_with("CS_").map { |c| "#{c}=#{Etc.confstr(Etc.const_get(c)).inspect}" }
check("Etc.confstr every CS constant", constants_with("CS_").size) { confstr_lines.size }
show("Etc.confstr", digest(confstr_lines))
check_raises("Etc.confstr unknown name", Errno::EINVAL, "Invalid argument - confstr") { Etc.confstr(99999) }
check_raises("Etc.confstr zero", Errno::EINVAL, "Invalid argument - confstr") { Etc.confstr(0) }
check_raises("Etc.confstr string", TypeError, "no implicit conversion of String into Integer") { Etc.confstr("a") }

pw = Etc::Passwd.new("n", "x", 1, 2, "g", "/d", "/s", 3, "c", 4)
check("Etc::Passwd.new", ["n", "x", 1, 2, "g", "/d", "/s", 3, "c", 4]) { pw.to_a }
check("Etc::Passwd.[]", pw) { Etc::Passwd["n", "x", 1, 2, "g", "/d", "/s", 3, "c", 4] }
check("Etc::Passwd.members", [:name, :passwd, :uid, :gid, :gecos, :dir, :shell, :change, :uclass, :expire]) { Etc::Passwd.members }
check("Etc::Passwd.inspect", "Etc::Passwd") { Etc::Passwd.inspect }
check("Etc::Passwd.keyword_init?", nil) { Etc::Passwd.keyword_init? }
check("Etc::Passwd#name", "n") { pw.name }
check("Etc::Passwd#passwd", "x") { pw.passwd }
check("Etc::Passwd#uid", 1) { pw.uid }
check("Etc::Passwd#gid", 2) { pw.gid }
check("Etc::Passwd#gecos", "g") { pw.gecos }
check("Etc::Passwd#dir", "/d") { pw.dir }
check("Etc::Passwd#shell", "/s") { pw.shell }
check("Etc::Passwd#change", 3) { pw.change }
check("Etc::Passwd#uclass", "c") { pw.uclass }
check("Etc::Passwd#expire", 4) { pw.expire }
check("Etc::Passwd#name=", "m") { pw.name = "m"; pw.name }
check("Etc::Passwd#passwd=", "y") { pw.passwd = "y"; pw.passwd }
check("Etc::Passwd#uid=", 11) { pw.uid = 11; pw.uid }
check("Etc::Passwd#gid=", 12) { pw.gid = 12; pw.gid }
check("Etc::Passwd#gecos=", "h") { pw.gecos = "h"; pw.gecos }
check("Etc::Passwd#dir=", "/e") { pw.dir = "/e"; pw.dir }
check("Etc::Passwd#shell=", "/t") { pw.shell = "/t"; pw.shell }
check("Etc::Passwd#change=", 13) { pw.change = 13; pw.change }
check("Etc::Passwd#uclass=", "d") { pw.uclass = "d"; pw.uclass }
check("Etc::Passwd#expire=", 14) { pw.expire = 14; pw.expire }
check("Etc::Passwd inspect", "#<struct Etc::Passwd name=\"m\", passwd=\"y\", uid=11, gid=12, gecos=\"h\", dir=\"/e\", shell=\"/t\", change=13, uclass=\"d\", expire=14>") { pw.inspect }

gr = Etc::Group.new("n", "x", 1, ["a", "b"])
check("Etc::Group.new", ["n", "x", 1, ["a", "b"]]) { gr.to_a }
check("Etc::Group.[]", gr) { Etc::Group["n", "x", 1, ["a", "b"]] }
check("Etc::Group.members", [:name, :passwd, :gid, :mem]) { Etc::Group.members }
check("Etc::Group.inspect", "Etc::Group") { Etc::Group.inspect }
check("Etc::Group.keyword_init?", nil) { Etc::Group.keyword_init? }
check("Etc::Group#name", "n") { gr.name }
check("Etc::Group#passwd", "x") { gr.passwd }
check("Etc::Group#gid", 1) { gr.gid }
check("Etc::Group#mem", ["a", "b"]) { gr.mem }
check("Etc::Group#name=", "m") { gr.name = "m"; gr.name }
check("Etc::Group#passwd=", "y") { gr.passwd = "y"; gr.passwd }
check("Etc::Group#gid=", 11) { gr.gid = 11; gr.gid }
check("Etc::Group#mem=", ["c"]) { gr.mem = ["c"]; gr.mem }
check("Etc::Group inspect", "#<struct Etc::Group name=\"m\", passwd=\"y\", gid=11, mem=[\"c\"]>") { gr.inspect }

check_finish
