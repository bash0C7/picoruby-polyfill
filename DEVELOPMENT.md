# picoruby-bundlerの開発

差の種類ごとの置き場、差の調べ方、commitの前に通す検査は、CLAUDE.mdに書いてあります。

## 構成

このrepoは、Bundler pluginのgem `bundler-picoruby`です。gemに入るのは、`bundler-picoruby.gemspec`の`spec.files`に載る`plugins.rb`、`lib/`、`picoruby/lib/`です。

| 部品 | 動く場所 | gemに入るか | 役割 |
| --- | --- | --- | --- |
| `plugins.rb`、`lib/bundler/picoruby.rb` | CRuby | 入る | `bundle install`のたびに`.bundle/picoruby/setup.rb`と`rbconfig.json`を書き出す。`bundle picoruby`のsubcommandを持つ |
| `picoruby/lib` | PicoRuby | 入る | CRubyの標準libraryとC拡張の代わり（file名はCRubyのfeature名と同じ）、CRubyとの互換のmethod（`picoruby_compat`）、`bundler/setup`、`rackup/handler/picoruby`を置く |
| `picoruby/build_config/host-bundler.rb` | PicoRubyのbuild | 入らない | PicoRubyの`build_config/host-full.rb`を読み、`picoruby-logger`と`picoruby-net-http`を外す |
| `examples` | CRuby | 入らない | appの例 |
| `test` | CRubyとPicoRuby | 入らない | 同じcodeをCRubyとPicoRubyで走らせ、結果を比べる |
| `tools` | CRuby | 入らない | 開発用のscript |

`setup.rb`は、pluginが入ったdirの`picoruby/lib`とgemのdirを`$LOAD_PATH`に積み、`picoruby_compat`などを`require`します。PicoRubyは、`picoruby -r .bundle/picoruby/setup.rb <script>`でこれを読みます。

`examples/rails/template.rb`は、Railsのapp templateです。生成するappの次の3か所を書きます。

- `Gemfile`: pluginの行
- `config/application.rb`: `config.action_view.erb_implementation = :erubi`
- `bin/rails`: CRubyで最初の引数が`server`か`s`のとき、`setup.rb`を`-r`で渡して、PicoRubyで`bin/rails`を同じ引数のまま`exec`し直す行

`bundle picoruby shims`は、`picoruby/lib`のfileごとに、そのfileが`$LOAD_PATH`で隠すgemか標準libraryのfileを並べます。

## test

```
PICORUBY=<binary> rake test
```

| task | すること |
| --- | --- |
| `rake test:stdlib` | `test/stdlib`の各testをCRubyとPicoRubyで走らせ、両方がexit 0で終わり、`NG`の行が無く、標準出力が同じで、`<name>_methods.txt`の名前が全部確かめられていることを見る |
| `rake test:frameworks` | `test/frameworks`のminitest、test-unit、rspecのsampleをCRubyとPicoRubyで走らせ、test1件ずつの結果、集計の行、exit statusが同じことを見る |

`test/stdlib`の各testは、環境変数`RUN_TIMEOUT`の秒数（無ければ120）で打ち切ります。一部だけ走らせるときは、名前を並べます。`test/frameworks/run.rb`を直接走らせる前に、`BUNDLE_GEMFILE=test/frameworks/Gemfile bundle install`が要ります。

```
ruby test/stdlib/run.rb <name> [<name>...]
ruby test/frameworks/run.rb <framework> [<framework>...]
```

### `test/stdlib`のtest

1つのtestは、次のfileでできています。`<name>`を`test/stdlib/run.rb`の`NAMES`に足すと、`rake test:stdlib`が走らせます。

| file | 中身 |
| --- | --- |
| `<name>_test.rb` | `require_relative "check"`のあと、`check(label, expected) { ... }`と`check_raises(label, klass, message)`を並べ、`check_finish`で終える。合えば`ok <label>`、違えば`NG <label>: ...`を出す |
| `<name>_methods.txt` | 確かめるmethodやclassの名前を1行に1つ。CRubyの出力に、labelの最初の語がその名前と同じ`ok`の行が要る |
| `<name>_unsupported.txt` | `<name>_methods.txt`の名前のうち、PicoRubyで揃えられないものを`<名前>: <理由>`で並べる。ここに載る名前は、`ok`の行が無くてよい |

OSや手元の環境で変わる値は、期待値に書かずに出力します。`run.rb`が、CRubyとPicoRubyの出力を1行ずつ比べます。

### `test/frameworks`のsample

`test/frameworks/run.rb`の`FRAMEWORKS`は、道具ごとに、起動するcommand（`command`）、出力からtest1件ずつの結果を取り出すlambda（`results`）、集計の行の正規表現（`summary`）を持ちます。sampleの`minitest_sample.rb`、`test_unit_sample.rb`、`rspec_sample_spec.rb`は、通るtestと落ちるtestを1つずつ持ちます。

`test/frameworks/unsupported.txt`に`<道具>: <理由>`で載る道具は、理由を出して飛ばします。

### Sinatra

`test/sinatra`は、同じSinatraのappを、CRubyとPicoRubyで同じrack handler（`picoruby/lib/rackup/handler/picoruby.rb`）を使って起動し、応答を手で比べるためのappです。`rake test`には入っていません。repoのrootで、次を順に走らせます。2つのserverは別のterminalで起動します。

```
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle install
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle picoruby exec rackup -o 127.0.0.1 -p 9393 test/sinatra/config.ru
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle exec rackup -r ./picoruby/lib/rackup/handler/picoruby.rb -s picoruby -o 127.0.0.1 -p 9394 test/sinatra/config.ru
ruby test/sinatra/sinatra_probe.rb 9393
ruby test/sinatra/sinatra_probe.rb 9394
```

`sinatra_probe.rb`は、`config.ru`の各routeへrequestを送り、応答を出します。2つの出力は、`/`と`/json`の応答にあるRubyの名前と版、`/redirect`の`Location`にあるportだけが違います。

## tools

| script | すること |
| --- | --- |
| `tools/check_no_comments.rb <file>...` | 渡したRubyのfileにcommentがあれば、その行を出してexit 1で終わる |
| `tools/gen_sha512_constants.rb` | `picoruby/lib/digest/sha512_constants.rb`を生成する |
