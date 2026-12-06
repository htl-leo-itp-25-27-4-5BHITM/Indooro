import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation
@testable import IndooroReplay

final class ReplayOutputTests: XCTestCase {
    private func lines(of text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map(String.init)
    }

    private let registry = NearestBeaconStrategy.registry()

    private func session(origin: String?, schema: String = "indooro-recording/3", role: String = "evaluation") -> String {
        var fields = [
            #""app":"1.0 (1)""#, #""deviceModel":"iPhone15,2""#, #""os":"iOS 18.5""#, #""role":"\#(role)""#,
            #""scenario":"S2""#, #""schema":"\#(schema)""#, #""t":1792000000.0"#, #""type":"session""#,
        ]
        if let origin { fields.append(#""origin":"\#(origin)""#) }
        return "{" + fields.joined(separator: ",") + "}"
    }

    // MARK: Labels and origin

    func testSimulatedOriginIsLabelledInEveryOutput() throws {
        let recording = session(origin: "simulated") + "\n" + (try ReplayFixtures.recordingText())
        let result = try ReplayFixtures.run(recording: recording)
        XCTAssertEqual(result.origin, .simulated)
        XCTAssertTrue(result.isSynthetic)
        let summary = result.summaryText()
        XCTAssertTrue(summary.hasPrefix("*** SYNTHETIC"), summary)
        XCTAssertTrue(summary.contains("not a measurement"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: result.json()) as? [String: Any])
        XCTAssertEqual(json["origin"] as? String, "simulated")
        XCTAssertEqual(json["schema"] as? String, "indooro-position-comparison/2")
        XCTAssertTrue((json["warnings"] as? [String] ?? []).contains { $0.hasPrefix("SYNTHETIC") && $0.contains("not a measurement") })
    }

    func testExternalOriginIsSyntheticToo() throws {
        let result = try ReplayFixtures.run(recording: session(origin: "external") + "\n" + (try ReplayFixtures.recordingText()))
        XCTAssertEqual(result.origin, .external)
        XCTAssertTrue(result.summaryText().hasPrefix("*** SYNTHETIC"))
    }

    func testExplicitMeasuredOriginIsNotLabelledSynthetic() throws {
        let result = try ReplayFixtures.run(recording: session(origin: "measured") + "\n" + (try ReplayFixtures.recordingText()))
        XCTAssertEqual(result.origin, .measured)
        XCTAssertFalse(result.isSynthetic)
        XCTAssertFalse(result.summaryText().contains("SYNTHETIC"))
        XCTAssertFalse(result.warnings.contains { $0.hasPrefix("SYNTHETIC") })
    }

    func testLegacyAndNamelessRecordingsAreUnknown() throws {
        let text = try ReplayFixtures.recordingText()
        // Format 1 (no session line), /2 session, /3 session without origin: all unknown.
        for recording in [text, session(origin: nil, schema: "indooro-recording/2") + "\n" + text, session(origin: nil) + "\n" + text] {
            let result = try ReplayFixtures.run(recording: recording)
            XCTAssertEqual(result.origin, .unknown)
            XCTAssertFalse(result.isSynthetic)
            XCTAssertTrue(result.summaryText().contains("Herkunft: UNBEKANNT (kein Messnachweis)"), "same wording as LABELS in scripts/field/recording_origin.py")
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: result.json()) as? [String: Any])
            XCTAssertEqual(json["origin"] as? String, "unknown")
        }
    }

    func testSchema2WithOriginFieldStillResolvesToUnknown() throws {
        let recording = session(origin: "measured", schema: "indooro-recording/2") + "\n" + (try ReplayFixtures.recordingText())
        XCTAssertEqual(try ReplayFixtures.run(recording: recording).origin, .unknown)
    }

    /// EP-03 rule (shared table `recording/schema/origin-resolution.json`, expected `error`): a /3 session that declares an
    /// unrecognised origin is not guessed at; the reader rejects the recording.
    func testUnrecognizedOriginValueIsRejectedLikeTheSharedTable() throws {
        for value in ["field", "estimated", "unknown", ""] {
            let recording = session(origin: value) + "\n" + (try ReplayFixtures.recordingText())
            XCTAssertThrowsError(try ReplayFixtures.run(recording: recording), "origin '\(value)'") {
                guard case ReplayComparisonError.recordingUnreadable = $0 else { return XCTFail("\($0)") }
            }
        }
    }

    func testOriginLabelsUseTheWordingOfTheFieldTools() {
        XCTAssertEqual(RecordingOrigin.measured.label, "gemessen (origin measured)")
        XCTAssertEqual(RecordingOrigin.simulated.label, "SIMULIERT (keine Messung)")
        XCTAssertEqual(RecordingOrigin.external.label, "EXTERN (Fremddaten, keine eigene Messung)")
        XCTAssertEqual(RecordingOrigin.unknown.label, "UNBEKANNT (kein Messnachweis)")
    }

    /// recording-format spec "Marker count": continuous truth lines are not markers; outside their time range they change nothing.
    func testContinuousTruthLinesAreNoMarkers() throws {
        let text = try ReplayFixtures.recordingText()
        let base = try ReplayFixtures.run(recording: text)
        var extra = ""
        // 60 lines inside the warm-up (no epoch there), so the marker-based figures must stay as they are.
        for index in 0..<60 {
            extra += #"{"kind":"continuous","t":\#(1792000000.0 + Double(index) * 0.01),"type":"truth","x":99.0,"y":99.0}"# + "\n"
        }
        let withTrack = try ReplayFixtures.run(recording: extra + text)
        XCTAssertEqual(withTrack.truth.markers, base.truth.markers)
        XCTAssertEqual(withTrack.truth.continuous.count, 60)
        XCTAssertEqual(withTrack.metrics(.trilateration).epochsWithTruth, base.metrics(.trilateration).epochsWithTruth)
        XCTAssertEqual(withTrack.metrics(.trilateration).median, base.metrics(.trilateration).median)
    }

    /// positioning-strategy spec "Truth reference": continuous lines are used by position inside their range.
    func testContinuousTruthLinesAreUsedByPosition() throws {
        let text = try ReplayFixtures.recordingText()
        let base = try ReplayFixtures.run(recording: text)
        let first = try XCTUnwrap(base.epochs.first?.t)
        let last = try XCTUnwrap(base.epochs.last?.t)
        let lines = [first, last].map { #"{"kind":"continuous","t":\#($0),"type":"truth","x":99.0,"y":99.0}"# }
        let result = try ReplayFixtures.run(recording: text + "\n" + lines.joined(separator: "\n"))
        XCTAssertEqual(result.metrics(.trilateration).epochsWithTruth, base.epochCount)
        XCTAssertGreaterThan(try XCTUnwrap(result.metrics(.trilateration).median), 50)
    }

    func testIdenticalBytesUnderTwoNamesResolveTheSame() throws {
        let text = try ReplayFixtures.recordingText()
        let rehearsal = try ReplayFixtures.run(recording: text, name: "synthetic-testraum-2026-10-19-1.jsonl")
        let fieldStyle = try ReplayFixtures.run(recording: text, name: "testraum-2026-11-20-1.jsonl")
        XCTAssertEqual(rehearsal.origin, .unknown)
        XCTAssertEqual(fieldStyle.origin, .unknown)
        XCTAssertFalse(fieldStyle.summaryText().contains("SYNTHETIC"))
        let a = try XCTUnwrap(JSONSerialization.jsonObject(with: rehearsal.json()) as? [String: Any])
        let b = try XCTUnwrap(JSONSerialization.jsonObject(with: fieldStyle.json()) as? [String: Any])
        XCTAssertEqual(a["origin"] as? String, b["origin"] as? String)
        XCTAssertEqual((a["recording"] as? [String: Any])?["sha256"] as? String, (b["recording"] as? [String: Any])?["sha256"] as? String)
        // Same for an explicit measured declaration: the name changes nothing.
        let measured = session(origin: "measured") + "\n" + text
        XCTAssertEqual(try ReplayFixtures.run(recording: measured, name: "synthetic-x.jsonl").origin, .measured)
    }

    // MARK: Content

    func testSummaryListsAllFiguresOfEveryStrategy() throws {
        let text = try ReplayFixtures.run(strategies: [.trilateration, NearestBeaconStrategy.strategyID], registry: registry).summaryText()
        for label in ["Median (m)", "P90 (m)", "P95 (m)", "Anteil <= 2 m", "Anteil <= 3 m", "Anteil <= 5 m", "Ausfallrate", "Sprungrate"] {
            XCTAssertTrue(text.contains(label), label)
        }
        XCTAssertTrue(text.contains("trilateration"))
        XCTAssertTrue(text.contains("nearest-beacon minus trilateration"))
    }

    func testSummaryStatesRoleAndScenario() throws {
        let result = try ReplayFixtures.run(recording: session(origin: "measured") + "\n" + (try ReplayFixtures.recordingText()))
        XCTAssertTrue(result.summaryText().contains("Rolle evaluation, Szenario S2"))
        let calibration = try ReplayFixtures.run(recording: session(origin: "measured", role: "calibration") + "\n" + (try ReplayFixtures.recordingText()))
        XCTAssertTrue(calibration.warnings.contains { $0.contains("zaehlt nicht zur Bewertung") })
        let none = try ReplayFixtures.run()
        XCTAssertTrue(none.summaryText().contains("keine session-Zeile"))
    }

    func testCSVHasOneRowPerEpochAndSevenColumnsPerStrategy() throws {
        let result = try ReplayFixtures.run(strategies: [.trilateration, NearestBeaconStrategy.strategyID], registry: registry)
        let rows = lines(of: result.csv())
        XCTAssertEqual(rows.count, result.epochCount + 1)
        XCTAssertEqual(rows[0], result.csvHeader)
        XCTAssertTrue(rows[0].hasPrefix("t,truth_x,truth_y,trilateration_x,trilateration_y,trilateration_raw_x"))
        let columns = rows[0].split(separator: ",", omittingEmptySubsequences: false).count
        XCTAssertEqual(columns, 3 + 2 * 7)
        for row in rows.dropFirst() {
            XCTAssertEqual(row.split(separator: ",", omittingEmptySubsequences: false).count, columns)
        }
    }

    func testTickCSVsUseTheReplayFormatForFieldStats() throws {
        let result = try ReplayFixtures.run(strategies: [.trilateration, NearestBeaconStrategy.strategyID], registry: registry)
        for info in result.strategies {
            let rows = lines(of: result.tickCSV(info.id))
            XCTAssertEqual(rows[0], NavigationReplay.csvHeader)
            XCTAssertEqual(rows.count, result.epochCount + 1)
        }
    }

    func testTwoStrategiesGiveTwoEstimatesPerEpoch() throws {
        let result = try ReplayFixtures.run(strategies: [.trilateration, NearestBeaconStrategy.strategyID], registry: registry)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: result.json()) as? [String: Any])
        let strategies = try XCTUnwrap(json["strategies"] as? [[String: Any]])
        XCTAssertEqual(strategies.compactMap { $0["id"] as? String }, ["trilateration", "nearest-beacon"])
        let epochs = try XCTUnwrap(json["epochs"] as? [[String: Any]])
        XCTAssertEqual(epochs.count, result.epochCount)
        for epoch in epochs {
            let estimates = try XCTUnwrap(epoch["estimates"] as? [String: Any])
            XCTAssertEqual(Set(estimates.keys), ["trilateration", "nearest-beacon"])
        }
        let summary = try XCTUnwrap(json["summary"] as? [String: Any])
        XCTAssertEqual(Set(summary.keys), ["trilateration", "nearest-beacon"])
        let tri = try XCTUnwrap(summary["trilateration"] as? [String: Any])
        XCTAssertEqual(try XCTUnwrap(tri["median"] as? Double), try XCTUnwrap(result.metrics(.trilateration).median), accuracy: 1e-6)
    }

    func testEpochShapeOfTheSpecExample() throws {
        let result = try ReplayFixtures.run()
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: result.json()) as? [String: Any])
        let epochs = try XCTUnwrap(json["epochs"] as? [[String: Any]])
        let withBeacons = try XCTUnwrap(epochs.first { (($0["estimates"] as? [String: Any])?["trilateration"] as? [String: Any])?["beacons"] as? Int == 4 })
        let truth = try XCTUnwrap(withBeacons["truth"] as? [String: Any])
        XCTAssertNotNil(truth["x"] as? Double)
        let estimate = try XCTUnwrap((withBeacons["estimates"] as? [String: Any])?["trilateration"] as? [String: Any])
        let position = try XCTUnwrap(estimate["position"] as? [String: Any])
        XCTAssertNotNil(position["x"] as? Double)
        XCTAssertEqual(estimate["beacons"] as? Int, 4)
        XCTAssertTrue(estimate["spreadMeters"] is NSNull)
        XCTAssertTrue(estimate["aisleID"] is NSNull)
        XCTAssertTrue(estimate["aisleProbability"] is NSNull)
        XCTAssertNotNil(estimate["confidence"] as? Double)
        XCTAssertNotNil(estimate["trusted"] as? Bool)
        XCTAssertEqual(Set(json.keys), ["schema", "origin", "unit", "recording", "session", "layout", "config", "strategies", "epochs", "summary", "warnings"])
    }

    func testSessionObjectCarriesTheFieldsOfTheSessionLine() throws {
        let result = try ReplayFixtures.run(recording: session(origin: "measured") + "\n" + (try ReplayFixtures.recordingText()))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: result.json()) as? [String: Any])
        let session = try XCTUnwrap(json["session"] as? [String: Any])
        XCTAssertEqual(session["role"] as? String, "evaluation")
        XCTAssertEqual(session["origin"] as? String, "measured")
        XCTAssertEqual(session["scenario"] as? String, "S2")
    }

    // MARK: Determinism

    func testSameInputGivesByteIdenticalOutput() throws {
        let ids: [PositioningStrategyID] = [.trilateration, NearestBeaconStrategy.strategyID]
        let first = try ReplayFixtures.run(strategies: ids, registry: registry)
        let second = try ReplayFixtures.run(strategies: ids, registry: registry)
        XCTAssertEqual(first.csv(), second.csv())
        XCTAssertEqual(try first.json(), try second.json())
        XCTAssertEqual(first.summaryText(), second.summaryText())
        for info in first.strategies { XCTAssertEqual(first.tickCSV(info.id), second.tickCSV(info.id)) }
    }

    // MARK: Truth and errors

    func testRecordingWithoutTruthHasNoFiguresAndNoEvaluableEpochs() throws {
        let withoutTruth = try ReplayFixtures.recordingText()
            .split(whereSeparator: \.isNewline)
            .filter { !$0.contains("\"type\":\"truth\"") }
            .joined(separator: "\n")
        let result = try ReplayFixtures.run(recording: withoutTruth)
        XCTAssertFalse(result.hasEvaluableEpochs, "the CLI maps this to exit code 3")
        XCTAssertGreaterThan(result.epochCount, 100)
        XCTAssertNil(result.metrics(.trilateration).median)
        XCTAssertTrue(result.summaryText().contains("keine Kennzahlen"))
        XCTAssertFalse(result.summaryText().contains("Median (m)"))
    }

    func testUnknownStrategyErrorListsKnownIDs() throws {
        XCTAssertThrowsError(try ReplayFixtures.run(strategies: [.trilateration, PositioningStrategyID("kalman2")])) { error in
            let text = "\(error)"
            XCTAssertTrue(text.contains("kalman2"))
            XCTAssertTrue(text.contains("trilateration"))
            XCTAssertTrue(text.contains("weightedCentroid"))
        }
        XCTAssertThrowsError(try ReplayFixtures.run(strategies: []))
    }

    func testWeightedCentroidRunsInTheReplay() throws {
        let result = try ReplayFixtures.run(strategies: [.trilateration, .weightedCentroid])
        XCTAssertEqual(result.strategies.map(\.id.rawValue), ["trilateration", "weightedCentroid"])
        XCTAssertGreaterThan(result.metrics(.weightedCentroid).validEstimates, 50)
    }

    func testEmptyRecordingAndBrokenLayoutAreRejected() throws {
        XCTAssertThrowsError(try ReplayFixtures.run(recording: "")) { XCTAssertTrue($0 is ReplayComparisonError) }
        XCTAssertThrowsError(
            try ReplayComparison.run(recordingJSONL: ReplayFixtures.recordingText(), layoutJSON: Data("{}".utf8), recordingName: "x.jsonl")
        ) { XCTAssertTrue($0 is ReplayComparisonError) }
    }

    func testLayoutAnswerWithLayoutKeyIsAccepted() throws {
        let plain = try ReplayFixtures.layoutData()
        let wrapped = Data(#"{"storeCode":"X","layout":"#.utf8) + plain + Data("}".utf8)
        let result = try ReplayComparison.run(recordingJSONL: ReplayFixtures.recordingText(), layoutJSON: wrapped, recordingName: "x.jsonl")
        XCTAssertGreaterThan(result.epochCount, 100)
    }
}

/// `tools/beacon-lab/samples/synthetic-position-comparison-2.json` is the output of `indooro-replay` on the SYNTHETIC
/// fixture. If the writer changes, regenerate it (command in the failure message).
final class ReplaySampleTests: XCTestCase {
    func testCommittedSampleEqualsAFreshRun() throws {
        let sample = ReplayFixtures.repositoryRoot.appendingPathComponent("tools/beacon-lab/samples/synthetic-position-comparison-2.json")
        let hint = """
        Regenerate from the repository root: swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay \
        swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl \
        --layout swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json --out /tmp/replay-sample && \
        cp /tmp/replay-sample/synthetic-testraum-2026-10-19-1-comparison.json tools/beacon-lab/samples/synthetic-position-comparison-2.json
        """
        let committed = try Data(contentsOf: sample)
        let fresh = try ReplayFixtures.run().json()
        if committed != fresh {
            // Positions may differ in the last digits across platforms; compare the structure and figures then.
            let a = try XCTUnwrap(JSONSerialization.jsonObject(with: committed) as? [String: Any], hint)
            let b = try XCTUnwrap(JSONSerialization.jsonObject(with: fresh) as? [String: Any], hint)
            XCTAssertEqual(a["schema"] as? String, b["schema"] as? String, hint)
            XCTAssertEqual((a["epochs"] as? [Any])?.count, (b["epochs"] as? [Any])?.count, hint)
            XCTAssertEqual((a["recording"] as? [String: Any])?["sha256"] as? String, (b["recording"] as? [String: Any])?["sha256"] as? String, hint)
            let sa = try XCTUnwrap((a["summary"] as? [String: [String: Any]])?["trilateration"], hint)
            let sb = try XCTUnwrap((b["summary"] as? [String: [String: Any]])?["trilateration"], hint)
            for key in ["median", "p90", "p95", "within2", "within3", "within5", "outageRate", "jumpRate"] {
                XCTAssertEqual(try XCTUnwrap(sa[key] as? Double), try XCTUnwrap(sb[key] as? Double), accuracy: 1e-3, "\(key). \(hint)")
            }
        }
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: committed) as? [String: Any])
        XCTAssertEqual(object["schema"] as? String, "indooro-position-comparison/2")
    }
}
