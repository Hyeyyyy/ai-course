import { cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// flutter build web --release --dart-define=GEMMA_URL=/api/gemma
// node week15/hosting/build-site.mjs <Sites checkout>
const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(process.argv[2]);
const flutter = path.resolve(here, '../med_helper');
const config = JSON.parse(readFileSync(path.join(site, '.openai/hosting.json'), 'utf8'));
mkdirSync(path.join(site, 'dist/server'), { recursive: true });
mkdirSync(path.join(site, 'dist/.openai'), { recursive: true });
cpSync(path.join(flutter, 'build/web'), path.join(site, 'dist/client'), { recursive: true });
cpSync(path.join(here, 'worker.mjs'), path.join(site, 'dist/server/index.js'));
cpSync(path.join(here, 'worker.mjs'), path.join(site, 'worker.mjs'));
for (const part of ['lib', 'web', 'test', 'pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml']) {
  cpSync(path.join(flutter, part), path.join(site, 'flutter-app', part), { recursive: true });
}
writeFileSync(path.join(site, 'package.json'), JSON.stringify({ private: true, type: 'module' }) + '\n');
writeFileSync(path.join(site, '.gitignore'), 'dist/\nflutter-app/build/\nflutter-app/.dart_tool/\n');
writeFileSync(path.join(site, 'dist/.openai/hosting.json'), JSON.stringify(config, null, 2) + '\n');
console.log('Prepared Flutter assets, fixed-endpoint Worker, and source snapshot.');
