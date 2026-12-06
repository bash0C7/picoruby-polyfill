t = Thread.new { 6 * 7 + 1 }
t.join
$require_relative_result = t.value
