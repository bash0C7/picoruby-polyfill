require_relative "check"
gem "sqlite3", "2.9.2" if RUBY_ENGINE == "ruby"
require "sqlite3"

def mem(options = {})
  SQLite3::Database.new(":memory:", options)
end

def failure(*classes)
  yield
  nil
rescue *classes => e
  [e.class, e.message.lines.first.chomp.start_with?("dlopen", "not authorized", "attempt to write", "conflicting options", "unable to open")]
end

check("SQLite3::Database#initialize_extensions", [nil, nil, TypeError, "extensions must be an Array", SQLite3::SQLException, true, SQLite3::SQLException, true]) do
  db = mem
  nothing = db.initialize_extensions(nil)
  empty = db.initialize_extensions([])
  wrong = begin
    db.initialize_extensions("x")
  rescue TypeError => e
    [e.class, e.message]
  end
  missing = failure(SQLite3::Exception) { db.initialize_extensions(["/nonexistent_sqlite3_polyfill.so"]) }
  disabled = failure(SQLite3::Exception) { db.load_extension("/nonexistent_sqlite3_polyfill.so") }
  [nothing, empty, *wrong, *missing, *disabled]
end
check("SQLite3::Database.new(extensions:)", [SQLite3::Database, SQLite3::SQLException, true]) do
  empty = mem(extensions: []).class
  missing = failure(SQLite3::Exception) { mem(extensions: ["/nonexistent_sqlite3_polyfill.so"]) }
  [empty, *missing]
end
check("SQLite3::Database.new(:memory:,readonly:)", [true, true, [SQLite3::ReadOnlyException, true], true, [RuntimeError, true], [RuntimeError, true], false, true]) do
  readonly = SQLite3::Database.new(":memory:", readonly: true)
  flagged = SQLite3::Database.new(":memory:", flags: SQLite3::Constants::Open::READONLY)
  [
    readonly.readonly?,
    flagged.readonly?,
    failure(SQLite3::Exception) { readonly.execute("create table a(b)") },
    SQLite3::Database.new(":memory:", readwrite: true).readonly? == false,
    failure(RuntimeError) { SQLite3::Database.new(":memory:", readonly: true, readwrite: true) },
    failure(RuntimeError) { SQLite3::Database.new(":memory:", readonly: true, flags: 1) },
    mem.readonly?,
    SQLite3::Database.new(":memory:", readonly: true, results_as_hash: true).results_as_hash
  ]
end
check("SQLite3::Database.new(open-failure-code)", [SQLite3::CantOpenException, 14, true]) do
  begin
    SQLite3::Database.new("/nonexistent_sqlite3_polyfill_dir/a.db")
  rescue SQLite3::CantOpenException => e
    [e.class, e.code, e.message.start_with?("unable to open")]
  end
end
check("SQLite3::Statement#bind_param(Blob)", [[["blob"]], [["blob"]], [[0, 255], "ASCII-8BIT"], [["text"]], [["text"]]]) do
  db = mem
  blob = "\x00\xff".to_blob
  value = db.execute("select ?", [blob])[0][0]
  [
    db.execute("select typeof(?)", ["ab".to_blob]),
    db.execute("select typeof(?)", [SQLite3::Blob.new("ab")]),
    [value.bytes, value.encoding.to_s],
    db.execute("select typeof(?)", ["ab"]),
    db.execute("select typeof(?)", [SQLite3::Blob.new("ab").to_s])
  ]
end

check_finish
