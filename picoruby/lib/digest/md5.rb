require "digest"

module Digest
  class MD5 < Base
    MASK = 0xffffffff
    SHIFTS = ([7, 12, 17, 22] * 4 + [5, 9, 14, 20] * 4 + [4, 11, 16, 23] * 4 + [6, 10, 15, 21] * 4).freeze
    K = (0...64).map { |i| (Math.sin(i + 1).abs * 4294967296).floor }.freeze

    def digest_length
      16
    end

    def block_length
      64
    end

    private

    def finish
      bytes = @buffer.bytes
      bits = bytes.size * 8
      bytes << 0x80
      bytes << 0 while bytes.size % 64 != 56
      i = 0
      while i < 8
        bytes << ((bits >> (8 * i)) & 0xff)
        i += 1
      end
      state = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476]
      offset = 0
      while offset < bytes.size
        state = compress(state, bytes, offset)
        offset += 64
      end
      out = []
      state.each do |word|
        4.times { |i| out << ((word >> (8 * i)) & 0xff) }
      end
      out.pack("C*").force_encoding(Encoding::BINARY)
    end

    def compress(state, bytes, offset)
      m = []
      16.times do |i|
        j = offset + i * 4
        m << (bytes[j] | (bytes[j + 1] << 8) | (bytes[j + 2] << 16) | (bytes[j + 3] << 24))
      end
      a, b, c, d = state
      64.times do |i|
        if i < 16
          f = (b & c) | (~b & d)
          g = i
        elsif i < 32
          f = (d & b) | (~d & c)
          g = (5 * i + 1) % 16
        elsif i < 48
          f = b ^ c ^ d
          g = (3 * i + 5) % 16
        else
          f = c ^ (b | ~d)
          g = (7 * i) % 16
        end
        f = (f + a + K[i] + m[g]) & MASK
        a = d
        d = c
        c = b
        s = SHIFTS[i]
        b = (b + (((f << s) | (f >> (32 - s))) & MASK)) & MASK
      end
      [(state[0] + a) & MASK, (state[1] + b) & MASK, (state[2] + c) & MASK, (state[3] + d) & MASK]
    end
  end
end
