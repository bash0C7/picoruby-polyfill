task test: ["test:polyfillability"]

namespace :test do
  task :polyfillability do
    sh({ "BUNDLE_GEMFILE" => File.join(__dir__, "Gemfile") }, "bundle", "install", "--quiet")
    ruby File.join(__dir__, "test/polyfillability/run.rb")
  end
end
