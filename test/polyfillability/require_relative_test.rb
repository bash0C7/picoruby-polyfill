require_relative "check"

check("Kernel#require_relative of a file that joins a thread", [true, 42]) do
  [require_relative("require_relative_fixtures/via_join"), $require_relative_result]
end
check("Kernel#require_relative of a file loaded by an earlier one", [false, false]) do
  [require_relative("require_relative_fixtures/join"), require_relative("require_relative_fixtures/join.rb")]
end
check("Kernel#require_relative of a file that passes to a thread", [true, [:thread]]) do
  [require_relative("require_relative_fixtures/via_pass"), $require_relative_result]
end
check("Kernel#require_relative of a file that pops a queue", [true, 42]) do
  [require_relative("require_relative_fixtures/via_pop"), $require_relative_result]
end
check("Kernel#require_relative two levels down through ..", [true, 43]) do
  [require_relative("require_relative_fixtures/deep/down/two_levels"), $require_relative_result]
end
check("Kernel#require_relative from a block in a method", [true, 44]) do
  [require_relative("require_relative_fixtures/via_method"), $require_relative_result]
end
check("Kernel#require_relative with an absolute path", false) { require_relative(File.join(File.realpath(__dir__), "require_relative_fixtures", "join")) }
check_raises("Kernel#require_relative of a missing file", LoadError, "cannot load such file -- #{File.join(File.realpath(__dir__), "nonesuch")}") { require_relative "nonesuch" }
check("Kernel#require_relative is private", false) { Object.new.respond_to?(:require_relative) }

check_finish
