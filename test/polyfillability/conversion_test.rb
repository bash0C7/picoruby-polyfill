require_relative "check"

class ConversionConvertible
  def to_hash
    { b: 2 }
  end
end

class ConversionBadConvertible
  def to_hash
    "x"
  end
end

check("Array#to_ary returns the array", [true, true]) do
  a = [1, 2]
  [a.respond_to?(:to_ary), a.to_ary.equal?(a)]
end
check("Array#to_ary keeps multiple assignment splatting", [1, 2]) do
  a, b = [1, 2]
  [a, b]
end
check("Float#to_int truncates", [true, 1, -1]) { [1.5.respond_to?(:to_int), 1.9.to_int, -1.9.to_int] }

check("Hash#merge! takes an object with to_hash", { a: 1, b: 2 }) { { a: 1 }.merge!(ConversionConvertible.new) }
check("Hash#merge takes an object with to_hash", [{ a: 1, b: 2 }, { a: 1 }]) do
  h = { a: 1 }
  [h.merge(ConversionConvertible.new), h]
end
check("Hash#update takes an object with to_hash", { a: 1, b: 2 }) { { a: 1 }.update(ConversionConvertible.new) }
check("Hash#replace takes an object with to_hash", { b: 2 }) { { a: 1 }.replace(ConversionConvertible.new) }
check("Hash#merge! mixes hashes and convertibles with a block", { a: 1, b: 2, c: 3 }) do
  { a: 1 }.merge!(ConversionConvertible.new, { b: 5, c: 3 }) { |_k, old, _new| old }
end
check("Hash#merge without arguments returns a copy", [{ a: 1 }, false]) do
  h = { a: 1 }
  [h.merge, h.merge.equal?(h)]
end
check("Hash#merge! without arguments returns self", true) do
  h = { a: 1 }
  h.merge!.equal?(h)
end
check("Hash#merge! leaves hash arguments untouched", [{ a: 1, b: 2 }, { b: 2 }]) do
  other = { b: 2 }
  [{ a: 1 }.merge!(other), other]
end
check("Hash#update with a block", { a: 1, b: 7 }) { { a: 1, b: 2 }.update({ b: 5 }) { |_k, old, new| old + new } }

check_raises("Hash#merge! rejects nil", TypeError, "no implicit conversion of nil into Hash") { {}.merge!(nil) }
check_raises("Hash#merge rejects nil", TypeError, "no implicit conversion of nil into Hash") { {}.merge(nil) }
check_raises("Hash#update rejects nil", TypeError, "no implicit conversion of nil into Hash") { {}.update(nil) }
check_raises("Hash#replace rejects nil", TypeError, "no implicit conversion of nil into Hash") { {}.replace(nil) }
check_raises("Hash#merge! rejects true", TypeError, "no implicit conversion of true into Hash") { {}.merge!(true) }
check_raises("Hash#merge rejects false", TypeError, "no implicit conversion of false into Hash") { {}.merge(false) }
check_raises("Hash#merge! rejects an Integer", TypeError, "no implicit conversion of Integer into Hash") { {}.merge!(1) }
check_raises("Hash#merge rejects a String", TypeError, "no implicit conversion of String into Hash") { {}.merge("s") }
check_raises("Hash#update rejects a Symbol", TypeError, "no implicit conversion of Symbol into Hash") { {}.update(:sym) }
check_raises("Hash#replace rejects an Array", TypeError, "no implicit conversion of Array into Hash") { {}.replace([1]) }
check_raises("Hash#merge! rejects an Object", TypeError, "no implicit conversion of Object into Hash") { {}.merge!(Object.new) }

bad = "can't convert ConversionBadConvertible to Hash (ConversionBadConvertible#to_hash gives String)"
check_raises("Hash#merge! rejects a to_hash that gives a non Hash", TypeError, bad) { {}.merge!(ConversionBadConvertible.new) }
check_raises("Hash#merge rejects a to_hash that gives a non Hash", TypeError, bad) { {}.merge(ConversionBadConvertible.new) }
check_raises("Hash#update rejects a to_hash that gives a non Hash", TypeError, bad) { {}.update(ConversionBadConvertible.new) }
check_raises("Hash#replace rejects a to_hash that gives a non Hash", TypeError, bad) { {}.replace(ConversionBadConvertible.new) }

class ConversionStrLike
  def initialize(str)
    @str = str
  end

  def to_str
    @str
  end
end

class ConversionBadStrLike
  def to_str
    1
  end
end

check("File.fnmatch takes a to_str pattern", true) { File.fnmatch(ConversionStrLike.new("a*"), "abc") }
check("File.fnmatch takes a to_str path", true) { File.fnmatch("a*", ConversionStrLike.new("abc")) }
check("File.fnmatch takes to_str pattern and path", false) { File.fnmatch(ConversionStrLike.new("a*"), ConversionStrLike.new("xbc")) }
check("File.fnmatch takes flags with a to_str pattern", true) { File.fnmatch(ConversionStrLike.new("A*"), "abc", File::FNM_CASEFOLD) }
check("File.fnmatch takes flags with a to_str path", false) { File.fnmatch("A*", ConversionStrLike.new("abc"), 0) }
check("File.fnmatch keeps plain strings", [true, false, true]) { [File.fnmatch("*.rb", "a.rb"), File.fnmatch("*.rb", "a.txt"), File.fnmatch("**/*.rb", "a/b/c.rb", File::FNM_PATHNAME)] }
check("File.fnmatch? takes a to_str pattern", true) { File.fnmatch?(ConversionStrLike.new("a*"), "abc") }
check("File.fnmatch? takes a to_str path", true) { File.fnmatch?("a*", ConversionStrLike.new("abc")) }
check("File.fnmatch? takes flags with a to_str pattern", true) { File.fnmatch?(ConversionStrLike.new("A*"), "abc", File::FNM_CASEFOLD) }
check("File.fnmatch? keeps plain strings", [true, false]) { [File.fnmatch?("*.rb", "a.rb"), File.fnmatch?("*.rb", "a.txt")] }

check_raises("File.fnmatch rejects an Integer pattern", TypeError, "no implicit conversion of Integer into String") { File.fnmatch(1, "a") }
check_raises("File.fnmatch rejects a nil path", TypeError, "no implicit conversion of nil into String") { File.fnmatch("a", nil) }
check_raises("File.fnmatch rejects a Symbol path", TypeError, "no implicit conversion of Symbol into String") { File.fnmatch("a", :a) }
check_raises("File.fnmatch rejects a to_str that gives a non String", TypeError, "can't convert ConversionBadStrLike to String (ConversionBadStrLike#to_str gives Integer)") { File.fnmatch(ConversionBadStrLike.new, "a") }
check_raises("File.fnmatch? rejects an Object pattern", TypeError, "no implicit conversion of Object into String") { File.fnmatch?(Object.new, "a") }
check_raises("File.fnmatch? rejects a true path", TypeError, "no implicit conversion of true into String") { File.fnmatch?("a", true) }

check_finish
