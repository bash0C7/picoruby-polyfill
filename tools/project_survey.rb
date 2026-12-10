require "open3"

ROOT = File.expand_path("..", __dir__)
BUNDLER = File.expand_path(ENV.fetch("PICORUBY_BUNDLER", File.join(ROOT, "../picoruby-bundler")))
WORK = File.join(ROOT, "tmp/projects")
PROBE = File.join(WORK, "bundler_require_probe.rb")
COMMAND = ENV["SURVEY_COMMAND"]&.split
TIMEOUT = (ENV["RUN_TIMEOUT"] || "600").to_i
NOFILE = [256, Process.getrlimit(:NOFILE)[1]]
CLEAN_ENV = ENV.keys.grep(/\A(BUNDLE_|BUNDLER_|RUBYOPT|RUBYLIB|GEM_|RBENV_VERSION|RBENV_DIR)/).to_h { |k| [k, nil] }
  .merge("PATH" => ENV["PATH"].split(":").reject { |p| p.include?("/.rbenv/versions/") }.join(":"))

def run(argv, chdir:, env: {})
  out = +""
  status = nil
  Open3.popen2e(CLEAN_ENV.merge(env), *argv, chdir: chdir, pgroup: true, rlimit_nofile: NOFILE) do |stdin, stdout_err, wait|
    stdin.close
    reader = Thread.new { stdout_err.read }
    if wait.join(TIMEOUT)
      status = wait.value.exitstatus
    else
      Process.kill("KILL", -wait.pid)
      wait.join
      status = :timeout
    end
    out = reader.value
  end
  [out, status]
end

def checkout(repo)
  repo = "bash0C7/#{repo}" unless repo.include?("/")
  dir = File.join(WORK, File.basename(repo))
  if File.directory?(dir)
    run(["git", "fetch", "origin"], chdir: dir)
    run(["git", "reset", "--hard", "origin/HEAD"], chdir: dir)
    run(["git", "clean", "-fdx"], chdir: dir)
  else
    run(["gh", "repo", "clone", repo, dir], chdir: WORK)
  end
  dir
end

def checkout_siblings(dir)
  lockfile = File.join(dir, "Gemfile.lock")
  return unless File.file?(lockfile)
  File.read(lockfile).scan(/^PATH\n  remote: (\.\.\/[^\/\n]+)$/).flatten.uniq.each do |remote|
    checkout(File.basename(remote))
  end
end

def add_picoruby_lines(dir)
  gemfile = File.join(dir, "Gemfile")
  lines = File.readlines(gemfile)
  at = lines.index { |l| l.start_with?("source ") } || -1
  lines.insert(at + 1, "plugin \"bundler-picoruby\", path: #{BUNDLER.inspect}\n", "gem \"picoruby-polyfill\", path: #{ROOT.inspect}\n")
  File.write(gemfile, lines.join)
end

def head(dir)
  run(["git", "log", "-1", "--format=%h %cs"], chdir: dir).first.chomp
end

Dir.mkdir(WORK) unless File.directory?(WORK)
File.write(PROBE, "require \"bundler/setup\"\nBundler.require\nputs \"Bundler.require done\"\n$stdout.flush\nexit!(0)\n")

summary = []
ARGV.each do |repo|
  name = File.basename(repo)
  dir = checkout(repo)
  checkout_siblings(dir)
  add_picoruby_lines(dir)
  log = File.join(WORK, "#{name}#{COMMAND ? '-' + COMMAND.join('-').tr('/', '_') : ''}.log")
  first_out, first_status = run(["bundle", "install"], chdir: dir)
  second_out, second_status = run(["bundle", "install"], chdir: dir)
  install_out = "#{first_out}\n-- second bundle install (#{second_status})\n#{second_out}"
  install_status = first_status == 0 ? second_status : first_status
  command = COMMAND || [PROBE]
  cruby_out, cruby_status = run(["bundle", "exec", *(COMMAND ? command : ["ruby", *command])], chdir: dir)
  pico_out, pico_status = run(["bundle", "picoruby", "exec", *command], chdir: dir)
  File.write(log, ["== #{name} #{head(dir)}", "-- bundle install (#{install_status})", install_out, "-- CRuby (#{cruby_status})", cruby_out, "-- PicoRuby (#{pico_status})", pico_out].join("\n"))
  result =
    if install_status != 0 then "INSTALL-FAIL"
    elsif cruby_status != 0 then "CRUBY-FAIL"
    elsif pico_status != 0 then "PICORUBY-FAIL"
    else "PASS"
    end
  failed_out = { "INSTALL-FAIL" => install_out, "CRUBY-FAIL" => cruby_out }.fetch(result, pico_out)
  cause = failed_out.lines.grep(/error while trying to load|Gem Load Error is/)
  cause = failed_out.lines.reject { |l| l.strip.empty? }.last(3) if cause.empty?
  last = result == "PASS" ? "" : cause.join.strip
  summary << "#{result} #{name} #{head(dir)}#{last.empty? ? '' : "\n  " + last.gsub("\n", "\n  ")}"
  puts summary.last
end

puts "=" * 72
puts summary
