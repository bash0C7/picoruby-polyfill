require_relative "check"

observe("Errno::ENOENT.new") { Errno::ENOENT.new.message }
observe("Errno::ENOENT.new msg") { Errno::ENOENT.new("x").message }
observe("Errno::ENOENT.new nil") { Errno::ENOENT.new(nil).message }
observe("Errno::ENOENT.new msg func") { Errno::ENOENT.new("x", "func").message }
observe("Errno::ENOENT.new nil func") { Errno::ENOENT.new(nil, "func").message }
observe("Errno::ENOENT.new msg nil") { Errno::ENOENT.new("x", nil).message }
observe("Errno::ENOENT.new int") { Errno::ENOENT.new(1).message }
observe("Errno::ENOENT.new sym") { Errno::ENOENT.new(:s).message }
observe("Errno::ENOENT.new three") { Errno::ENOENT.new("a", "b", "c").message }
observe("Errno::ENOENT.new empty") { Errno::ENOENT.new("").message }
observe("Errno::EINVAL.new") { Errno::EINVAL.new("setenv(P=X)").message }
observe("IO::EAGAINWaitReadable.new") { IO::EAGAINWaitReadable.new("x").message }
observe("Errno::EWOULDBLOCK.new") { Errno::EWOULDBLOCK.new.message }
observe("Errno::EACCES raised") { raise Errno::EACCES, "p" }
observe("Errno::EACCES raised class") { raise Errno::EACCES }
observe("Errno::EACCES raised inst") { raise Errno::EACCES.new("q") }
observe("Errno::EACCES raised msg") { raise Errno::EACCES, "p", ["a:1"] }
observe("SystemCallError.new new msg") { SystemCallError.new("x").message }
observe("SystemCallError.new new msg errno") { SystemCallError.new("x", 13).message }
observe("SystemCallError.new new msg errno class") { SystemCallError.new("x", 13).class }
observe("SystemCallError.new new errno") { SystemCallError.new(13).class }
observe("SystemCallError.new new nil errno") { SystemCallError.new(nil, 13).message }
observe("SystemCallError.new new msg errno func") { SystemCallError.new("x", 13, "func").message }
observe("SystemCallError.new new unknown") { SystemCallError.new("x", 99999).message }
observe("SystemCallError.new new unknown class") { SystemCallError.new("x", 99999).class }
observe("SystemCallError.new new unknown errno") { SystemCallError.new("x", 99999).errno }
observe("SystemCallError.new errno") { SystemCallError.new("x").errno }
observe("SystemCallError === Errno::ENOENT.new") { SystemCallError === Errno::ENOENT.new }
observe("SystemCallError.new === errno equal") { Errno::ENOENT === SystemCallError.new("x", 2) }
observe("Errno::ENOENT.new kw") { Errno::ENOENT.new("x", foo: 1) }
observe("SystemCallError.new no args") { SystemCallError.new }
observe("SystemCallError.new too many") { SystemCallError.new(1, 2, 3, 4) }
observe("Errno::ENOENT.new ==") { Errno::ENOENT.new("x") == Errno::ENOENT.new("x") }
observe("Errno::ENOENT.new inspect") { Errno::ENOENT.new("x").inspect }
observe("Errno::EWOULDBLOCK.new is Errno::EAGAIN") { Errno::EWOULDBLOCK.new.class }
observe("Errno::ENOENT.new keeps errno") { Errno::ENOENT.new("x").errno }

check_finish
