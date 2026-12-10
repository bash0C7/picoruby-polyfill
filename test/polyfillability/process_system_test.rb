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

check_finish
