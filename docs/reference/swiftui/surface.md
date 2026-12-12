# surftool

The public surface of an SDK's `.swiftinterface` is read with **swift-syntax's `SwiftParser`** and printed as

    owner <TAB> member <TAB> argument labels <TAB> kind

The walker follows each interface's `@_exported import` lines and walks the modules they name, so the oracle is the closure
SwiftUI reaches, not a list of modules written down in the tool. Four CoreGraphics typealiases that no `.swiftinterface`
declares are on the allow-list with that reason.

The walker is a host project of its own, `frameworks/SwiftUI/tests/surface/xmake.lua`, so that the gate stays Lua-only and
fast. `./xmakew l -P . frameworks/SwiftUI/tools/api_surface.lua apple` builds it and writes the surface file,
`apple-26-surface.tsv` in the run folder (`.cache/scratch/<task>/swiftui/api/`), which `api_invented.lua` reads.

* `swift-syntax` is the toolchain's package `revenant@swift-syntax` (604.0.0, the tag that matches the 6.4 toolchain),
  Apache-2.0. Nothing from it is vendored: it is a build dependency of this one tool, and it is not linked into SwiftUI.

## Artifacts

Both lists are run output and are kept in the run folder, not in the tree.

Four shapes are written by three tools. Pairing the wrong two prints a green partition of nothing, so the tools refuse the
wrong shape.

| artifact | columns | what it is | read by |
| --- | --- | --- | --- |
| `apple-26-surface.tsv` | 4 — owner, member, argument labels, kind | `api_surface.lua apple`'s output, the surftool's rows of Apple's 26.2 surface | `api_invented.lua` |
| `surface-26.2*.tsv` | 3 — owner, kind, name | `surface_rows.lua sdk`'s output: the surface of the SDK's interfaces | `surface_diff.lua diff` |
| `gaps*.tsv` | 1 — `Owner#name` | gap rows: what this tree declares no name for | `surface_diff.lua gaps` writes them |
| `ours*.tsv` | 4 — owner, kind, name, path | `surface_rows.lua tree`'s output: this tree's own declarations | `surface_diff.lua gaps` |

`surface_rows.lua tree` writes four columns and `surface_diff.lua diff` reads three. The three-column *ours* file is made
by `surface_rows.lua collapse`, which drops the path and collapses a row whose owner, kind and name repeat:

    ./xmakew l -P . frameworks/SwiftUI/tools/surface_rows.lua collapse ours13.tsv > ours13-3col.tsv

`surface_diff.lua diff` reads exactly three tab-separated columns, `owner` / `kind` / `name`, and nothing else. A file of any
other shape is a hard error naming the file, the expected three and the count found, and an empty *new* side is refused too,
unless `--allow-empty-new` is given. Otherwise the partition would hold vacuously at `0 == 0`:

    $ ./xmakew l -P . frameworks/SwiftUI/tools/surface_diff.lua diff old.tsv new.tsv      # new.tsv has two columns
    …/new.tsv: line 1 has 2 tab-separated column(s), the 3 this diff reads are owner/kind/name; 1 line(s)
    in all (first at line 1). Refusing to read the file as the empty set: the partition below would hold
    vacuously. Use the artifact that has three columns (docs/reference/swiftui/surface.md says …).
    $ echo $?
    1

`surface_diff.lua diff` compares two extractions of the same interfaces. Run against Apple's surface and this tree's
declarations, the sets partition as the tool promises, but the classes then describe two different corpora, not a lost
extraction. Read `moved` as "this leaf name is declared at another owner", not as "the rewrite moved it".

`gaps*.tsv` (gap rows) and the `|O\N|` rows of `diff` are different sets. Every report line the tool prints names the set
it counts.

## The SDK root

The copy of Apple's framework is generated run output, and the authority is the SDK that `surface_rows.lua sdk` reads.
`tools/api_surface.lua prepare` copies the 16.4 SDK's `SwiftUI.framework` into the run folder
(`.cache/scratch/<task>/swiftui/fw/`), outside the tree. `surface_rows.lua sdk` and `surface_diff.lua` read the iOS 26.2
SDK that `toolchain/modules/workspace.lua` names (`sdk()`: revenant's `iphoneos-sdk 26.2` package, or the folder
`REVENANT_GEN_SDK` names). `surface_diff.lua` reads its `arm64e-apple-ios.swiftinterface` index.

A surface number is only comparable with another taken from the same SDK root, so set `REVENANT_GEN_SDK` rather than
editing a path. Where the 16.4 copy and the 26.2 interfaces disagree, the 26.2 interfaces are right.
