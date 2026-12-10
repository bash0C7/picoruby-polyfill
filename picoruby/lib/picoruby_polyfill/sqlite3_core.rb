class SQLite3
  VERSION = "2.9.2"
  SQLITE_PACKAGED_LIBRARIES = true
  SQLITE_PRECOMPILED_LIBRARIES = true

  class Blob < String
  end

  module Constants
    module TextRep
      UTF8 = 1
      UTF16LE = 2
      UTF16BE = 3
      UTF16 = 4
      ANY = 5
      DETERMINISTIC = 0x800
    end

    module ColumnType
      INTEGER = 1
      FLOAT = 2
      TEXT = 3
      BLOB = 4
      NULL = 5
    end

    module ErrorCode
      OK = 0
      ERROR = 1
      INTERNAL = 2
      PERM = 3
      ABORT = 4
      BUSY = 5
      LOCKED = 6
      NOMEM = 7
      READONLY = 8
      INTERRUPT = 9
      IOERR = 10
      CORRUPT = 11
      NOTFOUND = 12
      FULL = 13
      CANTOPEN = 14
      PROTOCOL = 15
      EMPTY = 16
      SCHEMA = 17
      TOOBIG = 18
      CONSTRAINT = 19
      MISMATCH = 20
      MISUSE = 21
      NOLFS = 22
      AUTH = 23
      FORMAT = 24
      RANGE = 25
      NOTADB = 26
      NOTICE = 27
      WARNING = 28
      ROW = 100
      DONE = 101
    end

    module Status
      MEMORY_USED = 0
      PAGECACHE_USED = 1
      PAGECACHE_OVERFLOW = 2
      SCRATCH_USED = 3
      SCRATCH_OVERFLOW = 4
      MALLOC_SIZE = 5
      PARSER_STACK = 6
      PAGECACHE_SIZE = 7
      SCRATCH_SIZE = 8
      MALLOC_COUNT = 9
    end

    module Optimize
      DEBUG = 0x00001
      ANALYZE_TABLES = 0x00002
      LIMIT_ANALYZE = 0x00010
      CHECK_ALL_TABLES = 0x10000
      DEFAULT = ANALYZE_TABLES | LIMIT_ANALYZE
    end
  end

  class Value
    attr_reader :handle

    def initialize(db, handle)
      @driver = db.driver
      @handle = handle
    end
    private :initialize

    def null?
      type == :null
    end

    def to_blob
      @driver.value_blob(@handle)
    end

    def length(utf16 = false)
      utf16 ? @driver.value_bytes16(@handle) : @driver.value_bytes(@handle)
    end

    def to_f
      @driver.value_double(@handle)
    end

    def to_i
      @driver.value_int(@handle)
    end

    def to_int64
      @driver.value_int64(@handle)
    end

    def to_s(utf16 = false)
      @driver.value_text(@handle, utf16)
    end

    def type
      case @driver.value_type(@handle)
      when Constants::ColumnType::INTEGER then :int
      when Constants::ColumnType::FLOAT then :float
      when Constants::ColumnType::TEXT then :text
      when Constants::ColumnType::BLOB then :blob
      when Constants::ColumnType::NULL then :null
      end
    end
  end

  module ForkSafety
    module CoreExt
      def _fork
        pid = super
        ForkSafety.discard if pid == 0
        pid
      end
    end

    @databases = []

    class << self
      def hook!
        Process.singleton_class.prepend(CoreExt) if defined?(Process)
      end

      def track(database)
        @databases << database
      end

      def discard
        @databases.clear
      end
    end
  end

  class Statement
    include Enumerable

    attr_reader :remainder unless method_defined?(:remainder)

    class << self
      prepend(Module.new do
        def new(db, sql)
          raise ArgumentError, "prepare called on a closed database" if db.closed?
          sql = sql.encode(Encoding::UTF_8) if sql && sql.encoding != Encoding::UTF_8
          statement = super(db, sql)
          statement.instance_variable_set(:@given_sql, sql)
          statement
        end
      end)
    end

    prepend(Module.new do
      def bind_param(key, value)
        if key.is_a?(String) || key.is_a?(Symbol)
          key = key.to_s
          key = ":#{key}" unless key.start_with?(":")
        elsif key == 0
          raise SQLite3::Exception, "no such bind parameter"
        end
        case value
        when Integer
          value = value.to_f if value > 9223372036854775807 || value < -9223372036854775808
        when String, Float, nil
        else
          raise RuntimeError, "can't prepare #{value.class}"
        end
        value = value.b if value.is_a?(Blob) && respond_to?(:_bind_blob)
        begin
          super(key, value)
        rescue SQLite3::Exception => e
          raise e unless e.message.start_with?("no such bind parameter")
          raise SQLite3::Exception, "no such bind parameter"
        end
      end

      def get_metadata
        super
        @types = @types.map { |type| type && type.downcase }
      end
    end)

    def sql
      must_be_open!
      @given_sql.byteslice(0, @given_sql.bytesize - @remainder.bytesize).freeze
    end

    def execute(*bind_vars)
      reset! if active? || done?
      bind_params(*bind_vars) unless bind_vars.empty?
      results = @connection.build_result_set(self)
      step if column_count == 0
      yield results if block_given?
      results
    end

    def execute!(*bind_vars, &block)
      execute(*bind_vars)
      block ? each(&block) : to_a
    end
  end

  class ResultSet
    include Enumerable

    def next_hash
      row = @stmt.step
      return nil if @stmt.done?
      @stmt.columns.zip(row).to_h
    end

    def each_hash
      while (node = next_hash)
        yield node
      end
    end
  end

  class HashResultSet < ResultSet
    def next
      next_hash
    end
  end

  class Database
    class FunctionProxy
      attr_accessor :result

      def initialize
        @result = nil
        @context = {}
      end
      private :initialize

      def [](key)
        @context[key]
      end

      def []=(key, value)
        @context[key] = value
      end
    end

    class << self
      prepend(Module.new do
        def new(file, options = {}, &block)
          file = file.to_path if file.respond_to?(:to_path)
          open_flags = options[:readonly] || options[:readwrite] || options[:flags]
          begin
            if file == ":memory:" && open_flags && respond_to?(:_open_file_v2, true)
              mode = SQLite3::Constants::Open::READWRITE | SQLite3::Constants::Open::CREATE
              mode = SQLite3::Constants::Open::READONLY if options[:readonly]
              if options[:readwrite]
                raise "conflicting options: readonly and readwrite" if options[:readonly]
                mode = SQLite3::Constants::Open::READWRITE
              end
              if options[:flags]
                raise "conflicting options: flags with readonly and/or readwrite" if options[:readonly] || options[:readwrite]
                mode = options[:flags]
              end
              database = _open_file_v2(file, mode)
              database.default_transaction_mode = options[:default_transaction_mode] || :deferred
            else
              database = super(file, options, &nil)
            end
          rescue SQLite3::Exception => e
            if e.respond_to?(:code) && e.code.nil? && defined?(SQLite3::ERROR_CLASSES) && SQLite3::ERROR_CLASSES.include?(e.class)
              e.instance_variable_set(:@code, SQLite3::ERROR_CLASSES.index(e.class))
            end
            raise e
          end
          database.results_as_hash = options[:results_as_hash]
          database.initialize_extensions(options[:extensions])
          if block
            begin
              yield database
            ensure
              database.close
            end
          end
          database
        end

        def open(*args)
          database = new(*args)
          return database unless block_given?
          begin
            yield database
          ensure
            database.close
          end
        end
      end)
    end

    prepend(Module.new do
      def close
        super
        self
      end

      def filename
        super || ""
      end
    end)

    def collations
      @collations ||= {}
    end

    def busy_timeout(milliseconds)
      self.busy_timeout = milliseconds
      self
    end

    def build_result_set(statement)
      if results_as_hash
        HashResultSet.new(self, statement)
      else
        ResultSet.new(self, statement)
      end
    end

    def execute(sql, bind_vars = [], &block)
      prepare(sql) do |statement|
        statement.bind_params(bind_vars)
        results = build_result_set(statement)
        if block
          results.each { |row| yield row }
        else
          results.to_a.freeze
        end
      end
    end

    def execute_batch(sql, bind_vars = [])
      sql = sql.strip
      result = nil
      until sql.empty?
        prepare(sql) do |statement|
          unless statement.closed?
            statement.bind_params(bind_vars) if bind_vars.length == __parameter_count(statement)
            result = statement.step
          end
          sql = statement.remainder.strip
        end
      end
      result
    end

    def __parameter_count(statement)
      return statement.bind_parameter_count if statement.respond_to?(:bind_parameter_count)
      count = 0
      loop do
        statement.bind_param(count + 1, nil)
        count += 1
      end
    rescue SQLite3::Exception => e
      raise unless e.message == "column index out of range"
      count
    end
    private :__parameter_count

    def execute2(sql, *bind_vars)
      prepare(sql) do |statement|
        results = statement.execute(*bind_vars)
        if block_given?
          yield statement.columns
          results.each { |row| yield row }
        else
          return results.each_with_object([statement.columns]) { |row, rows| rows << row }
        end
      end
    end

    def query(sql, bind_vars = [])
      results = prepare(sql).execute(bind_vars)
      return results unless block_given?
      begin
        yield results
      ensure
        results.close
      end
    end

    def transaction(mode = nil)
      mode = default_transaction_mode if mode.nil?
      execute("begin #{mode} transaction")
      return true unless block_given?
      aborting = false
      begin
        yield self
      rescue => e
        aborting = true
        raise e
      ensure
        aborting ? rollback : commit
      end
    end

    def commit
      execute("commit transaction")
      true
    end

    def rollback
      execute("rollback transaction")
      true
    end

    def initialize_extensions(extensions)
      return if extensions.nil?
      raise TypeError, "extensions must be an Array" unless extensions.is_a?(Array)
      return if extensions.empty?
      begin
        enable_load_extension(true)
        extensions.each { |extension| load_extension(extension) }
      ensure
        enable_load_extension(false)
      end
    end
  end

  library = Database.new(":memory:")
  SQLITE_VERSION = library.get_first_value("select sqlite_version()")
  SQLITE_LOADED_VERSION = SQLITE_VERSION
  major, minor, patch = SQLITE_VERSION.split(".").map(&:to_i)
  SQLITE_VERSION_NUMBER = major * 1000000 + minor * 1000 + patch
  threadsafe_option = library.execute("PRAGMA compile_options").flatten.find { |option| option.start_with?("THREADSAFE=") }
  @threadsafe = threadsafe_option ? threadsafe_option.split("=")[1].to_i : 0
  library.close

  def self.libversion
    SQLITE_VERSION_NUMBER
  end

  def self.threadsafe
    @threadsafe
  end

  def self.threadsafe?
    @threadsafe > 0
  end

  def self.sqlcipher?
    false
  end

  VERSION_INFO = {
    ruby: RUBY_DESCRIPTION,
    gem: { version: VERSION },
    sqlite: {
      compiled: SQLITE_VERSION,
      loaded: SQLITE_LOADED_VERSION,
      packaged: SQLITE_PACKAGED_LIBRARIES,
      precompiled: SQLITE_PRECOMPILED_LIBRARIES,
      sqlcipher: sqlcipher?,
      threadsafe: threadsafe?
    }
  }
end

class String
  def to_blob
    SQLite3::Blob.new(self)
  end
end
