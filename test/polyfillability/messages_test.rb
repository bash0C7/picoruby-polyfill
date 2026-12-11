require_relative "check"

class MessageSubject
  def public_method
  end

  def calls_missing
    missing_inside(1)
  end
end

class MessageSubject
  def go_super
    super
  end

  def go_super_with_arguments(a, b)
    super(a, b)
  end

  def go_missing
    missing_inside()
  end

  private def private_super
    super
  end

  protected def protected_super
    super
  end

  def call_private_super
    private_super
  end

  def call_protected_super
    protected_super
  end

  def self.class_super
    super
  end
end

module MessageSuperModule
  def module_super
    super
  end
end

class MessageSuperIncluder
  include MessageSuperModule
end

module MessageModule
end

class MessageBasicObjectSubclass < BasicObject
end

class MessageParent
end

def message_of
  yield
  "no error"
rescue Exception => e
  "#{e.class}: #{e.message.gsub(/0x\h+/, "0x")}"
end

def missing_case(label, &block)
  observe(label) { message_of(&block) }
end

missing_case("BasicObject#method_missing on nil") { nil.missing }
missing_case("BasicObject#method_missing on true") { true.missing }
missing_case("BasicObject#method_missing on false") { false.missing }
missing_case("BasicObject#method_missing on an Integer") { 1.missing }
missing_case("BasicObject#method_missing on a Float") { 1.5.missing }
missing_case("BasicObject#method_missing on a String") { "x".missing }
missing_case("BasicObject#method_missing on a Symbol") { :a.missing }
missing_case("BasicObject#method_missing on an Array") { [1].missing }
missing_case("BasicObject#method_missing on a Hash") { {}.missing }
missing_case("BasicObject#method_missing on a Range") { (1..2).missing }
missing_case("BasicObject#method_missing on a Proc") { proc {}.missing }
missing_case("BasicObject#method_missing on an Object") { Object.new.missing }
missing_case("BasicObject#method_missing on an instance") { MessageSubject.new.missing }
missing_case("BasicObject#method_missing on a class") { MessageSubject.missing }
missing_case("BasicObject#method_missing on a module") { MessageModule.missing }
missing_case("BasicObject#method_missing on Kernel") { Kernel.missing }
missing_case("BasicObject#method_missing on main with arguments") { missing(1) }
missing_case("BasicObject#method_missing on main with self") { self.missing }
missing_case("BasicObject#method_missing through send") { send(:missing) }
missing_case("BasicObject#method_missing through an instance method") { MessageSubject.new.calls_missing }
missing_case("BasicObject#method_missing on an object with a singleton method") { object = Object.new; def object.known; end; object.missing }
missing_case("BasicObject#method_missing on an anonymous instance") { Class.new.new.missing }
missing_case("BasicObject#method_missing on an anonymous class") { Class.new.missing }
missing_case("BasicObject#method_missing on a BasicObject") { BasicObject.new.missing }
missing_case("BasicObject#method_missing on an instance of a BasicObject subclass") { MessageBasicObjectSubclass.new.missing }
missing_case("BasicObject#method_missing on an instance of a BasicObject subclass with a singleton method") { object = MessageBasicObjectSubclass.new; def object.known; end; object.missing }
missing_case("BasicObject#method_missing on a Struct instance") { Struct.new(:a).new(1).missing }
missing_case("BasicObject#method_missing on an exception") { RuntimeError.new.missing }
missing_case("BasicObject#method_missing on a class with to_s") { Class.new { def to_s; "custom"; end }.new.missing }
missing_case("BasicObject#method_missing on a class with inspect") { Class.new { def inspect; "custom"; end }.new.missing }
missing_case("BasicObject#method_missing on a module's instance") { MessageModule.new }
missing_case("BasicObject#method_missing through Symbol#to_proc") { [1].map(&:missing) }
missing_case("BasicObject#method_missing for to_str on nil") { nil.to_str }
missing_case("BasicObject#method_missing through super") do
  klass = Class.new { def method_missing(name, *args); super; end }
  klass.new.missing
end
missing_case("BasicObject#method_missing with respond_to_missing?") do
  klass = Class.new { def respond_to_missing?(name, include_private = false); true; end }
  klass.new.missing
end
missing_case("BasicObject#method_missing in a subclass") { Class.new(MessageParent).new.missing }
observe("BasicObject#method_missing name") { begin; nil.missing(1, 2); rescue NoMethodError => e; [e.name, e.args, e.receiver]; end }
observe("BasicObject#method_missing receiver") { begin; "x".missing; rescue NoMethodError => e; e.receiver; end }
observe("BasicObject#method_missing is a NoMethodError") { begin; Object.new.missing; rescue NameError => e; [e.class, e.is_a?(NoMethodError)]; end }
observe("BasicObject#method_missing keeps the call site") do
  begin
    nil.missing
  rescue NoMethodError => e
    e.backtrace.first[/[^\/]+:\d+/]
  end
end
observe("BasicObject#method_missing is private") { [BasicObject.private_instance_methods(false).include?(:method_missing), BasicObject.instance_methods(false).include?(:method_missing)] }
observe("BasicObject#method_missing defined by the user") do
  klass = Class.new { def method_missing(name, *args); name == :known ? :handled : super; end }
  [klass.new.known, message_of { klass.new.other }]
end
observe("BasicObject#method_missing with a block") do
  klass = Class.new { def method_missing(name, *args, &block); block ? block.call : super; end }
  klass.new.anything { :called }
end

missing_case("BasicObject#method_missing from a super call in an instance method") { MessageSubject.new.go_super }
missing_case("BasicObject#method_missing from a super call with arguments") { MessageSubject.new.go_super_with_arguments(1, 2) }
missing_case("BasicObject#method_missing from a super call in a private method") { MessageSubject.new.call_private_super }
missing_case("BasicObject#method_missing from a super call in a protected method") { MessageSubject.new.call_protected_super }
missing_case("BasicObject#method_missing from a super call in a singleton method") { object = MessageSubject.new; def object.single; super; end; object.single }
missing_case("BasicObject#method_missing from a super call in a singleton method that overrides an instance method") { object = MessageSubject.new; def object.go_super; super; end; object.go_super }
missing_case("BasicObject#method_missing from a super call in a singleton method of an Object") { object = Object.new; def object.single; super; end; object.single }
missing_case("BasicObject#method_missing from a super call in a class method") { MessageSubject.class_super }
missing_case("BasicObject#method_missing from a super call in a module method included in a class") { MessageSuperIncluder.new.module_super }
missing_case("BasicObject#method_missing from a super call in an anonymous class") { Class.new { def anon; super; end }.new.anon }
observe("BasicObject#method_missing from a super call through a user method_missing") do
  klass = Class.new { def known; super; end; def method_missing(name, *args); super; end }
  object = klass.new
  [message_of { object.other }, message_of { object.known }]
end
missing_case("BasicObject#method_missing from a super call is not used for a missing method called inside a method") { MessageSubject.new.go_missing }
observe("BasicObject#method_missing from a super call keeps the name, arguments and receiver") do
  subject = MessageSubject.new
  begin
    subject.go_super_with_arguments(1, 2)
  rescue NoMethodError => e
    [e.name, e.args, e.receiver.equal?(subject)]
  end
end
observe("BasicObject#method_missing from a super call keeps the call site") do
  begin
    MessageSubject.new.go_super
  rescue NoMethodError => e
    e.backtrace.first[/[^\/]+:\d+/]
  end
end

observe("Hash#fetch") { {a: 1}.fetch(:a) }
observe("Hash#fetch with a missing key") { message_of { {a: 1}.fetch(:b) } }
observe("Hash#fetch with a missing String key") { message_of { {"a" => 1}.fetch("b") } }
observe("Hash#fetch with a missing key and the key and receiver") { begin; {a: 1}.fetch(:b); rescue KeyError => e; [e.key, e.receiver]; end }
observe("Hash#fetch with a default") { {a: 1}.fetch(:b, 2) }
observe("Hash#fetch with a nil default") { {a: 1}.fetch(:b, nil) }
observe("Hash#fetch with a block") { {a: 1}.fetch(:b) { |key| [key, 3] } }
observe("Hash#fetch with a nil value") { {a: nil}.fetch(:a) }
observe("Hash#fetch with a false value and a default") { {a: false}.fetch(:a, 1) }
observe("Hash#fetch with a default proc") { message_of { Hash.new { 5 }.fetch(:z) } }
observe("Hash#fetch with a default value") { message_of { Hash.new(5).fetch(:z) } }
observe("Hash#fetch with too many arguments") { message_of { {}.fetch(1, 2, 3) } }
observe("Hash#fetch without arguments") { message_of { {}.fetch } }
observe("Hash#fetch with a block and a default") { {}.fetch(:a, 1) { 2 } }
observe("Hash#fetch with a key that is an Array") { message_of { {}.fetch([1, "a"]) } }
observe("Hash#fetch with a compare_by_identity Hash") { hash = {}.compare_by_identity; key = "a".dup; hash[key] = 1; [hash.fetch(key), message_of { hash.fetch("a".dup) }] }
observe("Hash#fetch keeps the call site") do
  begin
    {}.fetch(:a)
  rescue KeyError => e
    e.backtrace.first[/[^\/]+:\d+/]
  end
end
observe("Hash#fetch on a subclass") { Class.new(Hash).new.merge(a: 1).fetch(:a) }
observe("Hash#fetch_values") { {a: 1, b: 2}.fetch_values(:a, :b) }
observe("Hash#fetch_values with a missing key") { message_of { {a: 1}.fetch_values(:a, :b) } }
observe("Hash#fetch_values with a block") { {a: 1}.fetch_values(:a, :b) { |key| key.to_s } }
observe("Hash#fetch_values without keys") { {a: 1}.fetch_values }

observe("Kernel#sleep with a negative Integer") { message_of { sleep(-1) } }
observe("Kernel#sleep with a negative Float") { message_of { sleep(-0.5) } }
observe("Kernel#sleep with a negative Rational") { message_of { sleep(Rational(-1, 2)) } }
observe("Kernel#sleep with negative infinity") { message_of { sleep(-Float::INFINITY) } }
observe("Kernel#sleep through Kernel") { message_of { Kernel.sleep(-1) } }
observe("Kernel#sleep through send") { message_of { Object.new.send(:sleep, -1) } }
observe("Kernel#sleep with too many arguments") { message_of { sleep(1, 2) } }
observe("Kernel#sleep with zero") { sleep(0) }
observe("Kernel#sleep with negative zero") { sleep(-0.0) }
observe("Kernel#sleep with a short Float") { [0, 1].include?(sleep(0.01)) }
observe("Kernel#sleep with a short Rational") { [0, 1].include?(sleep(Rational(1, 100))) }
observe("Kernel#sleep arity") { [method(:sleep).arity, method(:sleep).owner] }
observe("Kernel#sleep keeps the call site") do
  begin
    sleep(-1)
  rescue ArgumentError => e
    e.backtrace.first[/[^\/]+:\d+/]
  end
end

check_finish
