'use strict';
// Comprobación opcional del simulador con Microsoft Edge y playwright-core.
const {chromium} = require('playwright-core');
const {pathToFileURL} = require('node:url');
const path = require('node:path');
const assert = require('node:assert/strict');
const test = require('node:test');

for (const [width, height] of [[1280,920], [390,844]]) {
  test('Resolver las cinco incidencias a ' + width + ' px', async () => {
    const browser = await chromium.launch({channel: 'msedge'});
    try {
      const page = await browser.newPage({viewport: {width, height}});
      const errors = [], requests = [];
      page.on('pageerror', e => errors.push(e.message));
      page.on('request', r => requests.push(r.url()));
      const url = pathToFileURL(path.resolve(__dirname, '../demo/index.html')).href;
      await page.goto(url);
      const cases = JSON.parse(await page.locator('#data').textContent());
      await page.screenshot({path: 'evidence/demo-' + width + '.png', fullPage:true});
      for (const [index, item] of cases.entries()) {
        assert.equal(await page.locator('#subject').innerText(), item.title);
        for (let n=0; n<3; n++) {
          if (n === item.right) continue;
          await page.locator('.answer').nth(n).click();
          assert.match(await page.locator('#feedback').innerText(), /Revisa/);
          assert.equal(await page.locator('.solved').count(), index);
        }
        await page.locator('.answer').nth(item.right).click();
        assert.equal(await page.locator('.solved').count(), index+1);
        assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
        if (index + 1 < cases.length) await page.locator('.next').click();
      }
      assert.match(await page.locator('#feedback').innerText(), /completada/);
      await page.locator('.ticket').nth(1).click();
      assert.equal(await page.locator('.hit').count(), 1);
      await page.locator('#reset').click();
      assert.match(await page.locator('#count').innerText(), /0 de 5/);
      assert.deepEqual(errors, []);
      assert.deepEqual(requests, [url]);
    } finally { await browser.close(); }
  });
}
