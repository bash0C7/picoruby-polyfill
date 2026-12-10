module Syslog
  VERSION = "0.3.0"

  module Option
    LOG_PID = 1
    LOG_CONS = 2
    LOG_ODELAY = 4
    LOG_NDELAY = 8
    LOG_NOWAIT = 16
    LOG_PERROR = 32
  end

  module Facility
    LOG_AUTH = 32
    LOG_AUTHPRIV = 80
    LOG_CRON = 72
    LOG_DAEMON = 24
    LOG_FTP = 88
    LOG_KERN = 0
    LOG_LPR = 48
    LOG_MAIL = 16
    LOG_NEWS = 56
    LOG_SYSLOG = 40
    LOG_USER = 8
    LOG_UUCP = 64
    LOG_LOCAL0 = 128
    LOG_LOCAL1 = 136
    LOG_LOCAL2 = 144
    LOG_LOCAL3 = 152
    LOG_LOCAL4 = 160
    LOG_LOCAL5 = 168
    LOG_LOCAL6 = 176
    LOG_LOCAL7 = 184
  end

  module Level
    LOG_EMERG = 0
    LOG_ALERT = 1
    LOG_CRIT = 2
    LOG_ERR = 3
    LOG_WARNING = 4
    LOG_NOTICE = 5
    LOG_INFO = 6
    LOG_DEBUG = 7
  end

  module Macros
    def self.included(target)
      target.extend(Macros)
      self
    end

    def LOG_MASK(pri)
      Syslog.send(:__wrap_int, 1 << (Syslog.send(:__int, pri) & 31))
    end

    def LOG_UPTO(pri)
      Syslog.send(:__wrap_int, (1 << ((Syslog.send(:__int, pri) + 1) & 31)) - 1)
    end
  end

  module Constants
    include Option
    include Facility
    include Level
    include Macros

    def self.included(target)
      target.extend(Macros)
      self
    end
  end

  include Constants

  @@opened = false
  @@ident = nil
  @@options = nil
  @@facility = nil
  @@mask = nil

  class << self
    private

    def __logger
      "/usr/bin/logger"
    end

    def __wrap_int(value)
      ((value + 2147483648) & 4294967295) - 2147483648
    end

    def __name_of(value)
      if value.nil?
        "nil"
      elsif true.equal?(value)
        "true"
      elsif false.equal?(value)
        "false"
      else
        value.class
      end
    end

    def __int(value)
      raise TypeError, "no implicit conversion from nil to integer" if value.nil?
      if value.is_a?(Float)
        unless value.finite? && value > -9223372036854775808.0 && value < 9223372036854775808.0
          raise RangeError, "float #{format("%-.10g", value)} out of range of integer"
        end
        value = value.to_i
      elsif !value.is_a?(Integer)
        raise TypeError, "no implicit conversion of #{__name_of(value)} into Integer" unless value.respond_to?(:to_int)
        converted = value.to_int
        unless converted.is_a?(Integer)
          raise TypeError, "can't convert #{value.class} to Integer (#{value.class}#to_int gives #{converted.class})"
        end
        value = converted
      end
      if value > 9223372036854775807 || value < -9223372036854775808
        raise RangeError, "bignum too big to convert into 'long'"
      end
      raise RangeError, "integer #{value} too big to convert to 'int'" if value > 2147483647
      raise RangeError, "integer #{value} too small to convert to 'int'" if value < -2147483648
      value
    end

    def __str(value)
      return value if value.is_a?(String)
      raise TypeError, "no implicit conversion of #{__name_of(value)} into String" unless value.respond_to?(:to_str)
      converted = value.to_str
      unless converted.is_a?(String)
        raise TypeError, "can't convert #{value.class} to String (#{value.class}#to_str gives #{converted.class})"
      end
      converted
    end

    def __cstr(value)
      value = __str(value)
      raise ArgumentError, "string contains null byte" if value.include?("\0")
      value
    end

    def __quote(text)
      "'" + text.gsub("'") { "'\\''" } + "'"
    end

    def __facility_name(facility)
      names = { 0 => "kern", 8 => "user", 16 => "mail", 24 => "daemon", 32 => "auth", 40 => "syslog", 48 => "lpr",
                56 => "news", 64 => "uucp", 72 => "cron", 80 => "authpriv", 88 => "ftp", 128 => "local0",
                136 => "local1", 144 => "local2", 152 => "local3", 160 => "local4", 168 => "local5",
                176 => "local6", 184 => "local7" }
      names.fetch(facility, facility.to_s)
    end

    def __emit(priority, args)
      raise ArgumentError, "no log message supplied" if args.empty?
      raise RuntimeError, "must open syslog before write" unless @@opened
      text = format(__str(args[0]), *args[1, args.size - 1])
      nul = text.index("\0")
      text = text[0, nul] if nul
      facility = priority & 1016
      facility = @@facility & 1016 if facility == 0
      level = %w[emerg alert crit err warning notice info debug][priority & 7]
      command = __logger + ((@@options & Option::LOG_PERROR) == 0 ? "" : " -s")
      command += " -t #{__quote(@@ident)} -p #{__facility_name(facility)}.#{level}"
      command = text.empty? ? "printf '\\n' | #{command}" : "#{command} -- #{__quote(text)}"
      `#{command}`
      status = $?
      raise RuntimeError, "syslog: #{__logger} failed with status #{status.exitstatus}" unless status.success?
      nil
    end
  end

  module_function

  def open(*args)
    raise RuntimeError, "syslog already open" if @@opened
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..3)" if args.size > 3
    ident, options, facility = args
    ident = $0 if ident.nil?
    ident = Syslog.send(:__cstr, ident)
    options = options.nil? ? Option::LOG_PID | Option::LOG_CONS : Syslog.send(:__int, options)
    facility = facility.nil? ? Facility::LOG_USER : Syslog.send(:__int, facility)
    @@ident = ident.dup
    @@options = options
    @@facility = facility
    @@opened = true
    @@mask = 255
    if block_given?
      begin
        yield self
      ensure
        close
      end
    end
    self
  end

  def reopen(*args, &block)
    close
    open(*args, &block)
  end

  def open!(*args, &block)
    close
    open(*args, &block)
  end

  def opened?
    @@opened
  end

  def ident
    @@opened ? @@ident.dup : nil
  end

  def options
    @@opened ? @@options : nil
  end

  def facility
    @@opened ? @@facility : nil
  end

  def mask
    @@opened ? @@mask : nil
  end

  def mask=(mask)
    raise RuntimeError, "must open syslog before setting log mask" unless @@opened
    @@mask = Syslog.send(:__int, mask)
    mask
  end

  def log(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 2+)" if args.size < 2
    priority = args.shift
    raise TypeError, "type mismatch: #{priority.class} given" unless priority.is_a?(Integer) && priority >= -4611686018427387904 && priority <= 4611686018427387903
    Syslog.send(:__emit, Syslog.send(:__int, priority), args)
    self
  end

  def close
    raise RuntimeError, "syslog not opened" unless @@opened
    @@ident = nil
    @@options = @@facility = @@mask = nil
    @@opened = false
    nil
  end

  def instance
    self
  end

  { emerg: Level::LOG_EMERG, alert: Level::LOG_ALERT, crit: Level::LOG_CRIT, err: Level::LOG_ERR,
    warning: Level::LOG_WARNING, notice: Level::LOG_NOTICE, info: Level::LOG_INFO, debug: Level::LOG_DEBUG }.each do |name, level|
    define_method(name) do |*args|
      Syslog.send(:__emit, level, args)
      self
    end
    module_function name
  end

  def self.inspect
    return "<#Syslog: opened=false>" unless @@opened
    "<#Syslog: opened=true, ident=\"#{@@ident}\", options=#{@@options}, facility=#{@@facility}, mask=#{@@mask}>"
  end
end
