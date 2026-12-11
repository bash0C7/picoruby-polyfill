require_relative "liboga_samples"

def lex(input, options = {})
  Oga::XML::Lexer.new(input, options).lex
end

def chunked(input, size)
  bytes = input.b
  chunks = []
  pos = 0
  while pos < bytes.bytesize
    chunks << bytes.byteslice(pos, size).force_encoding(input.encoding)
    pos += size
  end
  chunks.each
end

XML_DOC = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<root xmlns:x=\"urn:x\" a='1'>\n  <x:item id=\"7\">text &amp; more</x:item>\n  <empty/>\n</root>\n"
HTML_DOC = "<!DOCTYPE html>\n<html>\n<head><title>t</title><meta charset=utf-8></head>\n<body>\n<p>one\n<p>two<br>\n<a href=x.html class=\"c\">l</a>\n</body>\n</html>\n"

probe("Oga::XML::Lexer#advance_native is public") { Oga::XML::Lexer.public_method_defined?(:advance_native) }
probe("Oga::XML::Lexer#reset_native is public") { Oga::XML::Lexer.public_method_defined?(:reset_native) }
probe("Oga::XML::Lexer#advance_native xml document") { lex(XML_DOC) }
probe("Oga::XML::Lexer#advance_native html document") { lex(HTML_DOC, html: true) }
probe("Oga::XML::Lexer#advance_native html input read as xml") { lex(HTML_DOC) }
probe("Oga::XML::Lexer#advance_native strict mode") { lex("<a><b></a>", strict: true) }
probe("Oga::XML::Lexer#advance_native non strict closes elements") { lex("<a><b>x") }
probe("Oga::XML::Lexer#advance_native cdata") { lex("<a><![CDATA[x < y\n]]></a>") }
probe("Oga::XML::Lexer#advance_native unterminated cdata") { lex("<![CDATA[x]]") }
probe("Oga::XML::Lexer#advance_native comment") { lex("<!-- a - b -- c\n-->x") }
probe("Oga::XML::Lexer#advance_native unterminated comment") { lex("<!-- a") }
probe("Oga::XML::Lexer#advance_native doctype public") { lex("<!DOCTYPE html PUBLIC \"-//W3C//DTD\" 'http://x'>") }
probe("Oga::XML::Lexer#advance_native doctype system") { lex("<!doctype x system \"a.dtd\">") }
probe("Oga::XML::Lexer#advance_native doctype inline") { lex("<!DOCTYPE x [\n<!ENTITY a \"b\">\n]>\n<x/>") }
probe("Oga::XML::Lexer#advance_native processing instruction") { lex("<?php echo 1;\n?>") }
probe("Oga::XML::Lexer#advance_native processing instruction with namespace") { lex("<?a:b c?>") }
probe("Oga::XML::Lexer#advance_native xml declaration") { lex("<?xml version='1.0'\n encoding=\"UTF-8\"?><a/>") }
probe("Oga::XML::Lexer#advance_native attribute quoting") { lex("<a b=\"1\" c='2' d=\"it's\" e='say \"hi\"'/>") }
probe("Oga::XML::Lexer#advance_native html unquoted attribute") { lex("<a href=lol(\"x\",'y') b=c>", html: true) }
probe("Oga::XML::Lexer#advance_native xml unquoted attribute") { lex("<a b=c>") }
probe("Oga::XML::Lexer#advance_native attribute namespaces") { lex("<a x:b=\"1\" xmlns:x=\"u\"/>") }
probe("Oga::XML::Lexer#advance_native element namespaces") { lex("<x:a></x:a>") }
probe("Oga::XML::Lexer#advance_native html element namespaces") { lex("<x:a></x:a>", html: true) }
probe("Oga::XML::Lexer#advance_native entities stay in text") { lex("<a>&lt;&#x41;&amp;</a>") }
probe("Oga::XML::Lexer#advance_native line numbers") { lex("<a>\n\n<b>\r\n</b>\r<c\n d=\"1\n2\"/>\n</a>") }
probe("Oga::XML::Lexer#advance_native multibyte text") { lex("<a b=\"あ\">いう é</a>") }
probe("Oga::XML::Lexer#advance_native multibyte names") { lex("<あ い=\"1\"></あ>") }
probe("Oga::XML::Lexer#advance_native token encoding") { lex("<a>あ</a>").map { |t| t[1].nil? ? nil : t[1].encoding.to_s } }
probe("Oga::XML::Lexer#advance_native binary input encoding") { lex("<a>\xff\xfe</a>".b).map { |t| t[1].nil? ? nil : [t[1].encoding.to_s, t[1].bytes] } }
probe("Oga::XML::Lexer#advance_native html script body") { lex("<script>if (a < b && c > d) { x = '</p>'; }\n</script><p>y</p>", html: true) }
probe("Oga::XML::Lexer#advance_native html style body") { lex("<style>a > b { c: d }\n</style>", html: true) }
probe("Oga::XML::Lexer#advance_native xml script is an ordinary element") { lex("<script>a < b</script>") }
probe("Oga::XML::Lexer#advance_native html upper case script") { lex("<SCRIPT>x</SCRIPT>", html: true) }
probe("Oga::XML::Lexer#advance_native html unclosed li") { lex("<ul><li>a<li>b</ul>", html: true) }
probe("Oga::XML::Lexer#advance_native html unclosed paragraphs") { lex("<p>a<p>b<div>c</div>", html: true) }
probe("Oga::XML::Lexer#advance_native html table") { lex("<table><tr><td>a<td>b<tr><td>c</table>", html: true) }
probe("Oga::XML::Lexer#advance_native html void elements") { lex("<br><img src=a><input/>x", html: true) }
probe("Oga::XML::Lexer#advance_native html stray end tag") { lex("<div></span></div>", html: true) }
probe("Oga::XML::Lexer#advance_native html end tag closes children") { lex("<div><b><i>x</div>", html: true) }
probe("Oga::XML::Lexer#advance_native text before special tags") { lex("a<!-- c -->b<![CDATA[d]]>e<?f g?>h</i>") }
probe("Oga::XML::Lexer#advance_native lone angle brackets") { lex("a < b > c <") }
probe("Oga::XML::Lexer#advance_native empty input") { lex("") }
probe("Oga::XML::Lexer#advance_native broken tags") { lex("<a b=\"c><d e='f></g>") }
probe("Oga::XML::Lexer#advance_native unfinished markup") { ["<", "</", "<!", "<?", "<a", "<a b", "<a b=", "<a b=\"c", "</a", "<!DOCTYPE", "<!DOCTYPE x", "<?xml", "<?xml a="].map { |s| lex(s) } }
probe("Oga::XML::Lexer#advance_native unfinished markup html") { ["<a", "<a b", "<a b=", "<a b=c", "<a b=\"c", "<script>x", "</script"].map { |s| lex(s, html: true) } }
probe("Oga::XML::Lexer#advance_native io input") { lex(StringIO.new(XML_DOC)) }
probe("Oga::XML::Lexer#advance_native io input html") { lex(StringIO.new(HTML_DOC), html: true) }
probe("Oga::XML::Lexer#advance_native io input splits lines") { lex(StringIO.new("<a>\n<!-- x\ny -->\n<![CDATA[p\nq]]>\n</a>")) }
probe("Oga::XML::Lexer#advance_native enumerator input") { lex(["<a ", "b=\"1\">", "te", "xt</", "a>"].each) }
probe("Oga::XML::Lexer#advance_native array input") { lex(["<a>", "x", "</a>"]) }
probe("Oga::XML::Lexer#advance_native one byte chunks") { lex(chunked(XML_DOC, 1)) }
probe("Oga::XML::Lexer#advance_native one byte chunks html") { lex(chunked(HTML_DOC, 1), html: true) }
probe("Oga::XML::Lexer#advance_native three byte chunks") { lex(chunked(XML_DOC, 3)) }
probe("Oga::XML::Lexer#advance_native chunks split multibyte text") { lex(chunked("<a b=\"あ\">いう</a>", 2)) }
probe("Oga::XML::Lexer#advance_native chunks inside a script") { lex(chunked("<script>a<b</script>", 4), html: true) }
probe("Oga::XML::Lexer#advance_native chunks split a doctype") { lex(chunked("<!DOCTYPE x PUBLIC \"a\" [ b ]>", 2)) }
probe("Oga::XML::Lexer#advance_native chunks keep line numbers") { lex(chunked("<a>\n\n<b\n c=\"1\n2\">\n</b>\n</a>", 5)) }
probe("Oga::XML::Lexer#advance_native advance yields type value line") { r = []; Oga::XML::Lexer.new("<a>x</a>").advance { |*a| r << a }; r }
probe("Oga::XML::Lexer#advance_native returns nil") { l = Oga::XML::Lexer.new(""); l.instance_variable_set(:@block, proc { |*a| }); l.send(:advance_native, "<a>") }
probe("Oga::XML::Lexer#advance_native rejects a null byte") { Oga::XML::Lexer.new("").send(:advance_native, "<a>\0</a>") }
probe("Oga::XML::Lexer#advance_native rejects an integer") { Oga::XML::Lexer.new("").send(:advance_native, 1) }
probe("Oga::XML::Lexer#advance_native rejects nil") { Oga::XML::Lexer.new("").send(:advance_native, nil) }
probe("Oga::XML::Lexer#advance_native raising block") { begin; Oga::XML::Lexer.new("<a>x</a>").advance { |t, v, l| raise "stop" if t == :T_TEXT }; rescue => e; e.message; end }
probe("Oga::XML::Lexer#reset_native returns nil") { Oga::XML::Lexer.new("").reset_native }
probe("Oga::XML::Lexer#reset_native restarts the machine") { l = Oga::XML::Lexer.new(""); r = []; l.instance_variable_set(:@block, proc { |*a| r << a }); l.send(:advance_native, "<a b=\"c"); l.reset_native; l.send(:advance_native, "<d>"); r }
probe("Oga::XML::Lexer#reset_native clears a pending line count") { l = Oga::XML::Lexer.new(""); l.instance_variable_set(:@block, proc { |*a| }); l.send(:advance_native, "<!-- a\n"); l.reset_native; r = []; l.instance_variable_set(:@block, proc { |*a| r << a }); l.send(:advance_native, "<b>x"); r }
probe("Oga::XML::Lexer#reset_native is called by initialize") { l = Oga::XML::Lexer.new("<a>"); l.lex; l.lex }

check_finish
