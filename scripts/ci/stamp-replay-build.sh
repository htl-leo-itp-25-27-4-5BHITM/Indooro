#!/bin/sh
# Writes Sources/IndooroReplayCLI/BuildStamp.swift of IndooroKit with the provenance of the checkout, so that
# `indooro-replay --version` can say which source it was built from (openspec change record-replay-binary-provenance, D2/D3).
# POSIX sh, needs nothing but git (and `swift` for the compiler version). Values it cannot determine stay `unknown`
# (tree: `unstamped`); it always exits 0, so a missing git makes `simlab --replay-provenance require` fail later, loudly.
# Reset after a local build: git checkout -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/BuildStamp.swift
set -u

KIT="swift/indooro-EinkaeuferFinal/Packages/IndooroKit"
STAMP_REL="$KIT/Sources/IndooroReplayCLI/BuildStamp.swift"

script_dir=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$script_dir/../.." && pwd)
stamp="$root/$STAMP_REL"

tree=unstamped
commit=unknown
dirty=unknown
swift_version=unknown

if command -v git >/dev/null 2>&1; then
    # The CI container runs as root on a checkout owned by the runner user: git would refuse with "dubious ownership",
    # so the work tree is trusted for these calls only (no change of the user's git configuration).
    g() { git -c "safe.directory=$root" -C "$root" "$@"; }
    if [ "$(g rev-parse --is-inside-work-tree 2>/dev/null)" = "true" ]; then
        t=$(g rev-parse "HEAD:$KIT" 2>/dev/null) && [ -n "$t" ] && tree=$t
        c=$(g rev-parse HEAD 2>/dev/null) && [ -n "$c" ] && commit=$c
        if [ "$tree" != unstamped ]; then
            # tracked changes and untracked files (not ignored ones) under the package, except the stamp itself
            if changes=$(g status --porcelain -- "$KIT" ":!$STAMP_REL" 2>/dev/null); then
                if [ -n "$changes" ]; then dirty=true; else dirty=false; fi
            fi
        fi
    fi
fi

if command -v swift >/dev/null 2>&1; then
    v=$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9][0-9.]*\).*/\1/p' | head -n 1)
    [ -n "$v" ] && swift_version=$v
fi

mkdir -p "$(dirname "$stamp")"
sed -e "s/@TREE@/$tree/" -e "s/@COMMIT@/$commit/" -e "s/@DIRTY@/$dirty/" -e "s/@SWIFT@/$swift_version/" > "$stamp" <<'STAMP'
// Build provenance of indooro-replay (openspec change record-replay-binary-provenance, D2/D3).
// The committed values mean "not stamped". `scripts/ci/stamp-replay-build.sh` overwrites this file before a CI build;
// reset it afterwards with `git checkout -- <this file>`. Never edit the values by hand.
enum BuildStamp {
    static let tree = "@TREE@"
    static let commit = "@COMMIT@"
    static let dirty = "@DIRTY@"
    static let swift = "@SWIFT@"

    static var platform: String {
        #if os(Linux)
        return "linux"
        #else
        return "macos"
        #endif
    }

    /// One line, stable keys (design D3).
    static var versionLine: String {
        "indooro-replay build tree=\(tree) commit=\(commit) dirty=\(dirty) swift=\(swift) platform=\(platform)"
    }
}
STAMP
