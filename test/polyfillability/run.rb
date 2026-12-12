require "open3"
require "rbconfig"

DIR = File.expand_path(__dir__)
ROOT = File.expand_path("../..", DIR)
PICORUBY = ENV.fetch("PICORUBY", "picoruby")
TIMEOUT = (ENV["RUN_TIMEOUT"] || "120").to_i
NOFILE = [256, Process.getrlimit(:NOFILE)[1]]
NAMES = %w[require_relative ruby2_keywords const_source_location conversion yaml encoding concurrent_engine nokogiri process_system thread cooperative_io monitor stringio strscan pathname digest openssl etc date bigdecimal bigdecimal_math zlib syslog time time_kernel exceptions io_file_constants private_initialize io_wait io_nonblock ruby_constants raise objspace object_space env enumerable errno file_stat argf io file_ops enumerator messages errno_context backtrace exit string_compare ractor sqlite3 json json_common json_add time_core unicode_normalize regexp libll liboga liboga_parse liboga_query liboga_ast prism ripper]

POSIX_NATIVE = ["PosixNative", "needs a PicoRuby built with picoruby-bundler's examples/build_config/host-bundler.rb, which defines PosixNative"]

REQUIRED_CONSTANTS = {
  "prism" => ["PrismNative", "needs a PicoRuby built with picoruby-bundler's examples/build_config/host-bundler.rb, which defines PrismNative"],
  "ripper" => ["PrismNative", "needs a PicoRuby built with picoruby-bundler's examples/build_config/host-bundler.rb, which defines PrismNative"],
  "regexp" => ["Regexp::STEP_LIMIT", "needs a PicoRuby built with picoruby-bundler's examples/build_config/host-bundler.rb, whose Regexp is mruby-regexp, which defines Regexp::STEP_LIMIT"],
  "io_file_constants" => POSIX_NATIVE,
  "file_stat" => POSIX_NATIVE,
  "io" => POSIX_NATIVE,
  "io_wait" => POSIX_NATIVE,
  "io_nonblock" => POSIX_NATIVE,
  "pathname" => POSIX_NATIVE,
  "process_system" => POSIX_NATIVE,
  "cooperative_io" => POSIX_NATIVE
}

SETUP_DIR = File.join(ROOT, "test/generated/polyfillability")

require "bundler"
ENV["BUNDLE_GEMFILE"] = File.join(ROOT, "Gemfile")
definition = Bundler.definition
specs = definition.specs
ENV.delete("BUNDLE_GEMFILE")
$LOAD_PATH.unshift(*specs["bundler-picoruby"].first.full_require_paths)
require "bundler/picoruby"
Bundler::Picoruby.write(SETUP_DIR, definition.dependencies, specs)

JSON_VERSION = ENV["JSON_VERSION"]
JSON_MINOR = JSON_VERSION&.split(".")&.first(2)&.join(".")
if JSON_VERSION
  json_lib = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems", "json-#{JSON_VERSION}", "lib")
  if File.directory?(json_lib)
    setup = File.join(SETUP_DIR, "setup.rb")
    File.write(setup, File.read(setup).sub(/^\$LOAD_PATH << /) { "$LOAD_PATH << #{json_lib.inspect}\n$LOAD_PATH << " })
  end
end

def versioned_path(name, kind)
  versioned = File.join(DIR, "#{name}_#{JSON_MINOR}_#{kind}.txt")
  JSON_MINOR && File.exist?(versioned) ? versioned : File.join(DIR, "#{name}_#{kind}.txt")
end

def run_interpreter(env, *argv)
  out = err = nil
  status = nil
  Open3.popen3(env, *argv, pgroup: true, rlimit_nofile: NOFILE) do |stdin, stdout, stderr, wait|
    stdin.close
    reader_out = Thread.new { stdout.read }
    reader_err = Thread.new { stderr.read }
    if wait.join(TIMEOUT)
      status = wait.value
    else
      Process.kill("KILL", -wait.pid)
      wait.join
      status = :timeout
    end
    out = reader_out.value
    err = reader_err.value
  end
  [out, err, status]
end

def picoruby_defines?(constant)
  _, _, status = run_interpreter({}, PICORUBY, "-e", "exit(defined?(#{constant}) ? 0 : 1)")
  status.respond_to?(:success?) && status.success?
end

def read_tokens(path)
  return [] unless File.exist?(path)
  File.readlines(path, chomp: true).reject(&:empty?)
end

def read_unsupported(path)
  read_tokens(path).to_h do |line|
    token, reason = line.split(": ", 2)
    [token, reason]
  end
end

def line_diff(a, b)
  la = a.lines(chomp: true)
  lb = b.lines(chomp: true)
  out = []
  [la.size, lb.size].max.times do |i|
    next if la[i] == lb[i]
    out << "line #{i + 1}: cruby=#{la[i].inspect} picoruby=#{lb[i].inspect}"
  end
  out
end

names = ARGV.empty? ? NAMES : ARGV
failed = false
summary = []

names.each do |name|
  if name == "json_add" && JSON_VERSION && JSON_VERSION.to_i >= 3
    puts "== #{name}: not run, json #{JSON_VERSION} has no json/add"
    summary << "N/A #{name}"
    next
  end
  test = File.join(DIR, "#{name}_test.rb")
  puts "=" * 72
  puts "== #{name}"
  puts "=" * 72

  constant, reason = REQUIRED_CONSTANTS[name]
  if constant && !picoruby_defines?(constant)
    puts "-- RESULT #{name}: SKIP"
    summary << "SKIP #{name}: #{reason}"
    next
  end

  c_out, c_err, c_status = run_interpreter({}, RbConfig.ruby, test)
  p_out, p_err, p_status = run_interpreter({"PICO_LOAD_PATH" => $LOAD_PATH.join(":"), "PICO_SETUP" => File.join(SETUP_DIR, "setup.rb"), "PICORUBY_HEAP_SIZE" => ENV.fetch("PICORUBY_HEAP_SIZE", Bundler::Picoruby::DEFAULT_HEAP_SIZE)}, PICORUBY, test)

  puts "-- CRuby stdout"
  puts c_out
  puts "-- CRuby stderr"
  puts c_err
  puts "-- CRuby exit: #{c_status.respond_to?(:exitstatus) ? c_status.exitstatus : c_status}"
  puts "-- PicoRuby stdout"
  puts p_out
  puts "-- PicoRuby stderr"
  puts p_err
  puts "-- PicoRuby exit: #{p_status.respond_to?(:exitstatus) ? p_status.exitstatus : p_status}"

  problems = []
  problems << "CRuby did not exit 0" unless c_status.respond_to?(:success?) && c_status.success?
  problems << "PicoRuby did not exit 0" unless p_status.respond_to?(:success?) && p_status.success?
  problems << "CRuby printed NG lines" if c_out.lines.any? { |l| l.start_with?("NG ") }
  problems << "PicoRuby printed NG lines" if p_out.lines.any? { |l| l.start_with?("NG ") }
  diffs = line_diff(c_out, p_out)
  unless diffs.empty?
    problems << "stdout differs"
    puts "-- diff"
    puts diffs
  end

  methods = read_tokens(versioned_path(name, "methods"))
  unsupported = read_unsupported(versioned_path(name, "unsupported"))
  covered = c_out.lines.grep(/\Aok /).map { |l| l.split(" ")[1] }.uniq
  stray = unsupported.keys - methods
  problems << "unsupported entries not in the method list: #{stray.join(' ')}" unless stray.empty?
  unsupported.each do |token, reason|
    problems << "unsupported entry without reason: #{token}" if reason.nil? || reason.empty?
  end
  missing = methods - unsupported.keys - covered
  problems << "methods without a check: #{missing.join(' ')}" unless missing.empty?
  puts "-- coverage"
  methods.group_by { |t| t[/\A[^#.]+(?:::[^#.]+)*/] }.each do |klass, tokens|
    u = tokens.count { |t| unsupported.key?(t) }
    line = "#{klass}: listed=#{tokens.size} implemented=#{tokens.size - u} unsupported=#{u}"
    puts line
  end
  unsupported.each { |t, r| puts "unsupported #{t}: #{r}" }

  if problems.empty?
    puts "-- RESULT #{name}: PASS"
    summary << "PASS #{name}"
  else
    failed = true
    puts "-- RESULT #{name}: FAIL"
    problems.each { |pr| puts "   #{pr}" }
    summary << "FAIL #{name}"
  end
end

puts "=" * 72
puts summary
exit(failed ? 1 : 0)
