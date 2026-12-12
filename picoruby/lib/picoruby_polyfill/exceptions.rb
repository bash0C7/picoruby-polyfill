class SecurityError < Exception
end

class SyntaxError
  def path
    @path
  end
end

class NoMatchingPatternKeyError < NoMatchingPatternError
  def initialize(message = nil, matchee: self, key: self)
    message.nil? ? super() : super(message)
    @matchee = matchee unless matchee.equal?(self)
    @key = key unless key.equal?(self)
  end

  def matchee
    raise ArgumentError, "no matchee is available" unless instance_variable_defined?(:@matchee)
    @matchee
  end

  def key
    raise ArgumentError, "no key is available" unless instance_variable_defined?(:@key)
    @key
  end
end

class Regexp
  class TimeoutError < RegexpError
  end
end

class IO
  class TimeoutError < IOError
  end

  module WaitReadable
  end

  module WaitWritable
  end

  [[:EAGAIN, ::Errno::EAGAIN], [:EINPROGRESS, ::Errno::EINPROGRESS]].each do |name, base|
    [[:Readable, WaitReadable], [:Writable, WaitWritable]].each do |suffix, wait|
      klass = Class.new(base) { include wait }
      klass.const_set(:Errno, base::Errno)
      const_set("#{name}Wait#{suffix}", klass)
    end
  end

  EWOULDBLOCKWaitReadable = EAGAINWaitReadable
  EWOULDBLOCKWaitWritable = EAGAINWaitWritable
end

Errno.const_set(:EWOULDBLOCK, Errno::EAGAIN)
unless Errno.const_defined?(:EHWPOISON)
  if defined?(PosixNative::EHWPOISON)
    hwpoison = Class.new(SystemCallError) do
      def initialize(message = nil)
        text = PosixNative.strerror(PosixNative::EHWPOISON)
        text = "#{text} - #{message}" if message
        Exception.instance_method(:initialize).bind_call(self, text)
      end
    end
    Errno.const_set(:EHWPOISON, hwpoison).const_set(:Errno, PosixNative::EHWPOISON)
  else
    Errno.const_set(:EHWPOISON, Errno::NOERROR)
  end
end
Errno.const_set(:ELAST, Errno::ENOTCAPABLE) unless Errno::ENOTCAPABLE == Errno::NOERROR
Errno.constants.each do |name|
  klass = Errno.const_get(name)
  Errno.const_set(name, klass) if klass == Errno::NOERROR
end

module PicorubyPolyfillException
  BOLD = "\e[1m"
  UNDERLINE = "\e[1;4m"
  RESET = "\e[m"

  def self.flag(value, name)
    return value if value == true || value == false || value.nil?
    raise ArgumentError, "expected true or false as #{name}: #{value.inspect}"
  end

  def self.decorate(exc, highlight)
    mesg = exc.message
    mesg = "" unless String === mesg
    klass = exc.class
    if klass == RuntimeError && mesg.empty?
      return highlight ? "#{UNDERLINE}unhandled exception#{RESET}" : "unhandled exception"
    end
    path = klass.to_s
    if mesg.empty?
      return highlight ? "#{UNDERLINE}#{path}#{RESET}" : path
    end
    newline = mesg.index("\n")
    head = newline ? mesg[0, newline] : mesg
    tail = newline ? mesg[newline + 1, mesg.size] : nil
    out = ""
    out << BOLD if highlight
    out << head
    unless path.start_with?("#")
      out << " ("
      out << UNDERLINE if highlight
      out << path
      out << RESET << BOLD if highlight
      out << ")"
      out << RESET if highlight
    end
    if tail && !tail.empty?
      out << "\n"
      if highlight
        rest = tail
        until rest.empty?
          at = rest.index("\n")
          segment = at ? rest[0, at] : rest
          out << BOLD << segment << RESET unless segment.empty?
          break unless at
          rest = rest[at, rest.size]
          run = 0
          run += 1 while rest[run] == "\n"
          out << rest[0, run]
          rest = rest[run, rest.size]
        end
      else
        out << tail
      end
    end
    out
  end

  def self.info(exc, trace, text, highlight, origin)
    out = ""
    if trace.nil? || trace.empty? || trace[0].nil?
      out << origin
    else
      out << trace[0] << ": "
    end
    if text.nil? || text.empty?
      path = exc.class == RuntimeError ? "unhandled exception" : exc.class.to_s
      out << (highlight ? "#{UNDERLINE}#{path}#{RESET}" : path) << "\n"
    else
      out << text << "\n"
    end
    out
  end

  def self.frames(trace, reverse)
    out = ""
    return out if trace.nil?
    size = trace.size
    width = (size - 1).to_s.size
    i = 1
    while i < size
      line = trace[reverse ? size - i : i]
      if String === line
        out << "\t"
        out << (size - i).to_s.rjust(width) << ": " if reverse
        out << "from " << line << "\n"
      end
      i += 1
    end
    out
  end

  def self.causes(exc, options, highlight, reverse, shown, origin)
    cause = exc.cause
    return "" unless Exception === cause
    return "" if shown.any? { |seen| seen.equal?(cause) }
    shown << cause
    trace = cause.backtrace
    text = cause.detailed_message(**options)
    text = nil unless String === text
    head = info(cause, trace, text, highlight, origin)
    if reverse
      causes(cause, options, highlight, reverse, shown, origin) + frames(trace, true) + head
    else
      head + frames(trace, false) + causes(cause, options, highlight, reverse, shown, origin)
    end
  end
end

class Exception
  alias __to_s_of_message to_s

  def self.to_tty?
    $stderr.tty?
  end

  def ==(other)
    return true if equal?(other)
    if other.class != self.class
      return false unless other.respond_to?(:exception)
      other = begin
        other.exception
      rescue Exception
        return false
      end
      return false unless other.class == self.class
      return false unless other.respond_to?(:message) && other.respond_to?(:backtrace)
      mesg = other.message
    else
      mesg = other.__to_s_of_message
    end
    return false unless __to_s_of_message == mesg
    backtrace == other.backtrace
  end

  def message
    to_s
  end

  def inspect
    text = to_s
    name = self.class.to_s
    return name if text.empty?
    text.include?("\n") ? "#<#{name}:#{text.inspect}>" : "#<#{name}: #{text}>"
  end

  def detailed_message(highlight: nil, **opts)
    PicorubyPolyfillException.decorate(self, PicorubyPolyfillException.flag(highlight, "highlight") ? true : false)
  end

  def full_message(highlight: nil, order: nil, **opts)
    highlight = PicorubyPolyfillException.flag(highlight, "highlight")
    highlight = Exception.to_tty? if highlight.nil?
    unless order.nil? || order == :top || order == :bottom
      raise ArgumentError, "expected :top or :bottom as order: #{order.inspect}"
    end
    reverse = order == :bottom
    options = opts.merge(highlight: highlight)
    position = caller.first.to_s[/\A.*?:\d+/].to_s
    origin = position.empty? ? "" : "#{position}:in 'full_message': "
    trace = backtrace
    text = detailed_message(**options)
    text = nil unless String === text
    info = PicorubyPolyfillException.info(self, trace, text, highlight, origin)
    shown = [self]
    out = ""
    if reverse
      out << (highlight ? "#{PicorubyPolyfillException::BOLD}Traceback#{PicorubyPolyfillException::RESET} (most recent call last):\n" : "Traceback (most recent call last):\n")
      out << PicorubyPolyfillException.causes(self, options, highlight, true, shown, origin)
      out << PicorubyPolyfillException.frames(trace, true) << info
    else
      out << info << PicorubyPolyfillException.frames(trace, false)
      out << PicorubyPolyfillException.causes(self, options, highlight, false, shown, origin)
    end
    out
  end
end

class KeyError
  def initialize(message = nil, receiver: self, key: self)
    message.nil? ? super() : super(message)
    @receiver = receiver unless receiver.equal?(self)
    @key = key unless key.equal?(self)
  end

  def receiver
    raise ArgumentError, "no receiver is available" unless instance_variable_defined?(:@receiver)
    @receiver
  end

  def key
    raise ArgumentError, "no key is available" unless instance_variable_defined?(:@key)
    @key
  end
end
