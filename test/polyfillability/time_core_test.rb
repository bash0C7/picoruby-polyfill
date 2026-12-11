require_relative "check"

t = Time.at(1_000_000_000, 123456, :usec).utc

check("Time#tv_sec returns the seconds since the epoch", 1_000_000_000) { t.tv_sec }
check("Time#tv_usec returns the microseconds", 123456) { t.tv_usec }
check("Time#tv_nsec returns the nanoseconds", 123456000) { t.tv_nsec }
check("Time#tv_sec truncates toward the second", [1, 0]) { [Time.at(1.9).tv_sec, Time.at(1).tv_usec] }

check_finish
