require_relative "check"
require "digest"
require "digest/md5"
require "digest/sha1"
require "digest/sha2"

MD5_ABC = "900150983cd24fb0d6963f7d28e17f72"
SHA1_ABC = "a9993e364706816aba3e25717850c26c9cd0d89d"
SHA256_ABC = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
SHA384_ABC = "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7"
SHA512_ABC = "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f"

check("Digest.hexencode", "00ff10") { Digest.hexencode("\x00\xff\x10".b) }
check_raises("Digest.hexencode of a non string", TypeError) { Digest.hexencode(1) }

check("Digest::Class.hexdigest MD5", MD5_ABC) { Digest::MD5.hexdigest("abc") }
check("Digest::Class.hexdigest SHA1", SHA1_ABC) { Digest::SHA1.hexdigest("abc") }
check("Digest::Class.hexdigest SHA256", SHA256_ABC) { Digest::SHA256.hexdigest("abc") }
check("Digest::Class.hexdigest SHA384", SHA384_ABC) { Digest::SHA384.hexdigest("abc") }
check("Digest::Class.hexdigest SHA512", SHA512_ABC) { Digest::SHA512.hexdigest("abc") }
check("Digest::Class.digest", [SHA256_ABC].pack("H*")) { Digest::SHA256.digest("abc") }
check("Digest::Class.base64digest", [[SHA256_ABC].pack("H*")].pack("m0")) { Digest::SHA256.base64digest("abc") }
check("Digest::Class.file", SHA256_ABC) do
  path = File.join(Dir.pwd, "digest_test_file.tmp")
  File.write(path, "abc")
  begin
    Digest::SHA256.file(path).hexdigest
  ensure
    File.delete(path)
  end
end

d = Digest::SHA256.new
check("Digest::Base#update returns self", true) { d.update("a").equal?(d) }
check("Digest::Base#<< returns self", true) { d.<<("b").equal?(d) }
check("Digest::Instance#update across calls", SHA256_ABC) { d << "c"; d.hexdigest }
check("Digest::Instance#hexdigest keeps the state", [SHA256_ABC, SHA256_ABC]) { [d.hexdigest, d.hexdigest] }
check("Digest::Instance#digest keeps the state", [SHA256_ABC, SHA256_ABC]) { [Digest.hexencode(d.digest), d.hexdigest] }
check("Digest::Instance#to_s", SHA256_ABC) { d.to_s }
check("Digest::Instance#inspect", "#<Digest::SHA256: #{SHA256_ABC}>") { d.inspect }
check("Digest::Instance#digest with a string resets", [Digest::SHA256.hexdigest("x"), SHA256_ABC]) { [Digest.hexencode(d.digest("x")), d.hexdigest("abc")] }
check("Digest::Instance#hexdigest with a string", Digest::SHA256.hexdigest("x")) { d.hexdigest("x") }
check("Digest::Instance#base64digest", [[SHA256_ABC].pack("H*")].pack("m0")) { d.base64digest("abc") }
check("Digest::Instance#digest!", [SHA256_ABC, Digest::SHA256.hexdigest("")]) do
  e = Digest::SHA256.new << "abc"
  [Digest.hexencode(e.digest!), e.hexdigest]
end
check("Digest::Instance#hexdigest!", [SHA256_ABC, Digest::SHA256.hexdigest("")]) do
  e = Digest::SHA256.new << "abc"
  [e.hexdigest!, e.hexdigest]
end
check("Digest::Instance#base64digest!", [[[SHA256_ABC].pack("H*")].pack("m0"), Digest::SHA256.hexdigest("")]) do
  e = Digest::SHA256.new << "abc"
  [e.base64digest!, e.hexdigest]
end
check("Digest::Base#reset returns self and clears", [true, Digest::SHA256.hexdigest("")]) do
  e = Digest::SHA256.new << "abc"
  [e.reset.equal?(e), e.hexdigest]
end
check("Digest::Instance#new returns a fresh digest", [true, false, Digest::SHA256.hexdigest("")]) do
  e = Digest::SHA256.new << "abc"
  f = e.new
  [f.class == e.class, f.equal?(e), f.hexdigest]
end
d.reset << "abc"
check("Digest::Instance#== with a digest", [true, false]) { [d == Digest::SHA256.new.update("abc"), d == Digest::SHA256.new] }
check("Digest::Instance#== with a hex string", [true, false]) { [d == SHA256_ABC, d == "x"] }
check("Digest::Instance#== with an unrelated object", false) { d == 1 }
check("Digest::Base#digest_length", [16, 20, 32, 48, 64]) { [Digest::MD5, Digest::SHA1, Digest::SHA256, Digest::SHA384, Digest::SHA512].map { |k| k.new.digest_length } }
check("Digest::Instance#length", 32) { d.length }
check("Digest::Instance#size", 32) { d.size }
check("Digest::Base#block_length", [64, 64, 64, 128, 128]) { [Digest::MD5, Digest::SHA1, Digest::SHA256, Digest::SHA384, Digest::SHA512].map { |k| k.new.block_length } }
check("Digest::Instance#file", SHA256_ABC) do
  path = File.join(Dir.pwd, "digest_test_file.tmp")
  File.write(path, "abc")
  begin
    Digest::SHA256.new.file(path).hexdigest
  ensure
    File.delete(path)
  end
end
check("Digest::Base#initialize_copy", [SHA256_ABC, Digest::SHA256.hexdigest("abcd")]) do
  e = Digest::SHA256.new << "abc"
  f = e.clone
  f << "d"
  [e.hexdigest, f.hexdigest]
end
check_raises("Digest::Base is abstract", NotImplementedError, "Digest::Base is an abstract class") { Digest::Base.new }
check("Digest::Instance#update on a class that does not implement it", "Probe does not implement update()") do
  probe = Class.new { include Digest::Instance }
  Object.const_set(:Probe, probe)
  begin
    probe.new.update("x")
  rescue RuntimeError => e
    e.message
  end
end

class Echo
  include Digest::Instance

  def initialize
    @s = +""
  end

  def update(s)
    @s << s
    self
  end

  def reset
    @s = +""
    self
  end

  private

  def finish
    @s.dup
  end
end

class Bare
  include Digest::Instance
end

echo = Echo.new
check_raises("Digest::Instance#<<", RuntimeError, "Bare does not implement update()") { Bare.new << "x" }
check("Digest::Instance#digest_length", 2) { echo.update("ab").digest_length }
check_raises("Digest::Instance#reset not implemented", RuntimeError, "Bare does not implement reset()") { Bare.new.reset }
check_raises("Digest::Instance#block_length not implemented", RuntimeError, "Bare does not implement block_length()") { Bare.new.block_length }

sha2 = Digest::SHA2.new
check("Digest::SHA2#update", true) { sha2.update("a").equal?(sha2) }
check("Digest::SHA2#<<", true) { sha2.<<("bc").equal?(sha2) }
check("Digest::SHA2#reset", [true, Digest::SHA256.hexdigest("")]) { [sha2.reset.equal?(sha2), sha2.hexdigest] }
check("Digest::SHA2#block_length", [64, 128]) { [Digest::SHA2.new.block_length, Digest::SHA2.new(512).block_length] }

check("Digest.const_missing", Digest::SHA512) { Digest.const_missing(:SHA512) }
check("Digest::SHA2#hexdigest default", SHA256_ABC) { Digest::SHA2.new.update("abc").hexdigest }
check("Digest::SHA2#hexdigest 512", SHA512_ABC) { Digest::SHA2.new(512).update("abc").hexdigest }
check("Digest::SHA2#digest_length", 48) { Digest::SHA2.new(384).digest_length }
check("Digest::SHA2#inspect", "#<Digest::SHA2:256 #{Digest::SHA256.hexdigest("")}>") { Digest::SHA2.new.inspect }

text = "abcdefghij" * 30
[0, 1, 55, 56, 57, 63, 64, 65, 111, 112, 113, 119, 120, 127, 128, 129, 191, 192, 255, 256, 300].each do |n|
  s = text[0, n]
  puts "length #{n} #{Digest::MD5.hexdigest(s)} #{Digest::SHA384.hexdigest(s)} #{Digest::SHA512.hexdigest(s)}"
end
all_bytes = (0..255).to_a.pack("C*")
puts "all bytes #{Digest::MD5.hexdigest(all_bytes)} #{Digest::SHA384.hexdigest(all_bytes)} #{Digest::SHA512.hexdigest(all_bytes)}"
puts "multibyte #{Digest::MD5.hexdigest("日本語のテキスト")} #{Digest::SHA384.hexdigest("日本語のテキスト")} #{Digest::SHA512.hexdigest("日本語のテキスト")}"
check("Digest::SHA384 and SHA512 digest bytes", [48, 64, "ASCII-8BIT", "ASCII-8BIT"]) do
  [Digest::SHA384.digest("abc").bytesize, Digest::SHA512.digest("abc").bytesize, Digest::SHA384.digest("abc").encoding.name, Digest::SHA512.digest("abc").encoding.name]
end

check_finish
