module Encoding
  def self.const_missing(name)
    return super unless name == :UNICODE_VERSION
    path = PicorubyPolyfillUnicodeNormalize.tables_path
    return super unless path
    const_set(:UNICODE_VERSION, File.read(path, 200)[/UNICODE_VERSION == "(\d+\.\d+\.\d+)"/, 1].freeze)
  end
end

module PicorubyPolyfillUnicodeNormalize
  FORMS = [:nfc, :nfd, :nfkc, :nfkd].freeze

  def self.tables_path
    $LOAD_PATH.map { |dir| File.join(dir, "unicode_normalize/tables.rb") }.find { |file| File.file?(file) }
  end

  def self.load_tables(path)
    source = File.read(path)
    start = source.index("\n", source.index("module UnicodeNormalize")) + 1
    parts = source[start...source.rindex("\nend")].split("\n\n")
    source = nil
    chunks = []
    parts.each do |part|
      head = part.index(" = {\n")
      if !chunks.empty? && !(part.start_with?("  ") && head && head < 40)
        chunks[-1] = "#{chunks[-1]}\n\n#{part}"
      else
        chunks << part
      end
    end
    parts = nil
    while chunk = chunks.shift
      eval("module ::UnicodeNormalize\n#{chunk}\nend")
    end
    $LOADED_FEATURES << File.realpath(path)
  end

  def self.unicode_normalize
    unless @required
      path = tables_path
      load_tables(path) if path
      require "unicode_normalize/normalize"
      @required = true
    end
    UnicodeNormalize
  end

  def self.call(string, name, args)
    unless args.size <= 1
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..1)"
    end
    form = args.empty? ? :nfc : args[0]
    if FORMS.include?(form) && string.encoding == Encoding::UTF_8 && !string.valid_encoding?
      raise ArgumentError, "invalid byte sequence in UTF-8"
    end
    unicode_normalize.__send__(name, string, form)
  end
end

class String
  def unicode_normalize(*args)
    PicorubyPolyfillUnicodeNormalize.call(self, :normalize, args)
  end

  def unicode_normalize!(*args)
    normalized = PicorubyPolyfillUnicodeNormalize.call(self, :normalize, args)
    raise FrozenError, "can't modify frozen String: #{inspect}" if frozen?
    replace(normalized)
  end

  def unicode_normalized?(*args)
    PicorubyPolyfillUnicodeNormalize.call(self, :normalized?, args)
  end
end
