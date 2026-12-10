require "json"
require "open3"

config = JSON.parse(File.read(ARGV.fetch(0)))
databases = config["databases"] || config
databases.each do |name, entry|
  path = entry.is_a?(Hash) ? entry["path"] : entry
  unless File.file?(path)
    puts "#{name}\tmissing\t#{path}"
    next
  end
  out, status = Open3.capture2e("sqlite3", "-readonly", path, "SELECT name, sql FROM sqlite_master WHERE sql LIKE 'CREATE VIRTUAL TABLE%'")
  unless status.success?
    puts "#{name}\terror\t#{out.lines.first&.strip}"
    next
  end
  modules = out.lines.map { |line| line[/USING\s+(\w+)/i, 1]&.downcase }.compact.tally
  puts "#{name}\t#{modules.empty? ? 'none' : modules.map { |mod, count| "#{mod}:#{count}" }.join(' ')}"
end
