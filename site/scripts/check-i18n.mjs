import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const routes = [
  ["index.html", "es-MX", "/", "/en/"],
  ["en/index.html", "en", "/", "/en/"],
  ["mapa/index.html", "es-MX", "/mapa/", "/en/mapa/"],
  ["en/mapa/index.html", "en", "/mapa/", "/en/mapa/"],
];
const pages = routes.map(([file, locale, es, en]) => {
  const html = readFileSync(new URL("../dist/" + file, import.meta.url), "utf8");
  assert.ok(html.includes('<html lang="' + locale + '"'), file + ": locale");
  for (const [lang, path] of [["es-MX", es], ["en", en]]) {
    assert.ok(html.includes('hreflang="' + lang + '" href="https://vetdosis-pro.pages.dev' + path + '"'), file + ": alternate " + lang);
    assert.ok(html.includes('href="' + path + '" lang="' + lang + '" hreflang="' + lang + '"'), file + ": language navigation " + lang);
  }
  const current = html.match(/<a[^>]*aria-current="page"[^>]*>/g) ?? [];
  assert.equal(current.length, 1, file + ": one active locale");
  assert.ok(current[0].includes('lang="' + locale + '"'), file + ": active locale");
  return html;
});
const [es, en, esMap, enMap] = pages;
assert.ok(es.includes("Tu espacio veterinario."));
assert.ok(en.includes("Your veterinary workspace."));
assert.ok(es.includes('/app/?acceso=ingresar'));
assert.ok(es.includes('/app/?acceso=registro'));
assert.ok(en.includes('/app/?acceso=ingresar&lang=en') || en.includes('/app/?acceso=ingresar&#38;lang=en'));
assert.ok(en.includes('/app/?acceso=registro&lang=en') || en.includes('/app/?acceso=registro&#38;lang=en'));
assert.deepEqual(es.match(/\$[0-9,]+/g), en.match(/\$[0-9,]+/g), "Keep MXN prices in sync");
assert.deepEqual(es.match(/data-abi="[^"]+"/g), en.match(/data-abi="[^"]+"/g), "Keep Android options in sync");
assert.ok(esMap.includes("41 secciones") && esMap.includes("11 grupos"));
assert.ok(enMap.includes("41 sections") && enMap.includes("11 groups"));
console.log("ES/EN: four routes, locale navigation, alternate metadata, access links, price parity, Android options and map counts verified.");
