class IO
  def nonblock?
    PosixNative.fcntl(fileno, PosixNative::F_GETFL, 0) & PosixNative::OPEN_FLAGS[:NONBLOCK][0] != 0
  end

  def nonblock=(value)
    __set_nonblock(value)
    self
  end

  def nonblock(*args)
    raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)" if args.size > 1
    value = args.empty? ? true : args[0]
    saved = nonblock?
    return yield(self) if saved == (value ? true : false)
    __set_nonblock(value)
    begin
      yield(self)
    ensure
      __set_nonblock(saved)
    end
  end

  private

  def __set_nonblock(value)
    PicorubyPolyfillCoio.set_nonblock(self, value)
  end
end
