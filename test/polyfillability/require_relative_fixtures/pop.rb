q = Queue.new
Thread.new { q.push 42 }
$require_relative_result = q.pop
