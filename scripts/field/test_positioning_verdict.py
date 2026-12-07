"""Tests für positioning_verdict.py (Entscheidungsregel, mechanisch)."""

import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import positioning_verdict as pv  # noqa: E402


def comparison(name, sha, role="evaluation", origin="field", current=None, engine=None, epochs=300, recording_origin="measured"):
    """Legacy `/1` file. `recordingOrigin` is the explicit provenance of the recording (the `origin` label alone is not)."""
    base = {"epochsWithTruth": epochs, "median": 2.0, "p90": 4.0, "outageRate": 0.02, "jumpRate": 0.03}
    return {
        "schema": pv.SCHEMA,
        "origin": origin,
        **({"recordingOrigin": recording_origin} if recording_origin else {}),
        "recording": {"name": name, "sha256": sha},
        "session": {"role": role, "scenario": "S2"} if role else None,
        "summary": {"current": {**base, **(current or {})}, "engine": {**base, **(engine or {})}},
    }


def comparison_v2(name, sha, origin="measured", role="evaluation", baseline=None, candidate=None, epochs=300, strategies=("trilateration", "other")):
    """`/2` file: summary keyed by strategy id."""
    base = {"epochsWithTruth": epochs, "median": 2.0, "p90": 4.0, "outageRate": 0.02, "jumpRate": 0.03}
    summary = {strategies[0]: {**base, **(baseline or {})}}
    for strategy in strategies[1:]:
        summary[strategy] = {**base, **(candidate or {})}
    return {
        "schema": pv.SCHEMA_V2,
        "origin": origin,
        "recording": {"name": name, "sha256": sha},
        "session": {"role": role, "scenario": "S2"} if role else None,
        "strategies": [{"id": strategy, "label": strategy} for strategy in strategies],
        "summary": summary,
    }


class VerdictTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def write(self, index, data):
        path = Path(self.tmp.name) / f"run{index}-comparison.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def verdict(self, datas):
        paths = [self.write(i, d) for i, d in enumerate(datas)]
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = pv.main([str(p) for p in paths])
        self.assertEqual(code, 0)
        return out.getvalue()

    def runs(self, n, **kwargs):
        return [comparison(f"testraum-{i}.jsonl", f"{i:064d}", **kwargs) for i in range(n)]

    def test_fewer_than_three_runs_is_exploratory_even_if_the_engine_is_better(self):
        out = self.verdict(self.runs(2, engine={"median": 1.0, "p90": 2.0}))
        self.assertIn("ERGEBNIS: EXPLORATIV", out)
        self.assertIn("Noch nicht entscheiden", out)

    def test_engine_better_on_all_figures_passes_the_rule(self):
        out = self.verdict(self.runs(3, engine={"median": 1.5, "p90": 3.0}))
        self.assertIn("ERGEBNIS: BESSER", out)

    def test_better_median_but_higher_outage_rate_fails(self):
        out = self.verdict(self.runs(3, engine={"median": 1.5, "p90": 3.0, "outageRate": 0.05}))
        self.assertNotIn("ERGEBNIS: BESSER", out)
        self.assertIn("ERGEBNIS: GEMISCHT", out)

    def test_better_median_but_unchanged_p90_is_not_enough(self):
        out = self.verdict(self.runs(3, engine={"median": 1.5}))
        self.assertIn("ERGEBNIS: GEMISCHT", out)

    def test_identical_pipelines_are_equivalent_and_the_flag_stays_off(self):
        out = self.verdict(self.runs(3))
        self.assertIn("ERGEBNIS: GLEICHWERTIG", out)
        self.assertIn("Das Flag bleibt aus", out)

    def test_small_differences_inside_the_tolerance_are_equivalent(self):
        out = self.verdict(self.runs(3, engine={"median": 1.8, "p90": 3.8, "outageRate": 0.025, "jumpRate": 0.035}))
        self.assertIn("ERGEBNIS: GLEICHWERTIG", out)

    def test_rates_only_worse_is_worse_with_equal_errors(self):
        out = self.verdict(self.runs(3, engine={"outageRate": 0.04}))  # +2 pp outage, median and P90 equal
        self.assertIn("ERGEBNIS: SCHLECHTER", out)
        out = self.verdict(self.runs(3, engine={"jumpRate": 0.06}))
        self.assertIn("ERGEBNIS: SCHLECHTER", out)

    def test_worse_engine_is_worse(self):
        out = self.verdict(self.runs(3, engine={"median": 2.6}))
        self.assertIn("ERGEBNIS: SCHLECHTER", out)

    def test_one_run_with_a_clearly_worse_engine_blocks_the_rule(self):
        datas = self.runs(3, engine={"median": 1.2, "p90": 3.0})
        datas[2]["summary"]["engine"]["median"] = 2.5  # +0.5 m in one run, mean -0.37 m is still below -0.3
        out = self.verdict(datas)
        self.assertIn("ERGEBNIS: GEMISCHT", out)
        self.assertIn("In mindestens einem Lauf", out)

    def test_synthetic_calibration_and_unknown_role_runs_do_not_count(self):
        datas = self.runs(3, engine={"median": 1.0, "p90": 2.0})
        datas[0]["recordingOrigin"] = "simulated"
        datas[1]["session"]["role"] = "calibration"
        datas[2]["session"] = None
        out = self.verdict(datas)
        self.assertIn("Bewertungsläufe gezählt: 0", out)
        self.assertIn("simuliert", out)
        self.assertIn("calibration", out)
        self.assertIn("unbekannt", out)
        self.assertIn("ERGEBNIS: EXPLORATIV", out)

    def test_run_with_too_few_epochs_does_not_count(self):
        datas = self.runs(3, engine={"median": 1.0, "p90": 2.0}, epochs=99)
        self.assertIn("weniger als 100 Epochen", self.verdict(datas))

    def test_the_same_recording_twice_counts_once(self):
        datas = self.runs(3, engine={"median": 1.0, "p90": 2.0})
        datas[1]["recording"]["sha256"] = datas[0]["recording"]["sha256"]
        out = self.verdict(datas)
        self.assertIn("Bewertungsläufe gezählt: 2", out)
        self.assertIn("Datenleck", out)

    def test_exactly_minus_zero_point_three_meter_passes_despite_float_noise(self):
        # 2.0 - 1.7 = 0.30000000000000004 in floating point; the document says "<= -0.3 m" passes.
        out = self.verdict(self.runs(3, engine={"median": 1.7, "p90": 3.7}))
        self.assertIn("ERGEBNIS: BESSER", out)

    def test_just_inside_the_tolerance_is_not_better(self):
        out = self.verdict(self.runs(3, engine={"median": 1.71, "p90": 3.71}))
        self.assertIn("ERGEBNIS: GLEICHWERTIG", out)

    def test_exactly_one_percentage_point_more_outage_is_still_allowed(self):
        out = self.verdict(self.runs(3, engine={"median": 1.5, "p90": 3.5, "outageRate": 0.03, "jumpRate": 0.04}))
        self.assertIn("ERGEBNIS: BESSER", out)

    def test_exactly_plus_and_minus_one_percentage_point_are_inside_the_tolerance(self):
        # Doc condition 4/5: "höchstens +1 Prozentpunkt" passes; a difference of exactly 1 pp counts as equal, in both directions.
        for engine in ({"outageRate": 0.03}, {"outageRate": 0.01}, {"jumpRate": 0.04}, {"jumpRate": 0.02}):
            out = self.verdict(self.runs(3, engine=engine))
            self.assertIn("ERGEBNIS: GLEICHWERTIG", out, engine)

    def test_just_beyond_one_percentage_point_is_outside_the_tolerance(self):
        self.assertIn("ERGEBNIS: SCHLECHTER", self.verdict(self.runs(3, engine={"outageRate": 0.0301})))
        self.assertIn("ERGEBNIS: GEMISCHT", self.verdict(self.runs(3, engine={"outageRate": 0.0099})))

    def test_the_file_name_never_decides_the_origin(self):
        datas = self.runs(3, engine={"median": 1.0, "p90": 2.0})
        datas[0]["recording"]["name"] = "synthetic-testraum-1.jsonl"  # explicit measured declaration wins over the name
        datas[1]["recording"]["name"] = "rehearsal-testraum-2.jsonl"
        datas[0]["origin"] = "synthetic"  # legacy name-based field of the Swift CLI is ignored
        out = self.verdict(datas)
        self.assertIn("Bewertungsläufe gezählt: 3", out)

    def test_unknown_origin_never_counts_not_even_when_the_name_looks_like_a_field_run(self):
        datas = self.runs(3, engine={"median": 1.0, "p90": 2.0})
        datas[0]["recordingOrigin"] = "unknown"
        del datas[1]["recordingOrigin"]  # comparison files without the key (older tools) are unknown
        datas[2]["recordingOrigin"] = "field"  # not a recognized value
        out = self.verdict(datas)
        self.assertIn("Bewertungsläufe gezählt: 0", out)
        self.assertIn("Herkunft unknown", out)
        self.assertIn("ERGEBNIS: EXPLORATIV", out)

    def test_external_and_unknown_runs_never_count_even_with_allow_rehearsal(self):
        for origin in ("external", "unknown"):
            datas = self.runs(3, engine={"median": 1.0, "p90": 2.0}, recording_origin=origin)
            paths = [self.write(i, d) for i, d in enumerate(datas)]
            result = pv.evaluate(paths, allow_rehearsal=True)
            self.assertEqual(len(result.accepted), 0, origin)
            self.assertEqual(result.verdict, "EXPLORATIV", origin)

    def test_simulated_runs_count_only_with_allow_rehearsal(self):
        datas = [comparison(f"rehearsal-eval-{i}.jsonl", f"{i:064d}", engine={"median": 1.0, "p90": 2.0}, recording_origin="simulated") for i in range(3)]
        paths = [self.write(i, d) for i, d in enumerate(datas)]
        denied = pv.evaluate(paths)
        self.assertEqual(denied.verdict, "EXPLORATIV")
        self.assertEqual(len(denied.accepted), 0)
        self.assertIn("Probeaufnahme", denied.rejected[0][1])
        allowed = pv.evaluate(paths, allow_rehearsal=True)
        self.assertEqual(allowed.verdict, "BESSER")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            pv.main([str(p) for p in paths] + ["--allow-rehearsal"])
        self.assertIn("ERGEBNIS: BESSER", out.getvalue())

    def test_criteria_name_each_failed_condition(self):
        paths = [self.write(i, d) for i, d in enumerate(self.runs(3, engine={"median": 1.5, "p90": 3.5, "outageRate": 0.05}))]
        result = pv.evaluate(paths)
        by_number = {c.number: c for c in pv.criteria(result.accepted, result.mean)}
        self.assertEqual([by_number[n].passed for n in (1, 2, 3, 4, 5)], [True, True, True, False, True])
        self.assertIn("Ausfallrate", by_number[4].text)

    def test_criteria_report_the_run_that_is_clearly_worse(self):
        datas = self.runs(3, engine={"median": 1.2, "p90": 3.0})
        datas[2]["summary"]["engine"]["median"] = 2.5
        result = pv.evaluate([self.write(i, d) for i, d in enumerate(datas)])
        median = {c.number: c for c in pv.criteria(result.accepted, result.mean)}[2]
        self.assertFalse(median.passed)
        self.assertIn("testraum-2.jsonl", median.text)

    def test_wrong_schema_is_an_input_error(self):
        path = self.write(0, {"schema": "other/1"})
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(pv.main([str(path)]), 2)


class ProvenanceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def write(self, index, data):
        path = Path(self.tmp.name) / f"run{index}-comparison.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def run_main(self, datas, extra=()):
        paths = [self.write(i, d) for i, d in enumerate(datas)]
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = pv.main([str(p) for p in paths] + list(extra))
        return code, out.getvalue()

    def v2(self, n, **kwargs):
        return [comparison_v2(f"testraum-{i}.jsonl", f"{i:064d}", **kwargs) for i in range(n)]

    def test_v2_with_two_strategies_and_explicit_measured_origin_counts(self):
        code, out = self.run_main(self.v2(3, candidate={"median": 1.5, "p90": 3.0}))
        self.assertEqual(code, 0)
        self.assertIn("Bewertungsläufe gezählt: 3", out)
        self.assertIn("ERGEBNIS: BESSER", out)

    def test_v2_explicit_baseline_and_candidate_options(self):
        datas = self.v2(3, strategies=("trilateration", "a", "b"))
        for data in datas:
            data["summary"]["b"].update({"median": 1.5, "p90": 3.0})
        _, out = self.run_main(datas, ["--candidate", "a"])
        self.assertIn("ERGEBNIS: GLEICHWERTIG", out)
        _, out = self.run_main(datas, ["--candidate", "b"])
        self.assertIn("ERGEBNIS: BESSER", out)
        _, out = self.run_main(datas, ["--baseline", "a", "--candidate", "b"])
        self.assertIn("ERGEBNIS: BESSER", out)

    def test_v2_unknown_origin_does_not_count_toward_the_minimum(self):
        datas = self.v2(3, candidate={"median": 1.0, "p90": 2.0})
        datas[0]["origin"] = "unknown"
        _, out = self.run_main(datas)
        self.assertIn("Bewertungsläufe gezählt: 2", out)
        self.assertIn("Herkunft unknown: kein Messnachweis", out)
        self.assertIn("ERGEBNIS: EXPLORATIV", out)

    def test_v2_simulated_and_external_never_count(self):
        for origin in ("simulated", "external"):
            _, out = self.run_main(self.v2(3, origin=origin, candidate={"median": 1.0, "p90": 2.0}))
            self.assertIn("Bewertungsläufe gezählt: 0", out)
            self.assertIn("kein Messnachweis", out)

    def test_name_has_no_effect_on_a_v2_measured_origin(self):
        datas = self.v2(3, candidate={"median": 1.5, "p90": 3.0})
        datas[0]["recording"]["name"] = "whatever-name.jsonl"
        _, out = self.run_main(datas)
        self.assertIn("Bewertungsläufe gezählt: 3", out)

    def test_legacy_v1_label_alone_does_not_qualify_as_measured(self):
        datas = [comparison(f"testraum-{i}.jsonl", f"{i:064d}", engine={"median": 1.0, "p90": 2.0}, recording_origin=None) for i in range(3)]
        _, out = self.run_main(datas)
        self.assertIn("Bewertungsläufe gezählt: 0", out)
        self.assertIn("Herkunft unknown: kein Messnachweis", out)
        self.assertIn("ERGEBNIS: EXPLORATIV", out)

    def test_v1_with_explicit_recording_origin_measured_still_counts(self):
        datas = [comparison(f"testraum-{i}.jsonl", f"{i:064d}", engine={"median": 1.5, "p90": 3.0}) for i in range(3)]
        _, out = self.run_main(datas)
        self.assertIn("ERGEBNIS: BESSER", out)

    def test_single_strategy_prints_figures_and_no_decision_line_and_exits_zero(self):
        datas = self.v2(2, strategies=("trilateration",))
        code, out = self.run_main(datas)
        self.assertEqual(code, 0)
        self.assertIn("no candidate strategy: no decision applicable", out)
        self.assertIn("testraum-0.jsonl", out)
        self.assertIn("Median 2.000", out)
        self.assertNotIn("ERGEBNIS: BESSER", out)

    def test_wrong_schema_exits_two(self):
        path = self.write(0, {"schema": "indooro-position-comparison/3"})
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(pv.main([str(path)]), 2)


class NonFiniteFigureTests(unittest.TestCase):
    """EP-163: NaN, Infinity and integers beyond the float range are figures that were not computed."""

    NAN, INF, NINF = float("nan"), float("inf"), float("-inf")

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def write(self, index, data):
        path = Path(self.tmp.name) / f"run{index}-comparison.json"
        path.write_text(json.dumps(data), encoding="utf-8")  # writes NaN, Infinity, -Infinity
        return path

    def v2(self, n, **kwargs):
        return [comparison_v2(f"testraum-{i}.jsonl", f"{i:064d}", **kwargs) for i in range(n)]

    def assert_not_computable(self, data):
        run, reason = pv.qualify(self.write(0, data))
        self.assertIsNone(run)
        self.assertIn("nicht berechenbar", reason)

    def test_nan_candidate_figures_reject_all_runs_and_the_verdict_is_exploratory(self):
        datas = self.v2(3, candidate={"median": self.NAN, "p90": self.NAN, "outageRate": 0, "jumpRate": 0})
        paths = [self.write(i, d) for i, d in enumerate(datas)]
        result = pv.evaluate(paths)
        self.assertEqual(result.accepted, [])
        self.assertEqual(len(result.rejected), 3)
        for _, reason in result.rejected:
            self.assertIn("nicht berechenbar", reason)
        self.assertEqual(result.verdict, "EXPLORATIV")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(pv.main([str(p) for p in paths]), 0)
        self.assertIn("ERGEBNIS: EXPLORATIV", out.getvalue())
        self.assertNotIn("GLEICHWERTIG", out.getvalue())

    def test_infinite_candidate_p90_is_not_computable(self):
        self.assert_not_computable(comparison_v2("a", "0" * 64, candidate={"p90": self.INF}))

    def test_negative_infinite_baseline_median_is_not_computable(self):
        self.assert_not_computable(comparison_v2("a", "0" * 64, baseline={"median": self.NINF}))

    def test_nan_outage_rate_is_not_computable(self):
        self.assert_not_computable(comparison_v2("a", "0" * 64, candidate={"outageRate": self.NAN}))

    def test_non_finite_epoch_count_does_not_count(self):
        for value in (self.NAN, self.INF):
            for side in ("baseline", "candidate"):
                with self.subTest(value=value, side=side):
                    run, reason = pv.qualify(self.write(0, comparison_v2("a", "0" * 64, **{side: {"epochsWithTruth": value}})))
                    self.assertIsNone(run)
                    self.assertIn("weniger als", reason)

    def test_legacy_v1_engine_nan_is_exploratory(self):
        datas = [comparison(f"testraum-{i}.jsonl", f"{i:064d}", engine={"median": self.NAN, "p90": self.NAN}) for i in range(3)]
        result = pv.evaluate([self.write(i, d) for i, d in enumerate(datas)])
        self.assertEqual(result.accepted, [])
        self.assertEqual(result.verdict, "EXPLORATIV")

    def test_legacy_v1_infinite_figures_are_not_computable(self):
        self.assert_not_computable(comparison("a", "0" * 64, engine={"p90": self.INF}))
        self.assert_not_computable(comparison("a", "0" * 64, current={"median": self.NINF}))

    def test_integer_beyond_the_float_range_is_not_computable_and_raises_nothing(self):
        self.assert_not_computable(comparison_v2("a", "0" * 64, candidate={"median": 10**400}))

    def test_non_finite_difference_is_rejected(self):
        # finite minus finite overflows to inf
        self.assert_not_computable(comparison_v2("a", "0" * 64, baseline={"median": -1e308}, candidate={"median": 1e308}))

    def test_finite_equal_runs_are_still_equivalent(self):
        result = pv.evaluate([self.write(i, d) for i, d in enumerate(self.v2(3))])
        self.assertEqual(result.verdict, "GLEICHWERTIG")
        self.assertEqual(result.rejected, [])


if __name__ == "__main__":
    unittest.main()
