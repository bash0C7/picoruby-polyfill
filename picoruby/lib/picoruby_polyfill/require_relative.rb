module Kernel
  private

  def require_relative(path)
    location = caller_locations(1, 1)[0]
    file = location && location.path
    raise LoadError, "cannot infer basepath" if file.nil? || file == "(eval)" || file == "(unknown)"
    file = File.realpath(file) if File.exist?(file)
    require(File.expand_path(path, File.dirname(file)))
  end
end
