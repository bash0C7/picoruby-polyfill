require_relative "check"
require "strscan"

check("StringScanner.must_C_version", StringScanner) { StringScanner.must_C_version }
check("StringScanner.must_C_version returns the class", true) { StringScanner.must_C_version.equal?(StringScanner) }
check("StringScanner::Error is a StandardError", [StringScanner::Error, StandardError]) { StringScanner::Error.ancestors.first(2) }
check("StringScanner::Error is ScanError", true) { ScanError.equal?(StringScanner::Error) }
check("StringScanner::Version", "3.1.6") { StringScanner::Version }
check("StringScanner::Id", "$Id$") { StringScanner::Id }
check("StringScanner#string", "abc") { s = StringScanner.new("abc"); s.string }
check("StringScanner#string shares the argument", true) { str = +"abc"; s = StringScanner.new(str); s.string.equal?(str) }
check("StringScanner#string=", ["xyz", 0, nil, "xyz", "x"]) { s = StringScanner.new("abc"); s.scan(/a/); r = (s.string = "xyz"); [r, s.pos, s.matched, s.string, s.scan(/x/)] }
check("StringScanner#string= rejects non strings", "no implicit conversion of Integer into String") { s = StringScanner.new("abc"); begin; s.string = 1; rescue TypeError => e; e.message; end }
check("StringScanner#pos", [0, 4]) { s = StringScanner.new("test string"); a = s.pos; s.scan(/\w+/); [a, s.pos] }
check("StringScanner#pos counts bytes", 3) { s = StringScanner.new("あい"); s.getch; s.pos }
check("StringScanner#pos=", [5, "string"]) { s = StringScanner.new("test string"); s.pos = 5; [s.pos, s.rest] }
check("StringScanner#pos= negative", [8, "ing"]) { s = StringScanner.new("test string"); s.pos = -3; [s.pos, s.rest] }
check("StringScanner#pos= to the end", [3, true]) { s = StringScanner.new("abc"); s.pos = 3; [s.pos, s.eos?] }
check("StringScanner#pos= keeps the last match", ["a", 2]) { s = StringScanner.new("abc"); s.scan(/a/); s.pos = 2; [s.matched, s.pos] }
check("StringScanner#pointer", 4) { s = StringScanner.new("test string"); s.scan(/\w+/); s.pointer }
check("StringScanner#pointer=", [5, "string"]) { s = StringScanner.new("test string"); s.pointer = 5; [s.pointer, s.rest] }
check_raises("StringScanner#pos= out of range", RangeError, "index out of range") { s = StringScanner.new("abc"); s.pos = 4 }
check_raises("StringScanner#pos= out of range negative", RangeError, "index out of range") { s = StringScanner.new("abc"); s.pos = -4 }
check("StringScanner#charpos", [6, 2]) { s = StringScanner.new("あいう"); s.getch; s.getch; [s.pos, s.charpos] }
check("StringScanner#charpos ascii", 3) { s = StringScanner.new("abcd"); s.pos = 3; s.charpos }
check("StringScanner#reset", [true, 0, nil, false]) { s = StringScanner.new("test string"); s.scan(/\w+/); r = s.reset; [r.equal?(s), s.pos, s.matched, s.matched?] }
check("StringScanner#terminate", [true, 11, true, nil]) { s = StringScanner.new("test string"); s.scan(/\w+/); r = s.terminate; [r.equal?(s), s.pos, s.eos?, s.matched] }
check("StringScanner#eos?", [false, true]) { s = StringScanner.new("ab"); a = s.eos?; s.scan(/ab/); [a, s.eos?] }
check("StringScanner#eos? empty string", true) { StringScanner.new("").eos? }
check("StringScanner#rest", "string") { s = StringScanner.new("test string"); s.scan(/test /); s.rest }
check("StringScanner#rest at the end", "") { s = StringScanner.new("abc"); s.terminate; s.rest }
check("StringScanner#rest multibyte", "いう") { s = StringScanner.new("あいう"); s.getch; s.rest }
check("StringScanner#rest?", [true, false]) { s = StringScanner.new("ab"); a = s.rest?; s.terminate; [a, s.rest?] }
check("StringScanner#rest_size", 6) { s = StringScanner.new("test string"); s.scan(/test /); s.rest_size }
check("StringScanner#rest_size multibyte", 6) { s = StringScanner.new("あいう"); s.getch; s.rest_size }
check("StringScanner#rest_size at the end", 0) { s = StringScanner.new("abc"); s.terminate; s.rest_size }
check("StringScanner#scan", ["Fri ", 4, "Dec 12", 10]) { s = StringScanner.new("Fri Dec 12 1975 14:39"); [s.scan(/Fri /), s.pos, s.scan(/(\w+) (\d+)/), s.pos] }
check("StringScanner#scan no match", [nil, 0, nil, false]) { s = StringScanner.new("Fri Dec 12"); [s.scan(/Dec/), s.pos, s.matched, s.matched?] }
check("StringScanner#scan is anchored", [nil, 0]) { s = StringScanner.new("abc"); [s.scan(/b/), s.pos] }
check("StringScanner#scan with string", ["test", 4, nil, " str", "ing"]) { s = StringScanner.new("test string"); [s.scan("test"), s.pos, s.scan("xx"), s.scan(" str"), s.rest] }
check("StringScanner#scan string pattern with regexp meta characters", ["a.", nil, "b"]) { s = StringScanner.new("a.b"); [s.scan("a."), s.scan(".b"), s.scan("b")] }
check("StringScanner#scan empty match", ["", 0, true]) { s = StringScanner.new("abc"); [s.scan(/x*/), s.pos, s.matched?] }
check("StringScanner#scan empty match at the end", ["", true]) { s = StringScanner.new("abc"); s.terminate; [s.scan(/x*/), s.matched?] }
check("StringScanner#scan anchors with backslash A match at the pointer", "b") { s = StringScanner.new("ab"); s.getch; s.scan(/\Ab/) }
check("StringScanner#scan anchors with caret match at the pointer", "b") { s = StringScanner.new("ab"); s.getch; s.scan(/^b/) }
check("StringScanner#scan lookbehind does not see before the pointer", nil) { s = StringScanner.new("ab"); s.getch; s.scan(/(?<=a)b/) }
check("StringScanner#scan multibyte", ["あい", 6, "う ", 10, "abc", true]) { s = StringScanner.new("あいう abc"); [s.scan(/あい/), s.pos, s.scan(/う /), s.pos, s.scan(/\w+/), s.eos?] }
check("StringScanner#scan options", ["ABC", 3]) { s = StringScanner.new("ABC"); [s.scan(/abc/i), s.pos] }
check("StringScanner#scan multiline option", "a\nb") { s = StringScanner.new("a\nb"); s.scan(/a.b/m) }
check("StringScanner#scan dot does not cross a newline", nil) { s = StringScanner.new("a\nb"); s.scan(/a.b/) }
check("StringScanner#scan alternation", "ab") { s = StringScanner.new("ab"); s.scan(/b|ab/) }
check("StringScanner#scan backreference", "abab") { s = StringScanner.new("abab"); s.scan(/(ab)\1/) }
check("StringScanner#scan with Integer", "no implicit conversion of Integer into String") { s = StringScanner.new("abc"); begin; s.scan(1); rescue TypeError => e; e.message; end }
check("StringScanner#scan with nil", "no implicit conversion of nil into String") { s = StringScanner.new("abc"); begin; s.scan(nil); rescue TypeError => e; e.message; end }
check("StringScanner#scan_until", ["Fri Dec 1", 9, nil, 9]) { s = StringScanner.new("Fri Dec 12 1975 14:39"); [s.scan_until(/1/), s.pos, s.scan_until(/XX/), s.pos] }
check("StringScanner#scan_until with string", ["Fri Dec", 7, "Fri ", "Dec"]) { s = StringScanner.new("Fri Dec 12"); [s.scan_until("Dec"), s.pos, s.pre_match, s.matched] }
check("StringScanner#scan_until multibyte", ["あいう", 9, "えお"]) { s = StringScanner.new("あいうえお"); [s.scan_until(/う/), s.pos, s.rest] }
check("StringScanner#scan_until empty match", ["", 0]) { s = StringScanner.new("abc"); [s.scan_until(/x*/), s.pos] }
check("StringScanner#scan_until sets pre_match", ["test ", "str", "ing"]) { s = StringScanner.new("test string"); s.scan_until(/str/); [s.pre_match, s.matched, s.post_match] }
check("StringScanner#skip", [4, 4, nil, 1, 5]) { s = StringScanner.new("test string"); [s.skip(/\w+/), s.pos, s.skip(/\w+/), s.skip(/\s+/), s.pos] }
check("StringScanner#skip multibyte", [3, 3]) { s = StringScanner.new("あい"); [s.skip(/あ/), s.pos] }
check("StringScanner#skip_until", [10, 10, nil]) { s = StringScanner.new("Fri Dec 12 1975 14:39"); [s.skip_until(/12/), s.pos, s.skip_until(/XX/)] }
check("StringScanner#skip_until multibyte", [6, 6]) { s = StringScanner.new("あいう"); [s.skip_until(/い/), s.pos] }
check("StringScanner#match?", [4, 0, nil, nil]) { s = StringScanner.new("test string"); [s.match?(/\w+/), s.pos, s.match?(/\s+/), s.matched] }
check("StringScanner#match? multibyte", [3, 0]) { s = StringScanner.new("あい"); [s.match?(/あ/), s.pos] }
check("StringScanner#check", ["Fri", 0, "Fri", nil]) { s = StringScanner.new("Fri Dec 12"); [s.check(/Fri/), s.pos, s.matched, s.check(/Dec/)] }
check("StringScanner#check_until", ["Fri Dec", 0, "Dec", "Fri ", nil]) { s = StringScanner.new("Fri Dec 12"); [s.check_until(/Dec/), s.pos, s.matched, s.pre_match, s.check_until(/XX/)] }
check("StringScanner#exist?", [3, 0, 2, nil]) { s = StringScanner.new("test string"); [s.exist?(/s/), s.pos, s.exist?(/e/), s.exist?(/XX/)] }
check("StringScanner#exist? multibyte", 6) { s = StringScanner.new("あいう"); s.exist?(/い/) }
check("StringScanner#exist? with string", 8) { s = StringScanner.new("test string"); s.exist?("str") }
check("StringScanner#scan_full", [4, 0, "test", 0, 4, 4, " ", 5, nil]) { s = StringScanner.new("test string"); [s.scan_full(/\w+/, false, false), s.pos, s.scan_full(/\w+/, false, true), s.pos, s.scan_full(/\w+/, true, false), s.pos, s.scan_full(/\s+/, true, true), s.pos, s.scan_full(/XX/, true, true)] }
check("StringScanner#search_full", [3, 0, "tes", 0, 5, 5, "str", 8, nil]) { s = StringScanner.new("test string"); [s.search_full(/s/, false, false), s.pos, s.search_full(/s/, false, true), s.pos, s.search_full(/ /, true, false), s.pos, s.search_full(/r/, true, true), s.pos, s.search_full(/XX/, true, true)] }
check("StringScanner#getch", ["a", 1, "b", nil, nil]) { s = StringScanner.new("ab"); [s.getch, s.pos, s.getch, s.getch, s.matched] }
check("StringScanner#getch multibyte", ["あ", 3, "あ", 3, "a", nil]) { s = StringScanner.new("あa"); [s.getch, s.pos, s.matched, s.matched_size, s.getch, s.getch] }
check("StringScanner#getch sets the match", ["a", "", "bc", "a", 1, []]) { s = StringScanner.new("abc"); s.getch; [s.matched, s.pre_match, s.post_match, s[0], s.size, s.captures] }
check("StringScanner#get_byte", ["a", 1, "b", nil]) { s = StringScanner.new("ab"); [s.get_byte, s.pos, s.get_byte, s.get_byte] }
check("StringScanner#get_byte multibyte", ["\xE3", 1, 1]) { s = StringScanner.new("あ"); [s.get_byte, s.pos, s.matched_size] }
check("StringScanner#peek", ["test", 0, "test string", ""]) { s = StringScanner.new("test string"); [s.peek(4), s.pos, s.peek(100), s.peek(0)] }
check("StringScanner#peek at the end", "") { s = StringScanner.new("abc"); s.terminate; s.peek(3) }
check("StringScanner#peek counts bytes", "あ") { s = StringScanner.new("あいう"); s.peek(3) }
check("StringScanner#peek_byte", [97, nil]) { s = StringScanner.new("ab"); a = s.peek_byte; s.terminate; [a, s.peek_byte] }
check("StringScanner#peek_byte does not advance", 0) { s = StringScanner.new("ab"); s.peek_byte; s.pos }
check("StringScanner#scan_byte", [97, 1, 98, nil]) { s = StringScanner.new("ab"); [s.scan_byte, s.pos, s.scan_byte, s.scan_byte] }
check("StringScanner#scan_byte sets the match", ["a", 1]) { s = StringScanner.new("ab"); s.scan_byte; [s.matched, s.matched_size] }
check("StringScanner#scan_integer", [123, 1, -45, 1, 6, 1, nil, 11]) { s = StringScanner.new("123 -45 +6 abc"); [s.scan_integer, s.skip(/ /), s.scan_integer, s.skip(/ /), s.scan_integer, s.skip(/ /), s.scan_integer, s.pos] }
check("StringScanner#scan_integer base 16", [255, 1, 31, 1, -10, 1, nil]) { s = StringScanner.new("ff 0x1F -0xa zz"); [s.scan_integer(base: 16), s.skip(/ /), s.scan_integer(base: 16), s.skip(/ /), s.scan_integer(base: 16), s.skip(/ /), s.scan_integer(base: 16)] }
check("StringScanner#scan_integer stops at non digits", [12, "abc", "12"]) { s = StringScanner.new("12abc"); [s.scan_integer, s.rest, s.matched] }
check("StringScanner#scan_integer big", 123456789012345678901234567890) { s = StringScanner.new("123456789012345678901234567890"); s.scan_integer }
check("StringScanner#scan_integer base 10 ignores hex", [0, "x10"]) { s = StringScanner.new("0x10"); [s.scan_integer, s.rest] }
check_raises("StringScanner#scan_integer unsupported base", ArgumentError, "Unsupported integer base: 8, expected 10 or 16") { s = StringScanner.new("12"); s.scan_integer(base: 8) }
check("StringScanner#matched", [nil, "test"]) { s = StringScanner.new("test string"); a = s.matched; s.scan(/\w+/); [a, s.matched] }
check("StringScanner#matched after scan_until", " s") { s = StringScanner.new("test string"); s.scan_until(/ s/); s.matched }
check("StringScanner#matched?", [false, true, false]) { s = StringScanner.new("test"); a = s.matched?; s.scan(/t/); b = s.matched?; s.scan(/x/); [a, b, s.matched?] }
check("StringScanner#matched_size", [nil, 4]) { s = StringScanner.new("test string"); a = s.matched_size; s.scan(/\w+/); [a, s.matched_size] }
check("StringScanner#matched_size multibyte", 3) { s = StringScanner.new("あい"); s.scan(/あ/); s.matched_size }
check("StringScanner#pre_match", [nil, "", "test"]) { s = StringScanner.new("test string"); a = s.pre_match; s.scan(/\w+/); b = s.pre_match; s.scan(/\s+/); [a, b, s.pre_match] }
check("StringScanner#pre_match after scan_until", "test ") { s = StringScanner.new("test string"); s.scan_until(/str/); s.pre_match }
check("StringScanner#pre_match multibyte", "あ") { s = StringScanner.new("あいう"); s.scan_until(/い/); s.pre_match }
check("StringScanner#post_match", [nil, " string"]) { s = StringScanner.new("test string"); a = s.post_match; s.scan(/\w+/); [a, s.post_match] }
check("StringScanner#post_match multibyte", "いう") { s = StringScanner.new("あいう"); s.scan(/あ/); s.post_match }
check("StringScanner#[]", ["Fri Dec 12", "Fri", "Dec", "12", nil, "12", "Dec", "Fri Dec 12", nil]) { s = StringScanner.new("Fri Dec 12 1975"); s.scan(/(\w+) (\w+) (\d+)/); [s[0], s[1], s[2], s[3], s[4], s[-1], s[-2], s[-4], s[-5]] }
check("StringScanner#[] without a match", [nil, nil, nil, nil]) { s = StringScanner.new("abc"); [s[0], s[1], s["a"], s[:a]] }
check("StringScanner#[] with names", ["Fri", "Dec", "12", "Fri", "12"]) { s = StringScanner.new("Fri Dec 12"); s.scan(/(?<wday>\w+) (?<month>\w+) (?<day>\d+)/); [s["wday"], s[:month], s["day"], s[1], s[3]] }
check_raises("StringScanner#[] with an unknown name", IndexError, "undefined group name reference: b") { s = StringScanner.new("abc"); s.scan(/(?<a>a)/); s[:b] }
check("StringScanner#[] unmatched optional group", ["b", nil, "b"]) { s = StringScanner.new("b"); s.scan(/(a)?(b)/); [s[0], s[1], s[2]] }
check("StringScanner#[] after scan_until", ["str", "s", "t"]) { s = StringScanner.new("test string"); s.scan_until(/(s)(t)r/); [s[0], s[1], s[2]] }
check("StringScanner#captures", ["Fri", "Dec", "12"]) { s = StringScanner.new("Fri Dec 12"); s.scan(/(\w+) (\w+) (\d+)/); s.captures }
check("StringScanner#captures without groups", []) { s = StringScanner.new("abc"); s.scan(/abc/); s.captures }
check("StringScanner#captures without a match", nil) { s = StringScanner.new("abc"); s.scan(/x/); s.captures }
check("StringScanner#captures unmatched optional group", [nil, "b"]) { s = StringScanner.new("b"); s.scan(/(a)?(b)/); s.captures }
check("StringScanner#size", [nil, 4, nil]) { s = StringScanner.new("Fri Dec 12"); a = s.size; s.scan(/(\w+) (\w+) (\d+)/); b = s.size; s.scan(/x/); [a, b, s.size] }
check("StringScanner#size without groups", 1) { s = StringScanner.new("abc"); s.scan(/abc/); s.size }
check("StringScanner#values_at", [["Fri Dec 12", "12", nil], [], ["Fri", "12"]]) { s = StringScanner.new("Fri Dec 12"); s.scan(/(\w+) (\w+) (\d+)/); [s.values_at(0, -1, 5), s.values_at, s.values_at(1, 3)] }
check("StringScanner#values_at without a match", nil) { s = StringScanner.new("abc"); s.values_at(0, 1) }
check("StringScanner#named_captures", {"wday" => "Fri", "month" => "Dec", "day" => "12"}) { s = StringScanner.new("Fri Dec 12"); s.scan(/(?<wday>\w+) (?<month>\w+) (?<day>\d+)/); s.named_captures }
check("StringScanner#named_captures without names", {}) { s = StringScanner.new("Fri Dec 12"); s.scan(/(\w+) (\w+)/); s.named_captures }
check("StringScanner#named_captures without a match", {}) { s = StringScanner.new("abc"); s.scan(/x/); s.named_captures }
check("StringScanner#named_captures unmatched optional group", {"a" => nil, "b" => "b"}) { s = StringScanner.new("b"); s.scan(/(?<a>a)?(?<b>b)/); s.named_captures }
check("StringScanner#unscan", [true, 0, nil, false]) { s = StringScanner.new("test string"); s.scan(/\w+/); r = s.unscan; [r.equal?(s), s.pos, s.matched, s.matched?] }
check("StringScanner#unscan after scan_until", 2) { s = StringScanner.new("test string"); s.scan(/te/); s.scan_until(/ s/); s.unscan; s.pos }
check("StringScanner#unscan after getch", 0) { s = StringScanner.new("あい"); s.getch; s.unscan; s.pos }
check_raises("StringScanner#unscan without a match", StringScanner::Error, "unscan failed: previous match record not exist") { s = StringScanner.new("abc"); s.unscan }
check_raises("StringScanner#unscan after a failed scan", StringScanner::Error, "unscan failed: previous match record not exist") { s = StringScanner.new("abc"); s.scan(/a/); s.scan(/x/); s.unscan }
check("StringScanner#unscan after check", 0) { s = StringScanner.new("abc"); s.check(/a/); s.unscan; s.pos }
check("StringScanner#concat", [true, "abcd", false, "cd"]) { s = StringScanner.new(+"ab"); s.scan(/ab/); r = s.concat("cd"); [r.equal?(s), s.string, s.eos?, s.scan(/cd/)] }
check("StringScanner#<<", [true, "abcd", "cd", "c"]) { s = StringScanner.new(+"ab"); s.scan(/ab/); r = (s << "cd"); [r.equal?(s), s.string, s.rest, s.scan(/c/)] }
check("StringScanner#concat mutates the shared string", "abc") { str = +"ab"; s = StringScanner.new(str); s << "c"; str }
check("StringScanner#beginning_of_line?", [true, false, true]) { s = StringScanner.new("ab\ncd"); a = s.beginning_of_line?; s.getch; b = s.beginning_of_line?; s.scan(/b\n/); [a, b, s.beginning_of_line?] }
check("StringScanner#bol?", [true, false, true]) { s = StringScanner.new("ab\ncd"); a = s.bol?; s.getch; b = s.bol?; s.scan(/b\n/); [a, b, s.bol?] }
check("StringScanner#beginning_of_line? at the end", true) { s = StringScanner.new("ab\n"); s.terminate; s.beginning_of_line? }
check("StringScanner#beginning_of_line? empty string", true) { StringScanner.new("").beginning_of_line? }
check("StringScanner#fixed_anchor?", [false, true, false]) { [StringScanner.new("a").fixed_anchor?, StringScanner.new("a", fixed_anchor: true).fixed_anchor?, StringScanner.new("a", fixed_anchor: false).fixed_anchor?] }
check("StringScanner#fixed_anchor? scan caret matches only at line starts", nil) { s = StringScanner.new("ab", fixed_anchor: true); s.getch; s.scan(/^b/) }
check("StringScanner#fixed_anchor? scan backslash A matches only at the string start", [nil, 1]) { s = StringScanner.new("ab", fixed_anchor: true); s.getch; [s.scan(/\Ab/), s.pos] }
check("StringScanner#fixed_anchor? scan lookbehind sees before the pointer", "b") { s = StringScanner.new("ab", fixed_anchor: true); s.getch; s.scan(/(?<=a)b/) }
check("StringScanner#fixed_anchor? caret after newline", "b") { s = StringScanner.new("a\nb", fixed_anchor: true); s.scan(/a\n/); s.scan(/^b/) }
check("StringScanner#fixed_anchor? scan is still anchored", [nil, 0, "a", 1]) { s = StringScanner.new("abc", fixed_anchor: true); [s.scan(/b/), s.pos, s.scan(/a/), s.pos] }
check("StringScanner#fixed_anchor? scan_until multibyte", ["いう", 9, "あい", ""]) { s = StringScanner.new("あいう", fixed_anchor: true); s.getch; [s.scan_until(/う/), s.pos, s.pre_match, s.post_match] }
check("StringScanner#fixed_anchor? pre_match", ["ab ", "d"]) { s = StringScanner.new("ab cd", fixed_anchor: true); s.scan(/ab /); s.scan(/c/); [s.pre_match, s.post_match] }
check("StringScanner#inspect", ["#<StringScanner 0/11 @ \"test ...\">", "#<StringScanner 4/11 \"test\" @ \" stri...\">", "#<StringScanner fin>"]) { s = StringScanner.new("test string"); a = s.inspect; s.scan(/\w+/); b = s.inspect; s.terminate; [a, b, s.inspect] }
check("StringScanner#inspect short", ["#<StringScanner 0/3 @ \"abc\">", "#<StringScanner 1/3 \"a\" @ \"bc\">"]) { s = StringScanner.new("abc"); a = s.inspect; s.getch; [a, s.inspect] }
check("StringScanner#inspect long before", "#<StringScanner 15/30 \"...aaaaa\" @ \"aaaaa...\">") { s = StringScanner.new("a" * 30); s.pos = 15; s.inspect }
check("StringScanner#inspect multibyte", ["#<StringScanner 0/9 @ \"\\xE3\\x81\\x82\\xE3\\x81...\">", "#<StringScanner 3/9 \"\\xE3\\x81\\x82\" @ \"\\xE3\\x81\\x84\\xE3\\x81...\">"]) { s = StringScanner.new("あいう"); a = s.inspect; s.getch; [a, s.inspect] }
check("StringScanner#inspect with quotes", "#<StringScanner 1/4 \"a\" @ \"\\\"b\\n\">") { s = StringScanner.new("a\"b\n"); s.getch; s.inspect }
check("StringScanner#inspect empty", "#<StringScanner fin>") { StringScanner.new("").inspect }
check("StringScanner#scan across successive tokens", ["foo", "=", "12", "+", "bar"]) { s = StringScanner.new("foo = 12 + bar"); t = []; until s.eos?; s.skip(/\s+/); t << (s.scan(/\d+/) || s.scan(/\w+/) || s.getch); end; t }
check("StringScanner#scan reports the first successful alternative", ["a", nil, ["a", nil]]) { s = StringScanner.new("ab"); s.scan(/(a)|(b)/); [s[1], s[2], s.captures] }
check("StringScanner#scan after string= with multibyte", ["あ", 3]) { s = StringScanner.new("a"); s.string = "あい"; [s.scan(/あ/), s.pos] }
check("StringScanner#scan_until after dup", [1, 2]) { s = StringScanner.new("abcd"); s.scan(/a/); d = s.dup; d.scan(/b/); [s.pos, d.pos] }
check("StringScanner#scan extended regexp", "a b") { s = StringScanner.new("a b"); s.scan(/a\ b # comment/x) }
check("StringScanner#scan dollar", ["ab", 2]) { s = StringScanner.new("ab\ncd"); [s.scan(/\w+$/), s.pos] }
check("StringScanner#scan backslash z", [nil, "ab"]) { s = StringScanner.new("ab"); [s.scan(/a\z/), s.scan(/ab\z/)] }
check("StringScanner#scan word boundary at the pointer", "b") { s = StringScanner.new("ab"); s.getch; s.scan(/\bb/) }
check("StringScanner#scan named groups in alternation", [nil, "12", {"x" => nil, "y" => "12"}]) { s = StringScanner.new("12"); s.scan(/(?<x>a)|(?<y>\d+)/); [s[:x], s[:y], s.named_captures] }
check("StringScanner#scan_until with captures", ["key", "value", "", "key: value"]) { s = StringScanner.new("key: value"); s.scan_until(/(?<k>\w+): (?<v>\w+)/); [s[:k], s[:v], s.pre_match, s.matched] }
check("StringScanner#scan_until lookbehind", "ab") { s = StringScanner.new("ab"); s.scan_until(/(?<=a)b/) }
check("StringScanner#scan_until after pointer move keeps pre_match from the string start", ["abcab", "c", ""]) { s = StringScanner.new("abcabc"); s.scan(/abc/); s.scan_until(/c/); [s.pre_match, s.matched, s.post_match] }
check("StringScanner#scan_until fixed_anchor lookbehind", "ab") { s = StringScanner.new("abcabc", fixed_anchor: true); s.scan(/abc/); s.scan_until(/(?<=a)b/) }
check("StringScanner#scan large string", [2000, true]) { s = StringScanner.new("word " * 2000); n = 0; n += 1 while s.scan(/\w+ /); [n, s.eos?] }
check("StringScanner#scan extended regexp with trailing newline", "ab") { s = StringScanner.new("ab"); s.scan(Regexp.new("a # first\nb # second\n", Regexp::EXTENDED)) }

check_finish
