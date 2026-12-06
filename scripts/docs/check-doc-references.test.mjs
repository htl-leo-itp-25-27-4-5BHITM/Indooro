import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { checkRepo } from './check-doc-references.mjs';

function makeTree(files) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'docref-'));
  for (const [rel, content] of Object.entries(files)) {
    const abs = path.join(root, rel);
    fs.mkdirSync(path.dirname(abs), { recursive: true });
    fs.writeFileSync(abs, content);
  }
  return root;
}

const baseConfig = { include: ['docs/**/*.md'], exclude: [], allow: [] };
const fmt = (r) => r.findings.map((f) => f.text);

test('moved file named with its old path is reported', () => {
  const root = makeTree({
    'admin-ui/scripts/check-bundle-budget.mjs': '',
    'scripts/keep': '',
    'docs/a.md': 'x\nsee `scripts/check-bundle-budget.mjs`\n',
  });
  const r = checkRepo(root, baseConfig);
  assert.deepEqual(fmt(r), ['docs/a.md:2: MISSING_PATH scripts/check-bundle-budget.mjs']);
});

test('relative reference resolves through an ancestor directory', () => {
  const root = makeTree({
    'docs/pilot-readiness/kit/testprotokoll.md': '',
    'docs/pilot-readiness/operations/RUN.md': 'use `kit/testprotokoll.md`\n',
  });
  const r = checkRepo(root, baseConfig);
  assert.deepEqual(fmt(r), []);
});

test('line and symbol suffixes are stripped', () => {
  const root = makeTree({
    'admin-ui/src/BeaconsPage.tsx': '',
    'tools/sim-lab/indooro_sim/layout.py': '',
    'docs/a.md': '`admin-ui/src/BeaconsPage.tsx:166` `admin-ui/src/BeaconsPage.tsx:1-5` `tools/sim-lab/indooro_sim/layout.py::_aisle_labels`\n',
  });
  assert.deepEqual(fmt(checkRepo(root, baseConfig)), []);
});

test('placeholders, globs and code fences are skipped', () => {
  const root = makeTree({
    'backend/keep': '',
    'docs/a.md': '`docs/pilot-readiness/evidence/…` `docs/**/*.md` `docs/<id>/x`\n```\n`backend/does/not/exist.java`\nbackend/does/not/exist.java\n```\n',
  });
  assert.deepEqual(fmt(checkRepo(root, baseConfig)), []);
});

test('directory tokens with trailing slash resolve', () => {
  const root = makeTree({ 'scripts/beacon-planner/x.py': '', 'docs/a.md': '`scripts/beacon-planner/` `scripts/gone/`\n' });
  assert.deepEqual(fmt(checkRepo(root, baseConfig)), ['docs/a.md:1: MISSING_PATH scripts/gone/']);
});

test('broken relative link is reported, fragment stripped', () => {
  const root = makeTree({
    'docs/b.md': '',
    'docs/a.md': '[Plan](../hardware/GONE.md) [ok](b.md#abschnitt)\n',
  });
  assert.deepEqual(fmt(checkRepo(root, baseConfig)), ['docs/a.md:1: BROKEN_LINK ../hardware/GONE.md']);
});

test('external links and anchors are ignored', () => {
  const root = makeTree({ 'docs/a.md': '[a](https://example.org/x) [b](#abschnitt) [c](mailto:x@y.z)\n' });
  assert.deepEqual(fmt(checkRepo(root, baseConfig)), []);
});

test('allow entry silences a token', () => {
  const root = makeTree({ 'docs/a.md': 'branch `docs/engineering-program`\n' });
  const cfg = { ...baseConfig, allow: [{ doc: 'docs/a.md', token: 'docs/engineering-program', reason: 'branch name' }] };
  assert.deepEqual(fmt(checkRepo(root, cfg)), []);
});

test('unused allow entry is STALE_ALLOW', () => {
  const root = makeTree({ 'docs/a.md': 'nothing\n' });
  const cfg = { ...baseConfig, allow: [{ doc: 'docs/a.md', token: 'docs/x', reason: 'r' }] };
  assert.deepEqual(fmt(checkRepo(root, cfg)), ['STALE_ALLOW docs/a.md docs/x']);
});

test('empty reason is a config error', () => {
  const root = makeTree({ 'docs/a.md': '' });
  const cfg = { ...baseConfig, allow: [{ doc: 'docs/a.md', token: 't', reason: '' }] };
  const r = checkRepo(root, cfg);
  assert.ok(r.configError);
  assert.deepEqual(r.findings, []);
});

test('exclude entry without reason is a config error', () => {
  const root = makeTree({ 'docs/a.md': '' });
  assert.ok(checkRepo(root, { ...baseConfig, exclude: [{ glob: 'docs/a.md', reason: ' ' }] }).configError);
});

test('missing key is a config error', () => {
  const root = makeTree({ 'docs/a.md': '' });
  assert.ok(checkRepo(root, { include: ['docs/**/*.md'], exclude: [] }).configError);
});

test('include glob without match is a config error', () => {
  const root = makeTree({ 'docs/a.md': '' });
  assert.ok(checkRepo(root, { ...baseConfig, include: ['nothing/**/*.md'] }).configError);
});

test('exclude removes documents from the scan', () => {
  const root = makeTree({ 'docs/old/a.md': '`docs/gone.md`\n', 'docs/b.md': '' });
  const cfg = { ...baseConfig, exclude: [{ glob: 'docs/old/**', reason: 'historical' }] };
  assert.deepEqual(fmt(checkRepo(root, cfg)), []);
});

test('output is deterministic and sorted', () => {
  const root = makeTree({
    'docs/z.md': '`docs/n1.md`\n',
    'docs/a.md': '`docs/n3.md` `docs/n2.md`\n[x](nope.md)\n',
  });
  const one = fmt(checkRepo(root, baseConfig));
  const two = fmt(checkRepo(root, baseConfig));
  assert.deepEqual(one, two);
  assert.deepEqual(one, [
    'docs/a.md:1: MISSING_PATH docs/n2.md',
    'docs/a.md:1: MISSING_PATH docs/n3.md',
    'docs/a.md:2: BROKEN_LINK nope.md',
    'docs/z.md:1: MISSING_PATH docs/n1.md',
  ]);
});

test('glob question mark matches one character', () => {
  const root = makeTree({ 'docs/01_x.md': '`docs/gone.md`\n', 'docs/b.md': '' });
  const cfg = { ...baseConfig, exclude: [{ glob: 'docs/0?_*.md', reason: 'dated' }] };
  assert.deepEqual(fmt(checkRepo(root, cfg)), []);
});

// EP-98 fix-remaining-doc-path-drift: guards on the real configuration and the real repository.
const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const realConfig = () => JSON.parse(fs.readFileSync(path.join(repoRoot, 'scripts/docs/doc-reference-check.json'), 'utf8'));

test('real configuration: snapshots are excluded with a reason, wrong paths are not allowed', () => {
  const cfg = realConfig();
  assert.equal(cfg.allow.some((a) => a.doc === 'docs/RUNBOOK.md'), false);
  assert.equal(cfg.allow.some((a) => a.token === 'backend/indooro_server/demoproducts.ndjson'), false);
  for (const glob of ['docs/RUNBOOK.md', 'docs/admin-rebuild/VERIFICATION_REPORT.md']) {
    const e = cfg.exclude.find((x) => x.glob === glob);
    assert.ok(e, `exclude entry for ${glob}`);
    assert.ok(typeof e.reason === 'string' && e.reason.trim().length > 0, `reason for ${glob}`);
  }
  for (const inc of ['README.md', 'HANDOFF.md', 'DEPLOYMENT.md', 'recording/README.md', 'pilot-showcase/README.md', 'docs/admin-rebuild/*.md', 'tools/sim-lab/docs/*.md']) {
    assert.ok(cfg.include.includes(inc), `include covers ${inc}`);
  }
  for (const a of cfg.allow) assert.ok(a.reason && a.reason.trim(), `allow reason for ${a.doc} ${a.token}`);
});

test('real repository: zero findings and no stale allow entry with the real configuration', () => {
  const r = checkRepo(repoRoot, realConfig());
  assert.equal(r.configError, null);
  assert.deepEqual(fmt(r), []);
});

test('real repository: RUNBOOK snapshot carries a history banner in its first ten lines', () => {
  const head = fs.readFileSync(path.join(repoRoot, 'docs/RUNBOOK.md'), 'utf8').split('\n').slice(0, 10).join('\n');
  assert.match(head, /Historie/);
  assert.match(head, /docs\/engineering\/STATUS\.md/);
});
