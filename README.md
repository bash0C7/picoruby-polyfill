# picoruby-polyfill

CRuby's standard library, C extensions and core class behavior, written in Ruby for PicoRuby, so that pure Ruby gems written for CRuby run on PicoRuby unchanged. It is loaded by the Bundler plugin [picoruby-bundler](https://github.com/bash0C7/picoruby-bundler).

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

lists the files this gem provides on PicoRuby, and for each one the files of your gems and of the standard library it takes the place of.

## License

MIT
