def require_relative_fixture_via_method
  [1].each { require_relative "join_method" }
end

require_relative_fixture_via_method
