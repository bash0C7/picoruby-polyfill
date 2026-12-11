module Prism
  ERRORS_FORMAT = { PM_ERRORS_FORMAT_PLAIN: 1, PM_ERRORS_FORMAT_STYLE: 2, PM_ERRORS_FORMAT_COLOR: 3 }.freeze
  private_constant :ERRORS_FORMAT

  VERSION = PrismNative.version.freeze

  class << self
    def dump(source, **options)
      dump_common(string_source(source), options)
    end

    def dump_file(filepath, **options)
      dump_common(file_source(filepath, options), options)
    end

    def lex(code, **options)
      lex_common(string_source(code), options)
    end

    def lex_file(filepath, **options)
      lex_common(file_source(filepath, options), options)
    end

    def parse(code, **options)
      parse_common(string_source(code), options)
    end

    def parse_file(filepath, **options)
      parse_common(file_source(filepath, options), options)
    end

    def parse_stream(stream, **options)
      source = +""
      while (line = String.try_convert(stream.gets))
        source << line
        break if line == "__END__" || line == "__END__\n" || line == "__END__\r\n"
      end

      parse_common(source, options)
    end

    def parse_comments(code, **options)
      parse_comments_common(string_source(code), options)
    end

    def parse_file_comments(filepath, **options)
      parse_comments_common(file_source(filepath, options), options)
    end

    def parse_lex(code, **options)
      parse_lex_common(string_source(code), options)
    end

    def parse_lex_file(filepath, **options)
      parse_lex_common(file_source(filepath, options), options)
    end

    def parse_success?(code, **options)
      parse_file_success_common(string_source(code), options)
    end

    def parse_failure?(code, **options)
      !parse_success?(code, **options)
    end

    def parse_file_success?(filepath, **options)
      parse_file_success_common(file_source(filepath, options), options)
    end

    def parse_file_failure?(filepath, **options)
      !parse_file_success?(filepath, **options)
    end

    def profile(source, **options)
      string = string_source(source)
      if (format_type = raise_error_format_type(options))
        raise_error(string, options, format_type)
      end

      PrismNative.parse(string, dump_options(options))
      nil
    end

    def profile_file(filepath, **options)
      string = file_source(filepath, options)
      if (format_type = raise_error_format_type(options))
        raise_error(string, options, format_type)
      end

      PrismNative.parse(string, dump_options(options))
      nil
    end

    private

    def check_type(value, type)
      raise TypeError, "wrong argument type #{value.class} (expected #{type})" unless value.is_a?(type)

      value
    end

    def string_source(string)
      check_type(string, String)
    end

    def file_source(filepath, options)
      filepath = File.path(filepath)
      options[:filepath] = filepath

      raise Errno::EISDIR.new(filepath) if File.directory?(filepath)

      begin
        File.binread(filepath)
      rescue SystemCallError => e
        raise SystemCallError.new(filepath, e.errno)
      end
    end

    def serialize(name, string, options)
      PrismNative.public_send(name, string, dump_options(options)).force_encoding(Encoding::BINARY)
    end

    def dump_common(string, options)
      if (format_type = raise_error_format_type(options))
        raise_error(string, options, format_type)
      end

      dumped = serialize(:parse, string, options)
      dumped.freeze if options.fetch(:freeze, false)

      dumped
    end

    def lex_common(string, options)
      format_type = raise_error_format_type(options)

      result = Serialize.load_lex(string, serialize(:lex, string, options), options.fetch(:freeze, false))

      raise_error(string, options, format_type) if format_type && result.failure?
      result
    end

    def parse_common(string, options)
      format_type = raise_error_format_type(options)
      serialized = dump_common(string, options)
      result = Serialize.load_parse(string, serialized, options.fetch(:freeze, false))

      raise_error(string, options, format_type) if format_type && result.failure?
      result
    end

    def parse_comments_common(string, options)
      if (format_type = raise_error_format_type(options))
        raise_error(string, options, format_type)
      end

      Serialize.load_parse_comments(string, serialize(:parse_comments, string, options), options.fetch(:freeze, false))
    end

    def parse_lex_common(string, options)
      format_type = raise_error_format_type(options)

      result = Serialize.load_parse_lex(string, serialize(:parse_lex, string, options), options.fetch(:freeze, false))

      raise_error(string, options, format_type) if format_type && result.failure?
      result
    end

    def parse_file_success_common(string, options)
      format_type = raise_error_format_type(options)
      success = PrismNative.parse_success?(string, dump_options(options))

      raise_error(string, options, format_type) if format_type && !success
      success
    end

    def raise_error_format_type(options)
      case (value = options.delete(:raise_error))
      when nil, false
        nil
      when true
        if $stderr.respond_to?(:tty?) && $stderr.tty?
          no_color = ENV["NO_COLOR"]
          (no_color.nil? || no_color.empty?) ? :PM_ERRORS_FORMAT_COLOR : :PM_ERRORS_FORMAT_STYLE
        else
          :PM_ERRORS_FORMAT_PLAIN
        end
      when :plain
        :PM_ERRORS_FORMAT_PLAIN
      when :style
        :PM_ERRORS_FORMAT_STYLE
      when :color
        :PM_ERRORS_FORMAT_COLOR
      when Symbol
        raise ArgumentError, "invalid raise_error value: #{value}"
      else
        raise TypeError, "wrong argument type #{value.class} (expected Symbol)"
      end
    end

    def raise_error(string, options, format_type)
      level, output = PrismNative.parse_errors_format(string, dump_options(options), ERRORS_FORMAT.fetch(format_type))
      return if level == -1

      encoding_name, _, message = output.force_encoding(Encoding::BINARY).partition("\0")

      case level
      when 0
        error = SyntaxError.new(message.force_encoding(encoding_name))
        error.instance_variable_set(:@path, options.fetch(:filepath, ""))
        raise error
      when 1
        raise ArgumentError, message.force_encoding(encoding_name)
      when 2
        error = LoadError.new(message.force_encoding(Encoding.find("locale")))
        error.instance_variable_set(:@path, nil)
        raise error
      else
        raise "Unknown error level: #{level}"
      end
    end

    def dump_options_command_line(options)
      command_line = check_type(options.fetch(:command_line, ""), String)

      command_line.each_char.inject(0) do |value, char|
        case char
        when "a" then value | 0b000001
        when "e" then value | 0b000010
        when "l" then value | 0b000100
        when "n" then value | 0b001000
        when "p" then value | 0b010000
        when "x" then value | 0b100000
        else raise ArgumentError, "invalid command line flag: '#{char}'"
        end
      end
    end

    def dump_options_version(version)
      check_type(version, String) unless version.nil?

      case version
      when "current"
        version_string_to_number(RUBY_VERSION) || raise(CurrentVersionError, RUBY_VERSION)
      when "latest"
        0
      when "nearest", nil
        dump = version_string_to_number(RUBY_VERSION)
        return dump if dump
        if RUBY_VERSION < "3.3"
          version_string_to_number("3.3")
        else
          0
        end
      else
        version_string_to_number(version) || raise(ArgumentError, "invalid version: #{version}")
      end
    end

    def version_string_to_number(version)
      case version
      when /\A3\.3(\.\d+)?\z/
        1
      when /\A3\.4(\.\d+)?\z/
        2
      when /\A3\.5(\.\d+)?\z/, /\A4\.0(\.\d+)?\z/
        3
      when /\A4\.1(\.\d+)?\z/
        4
      end
    end

    DUMP_OPTIONS_KEYS = [:attach_comments, :command_line, :encoding, :filepath, :freeze, :frozen_string_literal, :line, :main_script, :partial_script, :scopes, :version].freeze
    private_constant :DUMP_OPTIONS_KEYS

    def dump_options(options)
      unknown_keys = options.keys - DUMP_OPTIONS_KEYS
      raise ArgumentError, "unknown keyword: #{unknown_keys.first}" unless unknown_keys.empty?

      options = options.reject { |_, value| value.nil? }

      template = +""
      values = []

      template << "L"
      if (filepath = options[:filepath])
        check_type(filepath, String)
        values.push(filepath.bytesize, filepath.b)
        template << "A*"
      else
        values << 0
      end

      template << "l"
      values << options.fetch(:line, 1)

      template << "L"
      if (encoding = options[:encoding])
        name = (encoding.is_a?(Encoding) ? encoding : Encoding.find(encoding)).name
        values.push(name.bytesize, name.b)
        template << "A*"
      else
        values << 0
      end

      template << "C"
      values << (options.fetch(:frozen_string_literal, false) ? 1 : 0)

      template << "C"
      values << dump_options_command_line(options)

      template << "C"
      values << dump_options_version(options[:version])

      template << "C"
      values << (options[:encoding] == false ? 1 : 0)

      template << "C"
      values << (options.fetch(:main_script, false) ? 1 : 0)

      template << "C"
      values << (options.fetch(:partial_script, false) ? 1 : 0)

      template << "C"
      values << (options.fetch(:freeze, false) ? 1 : 0)

      template << "C"
      values << (options.fetch(:attach_comments, false) ? 1 : 0)

      template << "L"
      if (scopes = options[:scopes])
        check_type(scopes, Array)
        values << scopes.length

        scopes.each do |scope|
          locals = nil
          forwarding = 0

          case scope
          when Array
            locals = scope
          when Scope
            locals = check_type(scope.locals, Array)

            check_type(scope.forwarding, Array).each do |forward|
              check_type(forward, Symbol)
              case forward
              when :*     then forwarding |= 0x1
              when :**    then forwarding |= 0x2
              when :&     then forwarding |= 0x4
              when :"..." then forwarding |= 0x8
              else raise ArgumentError, "invalid forwarding value: #{forward}"
              end
            end
          else
            raise TypeError, "wrong argument type #{scope.class} (expected Array or Prism::Scope)"
          end

          template << "L"
          values << locals.length

          template << "C"
          values << forwarding

          locals.each do |local|
            name = check_type(local, Symbol).name
            template << "L"
            values << name.bytesize

            template << "A*"
            values << name.b
          end
        end
      else
        values << 0
      end

      values.pack(template)
    end
  end

  class StringQuery
    class << self
      def local?(string)
        query(PrismNative.string_query(:local, string, string.encoding.name))
      end

      def constant?(string)
        query(PrismNative.string_query(:constant, string, string.encoding.name))
      end

      def method_name?(string)
        query(PrismNative.string_query(:method_name, string, string.encoding.name))
      end

      def keyword?(string)
        query(PrismNative.string_query(:keyword, string, string.encoding.name))
      end

      private

      def query(result)
        case result
        when -1
          raise ArgumentError, "Invalid or non ascii-compatible encoding"
        when 0
          false
        when 1
          true
        end
      end
    end
  end
end
