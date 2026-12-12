require_relative "check"
require "open3"

check("Kernel#system with a command string", [true, false]) { [system("true"), system("false")] }
check("Kernel#system with an unknown command", nil) { system("nonesuchcommand_for_the_probe") }
check("Kernel#system sets $? to the command's status", [false, 4, false]) do
  result = system("exit 4")
  [result, $?.exitstatus, $?.success?]
end
check("Kernel#system sets $? when the command fails", [false, 1, false]) do
  result = system("false")
  [result, $?.exitstatus, $?.success?]
end
check("Kernel#system sets $? on success", [true, 0, true]) do
  result = system("true")
  [result, $?.exitstatus, $?.success?]
end
check("Kernel#system with arguments", [true, false]) { [system("test", "a b", "=", "a b"), system("test", "a", "=", "b")] }
check("Kernel#system with a quote in an argument", true) { system("test", "it's", "=", "it's") }
check("Kernel#system with an environment", [true, false]) { [system({ "PROBE_VAR" => "x y" }, "test \"$PROBE_VAR\" = 'x y'"), system({ "PROBE_VAR" => "z" }, "test \"$PROBE_VAR\" = 'x y'")] }
check("Kernel#system with in: and err: File::NULL", true) { system("cat", in: File::NULL, err: File::NULL) }
check("Kernel#system with out: to a pipe", ["abc\n", true]) do
  reader, writer = IO.pipe
  ok = system("echo", "abc", out: writer)
  writer.close
  text = reader.read
  reader.close
  [text, ok]
end
check("Kernel#system with out: to a file name", ["written\n", true]) do
  path = File.join(Dir.pwd, "process_system_probe.tmp")
  ok = system("echo", "written", out: path)
  text = File.read(path)
  File.delete(path)
  [text, ok]
end
check("Kernel#system with chdir:", true) { system("test \"$(pwd -P)\" = \"$(cd /usr && pwd -P)\"", chdir: "/usr") }
check("Kernel#system with exception: true", [true, "raised"]) do
  ok = system("true", exception: true)
  raised = begin
    system("false", exception: true)
    "no"
  rescue RuntimeError
    "raised"
  end
  [ok, raised]
end
check("Kernel#system is private", false) { Object.new.respond_to?(:system) }

check("IO.popen with a command string", "a b\n") { IO.popen("echo 'a b'") { |io| io.read } }
check("IO.popen of \"-\" forks a child that writes to the parent", "child\n") do
  IO.popen("-") { |io| io ? io.read : puts("child") }
end
check("IO.popen with an array", "a b\n") { IO.popen(["echo", "a b"]) { |io| io.read } }
check("IO.popen with a quote in an array element", "it's") { IO.popen(["printf", "%s", "it's"]) { |io| io.read } }
check("IO.popen with a shell character in an array element", "$HOME;x") { IO.popen(["printf", "%s", "$HOME;x"]) { |io| io.read } }
check("IO.popen with an environment and a string", "x y\n") { IO.popen({ "PROBE_VAR" => "x y" }, "echo \"$PROBE_VAR\"") { |io| io.read } }
check("IO.popen with an environment and an array", "x y\n") { IO.popen({ "PROBE_VAR" => "x y" }, ["sh", "-c", "echo \"$PROBE_VAR\""]) { |io| io.read } }
check("IO.popen with an environment inside the array", "x y\n") { IO.popen([{ "PROBE_VAR" => "x y" }, "sh", "-c", "echo \"$PROBE_VAR\""]) { |io| io.read } }
check("IO.popen with an array and a write mode", "abc") do
  IO.popen(["cat"], "r+") do |io|
    io.write("abc")
    io.close_write
    io.read
  end
end
check("IO.popen sets $? from an array command", 3) do
  IO.popen(["sh", "-c", "exit 3"]) { |io| io.read }
  $?.exitstatus
end

probe_dir = File.join(Dir.pwd, "process_system_probe_dir")
Dir.mkdir(probe_dir) unless Dir.exist?(probe_dir)
Dir.mkdir(File.join(probe_dir, "directory")) unless Dir.exist?(File.join(probe_dir, "directory"))
Dir.mkdir(File.join(probe_dir, "bin")) unless Dir.exist?(File.join(probe_dir, "bin"))
File.write(File.join(probe_dir, "plain_file"), "")
File.chmod(0644, File.join(probe_dir, "plain_file"))
File.write(File.join(probe_dir, "bin", "plain_in_path"), "")
File.chmod(0644, File.join(probe_dir, "bin", "plain_in_path"))
saved_path = ENV["PATH"]
ENV["PATH"] = "#{File.join(probe_dir, "bin")}:#{saved_path}"

def failure_of
  yield
  "no error"
rescue SystemCallError, ArgumentError, IOError => e
  "#{e.class}: #{e.message.gsub(Dir.pwd, "DIR")}"
end

Dir.chdir(probe_dir) do
  absolute = File.join(probe_dir, "plain_file")
  observe("IO.popen with a relative path to a file that is not executable") { failure_of { IO.popen("./plain_file") { |io| io.read } } }
  observe("IO.popen with an absolute path to a file that is not executable") { failure_of { IO.popen(absolute) { |io| io.read } } }
  observe("IO.popen with a directory") { failure_of { IO.popen("./directory") { |io| io.read } } }
  observe("IO.popen with an absolute path to a directory") { failure_of { IO.popen(File.join(probe_dir, "directory")) { |io| io.read } } }
  observe("IO.popen with a file that is not executable found through PATH") { failure_of { IO.popen("plain_in_path") { |io| io.read } } }
  observe("IO.popen with a missing relative path") { failure_of { IO.popen("./nonesuch_for_the_probe") { |io| io.read } } }
  observe("IO.popen with a file that is not executable and arguments") { failure_of { IO.popen("./plain_file a b") { |io| io.read } } }
  observe("IO.popen with an empty string") { failure_of { IO.popen("") { |io| io.read } } }
  observe("IO.popen with a blank string") { failure_of { IO.popen("  ") { |io| io.read } } }
  observe("IO.popen with an environment and an empty string") { failure_of { IO.popen({ "PROBE_VAR" => "x" }, "") { |io| io.read } } }
  observe("IO.popen with an environment and a file that is not executable") { failure_of { IO.popen({ "PROBE_VAR" => "x" }, "./plain_file") { |io| io.read } } }
  observe("IO.popen with an array whose program is a file that is not executable") { failure_of { IO.popen(["./plain_file"]) { |io| io.read } } }
  observe("IO.popen with an array whose program is an absolute path to a file that is not executable") { failure_of { IO.popen([absolute]) { |io| io.read } } }
  observe("IO.popen with an array whose program is a directory") { failure_of { IO.popen(["./directory"]) { |io| io.read } } }
  observe("IO.popen with an array whose program is not executable and found through PATH") { failure_of { IO.popen(["plain_in_path"]) { |io| io.read } } }
  observe("IO.popen with an array whose program is an empty string") { failure_of { IO.popen([""]) { |io| io.read } } }
  observe("IO.popen with an empty array") { failure_of { IO.popen([]) { |io| io.read } } }
  observe("IO.popen with an environment inside the array and a file that is not executable") { failure_of { IO.popen([{ "PROBE_VAR" => "x" }, "./plain_file"]) { |io| io.read } } }
  observe("IO.popen with an array and a missing program") { failure_of { IO.popen(["nonesuch_for_the_probe"]) { |io| io.read } } }

  observe("Kernel#` with a relative path to a file that is not executable") { failure_of { `./plain_file` } }
  observe("Kernel#` with an absolute path to a file that is not executable") { failure_of { `#{absolute}` } }
  observe("Kernel#` with a directory") { failure_of { `./directory` } }
  observe("Kernel#` with a file that is not executable found through PATH") { failure_of { `plain_in_path` } }
  observe("Kernel#` with an empty string") { failure_of { `` } }
  observe("Kernel#` with a blank string") { failure_of { `  ` } }
  observe("Kernel#` with a missing program") { failure_of { `nonesuch_for_the_probe` } }

  observe("Kernel#system with a relative path to a file that is not executable") { system("./plain_file") }
  observe("Kernel#system with an absolute path to a file that is not executable") { system(absolute) }
  observe("Kernel#system with a directory") { system("./directory") }
  observe("Kernel#system with a file that is not executable found through PATH") { system("plain_in_path") }
  observe("Kernel#system with an empty string") { system("") }
  observe("Kernel#system with a blank string") { system("  ") }
  observe("Kernel#system with a file that is not executable and arguments") { system("./plain_file", "a") }
  observe("Kernel#system with a directory and arguments") { system("./directory", "a") }
  observe("Kernel#system with a file that is not executable found through PATH and arguments") { system("plain_in_path", "a") }
  observe("Kernel#system with an empty string and arguments") { system("", "a") }
  observe("Kernel#system with a missing program and arguments") { system("nonesuch_for_the_probe", "a") }
  observe("Kernel#system with an array and a file that is not executable") { system(["./plain_file", "argv0"]) }
  observe("Kernel#system with an environment and a file that is not executable") { system({ "PROBE_VAR" => "x" }, "./plain_file") }
  observe("Kernel#system with exception: true and a file that is not executable") { failure_of { system("./plain_file", exception: true) } }
  observe("Kernel#system with exception: true and a directory") { failure_of { system("./directory", exception: true) } }
  observe("Kernel#system with exception: true and an empty string") { failure_of { system("", exception: true) } }
  observe("Kernel#system with exception: true and a missing program") { failure_of { system("nonesuch_for_the_probe", exception: true) } }
  observe("Kernel#system with exception: true and a file that is not executable and arguments") { failure_of { system("./plain_file", "a", exception: true) } }
  observe("Kernel#system sets $? to 127 for a file that is not executable") do
    system("true")
    system("./plain_file")
    $?.exitstatus
  end
  observe("Kernel#system sets $? to 127 for an empty string") do
    system("true")
    system("")
    $?.exitstatus
  end
  observe("IO.popen sets $? to 127 for a file that is not executable") do
    system("true")
    failure_of { IO.popen("./plain_file") { |io| io.read } }
    $?.exitstatus
  end
  observe("Kernel#` sets $? to 127 for a missing program") do
    system("true")
    failure_of { `nonesuch_for_the_probe` }
    $?.exitstatus
  end
end

ENV["PATH"] = saved_path
File.delete(File.join(probe_dir, "plain_file"))
File.delete(File.join(probe_dir, "bin", "plain_in_path"))
Dir.rmdir(File.join(probe_dir, "bin"))
Dir.rmdir(File.join(probe_dir, "directory"))
Dir.rmdir(probe_dir)

def spawn_output(*args)
  options = args.last.is_a?(Hash) ? args.pop : {}
  reader, writer = IO.pipe
  pid = spawn(*args, options.merge(out: writer))
  writer.close
  text = reader.read
  reader.close
  Process.wait(pid)
  [text, $?.exitstatus]
end

def finished(thread)
  thread.join(10) ? thread.value : nil
end

check("Kernel#spawn with an argument list", ["a b\n", 0]) { spawn_output("echo", "a b") }
check("Kernel#spawn with a command string", ["a\nb\n", 0]) { spawn_output("echo a; echo b") }
check("Kernel#spawn with a quote in an argument", ["it's\n", 0]) { spawn_output("echo", "it's") }
check("Kernel#spawn returns the pid of the program", true) do
  reader, writer = IO.pipe
  pid = spawn("echo $$", out: writer)
  writer.close
  text = reader.read
  reader.close
  Process.wait(pid)
  text.to_i == pid
end
check("Kernel#spawn with an environment", ["x y\n", 0]) { spawn_output({ "PROBE_VAR" => "x y" }, "sh", "-c", "echo \"$PROBE_VAR\"") }
check("Kernel#spawn with an environment variable unset by nil", ["[unset]\n", 0]) do
  ENV["PROBE_UNSET"] = "1"
  result = spawn_output({ "PROBE_UNSET" => nil }, "sh", "-c", "echo \"[${PROBE_UNSET-unset}]\"")
  ENV.delete("PROBE_UNSET")
  result
end
check("Kernel#spawn with chdir:", ["/usr\n", 0]) { spawn_output("sh", "-c", "pwd -P", chdir: "/usr") }
check_raises("Kernel#spawn with chdir: to a missing directory", Errno::ENOENT, "No such file or directory - /nonesuch_for_the_probe") { spawn("true", chdir: "/nonesuch_for_the_probe") }
check("Kernel#spawn with out: to a pipe and err: to the child's out", ["a\nb\n", 0]) do
  reader, writer = IO.pipe
  pid = spawn("echo a; echo b >&2", out: writer, err: [:child, :out])
  writer.close
  text = reader.read
  reader.close
  Process.wait(pid)
  [text, $?.exitstatus]
end
check("Kernel#spawn with [:out, :err] to a pipe", ["a\nb\n", 0]) do
  reader, writer = IO.pipe
  pid = spawn("echo a; echo b >&2", [:out, :err] => writer)
  writer.close
  text = reader.read
  reader.close
  Process.wait(pid)
  [text, $?.exitstatus]
end
check("Kernel#spawn with err: to a pipe", ["b\n", 0]) do
  reader, writer = IO.pipe
  pid = spawn("echo a >/dev/null; echo b >&2", err: writer)
  writer.close
  text = reader.read
  reader.close
  Process.wait(pid)
  [text, $?.exitstatus]
end
check("Kernel#spawn with in: from a pipe", ["hello", 0]) do
  input_reader, input_writer = IO.pipe
  output_reader, output_writer = IO.pipe
  pid = spawn("cat", in: input_reader, out: output_writer)
  input_reader.close
  output_writer.close
  input_writer.write("hello")
  input_writer.close
  text = output_reader.read
  output_reader.close
  Process.wait(pid)
  [text, $?.exitstatus]
end
check("Kernel#spawn with out: to a file name", ["written\n", 0]) do
  path = File.join(Dir.pwd, "process_spawn_probe.tmp")
  pid = spawn("echo", "written", out: path)
  Process.wait(pid)
  text = File.read(path)
  File.delete(path)
  [text, $?.exitstatus]
end
check_raises("Kernel#spawn with a missing command", Errno::ENOENT, "No such file or directory - nonesuch_for_the_probe") { spawn("nonesuch_for_the_probe") }
check_raises("Kernel#spawn with a missing command and arguments", Errno::ENOENT, "No such file or directory - nonesuch_for_the_probe") { spawn("nonesuch_for_the_probe", "a") }
check_raises("Kernel#spawn with an unknown option", ArgumentError) { spawn("true", nonesuch_for_the_probe: 1) }
check("Kernel#spawn is private", false) { Object.new.respond_to?(:spawn) }

def in_group(**options)
  pid = spawn("sleep", "5", **options)
  begin
    yield pid
  ensure
    begin
      Process.kill("KILL", pid)
      Process.waitpid(pid)
    rescue SystemCallError
    end
  end
end

check("Process.spawn_option_pgroup true makes the child a group leader", true) { in_group(pgroup: true) { |pid| Process.getpgid(pid) == pid } }
check("Process.spawn_option_pgroup 0 makes the child a group leader", true) { in_group(pgroup: 0) { |pid| Process.getpgid(pid) == pid } }
check("Process.spawn_option_pgroup false keeps the parent's group", true) { in_group(pgroup: false) { |pid| Process.getpgid(pid) == Process.getpgrp } }
check("Process.spawn_option_pgroup nil keeps the parent's group", true) { in_group(pgroup: nil) { |pid| Process.getpgid(pid) == Process.getpgrp } }
check("Process.spawn_option_pgroup joins a given group", true) do
  in_group(pgroup: true) { |leader| in_group(pgroup: leader) { |pid| Process.getpgid(pid) == leader } }
end
check("Process.spawn_option_pgroup lets kill reach the group", 15) do
  pid = spawn("sleep", "5", pgroup: true)
  Process.kill("TERM", -pid)
  Process.waitpid2(pid)[1].termsig
end
check("Process.spawn_option_pgroup keeps the redirects", "hi\n") do
  reader, writer = IO.pipe
  pid = spawn("echo hi", out: writer, pgroup: true)
  writer.close
  Process.wait(pid)
  result = reader.read
  reader.close
  result
end
check_raises("Process.spawn_option_pgroup negative", ArgumentError, "negative process group ID : -1") { spawn("true", pgroup: -1) }
check_raises("Process.spawn_option_pgroup Symbol", TypeError, "no implicit conversion of Symbol into Integer") { spawn("true", pgroup: :x) }
check_raises("Process.spawn_option_pgroup missing group", Errno::EPERM, "Operation not permitted - setpgid") { spawn("sleep", "5", pgroup: 999_999) }
check_raises("Process.spawn_option_pgroup new_pgroup is not an option here", ArgumentError) { spawn("true", new_pgroup: true) }
check("Open3.popen3 with pgroup", true) do
  require "open3"
  Open3.popen3("sleep", "5", pgroup: true) do |stdin, stdout, stderr, thread|
    leader = Process.getpgid(thread.pid) == thread.pid
    Process.kill("KILL", thread.pid)
    thread.value
    leader
  end
end
check("Process.getpgrp", true) { Process.getpgrp == Process.getpgid(0) }
check_raises("Process.getpgid of a missing process", Errno::ESRCH, "No such process") { Process.getpgid(999_999) }
check("Process.setpgid of the current group", 0) { Process.setpgid(0, Process.getpgrp) }
check_raises("Process.setpgid of a missing process", Errno::ESRCH, "No such process") { Process.setpgid(999_999, 0) }
check("Process.spawn with an argument list", ["a b\n", 0]) do
  reader, writer = IO.pipe
  pid = Process.spawn("echo", "a b", out: writer)
  writer.close
  text = reader.read
  reader.close
  Process.wait(pid)
  [text, $?.exitstatus]
end

check("Process.wait returns the pid and sets $?", [true, 3, true]) do
  pid = spawn("exit 3")
  [Process.wait(pid) == pid, $?.exitstatus, $?.pid == pid]
end
check("Process.waitpid returns the pid and sets $?", [true, 4]) do
  pid = spawn("exit 4")
  [Process.waitpid(pid) == pid, $?.exitstatus]
end
check("Process.wait2 returns the pid and the status", [true, 5, 5]) do
  pid = spawn("exit 5")
  result = Process.wait2(pid)
  [result[0] == pid, result[1].exitstatus, $?.exitstatus]
end
check("Process.waitpid2 returns the pid and the status", [true, 6, 6]) do
  pid = spawn("exit 6")
  result = Process.waitpid2(pid)
  [result[0] == pid, result[1].exitstatus, $?.exitstatus]
end
check("Process.wait with no argument waits for a spawned child", [true, 7]) do
  pid = spawn("exit 7")
  [Process.wait == pid, $?.exitstatus]
end
check("Process.wait with WNOHANG returns nil while the child runs", [nil, true, 0]) do
  pid = spawn("sleep 1")
  first = Process.wait(pid, Process::WNOHANG)
  Process.wait(pid)
  [first, $?.pid == pid, $?.exitstatus]
end
check_raises("Process.wait with no child", Errno::ECHILD, "No child processes") { Process.wait }

check("Process.detach returns a thread whose value is the status", [true, 4, true, true]) do
  pid = spawn("exit 4")
  thread = Process.detach(pid)
  status = finished(thread)
  [status.is_a?(Process::Status), status.exitstatus, thread.pid == pid, status.pid == pid]
end
check("Process.detach thread is a Thread", true) do
  thread = Process.detach(spawn("true"))
  finished(thread)
  thread.is_a?(Thread)
end
check("Process.detach of a pid that is not a child has no status", nil) { finished(Process.detach(99999999)) }

probe_exec_file = File.join(Dir.pwd, "process_exec_probe.tmp")
check("Kernel#exec with an environment", "x y\n") do
  pid = fork { exec({ "PROBE_VAR" => "x y" }, "echo \"$PROBE_VAR\" > #{probe_exec_file}") }
  Process.wait(pid)
  text = File.read(probe_exec_file)
  File.delete(probe_exec_file)
  text
end
check("Kernel#exec with an environment variable unset by nil", "[unset]\n") do
  ENV["PROBE_UNSET"] = "1"
  pid = fork { exec({ "PROBE_UNSET" => nil }, "echo \"[${PROBE_UNSET-unset}]\" > #{probe_exec_file}") }
  Process.wait(pid)
  ENV.delete("PROBE_UNSET")
  text = File.read(probe_exec_file)
  File.delete(probe_exec_file)
  text
end
check("Process.exec with an environment and an argument list", "q\n") do
  pid = fork { Process.exec({ "PROBE_VAR" => "q" }, "sh", "-c", "echo \"$PROBE_VAR\" > #{probe_exec_file}") }
  Process.wait(pid)
  text = File.read(probe_exec_file)
  File.delete(probe_exec_file)
  text
end
check("Process.exec runs a program for longer than the scheduler tick", 5) do
  pid = fork { Process.exec("sh", "-c", "sleep 0.1; exit 5") }
  Process.wait(pid)
  $?.exitstatus
end
check("Process.fork child returns from sleep", 7) do
  pid = Process.fork do
    sleep 0.05
    exit!(7)
  end
  Process.wait(pid)
  $?.exitstatus
end
check("Kernel#fork child returns from sleep", 8) do
  pid = fork do
    sleep 0.05
    exit!(8)
  end
  Process.wait(pid)
  $?.exitstatus
end
check("IO.popen of \"-\" child returns from sleep", "woke\n") do
  IO.popen("-") { |io| io ? io.read : (sleep 0.05; puts "woke") }
end

check("Open3.capture2", ["hi\n", 0, true]) do
  output, status = Open3.capture2("echo", "hi")
  [output, status.exitstatus, status.success?]
end
check("Open3.capture2 with stdin_data", ["ABC", 0]) do
  output, status = Open3.capture2("tr", "a-z", "A-Z", stdin_data: "abc")
  [output, status.exitstatus]
end
check("Open3.capture2 with a command string and a failing status", ["", 3]) do
  output, status = Open3.capture2("exit 3")
  [output, status.exitstatus]
end
check("Open3.capture2e", ["a\nb\n", 0]) do
  output, status = Open3.capture2e("sh", "-c", "echo a; echo b >&2")
  [output, status.exitstatus]
end
check("Open3.capture3", ["a\n", "b\n", 2]) do
  output, error, status = Open3.capture3("sh", "-c", "echo a; echo b >&2; exit 2")
  [output, error, status.exitstatus]
end
check("Open3.capture3 with stdin_data", ["HELLO", "", 0]) do
  output, error, status = Open3.capture3("tr", "a-z", "A-Z", stdin_data: "hello")
  [output, error, status.exitstatus]
end
check("Open3.capture3 with more than a pipe buffer on stdout", [200000, "err\n", 0]) do
  output, error, status = Open3.capture3("sh", "-c", "head -c 200000 /dev/zero; echo err >&2")
  [output.size, error, status.exitstatus]
end
check("Open3.capture2_stdin_data_beyond_pipe_capacity with cat", [200000, 0]) do
  output, status = Open3.capture2("cat", stdin_data: "x" * 200000)
  [output.size, status.exitstatus]
end
check("Open3.capture3_stdout_and_stderr_beyond_pipe_capacity with sh", [200000, 200000, 0]) do
  output, error, status = Open3.capture3("sh", "-c", "head -c 200000 /dev/zero; head -c 200000 /dev/zero >&2")
  [output.size, error.size, status.exitstatus]
end
check("Open3.capture3 with an environment and chdir:", ["x y|/usr\n", "", 0]) do
  output, error, status = Open3.capture3({ "PROBE_VAR" => "x y" }, "sh", "-c", "echo \"$PROBE_VAR|$(pwd -P)\"", chdir: "/usr")
  [output, error, status.exitstatus]
end
check_raises("Open3.capture3 with a missing command", Errno::ENOENT, "No such file or directory - nonesuch_for_the_probe") { Open3.capture3("nonesuch_for_the_probe") }
check("Open3.popen3 with a block", ["zz", "", 0, true]) do
  Open3.popen3("cat") do |input, output, error, thread|
    input.write("zz")
    input.close
    text = output.read
    err = error.read
    status = finished(thread)
    [text, err, status.exitstatus, thread.pid == status.pid]
  end
end
check("Open3.pipeline_r", ["ABC\n", [0, 0]]) do
  Open3.pipeline_r("echo abc", "tr a-z A-Z") do |output, threads|
    text = output.read
    [text, threads.map { |thread| finished(thread).exitstatus }]
  end
end

check_finish
