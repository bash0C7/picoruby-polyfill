require_relative "check"

def rx(label, &block)
  observe(label, &block)
end

named = /(?<a>あ)(?<b>x)?(い)/.match("zあいう")
numbered = /(a)(b)?(c)/.match("xacy")
dated = /(?<y>\d+)-(?<m>\d+)/.match("on 2026-12 ok")

rx("MatchData#byteoffset whole") { dated.byteoffset(0) }
rx("MatchData#byteoffset name symbol") { dated.byteoffset(:y) }
rx("MatchData#byteoffset name string") { dated.byteoffset("m") }
rx("MatchData#byteoffset index") { dated.byteoffset(2) }
rx("MatchData#byteoffset float") { dated.byteoffset(1.5) }
rx("MatchData#byteoffset out of range") { dated.byteoffset(3) }
rx("MatchData#byteoffset negative") { dated.byteoffset(-1) }
rx("MatchData#byteoffset unknown name") { dated.byteoffset(:zz) }
rx("MatchData#byteoffset no argument") { dated.byteoffset }
rx("MatchData#byteoffset unmatched group") { numbered.byteoffset(2) }
rx("MatchData#byteoffset multibyte whole") { named.byteoffset(0) }
rx("MatchData#byteoffset multibyte group") { named.byteoffset(:a) }
rx("MatchData#byteoffset unmatched name") { named.byteoffset(:b) }
rx("MatchData#byteoffset unmatched index") { named.byteoffset(2) }
rx("MatchData#byteoffset past the groups") { named.byteoffset(3) }

rx("MatchData#bytebegin whole") { named.bytebegin(0) }
rx("MatchData#bytebegin name") { named.bytebegin(:a) }
rx("MatchData#bytebegin unmatched") { named.bytebegin(:b) }
rx("MatchData#bytebegin out of range") { named.bytebegin(9) }
rx("MatchData#bytebegin unknown name") { named.bytebegin(:zz) }
rx("MatchData#byteend whole") { named.byteend(0) }
rx("MatchData#byteend name string") { named.byteend("a") }
rx("MatchData#byteend unmatched") { named.byteend(:b) }
rx("MatchData#byteend negative") { named.byteend(-1) }

rx("MatchData#match whole") { named.match(0) }
rx("MatchData#match name symbol") { named.match(:a) }
rx("MatchData#match name string") { named.match("a") }
rx("MatchData#match unmatched") { named.match(:b) }
rx("MatchData#match out of range") { named.match(9) }
rx("MatchData#match negative") { named.match(-1) }
rx("MatchData#match unknown name") { named.match(:zz) }
rx("MatchData#match_length whole") { named.match_length(0) }
rx("MatchData#match_length name") { named.match_length(:a) }
rx("MatchData#match_length unmatched") { named.match_length(:b) }
rx("MatchData#match_length out of range") { named.match_length(9) }
rx("MatchData#match_length unknown name") { named.match_length(:zz) }

rx("MatchData#deconstruct named") { named.deconstruct }
rx("MatchData#deconstruct numbered") { numbered.deconstruct }
rx("MatchData#deconstruct no groups") { /a/.match("a").deconstruct }
rx("MatchData#deconstruct_keys nil") { named.deconstruct_keys(nil) }
rx("MatchData#deconstruct_keys one") { named.deconstruct_keys([:a]) }
rx("MatchData#deconstruct_keys two") { named.deconstruct_keys([:a, :b]) }
rx("MatchData#deconstruct_keys unknown") { named.deconstruct_keys([:zz]) }
rx("MatchData#deconstruct_keys more keys than names") { named.deconstruct_keys([:a, :zz, :b]) }
rx("MatchData#deconstruct_keys stops at an unknown") { dated.deconstruct_keys([:y, :zz]) }
rx("MatchData#deconstruct_keys repeated") { named.deconstruct_keys([:a, :a]) }
rx("MatchData#deconstruct_keys empty") { named.deconstruct_keys([]) }
rx("MatchData#deconstruct_keys string key") { named.deconstruct_keys(["a"]) }
rx("MatchData#deconstruct_keys integer") { named.deconstruct_keys(1) }
rx("MatchData#deconstruct_keys hash") { named.deconstruct_keys({}) }
rx("MatchData#deconstruct_keys no argument") { named.deconstruct_keys }
rx("MatchData#deconstruct_keys no names") { numbered.deconstruct_keys(nil) }
rx("MatchData#deconstruct_keys pattern") { case /(?<h>\d+):(?<mi>\d+)/.match("12:34"); in {h:, mi:} then [h, mi] end }
rx("MatchData#deconstruct_keys pattern rest") { case dated; in {y: String => year}; year; end }
rx("MatchData#deconstruct pattern") { case /(\d+):(\d+)/.match("12:34"); in [a, b] then [a, b] end }

rx("MatchData#named_captures default") { named.named_captures }
rx("MatchData#named_captures symbolize_names") { named.named_captures(symbolize_names: true) }
rx("MatchData#named_captures symbolize_names false") { dated.named_captures(symbolize_names: false) }
rx("MatchData#named_captures no names") { numbered.named_captures }

rx("Regexp::FIXEDENCODING value") { Regexp::FIXEDENCODING }
rx("Regexp::NOENCODING value") { Regexp::NOENCODING }
rx("Regexp::TimeoutError ancestors") { Regexp::TimeoutError.ancestors.first(3) }

rx("Regexp.try_convert regexp") { Regexp.try_convert(/a/) }
rx("Regexp.try_convert string") { Regexp.try_convert("a") }
rx("Regexp.try_convert nil") { Regexp.try_convert(nil) }
rx("Regexp.try_convert to_regexp") { o = Object.new; def o.to_regexp; /z/; end; Regexp.try_convert(o) }
rx("Regexp.try_convert to_regexp nil") { o = Object.new; def o.to_regexp; nil; end; Regexp.try_convert(o) }
rx("Regexp.try_convert bad to_regexp") { o = Object.new; def o.to_regexp; 1; end; Regexp.try_convert(o) }

[0, 0.0, -0.5, 1, 1.5, "1", nil, true, false, :a, Float::NAN, Float::INFINITY, 10**30, Rational(1, 2), [1]].each do |value|
  rx("Regexp.timeout= #{value.inspect}") { Regexp.timeout = value; seen = Regexp.timeout; Regexp.timeout = nil; seen }
  rx("Regexp.timeout #{value.inspect}") { Regexp.new("a", timeout: value).timeout }
end
rx("Regexp.timeout default") { Regexp.timeout }
rx("Regexp.timeout= returns the argument") { (Regexp.timeout = 5).class }
rx("Regexp#timeout literal") { /a/.timeout }
rx("Regexp#timeout is not the global one") { Regexp.timeout = 2; seen = /a/.timeout; Regexp.timeout = nil; seen }
rx("Regexp#timeout from a regexp") { Regexp.new(/a/, timeout: 3).timeout }
rx("Regexp#timeout is not inherited") { Regexp.new(Regexp.new("a", timeout: 3)).timeout }
rx("Regexp#timeout dup") { Regexp.new("a", timeout: 3).dup.timeout }
rx("Regexp#timeout still matches") { Regexp.new("a+", timeout: 3) =~ "baa" }

[
  "a+", "(a+)+$", "(a)\\1", "(?<x>a)\\k<x>", "(?<x>a)\\g<x>", "(a)\\g<1>", "(?~abc)", "(a)?(?(1)b|c)",
  "(?>a+)", "(?=a)b", "(?!a)b", "(?<=a)b", "(?<!a)b", "a++", "\\Ga", "a\\Kb", "\\R",
  "a{1,1000}", "(?i)a", "\\h+", "\\p{Alpha}+", "\\b", "^a$", "(a|b)*c", "((a*)*)*", "[a-z]+",
  "(?<=(a))b", "(?=(a))\\1", "(a)(b)\\2", "(?<n>a)|\\k<n>", "[\\1]", "[(?~a]", "\\\\1", "(?:)", "()",
  "\\k", "[a\\]\\1]", "[[:alpha:]\\1]"
].each do |source|
  rx("Regexp.linear_time? #{source}") { Regexp.linear_time?(source) }
end
rx("Regexp.linear_time? regexp") { Regexp.linear_time?(/a+/) }
rx("Regexp.linear_time? regexp with backreference") { Regexp.linear_time?(/(a)\1/i) }
rx("Regexp.linear_time? string options") { Regexp.linear_time?("a", "i") }
rx("Regexp.linear_time? integer options") { Regexp.linear_time?("a", Regexp::IGNORECASE) }
rx("Regexp.linear_time? timeout") { Regexp.linear_time?(/a/, timeout: 1) }
rx("Regexp.linear_time? bad timeout") { Regexp.linear_time?(/a/, timeout: -1) }
rx("Regexp.linear_time? integer") { Regexp.linear_time?(1) }
rx("Regexp.linear_time? nil") { Regexp.linear_time?(nil) }
rx("Regexp.linear_time? bad pattern") { Regexp.linear_time?("(") }
rx("Regexp.linear_time? to_str") { o = Object.new; def o.to_str; "a+"; end; Regexp.linear_time?(o) }

rx("Regexp#~ match") { $_ = "xay"; ~/a/ }
rx("Regexp#~ no match") { $_ = "xyz"; ~/a/ }
rx("Regexp#~ nil") { $_ = nil; ~/a/ }
rx("Regexp#~ not a string") { $_ = 1; ~/a/ }

rx("Regexp#encoding ascii") { /a/.encoding.to_s }
rx("Regexp#encoding multibyte") { /あ/.encoding.to_s }
rx("Regexp#encoding n flag") { /a/n.encoding.to_s }
rx("Regexp#encoding u flag") { /a/u.encoding.to_s }
rx("Regexp#encoding named group") { /(?<a>.)/.encoding.to_s }
rx("Regexp#encoding unicode escape") { Regexp.new("\\u3042").encoding.to_s }
rx("Regexp#encoding binary escape") { Regexp.new("\\xff", Regexp::NOENCODING).encoding.to_s }
rx("Regexp#encoding multibyte class") { /[あ]/.encoding.to_s }
rx("Regexp#encoding union multibyte") { Regexp.union("あ").encoding.to_s }
rx("Regexp#encoding union ascii") { Regexp.union("a").encoding.to_s }
rx("Regexp#fixed_encoding? ascii") { /a/.fixed_encoding? }
rx("Regexp#fixed_encoding? multibyte") { /あ/.fixed_encoding? }
rx("Regexp#fixed_encoding? u flag") { /a/u.fixed_encoding? }
rx("Regexp#fixed_encoding? n flag") { /a/n.fixed_encoding? }
rx("Regexp#fixed_encoding? ignorecase") { Regexp.new("a", Regexp::IGNORECASE).fixed_encoding? }
rx("Regexp#fixed_encoding? unicode escape") { Regexp.new("\\u3042").fixed_encoding? }
rx("Regexp#fixed_encoding? multibyte class") { /[あ]/.fixed_encoding? }

rx("Regexp#options plain") { /a/.options }
rx("Regexp#options u flag") { /a/u.options }
rx("Regexp#options n flag") { /a/n.options }
rx("Regexp#options multibyte") { /あ/.options }
rx("Regexp#options multibyte new") { Regexp.new("あ").options }
rx("Regexp#options integer 16") { Regexp.new("a", 16).options }
rx("Regexp#options integer 32") { Regexp.new("a", 32).options }
rx("Regexp#options integer 7") { Regexp.new("a", 7).options }
rx("Regexp#options string") { Regexp.new("a", "im").options }
rx("Regexp#options true") { Regexp.new("a", true).options }
rx("Regexp#options nil") { Regexp.new("a", nil).options }
rx("Regexp#options FIXEDENCODING") { Regexp.new("a", Regexp::FIXEDENCODING).options }
rx("Regexp#options dup") { /a/u.dup.options }
rx("Regexp#options from regexp") { Regexp.new(/a/u).options }
rx("Regexp#options interpolated") { /#{'a'}/u.options }
rx("Regexp#options bad string") { Regexp.new("a", "z") }
rx("Regexp#options bad string among good") { Regexp.new("a", "iz") }
rx("Regexp#options not a string") { Regexp.new(1) }
rx("Regexp#options nil source") { Regexp.new(nil) }
rx("Regexp#options to_str source") { o = Object.new; def o.to_str; "a"; end; Regexp.new(o, "i").options }
rx("Regexp#options three arguments") { Regexp.new("a", nil, "n") }

rx("Regexp.new source is copied") { x = +"a"; r = Regexp.new(x); x << "b"; r.source }
rx("Regexp.new source from to_str") { o = Object.new; def o.to_str; "ab"; end; Regexp.new(o).source }

rx("Regexp.escape symbol") { Regexp.escape(:"a.b") }
rx("Regexp.escape string") { Regexp.escape("a.b*c[d]\n\t 日本") }
rx("Regexp.quote symbol") { Regexp.quote(:"(a)") }
rx("Regexp.quote string") { Regexp.quote("(a)") }

rx("Regexp#inspect slash") { Regexp.new("a/b").inspect }
rx("Regexp#inspect escaped slash") { Regexp.new("a\\/b").inspect }
rx("Regexp#inspect literal slash") { /a\/b/.inspect }
rx("Regexp#inspect flags") { /a\/b/mix.inspect }
rx("Regexp#inspect n flag") { /a/n.inspect }
rx("Regexp#inspect u flag") { /a/u.inspect }
rx("Regexp#inspect multibyte") { /あ/.inspect }
rx("Regexp#inspect backslash") { Regexp.new("a\\\\/b").inspect }

rx("String#split block") { r = []; "a,b".split(/,/) { |x| r << x }; r }
rx("String#split block returns self") { s = "a,b"; s.split(",") { }.equal?(s) }
rx("String#split block with limit") { r = []; "a,b,c".split(/,/, 2) { |x| r << x }; r }
rx("String#split no block") { "a,b".split(/,/) }
rx("String#split block no match") { r = []; "ab".split(/,/) { |x| r << x }; r }

grapheme = /\X/
representatives = {
  "cr" => "\r", "lf" => "\n", "control" => "\u0001", "zwsp" => "\u200B", "prepend" => "\u0600",
  "extend" => "\u0301", "zwnj" => "\u200C", "modifier" => "\u{1F3FD}", "zwj" => "\u200D", "spacing" => "\u093E",
  "hangul_l" => "\u1100", "hangul_v" => "\u1161", "hangul_t" => "\u11A8", "hangul_lv" => "\uAC00", "hangul_lvt" => "\uAC01",
  "indicator" => "\u{1F1E6}", "pictographic" => "\u{1F600}", "copyright" => "\u00A9", "consonant" => "\u0915",
  "consonant_bengali" => "\u0995", "linker" => "\u094D", "linker_bengali" => "\u09CD", "letter" => "a",
  "hiragana" => "\u3042", "selector" => "\uFE0F", "keycap" => "\u20E3"
}
core = %w[cr lf control prepend extend zwj spacing hangul_l hangul_v hangul_t hangul_lv indicator pictographic consonant linker letter].map { |name| representatives[name] }
all = representatives.values

digest = lambda do |string, state|
  string.scan(grapheme).map(&:size).join(",").each_byte { |byte| state = (state * 131 + byte) % 1_000_000_007 }
  state
end

all.each_with_index do |first, index|
  rx("\\X clusters of three starting with #{representatives.keys[index]}") do
    state = 0
    all.each { |second| all.each { |third| state = digest.call(first + second + third, state) } }
    state
  end
end

core.each_with_index do |first, index|
  rx("\\X clusters of four starting with #{core[index].codepoints.first.to_s(16)}") do
    state = 0
    core.each { |second| core.each { |third| core.each { |fourth| state = digest.call(first + second + third + fourth, state) } } }
    state
  end
end

rx("\\X crlf") { "\r\n".scan(grapheme) }
rx("\\X lf cr") { "\n\r".scan(grapheme) }
rx("\\X prepend") { "\u0600a".scan(grapheme) }
rx("\\X regional indicators") { "\u{1F1E6}\u{1F1E7}\u{1F1E8}".scan(grapheme) }
rx("\\X zwj emoji") { "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}".scan(grapheme) }
rx("\\X hangul") { "\u1100\u1161\u11A8".scan(grapheme) }
rx("\\X skin tone") { "\u{1F44D}\u{1F3FD}".scan(grapheme) }
rx("\\X indic conjunct") { "\u0915\u094D\u0937".scan(grapheme) }
rx("\\X indic conjunct with zwj") { "\u0915\u094D\u200D\u0937".scan(grapheme) }
rx("\\X indic conjunct with extend") { "\u0915\u0301\u094D\u0937".scan(grapheme) }
rx("\\X not a conjunct") { "a\u094D\u0937".scan(grapheme) }
rx("\\X keycap") { "1\uFE0F\u20E3".scan(grapheme) }
rx("\\X tag sequence") { "\u{1F3F4}\u{E0067}\u{E0062}\u{E007F}".scan(grapheme) }
rx("\\X empty") { "".scan(grapheme) }
rx("\\X lone zwj") { "\u200D".scan(grapheme) }
rx("\\X match position") { "a" =~ /\Xb?/ }
rx("\\X plus") { "éa".scan(/\X+/) }
rx("\\X counted") { "abc"[/\X{2}/] }
rx("\\X gsub") { "a\u0301b".gsub(/\X/) { |cluster| "[#{cluster.size}]" } }
rx("\\X split") { "a\u0301b\r\nc".split(/\X/) }
rx("\\X sticky scan") { "ab".scan(/\G(?:(a)|(\X))/) }
rx("\\X ignorecase") { "ab".scan(/\X/i) }
rx("\\X interpolated") { "ab".scan(/#{/\X/}/) }
rx("\\X in a class") { "X"[/[\X]/] }
rx("\\X after an escaped backslash") { "\\X"[/\\X/] }
rx("\\X source") { /a\X/.source }
rx("\\X inspect") { /a\X/.inspect }
rx("\\X to_s") { /a\X/.to_s }
rx("\\X to_s flags") { /a\X/i.to_s }
rx("\\X options") { /a\X/m.options }
rx("\\X equal") { /\X/ == /\X/ }
rx("\\X not equal") { /\X/ == /\Xa/ }
rx("\\X new") { Regexp.new("\\X").source }
rx("\\X new from regexp") { Regexp.new(/a\X/).source }
rx("\\X dup") { /a\X/.dup.source }
rx("\\X names") { /(?<q>\X)/.names }
rx("\\X named") { /(?<q>\X)/.match("e\u0301x")[:q].size }
rx("\\X groups") { /(\X)(\X)/.match("ab").captures }
rx("\\X linear_time?") { Regexp.linear_time?("\\X") }
rx("\\X union") { Regexp.union(/\X/, "a").match?("a") }
rx("String#grapheme_clusters") { "éa\r\n\u{1F1E6}\u{1F1E7}".grapheme_clusters }
rx("String#grapheme_clusters empty") { "".grapheme_clusters }
rx("String#each_grapheme_cluster") { clusters = []; result = "éa".each_grapheme_cluster { |cluster| clusters << cluster }; [clusters, result] }
rx("String#each_grapheme_cluster without a block") { "éa".each_grapheme_cluster.to_a }

check_finish
