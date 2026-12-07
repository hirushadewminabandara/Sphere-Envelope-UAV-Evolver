const { chromium } = require('playwright-core');
const { pathToFileURL } = require('url');
const path = require('path');
const target = process.argv[2];
const out = process.argv[3];
(async () => {
  const b = await chromium.launch({ executablePath: 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe' });
  const p = await b.newPage({ viewport: { width: 1100, height: 1400 } });
  const errs = [];
  p.on('pageerror', (e) => errs.push(String(e)));
  p.on('console', (m) => m.type() === 'error' && errs.push(m.text()));
  await p.goto(pathToFileURL(path.resolve(target)).href);
  await p.waitForTimeout(1200);
  await p.screenshot({ path: path.resolve(out), fullPage: true });
  console.log('errors:', errs.length ? errs.join('\n') : 'none');
  await b.close();
})();
