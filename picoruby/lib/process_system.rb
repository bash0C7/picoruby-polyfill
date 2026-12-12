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

  def self.plain_string?(command)
    return false if command.each_char.any? { |character| SHELL_CHARACTERS.include?(character) }
    !SHELL_WORDS.include?(command.split(" ").first)
  end

  def self.check_string(command)
    check(command.split(" ").first || "") if plain_string?(command)
  end

  def self.env_prefix(env)
    prefix = ""
    env.each do |name, value|
      prefix += value.nil? ? "unset #{name}; " : "export #{name}=#{__system_quote(value)}; "
    end
    prefix
  end

  def self.command_line(args)
    return args[0] if args.size == 1 && String === args[0]
    args.map { |arg| __system_quote(Array === arg ? arg[0] : arg) }.join(" ")
  end

  def self.pgroup(value)
    return nil if value.nil? || value == false
    return 0 if value == true
    raise TypeError, "no implicit conversion of #{value.class} into Integer" unless Integer === value
    raise ArgumentError, "negative process group ID : #{value}" if value < 0
    value
  end

  def self.stream_index(key)
    case key
    when :in, 0 then 0
    when :out, 1 then 1
    when :err, 2 then 2
    else
      raise ArgumentError, "unsupported spawn redirect: #{key.inspect}" unless key.respond_to?(:fileno) && (0..2).include?(key.fileno)
      key.fileno
    end
  end

  def self.source(stream, value, opened)
    case value
    when Integer then value
    when :in, :out, :err then stream_index(value)
    when String
      file = File.open(value, stream == 0 ? "r" : "w")
      opened << file
      file.fileno
    when Array
      raise ArgumentError, "unsupported spawn redirect: #{value.inspect}" unless String === value[0]
      file = File.open(*value)
      opened << file
      file.fileno
    else
      raise ArgumentError, "unsupported spawn redirect: #{value.inspect}" unless value.respond_to?(:fileno)
      PicorubyPolyfillCoio.set_nonblock(value, false) if IO === value
      value.fileno
    end
  end

  def self.redirects(options, opened)
    fds = [0, 1, 2]
    children = []
    options.each do |key, value|
      next if key == :chdir || key == :pgroup
      raise ArgumentError, "unsupported spawn option: #{key.inspect}" if key.is_a?(Symbol) && ![:in, :out, :err].include?(key)
      (Array === key ? key : [key]).each do |one|
        stream = stream_index(one)
        if Array === value && value[0] == :child
          children << [stream, stream_index(value[1])]
        else
          fds[stream] = source(stream, value, opened)
        end
      end
    end
    children.each { |stream, target| fds[stream] = fds[target] }
    fds
  end

  def self.spawn(*args)
    options = args.last.is_a?(Hash) ? args.pop : {}
    env = args.first.is_a?(Hash) ? args.shift : {}
    raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if args.empty?
    command = command_line(args)
    string = args.size == 1 && String === args[0]
    program = Array === args.first ? args.first.first : args.first
    if string
      check_string(command)
    elsif String === program
      check(program)
    end
    directory = options[:chdir]
    raise Errno::ENOENT, directory.to_s if directory && !File.directory?(directory)
    group = pgroup(options[:pgroup])
    opened = []
    begin
      fds = redirects(options, opened)
      merged = fds[1] > 2 && fds[1] == fds[2]
      fds[2] = 2 if merged
      shell = merged ? "exec 2>&1; " : ""
      shell += env_prefix(env)
      shell += "cd #{__system_quote(directory)} || exit 1; " if directory
      shell += "exec " if !string || plain_string?(command)
      PosixNative.spawn(shell + command, fds[0], fds[1], fds[2], group)
    ensure
      opened.each(&:close)
    end
  end
end

module Kernel
  private

  def system(*args)
    options = args.last.is_a?(Hash) ? args.pop : {}
    env = args.first.is_a?(Hash) ? args.shift : {}
    command = PicorubyPolyfillProcess.command_line(args)
    prefix = PicorubyPolyfillProcess.env_prefix(env)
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
    alias __popen_without_tick _popen

    def _popen(*args, **opts)
      io = __popen_without_tick(*args, **opts)
      PosixNative.resume_tick if io.nil?
      io
    end

    def popen(*args, **opts, &block)
      env = args.first.is_a?(Hash) ? args.shift : {}
      command = args.shift
      if command.is_a?(Array)
        raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if command.empty?
        command = command.dup
        env = env.merge(command.shift) if command.first.is_a?(Hash)
        PicorubyPolyfillProcess.check(command.first) if String === command.first
        command = command.map { |arg| __system_quote(arg) }.join(" ")
      elsif command != "-"
        PicorubyPolyfillProcess.check_string(command) if String === command
      end
      prefix = command == "-" ? "" : PicorubyPolyfillProcess.env_prefix(env)
      args[0] = PicorubyPolyfillOpenFlags.to_mruby(args[0]) unless args.empty?
      unless block
        io = __popen_command_string(prefix + command, *args, **opts)
        PicorubyPolyfillCoio.set_nonblock(io, true) if io
        return io
      end
      __popen_command_string(prefix + command, *args, **opts) do |io|
        PicorubyPolyfillCoio.set_nonblock(io, true) if io
        block.call(io)
      end
    end
  end
end

module Kernel
  module_function

  def spawn(*args)
    Process.spawn(*args)
  end
end

module Process
  class Waiter < Thread
    def initialize(pid, &block)
      @pid = pid
      super(&block)
    end

    def pid
      @pid
    end
  end

  class << self
    alias __exec_without_env exec

    def exec(*args)
      env = args.first.is_a?(Hash) ? args.shift : {}
      env.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
      PosixNative.stop_tick
      begin
        __exec_without_env(*args)
      rescue Exception
        PosixNative.resume_tick
        raise
      end
    end

    alias __fork_without_tick __fork

    def __fork
      pid = __fork_without_tick
      PosixNative.resume_tick if pid == 0
      pid
    end

    def wait(pid = -1, flags = 0)
      waitpid(pid, flags)
    end

    def wait2(pid = -1, flags = 0)
      waitpid2(pid, flags)
    end

    def spawn(*args)
      PicorubyPolyfillProcess.spawn(*args)
    end

    def setpgid(pid, pgid)
      PosixNative.setpgid(pid, pgid)
    end

    def getpgid(pid)
      PosixNative.getpgid(pid)
    end

    def getpgrp
      PosixNative.getpgrp
    end

    def detach(pid)
      Waiter.new(pid) do
        result = nil
        begin
          loop do
            result = waitpid2(pid, WNOHANG)
            break if result
            sleep 0.005
          end
        rescue Errno::ECHILD
        end
        result && result[1]
      end
    end
  end
end
