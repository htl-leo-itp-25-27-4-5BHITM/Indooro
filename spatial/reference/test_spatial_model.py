"""Tests of the spatial model reference: one test per scenario of the capability spatial-store-model."""
import copy
import io
import json
import os
import re
import subprocess
import sys
import unittest
from contextlib import redirect_stdout
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

import compare_legacy  # noqa: E402
import run_vectors  # noqa: E402
import spatial_model  # noqa: E402
from spatial_model import aisle_at, derive  # noqa: E402


def el(type, x, y, w=None, h=None, **kw):
    d = {"type": type, "x": x, "y": y}
    if w is not None:
        d["width"] = w
    if h is not None:
        d["height"] = h
    d.update(kw)
    return d


def lay(w, h, *elements, **extra):
    d = {"gridSize": {"width": w, "height": h}, "elements": list(elements)}
    d.update(extra)
    return d


class DerivationScenarios(unittest.TestCase):
    # --- The spatial model is derived from the layout JSON and never stored
    def test_element_order_does_not_matter(self):
        layout = lay(6, 5, el("shelf", 0, 0, 2, 5), el("shelf", 4, 0, 2, 5), el("wall", 2, 3, 2, 1))
        reversed_layout = dict(layout, elements=list(reversed(layout["elements"])))
        a, b = derive(layout), derive(reversed_layout)
        for key in ("blockedRows", "components", "aisles"):
            self.assertEqual(a[key], b[key], key)

    def test_grid_cell_size_is_one_layout_unit(self):
        # Part of scenario "Distance in metres from layout units": the derived grid has no scale factor
        # (one layout unit = one metre). The distance computation itself lives in the clients (see audit doc).
        layout = lay(8, 8)
        self.assertEqual(derive(layout)["grid"]["cellSize"], 1)

    def test_derive_does_not_mutate_input(self):
        layout = lay(6, 5, el("shelf", 0, 0, 2, 5, rotation=30, accessAngle=90), el("entrance", 3, 4, 1, 1),
                     boundary=[[0, 0], [6, 0], [6, 5], [0, 5]])
        before = copy.deepcopy(layout)
        derive(layout)
        self.assertEqual(layout, before)

    def test_derive_is_deterministic(self):
        layout = lay(8, 8, el("shelf", 1, 1, 3, 2, rotation=33), el("entrance", 0, 7, 2, 1))
        self.assertEqual(derive(layout), derive(copy.deepcopy(layout)))

    def test_no_stored_graph(self):
        for path in ("backend/indooro_server/src/main/resources/default-layout.json",
                     "docs/pilot-readiness/kit/spar-markt/spar-markt-layout.json"):
            with open(os.path.join(ROOT, path), encoding="utf-8") as handle:
                document = json.load(handle)
            self.assertFalse({"blockedRows", "components", "aisles", "targets", "grid"} & set(document), path)

    # --- Coordinate frame, unit and grid
    def test_fractional_grid_size(self):
        model = derive(lay(5.7, 4.2, el("shelf", 2, 1, 1, 1)))
        self.assertEqual(model["grid"], {"cols": 5, "rows": 4, "cellSize": 1})
        self.assertEqual(model["blockedRows"][1], "..#..")
        self.assertEqual(1 * 5 + 2, 7)  # node id of cell (2,1); centre (2.5, 1.5)

    def test_degenerate_grid(self):
        model = derive(lay(0.9, 3, el("shelf", 0, 0)))
        self.assertEqual(model["blockedRows"], [])
        self.assertEqual(model["components"], [])

    # --- Blocking depends on the element type
    def test_types_on_6x3_grid(self):
        layout = lay(6, 3, el("shelf", 0, 0, 1, 1), el("poi", 1, 0, 1, 1), el("anchor", 2, 0, 1, 1),
                     el("beacon", 3, 0, 1, 1), el("entrance", 4, 0, 1, 1), el("checkout", 5, 0, 1, 1),
                     el("mystery", 0, 2, 1, 1))
        self.assertEqual(derive(layout)["blockedRows"], ["#....#", "......", "#....."])

    def test_invalid_size(self):
        model = derive(lay(6, 1, el("shelf", 1, 0, 0, 1), el("shelf", 3, 0)))
        self.assertEqual(model["blockedRows"], ["...#.."])

    # --- Footprint of an element
    def test_unrotated_fractional_position(self):
        self.assertEqual(derive(lay(5, 1, el("shelf", 2.6, 0, 1, 1)))["blockedRows"], ["..#.."])

    def test_thin_wall(self):
        self.assertEqual(derive(lay(6, 3, el("wall", 2.9, 0, 0.2, 3)))["blockedRows"], ["..#..."] * 3)

    def test_shelf_rotated_90(self):
        rows = derive(lay(6, 6, el("shelf", 2, 1, 2, 1, rotation=90)))["blockedRows"]
        self.assertEqual(rows, ["..##.."] * 3 + ["......"] * 3)

    def test_shelf_rotated_45_about_grid_corner(self):
        rows = derive(lay(6, 6, el("shelf", 2.5, 2.5, 1, 1, rotation=45)))["blockedRows"]
        self.assertEqual([r for r in range(6) for c in range(6) if rows[r][c] == "#"], [2, 2, 3, 3])
        self.assertEqual(rows[2][2:4] + rows[3][2:4], "####")

    def test_thin_rotated_wall_between_two_columns(self):
        self.assertEqual(derive(lay(2, 2, el("wall", 0.9, 0, 0.2, 2, rotation=180)))["blockedRows"], ["##", "##"])

    def test_diagonal_obstacle(self):
        rows = derive(lay(3, 3, el("wall", 0.6, 1.4, 1.8, 0.2, rotation=45)))["blockedRows"]
        self.assertEqual(rows, ["##.", "###", ".##"])

    def test_exact_edge_contact(self):
        self.assertEqual(derive(lay(2, 1, el("shelf", 0, 0, 1, 1, rotation=180)))["blockedRows"], ["#."])

    def test_element_outside_grid(self):
        self.assertEqual(derive(lay(6, 6, el("shelf", 10, 10, 2, 2)))["blockedRows"], ["......"] * 6)

    def test_rotation_multiple_of_360_uses_unrotated_rule(self):
        # fmod(rotation, 360) == 0: unrotated rule, x = 2.6 blocks exactly cell 2
        self.assertEqual(derive(lay(5, 1, el("shelf", 2.6, 0, 1, 1, rotation=720)))["blockedRows"], ["..#.."])

    # --- Walkable cells and graph
    def test_single_shelf(self):
        model = derive(lay(4, 3, el("shelf", 1, 1, 2, 1)))
        self.assertEqual(model["blockedRows"], ["....", ".##.", "...."])
        walkable = {(i, j) for j, row in enumerate(model["blockedRows"]) for i, c in enumerate(row) if c == "."}
        neighbours = {(0, 0), (0, 2), (1, 1)} & walkable
        self.assertEqual(neighbours, {(0, 0), (0, 2)})  # (0,1) has edges to (0,0), (0,2) but not to (1,1)

    def test_cells_outside_store_boundary(self):
        model = derive(lay(5, 3, boundary=[[1, 0], [4, 0], [4, 3], [1, 3]]))
        self.assertEqual(model["blockedRows"], ["#...#"] * 3)
        self.assertEqual(model["components"], [{"id": "k0", "size": 9, "firstCell": [1, 0]}])

    def test_partial_plan_with_unfinished_walls(self):
        self.assertEqual(derive(lay(3, 2, el("wall", 1, 0, 1, 1)))["blockedRows"], [".#.", "..."])

    def test_invalid_boundary_is_ignored(self):
        self.assertEqual(derive(lay(2, 1, boundary=[[0, 0], [1, 1]]))["blockedRows"], [".."])

    # --- Connected components
    def test_wall_splits_the_floor(self):
        model = derive(lay(5, 3, el("wall", 2, 0, 1, 3)))
        self.assertEqual(model["components"], [{"id": "k0", "size": 6, "firstCell": [0, 0]},
                                               {"id": "k1", "size": 6, "firstCell": [3, 0]}])

    # --- Entrance cells
    def test_entrance_on_free_floor(self):
        model = derive(lay(5, 5, el("entrance", 2, 4, 1, 1)))
        self.assertEqual(model["entrances"], [{"index": 0, "cell": [2, 4], "componentId": "k0"}])

    def test_entrance_walled_in(self):
        model = derive(lay(6, 6, el("shelf", 0, 0, 4, 4), el("entrance", 1, 1, 1, 1)))
        self.assertEqual(model["entrances"], [{"index": 1, "cell": None, "componentId": None}])

    def test_snap_parameter(self):
        layout = lay(6, 6, el("shelf", 0, 0, 4, 4), el("entrance", 1, 1, 1, 1))
        model = derive(layout, {"entranceSnapMaxMeters": 3.0})
        self.assertEqual(model["entrances"][0]["cell"], [4, 1])  # (4,1) and (1,4) tie at 3.0 m: smaller node id

    # --- Target elements and shelf access cells
    def test_long_side_tie_by_node_id(self):
        target = derive(lay(5, 5, el("shelf", 1, 1, 3, 1)))["targets"][0]
        self.assertEqual((target["accessCell"], target["candidateCount"], target["reachable"]), ([2, 0], 6, False))

    def test_access_angle_selects_side(self):
        bottom = derive(lay(5, 5, el("shelf", 1, 1, 3, 1, accessAngle=180)))["targets"][0]
        right = derive(lay(5, 5, el("shelf", 1, 1, 3, 1, accessAngle=90)))["targets"][0]
        self.assertEqual(bottom["accessCell"], [2, 2])
        self.assertEqual((right["accessCell"], right["candidateCount"]), ([4, 1], 1))

    def test_shelf_behind_wall(self):
        model = derive(lay(5, 3, el("wall", 2, 0, 1, 3), el("entrance", 0, 1, 1, 1), el("shelf", 3, 1, 1, 1)))
        target = model["targets"][0]
        self.assertEqual((target["reachable"], target["accessCell"], target["accessComponentId"]), (False, [3, 0], "k1"))

    def test_reachable_side_preferred(self):
        model = derive(lay(6, 3, el("shelf", 2, 0, 2, 3), el("entrance", 0, 1, 1, 1)))
        target = model["targets"][0]
        self.assertTrue(target["reachable"])
        self.assertEqual(target["accessCell"][0], 1)  # left of the shelf

    def test_target_by_category_and_wall_exclusion(self):
        model = derive(lay(7, 3, el("counter", 1, 1, 1, 1, category="dairy/1"), el("cooler", 3, 1, 1, 1),
                           el("wall", 5, 1, 1, 1, category="dairy/2")))
        self.assertEqual([t["index"] for t in model["targets"]], [0])

    # --- Aisle segments
    def test_two_shelf_blocks_form_one_vertical_aisle(self):
        model = derive(lay(6, 5, el("shelf", 0, 0, 2, 5), el("shelf", 4, 0, 2, 5)))
        self.assertEqual(model["aisles"], [{
            "id": "V2_0", "orientation": "vertical", "cellCount": 10, "minWidth": 2, "maxWidth": 2, "componentId": "k0",
            "runs": [[0, 2, 3], [1, 2, 3], [2, 2, 3], [3, 2, 3], [4, 2, 3]]}])
        self.assertEqual(aisle_at(model, 3.5, 4.5), "V2_0")
        self.assertIsNone(aisle_at(model, 0.5, 0.5))

    def test_open_room_has_no_aisle(self):
        model = derive(lay(6, 5))
        self.assertEqual(model["aisles"], [])
        self.assertIsNone(aisle_at(model, 3.0, 2.0))

    def test_aisle_id_stays_stable(self):
        base = lay(6, 5, el("shelf", 0, 0, 2, 5), el("shelf", 4, 0, 2, 5))
        extended = lay(6, 11, *base["elements"], el("shelf", 0, 6, 3, 5), el("shelf", 5, 6, 1, 5))
        self.assertEqual(derive(base)["aisles"][0]["id"], "V2_0")
        self.assertIn("V2_0", [a["id"] for a in derive(extended)["aisles"]])


class VectorScenarios(unittest.TestCase):
    def test_reference_runs_all_vectors(self):
        buffer = io.StringIO()
        with redirect_stdout(buffer):
            code = run_vectors.main(["--check"])
        self.assertEqual(code, 0, buffer.getvalue())

    def test_vector_counts(self):
        cases = [c for p in run_vectors.vector_files() for c in run_vectors.load_vector_file(p)["cases"]]
        self.assertGreaterEqual(len(cases), 20)
        self.assertGreaterEqual(sum(c["provenance"] == "hand-derived" for c in cases), 15)
        ids = [c["id"] for c in cases]
        self.assertEqual(len(ids), len(set(ids)), "case ids must be unique across files")
        for name in ("real-default-layout", "real-store-layout-current", "real-spar-markt-layout"):
            self.assertIn(name, ids)

    def test_every_vector_file_matches_the_schema(self):
        schema = run_vectors.load_schema()
        for path in run_vectors.vector_files():
            self.assertEqual(run_vectors.schema_errors(path, run_vectors.load_vector_file(path), schema), [], path)

    def test_expected_has_no_floats(self):
        def walk(node, where):
            if isinstance(node, float):
                self.fail(f"float in expected at {where}")
            elif isinstance(node, dict):
                for k, v in node.items():
                    walk(v, f"{where}.{k}")
            elif isinstance(node, list):
                for k, v in enumerate(node):
                    walk(v, f"{where}[{k}]")
        for path in run_vectors.vector_files():
            for case in run_vectors.load_vector_file(path)["cases"]:
                walk(case["expected"], f"{os.path.basename(path)}:{case['id']}")

    def _valid_document(self):
        return {"schema": "indooro-spatial-vectors/1", "description": "d",
                "params": {"aisleReach": 3, "entranceSnapMaxMeters": 2.0},
                "cases": [{"id": "ok", "description": "d", "provenance": "hand-derived", "layout": lay(1, 1),
                           "expected": derive(lay(1, 1))}]}

    def test_valid_document_passes_schema(self):
        self.assertEqual(run_vectors.schema_errors("x.json", self._valid_document()), [])

    def test_malformed_vector_missing_expected_fails(self):
        document = self._valid_document()
        del document["cases"][0]["expected"]
        errors = run_vectors.schema_errors("broken.json", document)
        self.assertTrue(errors)
        self.assertIn("broken.json case ok", errors[0])

    def test_malformed_vector_unknown_provenance_fails(self):
        document = self._valid_document()
        document["cases"][0]["provenance"] = "guessed"
        self.assertTrue(run_vectors.schema_errors("broken.json", document))

    def test_float_in_expected_fails_schema(self):
        document = self._valid_document()
        document["cases"][0]["expected"]["grid"]["cols"] = 1.0
        self.assertTrue(run_vectors.schema_errors("broken.json", document))

    def test_rule_change_without_vector_change_fails(self):
        with mock.patch.object(spatial_model, "NON_BLOCKING_TYPES", frozenset({"beacon", "entrance"})):
            buffer = io.StringIO()
            with redirect_stdout(buffer):
                code = run_vectors.main(["--check"])
        self.assertEqual(code, 1)
        self.assertIn("FAIL", buffer.getvalue())

    def test_workflow_runs_on_spatial_paths(self):
        with open(os.path.join(ROOT, ".github", "workflows", "spatial-model.yaml"), encoding="utf-8") as handle:
            text = handle.read()
        self.assertIn("'spatial/**'", text)
        self.assertIn("eng/integration", text)
        self.assertIn("run_vectors.py --check", text)


class DivergenceScenarios(unittest.TestCase):
    def test_known_defect_anchor_is_blocked_by_java_rule_only(self):
        planner = compare_legacy.load_planner_layout()
        document = lay(4, 2, el("anchor", 1, 0, 1, 1))
        swift_diff, java_diff = compare_legacy.compare(planner, document)
        self.assertEqual((swift_diff, java_diff), (0, 1))

    def test_divergence_scan_lists_layouts_and_exits_zero(self):
        result = subprocess.run([sys.executable, "-I", os.path.join(HERE, "compare_legacy.py")],
                                capture_output=True, text=True, cwd=ROOT)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("backend/indooro_server/src/main/resources/default-layout.json 40x60 0 0", result.stdout)
        self.assertIn("store-layout-with-anchors.json", result.stdout)

    def test_divergences_document_names_every_implementation(self):
        with open(os.path.join(ROOT, "spatial", "DIVERGENCES.md"), encoding="utf-8") as handle:
            text = handle.read()
        for name in ("IndoorGraphBuilder", "StoreReadinessEvaluator", "coverage.ts", "layout.js", "walkable.ts",
                     "indooro_sim/layout.py", "beacon-planner/layout.py", "add-layout-reachability-validation",
                     "add-simulation-lab-core", "extend-positioning-lab-for-benchmarks"):
            self.assertIn(name, text)

    def test_export_cases_is_current(self):
        import export_cases
        with open(export_cases.OUTPUT, encoding="utf-8") as handle:
            on_disk = handle.read()
        self.assertEqual(json.dumps(export_cases.build(), indent=2, sort_keys=True, ensure_ascii=False) + "\n", on_disk)


if __name__ == "__main__":
    unittest.main()
