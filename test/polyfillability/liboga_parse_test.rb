require_relative "liboga_samples"

def dom(node)
  case node
  when Oga::XML::Document then [:document, node.children.map { |c| dom(c) }]
  when Oga::XML::Element then [:element, node.namespace_name, node.name, node.attributes.map { |a| [a.namespace_name, a.name, a.value] }, node.children.map { |c| dom(c) }]
  when Oga::XML::Text then [:text, node.text]
  when Oga::XML::Cdata then [:cdata, node.text]
  when Oga::XML::Comment then [:comment, node.text]
  when Oga::XML::ProcessingInstruction then [:proc_ins, node.name, node.text]
  when Oga::XML::XmlDeclaration then [:xml_decl, node.version, node.encoding, node.standalone]
  when Oga::XML::Doctype then [:doctype, node.name, node.type, node.public_id, node.system_id, node.inline_rules]
  else [:other, node.class.to_s]
  end
end

probe("Oga.parse_xml document structure") { dom(Oga.parse_xml(SAMPLE_XML)) }
probe("Oga.parse_xml to_xml") { Oga.parse_xml(SAMPLE_XML).to_xml }
probe("Oga.parse_xml inspect") { Oga.parse_xml(SAMPLE_XML).inspect }
probe("Oga.parse_xml children inspect") { Oga.parse_xml(SAMPLE_XML).children.map(&:inspect) }
probe("Oga.parse_xml root element") { d = Oga.parse_xml(SAMPLE_XML); r = d.children.find { |c| c.is_a?(Oga::XML::Element) }; [r.name, r.namespace_name, r.namespace.uri, r.attribute("id").value, r.children.size, r.children.map(&:class)] }
probe("Oga.parse_xml namespaces") { d = Oga.parse_xml(SAMPLE_XML); d.children.find { |c| c.is_a?(Oga::XML::Element) }.available_namespaces.map { |k, v| [k, v.uri] } }
probe("Oga.parse_xml entities in text") { Oga.parse_xml("<a>&lt;&gt;&amp;&quot;&#65;&#x42;</a>").children[0].text }
probe("Oga.parse_xml entities in attributes") { Oga.parse_xml("<a b=\"&lt;&amp;&#65;\"/>").children[0].get("b") }
probe("Oga.parse_xml empty input") { Oga.parse_xml("").children.size }
probe("Oga.parse_xml text only") { dom(Oga.parse_xml("just text")) }
probe("Oga.parse_xml multibyte") { dom(Oga.parse_xml("<あ い=\"う\">え</あ>")) }
probe("Oga.parse_xml unclosed element") { Oga.parse_xml("<a><b>x").to_xml }
probe("Oga.parse_xml strict unclosed element") { Oga.parse_xml("<a><b>x", strict: true).to_xml }
probe("Oga.parse_xml io input") { Oga.parse_xml(StringIO.new(SAMPLE_XML)).to_xml }
probe("Oga.parse_xml node traversal") { d = Oga.parse_xml(SAMPLE_XML); r = []; d.each_node { |n| r << n.class.to_s }; r }
probe("Oga.parse_xml node mutation") { d = Oga.parse_xml("<a><b/></a>"); a = d.children[0]; a.children << Oga::XML::Element.new(name: "c"); a.children[0].set("k", "v"); d.to_xml }
probe("Oga.parse_html document structure") { dom(Oga.parse_html(SAMPLE_HTML)) }
probe("Oga.parse_html to_xml") { Oga.parse_html(SAMPLE_HTML).to_xml }
probe("Oga.parse_html inspect") { Oga.parse_html(SAMPLE_HTML).inspect }
probe("Oga.parse_html void and boolean attributes") { Oga.parse_html("<input type=checkbox checked disabled><br><img src=a.png>").to_xml }
probe("Oga.parse_html script and style") { Oga.parse_html("<script>a<b && c>d</script><style>a>b{}</style>").to_xml }
probe("Oga.parse_html table rows") { Oga.parse_html("<table><tr><td>1<td>2<tr><td>3</table>").to_xml }
probe("Oga.parse_html unclosed list items") { Oga.parse_html("<ul><li>a<li>b<li>c</ul>").to_xml }
probe("Oga.parse_html stray end tags") { Oga.parse_html("<div></span>x</div></p>").to_xml }
probe("Oga.parse_html upper case") { Oga.parse_html("<DIV CLASS=A><P>x</P></DIV>").to_xml }
probe("Oga.parse_html entities") { Oga.parse_html("<p>&nbsp;&copy;&lt;&amp;&#x41;&unknown;</p>").children[0].text }
probe("Oga.parse_html io input") { Oga.parse_html(StringIO.new(SAMPLE_HTML)).to_xml }
probe("Oga.parse_html text") { Oga.parse_html(SAMPLE_HTML).children.find { |c| c.is_a?(Oga::XML::Element) }.text }

class RecordingHandler
  attr_reader :events

  def initialize
    @events = []
  end

  def on_element(namespace, name, attrs = {})
    @events << [:on_element, namespace, name, attrs]
  end

  def after_element(namespace, name)
    @events << [:after_element, namespace, name]
  end

  def on_text(text)
    @events << [:on_text, text]
  end

  def on_cdata(text)
    @events << [:on_cdata, text]
  end

  def on_comment(text)
    @events << [:on_comment, text]
  end

  def on_proc_ins(name, text)
    @events << [:on_proc_ins, name, text]
  end

  def on_doctype(*args)
    @events << [:on_doctype, args.map { |a| a.respond_to?(:to_a) ? a.to_a : a }]
  end

  def on_xml_decl(*args)
    @events << [:on_xml_decl, args.map { |a| a.respond_to?(:to_a) ? a.to_a : a }]
  end
end

probe("Oga.sax_parse_xml events") { h = RecordingHandler.new; Oga.sax_parse_xml(h, SAMPLE_XML); h.events }
probe("Oga.sax_parse_html events") { h = RecordingHandler.new; Oga.sax_parse_html(h, SAMPLE_HTML); h.events }
probe("Oga.sax_parse_html literal elements") { h = RecordingHandler.new; Oga.sax_parse_html(h, "<script>a<b</script><style>c>d</style>"); h.events }
probe("Oga.sax_parse_xml returns") { Oga.sax_parse_xml(RecordingHandler.new, "<a/>") }
probe("Oga.sax_parse_xml handler without callbacks") { Oga.sax_parse_xml(Object.new, "<a>x</a>") }
probe("Oga::XML::SaxParser#parse") { h = RecordingHandler.new; Oga::XML::SaxParser.new(h, "<a b='1'>x</a>").parse; h.events }
probe("Oga::XML::SaxParser#parse strict") { h = RecordingHandler.new; Oga::XML::SaxParser.new(h, "<a><b>", strict: true).parse; h.events }

probe("Oga::XML::PullParser#parse xml") { r = []; Oga::XML::PullParser.new(SAMPLE_XML).parse { |n| r << [n.class.to_s, n.respond_to?(:name) ? n.name : nil, n.respond_to?(:text) ? n.text : nil] }; r }
probe("Oga::XML::PullParser#parse html") { r = []; Oga::XML::PullParser.new(SAMPLE_HTML, html: true).parse { |n| r << [n.class.to_s, n.respond_to?(:name) ? n.name : nil] }; r }
probe("Oga::XML::PullParser#parse nesting and on") { r = []; pp = Oga::XML::PullParser.new("<a><b>x</b><c/></a>"); pp.parse { |n| r << [pp.nesting.dup, pp.node.class.to_s, pp.on(:element, ["a", "b"]) { :hit }] }; r }

[
  "<a>", "<a></b>", "<a b=>", "<a b='c>", "<<>>", "</a>", "</a", "<a/ >", "<!-- x", "<![CDATA[x", "<?pi", "<a b='1' b='2'/>", "<a><b></a></b>", "text <", "<1a/>", "<a></a></a>", "<a b c>", "&", "<a>&bogus;</a>"
].each do |input|
  probe("LL::ParserError #{input.inspect}") { Oga.parse_xml(input, strict: true).to_xml }
  probe("LL::ParserError non strict #{input.inspect}") { Oga.parse_xml(input).to_xml }
  probe("LL::ParserError html #{input.inspect}") { Oga.parse_html(input).to_xml }
end

probe("LL::ParserError class") { begin; Oga.parse_xml("<a b=>", strict: true); rescue LL::ParserError => e; [e.class.to_s, e.class.ancestors.include?(StandardError), e.message]; end }
probe("LL::ParserError raised from xpath") { begin; Oga::XPath::Parser.new("a[").parse; rescue LL::ParserError => e; e.message; end }
probe("LL::ParserError raised from css") { begin; Oga::CSS::Parser.new("a[").parse; rescue LL::ParserError => e; e.message; end }

check_finish
