require_relative "check"

check("RUBY_RELEASE_DATE is a date string", true) { RUBY_RELEASE_DATE.match?(/\A\d{4}-\d{2}-\d{2}\z/) }
check("RUBY_RELEASE_DATE is frozen", true) { RUBY_RELEASE_DATE.frozen? }
check("RUBY_REVISION is a non-empty string", true) { String === RUBY_REVISION && !RUBY_REVISION.empty? }
check("RUBY_REVISION is frozen", true) { RUBY_REVISION.frozen? }
check("RUBY_COPYRIGHT names the engine", true) { RUBY_COPYRIGHT.start_with?("#{RUBY_ENGINE} - Copyright") }
check("RUBY_COPYRIGHT is frozen", true) { RUBY_COPYRIGHT.frozen? }
