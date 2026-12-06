---
name: file-gap-issue
description: Use in picoruby-bundler to turn a difference between PicoRuby and CRuby that cannot be closed inside picoruby-bundler (VM semantics, the compiler, C code in mruby or a built-in gem, or one that needs a new component) into an issue. Requests such as "make it an issue", "leave it as waiting on upstream", "skip and record it", or in Japanese 「issueにして」「本体待ちとして残す」「skipして記録」. The shape of the issue body, what to verify before writing, and how to link it from unsupported.txt.
---

# Turn a difference that cannot be closed into an issue

The goal is that whoever picks it up later can reproduce it, reach the line that causes it, and choose a fix from this issue alone.

## Sections of the body

Write these four sections only.

1. **Symptom**: the minimal code whose result differs between CRuby and PicoRuby, and a table of both results. Which part of which gem hits this difference.
2. **Cause**: the source file and function that decide the difference (the places in "Tracing a difference" in CLAUDE.md, written as paths from the checkout).
3. **Possible fixes**: for each option, what to change and what is missing. Say so if it means a change to PicoRuby or mruby.
4. **How to verify**: the result PicoRuby should give for the code above, and the test to pass with its SKIP removed.

Example of a symptom table:

| | `rescue Matcher` | `rescue *[Matcher]` |
| --- | --- | --- |
| CRuby | Matches | Matches |
| PicoRuby | Does not match; the exception propagates | Matches |

## Verify before writing

- Run the symptom code yourself on both CRuby and PicoRuby and confirm the results in the table.
- Open the source to confirm every line named in the cause and the fixes. Measure again yourself any number taken from a subagent's report.
- For values from an environment you did not run (such as another OS), say they were read from the source, and put the steps to reproduce first under "How to verify".
- For a difference that appears only after another gap is passed, state the order in which the gaps are hit.
- Write no local paths or personal information.

## File it

Write the body in `tmp/issues/<topic>.md`. Give only the body to a subagent that has not seen the work, and have it list sentences the reader would not use, sentences that could be misread, and inconsistencies. Rewrite the body from the top with the points you accept, then file it.

```
gh issue create --repo bash0C7/picoruby-bundler --title "<the difference in one sentence>" --body-file tmp/issues/<topic>.md
```

## Link it from the tests

Skip the tests that fail because of the difference by writing one sentence on the cause and the issue number in `test/frameworks/unsupported.txt` or `test/stdlib/<name>_unsupported.txt`.

```
<tool or name>: <one sentence on the cause> (#<issue number>)
```
