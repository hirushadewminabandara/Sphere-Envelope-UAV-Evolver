// Render one MATLAB-generated run report to PDF.
// Usage: node export_report_pdf.js <run-directory>
const { chromium } = require('playwright-core');
const { pathToFileURL } = require('url');
const fs = require('fs');
const path = require('path');

const runDir = path.resolve(process.argv[2] || '');
const src = path.join(runDir, 'report.html');
const out = path.join(runDir, 'report.pdf');
if (!process.argv[2] || !fs.existsSync(src)) {
  console.error(`Run report not found: ${src}`);
  process.exit(2);
}
const candidates = [
  process.env.BROWSER,
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
].filter(Boolean);
const executablePath = candidates.find((p) => fs.existsSync(p));
if (!executablePath) {
  console.error('No Chrome/Edge executable found. Set BROWSER to its full path.');
  process.exit(3);
}

(async () => {
  const browser = await chromium.launch({ executablePath });
  try {
    const page = await browser.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e)));
    await page.goto(pathToFileURL(src).href, { waitUntil: 'load' });
    await page.waitForFunction(() => [...document.images].every((i) => i.complete), null, { timeout: 30000 });
    await page.pdf({
      path: out, format: 'A4', printBackground: true,
      margin: { top: '12mm', right: '10mm', bottom: '14mm', left: '10mm' },
      displayHeaderFooter: true, headerTemplate: '<div></div>',
      footerTemplate: '<div style="width:100%;font-size:8px;color:#888;text-align:center;font-family:sans-serif"><span class="pageNumber"></span> / <span class="totalPages"></span></div>',
    });
    if (errors.length) throw new Error(errors.join('\n'));
    console.log(`PDF ${out} (${fs.statSync(out).size} bytes)`);
  } finally {
    await browser.close();
  }
})().catch((e) => { console.error(e.message); process.exit(1); });
