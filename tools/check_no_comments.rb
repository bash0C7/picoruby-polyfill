require "prism"

found = 0
ARGV.each do |path|
  Prism.parse_file(path).comments.each do |comment|
    puts "#{path}:#{comment.location.start_line}: #{comment.slice}"
    found += 1
  end
end
puts "#{ARGV.size} files, #{found} comments"
exit(found.zero? ? 0 : 1)
