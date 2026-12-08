require_relative "check"
require "openssl"

def hex(s)
  s.unpack("H*")[0]
end

def unhex(s)
  [s].pack("H*")
end

ABC = {
  "MD5" => "900150983cd24fb0d6963f7d28e17f72",
  "SHA1" => "a9993e364706816aba3e25717850c26c9cd0d89d",
  "SHA256" => "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  "SHA384" => "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7",
  "SHA512" => "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f"
}

check("OpenSSL.Digest", true) { OpenSSL.Digest("SHA256") == OpenSSL::Digest::SHA256 }
check("OpenSSL.debug", false) { OpenSSL.debug }
check("OpenSSL.debug=", true) { OpenSSL.debug = true; r = OpenSSL.debug; OpenSSL.debug = false; r }
check("OpenSSL.errors", []) { OpenSSL.errors }
check("OpenSSL.fips_mode", false) { OpenSSL.fips_mode }
check("OpenSSL.fixed_length_secure_compare", [true, false]) { [OpenSSL.fixed_length_secure_compare("abc", "abc"), OpenSSL.fixed_length_secure_compare("abc", "abd")] }
check_raises("OpenSSL.fixed_length_secure_compare of unequal lengths", ArgumentError, "inputs must be of equal length") { OpenSSL.fixed_length_secure_compare("a", "ab") }
check("OpenSSL.secure_compare", [true, false, false]) { [OpenSSL.secure_compare("abc", "abc"), OpenSSL.secure_compare("abc", "abd"), OpenSSL.secure_compare("a", "ab")] }
check("OpenSSL::OpenSSLError#errors", nil) { OpenSSL::OpenSSLError.new.errors }

check("OpenSSL::Digest.digests", []) { %w[MD5 SHA1 SHA256 SHA384 SHA512] - OpenSSL::Digest.digests.map { |n| n.upcase } }
ABC.each do |name, expected|
  check("OpenSSL::Digest::#{name}.hexdigest", expected) { OpenSSL::Digest.const_get(name).hexdigest("abc") }
  check("OpenSSL::Digest::#{name}.digest", expected) { hex(OpenSSL::Digest.const_get(name).digest("abc")) }
  check("OpenSSL::Digest#name #{name}", name) { OpenSSL::Digest.const_get(name).new.name }
end
check("OpenSSL::Digest.digest", ABC["SHA256"]) { hex(OpenSSL::Digest.digest("SHA256", "abc")) }
check("OpenSSL::Digest.new with a lower case name", ABC["SHA1"]) { OpenSSL::Digest.new("sha1").update("abc").hexdigest }
check("OpenSSL::Digest.new with data", ABC["SHA256"]) { OpenSSL::Digest.new("SHA256", "abc").hexdigest }
check("OpenSSL::Digest.new with a digest", "SHA256") { OpenSSL::Digest.new(OpenSSL::Digest::SHA256.new).name }
check_raises("OpenSSL::Digest.new with an unknown name", OpenSSL::Digest::DigestError) { OpenSSL::Digest.new("nonesuch") }
od = OpenSSL::Digest.new("SHA256")
check("OpenSSL::Digest#update returns self", true) { od.update("a").equal?(od) }
check("OpenSSL::Digest#<< returns self", true) { od.<<("bc").equal?(od) }
check("OpenSSL::Digest#digest_length", [16, 20, 32, 48, 64]) { %w[MD5 SHA1 SHA256 SHA384 SHA512].map { |n| OpenSSL::Digest.new(n).digest_length } }
check("OpenSSL::Digest#block_length", [64, 64, 64, 128, 128]) { %w[MD5 SHA1 SHA256 SHA384 SHA512].map { |n| OpenSSL::Digest.new(n).block_length } }
check("OpenSSL::Digest#reset", [true, hex(OpenSSL::Digest.digest("SHA256", ""))]) { [od.reset.equal?(od), od.hexdigest] }
check("OpenSSL::Digest is a Digest::Class", true) { OpenSSL::Digest.ancestors.include?(Digest::Class) }
check("OpenSSL::Digest#hexdigest keeps the state", [ABC["SHA256"], ABC["SHA256"]]) { od << "abc"; [od.hexdigest, od.hexdigest] }
check("OpenSSL::Digest#dup is independent", [ABC["SHA256"], OpenSSL::Digest.hexdigest("SHA256", "abcd")]) do
  copy = od.dup
  copy << "d"
  [od.hexdigest, copy.hexdigest]
end

HMAC_RFC4231 = [
  ["SHA256", "\x0b".b * 20, "Hi There", "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"],
  ["SHA256", "Jefe", "what do ya want for nothing?", "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"],
  ["SHA512", "Jefe", "what do ya want for nothing?", "164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737"],
  ["SHA384", "Jefe", "what do ya want for nothing?", "af45d2e376484031617f78d2b58a6b1b9c7ef464f5a01b47e42ec3736322445e8e2240ca5e69e2c78b3239ecfab21649"],
  ["SHA256", "\xaa".b * 131, "Test Using Larger Than Block-Size Key - Hash Key First", "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54"],
  ["SHA1", "\x0b".b * 20, "Hi There", "b617318655057264e28bc0b6fb378c8ef146be00"]
]
HMAC_RFC4231.each_with_index do |(digest, key, data, expected), i|
  check("OpenSSL::HMAC.hexdigest vector #{i}", expected) { OpenSSL::HMAC.hexdigest(digest, key, data) }
end
check("OpenSSL::HMAC.digest", HMAC_RFC4231[1][3]) { hex(OpenSSL::HMAC.digest("SHA256", "Jefe", "what do ya want for nothing?")) }
check("OpenSSL::HMAC.base64digest", [unhex(HMAC_RFC4231[1][3])].pack("m0")) { OpenSSL::HMAC.base64digest("SHA256", "Jefe", "what do ya want for nothing?") }
check("OpenSSL::HMAC.hexdigest with a digest object", HMAC_RFC4231[1][3]) { OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new("SHA256"), "Jefe", "what do ya want for nothing?") }
hm = OpenSSL::HMAC.new("Jefe", "SHA256")
check("OpenSSL::HMAC#update returns self", true) { hm.update("what do ya ").equal?(hm) }
check("OpenSSL::HMAC#<< returns self", true) { hm.<<("want for nothing?").equal?(hm) }
check("OpenSSL::HMAC#hexdigest", HMAC_RFC4231[1][3]) { hm.hexdigest }
check("OpenSSL::HMAC#hexdigest keeps the state", HMAC_RFC4231[1][3]) { hm.hexdigest }
check("OpenSSL::HMAC#digest", HMAC_RFC4231[1][3]) { hex(hm.digest) }
check("OpenSSL::HMAC#base64digest", [unhex(HMAC_RFC4231[1][3])].pack("m0")) { hm.base64digest }
check("OpenSSL::HMAC#to_s", HMAC_RFC4231[1][3]) { hm.to_s }
check("OpenSSL::HMAC#inspect", HMAC_RFC4231[1][3]) { hm.inspect }
check("OpenSSL::HMAC#==", [true, false, false]) do
  same = OpenSSL::HMAC.new("Jefe", "SHA256").update("what do ya want for nothing?")
  other = OpenSSL::HMAC.new("Jefe", "SHA256").update("x")
  [hm == same, hm == other, hm == "x"]
end
check("OpenSSL::HMAC#reset", [true, OpenSSL::HMAC.hexdigest("SHA256", "Jefe", "")]) { [hm.reset.equal?(hm), hm.hexdigest] }

check("OpenSSL::PKCS5.pbkdf2_hmac_sha1 vector 1", "0c60c80f961f0e71f3a9b524af6012062fe037a6") { hex(OpenSSL::PKCS5.pbkdf2_hmac_sha1("password", "salt", 1, 20)) }
check("OpenSSL::PKCS5.pbkdf2_hmac_sha1 vector 2", "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957") { hex(OpenSSL::PKCS5.pbkdf2_hmac_sha1("password", "salt", 2, 20)) }
check("OpenSSL::PKCS5.pbkdf2_hmac_sha1 vector 3", "4b007901b765489abead49d926f721d065a429c1") { hex(OpenSSL::PKCS5.pbkdf2_hmac_sha1("password", "salt", 4096, 20)) }
check("OpenSSL::PKCS5.pbkdf2_hmac_sha1 long", "3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038") { hex(OpenSSL::PKCS5.pbkdf2_hmac_sha1("passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096, 25)) }
check("OpenSSL::PKCS5.pbkdf2_hmac sha256", "120fb6cffcf8b32c43e7225256c4f837a86548c9") { hex(OpenSSL::PKCS5.pbkdf2_hmac("password", "salt", 1, 20, OpenSSL::Digest.new("SHA256"))) }
check("OpenSSL::PKCS5.pbkdf2_hmac sha256 4096", "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a") { hex(OpenSSL::PKCS5.pbkdf2_hmac("password", "salt", 4096, 32, "SHA256")) }
check("OpenSSL::PKCS5.pbkdf2_hmac sha256 two blocks", "348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1c635518c7dac47e9") { hex(OpenSSL::PKCS5.pbkdf2_hmac("passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096, 40, "SHA256")) }
check("OpenSSL::PKCS5.pbkdf2_hmac sha256 longer than a block", 40) { OpenSSL::PKCS5.pbkdf2_hmac("password", "salt", 3, 40, "SHA256").bytesize }
check("OpenSSL::PKCS5.pbkdf2_hmac sha512", "867f70cf1ade02cff3752599a3a53dc4af34c7a669815ae5d513554e1c8cf252") { hex(OpenSSL::PKCS5.pbkdf2_hmac("password", "salt", 1, 32, "SHA512")) }

check("OpenSSL::Cipher.ciphers", ["aes-128-cbc", "aes-128-gcm", "aes-192-cbc", "aes-192-gcm", "aes-256-cbc", "aes-256-gcm"]) { OpenSSL::Cipher.ciphers.map { |n| n.downcase }.uniq.sort & ["aes-128-cbc", "aes-128-gcm", "aes-192-cbc", "aes-192-gcm", "aes-256-cbc", "aes-256-gcm"] }
check("OpenSSL::Cipher#name", "AES-256-GCM") { OpenSSL::Cipher.new("aes-256-gcm").name.upcase }
check("OpenSSL::Cipher#key_len", [16, 24, 32, 32]) { %w[aes-128-cbc aes-192-cbc aes-256-cbc aes-256-gcm].map { |n| OpenSSL::Cipher.new(n).key_len } }
check("OpenSSL::Cipher#iv_len", [16, 12]) { %w[aes-256-cbc aes-256-gcm].map { |n| OpenSSL::Cipher.new(n).iv_len } }
check("OpenSSL::Cipher#block_size", [16, 1]) { %w[aes-256-cbc aes-256-gcm].map { |n| OpenSSL::Cipher.new(n).block_size } }
check("OpenSSL::Cipher#authenticated?", [false, true]) { %w[aes-256-cbc aes-256-gcm].map { |n| OpenSSL::Cipher.new(n).authenticated? } }

zeros = "\0".b * 32
gcm = OpenSSL::Cipher.new("aes-256-gcm")
check("OpenSSL::Cipher#encrypt returns self", true) { gcm.encrypt.equal?(gcm) }
check("OpenSSL::Cipher#key=", zeros) { gcm.key = zeros }
check("OpenSSL::Cipher#iv=", "\0".b * 12) { gcm.iv = "\0".b * 12 }
check("OpenSSL::Cipher#update gcm", "cea7403d4d606b6e074ec5d3baf39d18") { hex(gcm.update("\0".b * 16)) }
check("OpenSSL::Cipher#final gcm", "") { gcm.final }
check("OpenSSL::Cipher#auth_tag", "d0d1c8a799996bf0265b98b5d48ab919") { hex(gcm.auth_tag) }

gcm_ct = unhex("cea7403d4d606b6e074ec5d3baf39d18")
gcm_tag = unhex("d0d1c8a799996bf0265b98b5d48ab919")
check("OpenSSL::Cipher#decrypt returns self", true) { gcm.decrypt.equal?(gcm) }
gcm.key = zeros
gcm.iv = "\0".b * 12
gcm.auth_tag = gcm_tag
check("OpenSSL::Cipher#auth_tag= decrypt", ["\0".b * 16, ""]) { [gcm.update(gcm_ct), gcm.final] }

bad = OpenSSL::Cipher.new("aes-256-gcm").decrypt
bad.key = zeros
bad.iv = "\0".b * 12
bad.auth_tag = "\1".b * 16
bad.update(gcm_ct)
check_raises("OpenSSL::Cipher#final with a wrong tag", OpenSSL::Cipher::AuthTagError, "AEAD authentication tag verification failed") { bad.final }

aad = OpenSSL::Cipher.new("aes-256-gcm").encrypt
aad.key = zeros
aad.iv = "\0".b * 12
check("OpenSSL::Cipher#auth_data=", "aad") { aad.auth_data = "aad" }
aad_ct = aad.update("secret") + aad.final
aad_tag = aad.auth_tag
check("OpenSSL::Cipher#auth_data= roundtrip", "secret") do
  dec = OpenSSL::Cipher.new("aes-256-gcm").decrypt
  dec.key = zeros
  dec.iv = "\0".b * 12
  dec.auth_tag = aad_tag
  dec.auth_data = "aad"
  dec.update(aad_ct) + dec.final
end
check_raises("OpenSSL::Cipher#final with other auth data", OpenSSL::Cipher::AuthTagError, "AEAD authentication tag verification failed") do
  dec = OpenSSL::Cipher.new("aes-256-gcm").decrypt
  dec.key = zeros
  dec.iv = "\0".b * 12
  dec.auth_tag = aad_tag
  dec.auth_data = "other"
  dec.update(aad_ct)
  dec.final
end

cbc_key = unhex("2b7e151628aed2a6abf7158809cf4f3c")
cbc_iv = unhex("000102030405060708090a0b0c0d0e0f")
cbc_plain = unhex("6bc1bee22e409f96e93d7e117393172a")
cbc = OpenSSL::Cipher.new("aes-128-cbc").encrypt
cbc.key = cbc_key
cbc.iv = cbc_iv
cbc_ct = cbc.update(cbc_plain) + cbc.final
check("OpenSSL::Cipher#final cbc padding", [32, "7649abac8119b246cee98e9b12e9197d"]) { [cbc_ct.bytesize, hex(cbc_ct.byteslice(0, 16))] }
check("OpenSSL::Cipher cbc roundtrip", hex(cbc_plain)) do
  dec = OpenSSL::Cipher.new("aes-128-cbc").decrypt
  dec.key = cbc_key
  dec.iv = cbc_iv
  hex(dec.update(cbc_ct) + dec.final)
end
check("OpenSSL::Cipher#reset", hex(cbc_ct)) do
  cbc.reset
  cbc.key = cbc_key
  cbc.iv = cbc_iv
  hex(cbc.update(cbc_plain) + cbc.final)
end
check("OpenSSL::Cipher#pkcs5_keyivgen derives the key and iv from MD5 rounds", true) do
  a = OpenSSL::Cipher.new("aes-128-cbc").encrypt
  a.pkcs5_keyivgen("password", "12345678", 1)
  b = OpenSSL::Cipher.new("aes-128-cbc").encrypt
  b.key = OpenSSL::Digest.digest("MD5", "password12345678")
  b.iv = OpenSSL::Digest.digest("MD5", OpenSSL::Digest.digest("MD5", "password12345678") + "password12345678")
  data = "0123456789abcdef"
  c1 = a.update(data) + a.final
  c2 = b.update(data) + b.final
  c1 == c2
end
check_raises("OpenSSL::Cipher#pkcs5_keyivgen with a short salt", OpenSSL::Cipher::CipherError, "salt must be an 8-octet string") { OpenSSL::Cipher.new("aes-128-cbc").encrypt.pkcs5_keyivgen("p", "salt") }
check("OpenSSL::Cipher#random_key", 16) { OpenSSL::Cipher.new("aes-128-cbc").encrypt.random_key.bytesize }
check("OpenSSL::Cipher#random_iv", 12) { OpenSSL::Cipher.new("aes-256-gcm").encrypt.random_iv.bytesize }

check("OpenSSL::Cipher#iv_len= with the GCM length", 12) { OpenSSL::Cipher.new("aes-256-gcm").encrypt.iv_len = 12 }
check("OpenSSL::Cipher#iv_len= then random_iv", 12) do
  c = OpenSSL::Cipher.new("aes-256-gcm")
  c.encrypt
  c.iv_len = 12
  c.random_iv.bytesize
end
check_raises("OpenSSL::Cipher#iv_len= with an invalid length", OpenSSL::Cipher::CipherError) { OpenSSL::Cipher.new("aes-256-gcm").encrypt.iv_len = 0 }
check_raises("OpenSSL::Cipher#iv_len= on CBC", OpenSSL::Cipher::CipherError, "cipher does not support AEAD") { OpenSSL::Cipher.new("aes-256-cbc").encrypt.iv_len = 16 }
check("OpenSSL::Cipher#iv_len= rack-session style roundtrip", ["secret", 12, 16]) do
  rkey = "k".b * 32
  enc = OpenSSL::Cipher.new("aes-256-gcm")
  enc.encrypt
  enc.key = rkey
  enc.iv_len = 12
  riv = enc.random_iv
  enc.auth_data = ""
  rct = enc.update("secret") + enc.final
  rtag = enc.auth_tag
  dec = OpenSSL::Cipher.new("aes-256-gcm")
  dec.decrypt
  dec.key = rkey
  dec.iv = riv
  dec.auth_tag = rtag
  dec.auth_data = ""
  [dec.update(rct) + dec.final, riv.bytesize, rtag.bytesize]
end

check("OpenSSL::Cipher::CipherError", true) { OpenSSL::Cipher::CipherError < OpenSSL::OpenSSLError }

check_finish
