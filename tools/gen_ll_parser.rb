require "prism"
require "rbconfig"
require "tmpdir"

grammar, output = ARGV
abort "usage: ruby tools/gen_ll_parser.rb <grammar.rll> <output.rb>" unless grammar && output

gem "ruby-ll", "2.1.4"
compiler = Gem::Specification.find_by_name("ruby-ll").bin_file("ruby-ll")

Dir.mktmpdir do |dir|
  generated = File.join(dir, "parser.rb")
  system(RbConfig.ruby, compiler, grammar, "-o", generated, exception: true)
  source = File.read(generated)
  Prism.parse(source).comments.reverse_each do |comment|
    location = comment.location
    from = location.start_offset
    from -= 1 while from > 0 && source.getbyte(from - 1) == 32
    to = location.end_offset
    to += 1 if from == 0 || source.getbyte(from - 1) == 10
    source.bytesplice(from, to - from, "")
  end
  File.write(output, source.gsub(/\n{3,}/, "\n\n"))
end
