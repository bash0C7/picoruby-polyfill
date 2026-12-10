module PicorubyPolyfillErrno
  def self.string(value)
    return nil if value.nil?
    return value if String === value
    unless value.respond_to?(:to_str)
      name = if true.equal?(value)
        "true"
      elsif false.equal?(value)
        "false"
      else
        value.class
      end
      raise TypeError, "no implicit conversion of #{name} into String"
    end
    value.to_str
  end
end

class Exception
  alias __exception_initialize initialize
end

class SystemCallError
  alias __system_call_error_initialize initialize

  def initialize(*args)
    if self.class != SystemCallError && self.class.constants.include?(:Errno)
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..2)" if args.size > 2
      message = PicorubyPolyfillErrno.string(args[0])
      func = args[1]
      text = SystemCallError.new(self.class::Errno).message
      text += " @ #{func}" if func && message
      text += " - #{message}" if message
      __exception_initialize(text)
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..3)" if args.empty? || args.size > 3
      __system_call_error_initialize(*args.first(2))
      func = args[2]
      if func && !args[0].nil? && !args[1].nil?
        __exception_initialize("#{SystemCallError.new(args[1]).message} @ #{func} - #{args[0]}")
      end
    end
  end
end
