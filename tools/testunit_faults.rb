path, marker = ARGV
text = File.read(path)
text = text.split(marker, 2).last.split(/^-- /, 2).first if marker
blocks = text.split(/^=+\n/).select { |block| block.start_with?("Error: ", "Failure: ", "Omission: ", "Pending: ") }

groups = Hash.new { |hash, key| hash[key] = [] }
blocks.each do |block|
  lines = block.lines(chomp: true)
  head = lines.first
  kind = head[/\A\w+/]
  test = head[/\A\w+: (\S+?\([^)]*\))/, 1]
  cause =
    if kind == "Error"
      head.split("): ", 2).last
    else
      lines[1..].find { |line| !line.match?(%r{\A/\S+:\d+}) } || ""
    end
  location = lines[1..].find { |line| line.match?(%r{\A/\S+:\d+}) }
  groups[[kind, cause[0, 160]]] << [test, location]
end

groups.sort_by { |(kind, _), tests| [kind, -tests.size] }.each do |(kind, cause), tests|
  puts "#{tests.size}\t#{kind}\t#{cause}"
  tests.each { |test, location| puts "\t#{test}\t#{location}" }
end
