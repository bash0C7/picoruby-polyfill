OUTPUT = File.expand_path("../picoruby/lib/picoruby_polyfill/grapheme_break.rb", __dir__)

PROPERTIES = {
  control: "Grapheme_Cluster_Break=Control",
  prepend: "Grapheme_Cluster_Break=Prepend",
  extend: "Grapheme_Cluster_Break=Extend",
  spacing_mark: "Grapheme_Cluster_Break=SpacingMark",
  l: "Grapheme_Cluster_Break=L",
  v: "Grapheme_Cluster_Break=V",
  t: "Grapheme_Cluster_Break=T",
  lv: "Grapheme_Cluster_Break=LV",
  lvt: "Grapheme_Cluster_Break=LVT",
  regional_indicator: "Regional_Indicator",
  extended_pictographic: "Extended_Pictographic",
  linker: "InCB=Linker",
  conjunct_extend: "InCB=Extend",
  consonant: "InCB=Consonant"
}.freeze

def code_points
  (0..0x10FFFF).reject { |code| (0xD800..0xDFFF).cover?(code) }
end

def members(property)
  pattern = Regexp.new("\\A\\p{#{property}}\\z")
  code_points.select { |code| pattern.match?([code].pack("U")) }
end

def ranges(codes)
  codes.chunk_while { |a, b| b == a + 1 }.map { |run| [run.first, run.last] }
end

def escape(code)
  code <= 0xFFFF ? format("\\u%04X", code) : format("\\u{%X}", code)
end

def body(codes)
  ranges(codes).map { |first, last| first == last ? escape(first) : "#{escape(first)}-#{escape(last)}" }.join
end

def klass(codes)
  "[#{body(codes)}]"
end

sets = PROPERTIES.to_h { |name, property| [name, members(property)] }
joiner = klass(sets[:conjunct_extend] | sets[:linker])
not_control = "[^#{body(sets[:control])}\\r\\n]"
zwj = "\\u200D"

hangul = "(?:#{klass(sets[:l])}*(?:#{klass(sets[:v])}+|#{klass(sets[:lv])}#{klass(sets[:v])}*|#{klass(sets[:lvt])})#{klass(sets[:t])}*|#{klass(sets[:l])}+|#{klass(sets[:t])}+)"
regional = "#{klass(sets[:regional_indicator])}#{klass(sets[:regional_indicator])}"
pictographic = "#{klass(sets[:extended_pictographic])}(?:#{klass(sets[:extend])}*#{zwj}#{klass(sets[:extended_pictographic])})*"
conjunct = "#{klass(sets[:consonant])}(?:#{joiner}*#{klass(sets[:linker])}#{joiner}*#{klass(sets[:consonant])})+"
core = "(?:#{hangul}|#{regional}|#{pictographic}|#{conjunct}|#{not_control})"
post_plain = "[#{body(sets[:extend] | sets[:spacing_mark] | [0x200D])}]"
cluster = "(?-i:(?>\\r\\n|[#{body(sets[:control])}\\r\\n]|#{klass(sets[:prepend])}*#{core}#{post_plain}*|(?m:.)))"

File.write(OUTPUT, "module PicorubyPolyfillGraphemeBreak\n  SOURCE = #{cluster.inspect}.freeze\nend\n")
puts "wrote #{OUTPUT} (#{cluster.size} characters)"
