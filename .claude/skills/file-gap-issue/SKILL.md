---
name: file-gap-issue
description: picoruby-bundlerで、picoruby-bundlerの中では埋められないPicoRubyとCRubyの差（VMの意味、compiler、mrubyや組み込みgemのC、新しい部品が要るもの）を、issueにするときに使う。「issueにして」「本体待ちとして残す」「skipして記録」などの依頼。本文の形、書く前の確かめ方、unsupported.txtとのつなぎ方。
---

# 埋められない差をissueにする

目標は、あとで拾う人が、このissueだけで再現し、原因の行に辿り着き、直し方を選べること。

## 本文の節

次の4つの節だけで書く。

1. **現象**：CRubyとPicoRubyで結果が違う最小のcodeと、両方の結果の表。どのgemのどこがこの差に当たるか。
2. **原因**：差を決めるsourceのfileと関数（CLAUDE.mdの「差の調べ方」の場所を、checkoutからのpathで書く）。
3. **直し方の案**：案ごとに、どこを変えるか、何が足りないか。PicoRubyやmrubyの変更になるならそう書く。
4. **確かめ方**：上のcodeでPicoRubyが出すべき結果と、SKIPを外して通すtest。

現象の表の例：

| | `rescue Matcher` | `rescue *[Matcher]` |
| --- | --- | --- |
| CRuby | 当たる | 当たる |
| PicoRuby | 当たらず、例外が外へ出る | 当たる |

## 書く前に確かめる

- 現象のcodeは、CRubyとPicoRubyの両方で自分で走らせ、表の結果と同じことを確かめる。
- 原因と案に書く行は、sourceを開いて確かめる。subagentの報告から書く数字は、自分で測り直す。
- 走らせていない環境の値（他のOSの値など）は、sourceから読んだ値と書き、確かめ方の最初に再現の手順を置く。
- 他の穴に当たったあとでしか出ない差は、穴に当たる順番を書く。
- 手元のpathや個人の情報を書かない。

## 立てる

本文を`tmp/issues/<topic>.md`に書く。作業を見ていないsubagentに本文だけを渡し、読み手が使わない文、誤読しうる文、食い違いを挙げさせる。採った指摘を入れて頭から書き直し、立てる。

```
gh issue create --repo bash0C7/picoruby-bundler --title "<差を一文で>" --body-file tmp/issues/<topic>.md
```

## testとつなぐ

その差で通らないtestは、`test/frameworks/unsupported.txt`か`test/stdlib/<name>_unsupported.txt`に、原因の一文とissue番号を書いて飛ばす。

```
<道具か名前>: <原因の一文> (#<issue番号>)
```
