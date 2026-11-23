import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, lstatSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const shell = fileURLToPath(new URL('../', import.meta.url));
const parent = resolve(shell, '..');
const sibling = join(parent, 'hybrid-kit');
const override = process.env.HYBRID_KIT ? resolve(process.env.HYBRID_KIT) : undefined;
const kit = [override, parent, sibling].find((folder) =>
  folder && statSync(join(folder, 'tools', 'vendor.mjs'), { throwIfNoEntry: false })?.isFile());
if (!kit) {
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
