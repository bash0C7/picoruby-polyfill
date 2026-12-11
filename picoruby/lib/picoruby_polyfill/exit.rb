module PicorubyPolyfillExit
  EXIT = Kernel.instance_method(:exit)
  EXIT_BANG = Kernel.instance_method(:exit!)

  def self.status(value)
    return 0 if true.equal?(value)
    return 1 if false.equal?(value)
    return value if Integer === value
    raise TypeError, "no implicit conversion from nil to integer" if value.nil?
    raise TypeError, "no implicit conversion of #{value.class} into Integer" unless value.respond_to?(:to_int)
    value.to_int
  end

  def self.string(value)
    return value if String === value
    unless value.respond_to?(:to_str)
      name = if value.nil?
        "nil"
      elsif true.equal?(value)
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

  def self.arity(args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)" if args.size > 1
  end

  def self.terminate(status, message)
    EXIT.bind_call(Kernel, status)
  rescue SystemExit => error
    error.__send__(:initialize, error.status, message)
    ::Kernel.raise error
  end
end

class SystemExit
  def initialize(*args)
    first = args[0]
    if true.equal?(first)
      @status = 0
      rest = args[1, args.size - 1]
    elsif false.equal?(first)
      @status = 1
      rest = args[1, args.size - 1]
    elsif Integer === first
      @status = first
      rest = args[1, args.size - 1]
    else
      @status = 0
      rest = args
    end
    raise ArgumentError, "wrong number of arguments (given #{rest.size}, expected 0..1)" if rest.size > 1
    if rest.empty? || rest[0].nil?
      super()
    else
      super(rest[0])
    end
  end

  class << self
    alias __new_without_exit_flag new

    def new(*args)
      return __new_without_exit_flag(*args) unless equal?(SystemExit)
      begin
        PicorubyPolyfillExit::EXIT.bind_call(Kernel, true)
      rescue SystemExit => error
        error.__send__(:initialize, *args)
        error
      end
    end

    alias exception new
  end
end

module Kernel
  def exit(*args)
    PicorubyPolyfillExit.arity(args)
    status = PicorubyPolyfillExit.status(args.empty? ? true : args[0])
    PicorubyPolyfillExit.terminate(status, "exit")
  end

  def exit!(*args)
    PicorubyPolyfillExit.arity(args)
    PicorubyPolyfillExit::EXIT_BANG.bind_call(self, PicorubyPolyfillExit.status(args.empty? ? false : args[0]))
  end

  def abort(*args)
    PicorubyPolyfillExit.arity(args)
    if args.empty?
      error = $!
      $stderr.write(error.full_message) if error
      message = "exit"
    else
      message = PicorubyPolyfillExit.string(args[0])
      $stderr.puts(message)
    end
    PicorubyPolyfillExit.terminate(1, message)
  end

  module_function :exit, :exit!, :abort
end

module Process
  def self.exit(*args)
    Kernel.exit(*args)
  end

  def self.exit!(*args)
    Kernel.exit!(*args)
  end

  def self.abort(*args)
    Kernel.abort(*args)
  end
end
