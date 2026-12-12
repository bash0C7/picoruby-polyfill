class IO
  READABLE = 1
  PRIORITY = 2
  WRITABLE = 4

  def wait(*args)
    timeout = nil
    timeout_given = false
    events = 0
    return_io = false
    if args.size != 2 || args[0].is_a?(Symbol) || args[1].is_a?(Symbol)
      return_io = true
      args.each do |arg|
        if arg.is_a?(Symbol)
          events |= __wait_mode(arg)
        elsif timeout_given
          raise ArgumentError, "timeout given more than once"
        else
          timeout_given = true
          timeout = arg
          __wait_interval(arg)
        end
      end
      events = READABLE if events == 0
    else
      events = __wait_events(args[0])
      timeout = args[1]
    end
    __wait_open
    if (events & READABLE) != 0 && PosixNative.read_pending(self) > 0
      return return_io ? true : READABLE
    end
    mask = __wait_for(events, timeout)
    return nil unless mask
    return_io ? self : mask
  end

  def wait_readable(*args)
    __wait_readable
    return true if PosixNative.read_pending(self) > 0
    __wait_arity(args)
    __wait_for(READABLE, args[0]) ? self : nil
  end

  def wait_writable(*args)
    __wait_writable
    __wait_arity(args)
    __wait_for(WRITABLE, args[0]) ? self : nil
  end

  def wait_priority(*args)
    __wait_readable
    return true if PosixNative.read_pending(self) > 0
    __wait_arity(args)
    __wait_for(PRIORITY, args[0]) ? self : nil
  end

  private

  def __wait_open
    raise IOError, "closed stream" if closed?
  end

  def __wait_readable
    ungetbyte(nil)
  end

  def __wait_writable
    write
  end

  def __wait_arity(args)
    return if args.size <= 1
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)"
  end

  def __wait_mode(mode)
    case mode
    when :r, :read, :readable
      READABLE
    when :w, :write, :writable
      WRITABLE
    when :rw, :read_write, :readable_writable
      READABLE | WRITABLE
    else
      raise ArgumentError, "unsupported mode: #{mode}"
    end
  end

  def __wait_events(value)
    events =
      if value.is_a?(Integer)
        value
      elsif value.is_a?(Float) || value.respond_to?(:to_int)
        value.to_int
      else
        name = if value.nil?
          nil
        elsif true.equal?(value)
          "true"
        elsif false.equal?(value)
          "false"
        else
          value.class
        end
        raise TypeError, "no implicit conversion from nil to integer" if name.nil?
        raise TypeError, "no implicit conversion of #{name} into Integer"
      end
    raise RangeError, "integer #{events} too big to convert to 'int'" if events > 2147483647
    raise RangeError, "integer #{events} too small to convert to 'int'" if events < -2147483648
    raise ArgumentError, "Events must be positive integer!" if events <= 0
    events
  end

  def __wait_interval(timeout)
    return nil if timeout.nil?
    seconds =
      if timeout.is_a?(Integer)
        timeout
      elsif timeout.is_a?(Float)
        raise RangeError, "NaN out of Time range" if timeout.nan?
        raise RangeError, "Inf out of Time range" if timeout.infinite? == 1
        timeout
      elsif timeout.respond_to?(:divmod)
        whole, fraction = timeout.divmod(1)
        whole + fraction.to_f
      else
        raise TypeError, "can't convert #{timeout.class} into time interval"
      end
    raise ArgumentError, "time interval must not be negative" if seconds < 0
    if seconds.is_a?(Float) && seconds >= 9223372036854775808.0
      raise RangeError, "#{format('%f', seconds)} out of Time range"
    end
    seconds
  end

  def __wait_for(events, timeout)
    seconds = __wait_interval(timeout)
    limit = seconds && Task.tick + (seconds * 1000).to_i
    reading = (events & READABLE) != 0 ? [self] : nil
    writing = (events & WRITABLE) != 0 ? [self] : nil
    priority = (events & PRIORITY) != 0 ? [self] : nil
    while true
      ready = IO.select(reading, writing, priority, 0)
      if ready
        mask = 0
        mask |= READABLE unless ready[0].empty?
        mask |= WRITABLE unless ready[1].empty?
        mask |= PRIORITY unless ready[2].empty?
        return mask if mask != 0
      end
      return nil if limit && Task.tick >= limit
      sleep 0.002
    end
  end
end
