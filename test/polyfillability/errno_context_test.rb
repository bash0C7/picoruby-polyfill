require_relative "check"

BASE = File.expand_path("../../tmp", File.dirname(File.expand_path(__FILE__)))
D = File.join(BASE, "errno_context_test_dir")
system("rm", "-rf", D)
Dir.mkdir(D)
File.write("#{D}/file", "x")
Dir.mkdir("#{D}/dir")
Dir.mkdir("#{D}/full")
File.write("#{D}/full/a", "x")
File.write("#{D}/ro", "x")
system("chmod", "000", "#{D}/ro")
M = "#{D}/missing"
MD = "#{D}/missing/deeper"

observe("File.open missing") { File.open(M) }
observe("File.open missing w deeper") { File.open(MD, "w") }
observe("File.open dir w") { File.open("#{D}/dir", "w") }
observe("File.open ro") { File.open("#{D}/ro") }
observe("File.new missing") { File.new(M) }
observe("File.read missing") { File.read(M) }
observe("File.read dir") { File.read("#{D}/dir") }
observe("File.readlines missing") { File.readlines(M) }
observe("File.binread missing") { File.binread(M) }
observe("File.write deeper") { File.write(MD, "x") }
observe("File.foreach missing") { File.foreach(M) { } }
observe("IO.read missing") { IO.read(M) }
observe("File.size missing") { File.size(M) }
observe("File.size? missing") { File.size?(M) }
observe("File.mtime missing") { File.mtime(M) }
observe("File.atime missing") { File.atime(M) }
observe("File.ctime missing") { File.ctime(M) }
observe("File.birthtime missing") { File.birthtime(M) }
observe("File.ftype missing") { File.ftype(M) }
observe("File.readlink missing") { File.readlink(M) }
observe("File.readlink file") { File.readlink("#{D}/file") }
observe("File.realpath missing") { File.realpath(M) }
observe("File.rename missing") { File.rename(M, "#{D}/new") }
observe("File.delete missing") { File.delete(M) }
observe("File.delete dir") { File.delete("#{D}/dir") }
observe("File.unlink missing") { File.unlink(M) }
observe("File.symlink exists") { File.symlink("x", "#{D}/file") }
observe("File.symlink deeper") { File.symlink("x", MD) }
observe("File.utime missing") { File.utime(Time.now, Time.now, M) }
observe("File.chmod missing") { File.chmod(0644, M) }
observe("File.truncate missing") { File.truncate(M, 0) }
observe("File.stat missing") { File.stat(M) }
observe("File.lstat missing") { File.lstat(M) }
observe("File.directory? missing") { File.directory?(M) }
observe("File.identical? missing") { File.identical?(M, M) }
observe("File.expand_path") { File.expand_path("~nonexistentuser/x") }
observe("Dir.mkdir exists") { Dir.mkdir("#{D}/dir") }
observe("Dir.mkdir deeper") { Dir.mkdir(MD) }
observe("Dir.rmdir missing") { Dir.rmdir(M) }
observe("Dir.rmdir full") { Dir.rmdir("#{D}/full") }
observe("Dir.rmdir file") { Dir.rmdir("#{D}/file") }
observe("Dir.delete missing") { Dir.delete(M) }
observe("Dir.entries missing") { Dir.entries(M) }
observe("Dir.entries file") { Dir.entries("#{D}/file") }
observe("Dir.children missing") { Dir.children(M) }
observe("Dir.each_child missing") { Dir.each_child(M) { } }
observe("Dir.foreach missing") { Dir.foreach(M) { } }
observe("Dir.open missing") { Dir.open(M) }
observe("Dir.new missing") { Dir.new(M) }
observe("Dir.chdir missing") { Dir.chdir(M) }
observe("Dir.chdir file") { Dir.chdir("#{D}/file") }
observe("Dir.empty? missing") { Dir.empty?(M) }
observe("Dir.glob missing") { Dir.glob("#{M}/*") }
observe("IO.sysopen missing") { IO.sysopen(M) }
observe("IO.popen missing") { IO.popen(["#{D}/nonexistent_cmd"]) { } }
observe("Kernel#system missing") { system("#{D}/nonexistent_cmd") }
observe("Kernel#` missing") { `#{D}/nonexistent_cmd` }
observe("File.new fd") { File.new(99999) }
observe("IO.new bad fd") { IO.new(99999) }
observe("IO#read closed") { f = File.open("#{D}/file"); f.close; f.read }
observe("IO#write closed") { f = File.open("#{D}/file"); f.close; f.write("x") }
observe("IO#read on a write-only file") { File.open("#{D}/file", "w") { |f| f.read } }
observe("IO#write on a read-only file") { File.open("#{D}/file") { |f| f.write("x") } }
observe("IO#seek negative") { File.open("#{D}/file") { |f| f.seek(-1) } }
observe("File.open bad mode") { File.open("#{D}/file", "z") }

system("chmod", "644", "#{D}/ro")
system("rm", "-rf", D)
check_finish
