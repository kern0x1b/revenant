#!/bin/sh
# Tells whether a configure must be clean because a recipe's digest changed.
#
# xmake keeps a package's install under the hash of its configs. A readonly digest
# config is a default that comes from a recipe's port/digest.lua, and a configure
# without -c does not reinstall the package when that default changes (the project's
# package cache keeps the old install). So xmakew runs `f -c` whenever the digests
# of the recipes differ from the ones the last successful configure recorded.
#
#   recipe_stamp.sh check  <root> <stamp>   exit 0: digests unchanged, exit 1: clean configure needed
#   recipe_stamp.sh record <root> <stamp>   record the current digests after a successful configure
#
# The digests are the port/digest.lua files of every recipe, read in a fixed order.
set -eu

digests() {
    find "$1/packages" -mindepth 4 -maxdepth 4 -path '*/port/digest.lua' 2>/dev/null | LC_ALL=C sort |
        while IFS= read -r file; do
            printf '%s\n' "${file#"$1"/}"
            cat "$file"
        done | shasum -a 256 | cut -d' ' -f1
}

case "$1" in
    check)
        [ -f "$3" ] && [ "$(cat "$3")" = "$(digests "$2")" ] && exit 0
        exit 1
        ;;
    record)
        mkdir -p "$(dirname "$3")"
        digests "$2" > "$3"
        ;;
    *)
        echo "usage: recipe_stamp.sh check|record <root> <stamp>" >&2
        exit 2
        ;;
esac
