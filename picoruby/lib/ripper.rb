require "prism"
require "prism/visitor"
require "prism/translation/ripper/shim"

class Ripper
  Version = "0.1.0"

  class << self
    alias lex_state_name_of_prism lex_state_name

    def lex_state_name(state)
      name = lex_state_name_of_prism(state)
      name.empty? ? "NONE" : name
    end

    def dedent_string(string, width)
      new("").__send__(:dedent_string, string, width)
    end

    def slice(src, pattern, n = 0)
      match = token_match(src, pattern)
      match && match.string(n)
    end

    def token_match(src, pattern)
      TokenPattern.compile(pattern).match(src)
    end
  end

  module StartLine
    def initialize(source, filename = "(ripper)", lineno = 1)
      super
      @start_lineno = lineno
    end

    private

    def result
      @result ||= Prism.parse(source, line: @start_lineno, partial_script: true, version: "current", freeze: true, encoding: source.encoding)
    end
  end

  prepend StartLine

  Lexer.class_eval do
    def tokenize(**kw)
      parse(**kw).sort_by(&:pos).map(&:tok)
    end
  end

  Lexer::State.class_eval do
    def ==(other)
      super || to_int == (other.is_a?(Lexer::State) ? other.to_int : other)
    end
  end

  class TokenPattern
    class Error < StandardError
    end

    class CompileError < Error
    end

    class MatchError < Error
    end

    class << self
      alias compile new
    end

    MAP = {}
    seed = ("a".."z").to_a + ("A".."Z").to_a + ("0".."9").to_a
    SCANNER_EVENT_TABLE.each_key do |event|
      raise CompileError, "[RIPPER FATAL] too many system token" if seed.empty?
      MAP[event.to_s.delete_prefix("on_")] = seed.shift
    end

    def initialize(pattern)
      @source = pattern
      @re = compile(pattern)
    end

    def match(str)
      match_list(::Ripper.lex(str))
    end

    def match_list(tokens)
      m = @re.match(map_tokens(tokens))
      m && MatchData.new(tokens, m)
    end

    private

    def compile(pattern)
      if (bad = /[^\w\s$()\[\]{}?*+\.]/.match(pattern))
        raise CompileError, "invalid char in pattern: #{bad[0].inspect}"
      end
      buf = +""
      pattern.scan(/\w+|\$\(|[()\[\]{}?*+\.]/) do |tok|
        case tok
        when /\w/
          buf << map_token(tok)
        when "$("
          buf << "("
        when "("
          buf << "(?:"
        else
          buf << tok
        end
      end
      Regexp.compile(buf)
    rescue RegexpError => e
      raise CompileError, e.message
    end

    def map_tokens(tokens)
      tokens.map { |_, type, _| map_token(type.to_s.delete_prefix("on_")) }.join
    end

    def map_token(tok)
      MAP[tok] or raise CompileError, "unknown token: #{tok}"
    end

    class MatchData
      def initialize(tokens, match)
        @tokens = tokens
        @match = match
      end

      def string(n = 0)
        return nil unless @match
        match(n).join
      end

      private

      def match(n = 0)
        return [] unless @match
        @tokens[@match.begin(n)...@match.end(n)].map { |_, _, str| str }
      end
    end
  end

  classes = [
    Ripper, Lexer, Lexer::State, Lexer::Elem, Filter, SexpBuilder, SexpBuilderPP,
    TokenPattern, TokenPattern::Error, TokenPattern::CompileError, TokenPattern::MatchError, TokenPattern::MatchData
  ]
  classes.map { |klass| [klass, klass.to_s.delete_prefix("Prism::Translation::")] }.each do |klass, name|
    klass.define_singleton_method(:name) { name }
    klass.define_singleton_method(:to_s) { name }
    klass.define_singleton_method(:inspect) { name }
  end
end
