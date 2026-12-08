# Developing picoruby-bundler

Where each kind of difference goes, how to trace a difference, and the checks to run before a commit are in CLAUDE.md.

## Layout

This repository is the Bundler plugin gem `bundler-picoruby`. The gem ships `plugins.rb`, `lib/` and `picoruby/lib/`, as listed in `spec.files` of `bundler-picoruby.gemspec`.

| Part | Runs on | In the gem | Role |
| --- | --- | --- | --- |
| `plugins.rb`, `lib/bundler/picoruby.rb` | CRuby | Yes | Writes `.bundle/picoruby/setup.rb` and `rbconfig.json` on every `bundle install`. Provides the `bundle picoruby` subcommands |
| `picoruby/lib` | PicoRuby | Yes | Replacements for CRuby's standard library and C extensions (file names match CRuby's feature names), methods for compatibility with CRuby (`picoruby_compat`), `bundler/setup` and `rackup/handler/picoruby` |
| `examples/build_config/host-bundler.rb` | PicoRuby build | No | An example build config. Loads PicoRuby's `build_config/host-full.rb` and removes `picoruby-logger` and `picoruby-net-http` |
| `examples/rails` | CRuby | No | An example Rails app template |
| `test` | CRuby and PicoRuby | No | Runs the same code on CRuby and PicoRuby and compares the results |
| `tools` | CRuby | No | Development scripts |

`setup.rb` puts `picoruby/lib` in the plugin's installed directory and the gem directories on `$LOAD_PATH`, and requires `picoruby_compat` and the others. PicoRuby reads it with `picoruby -r .bundle/picoruby/setup.rb <script>`.

`examples/rails/template.rb` is a Rails app template. It writes three places in the generated app:

- `Gemfile`: the plugin line
- `config/application.rb`: `config.action_view.erb_implementation = :erubi`
- `bin/rails`: lines that, when CRuby gets `server` or `s` as the first argument, re-exec `bin/rails` on PicoRuby with the same arguments, passing `setup.rb` with `-r`

`bundle picoruby shims` lists, for each file in `picoruby/lib`, the gem or standard library files it hides on `$LOAD_PATH`.

## Tests

```
PICORUBY=<binary> rake test
```

`<binary>` is a PicoRuby built with `examples/build_config/host-bundler.rb`.

| Task | What it checks |
| --- | --- |
| `rake test:stdlib` | Runs each test in `test/stdlib` on CRuby and PicoRuby, and checks that both exit 0, print no `NG` line and the same standard output, and that every name in `<name>_methods.txt` is checked |
| `rake test:frameworks` | Runs the minitest, test-unit and rspec samples in `test/frameworks` on CRuby and PicoRuby, and checks that the result of each test, the summary line and the exit status match |

Each test in `test/stdlib` is stopped after `RUN_TIMEOUT` seconds (default 120). To run some of them, list their names. Before running `test/frameworks/run.rb` directly, run `BUNDLE_GEMFILE=test/frameworks/Gemfile bundle install`.

```
ruby test/stdlib/run.rb <name> [<name>...]
ruby test/frameworks/run.rb <framework> [<framework>...]
```

### Tests in `test/stdlib`

A test consists of the following files. Adding `<name>` to `NAMES` in `test/stdlib/run.rb` makes `rake test:stdlib` run it.

| File | Contents |
| --- | --- |
| `<name>_test.rb` | After `require_relative "check"`, a series of `check(label, expected) { ... }` and `check_raises(label, klass, message)`, ending with `check_finish`. Prints `ok <label>` on a match and `NG <label>: ...` otherwise |
| `<name>_methods.txt` | The names of the methods and classes checked, one per line. CRuby's output needs an `ok` line whose label starts with that name as its first word |
| `<name>_unsupported.txt` | Names from `<name>_methods.txt` that PicoRuby cannot match, as `<name>: <reason>`. These names need no `ok` line |

Values that vary by OS or machine are printed rather than written as expected values. `run.rb` compares CRuby's and PicoRuby's output line by line.

`run.rb` writes the `setup.rb` that PicoRuby loads from `bundler_require_fixtures/Gemfile`, as `bundle install` does for an app. The `bundler_require` test runs `Bundler.require` over the gems of that `Gemfile`: CRuby's Bundler on CRuby, and `picoruby/lib/bundler/setup.rb` on PicoRuby.

### Samples in `test/frameworks`

`FRAMEWORKS` in `test/frameworks/run.rb` holds, for each tool, the command to start (`command`), a lambda that extracts each test's result from the output (`results`), and a regular expression for the summary line (`summary`). The samples `minitest_sample.rb`, `test_unit_sample.rb` and `rspec_sample_spec.rb` each have one passing and one failing test.

A tool listed in `test/frameworks/unsupported.txt` as `<tool>: <reason>` is skipped with its reason printed.

### Sinatra

`test/sinatra` is an app for starting the same Sinatra app on CRuby and on PicoRuby with the same Rack handler (`picoruby/lib/rackup/handler/picoruby.rb`) and comparing the responses by hand. It is not part of `rake test`. Run the following in order from the repository root, starting the two servers in separate terminals.

```
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle install
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle picoruby exec rackup -o 127.0.0.1 -p 9393 test/sinatra/config.ru
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle exec rackup -r ./picoruby/lib/rackup/handler/picoruby.rb -s picoruby -o 127.0.0.1 -p 9394 test/sinatra/config.ru
ruby test/sinatra/sinatra_probe.rb 9393
ruby test/sinatra/sinatra_probe.rb 9394
```

`sinatra_probe.rb` sends a request to each route in `config.ru` and prints the responses. The two outputs differ only in the Ruby name and version in the `/` and `/json` responses and in the port in the `Location` of `/redirect`.

## Tools

| Script | What it does |
| --- | --- |
| `tools/check_no_comments.rb <file>...` | Prints the comment lines in the given Ruby files and exits 1 if there are any |
| `tools/gen_sha512_constants.rb` | Generates `picoruby/lib/digest/sha512_constants.rb` |
