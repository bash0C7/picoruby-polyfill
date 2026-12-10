class SQLite3
  module Pragmas
    SYNCHRONOUS_MODES = { "full" => 2, "normal" => 1, "off" => 0 }.freeze
    TEMP_STORE_MODES = { "default" => 0, "file" => 1, "memory" => 2 }.freeze
    AUTO_VACUUM_MODES = { "none" => 0, "full" => 1, "incremental" => 2 }.freeze
    JOURNAL_MODES = {
      "delete" => "delete", "truncate" => "truncate", "persist" => "persist",
      "memory" => "memory", "wal" => "wal", "off" => "off"
    }.freeze
    LOCKING_MODES = { "normal" => "normal", "exclusive" => "exclusive" }.freeze
    ENCODINGS = {
      "utf-8" => "utf-8", "utf-16" => "utf-16", "utf-16le" => "utf-16le", "utf-16be" => "utf-16be"
    }.freeze
    WAL_CHECKPOINTS = {
      "passive" => "passive", "full" => "full", "restart" => "restart", "truncate" => "truncate"
    }.freeze

    def get_boolean_pragma(name)
      get_first_value("PRAGMA #{name}") != 0
    end

    def set_boolean_pragma(name, mode)
      literal = case mode
                when String
                  case mode.downcase
                  when "on", "yes", "true", "y", "t" then "'ON'"
                  when "off", "no", "false", "n", "f" then "'OFF'"
                  end
                when true, 1
                  "ON"
                when false, 0, nil
                  "OFF"
                end
      raise SQLite3::Exception, "unrecognized pragma parameter #{mode.inspect}" unless literal
      execute("PRAGMA #{name}=#{literal}")
    end

    def get_query_pragma(name, *params, &block)
      return execute("PRAGMA #{name}", &block) if params.empty?
      quoted = "'" + params.join("','") + "'"
      execute("PRAGMA #{name}( #{quoted} )", &block)
    end

    def get_enum_pragma(name)
      get_first_value("PRAGMA #{name}")
    end

    def set_enum_pragma(name, mode, enums)
      wanted = mode.to_s.downcase
      match = if enums.is_a?(Array)
                enums.find { |names| names.find { |candidate| candidate.to_s.downcase == wanted } }
              elsif mode.is_a?(String)
                enums.fetch(wanted)
              else
                mode
              end
      raise SQLite3::Exception, "unrecognized #{name} #{mode.inspect}" unless match
      execute("PRAGMA #{name}='#{match}'")
    end

    def get_int_pragma(name)
      get_first_value("PRAGMA #{name}").to_i
    end

    def set_int_pragma(name, value)
      execute("PRAGMA #{name}=#{value.to_i}")
    end

    %w[
      automatic_index cache_spill cell_size_check checkpoint_fullfsync count_changes
      defer_foreign_keys foreign_keys full_column_names fullfsync legacy_file_format
      query_only read_uncommitted recursive_triggers reverse_unordered_selects
      secure_delete short_column_names vdbe_trace
    ].each do |name|
      define_method(name) { get_boolean_pragma(name) }
      define_method("#{name}=") { |mode| set_boolean_pragma(name, mode) }
    end

    %w[
      case_sensitive_like ignore_check_constraints parser_trace vdbe_addoptrace
      vdbe_debug vdbe_listing writable_schema
    ].each do |name|
      define_method("#{name}=") { |mode| set_boolean_pragma(name, mode) }
    end

    %w[
      application_id cache_size default_cache_size journal_size_limit max_page_count
      mmap_size page_size schema_cookie schema_version soft_heap_limit threads
      user_cookie user_version wal_autocheckpoint
    ].each do |name|
      define_method(name) { get_int_pragma(name) }
      define_method("#{name}=") { |value| set_int_pragma(name, value) }
    end

    %w[data_version freelist_count page_count].each do |name|
      define_method(name) { get_int_pragma(name) }
    end

    {
      "auto_vacuum" => AUTO_VACUUM_MODES,
      "default_synchronous" => SYNCHRONOUS_MODES,
      "default_temp_store" => TEMP_STORE_MODES,
      "synchronous" => SYNCHRONOUS_MODES,
      "temp_store" => TEMP_STORE_MODES
    }.each do |name, modes|
      define_method(name) { get_enum_pragma(name) }
      define_method("#{name}=") { |mode| set_enum_pragma(name, mode, modes) }
    end

    {
      "encoding" => ENCODINGS,
      "journal_mode" => JOURNAL_MODES,
      "locking_mode" => LOCKING_MODES,
      "wal_checkpoint" => WAL_CHECKPOINTS
    }.each do |name, modes|
      define_method(name) { get_enum_pragma(name) }
      define_method("#{name}=") { |mode| set_string_pragma(name, mode, modes) }
    end

    %w[collation_list compile_options database_list stats].each do |name|
      define_method(name) { |&block| get_query_pragma(name, &block) }
    end

    %w[foreign_key_list incremental_vacuum index_info index_list index_xinfo].each do |name|
      define_method(name) { |argument, &block| get_query_pragma(name, argument, &block) }
    end

    %w[foreign_key_check integrity_check quick_check].each do |name|
      define_method(name) { |*arguments, &block| get_query_pragma(name, *arguments, &block) }
    end

    def optimize(bitmask = nil)
      return execute("PRAGMA optimize") unless bitmask
      set_int_pragma("optimize", bitmask)
    end

    def shrink_memory
      execute("PRAGMA shrink_memory")
    end

    def table_info(table)
      statement = prepare("PRAGMA table_info(#{table})")
      names = statement.columns
      rows = block_given? ? nil : []
      statement.each do |values|
        row = names.zip(values).to_h
        unquote_default(row)
        row["type"] = row["type"].downcase if row["type"]
        if rows
          rows << row
        else
          yield row
        end
      end
      statement.close
      rows
    end

    private

    def set_string_pragma(name, value, valid_values)
      valid_values.fetch(value.to_s.downcase) do
        raise SQLite3::Exception, "unrecognized #{name} #{value.inspect}"
      end
      set_enum_pragma(name, value, valid_values)
    end

    def unquote_default(row)
      text = row["dflt_value"]
      return unless text.is_a?(String)
      if text.downcase == "null"
        row["dflt_value"] = nil
      elsif text.size >= 2 && text.start_with?("'") && text.end_with?("'")
        row["dflt_value"] = text[1...-1].gsub("''", "'")
      elsif text.size >= 2 && text.start_with?('"') && text.end_with?('"')
        row["dflt_value"] = text[1...-1].gsub('""', '"')
      end
    end
  end
end
