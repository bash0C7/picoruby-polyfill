require "digest"
require "digest/sha512_constants"

module Digest
  module SHA512Pure
    MASK = 0xffffffff

    def self.rotr(hi, lo, n)
      if n >= 32
        hi, lo = lo, hi
        n -= 32
      end
      return [hi, lo] if n == 0
      [((hi >> n) | (lo << (32 - n))) & MASK, ((lo >> n) | (hi << (32 - n))) & MASK]
    end

    def self.shr(hi, lo, n)
      [hi >> n, ((lo >> n) | (hi << (32 - n))) & MASK]
    end

    def self.add(*words)
      hi = 0
      lo = 0
      i = 0
      while i < words.size
        hi += words[i]
        lo += words[i + 1]
        i += 2
      end
      [(hi + (lo >> 32)) & MASK, lo & MASK]
    end

    def self.xor3(a, b, c)
      [a[0] ^ b[0] ^ c[0], a[1] ^ b[1] ^ c[1]]
    end

    def self.digest(message, init_hi, init_lo, size)
      bytes = message.bytes
      bits = bytes.size * 8
      bytes << 0x80
      bytes << 0 while bytes.size % 128 != 112
      8.times { bytes << 0 }
      7.downto(0) { |i| bytes << ((bits >> (8 * i)) & 0xff) }
      hi = init_hi.dup
      lo = init_lo.dup
      offset = 0
      while offset < bytes.size
        compress(hi, lo, bytes, offset)
        offset += 128
      end
      out = []
      8.times do |i|
        3.downto(0) { |j| out << ((hi[i] >> (8 * j)) & 0xff) }
        3.downto(0) { |j| out << ((lo[i] >> (8 * j)) & 0xff) }
      end
      out.first(size).pack("C*").force_encoding(Encoding::BINARY)
    end

    def self.compress(hi, lo, bytes, offset)
      k_hi = SHA512Constants::K_HI
      k_lo = SHA512Constants::K_LO
      w_hi = []
      w_lo = []
      16.times do |i|
        j = offset + i * 8
        w_hi << ((bytes[j] << 24) | (bytes[j + 1] << 16) | (bytes[j + 2] << 8) | bytes[j + 3])
        w_lo << ((bytes[j + 4] << 24) | (bytes[j + 5] << 16) | (bytes[j + 6] << 8) | bytes[j + 7])
      end
      16.upto(79) do |t|
        s0 = xor3(rotr(w_hi[t - 15], w_lo[t - 15], 1), rotr(w_hi[t - 15], w_lo[t - 15], 8), shr(w_hi[t - 15], w_lo[t - 15], 7))
        s1 = xor3(rotr(w_hi[t - 2], w_lo[t - 2], 19), rotr(w_hi[t - 2], w_lo[t - 2], 61), shr(w_hi[t - 2], w_lo[t - 2], 6))
        sum = add(w_hi[t - 16], w_lo[t - 16], s0[0], s0[1], w_hi[t - 7], w_lo[t - 7], s1[0], s1[1])
        w_hi << sum[0]
        w_lo << sum[1]
      end
      ah, bh, ch, dh, eh, fh, gh, hh = hi
      al, bl, cl, dl, el, fl, gl, hl = lo
      80.times do |t|
        e1 = xor3(rotr(eh, el, 14), rotr(eh, el, 18), rotr(eh, el, 41))
        ch_hi = (eh & fh) ^ ((eh ^ MASK) & gh)
        ch_lo = (el & fl) ^ ((el ^ MASK) & gl)
        t1 = add(hh, hl, e1[0], e1[1], ch_hi, ch_lo, k_hi[t], k_lo[t], w_hi[t], w_lo[t])
        a1 = xor3(rotr(ah, al, 28), rotr(ah, al, 34), rotr(ah, al, 39))
        maj_hi = (ah & bh) ^ (ah & ch) ^ (bh & ch)
        maj_lo = (al & bl) ^ (al & cl) ^ (bl & cl)
        t2 = add(a1[0], a1[1], maj_hi, maj_lo)
        hh, hl = gh, gl
        gh, gl = fh, fl
        fh, fl = eh, el
        eh, el = add(dh, dl, t1[0], t1[1])
        dh, dl = ch, cl
        ch, cl = bh, bl
        bh, bl = ah, al
        ah, al = add(t1[0], t1[1], t2[0], t2[1])
      end
      vars_hi = [ah, bh, ch, dh, eh, fh, gh, hh]
      vars_lo = [al, bl, cl, dl, el, fl, gl, hl]
      8.times do |i|
        sum = add(hi[i], lo[i], vars_hi[i], vars_lo[i])
        hi[i] = sum[0]
        lo[i] = sum[1]
      end
    end
  end

  class SHA256 < Base
    def digest_length
      32
    end

    def block_length
      64
    end

    private

    def algorithm
      :sha256
    end
  end

  class SHA384 < Base
    def digest_length
      48
    end

    def block_length
      128
    end

    private

    def finish
      SHA512Pure.digest(@buffer, SHA512Constants::SHA384_HI, SHA512Constants::SHA384_LO, 48)
    end
  end

  class SHA512 < Base
    def digest_length
      64
    end

    def block_length
      128
    end

    private

    def finish
      SHA512Pure.digest(@buffer, SHA512Constants::SHA512_HI, SHA512Constants::SHA512_LO, 64)
    end
  end
end
