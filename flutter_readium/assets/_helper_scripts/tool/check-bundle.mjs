// Mundibook ADR 0030: the compiled bridge is versioned, and a stale one fails silently: the device runs
// the old code while every test of the sources passes. So `npm run test:helpers` rebuilds it and fails
// when the bundle in the tree was not the build of the sources in the tree. The build is deterministic:
// it has come out byte for byte the same in every rebase since 0.9.
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const bundle = ['flutterReadiumTools.js', 'flutterReadiumTools.css'].map(
  (name) => new URL(`../../helpers/${name}`, import.meta.url),
);
const before = bundle.map((file) => readFileSync(file));

execSync('npm run build', { cwd: new URL('..', import.meta.url), stdio: 'inherit' });

const stale = bundle.filter((file, index) => !readFileSync(file).equals(before[index]));
if (stale.length > 0) {
  console.error(`The bundle was stale, and is rebuilt now: ${stale.map((file) => file.pathname).join(', ')}`);
  console.error('Commit it apart from the sources, as every rebuild of the bridge.');
  process.exit(1);
}
