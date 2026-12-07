const { chromium } = require('../server/node_modules/playwright-core');
(async()=>{
 const browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',args:['--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 const page=await browser.newPage({viewport:{width:1600,height:1000}});
 page.on('console',m=>console.log('CONSOLE',m.type(),m.text()));
 page.on('pageerror',e=>console.log('PAGEERROR',e.stack||String(e)));
 page.on('requestfailed',r=>console.log('REQFAIL',r.url(),r.failure()));
 await page.goto('http://127.0.0.1:8080/',{waitUntil:'networkidle'});
 await page.waitForTimeout(3000);
 console.log('STATE',await page.evaluate(()=>({url:location.href,banner:document.getElementById('banner')?.textContent,freq:document.getElementById('in_stealth_frequency_GHz')?.value,bp:document.getElementById('bpCount')?.textContent,matlab:document.getElementById('matlabPill')?.textContent,scripts:[...document.scripts].map(s=>s.src)})));
 await page.screenshot({path:'verification/debug-ui.png',fullPage:false});
 await browser.close();
})().catch(e=>{console.error(e);process.exit(1)});
