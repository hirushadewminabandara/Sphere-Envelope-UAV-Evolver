'use strict';
// Local web bridge: serves the UI, launches `matlab -batch uav_bridge_run(runDir)`
// per run and relays the per-run file protocol (see README "Bridge") over SSE.
// All computation happens in MATLAB; this process only moves files and bytes.
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawn, execFileSync, execFile } = require('child_process');
const { promisify } = require('util');
const execFileAsync = promisify(execFile);

const ROOT = path.resolve(__dirname, '..');
const WEB = path.join(ROOT, 'web');
const RUNS = path.join(ROOT, 'runs');
const MATLAB_DIR = path.join(ROOT, 'matlab');
const MISSIONS = path.join(ROOT, 'missions');
const UPLOADS = path.join(ROOT, 'uploads');
const BLUEPRINTS = path.join(ROOT, 'blueprints');
const THREE = path.join(__dirname, 'node_modules', 'three');
const PORT = Number(process.env.PORT) || 8080;
const HOST = '127.0.0.1';
const MAX_BODY = 48 * 1024 * 1024;   // blueprint uploads (base64)
const POLL_MS = 200;
const STALE_S = 20;          // heartbeat older than this => MATLAB is gone
const STOP_KILL_MS = 120000; // force-kill if MATLAB ignores stop this long
const LIVE = ['launching', 'starting', 'running', 'paused', 'exporting'];
const FILES = {
  'result.json': 'application/json', 'job.json': 'application/json',
  'progress.jsonl': 'text/plain', 'log.txt': 'text/plain', 'result.mat': 'application/octet-stream',
  'history.csv': 'text/csv', 'best_genome.csv': 'text/csv', 'performance.csv': 'text/csv',
  'final_population.csv': 'text/csv', 'convergence.png': 'image/png', 'diversity.png': 'image/png',
  'best_design.png': 'image/png', 'performance.png': 'image/png', 'report.html': 'text/html', 'report.pdf': 'application/pdf',
  'rcs.png': 'image/png', 'rcs_heatmap.png': 'image/png',
};
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml' };
// Assets a blueprint page may request. The whitelist is the path-traversal guard:
// the request name is never used as a path unless it appears here.
const BP_ASSETS = {
  'model.stl': 'model/stl', 'model_rcs.stl': 'model/stl',
  'render.png': 'image/png', 'drawing.png': 'image/png', 'spec.json': 'application/json',
};

fs.mkdirSync(RUNS, { recursive: true });
fs.mkdirSync(UPLOADS, { recursive: true });

// Number of blueprint seeds in the shipped catalogue (locked spec: exactly 100).
let _catalogLen = null;
function catalogLength() {
  if (_catalogLen === null) {
    try { _catalogLen = JSON.parse(fs.readFileSync(path.join(BLUEPRINTS, 'catalog.json'), 'utf8')).length; }
    catch { _catalogLen = 100; } // catalogue unreadable: fall back to the locked count
  }
  return _catalogLen;
}

// ---------- helpers ---------------------------------------------------------
function findMatlab() {
  if (process.env.MATLAB_EXE) return { exe: process.env.MATLAB_EXE, found: fs.existsSync(process.env.MATLAB_EXE) };
  try {
    const p = execFileSync(process.platform === 'win32' ? 'where' : 'which', ['matlab'], { encoding: 'utf8' }).split(/\r?\n/)[0].trim();
    if (p) return { exe: p, found: true };
  } catch { /* not on PATH */ }
  const base = 'C:\\Program Files\\MATLAB';
  if (fs.existsSync(base)) {
    const rel = fs.readdirSync(base).filter((d) => /^R\d{4}[ab]$/.test(d)).sort().reverse();
    for (const r of rel) {
      const exe = path.join(base, r, 'bin', 'matlab.exe');
      if (fs.existsSync(exe)) return { exe, found: true };
    }
  }
  return { exe: 'matlab', found: false };
}
const MATLAB = findMatlab();

function toolStatus() {
  const exe = (p) => { try { return fs.existsSync(p); } catch { return false; } };
  const la = process.env.LOCALAPPDATA || '';
  const pf = process.env.ProgramFiles || 'C:\\Program Files';
  const onPath = (name) => { try { return execFileSync(process.platform === 'win32' ? 'where' : 'which', [name], { encoding: 'utf8' }).trim().split(/\r?\n/)[0]; } catch { return ''; } };
  const tool = (name, paths, mcp) => {
    const found = paths.find(exe) || onPath(name);
    return { name, found: !!found, path: found || '', mcp };
  };
  return [
    tool('Hertzon (RCS)', [path.join(la, 'Programs', 'Hertzon', '.venv', 'Scripts', 'hertzon-cli.exe'), path.join(pf, 'Hertzon', '.venv', 'Scripts', 'hertzon-cli.exe')], 'Hertzon MCP'),
    tool('OpenVSP', ['C:\\OpenVSP\\vsp.exe'], 'openvsp-mcp'),
    tool('SU2', ['C:\\SU2\\bin\\SU2_CFD.exe'], 'su2-mcp'),
    tool('OpenFOAM', ['C:\\OpenFOAM\\bin\\foamRun', 'C:\\blueCFD-Core\\msys64\\usr\\bin\\foamRun'], 'Foam-Agent MCP'),
    tool('XFOIL', ['C:\\XFOIL\\xfoil.exe'], 'xfoil-mcp'),
    tool('JSBSim', ['C:\\JSBSim\\JSBSim.exe'], 'jsbsim-mcp'),
    tool('ANSYS Student', [path.join(pf, 'ANSYS Inc')], 'ansys-fluent-mcp'),
    tool('Abaqus Student', ['C:\\SIMULIA\\Abaqus\\Commands'], 'not supported (student 6.14)'),
    tool('Dakota', ['C:\\Dakota\\7.0.0\\bin\\dakota.exe', 'C:\\Dakota\\bin\\dakota.exe'], 'none (file interface)'),
  ];
}

const readJson = (file) => { try { return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '')); } catch { return null; } };
const writeJson = (file, obj) => fs.writeFileSync(file, JSON.stringify(obj, null, 1));
const validId = (id) => /^r\d{8}-\d{6}-[a-f0-9]{4}$/.test(id);
const runDir = (id) => path.join(RUNS, id);
const mq = (s) => s.replace(/'/g, "''"); // MATLAB single-quote escaping

function send(res, code, body, type = 'application/json') {
  res.writeHead(code, { 'Content-Type': type, 'Cache-Control': 'no-store' });
  res.end(type === 'application/json' ? JSON.stringify(body) : body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0; const chunks = [];
    req.on('data', (c) => { size += c.length; if (size > MAX_BODY) { reject(new Error('Request body too large')); req.destroy(); } else chunks.push(c); });
    req.on('end', () => { try { resolve(chunks.length ? JSON.parse(Buffer.concat(chunks).toString('utf8')) : {}); } catch { reject(new Error('Invalid JSON body')); } });
    req.on('error', reject);
  });
}

// Derived status: a "live" state with a stale heartbeat and no owning process is aborted.
function runStatus(id) {
  const st = readJson(path.join(runDir(id), 'state.json')) || { status: 'unknown' };
  const err = readJson(path.join(runDir(id), 'error.json'));
  if (err && st.status !== 'error') { st.status = 'error'; st.message = err.message; }
  const age = Date.now() / 1000 - (st.heartbeat || 0);
  const owned = active && active.id === id && active.proc; // re-attached runs (no handle) must still go stale
  if (LIVE.includes(st.status) && !owned && age > (st.status === 'exporting' ? 3 * STALE_S : STALE_S)) {
    st.status = 'aborted';
    st.message = 'MATLAB stopped without finishing' + (fs.existsSync(path.join(runDir(id), 'checkpoint.mat')) ? ' (resumable from checkpoint)' : '');
  }
  st.resumable = fs.existsSync(path.join(runDir(id), 'checkpoint.mat'));
  return st;
}

// ---------- SSE -------------------------------------------------------------
const clients = new Set();
function broadcast(event, data) {
  const msg = `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`;
  for (const res of clients) res.write(msg);
}
setInterval(() => { for (const res of clients) res.write(': ping\n\n'); }, 15000);

// ---------- active run management -------------------------------------------
let active = null; // { id, proc, prog, log, lastStatus, timer, killTimer, finishing }

function launch(id, resume) {
  const dir = runDir(id);
  if (!MATLAB.found) throw new Error(`MATLAB executable not found (${MATLAB.exe}). Set MATLAB_EXE.`);
  writeJson(path.join(dir, 'control.json'), { command: 'run' });
  writeJson(path.join(dir, 'state.json'), { status: 'launching', gen: 0, heartbeat: Date.now() / 1000, message: 'Starting MATLAB (~25 s)...' });
  try { fs.unlinkSync(path.join(dir, 'error.json')); } catch { /* none */ }
  const cmd = `addpath('${mq(MATLAB_DIR)}'); uav_bridge_run('${mq(dir)}'${resume ? ', true' : ''})`;
  // MATLAB's stdout/stderr go straight to log.txt (not a pipe), so MATLAB never
  // blocks or dies if this server stops; the server tails the file instead.
  // detached: keeps the matlab.exe launcher out of Node's kill-on-exit job object.
  const logFile = path.join(dir, 'log.txt');
  const out = fs.openSync(logFile, 'a');
  const proc = spawn(MATLAB.exe, ['-batch', cmd], { cwd: MATLAB_DIR, windowsHide: true, detached: true, stdio: ['ignore', out, out] });
  fs.closeSync(out);
  active = newActive(id, proc, 0);
  attach(active);
  proc.on('error', (e) => finish(id, `Failed to start MATLAB: ${e.message}`));
  proc.on('exit', (code) => finish(id, code === 0 ? null : `MATLAB exited with code ${code}`));
  broadcast('status', { id, status: 'launching', message: 'Starting MATLAB (~25 s)...', reset: true });
}

function newActive(id, proc, progressOffset) {
  const size = (f) => { try { return fs.statSync(path.join(runDir(id), f)).size; } catch { return 0; } };
  return { id, proc, lastStatus: '',
    prog: { file: 'progress.jsonl', offset: progressOffset ?? size('progress.jsonl'), partial: '' },
    log: { file: 'log.txt', offset: size('log.txt'), partial: '' } };
}

// Returns complete new lines appended to a file since the last call (null if it shrank).
function tail(id, t) {
  const file = path.join(runDir(id), t.file);
  const size = fs.existsSync(file) ? fs.statSync(file).size : 0;
  if (size < t.offset) { t.offset = 0; t.partial = ''; return null; }
  if (size === t.offset) return [];
  const fd = fs.openSync(file, 'r');
  const buf = Buffer.alloc(size - t.offset);
  fs.readSync(fd, buf, 0, buf.length, t.offset);
  fs.closeSync(fd);
  t.offset = size;
  const lines = (t.partial + buf.toString('utf8')).split(/\r?\n/);
  t.partial = lines.pop(); // keep incomplete trailing line for next poll
  return lines.filter((l) => l.trim());
}

function attach(a) {
  a.timer = setInterval(() => poll(a), POLL_MS);
}

function poll(a) {
  try {
    const lines = tail(a.id, a.prog);
    if (lines === null) broadcast('reset', { id: a.id });
    const gens = (lines || []).flatMap((l) => { try { return [JSON.parse(l)]; } catch { return []; } });
    if (gens.length) broadcast('gens', { id: a.id, gens });
    const logLines = tail(a.id, a.log);
    if (logLines && logLines.length) broadcast('log', { id: a.id, lines: logLines });
  } catch { /* file busy; retry next tick */ }
  const st = runStatus(a.id);
  const key = `${st.status}|${st.message || ''}`;
  if (key !== a.lastStatus) { a.lastStatus = key; broadcast('status', { id: a.id, ...st }); }
  // Re-attached run (no process handle): detect the end from the files.
  if (!a.proc && (!LIVE.includes(st.status))) finish(a.id, null);
}

function finish(id, failure) {
  if (!active || active.id !== id || active.finishing) return;
  const a = active;
  a.finishing = true; // poll() below may call finish() again
  poll(a);
  clearInterval(a.timer);
  clearTimeout(a.killTimer);
  active = null;
  let st = runStatus(id);
  if (failure && !['error', 'completed', 'stopped'].includes(st.status)) {
    st = { ...st, status: 'error', message: `${failure}. See log.txt.` };
    writeJson(path.join(runDir(id), 'error.json'), { message: st.message });
  }
  broadcast('done', { id, ...st });
}

function killTree(pid) {
  try {
    if (process.platform === 'win32') execFileSync('taskkill', ['/T', '/F', '/PID', String(pid)]);
    else process.kill(pid, 'SIGKILL');
  } catch { /* already gone */ }
}

// On server start, re-attach to a run whose MATLAB is still alive (control is file-based).
for (const id of fs.readdirSync(RUNS).filter(validId)) {
  const st = runStatus(id);
  if (LIVE.includes(st.status) && !active) {
    active = newActive(id, null); // stream only new lines; clients load history via the API
    attach(active);
    console.log(`Re-attached to live run ${id}`);
  }
}

// ---------- API -------------------------------------------------------------
function listRuns() {
  return fs.readdirSync(RUNS).filter(validId).sort().reverse().map((id) => {
    const job = readJson(path.join(runDir(id), 'job.json')) || {};
    const res = readJson(path.join(runDir(id), 'result.json'));
    const st = runStatus(id);
    return { id, name: job.name || id, createdUtc: job.createdUtc, status: st.status, message: st.message, resumable: st.resumable,
      gen: st.gen, bestFitness: res ? res.bestFitness : null, generationsCompleted: res ? res.generationsCompleted : null };
  });
}

function readProgress(id) {
  const file = path.join(runDir(id), 'progress.jsonl');
  if (!fs.existsSync(file)) return [];
  return fs.readFileSync(file, 'utf8').split('\n').filter((l) => l.trim()).flatMap((l) => { try { return [JSON.parse(l)]; } catch { return []; } });
}

async function api(req, res, parts) {
  const [, , resource, id, sub, name] = parts; // ['', 'api', resource, id, sub, name]
  if (resource === 'health') {
    return send(res, 200, { ok: true, matlabExe: MATLAB.exe, matlabFound: MATLAB.found,
      tools: toolStatus(), active: active ? { id: active.id, ...runStatus(active.id) } : null });
  }
  if (resource === 'blueprint' && req.method === 'POST') {
    const body = await readBody(req);
    const name = String(body.name || 'blueprint').replace(/[^\w.() -]/g, '').slice(0, 100);
    const ext = (path.extname(name) || '.json').toLowerCase();
    if (!['.json', '.stl', '.step', '.stp', '.obj'].includes(ext)) return send(res, 400, { error: 'Blueprint must be .json, .stl, .step/.stp or .obj' });
    const buf = Buffer.from(String(body.data || ''), 'base64');
    if (!buf.length) return send(res, 400, { error: 'Empty blueprint upload' });
    if (buf.length > 24 * 1024 * 1024) return send(res, 413, { error: 'Blueprint larger than 24 MB' });
    const file = path.join(UPLOADS, `${Date.now()}-${crypto.randomBytes(3).toString('hex')}${ext}`);
    fs.writeFileSync(file, buf);
    return send(res, 201, { ok: true, path: file, name, bytes: buf.length });
  }
  if (resource === 'defaults') return send(res, 200, readJson(path.join(ROOT, 'config', 'defaults.json')));
  if (resource === 'missions') {
    const list = fs.existsSync(MISSIONS) ? fs.readdirSync(MISSIONS).filter((f) => /^[\w-]+\.json$/.test(f)).sort() : [];
    return send(res, 200, list.flatMap((f) => {
      const profile = readJson(path.join(MISSIONS, f));
      if (!profile || typeof profile.mission !== 'object') return [];
      return [{ id: f.replace(/\.json$/, ''), label: profile.label || f.replace(/\.json$/, '').replace(/_/g, ' '), vehicleModel: profile.vehicleModel || 'airship', note: profile._note || '', profile }];
    }));
  }
  if (resource === 'references') return send(res, 200, readJson(path.join(ROOT, 'config', 'reference_designs.json')) || { designs: [] });
  if (resource === 'blueprints') {
    if (req.method !== 'GET') return send(res, 405, { error: 'Method not allowed' });
    const catalog = path.join(BLUEPRINTS, 'catalog_encoded.json');
    if (!id) {
      if (!fs.existsSync(catalog)) return send(res, 404, { error: 'Blueprint catalog not built yet (run write_catalog_encoded in MATLAB)' });
      return send(res, 200, readJson(catalog) || { blueprints: [] });
    }
    if (!/^[a-z0-9_-]{1,32}$/i.test(id)) return send(res, 400, { error: 'Invalid blueprint id' });
    const dir = path.resolve(BLUEPRINTS, id);
    if (!dir.startsWith(BLUEPRINTS + path.sep) || !fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) return send(res, 404, { error: 'No such blueprint' });
    if (!sub) {
      const bp = (readJson(catalog)?.blueprints || []).find((b) => b.id === id);
      return bp ? send(res, 200, bp) : send(res, 404, { error: 'Blueprint is not in the catalog' });
    }
    if (sub === 'asset') {
      const asset = decodeURIComponent(name || '');
      if (!Object.prototype.hasOwnProperty.call(BP_ASSETS, asset)) return send(res, 404, { error: 'Asset not available' });
      const file = path.join(dir, asset);
      if (!fs.existsSync(file)) return send(res, 404, { error: `${asset} not produced yet` });
      res.writeHead(200, { 'Content-Type': BP_ASSETS[asset], 'Content-Disposition': `inline; filename="${id}_${asset}"`, 'Cache-Control': 'no-store' });
      return fs.createReadStream(file).pipe(res);
    }
    return send(res, 404, { error: 'Unknown endpoint' });
  }
  if (resource === 'events') {
    res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' });
    res.write(`event: hello\ndata: ${JSON.stringify({ active: active ? { id: active.id, ...runStatus(active.id) } : null, matlabFound: MATLAB.found })}\n\n`);
    clients.add(res);
    req.on('close', () => clients.delete(res));
    return undefined;
  }
  if (resource !== 'runs') return send(res, 404, { error: 'Unknown endpoint' });

  if (!id) {
    if (req.method === 'GET') return send(res, 200, listRuns());
    if (req.method !== 'POST') return send(res, 405, { error: 'Method not allowed' });
    if (active) return send(res, 409, { error: `Run ${active.id} is still active. Stop it first.` });
    const body = await readBody(req);
    if (!body || typeof body.config !== 'object' || Array.isArray(body.config)) return send(res, 400, { error: 'Body must be {config: {...}, name?: string}' });
    // Locked spec section 2: population 100 must be exactly the 100 blueprint
    // seeds, generation 0 fully history-seeded. A sub-100 selection is a hard
    // error unless the caller opts in with allowRandomFill (research ablations).
    const eaReq = body.config.ea || {};
    const popReq = Number(eaReq.popSize) || 100;
    if (popReq === 100 && body.config.allowRandomFill !== true) {
      const sb = Array.isArray(body.config.seedBlueprints) ? body.config.seedBlueprints : ['all'];
      const effSeeds = sb.includes('all') ? catalogLength() : sb.filter((s) => s !== 'all').length;
      if (effSeeds < 100) return send(res, 400, { error: `Locked spec: population 100 requires all 100 blueprint seeds (got ${effSeeds}). Select all 100 blueprints, or set allowRandomFill:true for research ablations.` });
    }
    if (!MATLAB.found) return send(res, 503, { error: `MATLAB executable not found (${MATLAB.exe}). Set MATLAB_EXE.` });
    const now = new Date();
    const stamp = now.toISOString().replace(/[-:]/g, '').replace('T', '-').slice(0, 15);
    const newId = `r${stamp}-${crypto.randomBytes(2).toString('hex')}`;
    const name = String(body.name || '').replace(/[^\w .,()[\]+-]/g, '').slice(0, 80) || newId;
    fs.mkdirSync(runDir(newId));
    writeJson(path.join(runDir(newId), 'job.json'), { name, createdUtc: now.toISOString(), config: body.config });
    try { launch(newId, false); } catch (e) { return send(res, 503, { error: e.message, id: newId }); }
    return send(res, 201, { id: newId });
  }

  if (!validId(id) || !fs.existsSync(runDir(id))) return send(res, 404, { error: 'No such run' });
  if (req.method === 'DELETE' && !sub) {
    if (active && active.id === id) return send(res, 409, { error: 'Run is still active. Stop it first.' });
    fs.rmSync(runDir(id), { recursive: true, force: true }); // id is regex-validated: cannot escape RUNS
    return send(res, 200, { ok: true });
  }
  if (!sub) {
    return send(res, 200, { id, job: readJson(path.join(runDir(id), 'job.json')), state: runStatus(id),
      result: readJson(path.join(runDir(id), 'result.json')) });
  }
  if (sub === 'progress') return send(res, 200, readProgress(id));
  if (sub === 'files') {
    if (!Object.prototype.hasOwnProperty.call(FILES, name)) return send(res, 404, { error: 'File not available' });
    let file = path.join(runDir(id), name);
    if (name === 'report.pdf' && !fs.existsSync(file)) {
      if (!fs.existsSync(path.join(runDir(id), 'report.html'))) return send(res, 404, { error: 'report.html not produced yet' });
      try {
        await execFileAsync(process.execPath, [path.join(__dirname, 'export_report_pdf.js'), runDir(id)], { timeout: 120000, windowsHide: true });
      } catch (e) {
        return send(res, 500, { error: `PDF export failed: ${e.message}` });
      }
    }
    if (!fs.existsSync(file)) return send(res, 404, { error: `${name} not produced yet` });
    const inline = new URL(req.url, 'http://x').searchParams.has('inline');
    res.writeHead(200, { 'Content-Type': FILES[name], 'Content-Disposition': `${inline ? 'inline' : 'attachment'}; filename="${id}_${name}"` });
    return fs.createReadStream(file).pipe(res);
  }
  if (sub === 'control' && req.method === 'POST') {
    const { action } = await readBody(req);
    const ctl = path.join(runDir(id), 'control.json');
    const isActive = active && active.id === id;
    if (action === 'resume' && !isActive) {
      if (active) return send(res, 409, { error: `Run ${active.id} is active.` });
      if (!fs.existsSync(path.join(runDir(id), 'checkpoint.mat'))) return send(res, 409, { error: 'Run has no checkpoint to resume from.' });
      try { launch(id, true); } catch (e) { return send(res, 503, { error: e.message }); }
      return send(res, 200, { ok: true, relaunched: true });
    }
    if (!isActive) return send(res, 409, { error: 'Run is not active.' });
    const command = { pause: 'pause', resume: 'run', stop: 'stop' }[action];
    if (!command) return send(res, 400, { error: 'action must be pause | resume | stop' });
    writeJson(ctl, { command });
    if (command === 'stop' && active.proc) {
      // Force-kill only when MATLAB stops responding. Exports after a stop are
      // legitimate work and can take minutes under solver load; a blind timer
      // used to kill MATLAB mid-export (exit code 1, bogus 'error' status).
      const pid = active.proc.pid;
      const stopAt = Date.now() + 15 * 60 * 1000; // hard cap: 15 min
      active.killTimer = setInterval(() => {
        const st = readJson(path.join(runDir(id), 'state.json')) || {};
        const age = Date.now() / 1000 - (Number(st.heartbeat) || 0);
        const exporting = st.status === 'exporting';
        if ((age > STALE_S && !exporting) || Date.now() > stopAt) {
          clearInterval(active.killTimer);
          killTree(pid);
        }
      }, 5000);
    }
    broadcast('log', { id, lines: [`[server] ${action} requested`] });
    return send(res, 200, { ok: true });
  }
  return send(res, 404, { error: 'Unknown endpoint' });
}

function serveStatic(req, res, urlPath) {
  let base = WEB; let rel = urlPath;
  if (urlPath.startsWith('/vendor/three/')) { base = THREE; rel = urlPath.slice('/vendor/three'.length); }
  if (rel === '/') rel = '/index.html';
  const file = path.resolve(base, '.' + decodeURIComponent(rel));
  if (!file.startsWith(base + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) return send(res, 404, 'Not found', 'text/plain');
  res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream' });
  return fs.createReadStream(file).pipe(res);
}

const server = http.createServer(async (req, res) => {
  const urlPath = new URL(req.url, 'http://x').pathname;
  try {
    if (urlPath.startsWith('/api/')) return await api(req, res, urlPath.split('/'));
    return serveStatic(req, res, urlPath);
  } catch (e) {
    console.error('[server]', e);
    return send(res, 500, { error: e.message });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`UAV Evolver UI: http://localhost:${PORT}`);
  console.log(`MATLAB: ${MATLAB.exe} ${MATLAB.found ? '(found)' : '(NOT FOUND - set MATLAB_EXE)'}`);
});
