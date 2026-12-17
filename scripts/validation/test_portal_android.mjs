import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {downloadApk} from '../../site/src/download.mjs';
const apps = JSON.parse(await readFile(new URL('../../site/src/android.json', import.meta.url)));
const read = async url => new Response(await readFile(process.argv[2] + url));
for (const app of apps) {
  test('APK ' + app.abi + ' reconstruida y verificada', async () => {
    const values = [];
    const blob = await downloadApk(app, read, n => values.push(n));
    assert.equal(blob.size, app.size);
    assert.equal(blob.type, 'application/vnd.android.package-archive');
    assert.equal(values.at(-1), 100);
    assert.deepEqual(new Uint8Array(await blob.slice(0,2).arrayBuffer()), new Uint8Array([80,75]));
  });
}
test('Rechaza errores, respuestas truncadas y cambios de contenido', async () => {
  const check = request => downloadApk({...apps[0], size: 4}, request, () => {});
  await assert.rejects(check(async () => new Response(null,{status:403})), /download/);
  await assert.rejects(check(async () => new Response('abc')), /length/);
  await assert.rejects(check(async () => new Response('abcd')), /checksum/);
});
