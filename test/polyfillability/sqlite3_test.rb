require_relative "check"
gem "sqlite3", "2.9.2" if RUBY_ENGINE == "ruby"
require "sqlite3"

def mem(options = {})
  SQLite3::Database.new(":memory:", options)
end

def sample(options = {})
  db = mem(options)
  db.execute("create table t(a integer primary key, b text)")
  db.execute("insert into t(b) values ('x'), ('y'), ('z')")
  db
end

check("SQLite3::VERSION", "2.9.2") { SQLite3::VERSION }
check("SQLite3::VERSION_INFO", [[:ruby, :gem, :sqlite], { version: "2.9.2" }, [:compiled, :loaded, :packaged, :precompiled, :sqlcipher, :threadsafe]]) do
  info = SQLite3::VERSION_INFO
  [info.keys, info[:gem], info[:sqlite].keys]
end
check("SQLite3::SQLITE_VERSION", [true, true]) do
  [SQLite3::SQLITE_VERSION.split(".").size == 3, SQLite3::SQLITE_VERSION == SQLite3.const_get(:SQLITE_VERSION)]
end
check("SQLite3::SQLITE_LOADED_VERSION", true) { SQLite3::SQLITE_LOADED_VERSION == mem.get_first_value("select sqlite_version()") }
check("SQLite3::SQLITE_VERSION_NUMBER", true) do
  major, minor, patch = SQLite3::SQLITE_VERSION.split(".").map(&:to_i)
  SQLite3::SQLITE_VERSION_NUMBER == major * 1000000 + minor * 1000 + patch
end
check("SQLite3.libversion", true) { SQLite3.libversion == SQLite3::SQLITE_VERSION_NUMBER }
check("SQLite3::SQLITE_PACKAGED_LIBRARIES", true) { SQLite3::SQLITE_PACKAGED_LIBRARIES }
check("SQLite3::SQLITE_PRECOMPILED_LIBRARIES", true) { SQLite3::SQLITE_PRECOMPILED_LIBRARIES }
check("SQLite3.threadsafe", Integer) { SQLite3.threadsafe.class }
check("SQLite3.threadsafe?", true) { SQLite3.threadsafe? == (SQLite3.threadsafe > 0) }
check("SQLite3.sqlcipher?", false) { SQLite3.sqlcipher? }

%w[ColumnType ErrorCode TextRep Optimize Status].each do |name|
  observe("SQLite3::Constants::#{name}") do
    mod = SQLite3::Constants.const_get(name)
    mod.constants.sort.map { |constant| [constant, mod.const_get(constant)] }
  end
end

check("SQLite3::Blob", [true, SQLite3::Blob, true]) do
  [SQLite3::Blob.superclass == String, "ab".to_blob.class, "ab".to_blob == "ab"]
end
check("String#to_blob", [SQLite3::Blob, "ab"]) { blob = "ab".to_blob; [blob.class, blob.to_s] }

check("SQLite3::HashResultSet", [SQLite3::ResultSet, SQLite3::HashResultSet, SQLite3::ResultSet]) do
  rows = mem(results_as_hash: true)
  plain = mem
  [SQLite3::HashResultSet.superclass, rows.query("select 1 as x").class, plain.query("select 1 as x").class]
end
check("SQLite3::Database#build_result_set", [SQLite3::ResultSet, SQLite3::HashResultSet]) do
  plain = mem
  rows = mem(results_as_hash: true)
  [plain.build_result_set(plain.prepare("select 1")).class, rows.build_result_set(rows.prepare("select 1")).class]
end
check("SQLite3::Database::FunctionProxy", [3, 7, nil]) do
  proxy = SQLite3::Database::FunctionProxy.new
  proxy.result = 3
  proxy[:key] = 7
  [proxy.result, proxy[:key], proxy[:other]]
end
check("SQLite3::Value", [[:handle, :length, :null?, :to_blob, :to_f, :to_i, :to_int64, :to_s, :type], NoMethodError]) do
  methods = SQLite3::Value.instance_methods(false).sort
  failure = begin
    SQLite3::Value.new(mem, 1)
  rescue NoMethodError
    NoMethodError
  end
  [methods, failure]
end

observe("SQLite3::ForkSafety.hook!") { SQLite3::ForkSafety.hook! }
check("SQLite3::ForkSafety.track", Array) { SQLite3::ForkSafety.track(mem).class }
check("SQLite3::ForkSafety::CoreExt", [Module, [:_fork]]) do
  [SQLite3::ForkSafety::CoreExt.class, SQLite3::ForkSafety::CoreExt.instance_methods(false)]
end

check("SQLite3::Database.new(to_path)", SQLite3::Database) do
  path = Object.new
  def path.to_path
    ":memory:"
  end
  SQLite3::Database.new(path).class
end
check("SQLite3::Database.open(block)", [42, true, SQLite3::Database]) do
  opened = nil
  value = SQLite3::Database.open(":memory:") { |db| opened = db; 42 }
  [value, opened.closed?, SQLite3::Database.open(":memory:").class]
end
check("SQLite3::Database.new(block)", [true, true]) do
  opened = nil
  db = SQLite3::Database.new(":memory:") { |d| opened = d; 42 }
  [db.equal?(opened), db.closed?]
end
check("SQLite3::Database#results_as_hash(default)", [nil, true]) do
  [mem.results_as_hash, mem(results_as_hash: true).results_as_hash]
end
check("SQLite3::Database#filename(memory)", ["", ""]) { [mem.filename, SQLite3::Database.new("").filename] }
check("SQLite3::Database#close(self)", true) { db = mem; db.close.equal?(db) }
check("SQLite3::Database#busy_timeout(self)", true) { db = mem; db.busy_timeout(100).equal?(db) }
check("SQLite3::Database#collations", {}) { mem.collations }

check("SQLite3::Database#execute(frozen)", [true, true]) do
  db = sample
  [db.execute("select a from t").frozen?, db.execute("select a from t where 0").frozen?]
end
check("SQLite3::Database#execute(hash-bind)", [[[5]], [[1, 2]], [[5]], [[1, 2]], [[1, 2]]]) do
  db = mem
  [
    db.execute("select :a", { "a" => 5 }),
    db.execute("select :a, :b", { a: 1, b: 2 }),
    db.execute("select :a", a: 5),
    db.execute("select ?, :a", [1, { a: 2 }]),
    db.execute("select :a, :b", [{ ":a" => 1, "b" => 2 }])
  ]
end
check("SQLite3::Database#execute2", [[["a", "b"], [1, "x"], [2, "y"], [3, "z"]], [["a"], [3]], [["a", "b"], [1, "x"]]]) do
  db = sample
  seen = []
  db.execute2("select a, b from t where a = ?", 1) { |row| seen << row }
  [db.execute2("select a, b from t order by a"), db.execute2("select a from t where a = ?", 3), seen]
end
check("SQLite3::Database#execute2(hash)", [["a"], { "a" => 1 }]) do
  db = sample(results_as_hash: true)
  db.execute2("select a from t where a = 1")
end
check("SQLite3::Database#transaction(mode-sql)", [true, true, true]) do
  db = mem
  by_mode = begin
    db.transaction(:bogus) {}
    false
  rescue SQLite3::Exception => e
    e.message.start_with?('near "bogus": syntax error')
  end
  by_default = begin
    db.commit
    db.commit
  rescue SQLite3::Exception => e
    e.message.start_with?("cannot commit - no transaction is active")
  end
  by_rollback = begin
    db.rollback
  rescue SQLite3::Exception => e
    e.message.start_with?("cannot rollback - no transaction is active")
  end
  [by_mode, by_default, by_rollback]
end
check("SQLite3::Database#transaction", [7, [[1]], true]) do
  db = mem
  db.execute("create table r(a)")
  value = db.transaction { |d| d.execute("insert into r values (1)"); 7 }
  begin
    db.transaction { |d| d.execute("insert into r values (2)"); raise ArgumentError, "boom" }
  rescue ArgumentError
  end
  [value, db.execute("select count(*) from r"), db.transaction]
end
check("SQLite3::Database#integrity_check(rows)", [[["ok"]], [["ok"]]]) { db = mem; [db.integrity_check, db.quick_check] }
check("SQLite3::Database#journal_mode=(validation)", [true, true, true, true]) do
  db = mem
  [
    [:journal_mode=, :bogus, "unrecognized journal_mode :bogus"],
    [:locking_mode=, "bogus", 'unrecognized locking_mode "bogus"'],
    [:wal_checkpoint=, :bogus, "unrecognized wal_checkpoint :bogus"],
    [:encoding=, "bogus", 'unrecognized encoding "bogus"']
  ].map do |setter, value, message|
    begin
      db.send(setter, value)
      false
    rescue SQLite3::Exception => e
      e.class == SQLite3::Exception && e.message == message
    end
  end
end

{
  "SQLite3::Pragmas::SYNCHRONOUS_MODES" => :SYNCHRONOUS_MODES,
  "SQLite3::Pragmas::TEMP_STORE_MODES" => :TEMP_STORE_MODES,
  "SQLite3::Pragmas::AUTO_VACUUM_MODES" => :AUTO_VACUUM_MODES,
  "SQLite3::Pragmas::JOURNAL_MODES" => :JOURNAL_MODES,
  "SQLite3::Pragmas::LOCKING_MODES" => :LOCKING_MODES,
  "SQLite3::Pragmas::ENCODINGS" => :ENCODINGS,
  "SQLite3::Pragmas::WAL_CHECKPOINTS" => :WAL_CHECKPOINTS
}.each do |label, name|
  observe(label) { [SQLite3::Pragmas.const_get(name), SQLite3::Database.const_get(name).equal?(SQLite3::Pragmas.const_get(name))] }
end

check("SQLite3::Statement#types(case)", [["integer", "varchar(5)", nil], ["integer", "varchar(5)", nil], ["integer", "varchar(5)", nil]]) do
  db = mem
  db.execute("create table q(x INTEGER, y VarChar(5))")
  [db.prepare("select x, y, x+1 from q").types, db.query("select x, y, x+1 from q").types, db.prepare("select x, y, x+1 from q").execute.types]
end

check("SQLite3::Statement#bind_param(true)", [RuntimeError, "can't prepare TrueClass"]) do
  begin
    mem.prepare("select ?").bind_param(1, true)
  rescue RuntimeError => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement#bind_param(false)", [RuntimeError, "can't prepare FalseClass"]) do
  begin
    mem.prepare("select ?").bind_param(1, false)
  rescue RuntimeError => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement#bind_param(Symbol)", [RuntimeError, "can't prepare Symbol"]) do
  begin
    mem.prepare("select ?").bind_param(1, :sym)
  rescue RuntimeError => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement#bind_param(Time)", [RuntimeError, "can't prepare Time"]) do
  begin
    mem.prepare("select ?").bind_param(1, Time.at(0))
  rescue RuntimeError => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement#bind_param(Object)", [RuntimeError, "can't prepare Object"]) do
  begin
    mem.prepare("select ?").bind_param(1, Object.new)
  rescue RuntimeError => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement#bind_param(bigint)", [[[9.223372036854776e+18]], [[9223372036854775807]], [[-9223372036854775808]], [[-9.223372036854776e+18]], [[1.8446744073709552e+19]]]) do
  db = mem
  [
    db.execute("select ?", [2**63]),
    db.execute("select ?", [2**63 - 1]),
    db.execute("select ?", [-2**63]),
    db.execute("select ?", [-2**63 - 1]),
    db.execute("select ?", [2**64])
  ]
end
check("SQLite3::Statement#bind_param(key)", [[4], [4], [4], [4], [:no_such, :no_such, :no_such]]) do
  db = mem
  bound = ["a", ":a", :a, :":a"].map do |key|
    statement = db.prepare("select :a")
    statement.bind_param(key, 4)
    statement.step
  end.first(4)
  rejected = ["@a", "$a", "zz"].map do |key|
    statement = db.prepare("select @a, $a, :b")
    begin
      statement.bind_param(key, 4)
      :bound
    rescue SQLite3::Exception => e
      e.message == "no such bind parameter" ? :no_such : e.message
    end
  end
  [bound[0], bound[1], bound[2], bound[3], rejected]
end
check("SQLite3::Statement#bind_param(index-0)", [SQLite3::Exception, "no such bind parameter"]) do
  begin
    mem.prepare("select ?").bind_param(0, 1)
  rescue SQLite3::Exception => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement#bind_param(name)", [SQLite3::Exception, "no such bind parameter"]) do
  begin
    mem.prepare("select :a").bind_param("zz", 1)
  rescue SQLite3::Exception => e
    [e.class, e.message]
  end
end

check("SQLite3::Statement#sql", ["select 1", "select 1;", " select 1;", "-- c\nselect 1 ;", "select 1", "select a\nfrom t;"]) do
  db = sample
  [
    db.prepare("select 1").sql,
    db.prepare("select 1;  select 2").sql,
    db.prepare(" select 1;  select 2").sql,
    db.prepare("-- c\nselect 1 ;\n").sql,
    db.prepare("select 1;").sql.chomp(";"),
    db.prepare("select a\nfrom t; select 2").sql
  ]
end
check("SQLite3::Statement#remainder", [" select 2", "", "  ", "\n"]) do
  db = sample
  [
    db.prepare("select 1; select 2").remainder,
    db.prepare("select 1").remainder,
    db.prepare("select 1;  ").remainder,
    db.prepare("-- c\nselect 1 ;\n").remainder
  ]
end
check("SQLite3::Database#execute_batch", [[2], [1], nil, nil, [4, 5], [6]]) do
  db = sample
  [
    db.execute_batch("select 1; select 2"),
    db.execute_batch("select 1; -- c"),
    db.execute_batch(""),
    db.execute_batch("-- c"),
    db.execute_batch("select 4, 5"),
    db.execute_batch("select 6".freeze)
  ]
end
check("SQLite3::Database#execute_batch(bind_vars)", [7, 8, 8, nil, 5, 9]) do
  db = SQLite3::Database.new(":memory:")
  db.execute("create table e (a)")
  db.execute_batch("insert into e values (?)", [7])
  db.execute_batch("insert into e values (?); insert into e values (?)", [8])
  db.execute_batch("insert into e values (?)", [1, 2])
  db.execute_batch("insert into e values (5)", [1])
  db.execute_batch("insert into e values (:v)", {v: 9})
  db.execute("select a from e").flatten
end
check("SQLite3::Statement.new(closed-database)", [ArgumentError, "prepare called on a closed database"]) do
  db = SQLite3::Database.new(":memory:")
  db.close
  begin
    db.execute_batch("select 1")
  rescue ArgumentError => e
    [e.class, e.message]
  end
end
check("SQLite3::Statement.new(non-String)", [[NoMethodError, "undefined method 'encode' for an instance of Symbol"], [NoMethodError, "undefined method 'encoding' for an instance of Integer"], [["a"]]]) do
  db = sample
  [:select, 1].map do |sql|
    db.execute(sql)
  rescue NoMethodError => e
    [e.class, e.message]
  end << db.execute("select 'a'".b)
end
check("SQLite3::Statement#sql(closed)", [true, SQLite3::Exception, "cannot use a closed statement"]) do
  statement = mem.prepare("select 1")
  frozen = statement.sql.frozen?
  statement.close
  begin
    statement.sql
  rescue SQLite3::Exception => e
    [frozen, e.class, e.message]
  end
end
check("SQLite3::Statement#execute!", [[[1, "x"], [2, "y"], [3, "z"]], [[1], [2]]]) do
  db = sample
  seen = []
  db.prepare("select a from t order by a limit 2").execute! { |row| seen << row }
  [db.prepare("select a, b from t order by a").execute!, seen]
end
check("SQLite3::Statement#execute", [SQLite3::ResultSet, SQLite3::HashResultSet]) do
  [sample.prepare("select a from t").execute.class, sample(results_as_hash: true).prepare("select a from t").execute.class]
end

check("SQLite3::ResultSet#next_hash", [{ "a" => 1, "b" => "x" }, { "a" => 2, "b" => "y" }, { "a" => 3, "b" => "z" }, nil]) do
  results = sample.query("select a, b from t order by a")
  [results.next_hash, results.next_hash, results.next_hash, results.next_hash]
end
check("SQLite3::ResultSet#each_hash", [{ "a" => 1, "b" => "x" }, { "a" => 2, "b" => "y" }, { "a" => 3, "b" => "z" }]) do
  seen = []
  sample.query("select a, b from t order by a").each_hash { |row| seen << row }
  seen
end

source = {
  "ResultSet" => ->(db) { db.query("select a, b from t order by a") },
  "Statement" => ->(db) { db.prepare("select a, b from t order by a") }
}
operations = {
  "all?" => ->(e) { e.all? { |row| row[0] > 0 } },
  "any?" => ->(e) { e.any? { |row| row[0] > 2 } },
  "chunk" => ->(e) { e.chunk { |row| row[0].odd? }.to_a },
  "chunk_while" => ->(e) { e.chunk_while { |a, b| b[0] == a[0] + 1 }.to_a },
  "collect" => ->(e) { e.collect { |row| row[1] } },
  "collect_concat" => ->(e) { e.collect_concat { |row| row } },
  "count" => ->(e) { e.count },
  "cycle" => ->(e) { seen = []; e.cycle(2) { |row| seen << row[0] }; seen },
  "detect" => ->(e) { e.detect { |row| row[0] == 2 } },
  "drop" => ->(e) { e.drop(1) },
  "drop_while" => ->(e) { e.drop_while { |row| row[0] < 3 } },
  "each_cons" => ->(e) { seen = []; e.each_cons(2) { |pair| seen << pair }; seen },
  "each_entry" => ->(e) { seen = []; e.each_entry { |row| seen << row }; seen },
  "each_slice" => ->(e) { seen = []; e.each_slice(2) { |slice| seen << slice }; seen },
  "each_with_index" => ->(e) { seen = []; e.each_with_index { |row, i| seen << [row[0], i] }; seen },
  "each_with_object" => ->(e) { e.each_with_object([]) { |row, memo| memo << row[1] } },
  "entries" => ->(e) { e.entries },
  "filter" => ->(e) { e.filter { |row| row[0] > 1 } },
  "filter_map" => ->(e) { e.filter_map { |row| row[1] if row[0] > 1 } },
  "find" => ->(e) { e.find { |row| row[1] == "y" } },
  "find_all" => ->(e) { e.find_all { |row| row[0] < 3 } },
  "find_index" => ->(e) { e.find_index { |row| row[0] == 3 } },
  "first" => ->(e) { [e.first, e.first(2)] },
  "flat_map" => ->(e) { e.flat_map { |row| [row[0], row[0]] } },
  "grep" => ->(e) { e.grep(Array) },
  "grep_v" => ->(e) { e.grep_v(Hash) },
  "group_by" => ->(e) { e.group_by { |row| row[0].odd? } },
  "include?" => ->(e) { e.include?([2, "y"]) },
  "inject" => ->(e) { e.inject(0) { |sum, row| sum + row[0] } },
  "lazy" => ->(e) { e.lazy.map { |row| row[0] * 2 }.first(2) },
  "map" => ->(e) { e.map { |row| row[0] } },
  "max" => ->(e) { e.max },
  "max_by" => ->(e) { e.max_by { |row| -row[0] } },
  "member?" => ->(e) { e.member?([9, "q"]) },
  "min" => ->(e) { e.min },
  "min_by" => ->(e) { e.min_by { |row| -row[0] } },
  "minmax" => ->(e) { e.minmax },
  "minmax_by" => ->(e) { e.minmax_by { |row| -row[0] } },
  "none?" => ->(e) { e.none? { |row| row[0] > 5 } },
  "one?" => ->(e) { e.one? { |row| row[0] == 1 } },
  "partition" => ->(e) { e.partition { |row| row[0] > 1 } },
  "reduce" => ->(e) { e.reduce(1) { |product, row| product * row[0] } },
  "reject" => ->(e) { e.reject { |row| row[0] > 1 } },
  "reverse_each" => ->(e) { seen = []; e.reverse_each { |row| seen << row[0] }; seen },
  "select" => ->(e) { e.select { |row| row[0] != 2 } },
  "sort" => ->(e) { e.sort },
  "sort_by" => ->(e) { e.sort_by { |row| -row[0] } },
  "sum" => ->(e) { e.sum { |row| row[0] } },
  "take" => ->(e) { e.take(2) },
  "take_while" => ->(e) { e.take_while { |row| row[0] < 3 } },
  "tally" => ->(e) { e.tally },
  "to_h" => ->(e) { e.to_h },
  "to_set" => ->(e) { e.to_set.to_a.sort },
  "uniq" => ->(e) { e.uniq { |row| row[0].odd? } },
  "zip" => ->(e) { e.zip([10, 20, 30]) }
}
source.each do |klass, make|
  operations.each do |name, operation|
    observe("SQLite3::#{klass}##{name}") { operation.call(make.call(sample)) }
  end
end

pragma_db = lambda do
  db = mem
  db.execute("create table p(a integer primary key, b unique, c references p(a))")
  db
end

%w[
  automatic_index cache_spill cell_size_check checkpoint_fullfsync count_changes defer_foreign_keys
  full_column_names fullfsync legacy_file_format query_only read_uncommitted recursive_triggers
  reverse_unordered_selects secure_delete short_column_names
].each do |name|
  observe("SQLite3::Database##{name}") { pragma_db.call.send(name) }
  observe("SQLite3::Database##{name}=") do
    db = pragma_db.call
    db.send("#{name}=", true)
    on = db.send(name)
    db.send("#{name}=", false)
    [on, db.send(name)]
  end
end

observe("SQLite3::Database#vdbe_trace") { pragma_db.call.vdbe_trace }
observe("SQLite3::Database#vdbe_trace=") { db = pragma_db.call; [db.send(:vdbe_trace=, true), db.send(:vdbe_trace=, false)] }

%w[
  case_sensitive_like ignore_check_constraints parser_trace vdbe_addoptrace vdbe_debug vdbe_listing writable_schema
].each do |name|
  observe("SQLite3::Database##{name}=") do
    db = pragma_db.call
    [db.send("#{name}=", true), db.send("#{name}=", "no"), db.send("#{name}=", 1), db.send("#{name}=", nil)]
  end
end
check("SQLite3::Database#set_boolean_pragma", [true, true, true]) do
  db = pragma_db.call
  db.set_boolean_pragma("recursive_triggers", "yes")
  yes = db.recursive_triggers
  db.set_boolean_pragma("recursive_triggers", "F")
  no = db.recursive_triggers
  failure = begin
    db.set_boolean_pragma("recursive_triggers", :maybe)
  rescue SQLite3::Exception => e
    e.message == "unrecognized pragma parameter :maybe"
  end
  [yes && !no, failure, db.get_boolean_pragma("recursive_triggers") == false]
end
observe("SQLite3::Database#get_boolean_pragma") { pragma_db.call.get_boolean_pragma("foreign_keys") }

%w[
  application_id cache_size journal_size_limit max_page_count mmap_size schema_cookie schema_version
  soft_heap_limit user_cookie user_version wal_autocheckpoint data_version page_count
].each do |name|
  observe("SQLite3::Database##{name}") { pragma_db.call.send(name) }
end
%w[
  application_id cache_size journal_size_limit max_page_count mmap_size schema_version
  soft_heap_limit user_cookie user_version wal_autocheckpoint
].each do |name|
  observe("SQLite3::Database##{name}=") do
    db = pragma_db.call
    db.send("#{name}=", "7")
    db.send(name)
  end
end
observe("SQLite3::Database#schema_cookie=") { db = pragma_db.call; db.schema_cookie = 5; db.schema_cookie }
observe("SQLite3::Database#get_int_pragma") { pragma_db.call.get_int_pragma("user_version") }
observe("SQLite3::Database#set_int_pragma") { db = pragma_db.call; db.set_int_pragma("user_version", "12"); db.user_version }
observe("SQLite3::Database#threads") { pragma_db.call.threads.class }
observe("SQLite3::Database#threads=") { db = pragma_db.call; db.threads = 1; db.threads.class }

observe("SQLite3::Database#default_synchronous") { pragma_db.call.default_synchronous }
observe("SQLite3::Database#default_synchronous=") { db = pragma_db.call; db.default_synchronous = :full; db.default_synchronous }
observe("SQLite3::Database#default_temp_store") { pragma_db.call.default_temp_store }
observe("SQLite3::Database#default_temp_store=") { db = pragma_db.call; db.default_temp_store = "memory"; db.default_temp_store }
observe("SQLite3::Database#temp_store") { pragma_db.call.temp_store }
observe("SQLite3::Database#temp_store=") { db = pragma_db.call; db.temp_store = :memory; db.temp_store }
observe("SQLite3::Database#locking_mode") { pragma_db.call.locking_mode }
observe("SQLite3::Database#locking_mode=") { db = pragma_db.call; db.locking_mode = "EXCLUSIVE"; db.locking_mode }
observe("SQLite3::Database#wal_checkpoint") { pragma_db.call.wal_checkpoint }
observe("SQLite3::Database#wal_checkpoint=") { db = pragma_db.call; db.wal_checkpoint = :passive; db.wal_checkpoint }
observe("SQLite3::Database#get_enum_pragma") { pragma_db.call.get_enum_pragma("synchronous") }
observe("SQLite3::Database#set_enum_pragma") do
  db = pragma_db.call
  db.set_enum_pragma("synchronous", "off", SQLite3::Pragmas::SYNCHRONOUS_MODES)
  [db.synchronous, db.set_enum_pragma("synchronous", "full", [["full", "2"], ["normal", "1"]]), db.synchronous]
end
check("SQLite3::Database#encoding=", [[], []]) do
  db = mem
  [db.send(:encoding=, "utf-8"), db.send(:encoding=, "UTF-8")]
end

observe("SQLite3::Database#collation_list") { pragma_db.call.collation_list.map { |row| row[1] }.sort }
observe("SQLite3::Database#compile_options") { pragma_db.call.compile_options.class }
observe("SQLite3::Database#database_list") { pragma_db.call.database_list }
observe("SQLite3::Database#stats") { pragma_db.call.stats }
observe("SQLite3::Database#foreign_key_check") { pragma_db.call.foreign_key_check }
observe("SQLite3::Database#quick_check") { pragma_db.call.quick_check }
observe("SQLite3::Database#foreign_key_list") { pragma_db.call.foreign_key_list("p") }
observe("SQLite3::Database#incremental_vacuum") { pragma_db.call.incremental_vacuum(1) }
observe("SQLite3::Database#index_info") { pragma_db.call.index_info("sqlite_autoindex_p_1") }
observe("SQLite3::Database#index_list") { pragma_db.call.index_list("p") }
observe("SQLite3::Database#index_xinfo") { pragma_db.call.index_xinfo("sqlite_autoindex_p_1") }
observe("SQLite3::Database#get_query_pragma") do
  db = pragma_db.call
  seen = []
  db.get_query_pragma("index_list", "p") { |row| seen << row }
  [db.get_query_pragma("table_info", "p").size, db.get_query_pragma("foreign_key_check", "p"), seen]
end
observe("SQLite3::Database#optimize") { db = pragma_db.call; [db.optimize, db.optimize(SQLite3::Constants::Optimize::DEFAULT)] }
observe("SQLite3::Database#shrink_memory") { pragma_db.call.shrink_memory }
observe("SQLite3::Database#table_info") do
  db = mem
  db.execute("create table w(id INTEGER PRIMARY KEY, name VarChar(9) DEFAULT 'it''s', n int DEFAULT NULL, q text DEFAULT \"dq\", z real DEFAULT 1.5)")
  seen = []
  result = db.table_info("w") { |row| seen << row }
  [db.table_info("w"), result, seen.size]
end

check("SQLite3::Database#query(block)", [[[1]], true]) do
  db = mem
  closed = nil
  rows = db.query("select ?", [1]) { |results| closed = results; results.to_a }
  [rows, closed.closed?]
end

SQLite3::ForkSafety.suppress_warnings!
observe("SQLite3::ForkSafety.discard") { SQLite3::ForkSafety.discard }

check_finish
