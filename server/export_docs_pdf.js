// Render every blueprint HTML doc to a print-ready PDF (A4, backgrounds on).
// Usage: node export_docs_pdf.js
const { chromium } = require('playwright-core');
const { pathToFileURL } = require('url');
const fs = require('fs');
const path = require('path');

const docsDir = path.resolve(__dirname, '..', 'blueprints', 'docs');
const pages = fs
  .readdirSync(docsDir)
  .filter((f) => f.endsWith('.html'))
  .sort();

(async () => {
  const browser = await chromium.launch({
    executablePath: 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  });
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));

  for (const file of pages) {
    const src = path.join(docsDir, file);
    const out = src.replace(/\.html$/, '.pdf');
    await page.goto(pathToFileURL(src).href, { waitUntil: 'load' });
    await page.waitForTimeout(400);
    await page.pdf({
      path: out,
      format: 'A4',
      printBackground: true,
      margin: { top: '14mm', right: '12mm', bottom: '14mm', left: '12mm' },
      displayHeaderFooter: true,
      headerTemplate: '<div></div>',
      footerTemplate:
        '<div style="width:100%;font-size:8px;color:#888;text-align:center;font-family:sans-serif">' +
        '<span class="pageNumber"></span> / <span class="totalPages"></span></div>',
    });
    const kb = (fs.statSync(out).size / 1024).toFixed(0);
    console.log(`pdf ${file} -> ${path.basename(out)} (${kb} KB)`);
  }

  console.log('page errors:', errors.length ? errors.join('\n') : 'none');
  await browser.close();
})();
