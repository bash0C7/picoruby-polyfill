require_relative "check"

check("Kernel.require returns true the first time for time", true) { Kernel.require "time" }
check("Kernel.require gives Time#httpdate", "Sun, 06 Dec 2026 11:22:33 GMT") { Time.utc(2026, 12, 6, 11, 22, 33).httpdate }
check("Kernel#require returns false after Kernel.require loaded time", false) { require "time" }
check("Kernel.require returns false the second time for time", false) { Kernel.require "time" }

check_finish
