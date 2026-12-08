t = Thread.new { 6 * 7 + 2 }
t.join
$require_relative_result = t.value
