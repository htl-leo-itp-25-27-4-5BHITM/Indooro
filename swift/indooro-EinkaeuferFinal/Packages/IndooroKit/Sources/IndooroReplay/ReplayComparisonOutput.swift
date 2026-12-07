import Foundation
import IndooroNavigation
#if canImport(simd)
import simd
#endif

extension ReplayComparisonResult {
    public static let schema = "indooro-position-comparison/2"

    // MARK: - JSON (`indooro-position-comparison/2`)

    /// JSON for the Lab and the field scripts: all strategies on the same epochs. Positions are metres (layout units,
    /// 1 cell = 1 m), rounded to 1e-6. `position: null` means the strategy displayed nothing in that epoch (an outage
    /// when truth exists); `spreadMeters`, `aisleID` and `aisleProbability` are null when the strategy does not
    /// provide them. Keys are sorted, so equal input gives equal bytes.
    public func json() throws -> Data {
        func point(_ x: Double, _ y: Double) -> [String: Any] {
            ["x": Self.round6(x), "y": Self.round6(y)]
        }
        func point(_ p: SIMD2<Float>?) -> Any {
            p.map { point(Double($0.x), Double($0.y)) } ?? NSNull()
        }
        func optional(_ value: Float?) -> Any { value.map { Self.round6(Double($0)) } ?? NSNull() }

        let strategyList: [[String: Any]] = strategies.map { ["id": $0.id.rawValue, "label": $0.label] }

        var rows: [[String: Any]] = []
        rows.reserveCapacity(epochs.count)
        for epoch in epochs {
            var estimates: [String: Any] = [:]
            for info in strategies {
                guard let tick = epoch.estimates[info.id] else { continue }
                let estimate = tick.estimate
                estimates[info.id.rawValue] = [
                    "position": point(estimate.point),
                    "raw": point(estimate.rawPoint),
                    "confidence": Self.round6(Double(estimate.confidence)),
                    "beacons": estimate.beaconsUsed,
                    "trusted": tick.trusted,
                    "spreadMeters": optional(estimate.spreadMeters),
                    "aisleID": estimate.aisleID ?? NSNull(),
                    "aisleProbability": optional(estimate.aisleProbability),
                ] as [String: Any]
            }
            rows.append([
                "t": Self.round6(epoch.t),
                "truth": epoch.truth.map { point($0.x, $0.y) } ?? NSNull(),
                "estimates": estimates,
            ])
        }

        var summary: [String: Any] = [:]
        for info in strategies { summary[info.id.rawValue] = Self.metricsDictionary(metrics(info.id)) }

        var object: [String: Any] = [
            "schema": Self.schema,
            "origin": origin.rawValue,
            "unit": "m",
            "recording": [
                "name": recordingName,
                "lines": recordingLineCount,
                "sha256": recordingSHA256,
            ] as [String: Any],
            "session": session ?? NSNull(),
            "layout": [
                "shopName": layout.shopName,
                "gridWidth": layout.gridSize.width,
                "gridHeight": layout.gridSize.height,
            ] as [String: Any],
            "config": [
                "updateIntervalSeconds": config.beacon.updateIntervalSeconds,
                "warmupSeconds": config.beacon.warmupSeconds,
                "lowConfidenceThreshold": Double(config.confidence.lowThreshold),
                "motionAided": config.motionAided,
            ] as [String: Any],
            "strategies": strategyList,
            "epochs": rows,
            "summary": summary,
            "warnings": warnings,
        ]
        if let deviceOffsets {
            var offsets: [String: Any] = [:]
            for (source, value) in deviceOffsets.offsetDb { offsets[source.rawValue] = value }
            object["deviceOffsets"] = [
                "reference": deviceOffsets.reference,
                "origin": deviceOffsets.tableOrigin.rawValue,
                "receiver": deviceOffsets.receiver ?? NSNull(),
                "applied": deviceOffsets.applied,
                "offsetDb": offsets,
            ] as [String: Any]
        }
        return try JSONSerialization.data(
            withJSONObject: object,
            options: [.sortedKeys, .withoutEscapingSlashes]
        ) + Data("\n".utf8)
    }

    private static func metricsDictionary(_ m: PathMetrics) -> [String: Any] {
        func v(_ value: Double?) -> Any { value.map { round6($0) } ?? NSNull() }
        return [
            "epochs": m.epochs,
            "epochsWithTruth": m.epochsWithTruth,
            "validEstimates": m.validEstimates,
            "failedEstimates": m.failedEstimates,
            "outageRate": v(m.outageRate),
            "mean": v(m.mean),
            "median": v(m.median),
            "rmse": v(m.rmse),
            "p90": v(m.p90),
            "p95": v(m.p95),
            "max": v(m.max),
            "within2": v(m.within2),
            "within3": v(m.within3),
            "within5": v(m.within5),
            "pairs": m.pairs,
            "jumps": m.jumps,
            "jumpRate": v(m.jumpRate),
        ]
    }

    static func round6(_ value: Double) -> Double {
        (value * 1_000_000).rounded() / 1_000_000
    }

    // MARK: - Warnings

    /// Limits of this result that a reader must see next to the numbers.
    var warnings: [String] {
        var list: [String] = []
        if isSynthetic {
            list.append("SYNTHETIC (origin \(origin.rawValue)): generated or public data, not a measurement. The numbers only show that the chain runs.")
        } else if origin == .unknown {
            list.append("Herkunft \(origin.label): keine explizite Herkunftsangabe in der Aufnahme; zaehlt nicht als Messnachweis.")
        }
        if let deviceOffsets, deviceOffsets.applied {
            list.append(
                "Geraeteoffsets angewendet (Tabelle origin \(deviceOffsets.tableOrigin.rawValue), Referenz \(deviceOffsets.reference)): "
                + "die Strategien sahen korrigierte RSSI-Werte."
                + (deviceOffsets.tableOrigin == .measured ? "" : " Die Tabelle ist keine Messung der Geraete.")
            )
        }
        list.append(
            "Alle Strategien sehen dieselben Beobachtungen, denselben Tick-Takt und dieselbe Aufwaermphase. Verglichen werden die "
            + "Schaetzer, nicht die Funkschicht (CoreLocationBeaconRadio gegen BeaconManager)."
        )
        list.append(
            "Referenz: zwischen zwei Wahrheitsmarken linear interpoliert (Annahme: konstante Gehgeschwindigkeit), "
            + "bei gleicher Position in aufeinanderfolgenden Marken Haltepunkt. Die Referenz ist selbst unsicher."
        )
        if session == nil {
            list.append("Keine session-Zeile (Format 1): Rolle und Szenario sind unbekannt.")
        } else if sessionField("role") == "calibration" {
            list.append("Rolle calibration: diese Aufnahme zaehlt nicht zur Bewertung (POSITIONING_DECISION.md).")
        } else if sessionField("role") == nil {
            list.append("Die session-Zeile nennt keine Rolle: unklar, ob Kalibrierung oder Bewertung.")
        }
        if !hasEvaluableEpochs {
            list.append("Keine Epoche mit Referenz: es sind keine Kennzahlen berechenbar.")
        } else {
            let smallest = strategies.map { metrics($0.id).validEstimates }.min() ?? 0
            if smallest < 100 {
                list.append("Weniger als 100 gueltige Epochen: P90 und P95 sind explorativ.")
            }
        }
        list.append("Eine Aufnahme ist ein Lauf. Die Entscheidungsregel verlangt mindestens 3 Bewertungslaeufe.")
        return list
    }

    // MARK: - Text summary

    /// Short summary for the team: all strategies side by side.
    public func summaryText() -> String {
        var out: [String] = []
        if isSynthetic {
            out.append("*** SYNTHETIC (\(origin.rawValue)), not a measurement. Never quote these numbers as a measurement result. ***")
            out.append("")
        }
        out.append("POSITIONSVERGLEICH: \(strategies.map(\.id.rawValue).joined(separator: ", "))")
        out.append("")
        out.append("Aufnahme: \(recordingName) (\(recordingLineCount) Zeilen, SHA-256 \(recordingSHA256.prefix(12)))")
        out.append("Herkunft: \(origin.label)")
        out.append("Layout:   \(layout.shopName), Raster \(layout.gridSize.columns) x \(layout.gridSize.rows), Einheit m (1 Zelle = 1 m)")
        if let session {
            let scenario = sessionField("scenario") ?? "unbekannt"
            let role = sessionField("role") ?? "unbekannt"
            var line = "Lauf:     Rolle \(role), Szenario \(scenario)"
            if let device = sessionField("deviceModel") { line += ", \(device)" }
            if let os = sessionField("os") { line += ", \(os)" }
            if let app = sessionField("app") { line += ", App \(app)" }
            out.append(line)
        } else {
            out.append("Lauf:     keine session-Zeile (Format 1), Rolle und Szenario unbekannt")
        }
        out.append(
            "Takt:     Tick \(Self.num(config.beacon.updateIntervalSeconds, 2)) s, Aufwaermphase "
            + "\(Self.num(config.beacon.warmupSeconds, 1)) s (alle Strategien gleich), Bewegungsmodell "
            + (config.motionAided ? "an" : "aus")
        )
        let withTruth = strategies.first.map { metrics($0.id).epochsWithTruth } ?? 0
        out.append(deviceOffsetsLine)
        out.append("Epochen:  \(epochs.count) Ticks nach der Aufwaermphase, davon \(withTruth) mit Referenz")
        out.append("")

        guard hasEvaluableEpochs else {
            out.append("Keine Epoche mit Referenz (Wahrheitsmarken fehlen oder liegen ausserhalb): keine Kennzahlen, keine Auswertung moeglich.")
            appendFooter(to: &out)
            return out.joined(separator: "\n") + "\n"
        }

        let rows: [(String, (PathMetrics) -> String, (PathMetrics, PathMetrics) -> String)] = [
            ("Median (m)", { Self.num($0.median, 3) }, { Self.delta($0.median, $1.median, 3) }),
            ("P90 (m)", { Self.num($0.p90, 3) }, { Self.delta($0.p90, $1.p90, 3) }),
            ("P95 (m)", { Self.num($0.p95, 3) }, { Self.delta($0.p95, $1.p95, 3) }),
            ("Anteil <= 2 m", { Self.percent($0.within2) }, { Self.deltaPercent($0.within2, $1.within2) }),
            ("Anteil <= 3 m", { Self.percent($0.within3) }, { Self.deltaPercent($0.within3, $1.within3) }),
            ("Anteil <= 5 m", { Self.percent($0.within5) }, { Self.deltaPercent($0.within5, $1.within5) }),
            ("Ausfallrate", { Self.percent($0.outageRate) }, { Self.deltaPercent($0.outageRate, $1.outageRate) }),
            ("Sprungrate", { Self.percent($0.jumpRate) }, { Self.deltaPercent($0.jumpRate, $1.jumpRate) }),
        ]
        let labelWidth = 16
        let columnWidth = max(14, (strategies.map { $0.id.rawValue.count }.max() ?? 0) + 2)
        func pad(_ text: String, _ width: Int) -> String {
            text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
        }
        let first = strategies[0].id
        let second = strategies.count > 1 ? strategies[1].id : nil
        var header = pad("Kennzahl", labelWidth) + strategies.map { pad($0.id.rawValue, columnWidth) }.joined()
        if let second { header += "\(second.rawValue) minus \(first.rawValue)" }
        out.append(header.trimmingCharacters(in: .whitespaces))
        for (label, format, difference) in rows {
            var line = pad(label, labelWidth) + strategies.map { pad(format(metrics($0.id)), columnWidth) }.joined()
            if let second { line += difference(metrics(first), metrics(second)) }
            out.append(line.trimmingCharacters(in: .whitespaces))
        }
        out.append("")
        for info in strategies {
            let m = metrics(info.id)
            out.append(
                "\(info.id.rawValue): \(m.validEstimates) gueltige Schaetzungen von \(m.epochsWithTruth) Epochen mit Referenz; "
                + "Sprung-Paare: \(m.pairs)."
            )
        }
        appendFooter(to: &out)
        return out.joined(separator: "\n") + "\n"
    }

    /// One line that says whether a device offset table changed the RSSI the strategies saw.
    var deviceOffsetsLine: String {
        guard let deviceOffsets else { return "Geraeteoffsets: keine Tabelle verwendet" }
        guard deviceOffsets.applied else {
            return "Geraeteoffsets: Tabelle geladen, kein Offset angewendet (Referenz \(deviceOffsets.reference), "
                + "origin \(deviceOffsets.tableOrigin.rawValue), Empfaenger \(deviceOffsets.receiver ?? "unbekannt"))"
        }
        let values = deviceOffsets.offsetDb.sorted { $0.key.rawValue < $1.key.rawValue }
            .map { "\($0.key.rawValue) \(Self.num($0.value, 2)) dB" }.joined(separator: ", ")
        return "Geraeteoffsets: Tabelle angewendet (Referenz \(deviceOffsets.reference), origin "
            + "\(deviceOffsets.tableOrigin.rawValue), Empfaenger \(deviceOffsets.receiver ?? "unbekannt"), \(values))"
    }

    private func appendFooter(to out: inout [String]) {
        out.append("")
        out.append("Hinweise:")
        for warning in warnings { out.append("- " + warning) }
        out.append("- Definitionen der Kennzahlen: tools/beacon-lab/docs/METRICS.md. Entscheidungsregel: docs/pilot-readiness/hardware/POSITIONING_DECISION.md.")
    }

    // MARK: - Formatting

    private static func num(_ value: Double?, _ digits: Int) -> String {
        guard let value, value.isFinite else { return "n. b." }
        return String(format: "%.\(digits)f", value)
    }

    private static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "n. b." }
        return String(format: "%.1f %%", value * 100)
    }

    private static func delta(_ base: Double?, _ other: Double?, _ digits: Int) -> String {
        guard let base, let other else { return "n. b." }
        return String(format: "%+.\(digits)f", other - base)
    }

    private static func deltaPercent(_ base: Double?, _ other: Double?) -> String {
        guard let base, let other else { return "n. b." }
        return String(format: "%+.1f Prozentpunkte", (other - base) * 100)
    }
}
