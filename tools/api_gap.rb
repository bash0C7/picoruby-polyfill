require "prism"

cruby_file, picoruby_file, *sources = ARGV

def api(path)
  File.readlines(path, chomp: true).reject(&:empty?).group_by { |line| line[/[#.]([^#.]+)\z/, 1] }
end

cruby = api(cruby_file)
picoruby = api(picoruby_file)

calls = Hash.new { |h, k| h[k] = [] }
sources.each do |path|
  stack = [Prism.parse_file(path).value]
  until stack.empty?
    node = stack.pop
    calls[node.name.to_s] << "#{path}:#{node.location.start_line}" if node.is_a?(Prism::CallNode)
    stack.concat(node.compact_child_nodes)
  end
end

calls.keys.sort.each do |name|
  next unless cruby.key?(name)
  status = picoruby.key?(name) ? "both" : "cruby-only"
  puts "#{status}\t#{name}\t#{cruby[name].join(' ')}\t#{calls[name].size} calls, first #{calls[name].first}"
end
