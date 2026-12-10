require_relative "check"

def frame_of_method
  caller(0).first
end

def raise_in_method
  raise "x"
rescue => e
  e.backtrace.first
end

top_frame = caller(0).first
vm_error_frame = begin
  nil.no_such_method_here
rescue NoMethodError => e
  e.backtrace.first
end

check("Kernel#caller quotes the method name", true) { /:in '(?:Object#)?frame_of_method'\z/.match?(frame_of_method) }
check("Kernel#caller names the top level <main>", true) { top_frame.end_with?(":in '<main>'") }
check("Kernel#caller takes a range", 1) { caller(0..0).size }
check("Kernel#caller takes a start and a length", 1) { caller(0, 1).size }
check("Kernel#caller answers nil past the stack", nil) { caller(1000) }
check("Exception#backtrace quotes the method of a raise", true) { /:in '(?:Object#)?raise_in_method'\z/.match?(raise_in_method) }
check("Exception#backtrace names the top level <main> for an error the VM raises", true) { vm_error_frame.end_with?(":in '<main>'") }
check("Exception#set_backtrace keeps the lines it is given", ["a.rb:1", "b.rb:2:in c"]) do
  e = RuntimeError.new("x")
  e.set_backtrace(["a.rb:1", "b.rb:2:in c"])
  e.backtrace
end
check_finish
