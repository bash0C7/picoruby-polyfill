require_relative "check"

check("io/nonblock require returns true the first time", true) { require "io/nonblock" }
check("io/nonblock require returns false the second time", false) { require "io/nonblock" }
