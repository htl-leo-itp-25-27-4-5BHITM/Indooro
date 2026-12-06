import Foundation

/// Byte and line level mutations of valid JSON(L) text for fuzz tests. Every function is deterministic for a given
/// generator state. Truncation and byte flips can cut a UTF-8 sequence; callers decode with
/// `String(decoding: bytes, as: UTF8.self)` (invalid sequences become U+FFFD).
public enum JSONMutator {
    public static func flipByte(_ bytes: [UInt8], _ rng: inout SplitMix64) -> [UInt8] {
        guard !bytes.isEmpty else { return bytes }
        var result = bytes
        let index = rng.nextInt(in: 0...(bytes.count - 1))
        result[index] ^= UInt8(1 << rng.nextInt(in: 0...7))
        return result
    }

    /// Cuts at any byte position `0..<count`.
    public static func truncate(_ bytes: [UInt8], _ rng: inout SplitMix64) -> [UInt8] {
        guard !bytes.isEmpty else { return bytes }
        return Array(bytes.prefix(rng.nextInt(in: 0...(bytes.count - 1))))
    }

    public static func duplicateLine(_ text: String, _ rng: inout SplitMix64) -> String {
        var lines = text.components(separatedBy: "\n")
        guard !lines.isEmpty else { return text }
        let index = rng.nextInt(in: 0...(lines.count - 1))
        lines.insert(lines[index], at: index)
        return lines.joined(separator: "\n")
    }

    public static func swapLines(_ text: String, _ rng: inout SplitMix64) -> String {
        var lines = text.components(separatedBy: "\n")
        guard lines.count >= 2 else { return text }
        let first = rng.nextInt(in: 0...(lines.count - 1))
        let second = rng.nextInt(in: 0...(lines.count - 1))
        lines.swapAt(first, second)
        return lines.joined(separator: "\n")
    }

    /// Replaces the value of one `"type":"<value>"` token with another record type (or an unknown one).
    public static func swapTypeToken(_ text: String, _ rng: inout SplitMix64) -> String {
        let marker = "\"type\":\""
        var ranges: [Range<String.Index>] = []
        var searchStart = text.startIndex
        while let found = text.range(of: marker, range: searchStart..<text.endIndex) {
            ranges.append(found)
            searchStart = found.upperBound
        }
        guard !ranges.isEmpty else { return text }
        let chosen = ranges[rng.nextInt(in: 0...(ranges.count - 1))]
        guard let end = text.range(of: "\"", range: chosen.upperBound..<text.endIndex) else { return text }
        let values = ["measurement", "layout", "event", "truth", "step", "heading", "scan", "session", "sync", "future", ""]
        var result = text
        result.replaceSubrange(chosen.upperBound..<end.lowerBound, with: rng.element(of: values))
        return result
    }

    /// Inserts a control character (including NUL, as the JSON escape `\u0000` or as the raw scalar) at a random place.
    public static func injectControl(_ text: String, _ rng: inout SplitMix64) -> String {
        let payloads = ["\\u0000", "\u{0}", "\u{1}", "\u{8}", "\u{1B}", "\u{7F}", "\\u001f", "\u{2028}", "\u{85}"]
        var characters = Array(text)
        let index = rng.nextInt(in: 0...characters.count)
        characters.insert(contentsOf: Array(rng.element(of: payloads)), at: index)
        return String(characters)
    }

    /// `[[[[...]]]]` with `depth` levels.
    public static func nestingBomb(depth: Int) -> String {
        String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
    }

    /// `unit` repeated until the result has at least `bytes` UTF-8 bytes (one line, no separator added).
    public static func repeatLine(_ unit: String, toBytes bytes: Int) -> String {
        guard !unit.isEmpty else { return "" }
        let times = (bytes + unit.utf8.count - 1) / unit.utf8.count
        return String(repeating: unit, count: times)
    }
}
