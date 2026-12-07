'use strict';
// Lightweight UI smoke check for the stealth additions (server must be running).
const { chromium } = require('playwright-core');
const assert = require('assert');
const URL_ = `http://localhost:${process.env.PORT || 8080}`;
const BROWSER = process.env.BROWSER || 'C:/Program Files/Google/Chrome/Application/chrome.exe';
(async () => {
  const browser = await chromium.launch({ executablePath: BROWSER, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  try {
    await page.goto(URL_, { waitUntil: 'networkidle' });
    await page.waitForSelector('#in_stealth_frequency_GHz', { timeout: 15000 });
    await page.waitForFunction(() => document.getElementById('in_stealth_frequency_GHz').value === '3', null, { timeout: 15000 });
    assert.strictEqual(await page.inputValue('#in_stealth_frequency_GHz'), '3');
    assert.ok(await page.isChecked('#in_stealth_enabled'));
    assert.ok((await page.$$('#aspectBox input[data-aspect]:checked')).length >= 3, 'aspect angles preselected');
    assert.ok(await page.$('#chartRcsLive'), 'live RCS canvas');
    assert.ok(await page.$('#chartRcsBest'), 'best RCS canvas');
    await page.waitForFunction(() => document.getElementById('toolStatus').textContent.includes('Hertzon'), null, { timeout: 8000 });
    // A finished run from the API is inspectable: open the first one and check RCS rows.
    await page.click('[data-tab=runs]');
    await page.waitForSelector('#runsTable a[data-open]', { timeout: 15000 });
    await page.click('#runsTable a[data-open]');
    await page.waitForTimeout(1200);
    await page.click('[data-tab=best]');
    const rcsRows = await page.$$eval('#rcsTable tr', (r) => r.length);
    assert.ok(rcsRows > 1, `RCS table populated (rows=${rcsRows})`);
    assert.deepStrictEqual(errors, [], 'no browser errors');
    console.log('ui-stealth: PASS', { rcsRows });
  } finally { await browser.close(); }
})().catch((e) => { console.error('FAIL:', e.message); process.exit(1); });
