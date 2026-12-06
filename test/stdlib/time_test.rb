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

check_finish
