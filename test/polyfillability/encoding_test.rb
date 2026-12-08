require_relative "check"

def names_of(list)
  list.map { |e| e.name }
end

puts "Encoding.list #{names_of(Encoding.list).join(",")}"
puts "Encoding.name_list #{Encoding.name_list.join(",")}"
puts "Encoding.aliases #{Encoding.aliases.map { |k, v| "#{k}=#{v}" }.join(",")}"

check("Encoding.list size", 103) { Encoding.list.size }
check("Encoding.name_list size", 175) { Encoding.name_list.size }
check("Encoding.aliases size", 71) { Encoding.aliases.size }
check("Encoding.locale_charmap", "UTF-8") { Encoding.locale_charmap }
check("Encoding.default_external", "UTF-8") { Encoding.default_external.name }
check("Encoding.default_external=", ["UTF-8", "US-ASCII"]) do
  before = Encoding.default_external.name
  Encoding.default_external = Encoding::US_ASCII
  after = Encoding.default_external.name
  Encoding.default_external = Encoding::UTF_8
  [before, after]
end
check("Encoding.default_internal", nil) { Encoding.default_internal }
check("Encoding.default_internal=", ["UTF-8", nil]) do
  Encoding.default_internal = Encoding::UTF_8
  set = Encoding.default_internal.name
  Encoding.default_internal = nil
  [set, Encoding.default_internal]
end

check("Encoding.find by name", ["UTF-8", "UTF-8", "Windows-1252", "ASCII-8BIT", "US-ASCII"]) do
  ["utf-8", "UTF-8", "windows-1252", "binary", "ascii"].map { |n| Encoding.find(n).name }
end
check("Encoding.find by alias", ["Windows-1252", "ISO-8859-1", "Windows-31J"]) { ["CP1252", "ISO8859-1", "SJIS"].map { |n| Encoding.find(n).name } }
check("Encoding.find locale and external", ["UTF-8", "UTF-8", "UTF-8", nil]) { ["locale", "external", "filesystem", "internal"].map { |n| e = Encoding.find(n); e && e.name } }
check("Encoding.find with an encoding", "UTF-8") { Encoding.find(Encoding::UTF_8).name }
check_raises("Encoding.find with an unknown name", ArgumentError, "unknown encoding name - nonesuch") { Encoding.find("nonesuch") }

check("Encoding.compatible? ascii and binary", ["UTF-8", "UTF-8", "UTF-8", nil]) do
  [Encoding.compatible?("a", "b".b), Encoding.compatible?("a".b, "é"), Encoding.compatible?("é", "é"), Encoding.compatible?("é", "é".b)].map { |e| e && e.name }
end

check("Encoding::UTF_8 name", "UTF-8") { Encoding::UTF_8.name }
check("Encoding#name", ["Windows-1252", "ISO-2022-JP", "GB18030", "UTF-16LE"]) { [Encoding::Windows_1252, Encoding::ISO_2022_JP, Encoding::GB18030, Encoding::UTF_16LE].map { |e| e.name } }
check("Encoding#names", ["UTF-8", "CP65001", "locale", "external", "filesystem"]) { Encoding::UTF_8.names }
check("Encoding#names of binary", ["ASCII-8BIT", "BINARY"]) { Encoding::BINARY.names }
check("Encoding#dummy?", [true, true, false, false]) { [Encoding::UTF_16, Encoding::ISO_2022_JP, Encoding::UTF_8, Encoding::UTF_16LE].map { |e| e.dummy? } }
check("Encoding#ascii_compatible?", [true, true, false, false, false]) { [Encoding::UTF_8, Encoding::Windows_1252, Encoding::UTF_16LE, Encoding::UTF_32BE, Encoding::UTF_16].map { |e| e.ascii_compatible? } }
check("Encoding#to_s", "UTF-8") { Encoding::UTF_8.to_s }
check("Encoding string encoding", ["UTF-8", "ASCII-8BIT"]) { ["a".encoding.name, "a".b.encoding.name] }

check_finish
