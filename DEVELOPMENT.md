# Developing picoruby-polyfill

Where each kind of difference goes, how to trace a difference, and the checks to run before a commit are in CLAUDE.md.

## Layout

This repository is the gem `picoruby-polyfill`. The gem ships `picoruby/lib`, the three license files and `README.md`, as listed in `spec.files` of `picoruby-polyfill.gemspec`.

| Part | Runs on | In the gem | Role |
| --- | --- | --- | --- |
| `picoruby/lib/<feature>.rb` | PicoRuby | Yes | Replacements for CRuby's standard library and C extensions. File names match CRuby's feature names |
| `picoruby/lib/picoruby_polyfill.rb`, `picoruby/lib/picoruby_polyfill/` | PicoRuby | Yes | Methods and classes that make PicoRuby's core behave as CRuby's. `picoruby_polyfill.rb` requires each topic, then `thread`, `picoruby_polyfill/cooperative_io` and `process_system` |
| `test/polyfillability` | CRuby and PicoRuby | No | Polyfillability tests. Run the same code on CRuby and PicoRuby and compare the results |
| `tools` | CRuby | No | Development scripts |

picoruby-bundler (https://github.com/bash0C7/picoruby-bundler) loads the gem on PicoRuby through two entries of `spec.metadata` in the gemspec. In the `.bundle/picoruby/setup.rb` it writes on `bundle install`, it puts the gem's `picoruby_load_path` directory (`picoruby/lib`) in front of `$LOAD_PATH` and requires the `picoruby_require` feature (`picoruby_polyfill`). `picoruby/lib` is not in the gem's `require_paths`, so on CRuby its files are not on `$LOAD_PATH`.

On a PicoRuby that has `SQLite3` built in, `StdlibOnBuiltin::POLYFILLS` in `picoruby_polyfill/stdlib_on_builtin.rb` makes `require "sqlite3"` load `sqlite3_core.rb` and `sqlite3_pragmas.rb`, which bring the built-in SQLite3 to the behavior of the sqlite3 gem 2.9.2. A PicoRuby without `SQLite3` raises `LoadError` on `require "sqlite3"` before either is loaded.

`require "yaml"` loads `picoruby_polyfill/yaml_dump.rb` and `psych.rb` through the same `POLYFILLS` table. `yaml_dump.rb` defines `Psych.dump`, `Psych.safe_dump`, `Psych.dump_stream`, `Object#to_yaml`, `Object.yaml_tag`, `Set#encode_with`, `Set#init_with` and `Psych::Coder`, and requires `date` as psych does. `yaml_emitter.rb` builds the node tree as `Psych::Visitors::YAMLTree` does and writes it as libyaml's emitter does; `yaml_nonword.rb`, written by `tools/gen_yaml_nonword.rb`, holds the code points of the Basic Multilingual Plane that `[[:word:]]` does not match.

`StdlibOnBuiltin::NAMES` lists the features whose CRuby file is loaded, after the built-in one is required, from the first directory on `$LOAD_PATH` that has it: `time` and `json`. For `json` that file is the json gem's `json.rb`: CRuby's default gem, or the gem a `Gemfile.lock` pins. `picoruby/lib/json/ext/parser.rb` and `picoruby/lib/json/ext/generator.rb` stand for the gem's two C extensions, `JSON::Ext::ParserConfig` and `JSON::Ext::Generator`, so the gem's Ruby files load unchanged. `StdlibOnBuiltin::BEFORE` names the files required before the first `require "json"` or `require "json/common"`: `picoruby_polyfill/json_builtin.rb` removes the constants of the built-in JSON that the gem defines itself. `parser.rb` and `generator.rb` read `JSON::VERSION` and behave as the C extensions of json 2.18, 2.19, 3.0, 3.1 and 3.2 do. `JSON::ResumableParser` of json 3 is not defined.

The prism gem loads its FFI backend, `lib/prism/ffi.rb`, on every engine but CRuby's. `StdlibOnBuiltin::REPLACEMENTS` makes a `require` of a name ending in `prism/ffi` load `picoruby_polyfill/prism_ffi.rb` instead, on a PicoRuby that defines `PrismNative`. That module is defined by picoruby-bundler's `examples/build_config/host-bundler.rb`, which builds the serialization functions of the Prism inside `mruby-compiler` into PicoRuby. `prism_ffi.rb` is `lib/prism/ffi.rb` with the calls into libprism made to `PrismNative`, and raises the errors of the gem's C extension for options of the wrong type. A PicoRuby without `PrismNative` loads the gem's own `lib/prism/ffi.rb`.

`require "ripper"` loads `picoruby/lib/ripper.rb`, which requires the prism gem and its `prism/translation/ripper/shim`, so that `Ripper` is `Prism::Translation::Ripper`, and adds what CRuby's `Ripper` has and the translation lacks: `Ripper::Version`, `Ripper.dedent_string`, `Ripper.slice`, `Ripper.token_match`, `Ripper::TokenPattern`, `Ripper::Lexer#tokenize`, `Ripper::Lexer::State#==` of two states, the `NONE` of `Ripper.lex_state_name(0)`, the first line given to `Ripper.new`, and the class names without the `Prism::Translation::` prefix. `picoruby/lib/ripper/core.rb`, `lexer.rb`, `filter.rb` and `sexp.rb` require `ripper`. The same `REPLACEMENTS` table makes a `require` of `prism/translation/ripper/sexp` load `picoruby_polyfill/prism_ripper_sexp.rb`, which is the gem's `sexp.rb` with `private_instance_methods(false).grep(/\Aon_/) { $'.to_sym }` written without the `$'` in a `grep` block: a PicoRuby `$~` belongs to the method scope, `Enumerable#grep` is Ruby code there, and the match it makes does not reach the block's scope. The differences left are the `ripper_unsupported.txt` entries, the `state` of the tokens `Ripper.lex` returns, and the messages of `raise_errors`, which come from prism's parser instead of parse.y.

`picoruby_polyfill/regexp.rb` brings `Regexp`, `MatchData` and `String#split` to CRuby's behavior on a PicoRuby whose `Regexp` is `mruby-regexp`, the engine of picoruby-bundler's `examples/build_config/host-bundler.rb`. It defines `MatchData#bytebegin`, `byteend`, `match` and `match_length`, `byteoffset`, `deconstruct` and `deconstruct_keys` where they are missing, and `named_captures(symbolize_names:)`. It defines `Regexp::FIXEDENCODING` and `NOENCODING`, `Regexp.try_convert`, `Regexp.linear_time?`, `Regexp.timeout`, `Regexp.timeout=`, `Regexp#timeout`, `Regexp#~`, `Regexp#encoding` and `Regexp#fixed_encoding?`. The timeouts are stored and returned; no match is stopped by them. `Regexp.linear_time?` answers from the source: false when it has a backreference, a subexpression call, an absence operator or a conditional. `Regexp#initialize` takes `timeout:`, copies the source String, converts it with `to_str`, refuses option letters other than `imxunes`, and keeps the `u` and `n` flags that `mruby-regexp` drops, which `Regexp#options` reports with the fixed encoding flag of a non-ASCII source. `Regexp#inspect` escapes `/`, `Regexp.escape` and `Regexp.quote` take a Symbol, and `String#split` yields the parts to a block.

`Regexp#initialize` replaces each `\X` outside a character class by `PicorubyPolyfillGraphemeBreak::SOURCE`, which `picoruby_polyfill/grapheme_break.rb` defines, and `Regexp#source`, `to_s` and `inspect` still show `\X`. `tools/gen_grapheme_break.rb` writes `grapheme_break.rb` from the running CRuby: the code point ranges of `\p{Grapheme_Cluster_Break=...}`, `Extended_Pictographic`, `Regional_Indicator` and `InCB=...`, arranged as `node_extended_grapheme_cluster` of CRuby 4.0.5's `regparse.c` arranges them. The file is required on the first `\X`.

`PosixNative`, which picoruby-bundler's `examples/build_config/host-bundler.rb` builds into PicoRuby, gives the polyfill the POSIX calls that `mruby-io` and `mruby-process` keep from Ruby. On a PicoRuby that defines it, `picoruby_polyfill.rb` requires `picoruby_polyfill/file_stat.rb` and `picoruby_polyfill/io_constants.rb`. `file_stat.rb` builds `File::Stat`, `File.stat`, `File.lstat`, `File#lstat`, `IO#stat` and the times of `File.atime`, `mtime`, `ctime` and `birthtime` and of `File#atime` and the rest from `stat`, `lstat` and `fstat`. `io_constants.rb` gives `File::Constants` the platform's `O_*` values, leaves out the names the platform lacks, and turns an integer mode back into `mruby-io`'s `MRB_O_*` values where `IO.sysopen`, `IO#initialize` and `IO.popen` take it, since `io_mode_to_flags` in `mruby-io` reads those. It defines `IO::SEEK_DATA` and `IO::SEEK_HOLE` and seeks with them through `lseek`. `io/nonblock.rb` reads and sets `O_NONBLOCK` through `fcntl`. The `wait` family in `io_wait.rb`, `IO#readpartial` and the reads of `cooperative_io.rb` ask `PosixNative.read_pending` how much the IO has read ahead. `Process.spawn` starts the child with `PosixNative.spawn`, which takes `pgroup:`, and `Process.setpgid`, `getpgid` and `getpgrp` call it too. A PicoRuby without `PosixNative` has none of these.

`rbconfig` on PicoRuby comes from picoruby-bundler, which writes CRuby's `RbConfig` at `bundle install`. Files here that require `rbconfig`, such as `etc.rb`, use that one.

## Tests

```
rake test
```

`rake test` builds PicoRuby with `bundler-picoruby`'s build (`Bundler::Picoruby.build`) at the revision that `bundler-picoruby` pins, into `test/cache/picoruby/<revision>`. It builds once and reuses the result, and rebuilds when `bundler-picoruby`'s build config or its `mrbgems` change. `rake picoruby:clean` removes the directories of the other revisions. The binary is `test/cache/picoruby/<revision>/build/host/bin/picoruby`.

```
PICORUBY=<binary> rake test
```

runs the tests on `<binary>` and builds nothing. `<binary>` is a PicoRuby built as described in picoruby-bundler's README.

| Task | What it checks |
| --- | --- |
| `rake test:polyfillability` | Runs each test in `test/polyfillability` on CRuby and PicoRuby, and checks that both exit 0, print no `NG` line and the same standard output, and that every name in `<name>_methods.txt` is checked |

`rake test:polyfillability` runs `bundle install` on this repository's `Gemfile`, which holds this gem and `bundler-picoruby`, and then `test/polyfillability/run.rb`. `run.rb` writes the `setup.rb` that PicoRuby loads from that `Gemfile` with `bundler-picoruby`, as `bundle install` does for an app. To test with a local checkout of picoruby-bundler, run `bundle config set --local local.bundler-picoruby <checkout>`.

`json_common` runs its script in a child interpreter (`RbConfig.ruby` on CRuby, `PICORUBY` on PicoRuby), so that `json/common` is the first json file the process requires. `sqlite3_compat` is not in `NAMES`: it runs only on a PicoRuby built with the picoruby-sqlite3 changes that #22 describes (`PICORUBY=<that binary> ruby test/polyfillability/run.rb sqlite3_compat`). `sqlite3` and `sqlite3_compat` run the sqlite3 gem 2.9.2 on CRuby.

`JSON_VERSION=<version> PICORUBY=<binary> ruby test/polyfillability/run.rb json json_common json_add` runs those tests against an installed json gem of that version (`gem install json -v <version>`). On CRuby the tests call `gem "json", <version>`; for PicoRuby `run.rb` puts the gem's `lib` on `$LOAD_PATH` in the generated `setup.rb`. Without `JSON_VERSION` the tests run the default gem, 2.18.0. The method lists are `json_methods.txt` and `json_add_methods.txt` for 2.18.0 and `json_<major.minor>_methods.txt` and `json_add_2.19_methods.txt` for the other versions, written by `dump_methods.rb`; `json_add` does not run for json 3, which has no `json/add`.

`prism` and `ripper` run only on a PicoRuby that defines `PrismNative`, `regexp` only on one that defines `Regexp::STEP_LIMIT`, which `mruby-regexp` defines, and `io_file_constants`, `file_stat`, `io`, `io_wait`, `io_nonblock`, `pathname`, `process_system` and `cooperative_io` only on one that defines `PosixNative`. On any other, `run.rb` prints `SKIP <name>: <reason>` in place of `PASS` or `FAIL`, and the task still exits 0. `REQUIRED_CONSTANTS` in `run.rb` names, for each such test, the constant PicoRuby must define and the reason.

PicoRuby runs each test with the heap size `bundle picoruby exec` gives an app: `PICORUBY_HEAP_SIZE`, or picoruby-bundler's default when it is unset. Each test is stopped after `RUN_TIMEOUT` seconds (default 120). To run some of them, list their names.

```
ruby test/polyfillability/run.rb <name> [<name>...]
```

`run.rb` run directly uses `PICORUBY=<binary>`, or `picoruby` on `PATH` when `PICORUBY` is unset. The binary that `rake test` builds is `test/cache/picoruby/<revision>/build/host/bin/picoruby`.

### Tests in `test/polyfillability`

A test consists of the following files. Adding `<name>` to `NAMES` in `test/polyfillability/run.rb` makes `rake test:polyfillability` run it.

| File | Contents |
| --- | --- |
| `<name>_test.rb` | After `require_relative "check"`, a series of `check(label, expected) { ... }`, `check_raises(label, klass, message)` and `observe(label) { ... }`, ending with `check_finish`. `check` and `check_raises` print `ok <label>` on a match and `NG <label>: ...` otherwise. `observe` prints `ok <label>` and, on the next line, the block's value or the exception it raised, so the comparison of the two outputs checks the value |
| `<name>_methods.txt` | The names of the methods and classes checked, one per line. CRuby's output needs an `ok` line whose label starts with that name as its first word. A list of a CRuby library's API is written by `dump_methods.rb`; a list of the behaviors one fix changes is written with its test |
| `<name>_unsupported.txt` | Names from `<name>_methods.txt` that PicoRuby cannot match, as `<name>: <reason>`. These names need no `ok` line |

Values that vary by OS or machine are printed rather than written as expected values. `run.rb` compares CRuby's and PicoRuby's output line by line.

`ruby test/polyfillability/dump_methods.rb [<dir>]` writes the API lists from the running CRuby into `test/polyfillability`, or into `<dir>`. When several tests check one library, as `bigdecimal_test.rb` and `bigdecimal_math_test.rb` check BigDecimal, it gives each test's list the names that test's CRuby output has an `ok` line for, and stops if a name has none.

## Tools

| Script | What it does |
| --- | --- |
| `tools/check_no_comments.rb <file>...` | Prints the comment lines in the given Ruby files and exits 1 if there are any |
| `tools/gen_sha512_constants.rb` | Generates `picoruby/lib/digest/sha512_constants.rb` |
| `tools/gen_grapheme_break.rb` | Generates `picoruby/lib/picoruby_polyfill/grapheme_break.rb` from the running CRuby |
| `tools/gen_yaml_nonword.rb` | Generates `picoruby/lib/picoruby_polyfill/yaml_nonword.rb` from the running CRuby |
| `tools/gen_ll_parser.rb <grammar.rll> <output.rb>` | Compiles a ruby-ll grammar with the ruby-ll 2.1.4 compiler and writes the parser without the comments the compiler emits. `test/polyfillability/libll_fixtures/sample_parser.rb` is made from `sample_parser.rll` |
| `tools/rb_api.rb defs\|calls\|call-names\|gvars\|consts <file-or-dir>... [-- <name>...]` | Lists, with Prism, the methods a Ruby file defines, the calls it makes, the global variables it reads, writes and aliases, or the qualified constants it names, limited to the names after `--` (for `consts`, the names that start with one of them). A directory stands for every `.rb` file under it |
| `tools/c_func.rb list\|func\|decls\|calls\|assign\|macro\|preproc <file> [<name>]` | Reads C source with tree-sitter: lists functions, prints one function, or lists declarations, calls, assignments, macros or preprocessor branches. `TREE_SITTER_C` names the grammar library |
| `tools/api_gap.rb <cruby-api> <picoruby-api> <source>...` | For each method name in CRuby's API list that the sources call, prints whether PicoRuby's list has it too, CRuby's owners, and the number of calls with the first one |
| `tools/gen_liboga.rb [<Lexer.java>]` | Writes `picoruby/lib/liboga.rb` from the Ragel tables and actions of the oga gem's `ext/java/org/liboga/xml/Lexer.java` |
| `tools/liboga_corpus.rb c\|rb\|pico [<count>]` | Lexes a fixed corpus of XML and HTML fragments with oga's lexer as String, chunked Enumerator and IO input and prints the tokens. `c` uses the gem's C extension, `rb` uses `picoruby/lib/liboga.rb` on CRuby, `pico` uses the `PICO_SETUP` load path on PicoRuby. The outputs of the three modes are equal |
| `tools/native_gems.rb <app>...` | Lists the gems in each app's `Gemfile.lock` that have C extensions or a platform |
| `tools/sqlite3_api_dump.rb` | Prints the API of the sqlite3 gem's `Database`, `Statement` and `ResultSet` |
| `tools/sqlite_virtual_tables.rb <config.json>` | Opens each database the JSON config names with the `sqlite3` command in read-only mode and counts its virtual tables by module |
| `tools/project_survey.rb <repo>...` | Clones each repository (`<owner>/<name>`, or `<name>` under bash0C7) into `tmp/projects`, adds the two lines to its `Gemfile`, and runs `SURVEY_COMMAND` (default: `Bundler.require`) on CRuby and PicoRuby. Writes `tmp/projects/<name>[-<command>].log` |
| `tools/testunit_faults.rb <log> [<marker>]` | Groups the failures, errors and omissions in test-unit output by cause. With a marker, reads the section of the log from that line to the next line starting with `-- ` |

The tools that read code structure use `tools/Gemfile`: `BUNDLE_GEMFILE=tools/Gemfile bundle exec ruby tools/<tool>`.
