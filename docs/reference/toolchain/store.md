# The package store

The store holds the pinned xmake and the installed packages, and the records of which project uses which install. This
page is the mechanism: where the store is, what it keeps, how an install says who uses it, and what the sweep removes.
The folders of the store are listed in [the machine guide](../../guides/machine.md#what-lives-where), and the steps to free
disk are in [How to free disk](../../guides/machine.md#how-to-free-disk). The paths below are relative to
`<store>/xmake-global/.xmake` unless they say otherwise.

## One store per machine

- `REVENANT_STORE` names the store, as an absolute path; the default is `~/.revenant/store`. `xmake` refuses a relative
  path.
- `<store>/xmake/<key>` is the pinned xmake of a key. It is built once per machine, under the lock `<store>/xmake/<key>.lock`
  (`lockf`, or `flock` where `lockf` is missing). A launcher that finds the lock held waits for the build, then uses it. The
  build log is `<store>/xmake/<key>.log`.
- `XMAKE_GLOBALDIR` is `<store>/xmake-global`, so the packages are in one place for every checkout.
- `xmake` links `xmake` and `xmake-global` of each checkout's cache to the store's folders. A cache that holds a real
  `xmake` or `xmake-global` folder of its own is refused until those folders are removed.
- The cache and the store are two folders. `REVENANT_CACHE` may not be the store, a folder inside it, or a link into it;
  `xmake` refuses such a value before it starts anything. `tools/clean.lua --all` checks the same before it removes
  anything.
- A store never moves, so the absolute paths an install records (a CMake cache, a manifest, a `.pc` file) stay valid for
  every checkout.
- A task that must not share packages sets `REVENANT_STORE` and `REVENANT_CACHE` to empty folders. It then builds its own
  xmake and its own packages.
- The lowered SDK overlay is not in the store. It is built in the project's `build/generated/backports/overlay-<triple>`,
  and rebuilt there in place when its inputs change. `input.digest` in that folder holds the key of the inputs it was made
  from. The key takes the content of the SDK files that the lowering reads, not the SDK's path; the stamp also records the
  path, because the overlay's `vfs.yaml` names it. `sdk.fingerprint` beside the stamp keeps the content hash with the state
  of the SDK's files it was read in (inode, size, mtime and ctime from `stat`), so the content is read again only when that
  state changes.

## How a package gets into the store

A package whose key is missing from `xmake-global` is built on the machine. No command fetches a package from a release. The
key of a package is its xmake build hash, described in [Packages](packages.md#the-build-hash).

- An install folder is `packages/<letter>/<package>/<version>/<hash>`. Installs of one key are never built at once: xmake
  holds `<installdir>.lock` from the download through the install.
- An archive with a sha256 is downloaded once into `cache/downloads/<sha256>` and checked against that sha256 before each
  reuse. A download is not fetched again while that file holds the right content.
- The source is unpacked into the build's cache folder, which is removed when the install has passed its test. A failed
  install keeps the folder, and the next install of that build unpacks it anew. Recipes shape these folders as described in
  [Packages](packages.md#sources-and-build-folders).

## What is kept

| What | Where | How long |
| --- | --- | --- |
| an install | `packages/<letter>/<package>/<version>/<hash>` | while it has a user, then at least seven days after it has none |
| the cache folder of a build | `cache/packages/<yymm>/<letter>/<package>/<version>/<hash>` | removed by xmake once the install has passed its test; after a failed install, while a project's record names that build, then at least seven days after it has no user |
| a download with a sha256 | `cache/downloads/<sha256>` | one copy, kept |
| the records of projects | `users/<hash of the project folder>.txt` | kept |
| the tools' lists | `<store>/roots/<name>.txt` | kept; read by the sweep |

A recipe with `own_cache` has a hash of its own in the place of the version (see [Packages](packages.md#sources-and-build-folders)).
A recipe with the policy `package.keeps_cache` keeps its folder after the install; no recipe sets it. A git clone is inside
the folder of its build and goes with it.

No size or free-space limit exists. The sweep removes nothing outside the table above: not the downloads, not the lock files,
and not a folder of the cache that is not the folder of one build.

## Records of projects

Every `require` writes `users/<hash of the project folder>.txt` before it fetches or installs anything. A writer holds
`users.write.lock`, so one record is written at a time:

    {
        project = "<the project folder, absolute>",
        sets = {["iphoneos/armv7"] = {["l/llvm/23.1.3/<hash>"] = <time of the require>}}
    }

A set is one platform and architecture. A `require` of the whole project replaces its set once it succeeds. A `require` of
named packages, or one that fails, only adds to the set. System, third-party, local and addon packages are not recorded.

A `require` holds `users.lock` shared, from the selection of its installs until they are recorded. The sweep that removes
takes `users.lock` exclusively. An install which a `require` has just selected is therefore not removed before its record
exists: the sweep waits for the `require`, and the `require` waits for a sweep that is running.

## roots

`<store>/roots/<name>.txt` names installs that a tool uses by path, without being an xmake project. The tool writes its own
file. Each line is one install, given by its path under `xmake-global/.xmake/packages`; `#` starts a comment:

    # a comment
    s/swift-runtime/6.4.0/<hash>

A `<hash>` that is a link is resolved to the folder it points to. Nothing in this repository writes a file of `roots/`; the
rule is for a tool outside the xmake projects.

## What has a user

An install has a user, and is kept, when one of these holds:

- it is in a set of a record whose project folder exists;
- a line of a file of `roots/` names it;
- its `references.txt`, the note xmake writes into an install that a target links, names a project folder which exists and
  has no set yet for the platform and architecture of the install;
- a process has a file open in it (`lsof`; when `lsof` fails nothing is removed);
- a kept install lists it as a dependency in its `manifest.txt`, or links to it;
- a binary of a kept install loads from it. The binaries are the executable files and the files named `*.dylib` or `*.so`.
  An `LC_LOAD_DYLIB` (also weak, re-exported, lazy or upward) or an `LC_RPATH` of such a file that points into the install
  keeps it, as written or through `@loader_path` and `@executable_path`. This covers installs that a manifest does not
  name. The load commands are read with `otool`; when `otool` fails nothing is removed.

A build folder in the cache is kept when a record names its package and build hash, or when a process has a file open in it.

## The sweep

Anything else is unused. The first sweep that finds an unused install or build folder notes the time in `unused.txt`. The
folder is removed by a sweep that finds it still unused seven days after that note. An install that gets a user again loses
its note. An install whose `<hash>.lock` a process holds stays. A link `<hash>` goes with the folder it links to. A record of
a project whose folder no longer exists is kept, and the installs that only it names become unused.

When the sweep runs:

- `xmake` runs `tools/clean.lua --scratch` once a day per checkout, when the stamp `.cache/.scratch-swept` is more than a
  day old. The store part of that run happens at most once a day for the whole machine, by the time in
  `xmake-global/.xmake/swept.txt`.
- `xmake l -P . tools/clean.lua` and `--all` sweep the store at once, without that daily limit.
- `--dry-run` reads only. It lists each unused install and build folder with its reason and its size by `du`, which
  overstates clones.

A sweep that removes takes `users.lock` exclusively while it examines the store; `--dry-run` takes no lock. A sweep whose `lsof` or `otool` call fails removes
nothing and says why. The code is `toolchain/modules/revenant/store_retention.lua`, and the tool is `tools/clean.lua`.

## Limits

- A program that loads an install by a path that no load command names is not seen by the sweep. The tool that uses such
  an install names it in `roots/`.
- xmake's own clean (`require --clean`) is a separate command. In this repository, only `toolchain/modules/revenant/store_retention.lua` reads the records.
