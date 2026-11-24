import { execFileSync, spawnSync } from 'node:child_process';
import { cpSync, existsSync, lstatSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { findKit, kitLocations } from './find-kit.mjs';

const shell = fileURLToPath(new URL('../', import.meta.url));

// An app that tracks its kit copies in git has them pinned to kit_commit in kit-shell.json, and kit_copy_gate checks
// them. A test command (test:typecheck) runs this script, so it must not move them to whatever kit checkout is nearby.
// Only an explicit --update refills a pinned copy.
const tracked = spawnSync('git', ['-c', 'safe.directory=*', 'ls-files', '--', 'android/kit/KIT_VERSION', 'web/kit/KIT_VERSION.txt'],
  { cwd: shell, encoding: 'utf8' });
if (!process.argv.includes('--update') && tracked.status === 0 && tracked.stdout.trim()) {
  console.log('kit copies are tracked in git (pinned): left as they are. Run node tools/fill-kit.mjs --update to take a new kit.');
  process.exit(0);
}
const kit = findKit(shell);
if (!kit) {
  const [override, parent, sibling] = kitLocations(shell);
  console.error(`Could not find tools/vendor.mjs in HYBRID_KIT (${override ?? 'not set'}), ${parent}, or ${sibling}.`);
  process.exit(1);
}
const web = join(shell, 'web');
const android = join(shell, 'android');
const tools = join(shell, 'tools');

// The vendors replace files. Do not let a link send those writes outside the shell.
for (const path of [web, android, tools, join(web, 'kit'), join(android, 'kit'), join(tools, 'gates')]) {
  if (lstatSync(path, { throwIfNoEntry: false })?.isSymbolicLink()) {
    throw new Error(`Refusing to fill a linked folder: ${path}`);
  }
}

execFileSync(process.execPath, [join(kit, 'tools', 'vendor.mjs'), shell], { stdio: 'inherit' });

// Match the Android vendor without requiring the shell to have its own Git folder.
const source = join(kit, 'android', 'kit');
const target = join(android, 'kit');
const skipped = new Set(['build', '.gradle', '.kotlin', '.cxx']);
const versionFile = join(source, 'src/main/kotlin/com/midknightltd/hybridkit/Kit.kt');
const version = /VERSION\s*=\s*"([^"]+)"/.exec(readFileSync(versionFile, 'utf8'))?.[1];
if (!version) throw new Error(`Could not read the Android kit version from ${versionFile}`);

const git = (...args) => execFileSync('git', ['-c', 'safe.directory=*', ...args], { cwd: kit, encoding: 'utf8' }).trim();
const commit = git('rev-parse', '--short', 'HEAD');
const dirty = git('status', '--porcelain', '--', 'android/kit');
if (existsSync(target)) rmSync(target, { recursive: true });
mkdirSync(android, { recursive: true });
cpSync(source, target, { recursive: true, filter: (path) => !relative(source, path).split(sep).some((part) => skipped.has(part)) });
writeFileSync(join(target, 'KIT_VERSION'), `${version} ${commit}${dirty ? '+changes' : ''}\n`);
console.log('android/kit/KIT_VERSION');
