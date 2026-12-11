# picoruby-polyfill

Usage is in README.md; the layout and the shape of tests are in DEVELOPMENT.md. Read both in full before starting work.

## Goal

Make pure Ruby gems written for CRuby run unchanged on PicoRuby through picoruby-bundler. The bar is the same behavior as CRuby: return values, output, exception classes and messages, and exit status.

Do not make fixes tailored to a particular gem or framework. Treat a difference found through one gem as one instance of its kind, and fix the whole kind. For example, when rspec failed by referencing `SecurityError`, do not add `SecurityError` alone; compare every core exception class of CRuby with PicoRuby and add the missing ones.

## Where changes go

Change only this repository. Do not change PicoRuby itself, mruby, or installed gems. How the polyfill is put on `$LOAD_PATH` and required belongs to picoruby-bundler.

| Kind of difference | Place |
| --- | --- |
| A CRuby standard library or C extension is missing | `picoruby/lib/<feature>.rb`, named after CRuby's feature name |
| A core class or method behaves differently | `picoruby/lib/picoruby_polyfill/<topic>.rb`, required from `picoruby/lib/picoruby_polyfill.rb` before `private_initialize` |
| C code that PicoRuby's build leaves out, or C functions no built-in gem exposes to Ruby | An mrbgem in picoruby-bundler, added by its `examples/build_config/host-bundler.rb`, and the Ruby side here. The test names the constant the mrbgem defines in `REQUIRED_CONSTANTS` of `test/polyfillability/run.rb` |
| The VM semantics, the compiler, or a built-in gem's C code differs | An issue in this repository. The test is skipped with the reason and the issue number in `<name>_unsupported.txt` |

## Tracing a difference

- Run the same probe on CRuby and PicoRuby and show the difference in their output before fixing it.
- Follow the source that decides the behavior line by line and find the line that causes it. With `<picoruby>` as a PicoRuby checkout, the main places are:
  - Ruby parts of PicoRuby's built-in gems: `<picoruby>/mrbgems/<gem>/mrblib`
  - mruby's VM: `<picoruby>/mrbgems/picoruby-mruby/lib/mruby/src/vm.c`
  - PicoRuby's compiler: `<picoruby>/mrbgems/mruby-compiler/src/codegen.c`
- In a control experiment, change one variable only.
- Probes and stand-ins (stubs, swapped constants) used only to investigate one difference go in `tmp/` and are never used as the fix. Tools that also serve other investigations go in `tools/` and are committed.

## Tests

- Every fix comes with a test in the shape described under "Tests" in DEVELOPMENT.md.
- As more polyfill code loads at boot, tests with little heap headroom start to fail. Run the whole suite after adding polyfill code.

## Before a commit

- Run the whole suite with `rake test`, which builds PicoRuby at the revision `bundler-picoruby` pins into `test/cache/picoruby/<revision>` once, reuses it, and rebuilds when the build config changes. `rake picoruby:clean` removes other revisions, and `PICORUBY=<binary> rake test` uses that binary instead. The only SKIPs allowed are those with a reason in `<name>_unsupported.txt`, and those of a test in `REQUIRED_CONSTANTS` on a binary that lacks its constant.
- Write no comments in code. Put the reasons in the commit message body. Pass the changed Ruby files to `ruby tools/check_no_comments.rb <file>...` and confirm `0 comments`.
- Write development tools in Ruby. Read code structure with Prism.
