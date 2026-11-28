'use strict';
// Optional browser E2E test (needs the server running on PORT and `npm i --no-save playwright-core`).
// Uses an installed Edge/Chrome (BROWSER env var overrides). Run: node test-ui.js
const { chromium } = require('playwright-core');
const assert = require('assert');

const URL_ = `http://localhost:${process.env.PORT || 8080}`;
const BROWSER = process.env.BROWSER || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const genOf = () => +((document.getElementById('genCounter').textContent.match(/gen (\d+)/) || [0, 0])[1]);

(async () => {
  const browser = await chromium.launch({ executablePath: BROWSER, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  try {
    await page.goto(URL_);
    await page.waitForSelector('#in_ea_popSize');

    // client-side validation blocks bad rates
    await page.fill('#in_ea_mutationPct', '25');
    await page.click('#btnStart');
    assert.match(await page.textContent('#banner'), /sum to 100/);
    await page.fill('#in_ea_mutationPct', '20');

    // fast-mode run with a watchable delay
    await page.fill('#in_ea_liveDelayMs', '80');
    await page.check('#fastMode');
    await page.fill('#runName', 'ui e2e');
    await page.click('#btnStart');
    await page.waitForFunction((f) => eval(f)() >= 30, genOf.toString(), { timeout: 120000 });
    const logLines = await page.$$eval('#log div', (d) => d.filter((x) => x.textContent.startsWith('[gen')).length);
    assert.ok(logLines >= 20, `MATLAB console should stream live, got ${logLines} [gen] lines at gen >= 30`);

    // reload mid-run: charts/counter repopulate from the server, controls still work
    await page.reload();
    await page.waitForFunction((f) => eval(f)() >= 30, genOf.toString(), { timeout: 20000 });
    await page.click('#btnPause');
    await page.waitForFunction(() => document.getElementById('runPill').textContent.startsWith('paused'), null, { timeout: 15000 });
    const g1 = await page.textContent('#genCounter'); await page.waitForTimeout(1500);
    assert.strictEqual(await page.textContent('#genCounter'), g1, 'no progress while paused');
    await page.click('#btnResume');
    await page.waitForFunction(() => document.getElementById('runPill').textContent.startsWith('completed'), null, { timeout: 120000 });

    // post-run inspection populated
    await page.click('[data-tab=best]');
    await page.waitForFunction(() => document.querySelectorAll('#perfTable tr').length > 5 && document.querySelectorAll('#exports a').length > 10, null, { timeout: 10000 });
    assert.deepStrictEqual(errors, [], 'no browser errors');
    console.log(`test-ui: ALL TESTS PASSED (${logLines} live log lines at gen 30)`);
  } finally { await browser.close(); }
})().catch((e) => { console.error('FAIL:', e.message); process.exit(1); });
