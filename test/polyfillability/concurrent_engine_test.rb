require_relative "check"
require "rbconfig"
require "concurrent/utility/engine"

check("Concurrent::Utility::EngineDetector#on_cruby?", true) { Concurrent.on_cruby? }
check("Concurrent::Utility::EngineDetector#on_jruby?", false) { Concurrent.on_jruby? }
check("Concurrent::Utility::EngineDetector#on_truffleruby?", false) { Concurrent.on_truffleruby? }
check("Concurrent::Utility::EngineDetector#on_windows?", false) { Concurrent.on_windows? }
check("Concurrent::Utility::EngineDetector#on_osx?", true) { Concurrent.on_osx? }
check("Concurrent::Utility::EngineDetector#on_linux?", false) { Concurrent.on_linux? }
check("Concurrent::Utility::EngineDetector#ruby_version", [true, false, true, false, true, false]) do
  [Concurrent.ruby_version("4.0.5", :==, 4, 0, 5), Concurrent.ruby_version("4.0.5", :==, 4, 0, 6),
   Concurrent.ruby_version("4.0.5", :>=, 4, 0, 5), Concurrent.ruby_version("4.0.5", :>, 4, 0, 5),
   Concurrent.ruby_version("4.0.5", :<=, 4, 1, 0), Concurrent.ruby_version("4.0.5", :<, 4, 0, 5)]
end
check("Concurrent::Utility::EngineDetector#ruby_version with the running version", true) { Concurrent.ruby_version(:>=, 1, 0, 0) }
check_raises("Concurrent::Utility::EngineDetector#ruby_version with an unknown comparison", KeyError) { Concurrent.ruby_version("4.0.5", :!=, 4, 0, 5) }

check_finish
