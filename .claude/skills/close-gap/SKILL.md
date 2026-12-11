---
name: close-gap
description: Use in picoruby-polyfill to close one difference in behavior between PicoRuby and CRuby. Requests such as "X does not work on PicoRuby", "the result differs from CRuby", "a NoMethodError/NameError only on PicoRuby", "add it to the polyfill", or in Japanese 「PicoRubyだとXが動かない」「CRubyと結果が違う」「polyfillに足して」. The steps from showing the difference in output, finding the line that causes it, fixing the whole kind of difference in picoruby/lib with tests, to passing the whole suite and committing.
---

# Close one difference from CRuby

The goal is to close one difference, together with the rest of its kind, in a form guarded by tests. Follow CLAUDE.md for the rules and "Tests" in DEVELOPMENT.md for the shape of tests.

`<binary>` is the path of the PicoRuby binary used for testing: the value of `PICORUBY`, or the binary `rake test` builds at `test/cache/picoruby/<revision>/build/host/bin/picoruby`.

## 1. Show the difference in output

Write a minimal probe in `tmp/` and run it on CRuby and PicoRuby. Load the setup that `ruby test/polyfillability/run.rb` writes into PicoRuby.

```
ruby tmp/<probe>.rb
<binary> -r test/generated/polyfillability/setup.rb tmp/<probe>.rb
```

For a probe that loads gems, put a `Gemfile` in `tmp/<topic>/` with those gems, the plugin line from "Installing" in README, and `gem "picoruby-polyfill", path: "<this repository>"` so that the working tree is loaded. Run `bundle install` there and run the probe with `bundle picoruby exec`.

## 2. Find the line that causes it

Follow the sources listed under "Tracing a difference" in CLAUDE.md line by line. Confirm the cause you read with a control experiment that changes one variable only.

## 3. Enumerate the same kind of difference

Treat the difference as one instance of its kind. Write a script that lists everything on the CRuby side, run it on CRuby and PicoRuby, and tabulate the differences.

Example: when `SecurityError` was missing, a script that walked constants from `Object` and listed the descendants of Exception as `Name < Superclass` ran on both, and showed every missing class and every class with a different superclass.

## 4. Fix

Choose the place from the table under "Where changes go" in CLAUDE.md. Hand differences that go to an issue to the file-gap-issue skill.

## 5. Add tests

Write the test in the shape of "Tests in `test/polyfillability`" in DEVELOPMENT.md, add it to `NAMES`, and run that test alone.

```
PICORUBY=<binary> ruby test/polyfillability/run.rb <name>
```

Write the reason for a difference Ruby cannot close in `<name>_unsupported.txt`.

## 6. Commit

Pass "Before a commit" in CLAUDE.md, then commit. In the commit message body, write the difference, the line that caused it, how far the fix reaches, and what went to unsupported because it could not be closed.
