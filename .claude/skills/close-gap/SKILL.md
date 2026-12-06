---
name: close-gap
description: picoruby-bundlerで、PicoRubyとCRubyの振る舞いの差を1つ埋めるときに使う。「PicoRubyだとXが動かない」「CRubyと結果が違う」「NoMethodError/NameErrorがPicoRubyだけで出る」「compatに足して」などの依頼。差を出力で示し、原因の行を特定し、同じ種類の差ごとpicoruby/libに直しとtestを足し、全量のtestを通してcommitするまでの手順。
---

# CRubyとの差を1つ埋める

目標は、差を1つ、同じ種類の差ごと、testで守られた形で埋めること。規律はCLAUDE.md、testの形はDEVELOPMENT.mdの「test」に従う。

`<binary>`は、testに使うPicoRubyのbinaryのpath（環境変数`PICORUBY`の値、無ければ`PATH`の`picoruby`）。

## 1. 差を出力で示す

最小のprobeを`tmp/`に書き、CRubyとPicoRubyで走らせる。PicoRubyには、`ruby test/stdlib/run.rb`が書き出すcompatのsetupを積む。

```
ruby tmp/<probe>.rb
<binary> -r tmp/stdlib_test/setup.rb tmp/<probe>.rb
```

gemを読むprobeは、run-gem-on-picorubyのskillの手順で、そのgemの`Gemfile`から`bundle picoruby exec`で走らせる。

## 2. 原因の行を特定する

CLAUDE.mdの「差の調べ方」に挙げたsourceを行単位で辿る。読んで決めた原因は、変数を1つだけ変えた対照実験で確かめる。

## 3. 同じ種類の差を数える

見つけた差を、種類の1例として扱う。CRubyの側を全部列挙するscriptを書き、CRubyとPicoRubyで走らせて差を表にする。

例：`SecurityError`が無かったときは、`Object`から定数を辿ってExceptionの子孫を`名前 < 親`で並べるscriptを両方で走らせ、欠けたclassと親の違うclassを全部出した。

## 4. 直す

CLAUDE.mdの「変える場所」の表で置き場を決める。issueに回す差は、file-gap-issueのskillに渡す。

## 5. testを足す

DEVELOPMENT.mdの「`test/stdlib`のtest」の形で書き、`NAMES`に足して、そのtestだけを走らせる。

```
PICORUBY=<binary> ruby test/stdlib/run.rb <name>
```

Rubyから揃えられない差は、`<name>_unsupported.txt`に理由を書く。

## 6. commitする

CLAUDE.mdの「commitの前に」を通してからcommitする。commit messageのbodyに、差、原因の行、揃えた範囲、揃えられずにunsupportedへ載せたものを書く。
