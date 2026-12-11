require_relative "check"

def u(*codepoints)
  codepoints.pack("U*")
end

CASES = {
  "ascii" => [[0x48, 0x65, 0x6c, 0x6c, 0x6f, 0x2c, 0x20, 0x57, 0x31, 0x32, 0x33], nil],
  "latin precomposed" => [[0xe9], {nfc: [0xe9], nfd: [0x65, 0x301], nfkc: [0xe9], nfkd: [0x65, 0x301]}],
  "latin combining" => [[0x65, 0x301], {nfc: [0xe9], nfd: [0x65, 0x301], nfkc: [0xe9], nfkd: [0x65, 0x301]}],
  "combining reorder" => [[0x61, 0x300, 0x323], {nfc: [0x1ea1, 0x300], nfd: [0x61, 0x323, 0x300], nfkc: [0x1ea1, 0x300], nfkd: [0x61, 0x323, 0x300]}],
  "hangul syllable" => [[0xac01], {nfc: [0xac01], nfd: [0x1100, 0x1161, 0x11a8], nfkc: [0xac01], nfkd: [0x1100, 0x1161, 0x11a8]}],
  "hangul jamo" => [[0x1100, 0x1161, 0x11a8], {nfc: [0xac01], nfd: [0x1100, 0x1161, 0x11a8], nfkc: [0xac01], nfkd: [0x1100, 0x1161, 0x11a8]}],
  "fullwidth and compat" => [[0xff21, 0x2460, 0xfb01, 0xb2], {nfc: [0xff21, 0x2460, 0xfb01, 0xb2], nfd: [0xff21, 0x2460, 0xfb01, 0xb2], nfkc: [0x41, 0x31, 0x66, 0x69, 0x32], nfkd: [0x41, 0x31, 0x66, 0x69, 0x32]}],
  "halfwidth katakana" => [[0xff76, 0xff9e], {nfc: [0xff76, 0xff9e], nfd: [0xff76, 0xff9e], nfkc: [0x30ac], nfkd: [0x30ab, 0x3099]}],
  "katakana voiced" => [[0x30ac], {nfc: [0x30ac], nfd: [0x30ab, 0x3099], nfkc: [0x30ac], nfkd: [0x30ab, 0x3099]}],
  "cjk" => [[0x65e5, 0x672c, 0x8a9e], nil],
  "cjk compatibility ideograph" => [[0xf900], {nfc: [0x8c48], nfd: [0x8c48], nfkc: [0x8c48], nfkd: [0x8c48]}],
  "singleton ohm and angstrom" => [[0x2126, 0x212b], {nfc: [0x3a9, 0xc5], nfd: [0x3a9, 0x41, 0x30a], nfkc: [0x3a9, 0xc5], nfkd: [0x3a9, 0x41, 0x30a]}],
  "emoji" => [[0x1f600, 0x1f468, 0x200d, 0x1f469], nil],
  "empty" => [[], nil]
}

FORMS = [:nfc, :nfd, :nfkc, :nfkd]

CASES.each do |name, (codepoints, expected)|
  FORMS.each do |form|
    want = expected ? expected[form] : codepoints
    check("String#unicode_normalize #{name} #{form}", want) { u(*codepoints).unicode_normalize(form).codepoints }
    check("String#unicode_normalize! #{name} #{form}", want) { u(*codepoints).tap { |s| s.unicode_normalize!(form) }.codepoints }
    check("String#unicode_normalized? #{name} #{form}", codepoints == want) { u(*codepoints).unicode_normalized?(form) }
  end
end

check("String#unicode_normalize defaults to nfc", [0xe9]) { u(0x65, 0x301).unicode_normalize.codepoints }
check("String#unicode_normalize! defaults to nfc", [0xe9]) { u(0x65, 0x301).tap { |s| s.unicode_normalize! }.codepoints }
check("String#unicode_normalized? defaults to nfc", [false, true]) { [u(0x65, 0x301).unicode_normalized?, u(0xe9).unicode_normalized?] }

check("String#unicode_normalize returns a new string", [false, [0x65, 0x301]]) do
  s = u(0x65, 0x301)
  [s.unicode_normalize.equal?(s), s.codepoints]
end
check("String#unicode_normalize of an unchanged string returns a copy", false) do
  s = "abc"
  s.unicode_normalize.equal?(s)
end
check("String#unicode_normalize! returns self", true) do
  s = u(0x65, 0x301)
  s.unicode_normalize!.equal?(s)
end
check("String#unicode_normalize! of an unchanged string returns self", true) do
  s = "abc".dup
  s.unicode_normalize!.equal?(s)
end
check("String#unicode_normalize! replaces the receiver", [0x65, 0x301]) do
  s = u(0xe9)
  s.unicode_normalize!(:nfd)
  s.codepoints
end
check("String#unicode_normalize accepts a frozen string", [0xe9]) { u(0x65, 0x301).freeze.unicode_normalize.codepoints }
check("String#unicode_normalized? accepts a frozen string", true) { u(0xe9).freeze.unicode_normalized? }
check("String#unicode_normalize of a long run", 3000) { (u(0x65, 0x301) * 3000).unicode_normalize.length }
check("String#unicode_normalize of mixed text", [0x63, 0x61, 0x66, 0xe9, 0x20, 0x65e5, 0x672c, 0x20, 0x41, 0x31, 0x20, 0xac01]) do
  u(0x63, 0x61, 0x66, 0x65, 0x301, 0x20, 0x65e5, 0x672c, 0x20, 0xff21, 0xff11, 0x20, 0x1100, 0x1161, 0x11a8).unicode_normalize(:nfkc).codepoints
end

check("String#unicode_normalize addressable component", [0x63, 0x61, 0x66, 0xe9]) do
  bytes = "caf%C3%A9".gsub(/%([0-9A-F]{2})/) { $1.to_i(16).chr }
  bytes.force_encoding(Encoding::UTF_8).unicode_normalize(:nfc).codepoints
end
check("String#unicode_normalize addressable decomposed component", [0x63, 0x61, 0x66, 0xe9]) do
  bytes = "cafe%CC%81".gsub(/%([0-9A-F]{2})/) { $1.to_i(16).chr }
  bytes.force_encoding(Encoding::UTF_8).unicode_normalize(:nfc).codepoints
end
check("String#unicode_normalize addressable ascii component", "a/b?c=d") { "a/b?c=d".unicode_normalize(:nfc) }

check_raises("String#unicode_normalize with an invalid form", ArgumentError, "Invalid normalization form bad.") { "a".unicode_normalize(:bad) }
check_raises("String#unicode_normalize! with an invalid form", ArgumentError, "Invalid normalization form bad.") { "a".dup.unicode_normalize!(:bad) }
check_raises("String#unicode_normalized? with an invalid form", ArgumentError, "Invalid normalization form bad.") { "a".unicode_normalized?(:bad) }
check_raises("String#unicode_normalize with a string form", ArgumentError, "Invalid normalization form nfc.") { "a".unicode_normalize("nfc") }
check_raises("String#unicode_normalize with a nil form", ArgumentError, "Invalid normalization form .") { "a".unicode_normalize(nil) }
check_raises("String#unicode_normalize with too many arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { "a".unicode_normalize(:nfc, :nfd) }
check_raises("String#unicode_normalize! with too many arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { "a".dup.unicode_normalize!(:nfc, :nfd) }
check_raises("String#unicode_normalized? with too many arguments", ArgumentError, "wrong number of arguments (given 2, expected 0..1)") { "a".unicode_normalized?(:nfc, :nfd) }

check_raises("String#unicode_normalize of a binary string", Encoding::CompatibilityError, "Unicode Normalization not appropriate for ASCII-8BIT") { "a".b.unicode_normalize }
check_raises("String#unicode_normalize! of a binary string", Encoding::CompatibilityError, "Unicode Normalization not appropriate for ASCII-8BIT") { "a".b.unicode_normalize! }
check_raises("String#unicode_normalized? of a binary string", Encoding::CompatibilityError, "Unicode Normalization not appropriate for ASCII-8BIT") { "a".b.unicode_normalized? }
check_raises("String#unicode_normalize of a binary string with an invalid form", Encoding::CompatibilityError, "Unicode Normalization not appropriate for ASCII-8BIT") { "a".b.unicode_normalize(:bad) }
check_raises("String#unicode_normalize of a forced binary string", Encoding::CompatibilityError, "Unicode Normalization not appropriate for ASCII-8BIT") { u(0xe9).force_encoding(Encoding::ASCII_8BIT).unicode_normalize }

check_raises("String#unicode_normalize! of a frozen string", FrozenError, "can't modify frozen String: \"abc\"") { "abc".freeze.unicode_normalize! }
check_raises("String#unicode_normalize! of a frozen decomposed string", FrozenError) { u(0x65, 0x301).freeze.unicode_normalize! }
check_raises("String#unicode_normalize! of a frozen string with an invalid form", ArgumentError, "Invalid normalization form bad.") { "a".freeze.unicode_normalize!(:bad) }
check("String#unicode_normalize! leaves a frozen string unchanged", [0x65, 0x301]) do
  s = u(0x65, 0x301).freeze
  begin
    s.unicode_normalize!
  rescue FrozenError
    nil
  end
  s.codepoints
end

check_raises("String#unicode_normalize of an invalid UTF-8 string", ArgumentError, "invalid byte sequence in UTF-8") { "\xff".dup.force_encoding(Encoding::UTF_8).unicode_normalize }
check_raises("String#unicode_normalize! of an invalid UTF-8 string", ArgumentError, "invalid byte sequence in UTF-8") { "\xff".dup.force_encoding(Encoding::UTF_8).unicode_normalize! }
check_raises("String#unicode_normalized? of an invalid UTF-8 string", ArgumentError, "invalid byte sequence in UTF-8") { "\xff".dup.force_encoding(Encoding::UTF_8).unicode_normalized? }
check_raises("String#unicode_normalize of invalid UTF-8 between valid text", ArgumentError, "invalid byte sequence in UTF-8") { "a\xffb".dup.force_encoding(Encoding::UTF_8).unicode_normalize(:nfkd) }
check_raises("String#unicode_normalize of invalid UTF-8 with an invalid form", ArgumentError, "Invalid normalization form bad.") { "\xff".dup.force_encoding(Encoding::UTF_8).unicode_normalize(:bad) }

check("Encoding::UNICODE_VERSION is a version string", true) { /\A\d+\.\d+\.\d+\z/ === Encoding::UNICODE_VERSION }
check("Encoding::UNICODE_VERSION is frozen", true) { Encoding::UNICODE_VERSION.frozen? }
observe("Encoding::UNICODE_VERSION value") { Encoding::UNICODE_VERSION }
check("Encoding::UNICODE_VERSION is listed in Encoding.constants", true) { Encoding.constants.include?(:UNICODE_VERSION) }
check("Encoding::UNICODE_VERSION is a defined constant", true) { Encoding.const_defined?(:UNICODE_VERSION) }
check_raises("Encoding::NO_SUCH_CONSTANT still raises NameError", NameError, "uninitialized constant Encoding::NO_SUCH_CONSTANT") { Encoding::NO_SUCH_CONSTANT }

check_finish
