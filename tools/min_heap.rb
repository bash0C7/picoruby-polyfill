require "rbconfig"

run = File.expand_path("../test/polyfillability/run.rb", __dir__)
name = ARGV.fetch(0)
low = Integer(ARGV.fetch(1, "4000"))
high = Integer(ARGV.fetch(2, "8000"))
step = Integer(ARGV.fetch(3, "25"))

passes = lambda do |kb|
  ok = system({"PICORUBY_HEAP_SIZE" => kb.to_s}, RbConfig.ruby, run, name, out: File::NULL, err: File::NULL)
  puts "#{kb} KB: #{ok ? 'pass' : 'fail'}"
  ok
end

abort "fails at #{high} KB" unless passes.call(high)
while high - low > step
  mid = (low + high) / 2
  passes.call(mid) ? high = mid : low = mid
end
puts "minimum: #{high} KB"
