// Zero-dependency static checks. Run: node scripts/check-static.mjs
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const fail = (m) => { console.error('FAIL:', m); process.exitCode = 1; };
const ok = (m) => console.log('  ok:', m);

// 1. manifest parses and every referenced asset exists
const manifest = JSON.parse(readFileSync(join(root, 'manifest.webmanifest'), 'utf8'));
const refs = [
  ...(manifest.icons || []).map((i) => i.src),
  ...(manifest.screenshots || []).map((s) => s.src),
  ...(manifest.shortcuts || []).flatMap((s) => (s.icons || []).map((i) => i.src)),
];
for (const r of refs) {
  if (!existsSync(join(root, r))) fail(`manifest references missing file: ${r}`);
}
ok(`manifest refs checked (${refs.length} files)`);

// 2. every file in the service worker's precache list exists
const sw = readFileSync(join(root, 'sw.js'), 'utf8');
const m = sw.match(/const ASSETS = \[([\s\S]*?)\]/);
if (!m) fail('sw.js ASSETS list not found');
const assets = [...m[1].matchAll(/'\.\/?(.*?)'/g)].map((x) => x[1]).filter((a) => a !== '');
for (const a of assets) {
  if (!existsSync(join(root, a))) fail(`sw.js precaches missing file: ${a}`);
}
ok(`sw.js precache checked (${assets.length} files)`);

// 3. every local src/href in index.html <head> resolves
const html = readFileSync(join(root, 'index.html'), 'utf8');
for (const mm of html.matchAll(/<(?:script src|link[^>]*href)="([^"#]+)"/g)) {
  const u = mm[1];
  if (u.startsWith('http') || u.startsWith('data:')) continue;
  if (!existsSync(join(root, u))) fail(`index.html references missing file: ${u}`);
}
ok('index.html local refs checked');

// 4. no real Supabase credentials committed (config.js must hold placeholders)
const config = readFileSync(join(root, 'config.js'), 'utf8');
if (/https:\/\/[a-z0-9-]+\.supabase\.co/.test(config)) fail('config.js contains a real Supabase URL — keep keys local or via env');
if (/eyJ[A-Za-z0-9_-]{10,}/.test(config)) fail('config.js contains a JWT-looking anon key — never commit keys');
ok('config.js has placeholders only');

if (process.exitCode) process.exit(1);
console.log('all static checks passed');
