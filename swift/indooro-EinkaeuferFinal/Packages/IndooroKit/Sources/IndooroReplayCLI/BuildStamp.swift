// Build provenance of indooro-replay (openspec change record-replay-binary-provenance, D2/D3).
// The committed values mean "not stamped". `scripts/ci/stamp-replay-build.sh` overwrites this file before a CI build;
// reset it afterwards with `git checkout -- <this file>`. Never edit the values by hand.
enum BuildStamp {
    static let tree = "unstamped"
    static let commit = "unknown"
    static let dirty = "unknown"
    static let swift = "unknown"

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
