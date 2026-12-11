require_relative "check"
require "stringio"
require "ripper"

def probe(label, &block)
  GC.start
  observe(label, &block)
end

DIR = File.dirname(File.expand_path(__FILE__))

SNIPPETS = [
  "a = 1 + 2",
  "def m(a) nil end",
  "puts 'hello'\nputs \"w\#{1}\"\n",
  "class Foo < Bar\n  attr_reader :x\n  def initialize(x, y = 2, *r, k: 1, **o, &b)\n    @x = x\n  end\nend\n",
  "x = [1, 2.5, 3r, 4i, :sym, %w[a b], %i[c d], {a: 1, 'b' => 2}]",
  "foo.bar(1, 2) { |a, b| a + b }",
  "if a then b elsif c then d else e end",
  "case x\nwhen 1 then :a\nelse :b\nend",
  "begin\n  raise 'x'\nrescue => e\n  p e\nensure\n  1\nend",
  "<<~EOS\n  text\n    more\nEOS\n",
  "a, b = 1, 2",
  "a ||= 1; b &&= 2; c += 3",
  "->(x) { x * 2 }.call(3)",
  "puts [1,2].map do |x| x end",
  "x = y ? 1 : 2",
  "# comment\nfoo # trailing\n=begin\nembdoc\n=end\nbar",
  "/re(g)ex/i =~ s",
  "`ls`; %x(ls)",
  "def self.m = 1",
  "case [1, 2]\nin [a, b]\n  a\nend",
  "while true do break end",
  "alias a b\nundef c",
  "module M; end",
  "foo(*a, **b, &c)",
  "BEGIN { 1 }\nEND { 2 }",
  "x = 'a' 'b'",
  "p(1,\n  2,\n  3)\n",
  "1 +",
  "def (",
  "\"\#@a \#$b\"",
  "obj&.method",
  "a = <<A + <<B\n1\nA\n2\nB\n",
  "def m\n  yield\nend\nreturn\n",
  "foo = *bar",
  "a[1] = 2; a[1] += 3",
  "A::B = 1; ::C",
  "puts(<<-X)\n  hi\n  X\n",
  "for i in 1..3 do end",
  "x = :\"a b\"",
  "?a",
  "__END__",
  "if x\n  1\nend\n\n\n",
  "",
  "   ",
  "\n\n",
  "1 if 2 unless 3",
  "def f(...) = g(...)",
  "[1,2,3].each { puts _1 }",
  "[1].each { puts it }",
  "{a:, b:}",
  "def あ(x) = \"い\#{x}\"",
]

def signature(value)
  case value
  when Array then "[#{value.map { |e| signature(e) }.join(", ")}]"
  when Symbol then ":#{value}"
  else value.inspect
  end
end

def checksum(value)
  h = 0
  signature(value).each_byte { |b| h = (h * 31 + b) % 1000003 }
  h
end

def without_state(tokens)
  tokens.map { |pos, event, tok, _| [pos, event, tok] }
end

SNIPPETS.each_with_index do |src, i|
  probe("Ripper.lex snippet #{i}") { without_state(Ripper.lex(src)) }
  probe("Ripper.tokenize snippet #{i}") { Ripper.tokenize(src) }
  probe("Ripper.sexp snippet #{i}") { signature(Ripper.sexp(src)) }
  probe("Ripper.sexp_raw snippet #{i}") { signature(Ripper.sexp_raw(src)) }
end

FILES = %w[check.rb ripper_test.rb ../../picoruby/lib/strscan.rb ../../picoruby/lib/picoruby_polyfill/enumerable.rb]
FILES.each do |name|
  src = File.read(File.join(DIR, name))
  probe("Ripper.lex file #{File.basename(name)}") { tokens = Ripper.lex(src); [tokens.size, checksum(without_state(tokens))] }
  probe("Ripper.tokenize file #{File.basename(name)}") { tokens = Ripper.tokenize(src); [tokens.size, tokens.join == src, checksum(tokens)] }
  probe("Ripper.sexp file #{File.basename(name)}") { checksum(Ripper.sexp(src)) }
end

probe("Ripper.lex io") { without_state(Ripper.lex(StringIO.new("a = 1\nb = 2\n"))) }
probe("Ripper.lex filename and lineno") { without_state(Ripper.lex("a\nb", "f.rb", 10)) }
probe("Ripper.tokenize io") { Ripper.tokenize(StringIO.new("a = 1\nb = 2\n")) }
probe("Ripper.sexp io") { signature(Ripper.sexp(StringIO.new("a = 1\nb = 2\n"))) }
probe("Ripper.sexp lineno") { signature(Ripper.sexp("a\nb", "f.rb", 10)) }
probe("Ripper.sexp_raw lineno") { signature(Ripper.sexp_raw("a\nb", "f.rb", 10)) }
probe("Ripper.sexp syntax error") { Ripper.sexp("1 +") }
probe("Ripper.sexp_raw syntax error") { Ripper.sexp_raw("1 +") }
probe("Ripper.lex syntax error") { without_state(Ripper.lex("1 +")) }
probe("Ripper.lex raise_errors") do
  Ripper.lex("1 +", raise_errors: true)
rescue SyntaxError => e
  e.class
end
probe("Ripper.sexp raise_errors") do
  Ripper.sexp("1 +", raise_errors: true)
rescue SyntaxError => e
  e.class
end
probe("Ripper.tokenize raise_errors") do
  Ripper.tokenize("1 +", raise_errors: true)
rescue SyntaxError => e
  e.class
end
probe("Ripper.lex raise_errors valid") { without_state(Ripper.lex("1", raise_errors: true)) }

probe("Ripper.parse") { Ripper.parse("a = 1") }
probe("Ripper.lex_state_name") { [0, Ripper::EXPR_BEG, Ripper::EXPR_END | Ripper::EXPR_LABEL, Ripper::EXPR_ARG | Ripper::EXPR_CMDARG, Ripper::EXPR_FNAME | Ripper::EXPR_FITEM].map { |s| Ripper.lex_state_name(s) } }
probe("Ripper.dedent_string") do
  str = +"    text"
  [Ripper.dedent_string(str, 2), str]
end
probe("Ripper.dedent_string tab") do
  str = +"\t\ttext"
  [Ripper.dedent_string(str, 8), str]
end
probe("Ripper.dedent_string none") do
  str = +"text"
  [Ripper.dedent_string(str, 4), str]
end
probe("Ripper.slice") { Ripper.slice("def m(a) nil end", "ident") }
probe("Ripper.slice class") { Ripper.slice("def m(a) nil end", "[ident lparen rparen]+") }
probe("Ripper.slice group") { Ripper.slice("<<EOS\nstring\nEOS", "heredoc_beg nl $(tstring_content*) heredoc_end", 1) }
probe("Ripper.slice nomatch") { Ripper.slice("a = 1", "lbrace") }
probe("Ripper.slice invalid") do
  Ripper.slice("a", "ident !")
rescue Ripper::TokenPattern::CompileError => e
  [e.class, e.message]
end
probe("Ripper.slice unknown") do
  Ripper.slice("a", "nosuchtoken")
rescue Ripper::TokenPattern::CompileError => e
  [e.class, e.message]
end
probe("Ripper.token_match") { m = Ripper.token_match("a = 1", "ident sp op"); [m.class, m.string] }
probe("Ripper::TokenPattern.compile") { Ripper::TokenPattern.compile("ident").class }
probe("Ripper::TokenPattern#match") { Ripper::TokenPattern.compile("int").match("a = 1").string }
probe("Ripper::TokenPattern#match_list") { Ripper::TokenPattern.compile("int").match_list(Ripper.lex("a = 1")).string }
probe("Ripper::TokenPattern::MatchData#string") { Ripper::TokenPattern.compile("$(ident) sp $(op)").match("a = 1").then { |m| [m.string(0), m.string(1), m.string(2)] } }
probe("Ripper::TokenPattern::MAP") { Ripper::TokenPattern::MAP.to_a }
probe("Ripper::TokenPattern::Error") { [Ripper::TokenPattern::Error.superclass, Ripper::TokenPattern::Error.ancestors.first(2)] }
probe("Ripper::TokenPattern::CompileError") { Ripper::TokenPattern::CompileError.superclass }
probe("Ripper::TokenPattern::MatchError") { Ripper::TokenPattern::MatchError.superclass }

probe("Ripper::Version") { Ripper::Version }
probe("Ripper::EVENTS") { [Ripper::EVENTS.size, Ripper::PARSER_EVENTS.size, Ripper::SCANNER_EVENTS.size, Ripper::EVENTS == Ripper::PARSER_EVENTS + Ripper::SCANNER_EVENTS] }
probe("Ripper::PARSER_EVENTS") { Ripper::PARSER_EVENTS }
probe("Ripper::SCANNER_EVENTS") { Ripper::SCANNER_EVENTS }
probe("Ripper::PARSER_EVENT_TABLE") { Ripper::PARSER_EVENT_TABLE.to_a }
probe("Ripper::SCANNER_EVENT_TABLE") { Ripper::SCANNER_EVENT_TABLE.to_a }
%i[NONE BEG END ENDARG ENDFN ARG CMDARG MID FNAME DOT CLASS LABEL LABELED FITEM VALUE BEG_ANY ARG_ANY END_ANY].each { |n| probe("Ripper::EXPR_#{n}") { Ripper.const_get("EXPR_#{n}") } }

probe("Ripper::Lexer#lex") { without_state(Ripper::Lexer.new("a = 1").lex) }
probe("Ripper::Lexer#parse") { Ripper::Lexer.new("a = [1, :b]").parse.map { |e| [e.pos, e.event, e.tok] } }
probe("Ripper::Lexer#scan") { Ripper::Lexer.new("a = [1, :b]").scan.map { |e| [e.pos, e.event, e.tok] } }
probe("Ripper::Lexer#tokenize") { Ripper::Lexer.new("a = 1").tokenize }
probe("Ripper::Lexer#tokenize heredoc") { Ripper::Lexer.new("<<A\nx\nA\ny").tokenize }
probe("Ripper::Lexer::Elem#pos") { Ripper::Lexer.new("a = 1").parse.first.pos }
probe("Ripper::Lexer::Elem#event") { Ripper::Lexer.new("a = 1").parse.first.event }
probe("Ripper::Lexer::Elem#tok") { Ripper::Lexer.new("a = 1").parse.first.tok }
probe("Ripper::Lexer::Elem#message") { Ripper::Lexer.new("a = 1").parse.first.message }
probe("Ripper::Lexer::Elem#pos=") { e = Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", 0); e.pos = [2, 3]; e.pos }
probe("Ripper::Lexer::Elem#tok=") { e = Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", 0); e.tok = "b"; e.tok }
probe("Ripper::Lexer::Elem#message=") { e = Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", 0); e.message = "m"; [e.message, e.to_a.size] }
probe("Ripper::Lexer::Elem#[]") { e = Ripper::Lexer.new("a = 1").parse.first; [e[0], e[:pos], e[1], e[:event], e[2], e[:tok], e[3].class, e[:state].class, e[4], e[:message], e[5]] }
probe("Ripper::Lexer::Elem#to_a") { Ripper::Lexer.new("a = 1").parse.first.to_a.values_at(0, 1, 2) }
probe("Ripper::Lexer::Elem#event=") { e = Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", 0); e.event = :on_kw; e.event }
probe("Ripper::Lexer::Elem#inspect") { Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", Ripper::EXPR_END, "msg").inspect }
probe("Ripper::Lexer::Elem#to_s") { Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", Ripper::EXPR_END).to_s }
probe("Ripper::Lexer::Elem#state=") { e = Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", Ripper::EXPR_END); e.state = Ripper::Lexer::State.new(Ripper::EXPR_BEG); e.state.to_s }
probe("Ripper::Lexer::State#to_s") { s = Ripper::Lexer::State.new(Ripper::EXPR_BEG | Ripper::EXPR_LABEL); [s.to_s, s.inspect, s.to_i, s.to_int] }
probe("Ripper::Lexer::State#[]") { s = Ripper::Lexer::State.new(Ripper::EXPR_END); [s[0], s[:to_int], s[2]] }
probe("Ripper::Lexer::State#|") { s = Ripper::Lexer::State.new(Ripper::EXPR_BEG) | Ripper::EXPR_LABEL; [s.class, s.to_s] }
probe("Ripper::Lexer::State#&") { s = Ripper::Lexer::State.new(Ripper::EXPR_BEG | Ripper::EXPR_LABEL) & Ripper::EXPR_LABEL; [s.class, s.to_s] }
probe("Ripper::Lexer::State#==") { s = Ripper::Lexer::State.new(Ripper::EXPR_END); [s == Ripper::EXPR_END, s == Ripper::EXPR_BEG, s == Ripper::Lexer::State.new(Ripper::EXPR_END)] }
probe("Ripper::Lexer::State#allbits?") { s = Ripper::Lexer::State.new(Ripper::EXPR_BEG | Ripper::EXPR_LABEL); [s.allbits?(Ripper::EXPR_BEG), s.allbits?(Ripper::EXPR_END)] }
probe("Ripper::Lexer::State#anybits?") { s = Ripper::Lexer::State.new(Ripper::EXPR_BEG | Ripper::EXPR_LABEL); [s.anybits?(Ripper::EXPR_BEG | Ripper::EXPR_END), s.anybits?(Ripper::EXPR_END)] }
probe("Ripper::Lexer::State#nobits?") { s = Ripper::Lexer::State.new(Ripper::EXPR_BEG | Ripper::EXPR_LABEL); [s.nobits?(Ripper::EXPR_END), s.nobits?(Ripper::EXPR_BEG)] }
probe("Ripper::Lexer::Elem#pretty_print") { Ripper::Lexer::Elem.new([1, 0], :on_ident, "a", Ripper::EXPR_END, "msg").pretty_inspect }
probe("Ripper::Lexer::State#pretty_print") { Ripper::Lexer::State.new(Ripper::EXPR_BEG | Ripper::EXPR_LABEL).pretty_inspect }
probe("Ripper::Lexer class names") { [Ripper, Ripper::Lexer, Ripper::Lexer::Elem, Ripper::Lexer::State, Ripper::Filter, Ripper::SexpBuilder, Ripper::SexpBuilderPP, Ripper::TokenPattern, Ripper::TokenPattern::CompileError].map { |k| [k.name, k.to_s, k.inspect] } }
probe("Ripper::Lexer::State#to_i") { Ripper::Lexer::State.new(5).to_i }
probe("Ripper::Lexer::State#to_int") { Ripper::Lexer::State.new(5).to_int }
probe("Ripper::Lexer::State#inspect") { Ripper::Lexer::State.new(Ripper::EXPR_ARG).inspect }

probe("Ripper::SexpBuilder") { Ripper::SexpBuilder.new("a = [1, 2]").parse }
probe("Ripper::SexpBuilder#error") { b = Ripper::SexpBuilder.new("1 +"); b.parse; b.error.class }
probe("Ripper::SexpBuilder#error none") { b = Ripper::SexpBuilder.new("1"); b.parse; b.error }
probe("Ripper::SexpBuilderPP") { Ripper::SexpBuilderPP.new("a = [1, 2]").parse }
probe("Ripper::SexpBuilderPP heredoc") { Ripper::SexpBuilderPP.new("<<~A\n  x\n    y\nA\n").parse }

probe("Ripper::Filter") do
  filter = Class.new(Ripper::Filter) do
    def on_default(event, token, data)
      data << [event, token, lineno, column]
    end
  end
  filter.new("a = 1\nb").parse([])
end
probe("Ripper::Filter#filename") do
  filter = Class.new(Ripper::Filter) do
    def on_default(event, token, data)
      data << filename
    end
  end
  filter.new("a", "x.rb", 3).parse([]).uniq
end
probe("Ripper::Filter#lineno") do
  filter = Class.new(Ripper::Filter) do
    def on_default(event, token, data)
      data << [token, lineno]
    end
  end
  filter.new("a\nb", "x.rb", 3).parse([])
end
probe("Ripper::Filter#column") do
  filter = Class.new(Ripper::Filter) do
    def on_default(event, token, data)
      data << [token, column]
    end
  end
  filter.new("ab cd").parse([])
end
probe("Ripper::Filter#state") do
  filter = Class.new(Ripper::Filter) do
    def on_ident(token, data)
      data << state.class
    end
  end
  filter.new("a").parse([])
end
probe("Ripper::Filter#parse") do
  filter = Class.new(Ripper::Filter) do
    def on_ident(token, data)
      data << token
    end
  end
  filter.new("a + b").parse([])
end

class EventLog < Ripper
  attr_reader :log

  def initialize(*)
    super
    @log = []
  end

  def on_int(tok)
    @log << [:int, tok, lineno, column]
    tok
  end

  def on_ident(tok)
    @log << [:ident, tok, lineno, column]
    tok
  end

  def on_binary(left, op, right)
    @log << [:binary, left, op, right]
    [left, op, right]
  end

  def on_assign(target, value)
    @log << [:assign, target, value]
    :assigned
  end

  def on_program(stmts)
    @log << [:program, stmts]
  end
end

probe("Ripper#parse") { o = EventLog.new("a = 1 + 2\nb = 3 # c\n"); [o.parse, o.log] }
probe("Ripper#lineno") { o = EventLog.new("a = 1\n\n  b = 2"); o.parse; o.log.select { |e| e[0] == :int || e[0] == :ident }.map { |e| e[2] } }
probe("Ripper#column") { o = EventLog.new("a = 1\n\n  b = 2"); o.parse; o.log.select { |e| e[0] == :int || e[0] == :ident }.map { |e| e[3] } }
probe("Ripper#filename") { Ripper.new("a", "x.rb").filename }
probe("Ripper#filename default") { Ripper.new("a").filename }
probe("Ripper#error?") { [Ripper.new("1").tap(&:parse).error?, Ripper.new("1 +").tap(&:parse).error?] }
probe("Ripper#end_seen?") { [Ripper.new("1\n__END__\nx").tap(&:parse).end_seen?, Ripper.new("1").tap(&:parse).end_seen?] }
probe("Ripper#encoding") { Ripper.new("a").tap(&:parse).encoding.to_s }
probe("Ripper#parse comments") do
  o = Class.new(Ripper) do
    attr_reader :comments
    def on_comment(tok)
      (@comments ||= []) << [tok, lineno, column]
    end
  end.new("# a\nb # c\n=begin\nd\n=end\n")
  o.parse
  o.comments
end

check_finish
