# The package store

What the store keeps, for how long, and how an install says who uses it. The decision is
[ADR 0026](../../explanation/decisions/0026-the-store-keeps-what-a-project-uses.md); the folders of the store are in
[the machine guide](../../guides/machine.md#what-lives-where). The paths below are relative to
`<store>/xmake-global/.xmake` unless they say otherwise.

## What is kept

| What | Where | How long |
| --- | --- | --- |
| an install | `packages/<letter>/<package>/<version>/<hash>` | while it has a user, then at least seven days |
| the cache folder of a build | `cache/packages/<yymm>/.../<hash>` | removed once the install has passed its test; after a failed install, while a project requires that build, then at least seven days |
| a download with a sha256 | `cache/downloads/<sha256>` | one copy, kept |
| the records of projects | `users/*.txt` | kept |

The cache folder of a build is `<letter>/<package>/<version>/<hash>` below the month; a recipe with `own_cache` has a
hash of its own in the place of the version. A package with the policy `package.keeps_cache` keeps its folder after the
install. A git clone is inside that folder and goes with it.

No limit of size or free space exists, and the sweep removes nothing else: not the downloads, not the lock files, and
not a folder of the cache which is not the folder of one build (what an earlier xmake left there stays).

## Records of projects

`users/<hash of the project folder>.txt` is written by every require, before it fetches or installs, one writer at a time
under `users.write.lock`:

    {
        project = "<the project folder, absolute>",
        sets = {["iphoneos/armv7"] = {["l/llvm/23.1.3/<hash>"] = <time of the require>}}
    }

A set is one platform and architecture. A require of the whole project which succeeds replaces its set; a require of
named packages, or one which fails, only adds to it. System, third-party, local and addon packages are not recorded.

A require holds `users.lock`, shared, from before it selects its installs until they are recorded, and a sweep which
removes takes it exclusively. So an install which a require has just selected is not removed before its record exists:
the sweep waits for the require, and a require waits for a sweep which runs.

## roots

`<store>/roots/<name>.txt` names the installs a tool uses by path, without being an xmake project. The tool writes its
own file. One install is one line, the path under `xmake-global/.xmake/packages`:

    # a comment
    s/swift-runtime/6.4.0/<hash>

`<hash>` which is a link to a folder `<hash>.g<token>` names the folder it links to; `<hash>.g<token>` names that folder.

## What has a user

An install has a user, and is kept, when one of these holds:

- it is in a set of a record whose project folder exists;
- a file of `roots` names it;
- its `references.txt`, the note xmake writes into an install a target links, names a project folder which exists and
  has no set yet for the platform and architecture of the install;
- a process has a file open in it (`lsof`; when `lsof` fails nothing is removed);
- it is a dependency of a kept install, by the `deps` of that install's `manifest.txt`, or a kept install links into it;
- a binary of a kept install loads from it: an `LC_LOAD_DYLIB` (also weak, re-exported, lazy or upward) or an `LC_RPATH`
  of a Mach-O file which is executable or named `*.dylib` or `*.so` points into it, as written or through `@loader_path`
  and `@executable_path`. This holds what a manifest does not name, such as the llvm whose libLLVM `air2es` loads. The
  load commands are read with `otool`; when it fails nothing is removed.

Anything else is unused. The first sweep which removes and finds it so notes the time in `unused.txt`; the install goes
when a sweep seven days later or more still finds it unused. An install which gets a user again loses its mark. An
install whose `<hash>.lock` a process holds stays. A link `<hash>` goes with the folder it links to.

## The sweep

    ./xmakew l -P . tools/clean.lua --dry-run

lists every install and build folder without a live user, why it has none, and its size by `du` (clones share blocks,
so the sum is an upper bound). It reads only.

    ./xmakew l -P . tools/clean.lua

removes what the rules above allow: it notes what is unused for the first time, and removes what has been noted for seven
days and is still unused. The sweep which `./xmakew` runs before a command, `tools/clean.lua --scratch`, does the same at
most once a day for the whole machine, by the time in `swept.txt`, whichever checkout runs it; it prints only what it
removed, or why it could not run. It holds `users.lock` while it examines the store, some seconds on a large one, and a
require of any checkout waits that long. A checkout whose pinned xmake is older than the lock does not take it. The
code is `toolchain/modules/store_retention.lua`.
