import {createReadStream} from 'node:fs';
import {writeFile, mkdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {basename} from 'node:path';

const source = process.argv[2];
const name = source && basename(source);
const release = /^Carrot-Stride-(\d+\.\d+\.\d+)\.apk$/.exec(name ?? '');
if (!release) throw Error('Pass a verified, versioned Carrot Stride APK');
const directory = new URL('./public/apk/', import.meta.url);
await mkdir(directory, {recursive: true});
const parts = [];
const hash = createHash('sha256');
let size = 0;
for await (const chunk of createReadStream(source, {highWaterMark: 20 * 1024 * 1024})) {
  const part = 'v' + release[1].replaceAll('.', '-') + '-' + String(parts.length).padStart(3, '0') + '.bin';
  await writeFile(new URL(part, directory), chunk);
  hash.update(chunk);
  size += chunk.length;
  parts.push('/apk/' + part);
}
if (!parts.length) throw Error('APK was empty');
const info = {name, size, parts, sha256: hash.digest('hex')};
const manifest = new URL('./apk-manifest.mjs', import.meta.url);
let previous = [];
try {
  const {default: existing} = await import(manifest);
  previous = Array.isArray(existing) ? existing : [existing];
} catch (error) {
  if (error.code !== 'ERR_MODULE_NOT_FOUND') throw error;
}
const releases = [info, ...previous.filter(apk => apk.name !== name)];
await writeFile(manifest, 'export default ' + JSON.stringify(releases) + ';\n');
console.log(info);
