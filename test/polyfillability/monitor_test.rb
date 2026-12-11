require_relative "check"
require "monitor"

Thread.report_on_exception = false

def wait_sleep(thread)
  Thread.pass until thread.status == "sleep" || !thread.alive?
  thread
end

class Buf
  include MonitorMixin

  def initialize(x)
    super()
    @x = x
  end

  attr_reader :x
end

class Buf2
  include MonitorMixin
end

class Buf3 < Array
  include MonitorMixin
end

m = Monitor.new
check("Monitor#enter returns nil", nil) { m.enter }
check("Monitor#enter reentrant", nil) { m.enter }
check("Monitor#mon_locked? when entered", true) { m.mon_locked? }
check("Monitor#mon_owned? when entered", true) { m.mon_owned? }
check("Monitor#mon_check_owner when owner", nil) { m.mon_check_owner }
check("Monitor#exit leaves one level", [nil, true]) { [m.exit, m.mon_owned?] }
check("Monitor#exit releases at zero", [nil, false, false]) { [m.exit, m.mon_locked?, m.mon_owned?] }
check_raises("Monitor#exit when not owner", ThreadError, "current fiber not owner") { m.exit }
check_raises("Monitor#mon_check_owner when not owner", ThreadError, "current fiber not owner") { m.mon_check_owner }

check("Monitor#try_enter when free", true) { m.try_enter }
check("Monitor#try_enter reentrant", true) { m.try_enter }
check("Monitor#try_mon_enter reentrant", true) { m.try_mon_enter }
check("Monitor#mon_try_enter reentrant", true) { m.mon_try_enter }
check("Monitor#mon_exit unwinds every level", [nil, nil, nil, nil, false]) { [m.mon_exit, m.mon_exit, m.mon_exit, m.mon_exit, m.mon_locked?] }
check("Monitor#mon_enter returns nil", nil) { m.mon_enter }
check("Monitor#mon_locked? from another thread", [true, false, false]) { Thread.new { [m.mon_locked?, m.mon_owned?, m.try_enter] }.value }
check_raises("Monitor#mon_check_owner from another thread", ThreadError, "current fiber not owner") { Thread.new { m.mon_check_owner }.value }
check_raises("Monitor#exit from another thread", ThreadError, "current fiber not owner") { Thread.new { m.exit }.value }
contender = Thread.new { m.synchronize { :entered } }
wait_sleep(contender)
check("Monitor#enter blocks while another thread owns it", "sleep") { contender.status }
m.mon_exit
check("Monitor#enter proceeds after release", :entered) { contender.value }

check("Monitor#synchronize returns the block value", 7) { m.synchronize { m.synchronize { 7 } } }
check("Monitor#mon_synchronize returns the block value", 8) { m.mon_synchronize { 8 } }
check("Monitor#synchronize holds the monitor", [true, true]) { m.synchronize { [m.mon_locked?, m.mon_owned?] } }
check("Monitor#synchronize releases on raise", false) do
  begin
    m.synchronize { raise "x" }
  rescue RuntimeError
    nil
  end
  m.mon_locked?
end
check("Monitor#synchronize releases every level on raise", false) do
  begin
    m.synchronize { m.synchronize { raise "x" } }
  rescue RuntimeError
    nil
  end
  m.mon_locked?
end

check("Monitor#new_cond class", MonitorMixin::ConditionVariable) { m.new_cond.class }
check_raises("MonitorMixin::ConditionVariable#signal without owner", ThreadError, "current fiber not owner") { m.new_cond.signal }
check_raises("MonitorMixin::ConditionVariable#broadcast without owner", ThreadError, "current fiber not owner") { m.new_cond.broadcast }
check_raises("MonitorMixin::ConditionVariable#wait without owner", ThreadError, "current fiber not owner") { m.new_cond.wait(0.01) }
cond = m.new_cond
check("MonitorMixin::ConditionVariable#wait timeout", [false, true, true]) do
  m.synchronize { m.synchronize { [cond.wait(0.01), m.mon_owned?, m.mon_locked?] } }
end
check("MonitorMixin::ConditionVariable#signal with owner", true) { m.synchronize { cond.signal; true } }
check("MonitorMixin::ConditionVariable#broadcast with owner", true) { m.synchronize { cond.broadcast; true } }
check("Monitor#wait_for_cond timeout keeps ownership and depth", [false, true, false]) do
  tcv = ConditionVariable.new
  m.enter
  m.enter
  r = m.wait_for_cond(tcv, 0.01)
  owned = m.mon_owned?
  m.exit
  m.exit
  [r, owned, m.mon_locked?]
end

wait_monitor = Monitor.new
wait_cond = wait_monitor.new_cond
wait_ready = Queue.new
waiter = Thread.new do
  wait_monitor.synchronize do
    wait_monitor.synchronize do
      wait_ready << :ready
      woke = wait_cond.wait
      depth = []
      depth << wait_monitor.mon_owned?
      wait_monitor.exit
      depth << wait_monitor.mon_owned?
      wait_monitor.enter
      [woke, depth]
    end
  end
end
wait_ready.pop
wait_monitor.synchronize { wait_cond.signal }
check("MonitorMixin::ConditionVariable#wait signalled keeps depth", [true, [true, true]]) { waiter.value }
check("Monitor#wait_for_cond leaves the monitor free afterwards", false) { wait_monitor.mon_locked? }

broadcast_ready = Queue.new
broadcast_waiters = Array.new(3) do |i|
  Thread.new do
    wait_monitor.synchronize do
      broadcast_ready << i
      wait_cond.wait
      i
    end
  end
end
3.times { broadcast_ready.pop }
wait_monitor.synchronize { wait_cond.broadcast }
check("MonitorMixin::ConditionVariable#broadcast wakes all waiters", [0, 1, 2]) { broadcast_waiters.map(&:value) }

items = []
items.extend(MonitorMixin)
items_cond = items.new_cond
consumer = Thread.new do
  items.synchronize do
    items_cond.wait_while { items.empty? }
    items.shift
  end
end
wait_sleep(consumer)
items.synchronize do
  items << :item
  items_cond.signal
end
check("MonitorMixin::ConditionVariable#wait_while waits for the condition", :item) { consumer.value }
items_cond2 = items.new_cond
count = 0
check("MonitorMixin::ConditionVariable#wait_while returns at once when false", 1) do
  items.synchronize do
    items_cond2.wait_while { count += 1; false }
    count
  end
end
producer_flag = [false]
flag_consumer = Thread.new do
  items.synchronize do
    items_cond2.wait_until { producer_flag[0] }
    :flag_seen
  end
end
wait_sleep(flag_consumer)
items.synchronize do
  producer_flag[0] = true
  items_cond2.broadcast
end
check("MonitorMixin::ConditionVariable#wait_until waits for the condition", :flag_seen) { flag_consumer.value }
count = 0
check("MonitorMixin::ConditionVariable#wait_until returns at once when true", 1) do
  items.synchronize do
    items_cond2.wait_until { count += 1; true }
    count
  end
end

b = Buf.new(5)
check("MonitorMixin#mon_initialize via include and super", 5) { b.x }
check("MonitorMixin#synchronize", true) { b.synchronize { b.mon_locked? } }
check("MonitorMixin#mon_synchronize", 3) { b.mon_synchronize { 3 } }
check("MonitorMixin#mon_owned?", [true, false]) { [b.synchronize { b.mon_owned? }, b.mon_owned?] }
check("MonitorMixin#mon_locked?", [true, false]) { [b.synchronize { b.mon_locked? }, b.mon_locked?] }
check("MonitorMixin#mon_enter and mon_exit", [nil, true, nil, false]) { [b.mon_enter, b.mon_owned?, b.mon_exit, b.mon_owned?] }
check("MonitorMixin#mon_try_enter", [true, true, false]) do
  r = [b.mon_try_enter, b.try_mon_enter]
  b.mon_exit
  b.mon_exit
  r << b.mon_locked?
end
check("MonitorMixin#try_mon_enter from another thread", [true, false]) do
  b.mon_enter
  r = [b.mon_locked?, Thread.new { b.try_mon_enter }.value]
  b.mon_exit
  r
end
check_raises("MonitorMixin#mon_exit when not owner", ThreadError, "current fiber not owner") { b.mon_exit }
check("MonitorMixin#mon_check_owner is private", false) { b.respond_to?(:mon_check_owner) }
check_raises("MonitorMixin#mon_check_owner when not owner", ThreadError, "current fiber not owner") { b.__send__(:mon_check_owner) }
check("MonitorMixin#mon_check_owner when owner", nil) { b.synchronize { b.__send__(:mon_check_owner) } }
check("MonitorMixin#mon_initialize is private", false) { b.respond_to?(:mon_initialize) }
check_raises("MonitorMixin#mon_initialize twice", ThreadError, "already initialized") { b.__send__(:mon_initialize) }
check("MonitorMixin#new_cond", MonitorMixin::ConditionVariable) { b.new_cond.class }
check("MonitorMixin#new_cond wait timeout", false) { c = b.new_cond; b.synchronize { c.wait(0.01) } }
check("MonitorMixin#new_cond lazily initializes", [MonitorMixin::ConditionVariable, 4]) do
  lazy = Buf2.allocate
  c = lazy.new_cond
  [c.class, lazy.synchronize { 4 }]
end
check("MonitorMixin#mon_initialize without own initialize", 3) { Buf2.new.synchronize { 3 } }
check("MonitorMixin#mon_initialize passes arguments to super", [[0, 0], 2]) { x = Buf3.new(2, 0); [x.to_a, x.synchronize { x.size }] }
check("MonitorMixin.extend_object initializes the object", 4) do
  o = Object.new
  o.extend(MonitorMixin)
  o.synchronize { 4 }
end
check_raises("MonitorMixin.extend_object twice", ThreadError, "already initialized") do
  o = Object.new
  o.extend(MonitorMixin)
  o.extend(MonitorMixin)
end
check("MonitorMixin.extend_object direct call", [4, true]) do
  o = Object.new
  MonitorMixin.extend_object(o)
  [o.synchronize { 4 }, o.singleton_class.include?(MonitorMixin)]
end
check("MonitorMixin#synchronize across threads", [:a, :b]) do
  shared = Object.new.extend(MonitorMixin)
  log = []
  first = Thread.new { shared.synchronize { log << :a; Thread.pass; :a } }
  second = Thread.new { shared.synchronize { log << :b; :b } }
  [first.value, second.value]
end
at_exit do
  monitor = Monitor.new
  condition = monitor.new_cond
  Thread.new { sleep 0.02; monitor.synchronize { condition.signal } }
  check("MonitorMixin::ConditionVariable#wait in at_exit waits for a signal", :woke) { monitor.synchronize { condition.wait; :woke } }
  check("MonitorMixin::ConditionVariable#wait with timeout in at_exit expires", true) { monitor.synchronize { condition.wait(0.02) }; true }
  monitor_holder = Thread.new { monitor.synchronize { sleep 0.05 } }
  Thread.pass
  sleep 0.01
  check("Monitor#enter in at_exit waits for a Thread to leave", true) { monitor.synchronize { true } }
  monitor_holder.join
  exit($check_failures == 0 ? 0 : 1)
end

check_finish
