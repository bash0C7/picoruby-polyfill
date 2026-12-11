require "rubygems"

JAVA = ARGV[0] || File.join(Gem::Specification.find_by_name("oga", "3.4").gem_dir, "ext/java/org/liboga/xml/Lexer.java")
OUT = File.expand_path("../picoruby/lib/liboga.rb", __dir__)
PER_LINE = 16

source = File.read(JAVA)

TABLES = %w[actions key_offsets trans_keys single_lengths range_lengths index_offsets trans_targs trans_actions to_state_actions from_state_actions eof_trans]

tables = TABLES.to_h do |name|
  body = source[/init__java_lexer_#{name}_0\(\)\s*\{\s*return new \w+ \[\] \{(.*?)\};/m, 1] or abort("table #{name} not found")
  [name, body.scan(/-?\d+/).map(&:to_i)]
end

abort("to-state action list is not ts reset") unless tables["actions"][3, 2] == [1, 2] && (tables["to_state_actions"].uniq - [0, 3]).empty?
abort("from-state action list is not ts set") unless tables["actions"][5, 2] == [1, 3] && (tables["from_state_actions"].uniq - [0, 5]).empty?

start = source[/java_lexer_start = (\d+);/, 1].to_i
error = source[/java_lexer_error = (\d+);/, 1].to_i

region = source[/_java_lexer_trans_actions\[_trans\] != 0.*?\n(case 2:)/m] or abort("action region not found")
heads = []
last = -1
region.to_enum(:scan, /^\tcase (\d+):\n/).each do
  m = Regexp.last_match
  id = m[1].to_i
  next unless id > last
  last = id
  heads << [id, m.begin(0), m.end(0)]
end
tail = region.index(/^case 2:/)
cases = {}
heads.each_with_index do |(id, _start, body_start), i|
  body_end = i + 1 < heads.size ? heads[i + 1][1] : tail
  body = region[body_start...body_end].sub(/\tbreak;\n\z/, "")
  cases[id] = body.lines.reject { |l| l.start_with?("//") }.join
end

def method_slice(name, from, to)
  length = case [from, to]
           when ["ts", "te"] then "te - ts"
           when ["ts", "mark"] then "mark - ts"
           when ["ts", "te - 1"] then "te - ts - 1"
           when ["ts + 2", "te"] then "te - ts - 2"
           else abort("callback range #{from}, #{to} not handled")
           end
  "#{name}(data.byteslice(#{from}, #{length}))"
end

def translate_statements(text)
  t = text.dup
  t.gsub!(%r{/\*.*?\*/}m, "")
  t.gsub!(/callback_simple\(id_(\w+)\);/, '\1;')
  t.gsub!(/callback\(id_(\w+), data, encoding, ([^,]+), ([^)]+?)\);/) { "#{method_slice($1, $2.strip, $3.strip)};" }
  t.gsub!(/advance_line\(([^)]*)\);/, 'advance_line(\1);')
  t.gsub!(/\{\( this\.stack\)\[\( this\.top\)\+\+\] = \( this\.cs\); \( this\.cs\) = (\d+); _goto_targ = 2; if \(true\) continue _goto;\}/, 'stack[top] = cs; top += 1; cs = \1; _goto_level = L_AGAIN; break;')
  t.gsub!(/\{\( this\.cs\) = \( this\.stack\)\[--\( this\.top\)\];_goto_targ = 2; if \(true\) continue _goto;\}/, 'top -= 1; cs = stack[top]; _goto_level = L_AGAIN; break;')
  t.gsub!(/\( this\.cs\) = (\d+);/, 'cs = \1;')
  t.gsub!(/\( this\.act\) = (\d+);/, 'act = \1;')
  t.gsub!(/p--;/, "p -= 1;")
  t.gsub!(/lines\+\+/, "lines += 1")
  t.gsub!(/data\[p\] == '\\n'/, "data.getbyte(p) == 10")
  t.gsub!(/html_script_p\(\)/, "html_script?")
  t.gsub!(/html_style_p\(\)/, "html_style?")
  t.gsub!(/p\s+= mark - 1;/, "p = mark - 1;")
  t
end

def render(code)
  out = []
  depth = 0
  tokens = code.gsub(/\s*\n\s*/, "\n").split(/;|\n/).map(&:strip).reject(&:empty?)
  tokens.each_with_index do |tok, i|
    case tok
    when "{" then next
    when "}"
      nxt = tokens[(i + 1)..].find { |x| x != "{" }
      next if nxt && nxt.start_with?("else")
      depth -= 1
      out << "#{"  " * depth}end"
    when /\Aif \( (.*) \)\z/
      out << "#{"  " * depth}if #{$1}"
      depth += 1
    when /\Aelse if \( (.*) \)\z/
      out << "#{"  " * (depth - 1)}elsif #{$1}"
    when "else"
      out << "#{"  " * (depth - 1)}else"
    else
      out << "#{"  " * depth}#{tok}"
    end
  end
  out
end

def action_body(id, text)
  t = text.strip
  case t
  when /\A\{\s*if \( data\[p\] == '\\n' \) lines\+\+;\s*\}\z/
    ["lines += 1 if data.getbyte(p) == 10"]
  when /\A\{te = p\+1;\{(.*)\}\}\z/m
    ["te = p + 1"] + render(translate_statements($1))
  when /\A\{te = p;p--;\{(.*)\}\}\z/m
    ["te = p", "p -= 1"] + render(translate_statements($1))
  when /\A\{\{p = \(\(te\)\)-1;\}\{(.*)\}\}\z/m
    ["p = te - 1"] + render(translate_statements($1))
  when /\A\{te = p\+1;\}\z/ then ["te = p + 1"]
  when /\A\{te = p;p--;\}\z/ then ["te = p", "p -= 1"]
  when /\A\{\{p = \(\(te\)\)-1;\}\}\z/ then ["p = te - 1"]
  when /\A\{\s*mark = p;\s*\}\z/ then ["mark = p"]
  when /\A\{\( this\.act\) = (\d+);\}\z/ then ["act = #{$1}"]
  when /\A\{\s*switch\( \( this\.act\) \) \{(.*)\}\s*\}\z/m
    branches = $1.scan(/case (\d+):\n\s*\{\{p = \(\(te\)\)-1;\}(.*?)\n\s*\}\n\s*break;/m)
    abort("action #{id}: act switch not parsed") if branches.empty?
    lines = ["case act"]
    branches.each do |n, body|
      lines << "when #{n}"
      lines << "  p = te - 1"
      render(translate_statements(body)).each { |l| lines << "  #{l}" }
    end
    lines << "end"
    lines
  else
    abort("action #{id}: unrecognised form\n#{t}")
  end
end

def array_literal(name, values)
  rows = values.each_slice(PER_LINE).map { |row| "    #{row.join(', ')}" }
  "  LIBOGA_#{name.upcase} = [\n#{rows.join(",\n")}\n  ]\n"
end

out = +"class Oga::XML::Lexer\n"
TABLES.each { |name| out << array_literal(name, tables[name]) << "\n" }
out << "  LIBOGA_START = #{start}\n  LIBOGA_ERROR = #{error}\n\n"

out << <<~RUBY.gsub(/^(?=.)/, "  ")
  def reset_native
    @liboga_state = [LIBOGA_START, 0, 0, 0, [0, 0, 0, 0]]
    nil
  end

  def advance_native(data_block)
    html_p = html? == true
    data = data_block
    unless data.is_a?(String)
      unless data.respond_to?(:to_str)
        shown = data.nil? ? "nil" : data == true ? "true" : data == false ? "false" : data.class.to_s
        raise TypeError, "no implicit conversion of \#{shown} into String"
      end
      data = data.to_str
    end
    raise ArgumentError, "string contains null byte" if data.include?("\\0")

    actions = LIBOGA_ACTIONS
    key_offsets = LIBOGA_KEY_OFFSETS
    trans_keys = LIBOGA_TRANS_KEYS
    single_lengths = LIBOGA_SINGLE_LENGTHS
    range_lengths = LIBOGA_RANGE_LENGTHS
    index_offsets = LIBOGA_INDEX_OFFSETS
    trans_targs = LIBOGA_TRANS_TARGS
    trans_actions = LIBOGA_TRANS_ACTIONS
    to_state_actions = LIBOGA_TO_STATE_ACTIONS
    from_state_actions = LIBOGA_FROM_STATE_ACTIONS
    eof_trans = LIBOGA_EOF_TRANS

    state = @liboga_state
    cs = state[0]
    act = state[1]
    lines = state[2]
    top = state[3]
    stack = state[4]

    p = 0
    pe = data.bytesize
    eof = pe
    ts = 0
    te = 0
    mark = 0
    trans = 0

    l_start = 0
    l_resume = 10
    l_trans = 15
    l_again = 20
    l_test_eof = 30
    l_out = 40
    _goto_level = l_start

    begin
      while true
        if _goto_level <= l_start
          if p == pe
            _goto_level = l_test_eof
            next
          end
          if cs == 0
            _goto_level = l_out
            next
          end
        end

        if _goto_level <= l_resume
          ts = p if from_state_actions[cs] == 5

          byte = data.getbyte(p)
          keys = key_offsets[cs]
          trans = index_offsets[cs]
          found = false
          klen = single_lengths[cs]
          if klen > 0
            lower = keys
            upper = keys + klen - 1
            while upper >= lower
              mid = lower + ((upper - lower) >> 1)
              key = trans_keys[mid]
              if byte < key
                upper = mid - 1
              elsif byte > key
                lower = mid + 1
              else
                trans += mid - keys
                found = true
                break
              end
            end
            unless found
              keys += klen
              trans += klen
            end
          end
          unless found
            klen = range_lengths[cs]
            if klen > 0
              lower = keys
              upper = keys + (klen << 1) - 2
              while upper >= lower
                mid = lower + (((upper - lower) >> 1) & ~1)
                if byte < trans_keys[mid]
                  upper = mid - 2
                elsif byte > trans_keys[mid + 1]
                  lower = mid + 2
                else
                  trans += (mid - keys) >> 1
                  found = true
                  break
                end
              end
              trans += klen unless found
            end
          end
        end

        if _goto_level <= l_trans
          cs = trans_targs[trans]
          if trans_actions[trans] != 0
            acts = trans_actions[trans]
            nacts = actions[acts]
            acts += 1
            while nacts > 0
              nacts -= 1
              id = actions[acts]
              acts += 1
              case id
  RUBY

cases.each do |id, text|
  out << "              when #{id}\n"
  action_body(id, text).each { |l| out << "                #{l}\n" }
end

out << <<~RUBY.gsub(/^(?=.)/, "  ")
              end
            end
          end
        end

        if _goto_level <= l_again
          ts = 0 if to_state_actions[cs] == 3
          if cs == 0
            _goto_level = l_out
            next
          end
          p += 1
          if p != pe
            _goto_level = l_resume
            next
          end
        end

        if _goto_level <= l_test_eof
          if p == eof
            if eof_trans[cs] > 0
              trans = eof_trans[cs] - 1
              _goto_level = l_trans
              next
            end
          end
        end

        break
      end
      state[2] = lines
    ensure
      state[0] = cs
      state[1] = act
      state[3] = top
    end

    nil
  end
RUBY

out << "end\n"
out.gsub!("L_AGAIN", "l_again")
File.write(OUT, out)
puts "wrote #{OUT}"
