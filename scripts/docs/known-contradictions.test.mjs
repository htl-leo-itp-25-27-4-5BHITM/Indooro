import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const read = (rel) => fs.readFileSync(path.join(root, rel), 'utf8');

test('STORE_DATA_ENTRY.md does not claim BEACON_STANDARD.md is missing', () => {
  const bad = read('docs/pilot-readiness/operations/STORE_DATA_ENTRY.md')
    .split('\n')
    .filter((l) => l.includes('BEACON_STANDARD') && l.includes('existiert noch nicht'));
  assert.deepEqual(bad, []);
  assert.ok(fs.existsSync(path.join(root, 'docs/pilot-readiness/hardware/BEACON_STANDARD.md')));
});

test('spar-markt README does not say beacons are assigned one by one', () => {
  assert.ok(!read('docs/pilot-readiness/kit/spar-markt/README.md').includes('aber einzeln'));
});

test('IOS_INTEGRATION_SPEC.md does not call the app implementation a future PR', () => {
  assert.ok(!read('tools/beacon-lab/docs/IOS_INTEGRATION_SPEC.md').includes('separaten PR'));
});

test('TESTING.md contains no fixed test counts', () => {
  const text = read('tools/beacon-lab/docs/TESTING.md');
  assert.ok(!/\d+ Tests in \d+ Dateien/.test(text));
  assert.ok(!/\*\*\d+ Tests\*\*/.test(text));
});
