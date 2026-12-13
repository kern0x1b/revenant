# The package store

The store holds the pinned xmake and the installed packages, and the records of which project uses which install. This
page is the mechanism: where the store is, what it keeps, how an install says who uses it, and how to remove it by hand.
The folders of the store are listed in [the machine guide](../../guides/machine.md#what-lives-where), and the steps to free
disk are in [How to free disk](../../guides/machine.md#how-to-free-disk). The paths below are relative to
`<store>/xmake-global/.xmake` unless they say otherwise.

## One store per machine

- `REVENANT_STORE` names the store, as an absolute path; the default is `~/.revenant/store`. `./xmakew` refuses a relative
  path.
- `<store>/xmake/<key>` is the pinned xmake of a key. It is built once per machine, under the lock `<store>/xmake/<key>.lock`
  (`lockf`, or `flock` where `lockf` is missing). A launcher that finds the lock held waits for the build, then uses it. The
  build log is `<store>/xmake/<key>.log`.
- `XMAKE_GLOBALDIR` is `<store>/xmake-global`, so the packages are in one place for every checkout.
- `./xmakew` links `xmake` and `xmake-global` of each checkout's cache to the store's folders. A cache that holds a real
  `xmake` or `xmake-global` folder of its own is refused until those folders are removed.
- The cache and the store are two folders. `REVENANT_CACHE` may not be the store, a folder inside it, or a link into it;
  `./xmakew` refuses such a value before it starts anything.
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
| the tools' lists | `<store>/roots/<name>.txt` | kept |

A recipe with `own_cache` has a hash of its own in the place of the version (see [Packages](packages.md#sources-and-build-folders)).
A recipe with the policy `package.keeps_cache` keeps its folder after the install; no recipe sets it. A git clone is inside
the folder of its build and goes with it.

No size or free-space limit exists, and nothing removes these folders by itself: removing them is by hand (see Removing).

## Records of projects

Every `require` writes `users/<hash of the project folder>.txt` before it fetches or installs anything. A writer holds
`users.write.lock`, so one record is written at a time:

    {
        project = "<the project folder, absolute>",
        sets = {["iphoneos/armv7"] = {["l/llvm/23.1.3/<hash>"] = <time of the require>}}
    }

A set is one platform and architecture. A `require` of the whole project replaces its set once it succeeds. A `require` of
named packages, or one that fails, only adds to the set. System, third-party, local and addon packages are not recorded.

## roots

`<store>/roots/<name>.txt` names installs that a tool uses by path, without being an xmake project. The tool writes its own
file. Each line is one install, given by its path under `xmake-global/.xmake/packages`; `#` starts a comment:

    # a comment
    s/swift-runtime/6.4.0/<hash>

A `<hash>` that is a link is resolved to the folder it points to. Nothing in this repository writes a file of `roots/`; the
rule is for a tool outside the xmake projects.

## What has a user

Nothing decides by use whether an install stays: the store keeps what the builds of the checkouts installed, and you
remove a folder by hand when you no longer want it (see [Removing](#removing)). The records a project writes
(`roots/`, the set of a record, a `references.txt` note) say which installs a project names; xmake reads them when it
builds, and nothing reads them to remove.

## Removing

Nothing sweeps the store. A folder of the store goes when you remove it: `rm -rf ~/.revenant/store/<folder>` for one
install, or the whole store. xmake's own installs are locked by xmake while they are written, so remove only when no build
runs. `./xmakew` does not check for running builds and does not read open files. The sweep, its daily run and its
`lsof`-based guard are removed with the store layer (#261).

## Limits

- Removing an install that a project still links breaks that project's next build, which then installs it again.

