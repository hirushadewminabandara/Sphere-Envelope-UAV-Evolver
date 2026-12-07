'use strict';
// Browser E2E test for the Historical blueprints tab. Needs the server running
// and `npm i --no-save playwright-core` (uses the installed Edge/Chrome).
// Run: node test-ui-blueprints.js
const { chromium } = require('playwright-core');
const assert = require('assert');
const path = require('path');

const URL_ = `http://localhost:${process.env.PORT || 8080}`;
const BROWSER = process.env.BROWSER || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const shot = path.join(__dirname, '..', 'blueprints', 'ui_blueprints.png');

(async () => {
  const browser = await chromium.launch({ executablePath: BROWSER, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  try {
    await page.goto(URL_);
    await page.waitForSelector('#in_ea_popSize');
    await page.click('.tab[data-tab="blueprints"]');
    await page.waitForSelector('#bpList .bp-item');

    const n = await page.$$eval('#bpList .bp-item', (els) => els.length);
    assert.equal(n, 7, `expected 7 blueprints, got ${n}`);
    assert.match(await page.textContent('#bpTitle'), /P-38/, 'first blueprint should be the P-38');

    const seeds = await page.$$eval('#bpList input[data-bpseed]', (els) => els.filter((e) => e.checked).map((e) => e.dataset.bpseed));
    assert.equal(seeds.length, 7, `default seed selection should be all 7, got ${seeds}`);
    assert.ok(await page.$('#view3dBp canvas'), '3D viewer canvas missing');
    await page.waitForFunction(() => document.querySelector('#bpMeshInfo').textContent.includes('triangles'), null, { timeout: 20000 });

    await page.click('#bpList [data-bp="spitfire"]');
    await page.waitForFunction(() => document.getElementById('bpTitle').textContent.includes('Spitfire'));
    assert.ok((await page.$$eval('#bpSpec tr', (r) => r.length)) > 10, 'published spec table too short');
    assert.ok((await page.$$eval('#bpGenome tr', (r) => r.length)) > 13, 'genome table too short');
    assert.ok((await page.$$eval('#bpMass tr', (r) => r.length)) > 4, 'mass breakdown missing');
    console.log('RCS note:', (await page.textContent('#bpRcsNote')).trim());

    // Seed selection: list checkboxes, All/None, and the detail checkbox stay in sync.
    await page.click('#btnBpNone');
    assert.equal(await page.$$eval('#bpList input[data-bpseed]:checked', (e) => e.length), 0, 'None did not clear seeds');
    await page.click('#btnBpAll');
    assert.equal(await page.$$eval('#bpList input[data-bpseed]:checked', (e) => e.length), 7, 'All did not select seeds');
    await page.uncheck('#bpList input[data-bpseed="p38"]');
    assert.ok(!(await page.$$eval('#bpList input[data-bpseed]:checked', (e) => e.map((x) => x.dataset.bpseed))).includes('p38'));
    await page.click('#bpList [data-bp="p38"]');
    assert.equal(await page.isChecked('#bpInclude'), false, 'detail checkbox should mirror the list');
    await page.check('#bpInclude');
    assert.equal(await page.isChecked('#bpList input[data-bpseed="p38"]'), true, 'list checkbox did not follow the detail checkbox');

    // Images and downloads are served by the blueprint asset endpoint.
    await page.locator('#bpImages').scrollIntoViewIfNeeded();
    await page.waitForFunction(() => [...document.querySelectorAll('#bpImages img')].every((i) => i.complete), null, { timeout: 20000 });
    const imgs = await page.$$eval('#bpImages img', (els) => els.map((i) => ({ src: i.getAttribute('src'), w: i.naturalWidth })));
    assert.ok(imgs.length === 2 && imgs.every((i) => i.w > 100), `drawing/render did not load: ${JSON.stringify(imgs)}`);
    assert.ok((await page.$$eval('#bpImages a[download]', (a) => a.length)) === 3, 'STL/spec download links missing');

    // Blueprint genomes are airship-only: the checkboxes must disable for fixed-wing.
    await page.selectOption('#vehicleModel', 'fixedwing');
    assert.ok(await page.$eval('#bpInclude', (e) => e.disabled), 'seed checkbox should disable for fixed-wing');
    assert.ok(await page.$eval('#bpList input[data-bpseed]', (e) => e.disabled), 'list seed checkboxes should disable for fixed-wing');
    await page.selectOption('#vehicleModel', 'airship');

    // The RCS mesh toggle swaps the STL the viewer loads.
    await page.click('#bpList [data-bp="b17"]');
    await page.check('#bpRcsMesh');
    await page.waitForFunction(() => document.querySelector('#bpMeshInfo').textContent.includes('Hertzon'), null, { timeout: 20000 });

    await page.waitForTimeout(1200);
    await page.screenshot({ path: shot });
    if (errors.length) throw new Error(`page errors:\n${errors.join('\n')}`);
    console.log(`blueprint UI OK; screenshot ${shot}`);
    await browser.close();
  } catch (e) {
    await page.screenshot({ path: shot }).catch(() => {});
    await browser.close();
    console.error(e);
    process.exit(1);
  }
})();
