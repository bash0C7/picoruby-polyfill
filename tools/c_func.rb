require "tree_sitter"

LIB = ENV.fetch("TREE_SITTER_C", "/Users/bash/dev/src/github.com/bash0C7/picoruby-ble-pr427-rig/air/graph/libtree-sitter-c.dylib")
PREPROC = %w[preproc_if preproc_ifdef preproc_elif preproc_elifdef preproc_else].freeze

mode, path, *names = ARGV
parser = TreeSitter::Parser.new
parser.language = TreeSitter::Language.load("c", LIB)
src = File.binread(path)
root = parser.parse_string(nil, src).root_node

def text(src, node)
  src.byteslice(node.start_byte, node.end_byte - node.start_byte)
end

def walk(node, chain, &block)
  yield node, chain
  next_chain = PREPROC.include?(node.type.to_s) ? chain + [node] : chain
  node.child_count.times { |i| walk(node.child(i), next_chain, &block) }
end

def condition(src, node)
  case node.type.to_s
  when "preproc_ifdef"
    "#{text(src, node.child(0))} #{text(src, node.child_by_field_name('name'))}"
  when "preproc_else"
    "#else"
  else
    c = node.child_by_field_name("condition")
    "#{text(src, node.child(0))} #{c ? text(src, c) : ''}"
  end
end

def declarator_name(src, node)
  d = node.child_by_field_name("declarator")
  d = d.child_by_field_name("declarator") while d && d.type.to_s != "identifier" && d.child_by_field_name("declarator")
  d ? text(src, d) : nil
end

def where(src, chain)
  chain.map { |c| "L#{c.start_point.row + 1} #{condition(src, c)}" }.join(" > ")
end

case mode
when "list"
  walk(root, []) do |node, chain|
    next unless node.type.to_s == "function_definition"
    puts "#{node.start_point.row + 1}-#{node.end_point.row + 1} #{declarator_name(src, node)}  [#{where(src, chain)}]"
  end
when "func"
  walk(root, []) do |node, chain|
    next unless node.type.to_s == "function_definition" && names.include?(declarator_name(src, node))
    puts "== #{path}:#{node.start_point.row + 1}-#{node.end_point.row + 1} #{declarator_name(src, node)}"
    puts "== enclosed by: #{where(src, chain)}" unless chain.empty?
    comments = []
    prev = node.prev_sibling
    while prev && prev.type.to_s == "comment"
      comments.unshift(prev)
      prev = prev.prev_sibling
    end
    comments.each do |c|
      first = c.start_point.row + 1
      text(src, c).lines.each_with_index { |l, i| puts format("%5d  %s", first + i, l.chomp) }
    end
    first = node.start_point.row + 1
    text(src, node).lines.each_with_index { |l, i| puts format("%5d  %s", first + i, l.chomp) }
  end
when "decls"
  walk(root, []) do |node, _chain|
    next unless node.type.to_s == "declaration"
    stack = [node]
    until stack.empty?
      n = stack.pop
      if n.type.to_s == "function_declarator"
        puts "#{node.start_point.row + 1} #{text(src, n.child_by_field_name('declarator'))}"
        break
      end
      n.child_count.times { |i| stack.push(n.child(i)) }
    end
  end
when "calls"
  current = nil
  walk(root, []) do |node, chain|
    current = declarator_name(src, node) if node.type.to_s == "function_definition"
    next unless node.type.to_s == "call_expression"
    callee = text(src, node.child_by_field_name("function"))
    next unless names.include?(callee)
    puts "#{node.start_point.row + 1} in #{current}: #{text(src, node).lines.first.chomp}  [#{where(src, chain)}]"
  end
when "assign"
  current = nil
  walk(root, []) do |node, chain|
    current = declarator_name(src, node) if node.type.to_s == "function_definition"
    t = node.type.to_s
    lhs = if t == "assignment_expression"
      node.child_by_field_name("left")
    elsif t == "update_expression"
      node.child_by_field_name("argument")
    end
    next unless lhs && names.include?(text(src, lhs).gsub(/\s+/, ""))
    puts "#{node.start_point.row + 1} in #{current}: #{text(src, node).gsub(/\s+/, ' ')}  [#{where(src, chain)}]"
  end
when "macro"
  prefix, *needles = names
  walk(root, []) do |node, chain|
    body = text(src, node)
    next unless body.start_with?(prefix)
    parent = node.parent
    next if parent && text(src, parent).start_with?(prefix)
    next unless needles.empty? || needles.any? { |n| body.include?(n) }
    puts "#{node.start_point.row + 1} #{node.type} #{body.gsub(/\s+/, ' ')}  [#{where(src, chain)}]"
  end
when "preproc"
  walk(root, []) do |node, chain|
    t = node.type.to_s
    if %w[preproc_include preproc_def preproc_function_def].include?(t)
      line = text(src, node).lines.first.chomp
      next unless names.empty? || names.any? { |n| line.include?(n) }
      puts "#{node.start_point.row + 1} #{line}  [#{where(src, chain)}]"
    elsif PREPROC.include?(t)
      cond = condition(src, node)
      next unless names.empty? || names.any? { |n| cond.include?(n) }
      puts "#{node.start_point.row + 1} #{cond}"
    end
  end
end
