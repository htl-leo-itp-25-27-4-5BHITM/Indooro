import assert from "node:assert/strict";
import { test } from "node:test";
import { errorId, fieldProps, focusFirstInvalid } from "./formErrors.ts";

test("no errors, empty list or unknown field add no aria attributes", () => {
  for (const errors of [{}, { name: [] }, { other: ["x"] }] as Record<string, string[]>[]) {
    const props = fieldProps("store-create", "name", errors);
    assert.equal(props["aria-invalid"], undefined);
    assert.equal(props["aria-describedby"], undefined);
  }
});

test("a field with errors points at its error element", () => {
  const props = fieldProps("store-create", "name", { name: ["Pflichtfeld", "Zu kurz"] });
  assert.equal(props["aria-invalid"], true);
  assert.equal(props["aria-describedby"], "store-create-name-error");
  assert.equal(props["aria-describedby"], errorId("store-create", "name"));
  assert.equal(props.id, "store-create-name");
});

test("ids contain the form id and differ per form and field", () => {
  const ids = [errorId("a", "x"), errorId("b", "x"), errorId("a", "y")];
  assert.equal(new Set(ids).size, 3);
  assert.ok(ids[0].startsWith("a-"));
});

test("focusFirstInvalid focuses the first invalid element in document order", () => {
  const focused: string[] = [];
  const el = (name: string) => ({ focus: () => focused.push(name) });
  const root = { querySelector: (selector: string) => (selector === '[aria-invalid="true"]' ? el("first") : null) };
  assert.equal(focusFirstInvalid(root as unknown as ParentNode), true);
  assert.deepEqual(focused, ["first"]);
  assert.equal(focusFirstInvalid({ querySelector: () => null } as unknown as ParentNode), false);
  assert.equal(focusFirstInvalid(null), false);
});
