require "pathname"

UNARY_INPUTS = ["", ".", "..", "/", "//", "///", "a", "a/", "a//", "a/b", "a/b/", "/a", "/a/", "/a/b/c", "a/./b", "a/../b", "a/b/..", "a/b/../..", "a/..", "../a", "../..", "/..", "/../a", "./a", "./", "a/../..", "a//b", "//a", "a/.", "a/b/.", "/.", "foo.rb", "a/foo.rb", "a/.hidden", ".hidden.rb", "a.b.c", "a.", "a/b.", "x/y/"]

BINARY_INPUTS = ["", ".", "..", "/", "a", "a/", "a/b", "/a", "/a/b/c", "a/../b", "../a", "./a", "//a", "a/.."]

unary_methods = {
  cleanpath: ->(pn) { pn.cleanpath.to_s },
  cleanpath_symlink: ->(pn) { pn.cleanpath(true).to_s },
  parent: ->(pn) { pn.parent.to_s },
  basename: ->(pn) { pn.basename.to_s },
  basename_ext: ->(pn) { pn.basename(".rb").to_s },
  dirname: ->(pn) { pn.dirname.to_s },
  extname: ->(pn) { pn.extname },
  root: ->(pn) { pn.root? },
  absolute: ->(pn) { pn.absolute? },
  relative: ->(pn) { pn.relative? },
  each_filename: ->(pn) { pn.each_filename.to_a },
  ascend: ->(pn) { pn.ascend.to_a.map(&:to_s) },
  descend: ->(pn) { pn.descend.to_a.map(&:to_s) },
  sub_ext: ->(pn) { pn.sub_ext(".x").to_s },
  sub_ext_empty: ->(pn) { pn.sub_ext("").to_s },
  split: ->(pn) { pn.split.map(&:to_s) },
  expand_path: ->(pn) { pn.expand_path("/r").to_s },
  inspect: ->(pn) { pn.inspect },
  sub: ->(pn) { pn.sub("a", "Z").to_s },
  join: ->(pn) { pn.join("a", "../b").to_s }
}

binary_methods = {
  plus: ->(a, b) { (Pathname.new(a) + b).to_s },
  slash: ->(a, b) { (Pathname.new(a) / Pathname.new(b)).to_s },
  join: ->(a, b) { Pathname.new(a).join(b).to_s },
  relative_path_from: lambda { |a, b|
    begin
      Pathname.new(a).relative_path_from(Pathname.new(b)).to_s
    rescue ArgumentError => e
      "ERR #{e.message}"
    end
  },
  compare: ->(a, b) { Pathname.new(a) <=> Pathname.new(b) },
  equal: ->(a, b) { Pathname.new(a) == Pathname.new(b) }
}

out = []
out << "UNARY_INPUTS = #{UNARY_INPUTS.inspect}"
out << "BINARY_INPUTS = #{BINARY_INPUTS.inspect}"
out << "UNARY = {"
unary_methods.each do |name, fn|
  out << "  #{name}: #{UNARY_INPUTS.map { |i| fn.call(Pathname.new(i)) }.inspect},"
end
out << "}"
out << "BINARY = {"
binary_methods.each do |name, fn|
  rows = BINARY_INPUTS.map { |a| BINARY_INPUTS.map { |b| fn.call(a, b) } }
  out << "  #{name}: ["
  rows.each { |row| out << "    #{row.inspect}," }
  out << "  ],"
end
out << "}"

File.write(File.join(__dir__, "pathname_cases.rb"), out.join("\n") + "\n")
