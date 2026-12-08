require_relative "check"

check("Kernel#require returns true the first time for time", true) { require "time" }
check("Kernel#require returns false the second time for time", false) { require "time" }

t = Time.utc(2026, 12, 6, 11, 22, 33)

check("Time#httpdate formats an HTTP date", "Sun, 06 Dec 2026 11:22:33 GMT") { t.httpdate }
check("Time#rfc2822 formats an RFC 2822 date", "Sun, 06 Dec 2026 11:22:33 -0000") { t.rfc2822 }
check("Time#xmlschema formats an XML Schema date", "2026-12-06T11:22:33Z") { t.xmlschema }
check("Time#iso8601 formats with fractional digits", "2026-12-06T11:22:33.000Z") { t.iso8601(3) }
check("Time.httpdate parses an HTTP date", t.to_i) { Time.httpdate("Sun, 06 Dec 2026 11:22:33 GMT").to_i }
check("Time.rfc2822 parses an RFC 2822 date", t.to_i) { Time.rfc2822("Sun, 06 Dec 2026 11:22:33 +0000").to_i }
check("Time.iso8601 parses an ISO 8601 date", t.to_i) { Time.iso8601("2026-12-06T11:22:33Z").to_i }
check("Time.parse parses a date string", t.to_i) { Time.parse("2026-12-06 11:22:33 UTC").to_i }
check("Time#rfc822 formats an RFC 2822 date", "Sun, 06 Dec 2026 11:22:33 -0000") { t.rfc822 }
check("Time.rfc822 parses an RFC 2822 date", t.to_i) { Time.rfc822("Sun, 06 Dec 2026 11:22:33 +0000").to_i }
check("Time.xmlschema parses an XML Schema date", t.to_i) { Time.xmlschema("2026-12-06T11:22:33Z").to_i }
check("Time.strptime parses with a format", t.to_i) { Time.strptime("2026-12-06 20:22:33 +0900", "%Y-%m-%d %H:%M:%S %z").to_i }
check_raises("Time.strptime raises on a string the format does not match", ArgumentError, "invalid date or strptime format - 'nope' '%Y'") { Time.strptime("nope", "%Y") }
check("Time.zone_offset reads zone names and offsets", [32400, 19800, 0, nil]) { %w[JST +0530 UTC XYZ].map { |zone| Time.zone_offset(zone) } }

check("Kernel.require exists as a module function", [true, true]) do
  [Kernel.respond_to?(:require), Kernel.private_method_defined?(:require)]
end

module Kernel
  module_function

  alias_method :time_test_original_require, :require
  class << self
    alias_method :time_test_original_require, :require
  end

  def require(path)
    time_test_original_require(path)
  end
end

check("Kernel.require through a Zeitwerk style wrapper loads a file", [true, true]) do
  [Kernel.require(File.join(__dir__, "time_fixtures", "wrapped.rb")), $time_fixture_loaded]
end

check_finish
