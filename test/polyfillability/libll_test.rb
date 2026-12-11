require_relative "check"
gem "ruby-ll", "2.1.4" if RUBY_ENGINE == "ruby"
require "ll/setup"
require_relative "libll_fixtures/sample_parser"

EOF_TOKEN = [-1, -1]

def tok(type, value = type.to_s)
  [type, value]
end

def run_sample(tokens)
  trace = []
  result = LLSample::Parser.new(tokens, trace).parse
  [result, trace]
end

def call_tokens(name, numbers = nil)
  tokens = [tok(:T_NAME, name)]
  unless numbers.nil?
    tokens << tok(:T_LPAREN, "(")
    numbers.each_with_index do |number, index|
      tokens << tok(:T_COMMA, ",") if index > 0
      tokens << tok(:T_NUM, number)
    end
    tokens << tok(:T_RPAREN, ")")
  end
  tokens << tok(:T_SEMI, ";")
end

observe("LL::Driver#parse a statement without arguments") do
  run_sample(call_tokens("foo") + [EOF_TOKEN])
end

observe("LL::Driver#parse a statement with an empty argument list") do
  run_sample(call_tokens("foo", []) + [EOF_TOKEN])
end

observe("LL::Driver#parse a statement with one argument") do
  run_sample(call_tokens("foo", [1]) + [EOF_TOKEN])
end

observe("LL::Driver#parse a statement with several arguments") do
  run_sample(call_tokens("foo", [1, 2, 3]) + [EOF_TOKEN])
end

observe("LL::Driver#parse several statements") do
  run_sample(call_tokens("a") + call_tokens("b", [7]) + [tok(:T_BANG, "!"), tok(:T_NAME, "c")] + call_tokens("d", [8, 9]) + [EOF_TOKEN])
end

observe("LL::Driver#parse a bang statement") do
  run_sample([tok(:T_BANG, "!"), tok(:T_NAME, "x"), EOF_TOKEN])
end

observe("LL::Driver#parse passes the values of every step to the callback") do
  trace = []
  LLSample::Parser.new(call_tokens("f", [4, 5]) + [EOF_TOKEN], trace).parse
  trace
end

observe("LL::Driver#parse returns the value of the start rule") do
  run_sample(call_tokens("f") + [EOF_TOKEN])[0]
end

observe("LL::Driver#parse without the end marker") do
  run_sample(call_tokens("foo", [1]))
end

observe("LL::Driver#parse with no tokens") do
  run_sample([])
end

observe("LL::Driver#parse with only the end marker") do
  run_sample([EOF_TOKEN])
end

observe("LL::Driver#parse stops after the end marker") do
  run_sample(call_tokens("foo") + [EOF_TOKEN, tok(:T_NAME, "extra")])
end

observe("LL::Driver#parse reports a token for the + operator") do
  run_sample([tok(:T_NUM, "1"), EOF_TOKEN])
end

observe("LL::Driver#parse reports a token for a rule") do
  run_sample([tok(:T_NAME, "foo"), tok(:T_LPAREN, "("), tok(:T_NAME, "bar"), EOF_TOKEN])
end

observe("LL::Driver#parse reports a terminal that is not the expected one") do
  run_sample([tok(:T_NAME, "foo"), tok(:T_NUM, "1")])
end

observe("LL::Driver#parse reports a missing closing parenthesis") do
  run_sample([tok(:T_NAME, "foo"), tok(:T_LPAREN, "("), tok(:T_NUM, "1"), tok(:T_SEMI, ";"), EOF_TOKEN])
end

observe("LL::Driver#parse reports a missing separator value") do
  run_sample([tok(:T_NAME, "foo"), tok(:T_LPAREN, "("), tok(:T_NUM, "1"), tok(:T_COMMA, ","), tok(:T_RPAREN, ")"), EOF_TOKEN])
end

observe("LL::Driver#parse reports the end of the input inside a statement") do
  run_sample([tok(:T_NAME, "foo"), tok(:T_LPAREN, "("), EOF_TOKEN])
end

observe("LL::Driver#parse reports a token whose type is a String") do
  run_sample([["T_NAME", "foo"], tok(:T_SEMI, ";"), EOF_TOKEN])
end

observe("LL::Driver#parse reports a token whose type is a Symbol that is no terminal") do
  run_sample([[:T_UNKNOWN, "foo"], tok(:T_SEMI, ";"), EOF_TOKEN])
end

observe("LL::Driver#parse leaves its stacks to the next call after an error") do
  parser = LLSample::Parser.new([tok(:T_NAME, "foo"), tok(:T_NUM, "1")], [])
  first = begin
    parser.parse
  rescue LL::ParserError => e
    e.message
  end
  second = begin
    parser.parse
  rescue LL::ParserError => e
    e.message
  end
  [first, second]
end

observe("LL::Driver#parse can be called again on the same parser") do
  parser = LLSample::Parser.new(call_tokens("foo") + [EOF_TOKEN], [])
  [parser.parse, (parser.parse rescue $!.class)]
end

class RaisingSample < LLSample::Parser
  def parser_error(stack_type, stack_value, token_type, token_value)
    raise LL::ParserError, "#{id_to_type(stack_type).inspect} #{stack_value} #{token_type.inspect} #{token_value.inspect} #{id_to_terminal(stack_value).inspect}"
  end
end

observe("LL::Driver#parse calls parser_error with the type, value and token") do
  [
    [tok(:T_NUM, "1"), EOF_TOKEN],
    [tok(:T_NAME, "foo"), tok(:T_NUM, "1")],
    call_tokens("foo") + [EOF_TOKEN, tok(:T_NAME, "extra")],
    [tok(:T_NAME, "foo"), tok(:T_LPAREN, "("), tok(:T_NAME, "bar"), EOF_TOKEN]
  ].map do |tokens|
    begin
      RaisingSample.new(tokens, []).parse
    rescue LL::ParserError => e
      e.message
    end
  end
end

class SuperSample < LLSample::Parser
  def parse
    @trace << :before
    result = super
    @trace << :after
    result
  end
end

observe("LL::Driver#parse can be called through super") do
  trace = []
  result = SuperSample.new(call_tokens("foo", [1]) + [EOF_TOKEN], trace).parse
  [result, trace.first, trace.last]
end

class YieldSample < LLSample::Parser
  def each_token
    @tokens.each do |type, value|
      yield [type, value]
    end
  end
end

observe("LL::Driver#parse takes the tokens each_token yields") do
  YieldSample.new(call_tokens("foo", [1]) + [EOF_TOKEN], []).parse
end

class PrivateEachToken < LLSample::Parser
  private

  def each_token
    @tokens.each { |token| yield token }
  end
end

observe("LL::Driver#parse calls a private each_token") do
  PrivateEachToken.new(call_tokens("foo") + [EOF_TOKEN], []).parse
end

class BreakingEachToken < LLSample::Parser
  def each_token
    @tokens.each { |token| yield token }
    :ignored
  end
end

observe("LL::Driver#parse ignores the value of each_token") do
  BreakingEachToken.new(call_tokens("foo") + [EOF_TOKEN], []).parse
end

class NoEachToken < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF]
  CONFIG.rules = [[3, 0]]
  CONFIG.table = [[0]]
  CONFIG.actions = [[:action, 0]]

  def action(val)
    val
  end
end

observe("LL::Driver#parse without each_token") do
  NoEachToken.new.parse
end

class RaisingEachToken < LLSample::Parser
  def each_token
    yield tok(:T_NAME, "foo")
    raise IOError, "the input broke"
  end
end

observe("LL::Driver#parse lets an exception of each_token through") do
  RaisingEachToken.new([], []).parse
end

class ActionRaises < LLSample::Parser
  def _rule_3(val)
    raise ArgumentError, "bad call #{val.inspect}"
  end
end

observe("LL::Driver#parse lets an exception of a callback through") do
  ActionRaises.new(call_tokens("foo") + [EOF_TOKEN], []).parse
end

class PrivateAction < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A]
  CONFIG.rules = [[3, 0, 1, 1]]
  CONFIG.table = [[0, 0]]
  CONFIG.actions = [[:hidden, 1]]

  def each_token
    yield [:A, "a"]
    yield EOF_TOKEN
  end

  private

  def hidden(val)
    [:hidden, val]
  end
end

observe("LL::Driver#parse calls a private callback") do
  PrivateAction.new.parse
end

class ArityDriver < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A, :B]
  CONFIG.rules = [
    [3, 3, 3, 2, 3, 1, 3, 0, 1, 1]
  ]
  CONFIG.table = [[0, 0, 0]]
  CONFIG.actions = [[:none, 0], [:one, 1], [:many, 5], [:record, 2]]

  def initialize(tokens)
    @tokens = tokens
    @seen = []
  end

  attr_reader :seen

  def each_token
    @tokens.each { |token| yield token }
  end

  def none(val)
    @seen << [:none, val]
    :none_result
  end

  def one(val)
    @seen << [:one, val]
    :one_result
  end

  def many(val)
    @seen << [:many, val]
    :many_result
  end

  def record(val)
    @seen << [:record, val]
    :record_result
  end
end

observe("LL::Driver#parse gives a callback fewer values than its arity when the value stack is short") do
  parser = ArityDriver.new([[:A, "a"], EOF_TOKEN])
  [parser.parse, parser.seen]
end

class EpsilonDriver < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A]
  CONFIG.rules = [[3, 0, 2, 0, 1, 1, 99, 5]]
  CONFIG.table = [[0, 0]]
  CONFIG.actions = [[:keep, 1]]

  def each_token
    yield [:A, "a"]
    yield EOF_TOKEN
  end

  def keep(val)
    val
  end
end

observe("LL::Driver#parse skips an epsilon and an unknown stack type") do
  EpsilonDriver.new.parse
end

class DuplicateExpectsLast < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A, :A, "A", nil, :B]
  CONFIG.rules = [[3, 0, 1, 2]]
  CONFIG.table = [[0, 0, 0, 0, 0, 0]]
  CONFIG.actions = [[:keep, 1]]

  def each_token
    yield [:A, "a"]
    yield EOF_TOKEN
  end

  def keep(val)
    val
  end
end

class DuplicateExpectsFirst < DuplicateExpectsLast
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A, :A, "A", nil, :B]
  CONFIG.rules = [[3, 0, 1, 1]]
  CONFIG.table = [[0, 0, 0, 0, 0, 0]]
  CONFIG.actions = [[:keep, 1]]
end

observe("LL::Driver#parse maps a repeated terminal to its last index") do
  [
    DuplicateExpectsLast.new.parse,
    begin
      DuplicateExpectsFirst.new.parse
    rescue LL::ParserError => e
      e.message
    end
  ]
end

class PlusDriver < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A, :B]
  CONFIG.rules = [
    [3, 0, 5, 1, 6, 0],
    [3, 1, 1, 1],
    [3, 2, 1, 2],
    [3, 3, 1, 1]
  ]
  CONFIG.table = [
    [0, 0, 0],
    [-1, 1, 2]
  ]
  CONFIG.actions = [[:wrap, 1], [:first, 1], [:second, 1], [:third, 1]]

  def initialize(tokens)
    @tokens = tokens
  end

  def each_token
    @tokens.each { |token| yield token }
  end

  def wrap(val)
    [:wrap, val]
  end

  def first(val)
    [:first, val]
  end

  def second(val)
    [:second, val]
  end

  def third(val)
    [:third, val]
  end
end

observe("LL::Driver#parse collects the values of the + and * operators") do
  [
    [[:A, "a"], [:B, "b"], [:A, "c"], EOF_TOKEN],
    [[:B, "b"], EOF_TOKEN],
    [EOF_TOKEN]
  ].map do |tokens|
    begin
      PlusDriver.new(tokens).parse
    rescue LL::ParserError => e
      e.message
    end
  end
end

class FloatRules < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A]
  CONFIG.rules = [[3.9, 0, 1.2, 1]]
  CONFIG.table = [[0.5, 0.5]]
  CONFIG.actions = [[:keep, 1.7]]

  def each_token
    yield [:A, "a"]
    yield EOF_TOKEN
  end

  def keep(val)
    val
  end
end

observe("LL::Driver#parse reads Floats of a configuration as truncated Integers") do
  FloatRules.new.parse
end

class KeywordInitialize < LL::Driver
  CONFIG = LL::DriverConfig.new

  def initialize(first, second = 2, key: 3, &block)
    @values = [first, second, key, block && block.call]
  end

  attr_reader :values
end

observe("LL::Driver.new passes the arguments to initialize") do
  [
    KeywordInitialize.new(1).values,
    KeywordInitialize.new(1, 5, key: 9) { :block }.values
  ]
end

observe("LL::Driver.new returns an instance of the subclass") do
  parser = KeywordInitialize.new(1)
  [parser.class, parser.is_a?(LL::Driver)]
end

class WithoutConfig < LL::Driver
end

observe("LL::Driver.new without CONFIG") do
  WithoutConfig.new
end

observe("LL::Driver.new on LL::Driver itself") do
  LL::Driver.new
end

class InheritedConfig < KeywordInitialize
end

observe("LL::Driver.new takes CONFIG from a superclass") do
  InheritedConfig.new(4).values
end

observe("LL::Driver.new takes CONFIG of the subclass that was instantiated") do
  [KeywordInitialize.new(1).class::CONFIG.equal?(KeywordInitialize::CONFIG), InheritedConfig.new(1).class::CONFIG.equal?(KeywordInitialize::CONFIG)]
end

observe("LL::Driver.new gives each instance its own stacks") do
  tokens = call_tokens("foo") + [EOF_TOKEN]
  first = LLSample::Parser.new([tok(:T_NAME, "foo"), tok(:T_NUM, "1")], [])
  begin
    first.parse
  rescue LL::ParserError
    nil
  end
  second = LLSample::Parser.new(tokens, [])
  second.parse
end

def native_int_cases
  [nil, true, false, "1", :a, [1], Object.new.class, 1, 0, -1, 1.9, -1.9, 2**31 - 1, -2**31, 2**31, -2**31 - 1, 2**40, 1e10, 1e20, -1e20, Float::NAN, Float::INFINITY, -Float::INFINITY]
end

class ToIntValue
  def to_int
    7
  end
end

def native_setter_result(config, setter, entry)
  result = config.send(setter, yield(entry))
  [result, :accepted]
rescue Exception => e
  [e.class, e.message]
end

observe("LL::DriverConfig#terminals_native= returns nil") do
  LL::DriverConfig.new.send(:terminals_native=, [:$EOF, :A])
end

observe("LL::DriverConfig#rules_native= returns nil") do
  LL::DriverConfig.new.send(:rules_native=, [[3, 0]])
end

observe("LL::DriverConfig#table_native= returns nil") do
  LL::DriverConfig.new.send(:table_native=, [[0]])
end

observe("LL::DriverConfig#actions_native= returns nil") do
  LL::DriverConfig.new.send(:actions_native=, [[:a, 1]])
end

observe("LL::DriverConfig#rules_native= converts every entry to an int") do
  native_int_cases.map { |entry| native_setter_result(LL::DriverConfig.new, :rules_native=, entry) { |e| [[e]] } }
end

observe("LL::DriverConfig#table_native= converts every entry to an int") do
  native_int_cases.map { |entry| native_setter_result(LL::DriverConfig.new, :table_native=, entry) { |e| [[e]] } }
end

observe("LL::DriverConfig#actions_native= converts the arity to an int") do
  native_int_cases.map { |entry| native_setter_result(LL::DriverConfig.new, :actions_native=, entry) { |e| [[:name, e]] } }
end

observe("LL::DriverConfig#rules_native= calls to_int of an entry") do
  native_setter_result(LL::DriverConfig.new, :rules_native=, ToIntValue.new) { |e| [[e]] }
end

observe("LL::DriverConfig#terminals_native= is called by terminals=") do
  config = LL::DriverConfig.new
  config.terminals = [:$EOF, :A]
  config.rules = [[3, 0]]
  config.table = [[0, 0]]
  config.actions = [[:keep, 1]]
  [config.terminals, config.rules, config.table, config.actions]
end

class ReplacedRules < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A]
  CONFIG.rules = [[3, 0, 1, 1, 1, 1]]
  CONFIG.table = [[0, 0]]
  CONFIG.actions = [[:keep, 1]]
  CONFIG.rules = [[3, 0, 1, 1]]

  def each_token
    yield [:A, "a"]
    yield [-1, -1]
  end

  def keep(val)
    [:keep, val]
  end
end

observe("LL::DriverConfig#rules_native= is replaced by the next call") do
  ReplacedRules.new.parse
end

class StringActionName < LL::Driver
  CONFIG = LL::DriverConfig.new
  CONFIG.terminals = [:$EOF, :A]
  CONFIG.rules = [[3, 0, 1, 1]]
  CONFIG.table = [[0, 0]]
  CONFIG.actions = [["string_name", 1]]

  def each_token
    yield [:A, "a"]
    yield EOF_TOKEN
  end

  def string_name(val)
    [:string_name, val]
  end
end

observe("LL::DriverConfig#actions_native= takes an action name that is a String") do
  StringActionName.new.parse
end

check_finish
