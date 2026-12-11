require_relative "liboga_samples"

[
  "a", "a b", "a > b", "a + b", "a ~ b", "a, b", "a.b", "a#b", "a[b]", "a[b='c']", "a[b^='c']", "a[b$='c']", "a[b*='c']", "a[b~='c']", "a[b|='c']", "*", "ns|a", "*|a", "|a",
  "a:first-child", "a:last-child", "a:nth-child(2)", "a:nth-child(2n+1)", "a:nth-child(odd)", "a:nth-child(-n+3)", "a:nth-last-child(2)", "a:nth-of-type(3)", "a:nth-last-of-type(1)",
  "a:first-of-type", "a:last-of-type", "a:only-child", "a:only-of-type", "a:empty", "a:root", "a:not(.b)", "a:not(:first-child)", "a b c d", "a > b > c", "a:nth-child(n)",
  "a:nth-child(0n+1)", "a[b=\"c d\"]", "a.b.c#d[e]:first-child"
].each do |expr|
  probe("Oga::CSS::Parser#parse #{expr}") { Oga::CSS::Parser.new(expr).parse.inspect }
end

probe("Oga::CSS::Parser#parse invalid") { Oga::CSS::Parser.new("a[").parse }
probe("Oga::CSS::Parser#parse unexpected token") { Oga::CSS::Parser.new("a > > b").parse }

[
  "/", "//a", "a", "a/b", "a//b", "/a/b", "a/b/c", "..", ".", "a/..", "a/.", "@a", "a/@b", "//@a", "*", "//*", "a | b", "a[1]", "a[@b]", "a[@b='c']", "a[b]", "a[b/c]",
  "a[1][2]", "a[@b='c' and @d='e']", "a[@b='c' or @d]", "a[not(b)]", "a[position() = 1]", "a[last()]", "a[b = 'c']", "a[b != 'c']", "a[b < 1]", "a[b <= 1]", "a[b > 1]", "a[b >= 1]",
  "1 + 2", "1 - 2", "1 * 2", "1 div 2", "1 mod 2", "-1", "- 1", "(1 + 2) * 3", "'a'", "\"a\"", "1.5", "$v", "$v + 1", "f()", "f(1)", "f(1, 2)", "f(a, 'b', 3)", "concat('a', 'b')",
  "count(a)", "text()", "node()", "comment()", "processing-instruction()", "processing-instruction('x')", "ns:a", "ns:*", "@ns:a", "child::a", "descendant::a", "descendant-or-self::a",
  "parent::a", "ancestor::a", "ancestor-or-self::a", "following::a", "following-sibling::a", "preceding::a", "preceding-sibling::a", "self::a", "attribute::a", "namespace::a",
  "a and b", "a or b", "a and b or c", "a = b", "a != b", "a = b = c", "(a)", "(a | b)/c", "a/(b | c)", "a[b][c]", "id('x')", "a/b[@c = 'd']/e[last()]", "//a[@b]//c[text() = 'x']/@d"
].each do |expr|
  probe("Oga::XPath::Parser#parse #{expr}") { Oga::XPath::Parser.new(expr).parse.inspect }
end

probe("Oga::XPath::Parser#parse invalid") { Oga::XPath::Parser.new("a[").parse }
probe("Oga::XPath::Parser#parse unexpected token") { Oga::XPath::Parser.new("a//").parse }

check_finish
