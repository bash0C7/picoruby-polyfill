if ENV["PICO_SETUP"]
  load ENV["PICO_SETUP"]
end

if ENV["PICO_LOAD_PATH"]
  ENV["PICO_LOAD_PATH"].split(":").each { |dir| $LOAD_PATH << dir }
end

require "thread"

$check_failures = 0

def check(label, expected)
  actual = yield
  if expected.inspect == actual.inspect
    puts "ok #{label}"
  else
    puts "NG #{label}: expected #{expected.inspect} got #{actual.inspect}"
    $check_failures += 1
  end
rescue Exception => e
  puts "NG #{label}: raised #{e.class}: #{e.message}"
  $check_failures += 1
end

def check_raises(label, klass, message = nil)
  yield
  puts "NG #{label}: nothing raised"
  $check_failures += 1
rescue Exception => e
  if e.class == klass && (message.nil? || e.message == message)
    puts "ok #{label}"
  else
    puts "NG #{label}: expected #{klass} #{message.inspect} got #{e.class} #{e.message.inspect}"
    $check_failures += 1
  end
end

def observe(label)
  result = begin
    yield.inspect
  rescue Exception => e
    "raised #{e.class}: #{e.message}"
  end
  puts "ok #{label}"
  puts "  #{result}"
end

def check_finish
  exit($check_failures == 0 ? 0 : 1)
end
