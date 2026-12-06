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
    output = `#{prefix}#{command}#{redirects}; echo "exit:$?"`
    marker = output.rindex("exit:")
    status = output[marker + 5, output.size].to_i
    captured = output[0, marker]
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
