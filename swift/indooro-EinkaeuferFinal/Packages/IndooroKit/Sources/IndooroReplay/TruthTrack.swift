import Foundation
import IndooroNavigation

/// Truth reference of a recording, built from its `truth` markers.
///
/// Same rules as the Positioning Lab (`tools/beacon-lab/src/positioning/reference.ts`, mode `interpolate`):
/// - Two or more consecutive markers with the identical position form a hold: the device stood still in
///   `[t_first, t_last]` and the truth is that position.
/// - Between two consecutive markers the truth is linearly interpolated (ASSUMPTION: constant walking speed on the
///   straight line between them; the real path may differ).
/// - Before the first and after the last marker there is no truth, and such an epoch does not count.
///
/// `truth` lines of kind `continuous` (indooro-recording/3) are a position track, not markers: they never count as
/// markers (`markers` holds none of them). Within the time range of the continuous lines the truth is interpolated
/// linearly between consecutive continuous lines and takes precedence; outside that range the marker rules apply.
struct TruthTrack {
    struct Marker: Equatable {
        var t: Double
        var x: Double
        var y: Double
        var label: String?
    }

    struct Hold: Equatable {
        var start: Double
        var end: Double
        var x: Double
        var y: Double
    }

    /// Positions closer than this (layout units = metres) count as identical, like `HOLD_EPS_UNITS` in the Lab.
    static let holdEpsilon = 1e-6

    let markers: [Marker]
    let holds: [Hold]
    /// Continuous position samples sorted by time (`Marker.label` is always `nil`).
    let continuous: [Marker]

    init(markers unsorted: [Marker], continuous unsortedTrack: [Marker] = []) {
        continuous = Self.sorted(unsortedTrack)
        let sorted = Self.sorted(unsorted)
        markers = sorted
        var found: [Hold] = []
        var i = 0
        while i < sorted.count {
            var j = i
            while j + 1 < sorted.count,
                  abs(sorted[j + 1].x - sorted[i].x) < Self.holdEpsilon,
                  abs(sorted[j + 1].y - sorted[i].y) < Self.holdEpsilon {
                j += 1
            }
            if j > i {
                found.append(Hold(start: sorted[i].t, end: sorted[j].t, x: sorted[i].x, y: sorted[i].y))
            }
            i = j + 1
        }
        holds = found
    }

    private static func sorted(_ unsorted: [Marker]) -> [Marker] {
        unsorted.enumerated()
            .filter { $0.element.t.isFinite && $0.element.x.isFinite && $0.element.y.isFinite }
            .sorted { $0.element.t == $1.element.t ? $0.offset < $1.offset : $0.element.t < $1.element.t }
            .map(\.element)
    }

    /// A `truth` line without `kind` is a marker; `kind: continuous` goes to the position track.
    init(records: [TruthRecord]) {
        func sample(_ record: TruthRecord) -> Marker {
            Marker(t: record.t, x: Double(record.x), y: Double(record.y), label: record.marker)
        }
        self.init(
            markers: records.filter { $0.kind != .continuous }.map(sample),
            continuous: records.filter { $0.kind == .continuous }.map(sample)
        )
    }

    var isEmpty: Bool { markers.isEmpty && continuous.isEmpty }

    /// Truth position at `t`, or `nil` outside the marker range.
    func position(at t: Double) -> SIMD2<Double>? {
        guard t.isFinite else { return nil }
        if let track = Self.interpolate(continuous, at: t) { return track }
        guard !markers.isEmpty else { return nil }
        for hold in holds where t >= hold.start && t <= hold.end {
            return SIMD2(hold.x, hold.y)
        }
        // First marker with marker.t >= t.
        var low = 0
        var high = markers.count
        while low < high {
            let mid = (low + high) / 2
            if markers[mid].t < t { low = mid + 1 } else { high = mid }
        }
        guard low < markers.count else { return nil }
        let next = markers[low]
        if next.t == t { return SIMD2(next.x, next.y) }
        guard low > 0 else { return nil }
        let previous = markers[low - 1]
        let span = next.t - previous.t
        guard span > 0 else { return nil }
        let fraction = (t - previous.t) / span
        return SIMD2(
            previous.x + fraction * (next.x - previous.x),
            previous.y + fraction * (next.y - previous.y)
        )
    }

    /// Linear interpolation between consecutive samples; `nil` outside the sample range.
    private static func interpolate(_ samples: [Marker], at t: Double) -> SIMD2<Double>? {
        guard let first = samples.first, let last = samples.last, t >= first.t, t <= last.t else { return nil }
        var low = 0
        var high = samples.count
        while low < high {
            let mid = (low + high) / 2
            if samples[mid].t < t { low = mid + 1 } else { high = mid }
        }
        let next = samples[low]
        if next.t == t || low == 0 { return SIMD2(next.x, next.y) }
        let previous = samples[low - 1]
        let span = next.t - previous.t
        guard span > 0 else { return SIMD2(next.x, next.y) }
        let fraction = (t - previous.t) / span
        return SIMD2(
            previous.x + fraction * (next.x - previous.x),
            previous.y + fraction * (next.y - previous.y)
        )
    }
}
