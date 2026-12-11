LL.const_get(:Driver)
LL.const_get(:DriverConfig)

class LL::DriverConfig
  def terminals_native=(array)
    terminals = {}
    index = 0
    while index < array.size
      token = array[index]
      terminals[token] = index if token.is_a?(Symbol)
      index += 1
    end
    @__ll_terminals = terminals
    nil
  end

  def rules_native=(array)
    @__ll_rules = array.map { |row| row.map { |entry| __ll_int(entry) } }
    nil
  end

  def table_native=(array)
    @__ll_table = array.map { |row| row.map { |entry| __ll_int(entry) } }
    nil
  end

  def actions_native=(array)
    names = []
    arg_amounts = []
    array.each do |row|
      names << row[0]
      arg_amounts << __ll_int(row[1])
    end
    @__ll_action_names = names
    @__ll_action_arg_amounts = arg_amounts
    nil
  end

  private

  def __ll_int(value)
    if value.is_a?(Float)
      if value.nan? || value.infinite? || value >= 9223372036854775808.0 || value <= -9223372036854775808.0
        raise RangeError, "float #{format('%-.10g', value)} out of range of integer"
      end
      value = value.to_i
    elsif !value.is_a?(Integer)
      if value.nil?
        raise TypeError, "no implicit conversion from nil to integer"
      elsif value == true || value == false
        raise TypeError, "no implicit conversion of #{value} into Integer"
      elsif !value.respond_to?(:to_int)
        raise TypeError, "no implicit conversion of #{value.class} into Integer"
      end
      value = value.to_int
    end
    if value > 2147483647
      raise RangeError, "integer #{value} too big to convert to 'int'"
    elsif value < -2147483648
      raise RangeError, "integer #{value} too small to convert to 'int'"
    end
    value
  end
end

class LL::Driver
  def self.new(...)
    config = const_get(:CONFIG)
    driver = super
    driver.instance_variable_set(:@__ll_config, config)
    driver.instance_variable_set(:@__ll_stack, [])
    driver.instance_variable_set(:@__ll_value_stack, [])
    driver
  end

  def parse
    t_eof = -1
    t_rule = 0
    t_terminal = 1
    t_action = 3
    t_star = 4
    t_plus = 5
    t_add_value_stack = 6
    t_append_value_stack = 7
    t_question = 8

    config = @__ll_config
    terminals = config.instance_variable_get(:@__ll_terminals)
    rules = config.instance_variable_get(:@__ll_rules)
    table = config.instance_variable_get(:@__ll_table)
    action_names = config.instance_variable_get(:@__ll_action_names)
    action_arg_amounts = config.instance_variable_get(:@__ll_action_arg_amounts)
    stack = @__ll_stack
    value_stack = @__ll_value_stack

    stack.push(t_eof)
    stack.push(t_eof)
    rules[0].each { |entry| stack.push(entry) }

    each_token do |token|
      type = token[0]
      value = token[1]

      while true
        parser_error(-1, -1, type, value) if stack.empty?

        stack_value = stack.pop
        stack_type = stack.pop
        token_id = 0
        if type.is_a?(Symbol)
          found = terminals[type]
          token_id = found if found
        end

        if stack_type == t_rule || stack_type == t_plus
          production = table[stack_value][token_id]
          if production == t_eof
            parser_error(stack_type, stack_value, type, value)
          else
            if stack_type == t_plus
              stack.push(t_star)
              stack.push(stack_value)
              stack.push(t_append_value_stack)
              stack.push(0)
            end
            rules[production].each { |entry| stack.push(entry) }
          end
        elsif stack_type == t_star
          production = table[stack_value][token_id]
          if production != t_eof
            stack.push(t_star)
            stack.push(stack_value)
            stack.push(t_append_value_stack)
            stack.push(0)
            rules[production].each { |entry| stack.push(entry) }
          end
        elsif stack_type == t_question
          production = table[stack_value][token_id]
          if production == t_eof
            value_stack.push(nil)
          else
            rules[production].each { |entry| stack.push(entry) }
          end
        elsif stack_type == t_add_value_stack
          value_stack.push([])
        elsif stack_type == t_append_value_stack
          last_value = value_stack.pop
          value_stack[-1].push(last_value)
        elsif stack_type == t_terminal
          if stack_value == token_id
            value_stack.push(value)
            break
          else
            parser_error(stack_type, stack_value, type, value)
          end
        elsif stack_type == t_action
          count = action_arg_amounts[stack_value]
          count = value_stack.size if count > value_stack.size
          action_args = []
          while count > 0
            action_args.unshift(value_stack.pop)
            count -= 1
          end
          value_stack.push(send(action_names[stack_value], action_args))
        elsif stack_type == t_eof
          break
        end
      end
      nil
    end

    value_stack.empty? ? nil : value_stack.pop
  end
end
