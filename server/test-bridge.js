'use strict';
// Integration test: drives the real server + real MATLAB through
// start -> pause -> resume -> stop -> downloads, then the "MATLAB unreachable" path.
// Usage: node test-bridge.js   (takes ~1-2 min, needs MATLAB)
const { spawn } = require('child_process');
const assert = require('assert');
const path = require('path');

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function startServer(port, env = {}) {
  const proc = spawn(process.execPath, [path.join(__dirname, 'server.js')], { env: { ...process.env, PORT: String(port), ...env } });
  return new Promise((resolve) => proc.stdout.on('data', (d) => { if (String(d).includes('UI:')) resolve(proc); }));
}

async function call(port, method, url, body) {
  const r = await fetch(`http://127.0.0.1:${port}${url}`, { method, headers: { 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) });
  return { status: r.status, body: r.headers.get('content-type')?.includes('json') ? await r.json() : await r.text() };
}

async function waitFor(fn, timeoutMs, label) {
  const t0 = Date.now();
  for (;;) {
    const v = await fn();
    if (v) return v;
    if (Date.now() - t0 > timeoutMs) throw new Error(`timeout waiting for ${label}`);
    await sleep(300);
  }
}

(async () => {
  const port = 18081;
  const srv = await startServer(port);
  try {
    const cfg = { ea: { popSize: 20, generations: 200, liveDelayMs: 100 }, stealth: { validateBest: false } };
    const start = await call(port, 'POST', '/api/runs', { config: cfg, name: 'bridge test' });
    assert.strictEqual(start.status, 201, JSON.stringify(start.body));
    const { id } = start.body;
    assert.strictEqual((await call(port, 'POST', '/api/runs', { config: cfg })).status, 409, 'second run must be rejected');
    const prog = async () => (await call(port, 'GET', `/api/runs/${id}/progress`)).body.length;
    await waitFor(async () => (await prog()) >= 10, 120000, 'first generations');

    await call(port, 'POST', `/api/runs/${id}/control`, { action: 'pause' });
    await waitFor(async () => (await call(port, 'GET', `/api/runs/${id}`)).body.state.status === 'paused', 10000, 'paused');
    const n1 = await prog(); await sleep(2000); const n2 = await prog();
    assert.strictEqual(n1, n2, 'no progress while paused');

    await call(port, 'POST', `/api/runs/${id}/control`, { action: 'resume' });
    await waitFor(async () => (await prog()) > n2 + 5, 10000, 'progress after resume');

    await call(port, 'POST', `/api/runs/${id}/control`, { action: 'stop' });
    const st = await waitFor(async () => {
      const s = (await call(port, 'GET', `/api/runs/${id}`)).body.state;
      return ['stopped', 'completed', 'error'].includes(s.status) && s;
    }, 90000, 'stopped');
    assert.strictEqual(st.status, 'stopped', JSON.stringify(st));
    await waitFor(async () => !(await call(port, 'GET', '/api/health')).body.active, 120000, 'process exit');

    for (const f of ['result.json', 'result.mat', 'history.csv', 'best_genome.csv', 'report.html', 'report.pdf', 'convergence.png', 'best_design.png']) {
      assert.strictEqual((await call(port, 'GET', `/api/runs/${id}/files/${f}`)).status, 200, f);
    }
    assert.strictEqual((await call(port, 'GET', `/api/runs/${id}/files/..%2Fjob.json`)).status, 404, 'traversal blocked');
    assert.strictEqual((await call(port, 'GET', '/api/runs/../config')).status, 404);
    console.log(`run ${id}: start/pause/resume/stop/downloads OK`);
  } finally { srv.kill(); }

  const bad = await startServer(port + 1, { MATLAB_EXE: 'C:\\nope\\matlab.exe' });
  try {
    const h = (await call(port + 1, 'GET', '/api/health')).body;
    assert.strictEqual(h.matlabFound, false);
    const r = await call(port + 1, 'POST', '/api/runs', { config: {} });
    assert.strictEqual(r.status, 503);
    assert.match(r.body.error, /MATLAB executable not found/);
    console.log('unreachable-MATLAB path OK');
  } finally { bad.kill(); }
  console.log('test-bridge: ALL TESTS PASSED');
})().catch((e) => { console.error('FAIL:', e.message); process.exit(1); });
