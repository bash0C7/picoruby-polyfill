if ENV["PICO_SETUP"]
  load ENV["PICO_SETUP"]
end
if ENV["PICO_LOAD_PATH"]
  ENV["PICO_LOAD_PATH"].split(":").each { |dir| $LOAD_PATH << dir }
end

mode = ARGV.fetch(0)
count = (ARGV[1] || "2000").to_i
root = File.expand_path("..", __dir__)
$LOAD_PATH.unshift(File.join(root, "picoruby/lib")) if mode == "rb"
require "set"
require "stringio"
require "oga/blacklist"
require "oga/whitelist"
require "oga/xml/html_void_elements"
require "oga/xml/lexer"
require "liboga"

FRAGMENTS = [
  "<a>", "</a>", "<b/>", "<c d=\"e\">", "<c d='e'>", "<c d=e>", "<ns:x y:z=\"1\">", "</ns:x>", "<br>", "<p>", "</p>",
  "<li>", "<ul>", "</ul>", "<table>", "<tr>", "<td>", "<th>", "<script>", "</script>", "<style>", "</style>",
  "<!-- c -->", "<!--", "-->", "<![CDATA[", "]]>", "<![CDATA[x]]>", "<?xml version=\"1.0\"?>", "<?xml", "?>", "<?php echo 1; ?>",
  "<?php", "<!DOCTYPE html>", "<!DOCTYPE foo PUBLIC \"a\" 'b'>", "<!doctype x [ <!ENTITY a \"b\"> ]>", "[", "]", ">", "<", "</", "<!",
  "text", " ", "\n", "\r\n", "\r", "\t", "&amp;", "&#x41;", "\"", "'", "=", ":", "-", "--", "?", "あい", "é", "\xff".b.force_encoding("UTF-8"),
  "a=b", "x:y", "if (a < b && c > d)", "</a >", "<A>", "</A>", "<SCRIPT>", "</SCRIPT>", "<a href=lol(\"x\",'y')>", "<![", "<?x:y z?>"
]

class Lcg
  def initialize(seed)
    @state = seed
  end

  def rand(range_or_max)
    @state = (@state * 1103515245 + 12345) % 2147483648
    if range_or_max.is_a?(Range)
      range_or_max.first + (@state >> 8) % (range_or_max.last - range_or_max.first + 1)
    else
      (@state >> 8) % range_or_max
    end
  end
end

rng = Lcg.new(20260101)

def dump_tokens(input, options, split)
  lexer = Oga::XML::Lexer.new(input, options)
  lexer.lex.inspect
rescue Exception => e
  "raised #{e.class}: #{e.message}"
end

cases = []
FRAGMENTS.each { |f| cases << f }
count.times do
  n = rng.rand(1..14)
  cases << Array.new(n) { FRAGMENTS[rng.rand(FRAGMENTS.size)] }.join
end

cases.each_with_index do |input, i|
  [{}, { html: true }, { strict: true }, { html: true, strict: true }].each do |options|
    puts "#{i} #{options.inspect} #{input.inspect}"
    puts "  string: #{dump_tokens(input, options, nil)}"
    chunks = []
    bytes = input.b
    pos = 0
    while pos < bytes.bytesize
      len = rng.rand(1..7)
      chunks << bytes.byteslice(pos, len).force_encoding(input.encoding)
      pos += len
    end
    puts "  chunks: #{dump_tokens(chunks.each, options, nil)}"
    puts "  lines: #{dump_tokens(StringIO.new(input), options, nil)}"
  end
end
