require_relative "check"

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

check_finish
