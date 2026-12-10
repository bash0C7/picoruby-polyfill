module Kernel
  private

  def system(*args)
    options = args.last.is_a?(Hash) ? args.pop : {}
    env = args.first.is_a?(Hash) ? args.shift : {}
    command = args.size == 1 ? args[0] : args.map { |arg| __system_quote(arg) }.join(" ")
    prefix = ""
    env.each { |name, value| prefix += "export #{name}=#{__system_quote(value)}; " }
    prefix = "cd #{__system_quote(options[:chdir])} && #{prefix}" if options[:chdir]
    redirects = ""
    redirects += " <#{__system_quote(options[:in])}" if options[:in].is_a?(String)
    redirects += " 2>#{__system_quote(options[:err])}" if options[:err].is_a?(String)
    redirects += " 2>&1" if options[:err] == [:child, :out]
    redirects += " >#{__system_quote(options[:out])}" if options[:out].is_a?(String)
    captured = `#{prefix}#{command}#{redirects}`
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
        command = command.dup
        env = env.merge(command.shift) if command.first.is_a?(Hash)
        command = command.map { |arg| __system_quote(arg) }.join(" ")
      end
      prefix = ""
      env.each { |name, value| prefix += "export #{name}=#{__system_quote(value)}; " }
      __popen_command_string(prefix + command, *args, **opts, &block)
    end
  end
end
