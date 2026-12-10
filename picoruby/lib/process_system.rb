module PicorubyPolyfillProcess
  SHELL_CHARACTERS = "*?{}[]<>()~&|\\$;'`\"\n#=%"
  SHELL_WORDS = %w[. : break continue eval exec exit export readonly return set shift times trap unset ! case do done elif else esac fi for if in then until while]

  def self.executable?(program)
    if program.include?("/")
      File.file?(program) && File.executable?(program)
    else
      (ENV["PATH"] || "").split(":").any? do |directory|
        candidate = File.join(directory, program)
        File.file?(candidate) && File.executable?(candidate)
      end
    end
  end

  def self.failure_for(program)
    return Errno::ENOENT if program.empty?
    if program.include?("/")
      return Errno::ENOENT unless File.exist?(program)
      Errno::EACCES unless File.file?(program) && File.executable?(program)
    else
      Errno::ENOENT unless executable?(program)
    end
  end

  def self.check(program)
    return if program.nil?
    failure = failure_for(program)
    return unless failure
    `exit 127`
    error = failure.new(program)
    error.set_backtrace(caller)
    raise error
  end

  def self.check_string(command)
    return if command.each_char.any? { |character| SHELL_CHARACTERS.include?(character) }
    program = command.split(" ").first
    check(program || "") unless SHELL_WORDS.include?(program)
  end
end

module Kernel
  private

  def system(*args)
    options = args.last.is_a?(Hash) ? args.pop : {}
    env = args.first.is_a?(Hash) ? args.shift : {}
    command = args.size == 1 && String === args[0] ? args[0] : args.map { |arg| __system_quote(Array === arg ? arg[0] : arg) }.join(" ")
    prefix = ""
    env.each { |name, value| prefix += "export #{name}=#{__system_quote(value)}; " }
    prefix = "cd #{__system_quote(options[:chdir])} && #{prefix}" if options[:chdir]
    redirects = ""
    redirects += " <#{__system_quote(options[:in])}" if options[:in].is_a?(String)
    redirects += " 2>#{__system_quote(options[:err])}" if options[:err].is_a?(String)
    redirects += " 2>&1" if options[:err] == [:child, :out]
    redirects += " >#{__system_quote(options[:out])}" if options[:out].is_a?(String)
    begin
      program = Array === args.first ? args.first.first : args.first
      if args.size == 1 && String === args.first
        PicorubyPolyfillProcess.check_string(command)
      elsif String === program
        PicorubyPolyfillProcess.check(program)
      end
      captured = `#{prefix}#{command}#{redirects}`
    rescue Errno::ENOENT, Errno::EACCES
      raise if options[:exception]
      return nil
    end
    status = $?.exitstatus
    if options[:out].respond_to?(:write)
      options[:out].write(captured)
    else
      print captured
    end
    success = status == 0 ? true : (status == 127 ? nil : false)
    raise RuntimeError, "Command failed with exit #{status}: #{command}" if options[:exception] && success != true
    success
  end

  def __system_quote(text)
    "'" + text.to_s.gsub("'", "'\\\\''") + "'"
  end
end

class IO
  class << self
    alias __popen_command_string popen

    def popen(*args, **opts, &block)
      env = args.first.is_a?(Hash) ? args.shift : {}
      command = args.shift
      if command.is_a?(Array)
        raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if command.empty?
        command = command.dup
        env = env.merge(command.shift) if command.first.is_a?(Hash)
        PicorubyPolyfillProcess.check(command.first) if String === command.first
        command = command.map { |arg| __system_quote(arg) }.join(" ")
      else
        PicorubyPolyfillProcess.check_string(command) if String === command
      end
      prefix = ""
      env.each { |name, value| prefix += "export #{name}=#{__system_quote(value)}; " }
      __popen_command_string(prefix + command, *args, **opts, &block)
    end
  end
end
