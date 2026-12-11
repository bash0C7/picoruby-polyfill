# picoruby-polyfill

Replacements for parts of CRuby's standard library and C extensions, and methods that make PicoRuby's core classes behave as CRuby's, so that pure Ruby gems written for CRuby run on PicoRuby unchanged. It is loaded by the Bundler plugin [picoruby-bundler](https://github.com/bash0C7/picoruby-bundler).

## Installing

Add these lines after the `source` line of your app's `Gemfile`, then run `bundle install` on CRuby.

```ruby
plugin "bundler-picoruby", git: "https://github.com/bash0C7/picoruby-bundler"
gem "picoruby-polyfill", git: "https://github.com/bash0C7/picoruby-polyfill"
```

Building PicoRuby and running your app on it are described in the README of picoruby-bundler. On CRuby, this gem changes nothing.

`require "prism"` and `require "ripper"` need a PicoRuby built with picoruby-bundler's `examples/build_config/host-bundler.rb`, and the prism gem pinned to the version of the Prism in that PicoRuby, as the README of picoruby-bundler describes. `Ripper` is the prism gem's `Prism::Translation::Ripper`.

## Usage

```
bundle picoruby polyfills
```

lists the files that picoruby-bundler and this gem put in front of PicoRuby's `$LOAD_PATH`, and for each one the files of your gems and of the standard library it takes the place of.

## License

MIT (`LICENSE`), except for the following.

Two files under the MIT license of the prism gem (`LICENSE.prism`):

- `picoruby/lib/picoruby_polyfill/prism_ffi.rb`, derived from `lib/prism/ffi.rb` of [prism](https://github.com/ruby/prism) 2.1.0
- `picoruby/lib/picoruby_polyfill/prism_ripper_sexp.rb`, derived from `lib/prism/translation/ripper/sexp.rb` of prism 2.1.0

Two files under the Mozilla Public License 2.0 (`LICENSE.MPL-2.0`):

- `picoruby/lib/liboga.rb`, derived from the lexer of [oga](https://github.com/yorickpeterse/oga) 3.4
- `picoruby/lib/libll.rb`, derived from the driver of [ruby-ll](https://github.com/yorickpeterse/ruby-ll) 2.1.4

This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
