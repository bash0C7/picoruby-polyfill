require "prism"

class Collector < Prism::Visitor
  attr_reader :defs, :calls, :gvars, :consts

  def initialize(path)
    @path = path
    @scope = []
    @singleton = false
    @defs = []
    @calls = []
    @gvars = []
    @consts = []
  end

  def visit_constant_path_node(node)
    @consts << [node.slice, node.location.start_line]
    super
  end

  %i[read write operator_write and_write or_write target].each do |kind|
    define_method(:"visit_global_variable_#{kind}_node") do |node|
      @gvars << [node.name.to_s, kind.to_s, node.location.start_line]
      super(node)
    end
  end

  def visit_class_node(node)
    within(node.constant_path.slice) { super }
  end

  def visit_module_node(node)
    within(node.constant_path.slice) { super }
  end

  def visit_singleton_class_node(node)
    was = @singleton
    @singleton = true
    super
    @singleton = was
  end

  def visit_alias_global_variable_node(node)
    @gvars << [node.new_name.slice, "alias #{node.old_name.slice}", node.location.start_line]
    super
  end

  def visit_def_node(node)
    sep = node.receiver || @singleton ? "." : "#"
    @defs << [owner, sep, node.name.to_s, node.location.start_line]
    super
  end

  def visit_alias_method_node(node)
    @defs << [owner, @singleton ? "." : "#", node.new_name.slice.delete_prefix(":"), node.location.start_line]
    super
  end

  def visit_call_node(node)
    if node.receiver.nil? && %i[attr_accessor attr_reader attr_writer alias_method].include?(node.name)
      args = node.arguments ? node.arguments.arguments : []
      names = node.name == :alias_method ? args.first(1) : args
      names.each do |arg|
        next unless arg.respond_to?(:unescaped)
        name = arg.unescaped
        @defs << [owner, "#", name, node.location.start_line] unless node.name == :attr_writer
        @defs << [owner, "#", "#{name}=", node.location.start_line] if %i[attr_accessor attr_writer].include?(node.name)
      end
    end
    @calls << [node.name.to_s, node.receiver&.slice, node.arguments&.slice, node.location.start_line]
    super
  end

  private

  def owner
    @scope.empty? ? "Object" : @scope.join("::")
  end

  def within(name)
    @scope.push(name)
    yield
    @scope.pop
  end
end

mode, *rest = ARGV
names = []
if (i = rest.index("--"))
  names = rest[(i + 1)..]
  rest = rest[0...i]
end

rest = rest.flat_map { |path| File.directory?(path) ? Dir.glob(File.join(path, "**", "*.rb")).sort : [path] }
rest.each do |path|
  collector = Collector.new(path)
  Prism.parse_file(path).value.accept(collector)
  case mode
  when "defs"
    collector.defs.each { |o, sep, name, line| puts "#{o}#{sep}#{name}\t#{path}:#{line}" }
  when "calls"
    collector.calls.each do |name, recv, args, line|
      next unless names.empty? || names.include?(name)
      puts "#{name}\trecv=#{recv.inspect}\targs=#{args.inspect}\t#{path}:#{line}"
    end
  when "call-names"
    collector.calls.each { |name, _, _, _| puts name }
  when "gvars"
    collector.gvars.each do |name, kind, line|
      next unless names.empty? || names.include?(name)
      puts "#{name}\t#{kind}\t#{path}:#{line}"
    end
  when "consts"
    collector.consts.each do |name, line|
      next unless names.empty? || names.any? { |prefix| name.start_with?(prefix) }
      puts "#{name}\t#{path}:#{line}"
    end
  end
end
