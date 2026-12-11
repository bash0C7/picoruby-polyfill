require_relative "check"
require "oga"

def probe(label, &block)
  GC.start
  observe(label, &block)
end

SAMPLE_XML = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE root SYSTEM \"r.dtd\">\n<root xmlns=\"urn:d\" xmlns:x=\"urn:x\" id=\"r1\">\n  <!-- note -->\n  <x:item id=\"a\" class=\"k m\">one &amp; two &lt;3&gt;</x:item>\n  <x:item id=\"b\"><![CDATA[raw <b>]]></x:item>\n  <?pi data?>\n  <empty/>\n  <list><i n=\"1\">a</i><i n=\"2\">b</i><i n=\"3\">c</i></list>\n  あいう\n</root>\n"
SAMPLE_HTML = "<!DOCTYPE html>\n<html lang=en><head><title>T &amp; U</title><meta charset=utf-8><style>p > a { x: y }</style></head>\n<body class=\"main\">\n<h1 id=top>Head</h1>\n<p class=\"a b\">one <a href=\"/x?a=1&amp;b=2\">link</a>\n<p>two<br>three\n<ul><li>1<li>2<li>3</ul>\n<table><tr><td>a<td>b<tr><td>c<td>d</table>\n<script>if (a < b) { document.write(\"</p>\"); }</script>\n<input type=checkbox checked disabled>\n</body></html>\n"
