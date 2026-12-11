require_relative "check"
require "thread"

Thread.report_on_exception = false

def wait_sleep(thread)
  Thread.pass until thread.status == "sleep" || !thread.alive?
  thread
end

check("Thread::Mutex.new class name", "Thread::Mutex") { Mutex.new.class.name }
check("Thread::Mutex.new top-level alias", true) { Mutex.equal?(Thread::Mutex) }
check("Thread::ConditionVariable.new top-level alias", true) { ConditionVariable.equal?(Thread::ConditionVariable) }
check("Thread::Queue.new top-level alias", true) { Queue.equal?(Thread::Queue) }
check("Thread::SizedQueue.new top-level alias", true) { SizedQueue.equal?(Thread::SizedQueue) }
check("Thread::ConditionVariable.new class name", "Thread::ConditionVariable") { ConditionVariable.new.class.name }
check("Thread::Queue.new class name", "Thread::Queue") { Queue.new.class.name }
check("Thread::SizedQueue.new superclass", "Thread::Queue") { SizedQueue.superclass.name }
check("Thread::Queue.new ThreadError ancestry", [ThreadError, StandardError]) { ThreadError.ancestors.take(2) }
check("Thread::Queue.new ClosedQueueError ancestry", [ClosedQueueError, StopIteration]) { ClosedQueueError.ancestors.take(2) }

m = Mutex.new
check("Thread::Mutex#lock returns self", true) { m.lock.equal?(m) }
check_raises("Thread::Mutex#lock recursive", ThreadError, "deadlock; recursive locking") { m.lock }
check("Thread::Mutex#locked? when locked", true) { m.locked? }
check("Thread::Mutex#owned? when owner", true) { m.owned? }
check("Thread::Mutex#owned? from another thread", false) { Thread.new { m.owned? }.value }
check("Thread::Mutex#locked? from another thread", true) { Thread.new { m.locked? }.value }
check("Thread::Mutex#try_lock when owner", false) { m.try_lock }
check("Thread::Mutex#try_lock from another thread", false) { Thread.new { m.try_lock }.value }
check_raises("Thread::Mutex#unlock from another thread", ThreadError, "Attempt to unlock a mutex which is locked by another thread/fiber") { Thread.new { m.unlock }.value }
check("Thread::Mutex#unlock returns self", true) { m.unlock.equal?(m) }
check("Thread::Mutex#locked? when unlocked", false) { m.locked? }
check("Thread::Mutex#owned? when unlocked", false) { m.owned? }
check_raises("Thread::Mutex#unlock when unlocked", ThreadError, "Attempt to unlock a mutex which is not locked") { m.unlock }
check("Thread::Mutex#try_lock when free", true) { m.try_lock }
check("Thread::Mutex#owned? after try_lock", true) { m.owned? }
m.unlock
check("Thread::Mutex#synchronize returns block value", 5) { m.synchronize { 5 } }
check("Thread::Mutex#synchronize holds the lock", [true, true]) { m.synchronize { [m.locked?, m.owned?] } }
check("Thread::Mutex#synchronize unlocks afterwards", false) { m.synchronize { 1 }; m.locked? }
check("Thread::Mutex#synchronize unlocks on raise", false) do
  begin
    m.synchronize { raise "boom" }
  rescue RuntimeError
    nil
  end
  m.locked?
end
check_raises("Thread::Mutex#synchronize without block", ThreadError, "must be called with a block") { m.synchronize }
check_raises("Thread::Mutex#synchronize recursive", ThreadError, "deadlock; recursive locking") { m.synchronize { m.synchronize { 1 } } }

m.lock
waiter = Thread.new { m.synchronize { :got_lock } }
wait_sleep(waiter)
check("Thread::Mutex#lock blocks while held", "sleep") { waiter.status }
m.unlock
check("Thread::Mutex#lock resumes after unlock", :got_lock) { waiter.value }

check("Thread::Mutex#sleep times out", [nil, true]) do
  mm = Mutex.new
  mm.lock
  [mm.sleep(0.01), mm.owned?]
end
check_raises("Thread::Mutex#sleep when unlocked", ThreadError, "Attempt to unlock a mutex which is not locked") { Mutex.new.sleep(0.01) }
sleeper_mutex = Mutex.new
sleeper = Thread.new do
  sleeper_mutex.lock
  r = sleeper_mutex.sleep
  sleeper_mutex.unlock
  r.class
end
Thread.pass until sleeper.status == "sleep" && !sleeper_mutex.locked?
sleeper.wakeup
check("Thread::Mutex#sleep woken returns Integer", Integer) { sleeper.value }

cv = ConditionVariable.new
check("Thread::ConditionVariable#signal returns self", true) { cv.signal.equal?(cv) }
check("Thread::ConditionVariable#broadcast returns self", true) { cv.broadcast.equal?(cv) }
check_raises("Thread::ConditionVariable#wait without lock", ThreadError, "Attempt to unlock a mutex which is not locked") { cv.wait(Mutex.new, 0.01) }
check("Thread::ConditionVariable#wait timeout", [nil, true]) do
  mm = Mutex.new
  mm.lock
  [cv.wait(mm, 0.01), mm.owned?]
end
cv_mutex = Mutex.new
cv_ready = Queue.new
cv_thread = Thread.new do
  cv_mutex.synchronize do
    cv_ready << :ready
    cv.wait(cv_mutex)
    :woken
  end
end
cv_ready.pop
cv_mutex.synchronize { cv.signal }
check("Thread::ConditionVariable#signal wakes a waiter", :woken) { cv_thread.value }
cv_threads = Array.new(3) do |i|
  Thread.new do
    cv_mutex.synchronize do
      cv_ready << i
      cv.wait(cv_mutex)
      i
    end
  end
end
3.times { cv_ready.pop }
cv_mutex.synchronize { cv.broadcast }
check("Thread::ConditionVariable#broadcast wakes all waiters", [0, 1, 2]) { cv_threads.map(&:value) }
signal_one = Array.new(2) do |i|
  Thread.new do
    cv_mutex.synchronize do
      cv_ready << i
      cv.wait(cv_mutex)
      i
    end
  end
end
2.times { cv_ready.pop }
cv_mutex.synchronize { cv.signal }
Thread.pass until signal_one.count { |t| !t.alive? } == 1
check("Thread::ConditionVariable#signal wakes only one", 1) { signal_one.count { |t| !t.alive? } }
cv_mutex.synchronize { cv.signal }
check("Thread::ConditionVariable#signal wakes the next", [0, 1]) { signal_one.map(&:value).sort }

q = Queue.new
check("Thread::Queue#push returns self", true) { q.push(1).equal?(q) }
check("Thread::Queue#<< returns self", true) { (q << 2).equal?(q) }
check("Thread::Queue#enq returns self", true) { q.enq(3).equal?(q) }
check("Thread::Queue#size", 3) { q.size }
check("Thread::Queue#length", 3) { q.length }
check("Thread::Queue#empty? when filled", false) { q.empty? }
check("Thread::Queue#closed? when open", false) { q.closed? }
check("Thread::Queue#num_waiting idle", 0) { q.num_waiting }
check("Thread::Queue#pop fifo", 1) { q.pop }
check("Thread::Queue#shift fifo", 2) { q.shift }
check("Thread::Queue#deq fifo", 3) { q.deq }
check("Thread::Queue#empty? when drained", true) { q.empty? }
check_raises("Thread::Queue#pop non_block empty", ThreadError, "queue empty") { q.pop(true) }
check("Thread::Queue#pop timeout", nil) { q.pop(timeout: 0.01) }
check_raises("Thread::Queue#pop non_block with timeout", ArgumentError, "can't set a timeout if non_block is enabled") { q.pop(true, timeout: 0.01) }
check("Thread::Queue#push nil item", [nil, 0]) { q.push(nil); [q.pop, q.size] }
check("Thread::Queue.new with items", [1, 2]) { qi = Queue.new([1, 2]); [qi.pop, qi.pop] }
check_raises("Thread::Queue.new with non array", TypeError, "can't convert Integer into Array") { Queue.new(1) }
q.push(9)
check("Thread::Queue#clear returns self", [true, 0]) { [q.clear.equal?(q), q.size] }
blocked = Thread.new { q.pop }
wait_sleep(blocked)
check("Thread::Queue#num_waiting while blocked", 1) { q.num_waiting }
q.push(:wake)
check("Thread::Queue#pop blocks until push", :wake) { blocked.value }
blocked_nonnil = Thread.new { q.pop }
wait_sleep(blocked_nonnil)
check("Thread::Queue#close returns self", true) { q.close.equal?(q) }
check("Thread::Queue#close wakes blocked pop with nil", nil) { blocked_nonnil.value }
check("Thread::Queue#closed? when closed", true) { q.closed? }
check_raises("Thread::Queue#push when closed", ClosedQueueError, "queue closed") { q.push(1) }
check("Thread::Queue#pop when closed and empty", nil) { q.pop }
check_raises("Thread::Queue#pop non_block when closed and empty", ThreadError, "queue empty") { q.pop(true) }
qc = Queue.new([1, 2])
qc.close
check("Thread::Queue#pop drains closed queue", [1, 2, nil]) { [qc.pop, qc.pop, qc.pop] }
check_raises("Thread::Queue#freeze", TypeError) { Queue.new.freeze }

sq = SizedQueue.new(2)
check("Thread::SizedQueue#max initial", 2) { sq.max }
check_raises("Thread::SizedQueue.new zero", ArgumentError, "queue size must be positive") { SizedQueue.new(0) }
check_raises("Thread::SizedQueue.new negative", ArgumentError, "queue size must be positive") { SizedQueue.new(-1) }
check_raises("Thread::SizedQueue.new non integer", TypeError, "no implicit conversion of String into Integer") { SizedQueue.new("x") }
check("Thread::SizedQueue#push returns self", true) { sq.push(1).equal?(sq) }
check("Thread::SizedQueue#<< returns self", true) { (sq << 2).equal?(sq) }
check("Thread::SizedQueue#size", 2) { sq.size }
check("Thread::SizedQueue#length", 2) { sq.length }
check("Thread::SizedQueue#empty? when filled", false) { sq.empty? }
check_raises("Thread::SizedQueue#push non_block when full", ThreadError, "queue full") { sq.push(3, true) }
check("Thread::SizedQueue#push timeout when full", nil) { sq.push(3, timeout: 0.01) }
pusher = Thread.new { sq.push(3); :pushed }
wait_sleep(pusher)
check("Thread::SizedQueue#num_waiting counts blocked pushers", 1) { sq.num_waiting }
check("Thread::SizedQueue#pop frees a slot", 1) { sq.pop }
check("Thread::SizedQueue#push resumes after pop", :pushed) { pusher.value }
check("Thread::SizedQueue#shift", 2) { sq.shift }
check("Thread::SizedQueue#deq", 3) { sq.deq }
check("Thread::SizedQueue#enq returns self", true) { sq.enq(4).equal?(sq) }
check("Thread::SizedQueue#max= grows", [3, 3]) { sq.max = 3; sq << 5; sq << 6; [sq.max, sq.size] }
check("Thread::SizedQueue#max= shrinks", [1, 3]) { sq.max = 1; [sq.max, sq.size] }
check("Thread::SizedQueue#push non_block above max", ThreadError) do
  begin
    sq.push(7, true)
  rescue ThreadError
    ThreadError
  end
end
check("Thread::SizedQueue#clear returns self", [true, 0]) { [sq.clear.equal?(sq), sq.size] }
check("Thread::SizedQueue#push after clear", 1) { sq.push(8); sq.size }
check("Thread::SizedQueue#pop timeout", [8, nil]) { [sq.pop, sq.pop(timeout: 0.01)] }
sq2 = SizedQueue.new(1)
sq2.push(1)
closing_pusher = Thread.new { sq2.push(2) }
wait_sleep(closing_pusher)
check("Thread::SizedQueue#close returns self", true) { sq2.close.equal?(sq2) }
check("Thread::SizedQueue#closed? when closed", true) { sq2.closed? }
check_raises("Thread::SizedQueue#close wakes blocked pusher", ClosedQueueError, "queue closed") { closing_pusher.value }
check("Thread::SizedQueue#pop drains closed queue", [1, nil]) { [sq2.pop, sq2.pop] }
check_raises("Thread::SizedQueue#push when closed", ClosedQueueError, "queue closed") { sq2.push(3) }

check("Thread.new runs the block", 1) { Thread.new { 1 }.value }
check("Thread.new passes arguments", [1, 2, 3]) { Thread.new(1, 2, 3) { |*a| a }.value }
check("Thread.new missing block arguments are nil", [1, nil]) { Thread.new(1) { |a, b| [a, b] }.value }
check_raises("Thread.new without block", ThreadError, "must be called with a block") { Thread.new }
check("Thread.start runs the block", 3) { Thread.start(1, 2) { |a, b| a + b }.value }
check_raises("Thread.start without block", ArgumentError, "tried to create Proc object without a block") { Thread.start }
check("Thread.fork runs the block", 3) { Thread.fork(3) { |a| a }.value }
def each_caller_location_probe_inner
  lines = []
  Thread.each_caller_location { |location| lines << location.to_s[/:(\d+)/, 1] }
  lines
end

def each_caller_location_probe_outer
  each_caller_location_probe_inner
end

check("Thread.each_caller_location", [__LINE__ - 3, __LINE__]) { each_caller_location_probe_outer[0, 2].map { |l| l.to_i } }
check("Thread.each_caller_location yields locations with path and lineno", ["check.rb", Integer]) do
  found = nil
  each_caller_location_probe_outer
  Thread.each_caller_location { |location| found ||= [File.basename(location.path), location.lineno.class] }
  found
end
check("Thread.each_caller_location returns nil", nil) { Thread.each_caller_location { } }
check("Thread.current in main", true) { Thread.current.equal?(Thread.main) }
check("Thread.main alive", true) { Thread.main.alive? }
check("Thread.main status", "run") { Thread.main.status }
check("Thread.main name", nil) { Thread.main.name }
check("Thread.current inside a thread", true) do
  t = Thread.new { Thread.current }
  t.value.equal?(t)
end
check("Thread.current is stable", true) { Thread.current.equal?(Thread.current) }
check("Thread.pass returns nil", nil) { Thread.pass }
check("Thread.list in main only", [true, 1]) { [Thread.list.include?(Thread.main), Thread.list.size] }
list_queue = Queue.new
list_thread = Thread.new { list_queue.pop }
wait_sleep(list_thread)
check("Thread.list includes a live thread", [2, true]) { [Thread.list.size, Thread.list.include?(list_thread)] }
list_queue.push(1)
list_thread.join
check("Thread.list excludes a finished thread", 1) { Thread.list.size }

done = Thread.new { 1 }
check("Thread#join returns the thread", true) { done.join.equal?(done) }
check("Thread#value", 1) { done.value }
check("Thread#status finished", false) { done.status }
check("Thread#alive? finished", false) { done.alive? }
check("Thread#stop? finished", true) { done.stop? }
check_raises("Thread#join self", ThreadError, "Target thread must not be current thread") { Thread.current.join }
check_raises("Thread#join main", ThreadError, "Target thread must not be main thread") { Thread.new { Thread.main.join }.value }
failing = Thread.new { raise ArgumentError, "bad" }
check_raises("Thread#join re-raises the thread exception", ArgumentError, "bad") { failing.join }
check_raises("Thread#join re-raises on every call", ArgumentError, "bad") { failing.join }
check_raises("Thread#value re-raises the thread exception", ArgumentError, "bad") { failing.value }
check("Thread#status after exception", nil) { failing.status }
check("Thread#alive? after exception", false) { failing.alive? }
join_queue = Queue.new
join_thread = Thread.new { join_queue.pop }
check("Thread#join with timeout expires", nil) { join_thread.join(0.01) }
check("Thread#alive? while blocked", true) { join_thread.alive? }
check("Thread#status while blocked", "sleep") { wait_sleep(join_thread).status }
check("Thread#stop? while blocked", true) { join_thread.stop? }
join_queue.push(1)
check("Thread#join with timeout succeeds", true) { join_thread.join(5).equal?(join_thread) }
check("Thread#status current", "run") { Thread.current.status }
check("Thread#stop? current", false) { Thread.current.stop? }

check("Thread#name default", nil) { Thread.new { 1 }.name }
check("Thread#name=", "worker") { t = Thread.new { 1 }; t.name = "worker"; t.name }
check_raises("Thread#name= non string", TypeError, "no implicit conversion of Integer into String") { Thread.current.name = 1 }
check("Thread#inspect running", [true, true]) { s = Thread.current.inspect; [s.start_with?("#<Thread:0x"), s.end_with?(" run>")] }
check("Thread#inspect finished", true) { Thread.new { 1 }.tap(&:join).inspect.end_with?(" dead>") }
check("Thread#to_s", true) { Thread.current.to_s.start_with?("#<Thread:0x") }

check("Thread#[]= stores", [1, 1, true, true, false, nil]) do
  Thread.current[:a] = 1
  [Thread.current[:a], Thread.current["a"], Thread.current.key?(:a), Thread.current.key?("a"), Thread.current.key?(:b), Thread.current[:zz]]
end
check("Thread#[]= returns the value", 5) { Thread.current[:r] = 5 }
check("Thread#[]= nil deletes", false) { Thread.current[:n] = 1; Thread.current[:n] = nil; Thread.current.key?(:n) }
check_raises("Thread#[]= bad key", TypeError, "1 is not a symbol nor a string") { Thread.current[1] = 2 }
check_raises("Thread#[] bad key", TypeError, "1 is not a symbol nor a string") { Thread.current[1] }
check_raises("Thread#key? bad key", TypeError, "1 is not a symbol nor a string") { Thread.current.key?(1) }
check("Thread#keys", [:a, :b]) { Thread.new { Thread.current[:a] = 1; Thread.current[:b] = 2; Thread.current.keys.sort }.value }
check("Thread#fetch", [1, 7, :nokey]) do
  Thread.current[:k] = 1
  [Thread.current.fetch(:k), Thread.current.fetch(:nokey, 7), Thread.current.fetch(:nokey) { |k| k }]
end
check_raises("Thread#fetch missing", KeyError, "key not found: :nokey2") { Thread.current.fetch(:nokey2) }
check("Thread#[] is local to the thread", nil) { Thread.current[:iso] = 1; Thread.new { Thread.current[:iso] }.value }
check("Thread#[] readable from another thread after it ends", 5) { t = Thread.new { Thread.current[:v] = 5 }; t.join; t[:v] }
check("Thread#[] is local to the fiber", [nil, 2, 1]) do
  Thread.current[:fl] = 1
  Fiber.new { [Thread.current[:fl], (Thread.current[:fl] = 2)] }.resume + [Thread.current[:fl]]
end

check("Thread#thread_variable_set returns the value", 3) { Thread.current.thread_variable_set(:tv, 3) }
check("Thread#thread_variable_get", [3, 3, nil]) { [Thread.current.thread_variable_get(:tv), Thread.current.thread_variable_get("tv"), Thread.current.thread_variable_get(:nope)] }
check("Thread#thread_variable?", [true, false]) { [Thread.current.thread_variable?(:tv), Thread.current.thread_variable?(:nope)] }
check("Thread#thread_variables", true) { Thread.current.thread_variables.include?(:tv) }
check("Thread#thread_variable_set nil deletes", false) { Thread.current.thread_variable_set(:tv, nil); Thread.current.thread_variable?(:tv) }
check("Thread#thread_variable_get is shared by fibers", 1) { Thread.current.thread_variable_set(:tvf, 1); Fiber.new { Thread.current.thread_variable_get(:tvf) }.resume }
check("Thread#thread_variable_get is local to the thread", nil) { Thread.new { Thread.current.thread_variable_get(:tvf) }.value }
check_raises("Thread#thread_variable_get bad key", TypeError, "1 is not a symbol nor a string") { Thread.current.thread_variable_get(1) }

check("Thread.report_on_exception default", false) { Thread.report_on_exception }
check("Thread.report_on_exception= is inherited by new threads", [true, true]) do
  Thread.report_on_exception = true
  r = [Thread.report_on_exception, Thread.new { Thread.current.report_on_exception }.value]
  Thread.report_on_exception = false
  r
end
check("Thread#report_on_exception= returns the value", false) { Thread.current.report_on_exception = false }
check("Thread#report_on_exception", true) { Thread.current.report_on_exception = true; Thread.current.report_on_exception }
Thread.current.report_on_exception = false
check("Thread.abort_on_exception default", false) { Thread.abort_on_exception }
check("Thread#abort_on_exception default", false) { Thread.current.abort_on_exception }
check("Thread#abort_on_exception=", true) { Thread.current.abort_on_exception = true; r = Thread.current.abort_on_exception; Thread.current.abort_on_exception = false; r }
check("Thread.abort_on_exception= raises in the main thread", "aborted") do
  Thread.abort_on_exception = true
  r = begin
    Thread.new { raise "aborted" }.join
    nil
  rescue RuntimeError => e
    e.message
  end
  Thread.abort_on_exception = false
  r
end

stopper = Thread.new { Thread.stop; :resumed }
wait_sleep(stopper)
check("Thread.stop sleeps the thread", "sleep") { stopper.status }
check("Thread#wakeup returns the thread", true) { stopper.wakeup.equal?(stopper) }
check("Thread#wakeup resumes the thread", :resumed) { stopper.value }
check_raises("Thread#wakeup finished thread", ThreadError, "killed thread") { stopper.wakeup }
runner = Thread.new { Thread.stop; 7 }
wait_sleep(runner)
check("Thread#run returns the thread", true) { runner.run.equal?(runner) }
check("Thread#run resumes the thread", 7) { runner.value }

kill_queue = Queue.new
kill_log = []
victim = Thread.new do
  begin
    kill_queue.pop
  ensure
    kill_log << :ensure
  end
end
wait_sleep(victim)
check("Thread#kill returns the thread", true) { victim.kill.equal?(victim) }
victim.join
check("Thread#kill runs ensure clauses", [:ensure]) { kill_log }
check("Thread#kill finished state", [false, false, nil]) { [victim.status, victim.alive?, victim.value] }
check("Thread#kill on finished thread", true) { victim.kill.equal?(victim) }
exit_queue = Queue.new
exit_victim = Thread.new { exit_queue.pop }
wait_sleep(exit_victim)
check("Thread#exit returns the thread", true) { exit_victim.exit.equal?(exit_victim) }
check("Thread#exit ends the thread", [false, nil]) { exit_victim.join; [exit_victim.status, exit_victim.value] }
term_queue = Queue.new
term_victim = Thread.new { term_queue.pop }
wait_sleep(term_victim)
check("Thread#terminate returns the thread", true) { term_victim.terminate.equal?(term_victim) }
check("Thread#terminate ends the thread", [false, nil]) { term_victim.join; [term_victim.status, term_victim.value] }
check("Thread.exit ends the current thread", [nil, false]) { t = Thread.new { Thread.exit; 1 }; [t.value, t.status] }
check("Thread#kill current thread", [nil, false]) { t = Thread.new { Thread.current.kill; 1 }; [t.value, t.status] }

raise_queue = Queue.new
raise_victim = Thread.new { raise_queue.pop }
wait_sleep(raise_victim)
raise_victim.raise(ArgumentError, "zz")
check_raises("Thread#raise delivers the exception to the thread", ArgumentError, "zz") { raise_victim.join }
check("Thread#raise on current thread", "self") do
  begin
    Thread.current.raise(RuntimeError, "self")
  rescue RuntimeError => e
    e.message
  end
end

kill_victim = Thread.new { Queue.new.pop }
wait_sleep(kill_victim)
check("Thread.kill kills the thread and returns it", [true, false]) { [Thread.kill(kill_victim).equal?(kill_victim), (kill_victim.join; kill_victim.status)] }
check("Thread.handle_interrupt runs the block", 42) { Thread.handle_interrupt(RuntimeError => :never) { 42 } }
check_raises("Thread.handle_interrupt without a block", ArgumentError, "block is needed.") { Thread.handle_interrupt(RuntimeError => :never) }
check("Thread.pending_interrupt? with nothing pending", [false, false]) { [Thread.pending_interrupt?, Thread.pending_interrupt?(RuntimeError)] }
check("Thread#pending_interrupt? with nothing pending", false) { Thread.current.pending_interrupt? }
check("Thread.ignore_deadlock defaults to false", false) { Thread.ignore_deadlock }
check("Thread.ignore_deadlock= sets it", true) do
  Thread.ignore_deadlock = true
  value = Thread.ignore_deadlock
  Thread.ignore_deadlock = false
  value
end
check("Thread#priority of a new thread", 0) { Thread.new { }.priority }
check("Thread#priority= clamps to -3..3", [3, -3, 1]) do
  t = Thread.new { }
  [(t.priority = 10; t.priority), (t.priority = -10; t.priority), (t.priority = 1; t.priority)]
end
check("Thread#priority is inherited from the creating thread", 2) do
  Thread.current.priority = 2
  value = Thread.new { Thread.current.priority }.value
  Thread.current.priority = 0
  value
end
check("Thread#group of the main thread is ThreadGroup::Default", true) { Thread.current.group.equal?(ThreadGroup::Default) }
group_victim = Thread.new { Queue.new.pop }
probe_group = ThreadGroup.new
check("ThreadGroup#add moves the thread", [true, true, false]) do
  [probe_group.add(group_victim).equal?(probe_group), group_victim.group.equal?(probe_group), ThreadGroup::Default.list.include?(group_victim)]
end
check("ThreadGroup#list lists the alive threads of the group", [true]) { probe_group.list.map { |t| t.equal?(group_victim) } }
check("Thread#group is inherited by threads it creates", true) do
  parent = Thread.new { Thread.new { }.group }
  probe_group.add(parent)
  parent.value.equal?(probe_group)
end
check("ThreadGroup#enclosed? before enclose", false) { probe_group.enclosed? }
check("ThreadGroup#enclose returns the group", [true, true]) { [probe_group.enclose.equal?(probe_group), probe_group.enclosed?] }
check_raises("ThreadGroup#add from an enclosed group", ThreadError, "can't move from the enclosed thread group") { ThreadGroup.new.add(group_victim) }
check_raises("ThreadGroup#add to an enclosed group", ThreadError, "can't move to the enclosed thread group") { probe_group.add(Thread.current) }
group_victim.kill
group_victim.join
check_raises("Thread::Queue#marshal_dump", TypeError, "can't dump Thread::Queue") { Queue.new.marshal_dump }
check_raises("Thread::ConditionVariable#marshal_dump", TypeError, "can't dump Thread::ConditionVariable") { ConditionVariable.new.marshal_dump }

at_exit do
  ae_queue = Queue.new
  ae_thread = Thread.new(ae_queue) { |queue| queue.pop.to_s + "!" }
  ae_queue.push("done")
  check("Thread#join in at_exit returns the thread", true) { ae_thread.join.equal?(ae_thread) }
  check("Thread#value in at_exit", "done!") { ae_thread.value }
  check("Thread#status in at_exit after join", false) { ae_thread.status }

  ae_queue2 = Queue.new
  ae_thread2 = Thread.new(ae_queue2) { |queue| queue.pop.to_s + "?" }
  ae_queue2.push("wait")
  check("Thread#join with timeout in at_exit returns the thread", true) { ae_thread2.join(5).equal?(ae_thread2) }
  check("Thread#value in at_exit after join with timeout", "wait?") { ae_thread2.value }

  ae_queue3 = Queue.new
  ae_thread3 = Thread.new(ae_queue3) { |queue| queue.pop }
  check("Thread#join with timeout in at_exit expires", nil) { ae_thread3.join(0.01) }
  ae_queue3.push(1)
  check("Thread#value in at_exit after expired join with timeout", 1) { ae_thread3.value }

  check_raises("Thread#join in at_exit re-raises the thread exception", ArgumentError, "at_exit bad") { Thread.new { raise ArgumentError, "at_exit bad" }.join }

  idle_queue = Queue.new
  idle_pool = Array.new(2) { Thread.new(idle_queue) { |queue| while queue.pop; end } }
  check("Thread#join in at_exit while Threads wait in Queue#pop", true) { Thread.new { 1 }.join.is_a?(Thread) }
  check("Thread#value in at_exit while Threads wait in Queue#pop", 2) { Thread.new { 2 }.value }
  check("Thread#join with timeout in at_exit while Threads wait in Queue#pop", true) { Thread.new { 3 }.join(5).is_a?(Thread) }
  check("Thread#join with timeout in at_exit expires while Threads wait in Queue#pop", nil) { Thread.new { sleep 0.3 }.join(0.01) }
  check_raises("Thread#join in at_exit re-raises while Threads wait in Queue#pop", ArgumentError, "pool bad") do
    Thread.report_on_exception = false
    Thread.new { raise ArgumentError, "pool bad" }.join
  end
  idle_pool.size.times { idle_queue.push(nil) }
  check("Thread#join in at_exit joins the Threads that waited in Queue#pop", [true, true]) { idle_pool.map { |thread| thread.join.equal?(thread) } }

  check("Queue#pop in at_exit waits for a Thread", :queued) do
    queue = Queue.new
    Thread.new { sleep 0.02; queue.push(:queued) }
    queue.pop
  end
  check("Queue#pop with timeout in at_exit expires", nil) { Queue.new.pop(timeout: 0.02) }
  check("Queue#pop with timeout in at_exit waits for a Thread", :late) do
    queue = Queue.new
    Thread.new { sleep 0.02; queue.push(:late) }
    queue.pop(timeout: 5)
  end
  check("Queue#pop in at_exit returns nil when a Thread closes the queue", nil) do
    queue = Queue.new
    Thread.new { sleep 0.02; queue.close }
    queue.pop
  end
  check("SizedQueue#push in at_exit waits for a Thread to make room", [1, 2]) do
    queue = SizedQueue.new(1)
    queue.push(1)
    Thread.new { sleep 0.02; queue.pop }
    queue.push(2)
    [1, queue.pop]
  end
  check("Mutex#lock in at_exit waits for a Thread to unlock", true) do
    mutex = Mutex.new
    holder = Thread.new { mutex.synchronize { sleep 0.05 } }
    Thread.pass
    sleep 0.01
    mutex.lock
    mutex.unlock
    holder.join.equal?(holder)
  end
  check("ConditionVariable#wait in at_exit waits for a signal", true) do
    mutex = Mutex.new
    cond = ConditionVariable.new
    Thread.new { sleep 0.02; mutex.synchronize { cond.signal } }
    mutex.synchronize { cond.wait(mutex).is_a?(Integer) }
  end
  check("ConditionVariable#wait with timeout in at_exit expires", nil) do
    mutex = Mutex.new
    mutex.synchronize { ConditionVariable.new.wait(mutex, 0.02) }
  end
  check("Thread.stop in at_exit returns after Thread#wakeup", nil) do
    current = Thread.current
    Thread.new { sleep 0.02; current.wakeup }
    Thread.stop
  end
  check("Mutex#sleep in at_exit returns after Thread#run", true) do
    mutex = Mutex.new
    current = Thread.current
    Thread.new { sleep 0.02; current.run }
    mutex.synchronize { mutex.sleep.is_a?(Integer) }
  end
  check("Kernel#sleep in at_exit lets Threads run", [:ran]) do
    ran = []
    Thread.new { ran << :ran }
    sleep 0.05
    ran
  end
  check("Kernel#sleep in at_exit returns the rounded seconds", 0) { sleep 0.01 }
  check("IO#read in at_exit waits for a Thread to write", "payload") do
    reader, writer = IO.pipe
    Thread.new { sleep 0.02; writer.write("payload"); writer.close }
    reader.read
  end
  check("IO#gets in at_exit waits for a Thread to write", "line\n") do
    reader, writer = IO.pipe
    Thread.new { sleep 0.02; writer.puts("line"); writer.close }
    reader.gets
  end
  check("IO.select in at_exit waits for a Thread to write", true) do
    reader, writer = IO.pipe
    Thread.new { sleep 0.02; writer.write("x") }
    IO.select([reader], nil, nil, 5).is_a?(Array)
  end
  check("Process.detach value in at_exit", true) { Process.detach(spawn("true")).value.success? }
  exit($check_failures == 0 ? 0 : 1)
end

check_finish
