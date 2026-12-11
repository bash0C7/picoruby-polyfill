require "json/common"

module JSON
  module Ext
    module Generator
      class State
        NUMBERS = JSON::VERSION.split(".").map(&:to_i).freeze
        DEPTH_CHECK = (NUMBERS <=> [2, 19, 0]) >= 0
        V3 = (NUMBERS <=> [3, 0, 0]) >= 0
        V31 = (NUMBERS <=> [3, 1, 0]) >= 0
        V32 = (NUMBERS <=> [3, 2, 0]) >= 0

        private_constant :NUMBERS, :DEPTH_CHECK, :V3, :V31, :V32

        class Writer
          HEX = "0123456789abcdef"
          ESCAPES = Array.new(128) do |byte|
            case byte
            when 34 then "\\\""
            when 92 then "\\\\"
            when 8 then "\\b"
            when 12 then "\\f"
            when 10 then "\\n"
            when 13 then "\\r"
            when 9 then "\\t"
            else
              byte < 32 ? "\\u00#{HEX[byte >> 4]}#{HEX[byte & 15]}" : nil
            end
          end.freeze
          SCRIPT_SAFE_ESCAPES = ESCAPES.dup.tap { |table| table[47] = "\\/" }.freeze

          def initialize(state)
            @state = state
            @indent = state.instance_variable_get(:@indent)
            @space = state.instance_variable_get(:@space)
            @space_before = state.instance_variable_get(:@space_before)
            @object_nl = state.instance_variable_get(:@object_nl)
            @array_nl = state.instance_variable_get(:@array_nl)
            @as_json = state.instance_variable_get(:@as_json)
            @max_nesting = state.max_nesting
            @allow_nan = state.allow_nan?
            @ascii_only = state.ascii_only?
            @script_safe = state.script_safe?
            @strict = state.strict?
            @on_duplicate_key = state.__send__(:allow_duplicate_key?)
            @sort_keys = state.instance_variable_get(:@sort_keys)
            @rfc8785 = state.instance_variable_get(:@rfc8785)
            @escapes = @script_safe && !V32 ? SCRIPT_SAFE_ESCAPES : ESCAPES
            @fragment = JSON::Fragment
            @spilled = nil
          end

          def generate(object, depth, kind)
            buffer = +""
            case kind
            when :value
              generate_value(buffer, object, depth, true)
            when :value_no_fallback
              generate_value(buffer, object, depth, false)
            when :object
              generate_object(buffer, object, depth)
            when :array
              generate_array(buffer, object, depth)
            when :string
              generate_string(buffer, object)
            when :float
              generate_float(buffer, object, depth)
            end
            buffer
          end

          def generate_value(buffer, object, depth, fallback)
            as_json_called = false
            while true
              handled = true
              case object
              when nil
                buffer << "null"
              when true
                buffer << "true"
              when false
                buffer << "false"
              when Integer
                buffer << (@rfc8785 ? rfc8785_number(object) : object.to_s)
              when Float
                generate_float(buffer, object, depth)
              when Symbol
                if @strict
                  generate_string(buffer, object.to_s)
                else
                  handled = false
                end
              when String
                if fallback && object.class != String
                  handled = false
                elsif valid_string?(object)
                  append_string(buffer, object)
                elsif as_json_called
                  raise_generator_error(object, "source sequence is illegal/malformed utf-8")
                else
                  object = ensure_valid_encoding(object, false, false)
                  as_json_called = true
                  next
                end
              when Hash
                if fallback && object.class != Hash
                  handled = false
                else
                  generate_object(buffer, object, depth)
                end
              when Array
                if fallback && object.class != Array
                  handled = false
                else
                  generate_array(buffer, object, depth)
                end
              else
                if object.class == @fragment
                  buffer << object.json
                else
                  handled = false
                end
              end
              return if handled
              if @strict
                if @as_json && !as_json_called
                  object = call_as_json(object, false)
                  as_json_called = true
                  next
                end
                raise_generator_error(object, "#{object.class} not allowed in JSON")
              end
              generate_fallback(buffer, object, depth)
              return
            end
          end

          def generate_fallback(buffer, object, depth)
            if object.respond_to?(:to_json)
              spilled = (@spilled ||= @state.dup)
              spilled.depth = depth
              result = object.to_json(spilled)
              unless String === result
                raise TypeError, "wrong argument type #{result.nil? ? 'nil' : result.class} (expected String)"
              end
              buffer << result
            else
              result = object.to_s
              unless String === result
                raise TypeError, "wrong argument type #{result.nil? ? 'nil' : result.class} (expected String)" unless V31
                raise TypeError, "no implicit conversion of #{result.nil? ? 'nil' : result.class} into String" unless result.respond_to?(:to_str)
                result = result.to_str
              end
              generate_string(buffer, result)
            end
          end

          def call_as_json(object, is_key)
            @as_json.call(object, is_key)
          end

          def raise_generator_error(object, message)
            raise JSON::GeneratorError.new(message, object)
          end

          def increase_depth(depth)
            if V31
              if @max_nesting != 0 && depth >= @max_nesting
                raise JSON::NestingError, "nesting of #{depth + 1} is too deep. Did you try to serialize objects with circular references?"
              end
              return depth + 1
            end
            depth += 1
            if @max_nesting != 0 && depth > @max_nesting
              raise JSON::NestingError, "nesting of #{depth - 1} is too deep. Did you try to serialize objects with circular references?"
            end
            depth
          end

          def rfc8785_number(number)
            result = State.__send__(:rfc8785_number_formatter).call(number)
            raise TypeError, "wrong argument type #{result.nil? ? 'nil' : result.class} (expected String)" unless String === result
            result
          end

          def generate_array(buffer, array, depth)
            depth = increase_depth(depth)
            if array.empty?
              buffer << "[]"
              return
            end
            buffer << "["
            array_nl = @array_nl
            indent = @indent
            buffer << array_nl if array_nl
            index = 0
            size = array.size
            while index < size
              if index > 0
                buffer << ","
                buffer << array_nl if array_nl
              end
              buffer << (indent * depth) if indent
              generate_value(buffer, array[index], depth, true)
              index += 1
            end
            depth -= 1
            if array_nl
              buffer << array_nl
              buffer << (indent * depth) if indent
            end
            buffer << "]"
          end

          def generate_object(buffer, hash, depth)
            if @rfc8785
              hash = State.__send__(:rfc8785_sort_keys).call(hash, @strict ? @as_json : nil)
              raise TypeError, "wrong argument type #{hash.nil? ? 'nil' : hash.class} (expected Hash)" unless Hash === hash
            elsif @sort_keys
              hash = @sort_keys.call(hash)
              raise TypeError, "wrong argument type #{hash.nil? ? 'nil' : hash.class} (expected Hash)" unless Hash === hash
            end
            depth = increase_depth(depth)
            if hash.empty?
              buffer << "{}"
              return
            end
            buffer << "{"
            object_nl = @object_nl
            indent = @indent
            first_key_type = nil
            mixed = false
            hash.each do |key, value|
              if first_key_type.nil?
                first_key_type = key_type(key)
              else
                buffer << ","
              end
              buffer << object_nl if object_nl
              buffer << (indent * depth) if indent
              as_json_called = false
              while true
                case key
                when String
                  if !mixed && first_key_type != :string
                    mixed = true
                    report_mixed_keys(hash)
                  end
                  key_string = key.class == String ? key : convert_key(key)
                when Symbol
                  if !mixed && first_key_type != :symbol
                    mixed = true
                    report_mixed_keys(hash)
                  end
                  key_string = key.to_s
                else
                  if @strict
                    if @as_json && !as_json_called
                      key = call_as_json(key, true)
                      as_json_called = true
                      next
                    end
                    raise_generator_error(key, "#{key.class} not allowed as object key in JSON")
                  end
                  if V32 && !mixed
                    mixed = true
                    report_mixed_keys(hash)
                  end
                  key_string = convert_key(key)
                end
                break
              end
              key_string = ensure_valid_encoding(key_string, as_json_called, true)
              if key_string.class == String
                raise_generator_error(key_string, "source sequence is illegal/malformed utf-8") unless valid_string?(key_string)
                append_string(buffer, key_string)
              else
                generate_value(buffer, key_string, depth, true)
              end
              buffer << @space_before if @space_before
              buffer << ":"
              buffer << @space if @space
              generate_value(buffer, value, depth, true)
            end
            depth -= 1
            if object_nl
              buffer << object_nl
              buffer << (@indent * depth) if @indent
            end
            buffer << "}"
          end

          def key_type(key)
            case key
            when String then :string
            when Symbol then :symbol
            else :other
            end
          end

          def report_mixed_keys(hash)
            return if @on_duplicate_key == true
            if V3
              JSON.__send__(:on_mixed_keys_hash, hash)
            else
              JSON.__send__(:on_mixed_keys_hash, hash, @on_duplicate_key == false)
            end
          end

          def convert_key(key)
            result = key.to_s
            unless String === result
              raise TypeError, "can't convert #{key.class} to String (#{key.class}#to_s gives #{result.class})"
            end
            result
          end

          def valid_string?(string)
            if string.encoding == Encoding::UTF_8
              string.valid_encoding?
            else
              string.ascii_only?
            end
          end

          def ensure_valid_encoding(string, as_json_called, is_key)
            return string if valid_string?(string)
            if !as_json_called && @strict && @as_json
              coerced = call_as_json(string, false)
              unless coerced.equal?(string)
                if String === coerced
                  raise_generator_error(string, "source sequence is illegal/malformed utf-8") unless valid_string?(coerced)
                elsif is_key
                  raise_generator_error(coerced, "#{coerced.class} not allowed as object key in JSON")
                end
                return coerced
              end
            end
            if string.encoding == Encoding::BINARY
              utf8 = string.dup.force_encoding(Encoding::UTF_8)
              if !V31 && utf8.valid_encoding?
                warn "JSON.generate: UTF-8 string passed as BINARY, this will raise an encoding error in json 3.0"
                return utf8
              end
              byte = string.bytes.find { |b| b >= 128 }
              raise_generator_error(string, "\"\\x#{byte.to_s(16).upcase}\" from ASCII-8BIT to UTF-8")
            end
            string
          end

          def generate_string(buffer, string)
            string = ensure_valid_encoding(string, false, false)
            raise_generator_error(string, "source sequence is illegal/malformed utf-8") unless valid_string?(string)
            append_string(buffer, string)
          end

          def append_string(buffer, string)
            buffer << "\""
            escapes = @escapes
            ascii_only = @ascii_only
            script_safe = @script_safe
            html_script = script_safe && V32
            size = string.bytesize
            run = 0
            index = 0
            while index < size
              byte = string.getbyte(index)
              if byte < 128
                escape = escapes[byte]
                if escape
                  buffer << string.byteslice(run, index - run) if index > run
                  buffer << escape
                  run = index + 1
                elsif byte == 60 && html_script && unsafe_html_tag?(string, index)
                  buffer << string.byteslice(run, index - run) if index > run
                  buffer << "\\u003c"
                  run = index + 1
                end
                index += 1
              elsif ascii_only
                buffer << string.byteslice(run, index - run) if index > run
                index = append_unicode_escape(buffer, string, index, byte)
                run = index
              elsif script_safe && !V32 && byte == 0xE2 && string.getbyte(index + 1) == 0x80 && ((last = string.getbyte(index + 2)) == 0xA8 || last == 0xA9)
                buffer << string.byteslice(run, index - run) if index > run
                buffer << (last == 0xA8 ? "\\u2028" : "\\u2029")
                index += 3
                run = index
              else
                index += 1
              end
            end
            buffer << string.byteslice(run, size - run) if size > run
            buffer << "\""
          end

          SCRIPT = "<script".bytes.freeze
          CLOSING_SCRIPT = "</script".bytes.freeze

          def unsafe_html_tag?(string, index)
            return false if string.bytesize - index < 4
            return true if string.byteslice(index, 4) == "<!--"
            lowered = string.byteslice(index, 8).bytes.map { |byte| byte | 0x20 }
            lowered[0, 7] == SCRIPT || lowered == CLOSING_SCRIPT
          end

          def append_unicode_escape(buffer, string, index, lead)
            if lead >= 0xF0
              length = 4
              code = lead & 0x07
            elsif lead >= 0xE0
              length = 3
              code = lead & 0x0F
            else
              length = 2
              code = lead & 0x1F
            end
            i = 1
            while i < length
              code = (code << 6) | (string.getbyte(index + i) & 0x3F)
              i += 1
            end
            if code > 0xFFFF
              code -= 0x10000
              append_unit(buffer, 0xD800 + (code >> 10))
              append_unit(buffer, 0xDC00 + (code & 0x3FF))
            else
              append_unit(buffer, code)
            end
            index + length
          end

          def append_unit(buffer, unit)
            buffer << "\\u"
            buffer << HEX[(unit >> 12) & 15]
            buffer << HEX[(unit >> 8) & 15]
            buffer << HEX[(unit >> 4) & 15]
            buffer << HEX[unit & 15]
          end

          def generate_float(buffer, float, depth)
            if float != float || float == Float::INFINITY || float == -Float::INFINITY
              unless @allow_nan
                if @strict && @as_json
                  coerced = call_as_json(float, false)
                  unless coerced.equal?(float)
                    generate_value(buffer, coerced, increase_depth(depth), true)
                    return
                  end
                end
                raise_generator_error(float, "#{float} not allowed in JSON")
              end
              buffer << float.to_s
              return
            end
            buffer << (@rfc8785 ? rfc8785_number(float) : format_float(float))
          end

          def format_float(float)
            return(1.0 / float < 0 ? "-0.0" : "0.0") if float == 0
            sign = float < 0 ? "-" : ""
            digits, scale = Digits.shortest(float.abs)
            count = digits.size
            exponent = scale + count - 1
            magnitude = exponent < 0 ? -exponent : exponent
            if scale >= 0 && magnitude < 15
              sign + digits + ("0" * scale) + ".0"
            elsif scale < 0 && (scale > -7 || magnitude < 10)
              offset = count + scale
              if offset <= 0
                sign + "0." + ("0" * -offset) + digits
              else
                sign + digits[0, offset] + "." + digits[offset, count]
              end
            else
              out = sign + digits[0, 1]
              out += "." + digits[1, count] if count > 1
              out + "e" + (exponent < 0 ? "-" : "+") + magnitude.to_s
            end
          end
        end

        private_constant :Writer

        module Digits
          POWERS = {}
          TENS = Array.new(10) { |i| 10**(9 - i) }
          HIDDEN = 0x10000000000000
          ROUND = 0x8000000000000000

          def self.power(index)
            POWERS[index] ||= begin
              k = -348 + index * 8
              if k >= 0
                value = 10**k
                shift = value.bit_length - 64
                [shift > 0 ? (value + (1 << (shift - 1))) >> shift : value << -shift, shift]
              else
                divisor = 10**-k
                shift = 63 + divisor.bit_length
                [((1 << shift) + divisor / 2) / divisor, -shift]
              end
            end
          end

          def self.find_power(exp)
            index = (((-(exp + 87)) * 0.30102999566398114).to_i + 348) / 8
            while true
              frac, e = power(index)
              current = exp + e + 64
              if current < -60
                index += 1
              elsif current > -32
                index -= 1
              else
                return [frac, e, -348 + index * 8]
              end
            end
          end

          def self.shortest(value)
            bits = [value].pack("G").unpack1("H*").to_i(16)
            frac = bits & 0xFFFFFFFFFFFFF
            exp = bits >> 52
            if exp != 0
              frac += HIDDEN
              exp -= 1075
            else
              exp = -1074
            end
            w_frac = frac
            w_frac <<= 1 while (w_frac & HIDDEN) == 0
            w_frac <<= 11
            upper = (frac << 1) + 1
            upper_exp = exp - 1
            while (upper & (HIDDEN << 1)) == 0
              upper <<= 1
              upper_exp -= 1
            end
            upper <<= 10
            upper_exp -= 10
            shift = frac == HIDDEN ? 2 : 1
            lower = ((frac << shift) - 1) << ((exp - shift) - upper_exp)
            cached, cached_exp, k = find_power(upper_exp)
            w_frac = ((w_frac * cached) + ROUND) >> 64
            upper = (((upper * cached) + ROUND) >> 64) - 1
            lower = (((lower * cached) + ROUND) >> 64) + 1
            scale = -k
            upper_exp = upper_exp + cached_exp + 64
            wfrac = upper - w_frac
            delta = upper - lower
            one = 1 << -upper_exp
            part1 = upper >> -upper_exp
            part2 = upper & (one - 1)
            digits = []
            kappa = 10
            index = 0
            while kappa > 0
              div = TENS[index]
              digit = part1 / div
              digits << digit if digit != 0 || !digits.empty?
              part1 -= digit * div
              kappa -= 1
              rest = (part1 << -upper_exp) + part2
              if rest <= delta
                round(digits, delta, rest, div << -upper_exp, wfrac)
                return [digits.join, scale + kappa]
              end
              index += 1
            end
            unit = 10
            while true
              part2 *= 10
              delta *= 10
              kappa -= 1
              digit = part2 >> -upper_exp
              digits << digit if digit != 0 || !digits.empty?
              part2 &= one - 1
              if part2 < delta
                round(digits, delta, part2, one, wfrac * unit)
                return [digits.join, scale + kappa]
              end
              unit *= 10
            end
          end

          def self.round(digits, delta, rest, step, frac)
            while rest < frac && delta - rest >= step && (rest + step < frac || frac - rest > rest + step - frac)
              digits[-1] -= 1
              rest += step
            end
          end
        end

        private_constant :Digits

        CONFIG_IVARS = [:@indent, :@space, :@space_before, :@object_nl, :@array_nl, :@as_json, :@max_nesting, :@depth, :@buffer_initial_length, :@on_duplicate_key, :@allow_nan, :@ascii_only, :@script_safe, :@strict, :@sort_keys, :@rfc8785].freeze
        EMPTY = "".freeze

        private_constant :CONFIG_IVARS
        private_constant :EMPTY

        def self.from_state(opts)
          if opts.is_a?(self)
            opts
          elsif opts.is_a?(Hash)
            new(opts)
          else
            Generator::State.new
          end
        end

        def self.generate(obj, opts, io)
          state = allocate
          state.__send__(:_configure, opts)
          state.__send__(:generate_document, obj, io, :value)
        end

        if DEPTH_CHECK
          def self._generate_no_fallback(obj, opts, io)
            state = allocate
            state.__send__(:_configure, opts)
            state.__send__(:generate_document, obj, io, :value_no_fallback)
          end
        end

        def instance_variables
          super - CONFIG_IVARS
        end

        def indent
          @indent || EMPTY
        end

        def indent=(value)
          @indent = string_config(value)
        end

        def space
          @space || EMPTY
        end

        def space=(value)
          @space = string_config(value)
        end

        def space_before
          @space_before || EMPTY
        end

        def space_before=(value)
          @space_before = string_config(value)
        end

        def object_nl
          @object_nl || EMPTY
        end

        def object_nl=(value)
          @object_nl = string_config(value)
        end

        def array_nl
          @array_nl || EMPTY
        end

        def array_nl=(value)
          @array_nl = string_config(value)
        end

        def as_json
          @as_json || false
        end

        def as_json=(value)
          @as_json = proc_config(value)
        end

        def max_nesting
          @max_nesting.nil? ? 100 : @max_nesting
        end

        def max_nesting=(value)
          @max_nesting = value ? value : 0
        end

        def check_circular?
          max_nesting != 0
        end

        def script_safe
          @script_safe ? true : false
        end

        alias_method :script_safe?, :script_safe

        def script_safe=(value)
          @script_safe = value ? true : false
        end

        unless V3
          alias_method :escape_slash, :script_safe
          alias_method :escape_slash?, :script_safe
          alias_method :escape_slash=, :script_safe=
        end

        def strict
          @strict ? true : false
        end

        alias_method :strict?, :strict

        def strict=(value)
          @strict = value ? true : false
        end

        def allow_nan?
          @allow_nan ? true : false
        end

        def allow_nan=(value)
          @allow_nan = value ? true : false
        end

        def ascii_only?
          @ascii_only ? true : false
        end

        def ascii_only=(value)
          @ascii_only = value ? true : false
        end

        def depth
          @depth || 0
        end

        def depth=(value)
          @depth = depth_config(value)
        end

        if V3
          def sort_keys
            @sort_keys || false
          end

          def sort_keys=(value)
            @sort_keys = sort_keys_config(value)
          end

          class << self
            def default_sort_keys_proc=(proc)
              raise TypeError, "sort_key_proc must be a Proc" unless Proc === proc
              raise ArgumentError, "sort_key_proc can only be set once" if V31 && @default_sort_keys_proc
              @default_sort_keys_proc = proc
            end

            private

            def default_sort_keys
              @default_sort_keys_proc
            end
          end
        end

        if V31
          def rfc8785?
            @rfc8785 ? true : false
          end

          def rfc8785=(value)
            @rfc8785 = value ? true : false
          end

          class << self
            def rfc8785_number_formatter_proc=(proc)
              raise TypeError, "rfc8785_number_formatter_proc must be a Proc" unless Proc === proc
              raise ArgumentError, "rfc8785_number_formatter_proc can only be set once" if @rfc8785_number_formatter
              @rfc8785_number_formatter = proc
            end

            def rfc8785_sort_keys_proc=(proc)
              raise TypeError, "rfc8785_sort_keys_proc must be a Proc" unless Proc === proc
              raise ArgumentError, "rfc8785_sort_keys_proc can only be set once" if @rfc8785_sort_keys
              @rfc8785_sort_keys = proc
            end

            private

            def rfc8785_number_formatter
              @rfc8785_number_formatter
            end

            def rfc8785_sort_keys
              @rfc8785_sort_keys
            end
          end
        end

        def buffer_initial_length
          @buffer_initial_length || 1024
        end

        def buffer_initial_length=(value)
          set_buffer_initial_length(value)
        end

        def generate(*args)
          raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)" unless args.size == 1 || args.size == 2
          generate_document(args[0], args[1], :value)
        end

        if DEPTH_CHECK
          def _generate_no_fallback(*args)
            raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)" unless args.size == 1 || args.size == 2
            generate_document(args[0], args[1], :value_no_fallback)
          end
        end

        private

        def allow_duplicate_key?
          V3 ? (@on_duplicate_key ? true : false) : @on_duplicate_key
        end

        def validate_rfc8785
          return unless @rfc8785
          option = [[:@indent, "indent"], [:@space, "space"], [:@space_before, "space_before"], [:@object_nl, "object_nl"], [:@array_nl, "array_nl"], [:@ascii_only, "ascii_only"], [:@script_safe, "script_safe"], [:@allow_nan, "allow_nan"]].find { |name, _| instance_variable_get(name) }
          raise ArgumentError, "#{option[1]} cannot be used with rfc8785" if option
        end

        def generate_document(obj, io, kind)
          validate_rfc8785 if V31
          result = partial_generate(obj, kind)
          if io
            io.write(result)
            io
          else
            result
          end
        end

        def partial_generate(obj, kind)
          Writer.new(self).generate(obj, depth, kind)
        end

        def _configure(opts)
          if opts
            raise TypeError, "wrong argument type #{opts.class} (expected Hash)" unless Hash === opts
            unknown = []
            opts.each { |key, value| configure_option(key, value) || (unknown << key) }
            if V3 && !unknown.empty?
              raise ArgumentError, "unknown keyword#{unknown.size == 1 ? '' : 's'}: #{unknown.join(', ')}"
            end
            validate_rfc8785 if V31
          end
          self
        end

        def configure_option(key, value)
          case key
          when :indent then @indent = string_config(value)
          when :space then @space = string_config(value)
          when :space_before then @space_before = string_config(value)
          when :object_nl then @object_nl = string_config(value)
          when :array_nl then @array_nl = string_config(value)
          when :max_nesting then @max_nesting = value ? value : 0
          when :allow_nan then @allow_nan = value ? true : false
          when :ascii_only then @ascii_only = value ? true : false
          when :depth then @depth = depth_config(value)
          when :buffer_initial_length then set_buffer_initial_length(value)
          when :script_safe then @script_safe = value ? true : false
          when :escape_slash
            return false if V3
            @script_safe = value ? true : false
          when :strict then @strict = value ? true : false
          when :allow_duplicate_key then @on_duplicate_key = value ? true : false
          when :as_json then @as_json = value ? proc_config(value) : false
          when :sort_keys
            return false unless V3
            @sort_keys = sort_keys_config(value)
          when :rfc8785
            return false unless V31
            @rfc8785 = value ? true : false
          else
            return false
          end
          true
        end

        def depth_config(value)
          return 0 unless value
          if DEPTH_CHECK && Integer === value
            raise ArgumentError, "depth must be >= 0 (got #{value})" if value < 0
            raise ArgumentError, "depth is too large (got #{value})" if V3 && value > 2147483647
          end
          value
        end

        def sort_keys_config(value)
          return value if Proc === value
          return State.__send__(:default_sort_keys) if value == true
          raise TypeError, "The `sort_keys` argument must be a boolean or a Proc" if value
          false
        end

        def string_config(value)
          return false unless value
          raise TypeError, "wrong argument type #{value.class} (expected String)" unless String === value
          value.empty? ? false : value.dup.freeze
        end

        def proc_config(value)
          return value if Proc === value
          if V31
            converted = value.respond_to?(:to_proc) ? value.to_proc : nil
            raise TypeError, "as_json must be a Proc" unless Proc === converted
            return converted
          end
          raise TypeError, "no implicit conversion of #{value.nil? ? 'nil' : value.class} into Proc" unless value.respond_to?(:to_proc)
          value.to_proc
        end

        def set_buffer_initial_length(value)
          raise TypeError, "wrong argument type #{value.class} (expected Integer)" unless Integer === value
          @buffer_initial_length = value if value > 0
        end
      end

      if (JSON::VERSION.split(".").map(&:to_i) <=> [2, 19, 0]) < 0
        class << self
          private

          def partial(object, kind, args)
            raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)" if args.size > 1
            State.from_state(args[0]).__send__(:partial_generate, object, kind)
          end
        end

        module GeneratorMethods
          module Object
            def to_json(*args)
              string = to_s
              raise TypeError, "wrong argument type #{string.nil? ? 'nil' : string.class} (expected String)" unless ::String === string
              Generator.__send__(:partial, string, :string, args)
            end
          end

          module Hash
            def to_json(*args)
              Generator.__send__(:partial, self, :object, args)
            end
          end

          module Array
            def to_json(*args)
              Generator.__send__(:partial, self, :array, args)
            end
          end

          module Integer
            def to_json(*args)
              Generator.__send__(:partial, self, :value, args)
            end
          end

          module Float
            def to_json(*args)
              Generator.__send__(:partial, self, :float, args)
            end
          end

          module String
            def to_json(*args)
              Generator.__send__(:partial, self, :string, args)
            end
          end

          module TrueClass
            def to_json(*args)
              Generator.__send__(:partial, self, :value, args)
            end
          end

          module FalseClass
            def to_json(*args)
              Generator.__send__(:partial, self, :value, args)
            end
          end

          module NilClass
            def to_json(*args)
              Generator.__send__(:partial, self, :value, args)
            end
          end
        end
      end
    end
  end
end

require "json/ext/generator/state"
