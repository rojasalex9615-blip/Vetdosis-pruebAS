// The static host limits individual assets. Verify the signed APK after assembly.
export async function downloadApk(app, request, progress) {
  const partSize = 12 * 1024 * 1024;
  const bytes = new Uint8Array(app.size);
  progress(0);
  for (let offset = 0; offset < app.size; offset += partSize) {
    const response = await request('/android/' + app.sha256 + '/' + offset + '.bin');
    if (!response.ok) throw Error('download');
    const part = new Uint8Array(await response.arrayBuffer());
    if (part.length !== Math.min(partSize, app.size - offset)) throw Error('length');
    bytes.set(part, offset);
    progress(Math.floor(100 * (offset + part.length) / app.size));
  }
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
  if (Array.from(hash, n => n.toString(16).padStart(2, '0')).join('') !== app.sha256) {
    throw Error('checksum');
  }
  return new Blob([bytes], {type:'application/vnd.android.package-archive'});
}
