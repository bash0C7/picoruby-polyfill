require_relative "check"

check("ObjectSpace.garbage_collect", nil) { ObjectSpace.garbage_collect }
check("ObjectSpace.garbage_collect with keywords", nil) { ObjectSpace.garbage_collect(full_mark: true, immediate_sweep: true) }
check("ObjectSpace.garbage_collect with false keywords", nil) { ObjectSpace.garbage_collect(full_mark: false, immediate_sweep: false) }
check_raises("ObjectSpace.garbage_collect with an unknown keyword", ArgumentError, "unknown keyword: :foo") { ObjectSpace.garbage_collect(foo: 1) }
check_raises("ObjectSpace.garbage_collect with two unknown keywords", ArgumentError, "unknown keywords: :foo, :bar") { ObjectSpace.garbage_collect(foo: 1, bar: 2) }
check_raises("ObjectSpace.garbage_collect with a positional argument", ArgumentError, "wrong number of arguments (given 1, expected 0)") { ObjectSpace.garbage_collect(1) }
check("ObjectSpace.garbage_collect is private as an instance method", [false, true]) do
  object = Object.new.extend(ObjectSpace)
  [object.respond_to?(:garbage_collect), object.respond_to?(:garbage_collect, true)]
end
check("ObjectSpace.garbage_collect is public on ObjectSpace", true) { ObjectSpace.respond_to?(:garbage_collect) }
check("ObjectSpace.garbage_collect keeps live objects", ["abc", [1, 2]]) do
  string = "abc".dup
  array = [1, 2]
  ObjectSpace.garbage_collect
  [string, array]
end

check("ObjectSpace._id2ref with an Object", true) { object = Object.new; ObjectSpace._id2ref(object.object_id).equal?(object) }
check("ObjectSpace._id2ref with a String", true) { string = "abc".dup; ObjectSpace._id2ref(string.object_id).equal?(string) }
check("ObjectSpace._id2ref with a literal String", true) { string = "abc"; ObjectSpace._id2ref(string.object_id).equal?(string) }
check("ObjectSpace._id2ref with an Array", true) { array = [1, 2]; ObjectSpace._id2ref(array.object_id).equal?(array) }
check("ObjectSpace._id2ref with a Hash", true) { hash = {a: 1}; ObjectSpace._id2ref(hash.object_id).equal?(hash) }
check("ObjectSpace._id2ref with a Proc", true) { proc = Proc.new { }; ObjectSpace._id2ref(proc.object_id).equal?(proc) }
check("ObjectSpace._id2ref with a Class", true) { ObjectSpace._id2ref(String.object_id).equal?(String) }
check("ObjectSpace._id2ref with a Module", true) { ObjectSpace._id2ref(Kernel.object_id).equal?(Kernel) }
check("ObjectSpace._id2ref with main", true) { ObjectSpace._id2ref(self.object_id).equal?(self) }
check("ObjectSpace._id2ref with a big Integer", true) { number = 2**100; ObjectSpace._id2ref(number.object_id).equal?(number) }
check("ObjectSpace._id2ref with nil", nil) { ObjectSpace._id2ref(nil.object_id) }
check("ObjectSpace._id2ref with true", true) { ObjectSpace._id2ref(true.object_id) }
check("ObjectSpace._id2ref with false", false) { ObjectSpace._id2ref(false.object_id) }
check("ObjectSpace._id2ref with an Integer", [1000, -1000, 123456789012]) { [1000, -1000, 123456789012].map { |number| ObjectSpace._id2ref(number.object_id) } }
check("ObjectSpace._id2ref with an object that has #to_int", true) do
  object = Object.new
  id = object.object_id
  holder = Object.new
  holder.define_singleton_method(:to_int) { id }
  ObjectSpace._id2ref(holder).equal?(object)
end
check_raises("ObjectSpace._id2ref with a String argument", TypeError, "no implicit conversion of String into Integer") { ObjectSpace._id2ref("x") }
check_raises("ObjectSpace._id2ref with a nil argument", TypeError, "no implicit conversion of nil into Integer") { ObjectSpace._id2ref(nil) }
check_raises("ObjectSpace._id2ref with a huge Integer", RangeError, "\"18446744073709551616\" is not an id value") { ObjectSpace._id2ref(2**64) }
check_raises("ObjectSpace._id2ref without an argument", ArgumentError, "wrong number of arguments (given 0, expected 1)") { ObjectSpace._id2ref }
check_raises("ObjectSpace._id2ref with two arguments", ArgumentError, "wrong number of arguments (given 2, expected 1)") { ObjectSpace._id2ref(1, 2) }
check("ObjectSpace._id2ref is private as an instance method", [false, true]) do
  object = Object.new.extend(ObjectSpace)
  [object.respond_to?(:_id2ref), object.respond_to?(:_id2ref, true)]
end
check("ObjectSpace._id2ref is public on ObjectSpace", true) { ObjectSpace.respond_to?(:_id2ref) }

check_finish
