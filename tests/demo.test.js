'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const html = fs.readFileSync(path.join(__dirname, '../demo/index.html'), 'utf8');
const data = JSON.parse(html.match(/<script id="data" type="application\/json">([\s\S]+?)<\/script>/)[1]);
test('Cinco casos completos y resolubles', () => {
  assert.deepEqual(data.map(x => x.area), ['DNS','DHCP','Permisos','GPO','Grupos']);
  for (const x of data) {
    assert.equal(new Set(x.choices).size, 3);
    assert.ok(Number.isInteger(x.right) && x.choices[x.right]);
    assert.ok(x.title && x.detail && x.trace.length >= 3 && x.why && x.verify);
  }
});
test('Archivo local sin dependencias externas', () => {
  assert.doesNotMatch(html, /\b(?:fetch|XMLHttpRequest|WebSocket|eval)\b|<script\s+src=|https?:\/\//i);
  const js = html.match(/<script>([\s\S]+?)<\/script>/)[1];
  new (require('node:vm').Script)(js);
});
