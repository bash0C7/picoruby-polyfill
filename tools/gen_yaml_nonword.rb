OUT = File.expand_path("../picoruby/lib/picoruby_polyfill/yaml_nonword.rb", __dir__)

ranges = []
start = nil
(0x80..0xFFFF).each do |cp|
  next if cp >= 0xD800 && cp <= 0xDFFF
  word = [cp].pack("U").match?(/[[:word:]]/)
  if !word && start.nil?
    start = cp
  elsif word && start
    ranges << [start, cp - 1]
    start = nil
  end
end
ranges << [start, 0xFFFF] if start

words = ranges.map { |lo, hi| format("%04x-%04x", lo, hi) }
lines = words.each_slice(8).map { |row| "    \"#{row.join(" ")}\"" }

File.write(OUT, <<~RUBY)
  module PicorubyPolyfillYamlDump
    NONWORD_BMP = [
  #{lines.join(",\n")}
    ].join(" ").freeze
  end
RUBY
puts "#{ranges.size} ranges"
