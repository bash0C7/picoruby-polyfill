require 'll/setup'

module LLSample
class Parser < LL::Driver
  CONFIG = LL::DriverConfig.new

  CONFIG.terminals = [
    :$EOF,
    :T_NAME,
    :T_NUM,
    :T_COMMA,
    :T_LPAREN,
    :T_RPAREN,
    :T_SEMI,
    :T_BANG,
  ].freeze

  CONFIG.rules = [
    [3, 0, 5, 5, 6, 0],
    [3, 1, 1, 6, 0, 2],
    [3, 2, 1, 1, 1, 7],
    [3, 3, 8, 6, 1, 1],
    [3, 4, 1, 5, 0, 4, 1, 4],
    [3, 5, 4, 7, 6, 0, 1, 2],
    [3, 6, 2, 0],
    [3, 7, 0, 1],
    [3, 8, 0, 3],
    [3, 9, 1, 2, 1, 3],
  ].freeze

  CONFIG.table = [
    [0, 0, 0, 0, 0, 0, 0, 0],
    [-1, 1, -1, -1, -1, -1, -1, 2],
    [-1, 3, -1, -1, -1, -1, -1, -1],
    [-1, -1, -1, -1, 4, -1, -1, -1],
    [6, 6, 5, 6, 6, 6, 6, 6],
    [-1, 7, -1, -1, -1, -1, -1, 7],
    [-1, -1, -1, -1, 8, -1, -1, -1],
    [-1, -1, -1, 9, -1, -1, -1, -1],
  ].freeze

  CONFIG.actions = [
    [:_rule_0, 1],
    [:_rule_1, 2],
    [:_rule_2, 2],
    [:_rule_3, 2],
    [:_rule_4, 3],
    [:_rule_5, 2],
    [:_rule_6, 0],
    [:_rule_7, 1],
    [:_rule_8, 1],
    [:_rule_9, 2],
  ].freeze

  def initialize(tokens, trace = [])
    @tokens = tokens
    @trace = trace
  end

  def each_token
    @tokens.each { |token| yield token }
  end

  def note(name, val)
    @trace << [name, val.dup]
  end

  def _rule_0(val)
     note(:program, val); [:program, val[0]] 
  end

  def _rule_1(val)
     note(:statement, val); [:statement, val[0]] 
  end

  def _rule_2(val)
     note(:bang, val); [:bang, val[1]] 
  end

  def _rule_3(val)
     note(:call, val); [:call, val[0], val[1]] 
  end

  def _rule_4(val)
     note(:arguments, val); val[1] 
  end

  def _rule_5(val)
     note(:list, val); [val[0], val[1]] 
  end

  def _rule_6(val)
     note(:empty_list, val); [] 
  end

  def _rule_7(val)
    val[0]
  end

  def _rule_8(val)
    val[0]
  end

  def _rule_9(val)
    val
  end
end
end
