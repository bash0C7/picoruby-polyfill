class SecurityError < Exception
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
Errno.const_set(:EHWPOISON, Errno::NOERROR) unless Errno.const_defined?(:EHWPOISON)
Errno.const_set(:ELAST, Errno::ENOTCAPABLE) unless Errno::ENOTCAPABLE == Errno::NOERROR
Errno.constants.each do |name|
  klass = Errno.const_get(name)
  Errno.const_set(name, klass) if klass == Errno::NOERROR
end
