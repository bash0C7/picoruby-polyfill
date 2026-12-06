OUT = File.expand_path("../picoruby/lib/digest/sha512_constants.rb", __dir__)
MASK = (1 << 64) - 1

def primes(count)
  found = []
  candidate = 2
  while found.size < count
    found << candidate if found.none? { |p| candidate % p == 0 }
    candidate += 1
  end
  found
end

def cube_root(n)
  low = 0
  high = 1 << ((n.bit_length + 2) / 3 + 1)
  while low < high
    mid = (low + high + 1) / 2
    if mid**3 <= n
      low = mid
    else
      high = mid - 1
    end
  end
  low
end

def split(words)
  [words.map { |w| w >> 32 }, words.map { |w| w & 0xffffffff }]
end

def literal(name, values)
  rows = values.each_slice(4).map { |row| "      " + row.map { |v| format("0x%08x", v) }.join(", ") }
  "    #{name} = [\n#{rows.join(",\n")}\n    ].freeze\n"
end

list = primes(80)
k = list.map { |p| cube_root(p << 192) & MASK }
h512 = list.first(8).map { |p| Integer.sqrt(p << 128) & MASK }
h384 = list[8, 8].map { |p| Integer.sqrt(p << 128) & MASK }

k_hi, k_lo = split(k)
h512_hi, h512_lo = split(h512)
h384_hi, h384_lo = split(h384)

File.write(OUT, <<~RUBY)
  module Digest
    module SHA512Constants
  #{literal("K_HI", k_hi)}
  #{literal("K_LO", k_lo)}
  #{literal("SHA512_HI", h512_hi)}
  #{literal("SHA512_LO", h512_lo)}
  #{literal("SHA384_HI", h384_hi)}
  #{literal("SHA384_LO", h384_lo)}
    end
  end
RUBY
