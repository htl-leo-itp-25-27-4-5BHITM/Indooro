import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroNavigation

/// Format indooro-recording/3: Provenienz (`origin`, `receiver`, `source`, `environment`, `beacons`),
/// `truth.kind`, Origin-Aufloesung nach `recording/schema/origin-resolution.json`.
final class RecordingProvenanceTests: XCTestCase {
    // MARK: Helpers

    /// Walks up from this file until `recording/schema` exists (same rule as the conformance tests).
    private static var repositoryRoot: URL? {
        var url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<12 {
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("recording/schema/samples").path) { return url }
            url.deleteLastPathComponent()
        }
        return nil
    }

    private func root() throws -> URL {
        try XCTUnwrap(Self.repositoryRoot, "recording/schema/samples not found above \(#filePath)")
    }

    private func firstLineSession(_ name: String) throws -> SessionRecord {
        let url = try root().appendingPathComponent("recording/schema/samples/valid/\(name).jsonl")
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = try NavigationRecordLine.parse(jsonl: text)
        guard case .session(let session)? = lines.first else {
            XCTFail("\(name): first line is not a session")
            throw CocoaError(.fileReadCorruptFile)
        }
        return session
    }

    private func sessionLine(_ json: String) throws -> SessionRecord {
        let lines = try NavigationRecordLine.parse(jsonl: json + "\n")
        guard case .session(let session)? = lines.first else { throw CocoaError(.fileReadCorruptFile) }
        return session
    }

    // MARK: Decode of the valid samples

    func testMeasuredMinimalSessionDecodesAllFields() throws {
        let session = try firstLineSession("v3-measured-minimal")
        XCTAssertEqual(session.schema, "indooro-recording/3")
        XCTAssertEqual(session.origin, .measured)
        XCTAssertNotNil(session.app)
        XCTAssertNotNil(session.deviceModel)
        XCTAssertNotNil(session.os)
        XCTAssertNil(session.source)
    }

    func testSimulatedSessionDecodesSourceEnvironmentAndBeacons() throws {
        let session = try firstLineSession("v3-simulated")
        XCTAssertEqual(session.origin, .simulated)
        XCTAssertEqual(session.receiver, "profile-ios-default")
        XCTAssertNil(session.app)
        XCTAssertNil(session.deviceModel)
        XCTAssertNil(session.os)
        XCTAssertEqual(session.source, .simulator(
            generator: "indooro-sim-lab", version: "0.1.0", seed: 7, scenarioId: "aisle-change",
            parameterHash: "b574c0f8de904c9b8d17488f1d75c43e0f16fa60106587d6ab3d065dcf15b1ef"
        ))
        XCTAssertEqual(session.environment, RecordingEnvironment(layoutId: "conformance-room", beaconCount: 4, ceilingHeightM: 3.0))
        let beacons = try XCTUnwrap(session.beacons)
        XCTAssertEqual(beacons.count, 4)
        XCTAssertEqual(beacons[0], DeclaredBeacon(id: "Indooro1", x: 0.5, y: 0.5, measuredPower: -59, txPower: -4, intervalMs: 100))
    }

    func testExternalSessionDecodesDatasetSource() throws {
        let session = try firstLineSession("v3-external")
        XCTAssertEqual(session.origin, .external)
        XCTAssertEqual(session.scenario, .S1)
        guard case .dataset(let dataset)? = session.source else { return XCTFail("expected dataset source") }
        XCTAssertEqual(dataset.datasetId, "conformance-sample")
        XCTAssertEqual(dataset.licence, "CC-BY-4.0")
        XCTAssertEqual(dataset.converter, "conformance-converter-0.1.0")
        XCTAssertEqual(dataset.doi, "10.5555/conformance-sample")
        XCTAssertEqual(dataset.url, "https://example.org/datasets/conformance-sample")
        XCTAssertEqual(dataset.archiveSha256, "0820b7c9b3d0e865b5f43fd87d7572fe8bac5e61fa2cc6d3a7d41b3df32e596a")
        XCTAssertFalse(dataset.citation.isEmpty)
    }

    func testShadowSessionDecodesExplorationRoleAndShadowMode() throws {
        let session = try firstLineSession("v3-measured-shadow")
        XCTAssertEqual(session.role, .exploration)
        XCTAssertEqual(session.shadowMode, true)
    }

    func testV2SessionStillDecodesWithoutProvenance() throws {
        let session = try firstLineSession("v2-with-session")
        XCTAssertEqual(session.schema, "indooro-recording/2")
        XCTAssertNil(session.origin)
        XCTAssertNil(session.source)
        XCTAssertNil(session.beacons)
        XCTAssertNotNil(session.deviceModel)
    }

    // MARK: Round trip

    func testSessionRoundTripWithStableKeyOrder() throws {
        let session = SessionRecord(
            t: 1_795_000_000, schema: "indooro-recording/3", origin: .simulated, receiver: "profile-ios-default",
            scenario: .S2, role: .exploration, shadowMode: true,
            environment: RecordingEnvironment(layoutId: "room", beaconCount: 2, ceilingHeightM: 2.8),
            source: .simulator(generator: "gen", version: "1", seed: 3, scenarioId: "sc", parameterHash: String(repeating: "a", count: 64)),
            beacons: [DeclaredBeacon(id: "B1", x: 1, y: 2, measuredPower: -59, txPower: nil, intervalMs: 100)]
        )
        let line = NavigationRecordLine.session(session)
        let first = try line.jsonLine()
        let second = try line.jsonLine()
        XCTAssertEqual(first, second)
        // sortedKeys: top-level keys in alphabetical order.
        let beaconsIndex = try XCTUnwrap(first.range(of: "\"beacons\"")).lowerBound
        let originIndex = try XCTUnwrap(first.range(of: "\"origin\"")).lowerBound
        let sourceIndex = try XCTUnwrap(first.range(of: "\"source\"")).lowerBound
        XCTAssertLessThan(beaconsIndex, originIndex)
        XCTAssertLessThan(originIndex, sourceIndex)
        XCTAssertTrue(first.contains(#""kind":"simulator""#))
        XCTAssertFalse(first.contains("deviceModel"))
        XCTAssertEqual(try NavigationRecordLine.parse(jsonl: first), [line])
    }

    func testDatasetSourceRoundTrip() throws {
        let session = SessionRecord(
            t: 1, schema: "indooro-recording/3", origin: .external, receiver: "Example Receiver 1",
            source: .dataset(DatasetSource(
                datasetId: "d", licence: "CC-BY-4.0", citation: "c", converter: "conv", doi: nil, url: nil, archiveSha256: nil
            ))
        )
        let line = NavigationRecordLine.session(session)
        XCTAssertEqual(try NavigationRecordLine.parse(jsonl: try line.jsonLine()), [line])
        XCTAssertFalse(try line.jsonLine().contains("\"doi\""))
    }

    func testOriginIsOmittedWhenNilSoV2OutputStaysUnchanged() throws {
        let text = try NavigationRecordLine.session(SessionRecord(
            t: 1, schema: "indooro-recording/2", app: "1.0 (1)", deviceModel: "iPhone15,3", os: "iOS 18.1"
        )).jsonLine()
        for key in ["origin", "receiver", "source", "environment", "beacons", "shadowMode"] {
            XCTAssertFalse(text.contains("\"\(key)\""), key)
        }
    }

    // MARK: Origin values

    func testUnrecognizedOriginRawValueThrows() throws {
        let base = #"{"type":"session","t":1,"schema":"indooro-recording/3","origin":"# 
        for bad in ["\"estimated\"", "\"unknown\"", "\"\"", "\"Measured\""] {
            XCTAssertThrowsError(try NavigationRecordLine.parse(jsonl: base + bad + "}\n"), bad)
        }
        XCTAssertNoThrow(try NavigationRecordLine.parse(jsonl: base + "\"measured\"}\n"))
    }

    func testUnknownSourceKindThrows() {
        let text = #"{"type":"session","t":1,"schema":"indooro-recording/3","origin":"simulated","source":{"kind":"other"}}"# + "\n"
        XCTAssertThrowsError(try NavigationRecordLine.parse(jsonl: text))
    }

    // MARK: truth.kind

    func testTruthKindDecodesAndAbsentKindIsNil() throws {
        let parsed = try NavigationRecordLine.parse(jsonl: """
        {"type":"truth","t":1,"x":2,"y":3,"kind":"continuous"}
        {"type":"truth","t":2,"x":2,"y":3,"marker":"M1","kind":"marker"}
        {"type":"truth","t":3,"x":2,"y":3}

        """)
        XCTAssertEqual(parsed, [
            .truth(TruthRecord(t: 1, x: 2, y: 3, kind: .continuous)),
            .truth(TruthRecord(t: 2, x: 2, y: 3, marker: "M1", kind: .marker)),
            .truth(TruthRecord(t: 3, x: 2, y: 3)),
        ])
        XCTAssertFalse(try NavigationRecordLine.truth(TruthRecord(t: 3, x: 2, y: 3)).jsonLine().contains("kind"))
        XCTAssertThrowsError(try NavigationRecordLine.parse(jsonl: #"{"type":"truth","t":1,"x":2,"y":3,"kind":"other"}"# + "\n"))
    }

    // MARK: Origin resolution (shared table)

    func testSupportedSchemas() {
        XCTAssertEqual(RecordingMetadata.supportedSchemas, ["indooro-recording/2", "indooro-recording/3"])
        XCTAssertEqual(RecordingMetadata.schema, "indooro-recording/2")
    }

    func testOriginResolutionTable() throws {
        let url = try root().appendingPathComponent("recording/schema/origin-resolution.json")
        let table = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let cases = try XCTUnwrap(table["cases"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 20)
        for entry in cases {
            let id = entry["id"] as? String ?? "?"
            let expected = try XCTUnwrap(entry["expected"] as? String, id)
            let fileName = entry["fileName"] as? String
            var session: SessionRecord?
            var decodeFailed = false
            if let schema = entry["schema"] as? String {
                var object: [String: Any] = ["type": "session", "t": 1, "schema": schema]
                if let origin = entry["origin"] as? String { object["origin"] = origin }
                let json = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
                do { session = try sessionLine(json) } catch { decodeFailed = true }
            }
            if expected == "error" {
                XCTAssertTrue(decodeFailed, "\(id): an unrecognized declared origin must throw")
            } else {
                XCTAssertFalse(decodeFailed, id)
                XCTAssertEqual(RecordingOrigin.resolve(session: session, fileName: fileName).rawValue, expected, id)
            }
        }
    }

    // MARK: Replay independence

    func testReplayEqualForV2AndV3SessionVariants() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        var recording = SyntheticRecording(layout: layout, seed: 5)
        recording.event(.startTour, plan: [RecordedStop(id: "A", title: "A", x: 30.5, y: 9.5)])
        recording.walk([SIMD2(5.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        let v2 = NavigationRecordLine.session(SessionRecord(
            t: 0, schema: "indooro-recording/2", app: "1.0 (1)", deviceModel: "iPhone15,3", os: "iOS 18.1"
        ))
        let v3 = NavigationRecordLine.session(SessionRecord(
            t: 0, schema: "indooro-recording/3", origin: .simulated, receiver: "profile-ios-default",
            source: .simulator(generator: "g", version: "1", seed: 5, scenarioId: "s", parameterHash: String(repeating: "0", count: 64))
        ))
        var ticksV2: [ReplayTick] = []
        var ticksV3: [ReplayTick] = []
        let metricsV2 = NavigationReplay.run(recording: [v2] + recording.lines, layout: layout) { ticksV2.append($0) }
        let metricsV3 = NavigationReplay.run(recording: [v3] + recording.lines, layout: layout) { ticksV3.append($0) }
        let metricsNone = NavigationReplay.run(recording: recording.lines, layout: layout)
        XCTAssertFalse(ticksV2.isEmpty)
        XCTAssertEqual(ticksV2, ticksV3)
        XCTAssertEqual(metricsV2, metricsV3)
        XCTAssertEqual(metricsV2, metricsNone)
    }

    private func walkRecording() throws -> (layout: LayoutData, lines: [NavigationRecordLine]) {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        var recording = SyntheticRecording(layout: layout, seed: 5)
        recording.event(.startTour, plan: [RecordedStop(id: "A", title: "A", x: 30.5, y: 9.5)])
        recording.walk([SIMD2(5.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        return (layout, recording.lines)
    }

    /// recording-format spec, scenario "Replay ignores the declaration": `session.beacons` differing from the layout
    /// changes nothing.
    func testReplayIgnoresDeclaredBeaconsThatDifferFromTheLayout() throws {
        let (layout, lines) = try walkRecording()
        let declared = [DeclaredBeacon(id: "Nowhere1", x: 99, y: 99, measuredPower: -40), DeclaredBeacon(id: "Nowhere2", x: -5, y: 3)]
        let withBeacons = NavigationRecordLine.session(SessionRecord(
            t: 0, schema: "indooro-recording/3", origin: .simulated, receiver: "profile-ios-default",
            environment: RecordingEnvironment(layoutId: "other-room", beaconCount: 2, ceilingHeightM: 9),
            source: .simulator(generator: "g", version: "1", seed: 5, scenarioId: "s", parameterHash: String(repeating: "0", count: 64)),
            beacons: declared
        ))
        let withoutBeacons = NavigationRecordLine.session(SessionRecord(
            t: 0, schema: "indooro-recording/3", origin: .simulated, receiver: "profile-ios-default",
            source: .simulator(generator: "g", version: "1", seed: 5, scenarioId: "s", parameterHash: String(repeating: "0", count: 64))
        ))
        var ticksA: [ReplayTick] = []
        var ticksB: [ReplayTick] = []
        let a = NavigationReplay.run(recording: [withBeacons] + lines, layout: layout) { ticksA.append($0) }
        let b = NavigationReplay.run(recording: [withoutBeacons] + lines, layout: layout) { ticksB.append($0) }
        XCTAssertFalse(ticksA.isEmpty)
        XCTAssertEqual(ticksA, ticksB)
        XCTAssertEqual(a, b)
    }

    /// recording-format spec, scenario "Marker count" for the Swift replay: continuous truth is a track, not a marker,
    /// and must not feed the marker-based lag metrics.
    func testContinuousTruthLinesDoNotFeedMarkerBasedMetrics() throws {
        let (layout, lines) = try walkRecording()
        var withTrack = lines
        for line in lines {
            if case .truth(let record) = line {
                withTrack.append(.truth(TruthRecord(t: record.t, x: record.x + 40, y: record.y + 40, kind: .continuous)))
            }
        }
        var ticksA: [ReplayTick] = []
        var ticksB: [ReplayTick] = []
        let base = NavigationReplay.run(recording: lines, layout: layout) { ticksA.append($0) }
        let tracked = NavigationReplay.run(recording: withTrack, layout: layout) { ticksB.append($0) }
        XCTAssertNotNil(base.meanLagMeters, "fixture must contain marker truth")
        XCTAssertEqual(ticksA, ticksB)
        XCTAssertEqual(base, tracked)
    }
}
