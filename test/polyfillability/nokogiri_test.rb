require_relative "check"
require "nokogiri"

check("Nokogiri.uses_gumbo? is a boolean", true) { [true, false].include?(Nokogiri.uses_gumbo?) }
check("Nokogiri::XML::Document is a Node", true) { Nokogiri::XML::Document.ancestors.include?(Nokogiri::XML::Node) }
check("Nokogiri::XML::DocumentFragment is a Node", true) { Nokogiri::XML::DocumentFragment.ancestors.include?(Nokogiri::XML::Node) }
check("Nokogiri::HTML4::Document is an XML Document", true) { Nokogiri::HTML4::Document.ancestors.include?(Nokogiri::XML::Document) }
check("Nokogiri::HTML4::DocumentFragment is an XML DocumentFragment", true) { Nokogiri::HTML4::DocumentFragment.ancestors.include?(Nokogiri::XML::DocumentFragment) }

check_finish
