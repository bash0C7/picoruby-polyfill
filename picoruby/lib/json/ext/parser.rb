require "json/common"

module JSON
  module Ext
    class ParserConfig
      class Run
        NUMBERS = JSON::VERSION.split(".").map(&:to_i).freeze
        UNICODE_AT_BACKSLASH = (NUMBERS <=> [2, 19, 0]) >= 0
        CONTROL_ESCAPE_RAISES = (NUMBERS <=> [2, 18, 2]) >= 0
        STRICT = (NUMBERS <=> [3, 0, 0]) >= 0
        INVALID_ESCAPE_OPTION = (NUMBERS <=> [2, 19, 0]) >= 0
        ON_LOAD_PROC_CHECK = (NUMBERS <=> [3, 1, 0]) >= 0
        CHARACTER_COLUMNS = (NUMBERS <=> [3, 1, 0]) >= 0
        UNSET = Object.new.freeze
        CLAMPED = (NUMBERS <=> [2, 19, 8]) >= 0

        def initialize(source, options)
          @json = source
          @size = source.bytesize
          @pos = 0
          @nesting = 0
          @frames = STRICT ? [] : nil
          @max_nesting = options[:max_nesting]
          @allow_nan = options[:allow_nan]
          @allow_trailing_comma = options[:allow_trailing_comma]
          @allow_control_characters = options[:allow_control_characters]
          @symbolize_names = options[:symbolize_names]
          @freeze = options[:freeze]
          @on_load = options[:on_load]
          @allow_invalid_escape = options[:allow_invalid_escape]
          @allow_comments = options[:allow_comments]
          @on_duplicate_key = options[:on_duplicate_key]
          @decimal_class = options[:decimal_class]
          @decimal_method = options[:decimal_method]
        end

        def parse
          value = parse_any
          skip_whitespace
          raise_error("unexpected token at end of stream ", @pos, true) if @pos < @size
          value
        end

        def parse_any
          skip_whitespace
          byte = @json.getbyte(@pos)
          case byte
          when 34
            parse_string(false)
          when 91
            parse_array
          when 123
            parse_object
          when 48, 49, 50, 51, 52, 53, 54, 55, 56, 57
            push_value(parse_number)
          when 45
            if STRICT
              if @allow_nan && @json.getbyte(@pos + 1) == 73
                raise_error("unexpected token ", @pos, true) unless @json.byteslice(@pos, 9) == "-Infinity"
                @pos += 9
                push_value(-Float::INFINITY)
              else
                push_value(parse_number)
              end
            elsif @json.byteslice(@pos + 1, 8) == "Infinity"
              raise_error("unexpected token ", @pos, true) unless @allow_nan
              @pos += 9
              push_value(-Float::INFINITY)
            else
              push_value(parse_number)
            end
          when 110
            parse_literal("null", nil)
          when 116
            parse_literal("true", true)
          when 102
            parse_literal("false", false)
          when 78
            parse_nan_literal("NaN", Float::NAN)
          when 73
            parse_nan_literal("Infinity", Float::INFINITY)
          when nil, 0
            if STRICT && @pos < @size
              raise_error("unexpected NULL byte: ", @pos, true)
            end
            raise_error("unexpected end of input", @pos, false)
          else
            raise_error("unexpected character: ", @pos, true)
          end
        end

        def parse_literal(word, value)
          raise_error("unexpected token ", @pos, true) unless @json.byteslice(@pos, word.bytesize) == word
          @pos += word.bytesize
          push_value(value)
        end

        def parse_nan_literal(word, value)
          raise_error("unexpected token ", @pos, true) unless @allow_nan && @json.byteslice(@pos, word.bytesize) == word
          @pos += word.bytesize
          push_value(value)
        end

        def push_value(value)
          @on_load ? @on_load.call(value) : value
        end

        def skip_whitespace
          json = @json
          pos = @pos
          while true
            byte = json.getbyte(pos)
            if byte == 32 || byte == 10 || byte == 9 || byte == 13
              pos += 1
            elsif byte == 47
              @pos = pos
              skip_comment
              pos = @pos
            else
              break
            end
          end
          @pos = pos
        end

        def skip_comment
          start = @pos
          raise_error("unexpected token ", start, true) if STRICT && !@allow_comments
          @pos += 1
          case @json.getbyte(@pos)
          when 47
            newline = @json.byteindex("\n", @pos)
            @pos = newline ? newline + 1 : @size
          when 42
            @pos += 1
            while true
              star = @json.byteindex("*", @pos)
              raise_error("unterminated comment, expected closing '*/'", start, false) unless star
              @pos = star + 1
              if @json.getbyte(@pos) == 47
                @pos += 1
                break
              end
            end
          else
            raise_error("unexpected token ", start, true)
          end
        end

        def check_nesting
          @nesting += 1
          if @max_nesting != 0 && @max_nesting < @nesting
            raise JSON::NestingError, "nesting of #{@nesting} is too deep"
          end
        end

        def parse_array
          @pos += 1
          skip_whitespace
          if @json.getbyte(@pos) == 93
            @pos += 1
            return push_value(finish_array([]))
          end
          check_nesting
          frame = [:array, 0, :value, nil]
          @frames << frame if STRICT
          result = [parse_any]
          frame[1] = 1
          frame[2] = :comma
          while true
            skip_whitespace
            byte = @json.getbyte(@pos)
            if byte == 44
              @pos += 1
              frame[2] = :value
              if @allow_trailing_comma
                skip_whitespace
                next if @json.getbyte(@pos) == 93
              end
              result << parse_any
              frame[1] += 1
              frame[2] = :comma
            elsif byte == 93
              @pos += 1
              @nesting -= 1
              @frames.pop if STRICT
              return push_value(finish_array(result))
            else
              raise_error("expected ',' or ']' after array value", @pos, false)
            end
          end
        end

        def finish_array(array)
          @freeze ? array.freeze : array
        end

        def parse_object
          start = @pos
          @pos += 1
          skip_whitespace
          if @json.getbyte(@pos) == 125
            @pos += 1
            return push_value(@freeze ? {}.freeze : {})
          end
          check_nesting
          raise_error("expected object key, got ", @pos, true) unless @json.getbyte(@pos) == 34
          result = {}
          count = 1
          duplicate = nil
          frame = [:object, 0, :key, nil]
          @frames << frame if STRICT
          key = parse_string(true)
          frame[1] = 1
          frame[2] = :colon
          frame[3] = key
          skip_whitespace
          raise_error("expected ':' after object key", @pos, false) unless @json.getbyte(@pos) == 58
          @pos += 1
          frame[2] = :value
          value = parse_any
          frame[1] = 2
          frame[2] = :comma
          duplicate = key if @on_duplicate_key != :ignore && duplicate.nil? && result.key?(key)
          result[key] = value
          while true
            skip_whitespace
            byte = @json.getbyte(@pos)
            if byte == 125
              @pos += 1
              @nesting -= 1
              return push_value(finish_object(result, count, start, duplicate))
            elsif byte == 44
              @pos += 1
              frame[2] = :key
              skip_whitespace
              next if @allow_trailing_comma && @json.getbyte(@pos) == 125
              raise_error("expected object key, got: ", @pos, true) unless @json.getbyte(@pos) == 34
              key = parse_string(true)
              frame[1] += 1
              frame[2] = :colon
              frame[3] = key
              skip_whitespace
              raise_error("expected ':' after object key, got: ", @pos, true) unless @json.getbyte(@pos) == 58
              @pos += 1
              frame[2] = :value
              count += 1
              value = parse_any
              frame[1] += 1
              frame[2] = :comma
              duplicate = key if @on_duplicate_key != :ignore && duplicate.nil? && result.key?(key)
              result[key] = value
            else
              raise_error("expected ',' or '}' after object value, got: ", @pos, true)
            end
          end
        end

        def finish_object(hash, count, start, duplicate)
          if hash.size < count && @on_duplicate_key != :ignore
            duplicate = duplicate.to_s if Symbol === duplicate
            line, column = position(start)
            if @on_duplicate_key == :raise
              raise_parse_error("duplicate key #{duplicate.inspect} at line #{line} column #{column}", line, column, duplicate)
            end
            JSON.deprecation_warning("detected duplicate key #{duplicate.inspect} in JSON object. This will raise an error in json 3.0 unless enabled via `allow_duplicate_key: true` at line #{line} column #{column}")
          end
          @frames.pop if STRICT
          @freeze ? hash.freeze : hash
        end

        def parse_string(is_name)
          json = @json
          start = @pos + 1
          pos = start
          escaped = false
          while true
            byte = json.getbyte(pos)
            if byte == 34
              break
            elsif byte == 92
              escaped = true
              pos += 2
            elsif byte.nil?
              raise_error("unexpected end of input, expected closing \"", pos, false)
            elsif byte < 32 && !@allow_control_characters
              raise_error("invalid ASCII control character in string: ", pos, true)
            else
              pos += 1
            end
          end
          string = escaped ? unescape(start, pos) : json.byteslice(start, pos - start)
          @pos = pos + 1
          if is_name && @symbolize_names
            raise EncodingError, "invalid symbol in encoding UTF-8 :#{string.inspect}" unless string.valid_encoding?
            string = string.to_sym
          elsif is_name || @freeze
            string = -string
          end
          push_value(string)
        end

        def unescape(start, stop)
          json = @json
          result = +""
          run = start
          pos = start
          while pos < stop
            if json.getbyte(pos) != 92
              pos += 1
              next
            end
            result << json.byteslice(run, pos - run) if pos > run
            pos += 1
            byte = json.getbyte(pos)
            case byte
            when 34, 47
              run = pos
            when 92
              result << "\\"
              pos += 1
              run = pos
            when 110
              result << "\n"
              pos += 1
              run = pos
            when 114
              result << "\r"
              pos += 1
              run = pos
            when 116
              result << "\t"
              pos += 1
              run = pos
            when 98
              result << "\b"
              pos += 1
              run = pos
            when 102
              result << "\f"
              pos += 1
              run = pos
            when 117
              code = hex4(pos + 1, stop, run)
              pos += 4
              if (code & 0xFC00) == 0xD800
                pos += 1
                if pos <= stop - 6 && json.getbyte(pos) == 92 && json.getbyte(pos + 1) == 117
                  low = hex4(pos + 2, stop, run)
                  raise_error("invalid surrogate pair at ", run, true) if (low & 0xFC00) != 0xDC00
                  code = 0x10000 + ((code & 0x3FF) << 10) + (low & 0x3FF)
                  pos += 5
                else
                  raise_error("incomplete surrogate pair at ", run, true)
                end
              elsif STRICT && (code & 0xFC00) == 0xDC00
                raise_error("unpaired trailing surrogate at ", run, true)
              end
              result << [code].pack("U")
              pos += 1
              run = pos
            else
              raise_error("unexpected end of input, expected closing \"", stop + 1, false) if byte == 0 && STRICT && !CHARACTER_COLUMNS
              if byte < 32 && !@allow_control_characters
                raise_error("Invalid unescaped newline character (\\n) in string: ", pos - 1, true) if byte == 10
                raise_error("Invalid unescaped NULL character (\\0) in string: ", pos - 1, true) if byte == 0 && CHARACTER_COLUMNS
                raise_error("invalid ASCII control character in string: ", pos - 1, true)
              end
              if @allow_invalid_escape
                result << json.byteslice(pos, 1)
                pos += 1
                run = pos
              elsif byte >= 32 || CONTROL_ESCAPE_RAISES
                raise_error("invalid escape character in string: ", pos - 1, true)
              end
            end
          end
          result << json.byteslice(run, stop - run) if stop > run
          result
        end

        def hex4(pos, stop, run)
          raise_error("incomplete unicode character escape sequence at ", UNICODE_AT_BACKSLASH ? pos - 2 : run, true) if pos > stop - 4
          code = 0
          json = @json
          i = 0
          while i < 4
            byte = json.getbyte(pos + i)
            if byte >= 48 && byte <= 57
              code = (code << 4) | (byte - 48)
            elsif byte >= 97 && byte <= 102
              code = (code << 4) | (byte - 87)
            elsif byte >= 65 && byte <= 70
              code = (code << 4) | (byte - 55)
            else
              raise_error("incomplete unicode character escape sequence at ", pos - 2, true)
            end
            i += 1
          end
          code
        end

        def parse_number
          json = @json
          start = @pos
          pos = start
          pos += 1 if json.getbyte(pos) == 45
          digits_start = pos
          pos = skip_digits(pos)
          digits = pos - digits_start
          if (json.getbyte(digits_start) == 48 && digits > 1) || (start != digits_start && digits == 0)
            raise_error("invalid number: ", start, true)
          end
          integer = true
          if json.getbyte(pos) == 46
            integer = false
            fraction_start = pos + 1
            pos = skip_digits(fraction_start)
            raise_error("invalid number: ", start, true) if pos == fraction_start
          end
          byte = json.getbyte(pos)
          if byte == 101 || byte == 69
            integer = false
            pos += 1
            byte = json.getbyte(pos)
            pos += 1 if byte == 43 || byte == 45
            exponent_start = pos
            pos = skip_digits(pos)
            raise_error("invalid number: ", start, true) if pos == exponent_start
          end
          @pos = pos
          text = json.byteslice(start, pos - start)
          return text.to_i if integer
          @decimal_class ? @decimal_class.__send__(@decimal_method, text) : text.to_f
        end

        def skip_digits(pos)
          json = @json
          while true
            byte = json.getbyte(pos)
            break unless byte && byte >= 48 && byte <= 57
            pos += 1
          end
          pos
        end

        def position(at)
          json = @json
          if CHARACTER_COLUMNS
            start = at
            start -= 1 while start > 0 && json.getbyte(start - 1) != 10
            column = json.byteslice(start, at - start).size + 1
            line = 1
            start -= 1
            while start >= 0
              line += 1 if json.getbyte(start) == 10
              start -= 1
            end
            return [line, column]
          end
          index = at
          column = 0
          while index >= 0
            byte = index >= @size ? 0 : json.getbyte(index)
            if byte == 10
              line = 1
              line += 1 if STRICT
              break
            end
            column += 1
            index -= 1
          end
          line ||= 1
          index -= 1
          while index >= 0
            line += 1 if json.getbyte(index) == 10
            index -= 1
          end
          [line, column]
        end

        def fragment(at)
          return "EOF" if at >= @size
          json = @json
          length = 0
          while length < 32
            byte = json.getbyte(at + length)
            break if byte.nil? || byte == 0 || byte == 10 || byte == 32 || byte == 9 || byte == 13
            length += 1
          end
          if length == 0
            rest = json.byteslice(at, @size - at)
            nul = rest.byteindex("\0")
            return nul ? rest.byteslice(0, nul) : rest
          end
          if CHARACTER_COLUMNS
            if length == 32
              length -= 1 while length > 0 && (byte = json.getbyte(at + length)) && byte >= 0x80 && byte < 0xC0
            end
            return "'" + json.byteslice(at, length) + "'"
          end
          while length > 0 && (byte = json.getbyte(at + length - 1)) >= 0x80 && byte < 0xC0
            length -= 1
          end
          length -= 1 if length > 0 && json.getbyte(at + length - 1) >= 0xC0
          "'" + json.byteslice(at, length) + "'"
        end

        def raise_error(message, at, with_fragment)
          at = @size if CLAMPED && at > @size
          line, column = position(at)
          message += fragment(at) if with_fragment
          raise_parse_error("#{message} at line #{line} column #{column}", line, column)
        end

        def raise_parse_error(message, line, column, duplicate = UNSET)
          error = JSON::ParserError.new(message)
          error.instance_variable_set(:@line, line)
          error.instance_variable_set(:@column, column)
          error.instance_variable_set(:@json_path, json_path(duplicate)) if STRICT
          raise error
        end

        def json_path(duplicate)
          path = []
          last = @frames.size - 1
          @frames.each_with_index do |frame, index|
            count = frame[1]
            if frame[0] == :array
              path << (frame[2] == :comma ? count - 1 : count)
            elsif index == last && !UNSET.equal?(duplicate)
              path << duplicate
            elsif count.odd?
              path << frame[3]
            elsif frame[2] == :comma && count >= 2
              path << frame[3]
            else
              break
            end
          end
          path
        end
      end

      private_constant :Run

      def initialize(opts)
        unless opts.nil? || Hash === opts
          raise TypeError, "wrong argument type #{opts.nil? ? 'nil' : opts.class} (expected Hash)"
        end
        @options = {max_nesting: 100, on_duplicate_key: Run::STRICT ? :raise : :deprecated}
        unknown = []
        opts&.each do |key, value|
          case key
          when :max_nesting
            @options[key] = value ? value : 0
          when :allow_nan, :allow_trailing_comma, :allow_control_characters, :symbolize_names, :freeze
            @options[key] = value ? true : false
          when :allow_invalid_escape
            @options[key] = value ? true : false if Run::INVALID_ESCAPE_OPTION
          when :allow_comments
            @options[key] = value ? true : false if Run::STRICT
          when :on_load
            @options[key] = value ? on_load_proc(value) : nil
          when :allow_duplicate_key
            @options[:on_duplicate_key] = value ? :ignore : :raise
          when :decimal_class
            configure_decimal_class(value) if value
          else
            unknown << key if Run::STRICT
          end
        end
        unless unknown.empty?
          raise ArgumentError, "unknown keyword#{unknown.size == 1 ? '' : 's'}: #{unknown.join(', ')}"
        end
        @options[:allow_comments] = true unless Run::STRICT
        @options.freeze
      end

      def parse(source)
        unless String === source
          if source.respond_to?(:to_str)
            source = source.to_str
          else
            name = source.nil? ? "nil" : (source == true ? "true" : (source == false ? "false" : source.class))
            raise TypeError, "no implicit conversion of #{name} into String"
          end
        end
        source = source.dup.force_encoding(Encoding::UTF_8) unless source.encoding == Encoding::UTF_8
        Run.new(source, @options).parse
      end

      private

      def on_load_proc(value)
        return value unless Run::ON_LOAD_PROC_CHECK && !(Proc === value)
        converted = value.respond_to?(:to_proc) ? value.to_proc : nil
        raise TypeError, "on_load must be a Proc" unless Proc === converted
        converted
      end

      def configure_decimal_class(value)
        if value.respond_to?(:try_convert)
          @options[:decimal_class] = value
          @options[:decimal_method] = :try_convert
        elsif value.respond_to?(:new)
          @options[:decimal_class] = value
          @options[:decimal_method] = :new
        elsif Class === value
          name = value.name
          colon = name.rindex(":")
          if colon
            @options[:decimal_class] = Object.const_get(name[0, colon - 1])
            @options[:decimal_method] = name[colon + 1, name.size].to_sym
          else
            @options[:decimal_class] = Kernel
            @options[:decimal_method] = name.to_sym
          end
        end
      end
    end
  end
end
