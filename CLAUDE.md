# picoruby-bundler

使い方はREADME.md、構成とtestの形はDEVELOPMENT.mdに書いてある。作業を始める前に両方を全文読む。

## 目的

PicoRubyをCRubyの代わりに使い、pure Rubyのgemを書き換えずに動かす。合格の基準は、CRubyと同じ振る舞い（戻り値、出力、例外のclassとmessage、exit status）。

特定のgemやframeworkに合わせた直しはしない。あるgemで見つけた差は、同じ種類の差の1つとして扱い、その種類をまとめて揃える。例えば、rspecが`SecurityError`を参照して落ちたときは、`SecurityError`だけを足すのでなく、CRubyのcoreの例外classを全部PicoRubyと比べて、欠けたものを揃える。

## 変える場所

変えるのはこのrepoの中だけ。PicoRuby本体、mruby、install済みのgemは変えない。

| 差の種類 | 置き場 |
| --- | --- |
| CRubyの標準libraryやC拡張が無い | `picoruby/lib/<feature>.rb`（CRubyのfeature名と同じ名前） |
| coreのclassやmethodの振る舞いが違う | `picoruby/lib/picoruby_compat/<topic>.rb`。`picoruby/lib/picoruby_compat.rb`から`require`し、`private_initialize`を最後に置く |
| VMの意味、compiler、組み込みgemのCが違う | このrepoのissue。testは`unsupported.txt`に理由とissue番号を書いて飛ばす |

## 差の調べ方

- 同じprobeをCRubyとPicoRubyで走らせ、差を出力で示してから直す。
- 挙動を決めるsourceを行単位で辿り、原因の行を特定する。`<picoruby>`をPicoRubyのcheckoutとして、主な場所は次のとおり。
  - PicoRubyの組み込みgemのRuby部分：`<picoruby>/mrbgems/<gem>/mrblib`
  - mrubyのVM：`<picoruby>/mrbgems/picoruby-mruby/lib/mruby/src/vm.c`
  - PicoRubyのcompiler：`<picoruby>/mrbgems/mruby-compiler/src/codegen.c`
- 対照実験では変数を1つだけ変える。
- その差を調べるためだけのprobeと仮置き（stubや定数の差し替え）は`tmp/`に置き、直しには使わない。他の差を調べるときにも使う道具は`tools/`に置いてcommitする。

## test

- 直しには、DEVELOPMENT.mdの「test」の形のtestを足す。
- 起動時に読むcompatが増えると、heapの余裕が小さいtestが落ちる。compatを足したら全量を回す。

## commitの前に

- `PICORUBY=<binary> rake test`の全量を回す。SKIPは`unsupported.txt`に理由があるものだけ。
- codeにcommentを書かない。理由はcommit messageのbodyに書く。変えたRubyのfileを`ruby tools/check_no_comments.rb <file>...`に渡し、`0 comments`を確かめる。
- 開発の道具はRubyで書く。codeの構造はPrismで読む。
