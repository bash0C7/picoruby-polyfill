require_relative "check"

BASE = File.expand_path("../../tmp", File.dirname(File.expand_path(__FILE__)))
D = File.join(BASE, "file_ops_test_dir")
system("rm", "-rf", D)
Dir.mkdir(D)
File.write("#{D}/file", "hello world")
File.write("#{D}/other", "x")
Dir.mkdir("#{D}/dir")
File.symlink("#{D}/file", "#{D}/link")
File.symlink("#{D}/nowhere", "#{D}/dangling")

uid = `id -u`.to_i
gid = `id -g`.to_i
observe("File.link") { File.link("#{D}/file", "#{D}/hard") }
observe("File.link content") { File.read("#{D}/hard") }
observe("File.link same inode") { File.identical?("#{D}/file", "#{D}/hard") }
observe("File.link exists") { File.link("#{D}/file", "#{D}/hard") }
observe("File.link missing") { File.link("#{D}/missing", "#{D}/h2") }
observe("File.link dir") { File.link("#{D}/dir", "#{D}/h3") }
observe("File.link deeper") { File.link("#{D}/file", "#{D}/missing/h4") }
observe("File.link int") { File.link(1, "x") }
observe("File.link nil") { File.link("a", nil) }
observe("File.link args") { File.link("a") }
observe("File.link symlink") { File.link("#{D}/link", "#{D}/h5"); File.symlink?("#{D}/h5") }
observe("File.mkfifo") { File.mkfifo("#{D}/fifo") }
observe("File.mkfifo ftype") { File.ftype("#{D}/fifo") }
observe("File.mkfifo mode") { File.mkfifo("#{D}/fifo2", 0600); File.world_readable?("#{D}/fifo2") }
observe("File.mkfifo mode 644") { File.mkfifo("#{D}/fifo3", 0644); File.world_readable?("#{D}/fifo3") }
observe("File.mkfifo exists") { File.mkfifo("#{D}/fifo") }
observe("File.mkfifo deeper") { File.mkfifo("#{D}/missing/f") }
observe("File.mkfifo int") { File.mkfifo(1) }
observe("File.mkfifo bad mode") { File.mkfifo("#{D}/f9", "x") }
observe("File.mkfifo args") { File.mkfifo }
observe("File.chown self") { File.chown(uid, gid, "#{D}/file") }
observe("File.chown nil nil") { File.chown(nil, nil, "#{D}/file") }
observe("File.chown -1 -1") { File.chown(-1, -1, "#{D}/file") }
observe("File.chown many") { File.chown(uid, nil, "#{D}/file", "#{D}/other") }
observe("File.chown none") { File.chown(uid, gid) }
observe("File.chown group only") { File.chown(nil, gid, "#{D}/file") }
observe("File.chown missing") { File.chown(uid, gid, "#{D}/missing") }
observe("File.chown missing second") { File.chown(uid, gid, "#{D}/file", "#{D}/missing") }
observe("File.chown other user") { File.chown(0, 0, "#{D}/file") }
observe("File.chown string id") { File.chown("x", nil, "#{D}/file") }
observe("File.chown float id") { File.chown(1.5, nil, "#{D}/file") }
observe("File.chown int path") { File.chown(uid, gid, 1) }
observe("File.chown args") { File.chown(uid) }
observe("File.chown follows link") { File.chown(uid, gid, "#{D}/link") }
observe("File.chown dangling") { File.chown(uid, gid, "#{D}/dangling") }
observe("File.chown dir") { File.chown(uid, gid, "#{D}/dir") }
observe("File.lchown") { File.lchown(uid, gid, "#{D}/link") }
observe("File.lchown none") { File.lchown(uid, gid) }
observe("File.lchown missing") { File.lchown(uid, gid, "#{D}/missing") }
observe("File.lchown dangling") { File.lchown(uid, gid, "#{D}/dangling") }
observe("File.lchown many") { File.lchown(nil, nil, "#{D}/link", "#{D}/file") }
observe("File.lchown other user") { File.lchown(0, 0, "#{D}/link") }
observe("File.chmod file") { File.chmod(0600, "#{D}/file") }
observe("File.chmod mode") { File.world_readable?("#{D}/file") }
observe("File.lchmod") { File.lchmod(0600, "#{D}/link") }
observe("File.lchmod file") { File.lchmod(0644, "#{D}/file") }
observe("File.lchmod missing") { File.lchmod(0600, "#{D}/missing") }
observe("File.lchmod none") { File.lchmod(0600) }
observe("File.lchmod bad") { File.lchmod("x", "#{D}/link") }
observe("File#chmod") { File.open("#{D}/file") { |f| f.chmod(0640) } }
observe("File#chmod effect") { File.world_readable?("#{D}/file") }
observe("File#chmod 644") { File.open("#{D}/file") { |f| f.chmod(0644); File.world_readable?("#{D}/file") } }
observe("File#chmod closed") { f = File.open("#{D}/file"); f.close; f.chmod(0644) }
observe("File#chmod bad") { File.open("#{D}/file") { |f| f.chmod("x") } }
observe("File#chown") { File.open("#{D}/file") { |f| f.chown(uid, gid) } }
observe("File#chown nil") { File.open("#{D}/file") { |f| f.chown(nil, nil) } }
observe("File#chown other") { File.open("#{D}/file") { |f| f.chown(0, 0) } }
observe("File#chown closed") { f = File.open("#{D}/file"); f.close; f.chown(uid, gid) }
observe("File.truncate") { [File.truncate("#{D}/file", 5), File.read("#{D}/file")] }
observe("File.truncate grow") { [File.truncate("#{D}/file", 8), File.read("#{D}/file").bytes.size] }
observe("File.truncate zero") { [File.truncate("#{D}/file", 0), File.size("#{D}/file")] }
observe("File.truncate missing") { File.truncate("#{D}/missing", 0) }
observe("File.truncate dir") { File.truncate("#{D}/dir", 0) }
observe("File.truncate negative") { File.truncate("#{D}/file", -1) }
observe("File.truncate int path") { File.truncate(1, 0) }
observe("File.truncate string len") { File.truncate("#{D}/file", "x") }
observe("File.truncate follows link") { File.write("#{D}/file", "abcdef"); File.truncate("#{D}/link", 2); File.read("#{D}/file") }
observe("File.truncate to_path") { o = Object.new; def o.to_path; "#{D}/file"; end; File.truncate(o, 1) }
observe("File.truncate float") { File.write("#{D}/file", "abcdef"); File.truncate("#{D}/file", 2.7); File.read("#{D}/file") }
observe("File.truncate args") { File.truncate("#{D}/file") }
observe("File.realdirpath") { File.realdirpath("#{D}/file") == File.realpath("#{D}/file") }
observe("File.realdirpath missing last") { File.realdirpath("#{D}/missing") == File.join(File.realpath(D), "missing") }
observe("File.realdirpath missing deeper") { File.realdirpath("#{D}/missing/deeper") }
observe("File.realdirpath link") { File.realdirpath("#{D}/link") == File.realpath("#{D}/file") }
observe("File.realdirpath dangling") { File.realdirpath("#{D}/dangling").sub(File.realpath(D), "R") }
observe("File.realdirpath relative") { Dir.chdir(D) { File.realdirpath("file") == File.realpath("#{D}/file") } }
observe("File.realdirpath relative missing") { Dir.chdir(D) { File.realdirpath("nothere") == File.join(File.realpath(D), "nothere") } }
observe("File.realdirpath base") { File.realdirpath("nothere", D) == File.join(File.realpath(D), "nothere") }
observe("File.realdirpath dotdot") { File.realdirpath("#{D}/dir/../file") == File.realpath("#{D}/file") }
observe("File.realdirpath dotdot missing") { File.realdirpath("#{D}/dir/../nothere") == File.join(File.realpath(D), "nothere") }
observe("File.realdirpath int") { File.realdirpath(1) }
observe("File.realdirpath nil") { File.realdirpath(nil) }
observe("File.realdirpath to_path") { o = Object.new; def o.to_path; "#{D}/file"; end; File.realdirpath(o) == File.realpath("#{D}/file") }
observe("File.realdirpath root") { File.realdirpath("/") }
observe("File.realdirpath tmp link") { File.realdirpath("/tmp/nonexistentfoo") }
observe("File.realdirpath empty") { File.realdirpath("") == File.realpath(Dir.pwd) }
observe("File.chmod arity") { File.method(:chmod).arity }
observe("File.link arity") { File.method(:link).arity }
observe("File.chown arity") { File.method(:chown).arity }
observe("File.lchown arity") { File.method(:lchown).arity }
observe("File.lchmod arity") { File.method(:lchmod).arity }
observe("File.mkfifo arity") { File.method(:mkfifo).arity }
observe("File.truncate arity") { File.method(:truncate).arity }
observe("File.realdirpath arity") { File.method(:realdirpath).arity }
observe("File#chmod arity") { File.instance_method(:chmod).arity }
observe("File#chown arity") { File.instance_method(:chown).arity }

system("rm", "-rf", D)
check_finish
