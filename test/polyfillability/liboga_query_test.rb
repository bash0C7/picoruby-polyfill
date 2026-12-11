require_relative "liboga_samples"

def query_names(set)
  set.map { |n| n.is_a?(Oga::XML::Element) ? [n.name, n.get("id") || n.get("n")] : n.class.to_s }
end

QX = Oga.parse_xml(SAMPLE_XML)
QH = Oga.parse_html(SAMPLE_HTML)

[
  "//*", "/root", "root/list/i", "//i[@n='2']", "//i[2]", "//i[last()]", "//i[position() > 1]", "//i[position() mod 2 = 1]", "//x:item", "//x:item[@id='b']",
  "//i[text()='b']", "//list/i[1]/following-sibling::i", "//i[3]/preceding-sibling::i", "//i/parent::list", "//i/ancestor::*", "//root/descendant-or-self::i",
  "//@id", "//@n", "//text()", "//comment()", "//processing-instruction()", "//node()", "//i | //empty", "count(//i)", "sum(//i/@n)", "string(//x:item[1])",
  "name(//x:item[1])", "local-name(//x:item[1])", "namespace-uri(//x:item[1])", "concat('a', 'b', 'c')", "contains('abc', 'b')", "starts-with('abc', 'a')",
  "substring('abcdef', 2, 3)", "substring-before('a-b', '-')", "substring-after('a-b', '-')", "string-length('abc')", "normalize-space('  a   b ')",
  "translate('abc', 'ab', 'xy')", "floor(1.5)", "ceiling(1.5)", "round(1.5)", "number('12')", "boolean(//i)", "not(//zzz)", "true()", "false()", "1 + 2 * 3", "7 div 2",
  "7 mod 3", "-3", "//i[@n > 1 and @n < 3]", "//i[@n = 1 or @n = 3]", "//i[not(@n = 2)]", "//x:item[contains(@class, 'k')]", "//*[@id]", "//*[not(*)]",
  "//list[count(i) = 3]", "//i[. = 'c']", "self::node()", "//empty/following::i", "//root/*[2]", "id('a')", "lang('en')"
].each do |expr|
  probe("Oga::XML::Querying#xpath #{expr}") do
    r = QX.xpath(expr)
    r.respond_to?(:each) && !r.is_a?(String) ? query_names(r) : r
  end
end

probe("Oga::XML::Querying#xpath with variables") { query_names(QX.xpath("//i[@n=$n]", { "n" => "2" })) }
probe("Oga::XML::Querying#xpath with namespaces") { query_names(QX.xpath("//y:item", namespaces: { "y" => "urn:x" })) }
probe("Oga::XML::Querying#at_xpath") { n = QX.at_xpath("//i"); [n.name, n.get("n")] }
probe("Oga::XML::Querying#at_xpath no match") { QX.at_xpath("//zzz") }
probe("Oga::XML::Querying#xpath on an element") { QX.at_xpath("//list").xpath("i[2]").map(&:text) }
probe("Oga::XML::Querying#xpath on html") { query_names(QH.xpath("//li")) }
probe("Oga::XML::Querying#xpath html attributes") { QH.xpath("//a/@href").map(&:value) }
probe("Oga::XML::Querying#xpath html table cells") { QH.xpath("//td").map(&:text) }
probe("Oga::XML::Querying#xpath invalid expression") { QX.xpath("//[") }
probe("Oga::XML::Querying#xpath unknown function") { QX.xpath("nope()") }

[
  "i", "list i", "list > i", "i + i", "i ~ i", "i[n]", "i[n='2']", "i[n^='1']", "i[n$='3']", "i[n*='2']", "i[n~='1']", "i[n|='1']", "#top", ".a", ".a.b", "p.a",
  "*", "i:first-child", "i:last-child", "i:nth-child(2)", "i:nth-child(odd)", "i:nth-child(even)", "i:nth-child(2n+1)", "i:nth-child(-n+2)", "i:nth-last-child(1)",
  "i:nth-of-type(2)", "i:nth-last-of-type(2)", "i:first-of-type", "i:last-of-type", "i:only-child", "i:only-of-type", "empty:empty", "i:not([n='1'])", "i:not(:first-child)",
  ":root", "x|item", "*|item", "li, td", "ul li", "ul > li", "table tr td:first-child", "a[href]", "a[href^='/x']", "input[checked]", "[class='main']", "body > *",
  "p + p", "h1 ~ p", "li:nth-child(2n)", "td:nth-child(2)", "tr:nth-child(1) td"
].each do |expr|
  probe("Oga::XML::Querying#css #{expr}") { query_names(QH.css(expr)) }
end

[
  "i", "list > i", "i[n='2']", "i:nth-child(2)", "x|item", "i:last-child", "root > *", "item[id='b']", "i:not(:first-child)"
].each do |expr|
  probe("Oga::XML::Querying#css xml #{expr}") { query_names(QX.css(expr)) }
end

probe("Oga::XML::Querying#at_css") { n = QH.at_css("h1"); [n.name, n.get("id"), n.text] }
probe("Oga::XML::Querying#at_css no match") { QH.at_css("blink") }
probe("Oga::XML::Querying#css on an element") { QH.at_css("ul").css("li").map(&:text) }
probe("Oga::XML::Querying#css invalid expression") { QH.css("a[") }

check_finish
