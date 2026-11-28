import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, copyFile, writeFile, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

async function fixture(t, tokens) {
  const root = await mkdtemp(path.join(tmpdir(), 'indooro-tokens-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  const dir = path.join(root, 'design-tokens');
  await mkdir(dir);
  await copyFile(new URL('./build.mjs', import.meta.url), path.join(dir, 'build.mjs'));
  await copyFile(new URL('./build-swift.mjs', import.meta.url), path.join(dir, 'build-swift.mjs'));
  await writeFile(path.join(dir, 'tokens.json'), JSON.stringify(tokens));
  return { dir, run: (...args) => spawnSync(process.execPath, [path.join(dir, 'build.mjs'), ...args], { cwd: tmpdir(), encoding: 'utf8' }) };
}
const palette = { ink: { $type: 'color', $value: { colorSpace: 'srgb', components: [16 / 255, 42 / 255, 59 / 255], alpha: 1, hex: '#102a3b' } } };

test('generates portable values and aliases from any working directory; checks every output', async (t) => {
  const { dir, run } = await fixture(t, { color: { ...palette, brand: { $type: 'color', $value: '{color.ink}' } }, space: { sm: { $type: 'dimension', $value: { value: 0.5, unit: 'rem' } } } });
  assert.equal(run().status, 0);
  const css = await readFile(path.join(dir, 'dist/tokens.css'), 'utf8');
  assert.match(css, /--ind-color-ink: #102a3b;/);
  assert.match(css, /--ind-color-brand: var\(--ind-color-ink\);/);
  assert.match(css, /--ind-space-sm: 0.5rem;/);
  assert.match(await readFile(path.join(dir, 'dist/tokens.ts'), 'utf8'), /"color.brand": "#102a3b"/);
  assert.equal(run('--check').status, 0);
  const targets = ['dist/tokens.css', 'dist/tokens.ts', '../backend/indooro_server/src/main/resources/META-INF/resources/design-tokens/tokens.css'];
  for (const name of targets) {
    const file = path.join(dir, name);
    await writeFile(file, 'stale');
    assert.equal(run('--check').status, 1, name);
    assert.equal(await readFile(file, 'utf8'), 'stale', '--check must not write');
    assert.equal(run().status, 0);
    await rm(file);
    assert.equal(run('--check').status, 1, `missing ${name}`);
    assert.equal(run().status, 0);
  }
});
for (const [name, tokens, message] of [
  ['missing reference', { a: { $type: 'color', $value: '{unknown}' } }, /Unknown reference/],
  ['cycle', { a: { $type: 'color', $value: '{b}' }, b: { $type: 'color', $value: '{a}' } }, /Circular reference/],
  ['alias type mismatch', { a: { $type: 'number', $value: '{color.ink}' }, color: palette }, /Alias type mismatch/],
  ['flattened collision', { 'a-b': { $type: 'number', $value: 1 }, a: { b: { $type: 'number', $value: 2 } } }, /CSS name collision/],
  ['invalid dimension', { a: { $type: 'dimension', $value: '8px' } }, /DTCG px\/rem dimension/],
]) {
  test(`rejects ${name}`, async (t) => {
    const { run } = await fixture(t, tokens);
    const result = run();
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, message);
  });
}

test('dark overrides preserve light output and use explicit and system selectors', async (t) => {
  const light = { color: { ...palette, surface: { $type: 'color', $value: '{color.ink}' } } };
  const { dir, run } = await fixture(t, light);
  assert.equal(run().status, 0);
  const original = await readFile(path.join(dir, 'dist/tokens.css'), 'utf8');
  light.color['new-web-alias'] = { $type: 'color', $value: '{color.ink}', $extensions: { 'indooro.web-only': true } };
  light.color.surface.$extensions = { 'indooro.dark': { colorSpace: 'srgb', components: [1, 1, 1], alpha: 1 } };
  await writeFile(path.join(dir, 'tokens.json'), JSON.stringify(light));
  assert.equal(run().status, 0);
  const css = await readFile(path.join(dir, 'dist/tokens.css'), 'utf8');
  assert.ok(css.startsWith(original), 'light CSS stays byte identical');
  assert.match(css, /\[data-theme=dark\] \{\n  color-scheme: dark;\n  --ind-color-surface: #ffffff;/);
  assert.match(css, /@media \(prefers-color-scheme: dark\) \{\n  :root:not\(\[data-theme=light\]\)/);
  assert.equal(run('--check').status, 0);
});

test('app styles include only referenced tokens, inline palette aliases and check source changes', async (t) => {
  const { dir, run } = await fixture(t, { color: { palette, surface: { $type: 'color', $value: '{color.palette.ink}' }, unused: { $type: 'color', $value: '{color.palette.ink}' } } });
  const app = path.resolve(dir, '../admin-ui/src');
  await mkdir(app, { recursive: true });
  await writeFile(path.join(app, 'style.css'), 'body { color: var(--ind-color-surface); }');
  assert.equal(run().status, 0);
  const css = await readFile(path.join(dir, 'dist/admin-ui.css'), 'utf8');
  assert.match(css, /--ind-color-surface: #102a3b;/);
  assert.doesNotMatch(css, /--ind-color-(unused|palette)/);
  assert.equal(run('--check').status, 0);
  await writeFile(path.join(app, 'style.css'), 'body { color: var(--ind-color-unused); }');
  assert.equal(run('--check').status, 1, 'source changes require regeneration');
  await writeFile(path.join(app, 'style.css'), 'body { color: var(--ind-color-missing); }');
  const invalid = run();
  assert.notEqual(invalid.status, 0);
  assert.match(invalid.stderr, /Unknown CSS token/);
});

test('Swift maps dimensions, native font fallback and inherited light/dark colors deterministically', async (t) => {
  const { dir, run } = await fixture(t, {
    color: {
      ...palette,
      surface: { $type: 'color', $value: '{color.ink}', $extensions: { 'indooro.dark': { colorSpace: 'srgb', components: [1, 0.5, 0], alpha: 0.25 } } },
      alias: { $type: 'color', $value: '{color.surface}' },
      hidden: { $type: 'color', $value: '{color.surface}', $extensions: { 'indooro.web-only': true } },
    },
    space: { px: { $type: 'dimension', $value: { value: 8, unit: 'px' } }, rem: { $type: 'dimension', $value: { value: 0.5, unit: 'rem' } } },
    radius: { rem: { $type: 'dimension', $value: '{space.rem}' } },
    'font-size': { body: { $type: 'dimension', $value: { value: 1, unit: 'rem' } } },
    'font-family': { system: { $type: 'fontFamily', $value: ['system-ui', 'sans-serif'] }, code: { $type: 'fontFamily', $value: ['ui-monospace', 'monospace'] } },
  });
  const swift = path.resolve(dir, '../swift/indooro-EinkaeuferFinal/indooroApp/DesignSystem/IndooroTokens.swift');
  assert.equal(run().status, 0);
  const original = await readFile(swift, 'utf8');
  assert.match(original, /static let px = CGFloat\(8\)/);
  assert.match(original, /static let rem = CGFloat\(8\)/);
  assert.match(original, /static let body = CGFloat\(16\)/);
  assert.match(original, /static let system = SwiftUI.Font.Design.default/);
  assert.match(original, /static let code = SwiftUI.Font.Design.monospaced/);
  for (const name of ['surface', 'alias']) {
    assert.match(original, new RegExp(`static let ${name} = SwiftUI.Color\\(UIColor \\{ traits in`));
  }
  assert.match(original, /traits.userInterfaceStyle == .dark\n\s+\? UIColor\(red: 1, green: 0.5, blue: 0, alpha: 0.25\)/);
  assert.doesNotMatch(original, /static let hidden/);
  assert.equal(run().status, 0);
  assert.equal(await readFile(swift, 'utf8'), original);
  await writeFile(swift, 'stale');
  assert.equal(run('--check').status, 1);
  assert.equal(await readFile(swift, 'utf8'), 'stale');
  assert.equal(run().status, 0);
  await rm(swift);
  assert.equal(run('--check').status, 1);
});

test('Swift name collisions and unsupported native font fallbacks fail before writing outputs', async (t) => {
  for (const tokens of [
    { space: { '1px': { $type: 'dimension', $value: { value: 1, unit: 'px' } }, value1px: { $type: 'dimension', $value: { value: 1, unit: 'px' } } } },
    { 'font-family': { custom: { $type: 'fontFamily', $value: ['Unavailable Font'] } } },
  ]) {
    const { dir, run } = await fixture(t, tokens);
    const result = run();
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /Swift name collision|No native font fallback/);
    await assert.rejects(readFile(path.join(dir, 'dist/tokens.css')), { code: 'ENOENT' });
  }
});
