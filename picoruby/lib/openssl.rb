require "digest"
require "digest/md5"
require "digest/sha1"
require "digest/sha2"
require "mbedtls"

module OpenSSL
  class OpenSSLError < StandardError
    attr_reader :errors
  end

  class HMACError < OpenSSLError
  end

  def self.Digest(name)
    OpenSSL::Digest.const_get(name)
  end

  @debug = false

  def self.debug
    @debug
  end

  def self.debug=(value)
    @debug = value
  end

  def self.errors
    []
  end

  def self.fips_mode
    false
  end

  def self.fixed_length_secure_compare(a, b)
    raise ArgumentError, "inputs must be of equal length" unless a.bytesize == b.bytesize
    diff = 0
    i = 0
    while i < a.bytesize
      diff |= a.getbyte(i) ^ b.getbyte(i)
      i += 1
    end
    diff == 0
  end

  def self.secure_compare(a, b)
    hashed_a = OpenSSL::Digest.digest("SHA256", a)
    hashed_b = OpenSSL::Digest.digest("SHA256", b)
    OpenSSL.fixed_length_secure_compare(hashed_a, hashed_b) && a == b
  end

  class Digest < ::Digest::Class
    class DigestError < OpenSSLError
    end

    IMPLEMENTATIONS = {
      "MD5" => ::Digest::MD5,
      "SHA1" => ::Digest::SHA1,
      "SHA256" => ::Digest::SHA256,
      "SHA384" => ::Digest::SHA384,
      "SHA512" => ::Digest::SHA512
    }.freeze

    def self.digest(name, data)
      new(name).digest(data)
    end

    def self.digests
      IMPLEMENTATIONS.keys
    end

    def initialize(name, data = nil)
      name = name.name if name.is_a?(OpenSSL::Digest)
      @name = name.to_s.upcase.delete("-")
      klass = IMPLEMENTATIONS[@name]
      raise DigestError, "unsupported digest algorithm: #{name}" unless klass
      @impl = klass.new
      update(data) if data
    end

    def name
      @name
    end

    def update(data)
      @impl.update(data)
      self
    end

    def <<(data)
      update(data)
    end

    def reset
      @impl.reset
      self
    end

    def digest_length
      @impl.digest_length
    end

    def block_length
      @impl.block_length
    end

    private

    def finish
      @impl.__send__(:finish)
    end

    def initialize_copy(other)
      @name = other.name
      @impl = other.instance_variable_get(:@impl).clone
    end

    IMPLEMENTATIONS.each_key do |name|
      klass = Class.new(self) do
        define_method(:initialize) { |data = nil| super(name, data) }
      end
      klass.singleton_class.class_eval do
        define_method(:digest) { |data| new.digest(data) }
        define_method(:hexdigest) { |data| new.hexdigest(data) }
      end
      const_set(name, klass)
    end
  end

  class HMAC
    def self.digest(digest, key, data)
      new(key, digest).update(data).digest
    end

    def self.hexdigest(digest, key, data)
      new(key, digest).update(data).hexdigest
    end

    def self.base64digest(digest, key, data)
      new(key, digest).update(data).base64digest
    end

    def initialize(key, digest)
      @name = digest.is_a?(OpenSSL::Digest) ? digest.name : digest.to_s
      block_length = OpenSSL::Digest.new(@name).block_length
      key = key.to_str
      key = OpenSSL::Digest.digest(@name, key) if key.bytesize > block_length
      key += "\0" * (block_length - key.bytesize)
      @ipad = pad(key, 0x36)
      @opad = pad(key, 0x5c)
      reset
    end

    def update(data)
      @inner.update(data)
      self
    end

    def <<(data)
      update(data)
    end

    def reset
      @inner = OpenSSL::Digest.new(@name)
      @inner.update(@ipad)
      self
    end

    def digest
      outer = OpenSSL::Digest.new(@name)
      outer.update(@opad)
      outer.update(@inner.digest)
      outer.digest
    end

    def hexdigest
      ::Digest.hexencode(digest)
    end

    def base64digest
      [digest].pack("m0")
    end

    def to_s
      hexdigest
    end

    def inspect
      hexdigest
    end

    def ==(other)
      return false unless other.is_a?(OpenSSL::HMAC)
      a = digest
      b = other.digest
      return false unless a.bytesize == b.bytesize
      OpenSSL.fixed_length_secure_compare(a, b)
    end

    private

    def pad(key, byte)
      out = +""
      i = 0
      while i < key.bytesize
        out << (key.getbyte(i) ^ byte).chr
        i += 1
      end
      out
    end
  end

  module PKCS5
    def self.pbkdf2_hmac(pass, salt, iter, keylen, digest)
      digest = OpenSSL::Digest.new(digest) unless digest.is_a?(OpenSSL::Digest)
      hmac = OpenSSL::HMAC.new(pass, digest)
      words = digest.digest_length / 4
      remainder = digest.digest_length % 4
      blocks = (keylen + digest.digest_length - 1) / digest.digest_length
      out = +""
      block = 1
      while block <= blocks
        u = hmac.reset.update(salt + [block].pack("N")).digest
        t = u.unpack("N*")
        t_tail = u.byteslice(words * 4, remainder)
        round = 1
        while round < iter
          u = hmac.reset.update(u).digest
          w = u.unpack("N*")
          i = 0
          while i < words
            t[i] ^= w[i]
            i += 1
          end
          if remainder > 0
            t_tail = xor_bytes(t_tail, u.byteslice(words * 4, remainder))
          end
          round += 1
        end
        out << t.pack("N*") << t_tail
        block += 1
      end
      out.byteslice(0, keylen)
    end

    def self.pbkdf2_hmac_sha1(pass, salt, iter, keylen)
      pbkdf2_hmac(pass, salt, iter, keylen, "sha1")
    end

    def self.xor_bytes(a, b)
      out = +""
      i = 0
      while i < a.bytesize
        out << (a.getbyte(i) ^ b.getbyte(i)).chr
        i += 1
      end
      out
    end
    private_class_method :xor_bytes
  end

  class Cipher
    class CipherError < OpenSSLError
    end

    class AuthTagError < CipherError
    end

    def self.ciphers
      MbedTLS::Cipher.ciphers.map { |name| name.downcase }
    end

    def initialize(name)
      @name = name.to_s.downcase
      @suite = @name.upcase
      @impl = MbedTLS::Cipher.new(@suite)
      @operation = nil
      @gcm = @suite.end_with?("-GCM")
      @auth_tag = nil
      @finished = false
      @key = nil
      @iv = nil
      @ready = false
    end

    def name
      @suite
    end

    def encrypt
      start(:encrypt)
    end

    def decrypt
      start(:decrypt)
    end

    def reset
      raise CipherError, "cipher not initialized" unless @operation
      start(@operation)
    end

    def key=(key)
      @key = key
    end

    def iv=(iv)
      @iv = iv
    end

    def key_len
      @impl.key_len
    end

    def iv_len
      @impl.iv_len
    end

    def iv_len=(length)
      raise CipherError, "cipher does not support AEAD" unless @gcm
      raise CipherError, "the IV length is fixed at #{iv_len} bytes for #{@suite}" unless length == iv_len
      length
    end

    def block_size
      @gcm ? 1 : 16
    end

    def authenticated?
      @gcm
    end

    def random_key
      key = Random.urandom(key_len)
      self.key = key
      key
    end

    def random_iv
      iv = Random.urandom(iv_len)
      self.iv = iv
      iv
    end

    def pkcs5_keyivgen(pass, salt = nil, iterations = 2048, digest = "MD5")
      raise CipherError, "salt must be an 8-octet string" if salt && salt.bytesize != 8
      digest = digest.name if digest.is_a?(OpenSSL::Digest)
      need = key_len + iv_len
      material = +""
      block = +""
      while material.bytesize < need
        block = OpenSSL::Digest.digest(digest, block + pass + (salt || ""))
        round = 1
        while round < iterations
          block = OpenSSL::Digest.digest(digest, block)
          round += 1
        end
        material << block
      end
      self.key = material.byteslice(0, key_len)
      self.iv = material.byteslice(key_len, iv_len)
      nil
    end

    def auth_data=(data)
      prepare
      @impl.update_ad(data)
      data
    end

    def auth_tag=(tag)
      @auth_tag = tag
    end

    def auth_tag(length = 16)
      raise CipherError, "retrieving the authentication tag failed" unless @gcm && @finished && @operation == :encrypt
      @impl.write_tag.byteslice(0, length).force_encoding(Encoding::BINARY)
    end

    def update(data)
      prepare
      @impl.update(data).force_encoding(Encoding::BINARY)
    rescue RuntimeError => e
      raise CipherError, e.message
    end

    def final
      prepare
      out = @impl.finish
      @finished = true
      if @gcm && @operation == :decrypt
        raise CipherError, "authentication tag not set" unless @auth_tag
        raise AuthTagError, "AEAD authentication tag verification failed" unless @impl.check_tag(@auth_tag)
      end
      out.force_encoding(Encoding::BINARY)
    rescue RuntimeError => e
      raise CipherError, e.message
    end

    private

    def start(operation)
      @impl = MbedTLS::Cipher.new(@suite)
      @operation = operation
      @auth_tag = nil
      @finished = false
      @ready = false
      operation == :encrypt ? @impl.encrypt : @impl.decrypt
      self
    end

    def prepare
      return if @ready
      raise CipherError, "cipher not initialized" unless @operation
      raise CipherError, "key not set" unless @key
      raise CipherError, "iv not set" unless @iv
      @impl.key = @key
      @impl.iv = @iv
      @ready = true
    rescue RuntimeError, ArgumentError => e
      raise CipherError, e.message
    end
  end
end
