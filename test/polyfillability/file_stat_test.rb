require_relative "check"

BASE = File.expand_path("../../tmp", File.dirname(File.expand_path(__FILE__)))
DIR = File.join(BASE, "file_stat_test_dir")
system("rm", "-rf", DIR)
Dir.mkdir(DIR)

def at(name)
  File.join(DIR, name)
end

File.write(at("file"), "hello")
File.write(at("empty"), "")
File.write(at("ro"), "x")
File.write(at("noaccess"), "x")
File.write(at("exec"), "#!/bin/sh\n")
File.write(at("setuid"), "x")
File.write(at("worldw"), "x")
Dir.mkdir(at("sub"))
Dir.mkdir(at("sticky"))
system("chmod", "444", at("ro"))
system("chmod", "000", at("noaccess"))
system("chmod", "755", at("exec"))
system("chmod", "4755", at("setuid"))
system("chmod", "666", at("worldw"))
system("chmod", "1777", at("sticky"))
system("chmod", "755", at("sub"))
system("mkfifo", at("fifo"))
File.symlink(at("file"), at("link"))
File.symlink(at("sub"), at("dlink"))
File.symlink(at("nonexistent"), at("dangling"))
["file", "empty", "ro", "noaccess", "exec", "setuid", "worldw", "sub", "sticky", "fifo"].each do |name|
  File.utime(Time.at(1_000_000_000), Time.at(1_000_000_500), at(name))
end

PLAIN = ["file", "empty", "ro", "noaccess", "exec", "setuid", "worldw", "sub", "sticky", "fifo"]
LINKS = ["link", "dlink", "dangling"]
FOLLOWED = ["file", "empty", "ro", "noaccess", "exec", "setuid", "worldw", "sub", "sticky", "fifo", "link", "dlink"]

[
  :directory?, :file?, :pipe?, :socket?, :blockdev?, :chardev?, :readable?, :readable_real?, :writable?,
  :writable_real?, :executable?, :executable_real?, :world_readable?, :world_writable?, :sticky?, :setuid?,
  :setgid?, :owned?, :grpowned?, :zero?, :size, :size?, :ftype, :symlink?
].each do |name|
  observe("File::Stat##{name}") { FOLLOWED.map { |entry| File.stat(at(entry)).send(name) } }
  observe("File.lstat##{name} on files that are not links") { PLAIN.map { |entry| File.lstat(at(entry)).send(name) } }
end

observe("File::Stat#atime") { PLAIN.map { |entry| File.stat(at(entry)).atime.to_i } }
observe("File::Stat#mtime") { PLAIN.map { |entry| File.stat(at(entry)).mtime.to_i } }
observe("File::Stat#ctime") { PLAIN.map { |entry| File.stat(at(entry)).ctime.class } }
observe("File::Stat#ctime is not before mtime") { PLAIN.map { |entry| stat = File.stat(at(entry)); stat.ctime >= stat.mtime } }
observe("File::Stat#birthtime") { PLAIN.map { |entry| File.stat(at(entry)).birthtime.class } }
observe("File::Stat#atime class") { File.stat(at("file")).atime.class }
observe("File::Stat#mtime of a link is the target's") { File.stat(at("link")).mtime.to_i }
observe("File::Stat#size of a link is the target's") { [File.stat(at("link")).size, File.stat(at("dlink")).size == File.stat(at("sub")).size] }
observe("File::Stat#symlink? through stat") { FOLLOWED.map { |entry| File.stat(at(entry)).symlink? } }
observe("File::Stat#ftype through stat") { FOLLOWED.map { |entry| File.stat(at(entry)).ftype } }

observe("File.lstat#symlink? on links") { LINKS.map { |entry| File.lstat(at(entry)).symlink? } }
observe("File.lstat#ftype on links") { LINKS.map { |entry| File.lstat(at(entry)).ftype } }
observe("File.lstat#size on links is the length of the link text") { LINKS.map { |entry| File.lstat(at(entry)).size } }
observe("File.lstat#size? on links") { LINKS.map { |entry| File.lstat(at(entry)).size? } }
observe("File.lstat#zero? on links") { LINKS.map { |entry| File.lstat(at(entry)).zero? } }
observe("File.lstat#directory? on links") { LINKS.map { |entry| File.lstat(at(entry)).directory? } }
observe("File.lstat#file? on links") { LINKS.map { |entry| File.lstat(at(entry)).file? } }
observe("File.lstat#pipe? on links") { LINKS.map { |entry| File.lstat(at(entry)).pipe? } }
observe("File.lstat#socket? on links") { LINKS.map { |entry| File.lstat(at(entry)).socket? } }
observe("File.lstat#blockdev? on links") { LINKS.map { |entry| File.lstat(at(entry)).blockdev? } }
observe("File.lstat#chardev? on links") { LINKS.map { |entry| File.lstat(at(entry)).chardev? } }
observe("File.lstat#sticky? on links") { LINKS.map { |entry| File.lstat(at(entry)).sticky? } }
observe("File.lstat#setuid? on links") { LINKS.map { |entry| File.lstat(at(entry)).setuid? } }
observe("File.lstat#setgid? on links") { LINKS.map { |entry| File.lstat(at(entry)).setgid? } }
observe("File.lstat of a link to a directory") { stat = File.lstat(at("dlink")); [stat.directory?, stat.symlink?, stat.ftype] }

observe("File.stat of devices") { ["/dev/null"].map { |entry| stat = File.stat(entry); [stat.chardev?, stat.file?, stat.ftype, stat.size, stat.readable?, stat.writable?, stat.zero?] } }
observe("File.stat of the root") { stat = File.stat("/"); [stat.directory?, stat.ftype, stat.symlink?] }
observe("File.stat of a link to a directory") { stat = File.stat(at("dlink")); [stat.directory?, stat.symlink?, stat.ftype] }

observe("File.stat with a missing path") { File.stat(at("nonexistent")) }
observe("File.lstat with a missing path") { File.lstat(at("nonexistent")) }
observe("File.stat with a dangling link") { File.stat(at("dangling")) }
observe("File.stat below a file") { File.stat(at("file/x")) }
observe("File.stat below a file deeper") { File.stat(at("file/x/y")) }
observe("File.stat with an empty path") { File.stat("") }
observe("File.stat with an Integer") { File.stat(1) }
observe("File.stat with nil") { File.stat(nil) }
observe("File.stat with a null byte") { File.stat("a\0b") }
observe("File.stat without arguments") { File.stat }
observe("File.stat with two arguments") { File.stat("a", "b") }
observe("File.lstat without arguments") { File.lstat }
observe("File.stat with #to_path") do
  holder = Object.new
  holder.define_singleton_method(:to_path) { DIR }
  File.stat(holder).directory?
end
observe("File.stat with #to_str") do
  holder = Object.new
  holder.define_singleton_method(:to_str) { DIR }
  File.stat(holder).directory?
end
observe("File.stat class") { File.stat(at("file")).class }
observe("File.lstat class") { File.lstat(at("file")).class }

observe("File::Stat.new") { File::Stat.new(at("file")).size }
observe("File::Stat.new follows a link") { stat = File::Stat.new(at("link")); [stat.symlink?, stat.ftype] }
observe("File::Stat.new with a missing path") { File::Stat.new(at("nonexistent")) }
observe("File::Stat.new with an Integer") { File::Stat.new(1) }
observe("File::Stat.new with nil") { File::Stat.new(nil) }
observe("File::Stat.new without arguments") { File::Stat.new }
observe("File::Stat.new with #to_path") do
  holder = Object.new
  holder.define_singleton_method(:to_path) { DIR }
  File::Stat.new(holder).directory?
end
observe("File::Stat.new ancestors") { File::Stat.ancestors.include?(Comparable) }
observe("File::Stat.new superclass") { File::Stat.superclass }

observe("File#stat") { File.open(at("file")) { |file| file.stat.size } }
observe("File#stat class") { File.open(at("file")) { |file| file.stat.class } }
observe("File#stat of a link follows it") { File.open(at("link")) { |file| file.stat.symlink? } }
observe("File#stat on a closed file") { file = File.open(at("file")); file.close; file.stat }
observe("File#lstat") { File.open(at("file")) { |file| file.lstat.size } }
observe("File#lstat class") { File.open(at("file")) { |file| file.lstat.class } }
observe("File#lstat on a closed file") { file = File.open(at("file")); file.close; file.lstat }

observe("File::Stat#<=>") { a = File.stat(at("file")); b = File.stat(at("sub")); File.utime(Time.at(1_000_000_000), Time.at(1_000_000_900), at("sub")); c = File.stat(at("sub")); [a <=> b, b <=> a, a <=> a, a <=> c, c <=> a] }
observe("File::Stat#<=> with a non-stat") { File.stat(at("file")) <=> 1 }
observe("File::Stat#<=> sets Comparable") do
  File.utime(Time.at(1_000_000_000), Time.at(1_000_000_500), at("sub"))
  older = File.stat(at("file"))
  File.utime(Time.at(1_000_000_000), Time.at(1_000_000_900), at("sub"))
  newer = File.stat(at("sub"))
  File.utime(Time.at(1_000_000_000), Time.at(1_000_000_500), at("sub"))
  [older < newer, older > newer, older == older, older == newer, older.between?(older, newer), older.clamp(older, newer).equal?(older)]
end
observe("File::Stat#<=> sorts by mtime") do
  File.utime(Time.at(1_000_000_000), Time.at(1_000_000_900), at("empty"))
  sorted = ["empty", "file", "ro"].map { |entry| File.stat(at(entry)) }.sort.map(&:size)
  File.utime(Time.at(1_000_000_000), Time.at(1_000_000_500), at("empty"))
  sorted
end
observe("File::Stat values are taken when the stat is made") do
  File.write(at("grow"), "ab")
  stat = File.stat(at("grow"))
  File.write(at("grow"), "abcdef")
  [stat.size, File.stat(at("grow")).size]
end
observe("File::Stat#dup") { File.stat(at("file")).dup.size }
observe("File::Stat#clone") { File.stat(at("file")).clone.size }

observe("File::Stat#dev") { [File.stat("/").dev, File.stat(at("file")).dev == File.stat(DIR).dev] }
observe("File::Stat#dev_major") { File.stat("/").dev_major }
observe("File::Stat#dev_minor") { File.stat("/").dev_minor }
observe("File::Stat#ino") do
  file = File.stat(at("file")).ino
  [File.stat("/").ino, File.stat(at("link")).ino == file, File.lstat(at("link")).ino == file, File.open(at("file")) { |f| f.stat.ino } == file]
end
observe("File::Stat#nlink") { [File.stat(at("file")).nlink, File.stat(at("sub")).nlink] }
observe("File::Stat#rdev") { [File.stat("/dev/null").rdev, File.stat(at("file")).rdev] }
observe("File::Stat#rdev_major") { File.stat("/dev/null").rdev_major }
observe("File::Stat#rdev_minor") { File.stat("/dev/null").rdev_minor }
observe("File::Stat#blksize") { File.stat(at("file")).blksize.class }
observe("File::Stat#blocks") { [File.stat(at("empty")).blocks, File.stat(at("file")).blocks > 0] }
observe("File::Stat#mode") { PLAIN.map { |entry| File.stat(at(entry)).mode.to_s(8) } }
observe("File::Stat#uid") { [File.stat(at("file")).uid == Process.euid, File.stat("/").uid] }
observe("File::Stat#gid") { [File.stat(at("file")).gid == File.stat(DIR).gid, File.stat("/").gid] }
observe("File::Stat#inspect") do
  stat = File.stat(at("file"))
  birth = begin
    ", birthtime=#{stat.birthtime.inspect}"
  rescue NotImplementedError
    ""
  end
  expected = "#<File::Stat dev=0x#{stat.dev.to_s(16)}, ino=#{stat.ino}, mode=0#{stat.mode.to_s(8)}, nlink=#{stat.nlink}, " \
    "uid=#{stat.uid}, gid=#{stat.gid}, rdev=0x#{stat.rdev.to_s(16)}, size=#{stat.size}, blksize=#{stat.blksize}, " \
    "blocks=#{stat.blocks}, atime=#{stat.atime.inspect}, mtime=#{stat.mtime.inspect}, ctime=#{stat.ctime.inspect}#{birth}>"
  stat.inspect == expected
end
observe("File.lstat_of_a_symlink of a link") do
  stat = File.lstat(at("link"))
  target = File.stat(at("file"))
  [stat.mode & 0o170000 == 0o120000, stat.mtime.to_i == target.mtime.to_i, stat.ino == target.ino, stat.nlink]
end
observe("File.lstat_of_a_symlink of a dangling link") do
  stat = File.lstat(at("dangling"))
  [stat.symlink?, stat.size, stat.mode & 0o170000 == 0o120000, stat.mtime.to_i > 1_000_000_500]
end

require "tmpdir"
observe("Dir.tmpdir") { [Dir.tmpdir.class, File.directory?(Dir.tmpdir), File.writable?(Dir.tmpdir)] }
observe("Dir.tmpdir with TMPDIR") do
  saved = ENV["TMPDIR"]
  ENV["TMPDIR"] = DIR
  result = Dir.tmpdir
  saved.nil? ? ENV.delete("TMPDIR") : ENV["TMPDIR"] = saved
  result == DIR
end
observe("Dir.mktmpdir") { path = Dir.mktmpdir; result = File.directory?(path); Dir.rmdir(path); result }
observe("Dir.mktmpdir with a block") { Dir.mktmpdir { |path| File.directory?(path) } }
observe("Dir.mktmpdir with a prefix") { Dir.mktmpdir("prefix") { |path| File.basename(path).start_with?("prefix") } }
observe("Dir.mktmpdir removes the directory after a block") do
  made = nil
  Dir.mktmpdir { |path| made = path; File.write(File.join(path, "a"), "x") }
  File.exist?(made)
end
observe("Dir.mktmpdir in a directory") { Dir.mktmpdir(nil, DIR) { |path| File.dirname(path) == DIR } }

system("rm", "-rf", DIR)
check_finish
