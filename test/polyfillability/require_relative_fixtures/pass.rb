order = []
Thread.new { order << :thread }
Thread.pass until order.size == 1
$require_relative_result = order
