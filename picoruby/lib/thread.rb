class ThreadError < StandardError
end

class ClosedQueueError < StopIteration
end

class Thread
  class Kill < Exception
  end

  @registry = {}
  @report_on_exception = true
  @abort_on_exception = false
  @ignore_deadlock = false

  class << self
    def current
      task = Task.current
      @registry[task.object_id] || __adopt(task)
    end

    def main
      @main
    end

    def each_caller_location
      frames = caller_locations(2)
      i = 0
      while i < frames.size
        yield frames[i]
        i += 1
      end
      nil
    end

    def list
      alive = []
      @registry.keys.each do |key|
        thread = @registry[key]
        next unless thread
        if thread.alive?
          alive << thread
        else
          @registry.delete(key)
        end
      end
      alive
    end

    def start(*args, &blk)
      raise ArgumentError, "tried to create Proc object without a block" unless blk
      new(*args, &blk)
    end

    def fork(*args, &blk)
      start(*args, &blk)
    end

    def pass
      Task.pass
      nil
    end

    def stop
      current.__sleep(nil)
      nil
    end

    def exit
      current.kill
    end

    def kill(thread)
      thread.kill
    end

    def handle_interrupt(hash)
      ::Kernel.raise ArgumentError, "block is needed." unless block_given?
      yield
    end

    def pending_interrupt?(error = nil)
      false
    end

    def ignore_deadlock
      @ignore_deadlock
    end

    def ignore_deadlock=(value)
      @ignore_deadlock = value
    end

    def report_on_exception
      @report_on_exception
    end

    def report_on_exception=(value)
      @report_on_exception = value
    end

    def abort_on_exception
      @abort_on_exception
    end

    def abort_on_exception=(value)
      @abort_on_exception = value
    end

    def __adopt(task)
      thread = allocate
      thread.__init_adopted(task)
      @registry[task.object_id] = thread
    end

    def __register(task, thread)
      @registry[task.object_id] = thread
    end

    def __unregister(task)
      @registry.delete(task.object_id)
    end

    def __multi?
      @registry.size > 1
    end

    def __root?
      current = Task.current
      !Task.list.any? { |task| task.equal?(current) }
    end

    def __idle
      Task.pass
      __sleep_native 0.001
    end

    def __root_wait(limit_ms = nil)
      started = Task.tick
      until yield
        return false if limit_ms && ((Task.tick - started) & 0xFFFFFFFF) >= limit_ms
        __idle
      end
      true
    end

    def __take(queue, timeout_ms = nil)
      timeout_ms.nil? ? queue.pop : queue.pop(timeout_ms: timeout_ms)
    rescue RuntimeError => e
      ::Kernel.raise unless e.message == "blocking pop can only be called from within a task"
      return nil unless __root_wait(timeout_ms) { !queue.empty? || queue.closed? }
      queue.pop(true)
    end

    def __start_main
      @main = __adopt(Task.get("main") || Task.current)
    end
  end

  def initialize(*args, &blk)
    ::Kernel.raise ThreadError, "must be called with a block" unless blk
    __init_state
    @report_on_exception = Thread.report_on_exception
    @priority = Thread.current.priority
    @group = Thread.current.group
    thread = self
    @task = Task.new { thread.__run(args, blk) }
    Thread.__register(@task, self)
  end

  def __init_state
    @locals = {}
    @fiber_locals = {}
    @tvars = {}
    @name = nil
    @value = nil
    @exception = nil
    @sleeping = false
    @abort_on_exception = false
    @report_on_exception = true
    @priority = 0
    @group = nil
  end

  def __init_adopted(task)
    __init_state
    @task = task
    @report_on_exception = Thread.report_on_exception
    @root_fiber = Fiber.current if task.equal?(Task.current)
    @root = Thread.__root?
  end

  def __run(args, blk)
    @task = Task.current
    @root_fiber = Fiber.current
    Thread.__register(@task, self)
    begin
      @value = blk.call(*args)
    rescue Kill
      @value = nil
    rescue Exception => e
      @exception = e
      __report(e) if @report_on_exception && !(SystemExit === e)
      Thread.main.raise(e) if @abort_on_exception || Thread.abort_on_exception
    end
    Thread.__unregister(@task)
  end

  def __report(error)
    STDERR.puts "#{inspect} terminated with exception (report_on_exception is true):"
    STDERR.puts "#{error.message} (#{error.class})"
  end

  def __sleep(timeout)
    @sleeping = true
    @woken = false
    begin
      if Thread.__root?
        limit_ms = timeout && (timeout * 1000).ceil
        Thread.__root_wait(limit_ms) { @woken }
      elsif timeout.nil?
        __sleep_native
      else
        __sleep_native timeout
      end
    ensure
      @sleeping = false
    end
    @woken
  end

  def __key(key)
    return key if key.is_a?(Symbol)
    return key.to_sym if key.is_a?(String)
    ::Kernel.raise TypeError, "#{key.inspect} is not a symbol nor a string"
  end

  def __fiber_locals(create)
    return @locals unless equal?(Thread.current)
    fiber = Fiber.current
    return @locals if fiber.equal?(@root_fiber)
    entry = @fiber_locals[fiber.object_id]
    if entry.nil? && create
      @fiber_locals.keys.each do |id|
        stale = @fiber_locals[id]
        @fiber_locals.delete(id) if stale && !stale[0].alive?
      end
      entry = @fiber_locals[fiber.object_id] = [fiber, {}]
    end
    entry && entry[1]
  end

  def [](key)
    locals = __fiber_locals(false)
    locals && locals[__key(key)]
  end

  def []=(key, value)
    key = __key(key)
    locals = __fiber_locals(true)
    if value.nil?
      locals.delete(key)
    else
      locals[key] = value
    end
    value
  end

  def key?(key)
    key = __key(key)
    locals = __fiber_locals(false)
    !locals.nil? && locals.key?(key)
  end

  def keys
    locals = __fiber_locals(false)
    locals ? locals.keys : []
  end

  def fetch(key, *default)
    ::Kernel.raise ArgumentError, "wrong number of arguments (given #{default.size + 1}, expected 1..2)" if default.size > 1
    sym = __key(key)
    locals = __fiber_locals(false)
    return locals[sym] if locals && locals.key?(sym)
    return yield(key) if block_given?
    return default[0] unless default.empty?
    ::Kernel.raise KeyError, "key not found: #{sym.inspect}"
  end

  def thread_variable_get(key)
    @tvars[__key(key)]
  end

  def thread_variable_set(key, value)
    key = __key(key)
    if value.nil?
      @tvars.delete(key)
    else
      @tvars[key] = value
    end
    value
  end

  def thread_variable?(key)
    @tvars.key?(__key(key))
  end

  def thread_variables
    @tvars.keys
  end

  def name
    @name
  end

  def name=(value)
    unless value.nil? || value.is_a?(String)
      ::Kernel.raise TypeError, "no implicit conversion of #{value.class} into String"
    end
    @name = value
  end

  def report_on_exception
    @report_on_exception
  end

  def report_on_exception=(value)
    @report_on_exception = value
  end

  def abort_on_exception
    @abort_on_exception
  end

  def abort_on_exception=(value)
    @abort_on_exception = value
  end

  def alive?
    @task.status != :DORMANT
  end

  def priority
    @priority
  end

  def priority=(value)
    @priority = value < -3 ? -3 : (value > 3 ? 3 : value)
  end

  def group
    @group || ThreadGroup::Default
  end

  def __group=(group)
    @group = group
  end

  def pending_interrupt?(error = nil)
    false
  end

  def status
    case @task.status
    when :DORMANT
      @exception ? nil : false
    when :RUNNING, :READY
      "run"
    else
      "sleep"
    end
  end

  def stop?
    !alive? || status == "sleep"
  end

  def join(limit = nil)
    ::Kernel.raise ThreadError, "Target thread must not be current thread" if equal?(Thread.current)
    ::Kernel.raise ThreadError, "Target thread must not be main thread" if equal?(Thread.main)
    if limit.nil?
      begin
        @task.join
      rescue RuntimeError => e
        ::Kernel.raise unless e.message == "join can only be called from running task"
        Thread.__root_wait { !alive? }
      end
    else
      started = Task.tick
      limit_ms = (limit * 1000).to_i
      while @task.status != :DORMANT
        return nil if Task.tick - started >= limit_ms
        Task.pass
        sleep 0.002
      end
    end
    ::Kernel.raise @exception if @exception
    self
  end

  def value
    join
    @value
  end

  def kill
    if equal?(Thread.current)
      ::Kernel.raise(equal?(Thread.main) ? SystemExit : Kill)
    elsif alive?
      @task.raise(equal?(Thread.main) ? SystemExit : Kill)
    end
    self
  end

  def exit
    kill
  end

  def terminate
    kill
  end

  def raise(*args)
    if equal?(Thread.current)
      ::Kernel.raise(*args)
    elsif alive?
      @task.raise(*args)
    end
    nil
  end

  def wakeup
    ::Kernel.raise ThreadError, "killed thread" unless alive?
    if @sleeping
      @woken = true
      unless @root
        @task.suspend
        @task.resume
      end
    end
    self
  end

  def run
    wakeup
    Thread.pass
    self
  end

  def inspect
    label = @name ? "@#{@name}" : ""
    "#<Thread:0x#{object_id.to_s(16)}#{label} #{status || (alive? ? 'run' : 'dead')}>"
  end

  def to_s
    inspect
  end

  class Mutex
    def initialize
      @token = Task::Queue.new
      @token.push(true)
      @owner = nil
    end

    def lock
      raise ThreadError, "deadlock; recursive locking" if owned?
      Thread.__take(@token)
      @owner = Task.current
      self
    end

    def try_lock
      return false if owned?
      begin
        @token.pop(true)
      rescue Task::Error
        return false
      end
      @owner = Task.current
      true
    end

    def unlock
      raise ThreadError, "Attempt to unlock a mutex which is not locked" unless locked?
      raise ThreadError, "Attempt to unlock a mutex which is locked by another thread/fiber" unless owned?
      @owner = nil
      @token.push(true)
      self
    end

    def locked?
      @token.empty?
    end

    def owned?
      locked? && @owner.equal?(Task.current)
    end

    def synchronize
      raise ThreadError, "must be called with a block" unless block_given?
      lock
      begin
        yield
      ensure
        unlock
      end
    end

    def sleep(timeout = nil)
      unlock
      started = Task.tick
      woken = nil
      begin
        woken = Thread.current.__sleep(timeout)
      ensure
        lock
      end
      return nil unless woken
      ((Task.tick - started) / 1000.0).round
    end
  end

  class ConditionVariable
    def initialize
      @waiters = []
    end

    def wait(mutex, timeout = nil)
      waiter = Task::Queue.new
      @waiters.push(waiter)
      begin
        mutex.unlock
      rescue ThreadError
        @waiters.delete(waiter)
        raise
      end
      started = Task.tick
      woken = nil
      begin
        if timeout.nil?
          woken = Thread.__take(waiter)
        else
          woken = Thread.__take(waiter, (timeout * 1000).ceil)
        end
      ensure
        @waiters.delete(waiter)
        mutex.lock
      end
      return nil unless woken
      ((Task.tick - started) / 1000.0).round
    end

    def signal
      waiter = @waiters.shift
      waiter.push(true) if waiter
      self
    end

    def broadcast
      while (waiter = @waiters.shift)
        waiter.push(true)
      end
      self
    end

    def marshal_dump
      raise TypeError, "can't dump #{self.class}"
    end
  end

  class Queue
    NONE = Object.new

    def initialize(items = nil)
      @items = Task::Queue.new
      unless items.nil?
        raise TypeError, "can't convert #{items.class} into Array" unless items.respond_to?(:to_a)
        items.to_a.each { |item| @items.push([item]) }
      end
    end

    def push(obj)
      __put([obj])
      self
    end
    alias << push
    alias enq push

    def pop(non_block = false, timeout: nil)
      holder = __take(non_block, timeout)
      holder.equal?(NONE) ? nil : holder
    end
    alias shift pop
    alias deq pop

    def size
      @items.size
    end
    alias length size

    def empty?
      @items.empty?
    end

    def clear
      @items.clear
      self
    end

    def close
      @items.close
      self
    end

    def closed?
      @items.closed?
    end

    def num_waiting
      @items.num_waiting
    end

    def freeze
      raise TypeError, "cannot freeze #{inspect}"
    end

    def marshal_dump
      raise TypeError, "can't dump #{self.class}"
    end

    def __put(holder)
      @items.push(holder)
    rescue Task::Error
      raise ClosedQueueError, "queue closed"
    end

    def __take(non_block, timeout)
      raise ArgumentError, "can't set a timeout if non_block is enabled" if non_block && timeout
      holder = nil
      if non_block
        begin
          holder = @items.pop(true)
        rescue Task::Error
          raise ThreadError, "queue empty"
        end
        raise ThreadError, "queue empty" if holder.nil?
      elsif timeout.nil?
        holder = Thread.__take(@items)
      else
        holder = Thread.__take(@items, (timeout * 1000).ceil)
      end
      holder ? holder[0] : NONE
    end
  end

  class SizedQueue < Queue
    attr_reader :max

    def initialize(max)
      raise TypeError, "no implicit conversion of #{max.class} into Integer" unless max.is_a?(Integer)
      raise ArgumentError, "queue size must be positive" unless max > 0
      super()
      @max = max
      @slots = Task::Queue.new
      @debt = 0
      max.times { @slots.push(true) }
    end

    def max=(new_max)
      raise TypeError, "no implicit conversion of #{new_max.class} into Integer" unless new_max.is_a?(Integer)
      raise ArgumentError, "queue size must be positive" unless new_max > 0
      delta = new_max - @max
      @max = new_max
      if delta > 0
        delta.times { __release }
      else
        (-delta).times do
          begin
            @slots.pop(true)
          rescue Task::Error
            @debt += 1
          end
        end
      end
      new_max
    end

    def push(obj, non_block = false, timeout: nil)
      raise ArgumentError, "can't set a timeout if non_block is enabled" if non_block && timeout
      raise ClosedQueueError, "queue closed" if closed?
      slot = nil
      if non_block
        begin
          slot = @slots.pop(true)
        rescue Task::Error
          raise ThreadError, "queue full"
        end
      elsif timeout.nil?
        slot = Thread.__take(@slots)
      else
        slot = Thread.__take(@slots, (timeout * 1000).ceil)
      end
      unless slot
        raise ClosedQueueError, "queue closed" if closed?
        return nil
      end
      __put([obj])
      self
    end
    alias << push
    alias enq push

    def pop(non_block = false, timeout: nil)
      holder = __take(non_block, timeout)
      return nil if holder.equal?(NONE)
      __release
      holder
    end
    alias shift pop
    alias deq pop

    def clear
      count = @items.size
      super
      count.times { __release }
      self
    end

    def close
      super
      @slots.close
      self
    end

    def num_waiting
      @items.num_waiting + @slots.num_waiting
    end

    def __release
      if @debt > 0
        @debt -= 1
      elsif !@slots.closed?
        @slots.push(true)
      end
    end
  end

  __start_main
end

class ThreadGroup
  def initialize
    @enclosed = false
  end

  def list
    Thread.list.select { |thread| thread.group.equal?(self) }
  end

  def add(thread)
    raise ThreadError, "can't move from the enclosed thread group" if thread.group.enclosed?
    raise ThreadError, "can't move to the enclosed thread group" if enclosed?
    thread.__group = self
    self
  end

  def enclose
    @enclosed = true
    self
  end

  def enclosed?
    @enclosed
  end

  Default = new
end

Task.new do
  Task.get("main").join
  Thread.list.each { |thread| thread.kill }
end

Mutex = Thread::Mutex
ConditionVariable = Thread::ConditionVariable
Queue = Thread::Queue
SizedQueue = Thread::SizedQueue

module Kernel
  alias __sleep_native sleep

  def sleep(*args)
    duration = args[0]
    return __sleep_native(*args) unless args.size < 2 && (duration.nil? || (duration.is_a?(Numeric) && duration >= 0)) && Thread.__root?
    started = Task.tick
    Thread.current.__sleep(duration)
    ((Task.tick - started) / 1000.0).round
  rescue ArgumentError, TypeError => e
    e.set_backtrace(caller)
    ::Kernel.raise e
  end

  module_function :sleep
  private :__sleep_native
end
