module PicorubyPolyfillRaise
  BACKTRACE_MESSAGE = "backtrace must be an Array of String or an Array of Thread::Backtrace::Location"

  def self.backtrace_error(trace)
    return nil if String === trace
    return nil if Array === trace && trace.all? { |line| String === line }
    TypeError.new(BACKTRACE_MESSAGE)
  end

  def self.exception_from(args)
    first = args[0]
    if args.size == 1
      return RuntimeError.new(first) if String === first
      return TypeError.new("exception class/object expected") unless first.respond_to?(:exception)
      made = first.exception
    else
      return TypeError.new("exception class/object expected") unless first.respond_to?(:exception)
      made = first.exception(args[1])
    end
    Exception === made ? made : TypeError.new("exception object expected")
  end
end

class Exception
  alias __set_backtrace_of_array set_backtrace

  def set_backtrace(trace)
    return nil if trace.nil?
    error = PicorubyPolyfillRaise.backtrace_error(trace)
    raise error.class, error.message, caller if error
    result = __set_backtrace_of_array(String === trace ? [trace] : trace)
    @__backtrace_given = true
    result
  end

  def instance_variables
    super - [:@__backtrace_given]
  end
end

module Kernel
  alias __raise_without_backtrace raise

  def raise(*args, **opts)
    extra = opts.reject { |name, _| name == :cause }
    args << extra unless extra.empty?
    cause_given = opts.key?(:cause)
    if args.empty?
      exc = if cause_given
        cause_given = false
        ArgumentError.new("only cause is given with no arguments")
      elsif $!
        $!
      else
        RuntimeError.new("")
      end
    elsif args.size > 3
      exc = ArgumentError.new("wrong number of arguments (given #{args.size}, expected 0..3)")
    else
      exc = PicorubyPolyfillRaise.exception_from(args)
      if exc.is_a?(Exception) && args.size == 3 && !args[2].nil?
        error = PicorubyPolyfillRaise.backtrace_error(args[2])
        if error
          exc = error
        else
          exc.set_backtrace(args[2])
        end
      end
    end
    exc.set_backtrace(caller) if exc.backtrace.nil? && !exc.frozen?
    if cause_given
      __raise_without_backtrace(exc, cause: opts[:cause])
    else
      __raise_without_backtrace(exc)
    end
  end

  alias fail raise

  module_function :raise, :fail
end
