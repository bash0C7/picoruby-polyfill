module PicorubyPolyfillBacktrace
  def self.format(line)
    return line unless String === line
    return line if line.start_with?("(unknown):")
    if (match = /\A(.+?:\d+):in ([^'`].*)\z/.match(line))
      "#{match[1]}:in '#{match[2]}'"
    elsif /\A.+:\d+\z/.match?(line)
      "#{line}:in '<main>'"
    else
      line
    end
  end

  def self.format_all(lines)
    lines && lines.map { |line| format(line) }
  end

  def self.select(lines, args)
    if args.empty?
      start = 1
      length = nil
    elsif Range === args[0]
      return lines[args[0]]
    else
      start = args[0]
      length = args[1]
    end
    raise ArgumentError, "negative level (#{start})" if start < 0
    return nil if start > lines.size
    length.nil? ? lines[start..] : lines[start, length]
  end
end

module Kernel
  alias __caller_without_format caller

  def caller(*args)
    lines = PicorubyPolyfillBacktrace.format_all(__caller_without_format(1))
    PicorubyPolyfillBacktrace.select(lines, args)
  end

  module_function :caller
end

class Exception
  alias __backtrace_without_format backtrace

  def backtrace
    lines = __backtrace_without_format
    return lines if @__backtrace_given
    PicorubyPolyfillBacktrace.format_all(lines)
  end
end
