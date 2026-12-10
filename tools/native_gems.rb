require "bundler"

ARGV.each do |dir|
  lockfile = File.join(dir, "Gemfile.lock")
  parser = Bundler::LockfileParser.new(File.read(lockfile))
  native = []
  unknown = []
  parser.specs.each do |spec|
    next if parser.sources.grep(Bundler::Source::Path).include?(spec.source)
    if spec.platform.to_s != "ruby"
      native << spec.name
      next
    end
    installed = Gem::Specification.find_all_by_name(spec.name, spec.version.to_s).first
    if installed.nil?
      unknown << spec.name
    elsif !installed.extensions.empty?
      native << spec.name
    end
  end
  path_gems = parser.sources.grep(Bundler::Source::Path).map { |s| File.basename(s.path.to_s) } - ["."]
  puts [File.basename(dir), "gems=#{parser.specs.size}", "native=#{native.uniq.join(',')}", "not_installed=#{unknown.uniq.join(',')}", "path=#{path_gems.join(',')}"].join("\t")
end
