# picoruby-polyfill

Replacements for parts of CRuby's standard library and C extensions, and methods that make PicoRuby's core classes behave as CRuby's, so that pure Ruby gems written for CRuby run on PicoRuby unchanged. It is loaded by the Bundler plugin [picoruby-bundler](https://github.com/bash0C7/picoruby-bundler).

## Installing

Add these lines after the `source` line of your app's `Gemfile`, then run `bundle install` on CRuby.

```ruby
plugin "bundler-picoruby", git: "https://github.com/bash0C7/picoruby-bundler"
gem "picoruby-polyfill", git: "https://github.com/bash0C7/picoruby-polyfill"
```

Building PicoRuby and running your app on it are described in the README of picoruby-bundler. On CRuby, this gem changes nothing.

## Usage

```
bundle picoruby polyfills
```

lists the files that picoruby-bundler and this gem put in front of PicoRuby's `$LOAD_PATH`, and for each one the files of your gems and of the standard library it takes the place of.

## License

MIT
