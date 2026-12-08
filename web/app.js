// UI controller. The browser only collects inputs and displays MATLAB output;
// no EA, decoding or performance computation happens here.
import { LineChart, BarChart, RcsChart, seriesColor, fmt } from './charts.js';
import { Viewer3D } from './viewer3d.js';

const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

// ---------- field metadata (labels, validation, help) -------------------------
const F = (key, label, unit, min, max, int, help) => ({ key, label, unit, min, max, int, help });
const FIELDS = {
  formEa: ['ea', [
    F('popSize', 'Population size', '', 4, 5000, true, 'Individuals per generation. Spec default 100.'),
    F('generations', 'Generations', '', 1, 100000, true, 'Number of generations. Spec default 1000.'),
    F('crossoverPct', 'Crossover', '%', 0, 100, false, 'Share of the next generation produced by SBX crossover of tournament-selected parents. Default 70 %.'),
    F('replicationPct', 'Replication (elites)', '%', 0, 100, false, 'Share of the next generation cloned unchanged from the top-ranked individuals (elitism). Default 10 %. Must give ≥ 1 elite.'),
    F('mutationPct', 'Mutation', '%', 0, 100, false, 'Share of the next generation produced by Gaussian mutation of tournament-selected parents. Default 20 %.'),
    F('seed', 'Random seed', '', 0, 4294967295, true, 'MATLAB rng(seed, "twister"). Same seed + same config ⇒ identical run.'),
    F('liveDelayMs', 'Live display delay', 'ms/gen', 0, 5000, false, 'Pause after each generation so the live view is watchable. Does not affect results. 0 = full speed.'),
    F('checkpointEvery', 'Checkpoint every', 'gens', 1, 1000000, true, 'MATLAB saves a resumable checkpoint every N generations (used to resume aborted runs).'),
  ]],
  formOps: ['ea', [
    F('tournamentSize', 'Tournament size k', '', 1, 5000, true, 'Parents are the best of k randomly drawn individuals. Larger k = stronger selection pressure.'),
    F('sbxEta', 'SBX distribution index η', '', 0, 1000, false, 'Simulated binary crossover η. Large η ⇒ children close to parents; small η ⇒ wider spread.'),
    F('mutationSigma', 'Mutation σ', 'frac of range', 0.000001, 1, false, 'Gaussian mutation standard deviation as a fraction of each gene\'s (ub − lb).'),
    F('mutationGeneProb', 'Per-gene mutation prob.', '', 0, 1, false, 'Probability each gene of a mutant is perturbed (at least one gene always is).'),
  ]],
  formMission: ['mission', [
    F('altitude_m', 'Max altitude', 'm', 1e-9, 1e7, false, 'Requested ceiling. Also the operating altitude for speed, range, endurance and payload predictions.'),
    F('range_km', 'Max range', 'km', 1e-9, 1e7, false, 'Requested still-air range at the best-range airspeed (≥ wind speed).'),
    F('speed_ms', 'Max speed', 'm/s', 1e-9, 1e7, false, 'Requested top airspeed at the requested altitude.'),
    F('payload_kg', 'Payload', 'kg', 1e-9, 1e7, false, 'Requested payload mass. Carried in all other predictions; payload capability is compared with it.'),
    F('endurance_h', 'Endurance', 'h', 1e-9, 1e7, false, 'Requested station-keeping time against the design wind speed.'),
    F('windSpeed_ms', 'Design wind speed', 'm/s', 0, 200, false, 'Wind the UAV must hold station against (drives endurance and minimum cruise speed).'),
    F('minThrustToWeight', 'Min thrust/weight', '', 0, 100, false, 'Constraint: static thrust / gross weight at the requested altitude (control authority).'),
    F('maxGrossMass_kg', 'Max gross mass', 'kg', 1e-9, 1e7, false, 'Constraint: maximum take-off mass including payload.'),
    F('minStabilityMargin', 'Min stability margin', 'frac', 0, 1, false, 'Constraint. Airship: CG must sit this fraction of the vertical semi-axis c below the centre of buoyancy. Fixed-wing: static margin as a fraction of the mean wing chord.'),
  ]],
  formWeights: ['weights', [
    F('altitude', 'Weight: altitude', '', 0, 1e6, false, 'Weight of the normalised altitude deviation in the fitness.'),
    F('range', 'Weight: range', '', 0, 1e6, false, 'Weight of the normalised range deviation.'),
    F('speed', 'Weight: speed', '', 0, 1e6, false, 'Weight of the normalised speed deviation.'),
    F('payload', 'Weight: payload', '', 0, 1e6, false, 'Weight of the normalised payload deviation.'),
    F('endurance', 'Weight: endurance', '', 0, 1e6, false, 'Weight of the normalised endurance deviation.'),
  ]],
  formStealth: ['stealth', [
    F('frequency_GHz', 'Radar frequency', 'GHz', 0.001, 100, false, 'Centre frequency of the requested radar band. RCS is reported at this frequency.'),
    F('weight', 'Stealth weight', '', 0, 1e6, false, 'Weight of the RCS shortfall in the fitness. 0 disables the stealth term; 1 makes a 100 % RCS overrun cost as much as a 100 % mission shortfall.'),
    F('targetRCS_dBsm', 'Target max RCS', 'dBsm', -100, 60, false, 'Requested upper bound on monostatic RCS at every selected aspect angle. Lower is stealthier.'),
    F('doeSamples', 'Hertzon DoE samples', '', 4, 200, true, 'Latin-hypercube samples used to build models/rcs_surrogate.mat. Only used by the offline surrogate builder, never inside the EA loop.'),
    F('kaModel', 'Hertzon model ka', '', 0.4, 40, false, 'Normalised electrical size (2*pi*R/lambda) of each Hertzon model. Maxwell scaling maps the result back to the real envelope size.'),
  ]],
  formFitness: ['fitness', [
    F('overshootFactor', 'Overshoot factor', '', 0, 100, false, 'Multiplier on exceeding a requested value. 1 = plain |pred − req|/req deviation; 0 = requirements treated as minimums.'),
    F('penaltyWeight', 'Constraint penalty weight', '', 0, 1e9, false, 'Multiplier on the sum of normalised constraint violations (infeasible lift, hoop stress, T/W, gross mass, stability).'),
    F('massWeight', 'Mass preference weight', '', 0, 1e6, false, 'Adds massWeight × grossMass / maxGrossMass to the fitness. > 0 makes the EA prefer the lightest design that meets the mission (use with overshoot factor 0).'),
  ]],
};
const METRICS = [['altitude', 'altitude_m', 'm'], ['range', 'range_km', 'km'], ['speed', 'speed_ms', 'm/s'], ['payload', 'payload_kg', 'kg'], ['endurance', 'endurance_h', 'h']];
// Optional Best-design "Derived" rows: [source (p=performance, g=geometry, w=geometry.wing), key, label, unit].
const DERIVED_OPT = [['w', 'span_m', 'Wing span', 'm'], ['w', 'chord_m', 'Wing chord', 'm'], ['w', 'area_m2', 'Wing area', 'm²'], ['w', 'aspectRatio', 'Wing aspect ratio', ''],
  ['w', 'thickness_m', 'Wing thickness', 'm'], ['p', 'LD', 'Lift / drag', ''], ['p', 'installedPower_kW', 'Installed power', 'kW'],
  ['p', 'mEmpty_kg', 'Empty mass', 'kg'], ['p', 'mWing_kg', 'Wing mass', 'kg'], ['p', 'mEngine_kg', 'Engine mass', 'kg'], ['p', 'mFuel_kg', 'Fuel mass', 'kg'],
  ['g', 'fuelFrac', 'Fuel mass fraction', ''], ['p', 'fuelVolumeRatio', 'Fuel volume ratio', ''], ['g', 'turboAlt_m', 'Turbo critical altitude', 'm'],
  ['p', 'mShell_kg', 'Shell mass', 'kg'], ['p', 'mMotor_kg', 'Motor mass', 'kg'], ['p', 'mBattery_kg', 'Battery mass', 'kg'], ['p', 'battery_Wh', 'Battery energy', 'Wh'],
  ['g', 'battFrac', 'Battery mass fraction', ''], ['p', 'spareLift0_kg', 'Sea-level spare lift', 'kg'],
  ['p', 'etaInterference', 'Interference efficiency', ''], ['p', 'etaTrim', 'Trim efficiency', '']];
const EXPORTS = [['report.html', 'Run report (HTML)'], ['report.pdf', 'Run report (PDF)'], ['result.mat', '.mat'], ['history.csv', 'history.csv'], ['best_genome.csv', 'Best genome (.csv)'],
  ['performance.csv', 'performance.csv'], ['final_population.csv', 'final_population.csv'], ['result.json', 'result.json'],
  ['convergence.png', 'convergence.png'], ['diversity.png', 'diversity.png'], ['best_design.png', 'best_design.png'], ['performance.png', 'performance.png'],
  ['rcs.png', 'RCS polar (PNG)'], ['rcs_heatmap.png', 'RCS heatmap (PNG)'], ['log.txt', 'MATLAB log']];

// ---------- state ------------------------------------------------------------
let defaults = null;
let runId = null;        // run shown in the Live tab
let runStatus = 'idle';
let runResumable = false;
let runCfg = null;       // config the live run was started with
let live = { gen: [], best: [], mean: [], div: [] };
let bestRunId = null;
let references = []; // reference UAVs from config/reference_designs.json (via /api/references)
let blueprint = null; // {file, label, bytes} uploaded seed blueprint
let lastStealth = null; // last RCS payload from MATLAB (updated every 10 generations)
let bpCatalog = null;   // blueprints/catalog_encoded.json (MATLAB-derived genomes + RCS)
let bpId = null;        // blueprint shown in the showcase
let bpBand = null;      // selected RCS band for the showcase
let bpSeedSel = new Set(); // blueprint ids injected as generation-1 seeds
const compareSel = [];

const convChart = new LineChart($('chartConv'));
const rcsLiveChart = new RcsChart($('chartRcsLive'));
const rcsBestChart = new RcsChart($('chartRcsBest'));
const divChart = new LineChart($('chartDiv'));
const bestConvChart = new LineChart($('chartBestConv'), { log: true });
const compareChart = new LineChart($('chartCompare'), { log: true });
convChart.opts.log = true;
const perfChart = new BarChart($('chartPerf'));
const bpRcsChart = new RcsChart($('chartBpRcs'));
let viewLive = null; let viewBest = null; let viewBp = null;
try {
  viewLive = new Viewer3D($('view3dLive')); viewBest = new Viewer3D($('view3dBest')); viewBp = new Viewer3D($('view3dBp'));
} catch (e) { showBanner(`3D view unavailable (WebGL): ${e.message}`); }

// ---------- helpers ------------------------------------------------------------
function showBanner(msg, kind = 'error') { const b = $('banner'); b.textContent = msg; b.className = `banner ${kind === 'info' ? 'info' : ''}`; }
function hideBanner() { $('banner').className = 'banner hidden'; }
async function api(method, url, body) {
  let r;
  try { r = await fetch(url, { method, headers: { 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) }); } catch { throw new Error('Local server unreachable. Is `node server/server.js` running?'); }
  const data = r.headers.get('content-type')?.includes('json') ? await r.json() : await r.text();
  if (!r.ok) throw new Error(data?.error || `HTTP ${r.status}`);
  return data;
}
function download(name, text, type = 'application/json') {
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([text], { type })); a.download = name; a.click(); URL.revokeObjectURL(a.href);
}
function readFile(input) { return new Promise((res, rej) => { const f = input.files[0]; if (!f) return; const r = new FileReader(); r.onload = () => { input.value = ''; try { res(JSON.parse(r.result)); } catch { rej(new Error(`${f.name} is not valid JSON`)); } }; r.readAsText(f); }); }
function log(lines, cls = '') {
  const el = $('log'); const atEnd = el.scrollTop + el.clientHeight >= el.scrollHeight - 20;
  for (const l of lines) { const d = document.createElement('div'); d.textContent = l; if (cls || /error/i.test(l)) d.className = cls || 'e'; el.appendChild(d); }
  while (el.childElementCount > 3000) el.firstChild.remove();
  if (atEnd) el.scrollTop = el.scrollHeight;
}

// ---------- forms ----------------------------------------------------------------
function buildForms() {
  for (const [formId, [section, fields]] of Object.entries(FIELDS)) {
    const host = formId === 'formFitness' ? $('formWeights') : $(formId);
    for (const f of fields) {
      const id = `in_${section}_${f.key}`;
      host.insertAdjacentHTML('beforeend', `<label for="${id}" title="${esc(f.help)}">${esc(f.label)} <span class="unit">${esc(f.unit)}</span></label>
        <input type="number" id="${id}" data-section="${section}" data-key="${f.key}" step="any" min="${f.min}" max="${f.max}">`);
    }
  }
  buildStealthExtras();
  $('vehicleModel').innerHTML = Object.entries(defaults.models).map(([k, m]) => `<option value="${esc(k)}">${esc(m.label)}</option>`).join('');
  $('vehicleModel').onchange = () => { buildGenes($('vehicleModel').value); readConfig(); };
  // Delegated so the rebuilt gene table inputs are covered too.
  $('sidebar').addEventListener('input', (e) => { if (e.target.matches('input[type=number]')) readConfig(); });
  buildGenes(defaults.vehicleModel);
}
const ASPECT_CHOICES = [0, 15, 30, 45, 60, 75, 90, 120, 150, 180];
function buildStealthExtras() {
  const host = $('formStealth');
  host.insertAdjacentHTML('afterbegin', `
    <label for="in_stealth_enabled" title="Include the RCS shortfall in the fitness. When off, the run optimises the mission only and still reports RCS.">Stealth enabled</label>
    <input type="checkbox" id="in_stealth_enabled" data-section="stealth" data-key="enabled">
    <label for="stealthBand" title="Radar band label shown in the report. The numeric frequency below drives the RCS model.">Radar band</label>
    <select id="stealthBand" data-section="stealth" data-key="band">${['VHF','UHF','L','S','C','X','Ku','K','Ka'].map((b) => `<option>${b}</option>`).join('')}</select>`);
  $('aspectBox').innerHTML = `<div class="muted" style="margin:4px 0 2px">Aspect angles</div>` + ASPECT_CHOICES.map((a) =>
    `<label class="aspect" title="${a === 0 ? 'Nose-on' : a === 90 ? 'Beam-on' : a + '° from nose-on'}"><input type="checkbox" data-aspect="${a}"> ${a}°</label>`).join('');
}
const checkedAspects = () => [...document.querySelectorAll('#aspectBox input[data-aspect]:checked')].map((i) => Number(i.dataset.aspect)).sort((a, b) => a - b);
const activeGenes = () => defaults.models[$('vehicleModel').value].genes;
/** Rebuilds the gene bounds table for a vehicle model, filled with that model's default bounds. */
function buildGenes(model) {
  if (!defaults.models[model]) throw new Error(`Unknown vehicle model "${model}" (expected ${Object.keys(defaults.models).join(' or ')})`);
  $('vehicleModel').value = model;
  const rows = defaults.models[model].genes.map((g) => `<tr><td title="${esc(g.help)}">${esc(g.label)} <span class="muted">${esc(g.unit)}</span></td>
    <td><input type="number" step="any" id="lb_${esc(g.name)}" value="${esc(g.lb)}" aria-label="${esc(g.name)} lower bound"></td>
    <td><input type="number" step="any" id="ub_${esc(g.name)}" value="${esc(g.ub)}" aria-label="${esc(g.name)} upper bound"></td></tr>`).join('');
  $('formGenes').innerHTML = `<table><tr><th>Gene</th><th>lb</th><th>ub</th></tr>${rows}</table>`;
  buildSeeds(checkedSeeds()); // drops selections that belong to another model
  renderBpList(); // blueprint seeds are airship-only; refresh the disabled state
}

// ---------- seed designs (reference UAVs injected into generation 1 by MATLAB) ----------
async function loadReferences() {
  try { const r = await fetch('/api/references'); references = r.ok ? [].concat((await r.json())?.designs ?? []) : []; } catch { references = []; }
  buildSeeds(checkedSeeds());
}
const PUB = [['ceiling_m', 'ceiling', 'm'], ['range_km', 'range', 'km'], ['endurance_h', 'endurance', 'h'], ['cruiseSpeed_ms', 'cruise', 'm/s'], ['mtow_kg', 'MTOW', 'kg'], ['span_m', 'span', 'm'], ['engines', 'engines', '']];
const pubSummary = (p = {}) => PUB.filter(([k]) => p[k] != null).map(([k, l, u]) => `${l} ${typeof p[k] === 'number' ? fmt(p[k]) : p[k]}${u ? ` ${u}` : ''}`).join(', ');
const checkedSeeds = () => [...document.querySelectorAll('#seedList input[data-seed]:checked')].map((i) => i.dataset.seed);
function buildSeeds(checked) {
  const list = references.filter((d) => d.vehicleModel === $('vehicleModel').value);
  $('seedList').innerHTML = list.length ? list.map((d) => {
    const clipped = [].concat(d.clipped ?? []);
    const tip = [d.notes, pubSummary(d.published), clipped.length ? `clipped: ${clipped.join(', ')}` : ''].filter(Boolean).join('\n');
    return `<label class="seed" title="${esc(tip)}"><input type="checkbox" data-seed="${esc(d.id)}" ${checked.includes(d.id) ? 'checked' : ''}> ${esc(d.name)} <span class="muted">(${esc([d.origin, d.class].filter(Boolean).join(', '))})</span></label>`;
  }).join('') : '<div class="muted">No reference designs for this vehicle model.</div>';
}

// ---------- historical blueprint showcase (blueprints/catalog_encoded.json) ----------
const BP_PUB = [
  ['length_m', 'Length', 'm'], ['span_m', 'Span', 'm'], ['height_m', 'Height', 'm'],
  ['wingArea_m2', 'Wing area', 'm²'], ['aspectRatio', 'Aspect ratio', ''],
  ['emptyMass_kg', 'Empty mass', 'kg'], ['grossMass_kg', 'Gross mass', 'kg'], ['mtow_kg', 'MTOW', 'kg'],
  ['engineCount', 'Engines', ''], ['engines', 'Powerplant', ''],
  ['enginePower_kW', 'Power (each)', 'kW'], ['engineThrust_kN', 'Thrust', 'kN'],
  ['maxSpeed_kmh', 'Max speed', 'km/h'], ['cruiseSpeed_kmh', 'Cruise speed', 'km/h'],
  ['range_km', 'Range', 'km'], ['ferryRange_km', 'Ferry range', 'km'], ['ceiling_m', 'Ceiling', 'm'],
  ['climb_ms', 'Climb rate', 'm/s'], ['wingLoading_kgm2', 'Wing loading', 'kg/m²'],
  ['airfoil', 'Airfoil', ''], ['cgFromNose_m', 'CG from nose', 'm'],
];
const BP_MASS = [['structure', 'Structure'], ['propulsion', 'Propulsion'], ['systems', 'Systems'], ['armament', 'Armament'],
  ['equipment', 'Equipment'], ['fuel', 'Fuel'], ['payload', 'Payload']];
const bpAll = () => [].concat(bpCatalog?.blueprints ?? []);
const bpById = (id) => bpAll().find((b) => b.id === id) || null;
const bpBands = (bp) => [].concat(bp?.rcsBaseline?.bands ?? []).filter((b) => b && b.angles).sort((a, b) => Number(a.frequency_GHz) - Number(b.frequency_GHz));

async function loadBlueprints() {
  try { bpCatalog = await api('GET', '/api/blueprints'); }
  catch (e) { bpCatalog = null; $('bpCount').textContent = ''; $('bpList').innerHTML = `<div class="muted">${esc(e.message)}</div>`; return; }
  renderBpList();
  if (!bpId && bpAll().length) selectBlueprint(bpAll()[0].id);
}

let bpEraVal = ''; let bpSearchVal = '';
const bpFiltered = () => {
  let bps = bpAll();
  if (bpEraVal) bps = bps.filter((b) => b.era === bpEraVal);
  if (bpSearchVal) {
    const q = bpSearchVal.toLowerCase();
    bps = bps.filter((b) => (b.name || '').toLowerCase().includes(q) || (b.role || '').toLowerCase().includes(q) || (b.short || '').toLowerCase().includes(q));
  }
  return bps;
};

function renderBpList() {
  const all = bpAll();
  const bps = bpFiltered();
  $('bpCount').textContent = all.length ? `${bps.length}/${all.length}` : '';
  // populate era filter once
  if ($('bpEraFilter').options.length <= 1 && all.length) {
    const eras = [...new Set(all.map((b) => b.era).filter(Boolean))].sort();
    for (const e of eras) { const o = document.createElement('option'); o.value = e; o.textContent = e; $('bpEraFilter').appendChild(o); }
  }
  $('bpList').innerHTML = bps.length ? bps.map((b) => `
    <div class="bp-item${b.id === bpId ? ' active' : ''}">
      <input type="checkbox" data-bpseed="${esc(b.id)}" ${bpSeedSel.has(b.id) ? 'checked' : ''} ${$('vehicleModel').value === 'airship' ? '' : 'disabled'} aria-label="seed ${esc(b.name)}">
      <button class="bp-open" data-bp="${esc(b.id)}" title="${esc(b.name)}">
        <span class="n">${esc(b.short || b.name)}</span>
        <span class="m">${esc([b.era, b.origin, b.role].filter(Boolean).join(' · '))}</span>
      </button>
    </div>`).join('') : '<div class="muted">Blueprint catalog not available. Run <code>write_catalog_encoded</code> in MATLAB, then refresh.</div>';
  syncBpModelState();
}

function syncBpModelState() {
  const airship = $('vehicleModel').value === 'airship';
  $('bpInclude').disabled = !airship;
  $('bpSeedNote').textContent = airship
    ? 'Ticked blueprints become the first individuals of generation 1. Each genome is derived by MATLAB from the reconstructed mesh; genes that hit a bound are reported as clipped.'
    : 'Blueprint genomes are airship-model designs (13 genes), so they cannot seed a fixed-wing run. Switch the vehicle model to airship to use them.';
}

function updateBpInclude() {
  const on = bpId && bpSeedSel.has(bpId);
  $('bpInclude').checked = !!on;
}

function selectBlueprint(id) {
  const bp = bpById(id);
  if (!bp) return;
  bpId = id;
  renderBpList();
  updateBpInclude();
  const meta = [bp.era, bp.year, bp.origin, bp.role].filter(Boolean).join(' · ');
  $('bpTitle').textContent = bp.name;
  $('bpSubtitle').innerHTML = `${esc(meta)}${bp.spec?.archetype_note ? `<div class="seed-help muted" style="margin-top:4px">${esc(bp.spec.archetype_note)}</div>` : ''}`;

  const pub = bp.spec?.published || {};
  const bpVal = (v) => (typeof v === 'number' ? (Number.isInteger(v) ? v.toLocaleString('en-US') : fmt(v)) : v);
  $('bpSpec').innerHTML = '<tr><th>Item</th><th>Value</th></tr>'
    + BP_PUB.map(([k, label, unit]) => {
      const v = pub[k];
      if (v == null || v === '' || (k === 'cruiseSpeed_kmh' && v === 0)) return '';
      return `<tr><td>${esc(label)}${unit ? ` <span class="muted">${esc(unit)}</span>` : ''}</td><td>${esc(bpVal(v))}</td></tr>`;
    }).join('')
    + ['Cd0', 'oswald', 'CLmax', 'L_Dmax'].map((k) => {
      const v = bp.spec?.aero?.[k];
      return v == null ? '' : `<tr><td>${k === 'oswald' ? 'Oswald e' : k === 'L_Dmax' ? 'Max L/D' : k}</td><td>${fmt(v)}</td></tr>`;
    }).join('');

  const mass = bp.spec?.mass || {};
  const total = BP_MASS.reduce((s, [k]) => s + (Number(mass[k]) || 0), 0);
  $('bpMass').innerHTML = '<tr><th>Component</th><th>Mass (kg)</th><th>Share</th></tr>'
    + BP_MASS.map(([k, label]) => (mass[k] == null ? '' : `<tr><td>${esc(label)}</td><td>${fmt(mass[k])}</td><td>${total ? fmt((100 * mass[k]) / total) : '–'} %</td></tr>`)).join('')
    + `<tr><td><b>Total</b></td><td><b>${fmt(total)}</b></td><td></td></tr>`
    + (mass.note ? `<tr><td colspan="3" class="muted">${esc(mass.note)}</td></tr>` : '');

  const clipped = new Set([].concat(bp.mapping?.clipped ?? []).map(String));
  $('bpGenome').innerHTML = '<tr><th>Gene</th><th>Value</th><th>lb</th><th>ub</th><th>Bound</th></tr>'
    + [].concat(bp.genes ?? []).map((g) => `<tr><td title="${esc(g.name)}">${esc(g.name)} <span class="muted">${esc(g.unit || '')}</span></td><td><b>${fmt(g.value)}</b></td><td>${fmt(g.lb)}</td><td>${fmt(g.ub)}</td><td class="${clipped.has(g.name) ? 'badc' : 'muted'}">${clipped.has(g.name) ? 'clipped' : ''}</td></tr>`).join('')
    + `<tr><th colspan="5" style="text-align:left">Sphere-envelope mapping</th></tr>`
    + [['Mesh bbox L×b×h (m)', [].concat(bp.mapping?.bbox_m ?? []).map(fmt).join(' × ')],
      ['Envelope semi-axes a×b×c (m)', [].concat(bp.mapping?.envelope_semi_axes_m ?? []).map(fmt).join(' × ')],
      ['Equivalent radius R_eq (m)', fmt(bp.mapping?.r_eq_m)],
      ['Coverage of mesh bbox', [].concat(bp.mapping?.coverage_pct ?? []).map((v) => `${fmt(v)} %`).join(' / ')],
      ['Node ring latitude', `${fmt(bp.mapping?.node_lat_deg)}°`]]
      .map(([k, v]) => `<tr><td>${esc(k)}</td><td colspan="4">${esc(v)}</td></tr>`).join('')
    + (bp.mapping?.notes ? `<tr><td colspan="5" class="muted">${esc(bp.mapping.notes)}</td></tr>` : '');

  const bands = bpBands(bp);
  $('bpBand').innerHTML = bands.length
    ? bands.map((b) => `<option value="${b.frequency_GHz}">${fmt(b.frequency_GHz)} GHz (ka ${fmt(b.kaModel)})</option>`).join('')
    : '<option value="">not solved yet</option>';
  if (bands.length) {
    const want = bands.find((b) => String(b.frequency_GHz) === String(bpBand)) || bands.find((b) => Number(b.frequency_GHz) >= 3) || bands[bands.length - 1];
    bpBand = want.frequency_GHz;
    $('bpBand').value = String(bpBand);
  } else { bpBand = null; }
  drawBpRcs(bp);

  const src = [].concat(bp.spec?.sources ?? []);
  $('bpSources').innerHTML = src.length ? src.map((s) => `<li><a href="${esc(s.url || '#')}" target="_blank" rel="noopener">${esc(s.title || s.url || 'source')}</a><span class="lic">${esc(s.license || '')}</span></li>`).join('') : '<li class="muted">No sources recorded.</li>';
  const approx = [].concat(bp.spec?.approximations ?? []);
  $('bpApprox').innerHTML = approx.length ? approx.map((a) => `<li>${esc(a)}</li>`).join('') : '<li class="muted">No approximations recorded.</li>';

  const base = `/api/blueprints/${encodeURIComponent(bp.id)}/asset`;
  $('bpImages').innerHTML = `
    <figure><a href="${base}/drawing.png" target="_blank" rel="noopener"><img src="${base}/drawing.png" alt="${esc(bp.name)} three-view drawing"></a><figcaption>Labelled three-view drawing (own reconstruction)</figcaption></figure>
    <figure><a href="${base}/render.png" target="_blank" rel="noopener"><img src="${base}/render.png" alt="${esc(bp.name)} render"></a><figcaption>Shaded render of the RCS/display mesh</figcaption></figure>
    <div class="dl">
      <a href="${base}/model.stl" download>STL (display, ${Math.round(bp.spec?.mesh_stats?.triangles || 0).toLocaleString('en-US')} tris)</a>
      <a href="${base}/model_rcs.stl" download>STL (Hertzon, ${Math.round(bp.spec?.mesh_stats?.rcs_triangles || 0).toLocaleString('en-US')} tris)</a>
      <a href="${base}/spec.json" download>spec.json</a>
    </div>`;
  loadBpMesh(bp);
}

function loadBpMesh(bp) {
  if (!viewBp) return;
  const rcs = $('bpRcsMesh').checked;
  const base = `/api/blueprints/${encodeURIComponent(bp.id)}/asset`;
  const st = bp.spec?.mesh_stats || {};
  $('bpMeshInfo').textContent = rcs
    ? `${Math.round(st.rcs_triangles || 0).toLocaleString('en-US')} triangles (Hertzon mesh)`
    : `${Math.round(st.triangles || 0).toLocaleString('en-US')} triangles${st.watertight ? ' · watertight' : ''}`;
  $('bpViewNote').textContent = `Model frame: x forward, y lateral, z up. Bounding box ${[].concat(st.bbox_m ?? []).map(fmt).join(' × ')} m. Clean configuration: landing gear, propellers/rotors, pylons and stores omitted.`;
  viewBp.loadMesh(`${base}/${rcs ? 'model_rcs.stl' : 'model.stl'}`).catch((e) => showBanner(`Could not load the ${bp.id} mesh: ${e.message}`));
}

function drawBpRcs(bp) {
  const bands = bpBands(bp);
  const band = bands.find((b) => String(b.frequency_GHz) === String(bpBand));
  if (!band) {
    bpRcsChart.set(null);
    $('bpRcsNote').textContent = 'baseline pending (Hertzon jobs not finished)';
    $('bpRcsTable').innerHTML = '<tr><td class="muted">No Hertzon baseline yet. The run is resumable; re-run <code>blueprints/run_rcs.py</code>.</td></tr>';
    return;
  }
  const rows = [].concat(band.angles).sort((a, b) => a.angle_deg - b.angle_deg);
  bpRcsChart.set({
    angles: rows.map((r) => r.angle_deg),
    values: rows.map((r) => r.sigma_dbsm),
    source: `${fmt(band.frequency_GHz)} GHz · ka ${fmt(band.kaModel)}`,
  });
  const nConverged = rows.filter((r) => r.converged === true).length;
  $('bpRcsNote').textContent = `${fmt(band.frequency_GHz)} GHz · ka ${fmt(band.kaModel)} · ${rows.length} aspects · ${nConverged}/${rows.length} converged`;
  $('bpRcsTable').innerHTML = '<tr><th>Aspect</th><th>σ (m²)</th><th>σ (dBsm)</th><th>Solver</th></tr>'
    + rows.map((r) => `<tr><td>${fmt(r.angle_deg)}°${r.angle_deg === 0 ? ' <span class="muted">nose-on</span>' : r.angle_deg === 90 ? ' <span class="muted">beam</span>' : ''}</td><td>${fmt(r.sigma_m2)}</td><td>${fmt(r.sigma_dbsm)}</td><td class="${r.converged === true ? 'okc' : 'badc'}">${r.converged === true ? 'converged' : 'not converged'}</td></tr>`).join('')
    + (nConverged < rows.length ? '<tr><td colspan="4" class="badc">Non-converged full-wave estimates: treat as indicative, not validated RCS.</td></tr>' : '');
}

$('bpList').addEventListener('click', (e) => {
  const open = e.target.closest('[data-bp]');
  if (open) selectBlueprint(open.dataset.bp);
});
$('bpList').addEventListener('change', (e) => {
  const cb = e.target.closest('[data-bpseed]');
  if (!cb) return;
  if (cb.checked) bpSeedSel.add(cb.dataset.bpseed); else bpSeedSel.delete(cb.dataset.bpseed);
  updateBpInclude();
});
$('bpInclude').onchange = () => {
  if (!bpId) return;
  if ($('bpInclude').checked) bpSeedSel.add(bpId); else bpSeedSel.delete(bpId);
  renderBpList();
};
$('btnBpAll').onclick = () => { bpSeedSel = new Set(bpAll().map((b) => b.id)); renderBpList(); updateBpInclude(); };
$('btnBpNone').onclick = () => { bpSeedSel = new Set(); renderBpList(); updateBpInclude(); };
$('bpEraFilter').onchange = () => { bpEraVal = $('bpEraFilter').value; renderBpList(); };
$('bpSearch').oninput = () => { bpSearchVal = $('bpSearch').value.trim(); renderBpList(); };
$('bpBand').onchange = () => { bpBand = Number($('bpBand').value); const bp = bpById(bpId); if (bp) drawBpRcs(bp); };
$('bpRcsMesh').onchange = () => { const bp = bpById(bpId); if (bp) loadBpMesh(bp); };
$('btnBpFit').onclick = () => viewBp?.fit();
$('btnBpShot').onclick = () => { if (!viewBp) return; const a = document.createElement('a'); a.href = viewBp.png(); a.download = `${bpId || 'blueprint'}_3d.png`; a.click(); };

function setBlueprint(meta) {
  blueprint = meta ? { file: meta.path || meta.file, label: meta.label || meta.name || 'blueprint', bytes: meta.bytes } : null;
  $('blueprintInfo').textContent = blueprint ? `seed: ${blueprint.label} (${blueprint.bytes ? `${Math.round(blueprint.bytes / 1024)} kB` : 'decoded by MATLAB'})` : 'no blueprint';
  $('blueprintInfo').title = blueprint ? blueprint.file : '';
}
$('blueprintFile').onchange = async () => {
  const f = $('blueprintFile').files[0]; if (!f) return;
  const base64 = await new Promise((res, rej) => { const r = new FileReader(); r.onload = () => res(String(r.result).split(',')[1] || ''); r.onerror = () => rej(new Error('Could not read file')); r.readAsDataURL(f); });
  try {
    const resp = await api('POST', '/api/blueprint', { name: f.name, data: base64 });
    setBlueprint({ ...resp, label: f.name });
    showBanner(`Blueprint uploaded: ${f.name}. MATLAB decodes it at run start and reports approximations in the seed table.`, 'info');
  } catch (e) { showBanner(`Blueprint upload failed: ${e.message}`); }
  $('blueprintFile').value = '';
};

function applyConfig(cfg) {
  // Only rebuild on a real switch, so a same-model profile keeps the user's gene bounds.
  if (cfg.vehicleModel && cfg.vehicleModel !== $('vehicleModel').value) buildGenes(cfg.vehicleModel);
  for (const [, [section, fields]] of Object.entries(FIELDS)) {
    for (const f of fields) { const v = cfg?.[section]?.[f.key]; if (v != null) $(`in_${section}_${f.key}`).value = v; }
  }
  for (const g of cfg.genes || []) { if ($(`lb_${g.name}`)) { $(`lb_${g.name}`).value = g.lb; $(`ub_${g.name}`).value = g.ub; } }
  if (cfg.stealth) {
    if ($('in_stealth_enabled')) $('in_stealth_enabled').checked = cfg.stealth.enabled !== false;
    if ($('stealthBand')) $('stealthBand').value = cfg.stealth.band || 'S';
    const angles = [].concat(cfg.stealth.aspectAngles_deg ?? defaults.stealth.aspectAngles_deg ?? [0, 45, 90]);
    for (const i of document.querySelectorAll('#aspectBox input[data-aspect]')) i.checked = angles.includes(Number(i.dataset.aspect));
  }
  if (Array.isArray(cfg.seedDesigns)) buildSeeds(cfg.seedDesigns);
  if (Array.isArray(cfg.seedBlueprints)) { bpSeedSel = new Set(cfg.seedBlueprints); renderBpList(); updateBpInclude(); }
  if (cfg.blueprint?.file) setBlueprint(cfg.blueprint);
  readConfig();
}

/** Collects the form into a config object and validates it. Returns {cfg, errors}. */
function readConfig() {
  const cfg = { ea: { ...defaults.ea }, vehicleModel: $('vehicleModel').value, mission: {}, weights: {}, fitness: {}, stealth: { ...(defaults.stealth || {}) }, genes: [] };
  const errors = [];
  document.querySelectorAll('.sidebar .err').forEach((e) => e.remove());
  const mark = (input, msg) => { input.classList.add('invalid'); errors.push(msg); input.insertAdjacentHTML('afterend', `<div class="err">${esc(msg)}</div>`); };
  for (const [, [section, fields]] of Object.entries(FIELDS)) {
    for (const f of fields) {
      const input = $(`in_${section}_${f.key}`); input.classList.remove('invalid');
      const v = input.value === '' ? NaN : Number(input.value);
      if (!isFinite(v) || v < f.min || v > f.max) mark(input, `${f.label}: enter a number in [${f.min}, ${f.max}]`);
      else if (f.int && !Number.isInteger(v)) mark(input, `${f.label}: must be an integer`);
      cfg[section][f.key] = v;
    }
  }
  for (const g of activeGenes()) {
    const lo = $(`lb_${g.name}`); const hi = $(`ub_${g.name}`); lo.classList.remove('invalid'); hi.classList.remove('invalid');
    const lb = Number(lo.value); const ub = Number(hi.value);
    if (lo.value === '' || hi.value === '' || !isFinite(lb) || !isFinite(ub) || lb >= ub) { lo.classList.add('invalid'); hi.classList.add('invalid'); errors.push(`Gene ${g.label}: need lb < ub`); }
    cfg.genes.push({ name: g.name, lb, ub });
  }
  const { crossoverPct: c, replicationPct: r, mutationPct: m, popSize } = cfg.ea;
  const sum = c + r + m;
  const rs = $('rateSum');
  const sumOk = Math.abs(sum - 100) < 1e-9;
  rs.textContent = `Crossover + replication + mutation = ${fmt(sum)} % ${sumOk ? '✓' : '✗ must equal 100 %'}`;
  rs.className = `rate-sum ${sumOk ? '' : 'bad'}`;
  if (!sumOk) errors.push('Operator rates must sum to 100 %');
  if (Math.round((popSize * r) / 100) < 1) errors.push('Replication % too small: need at least one elite');
  if (cfg.ea.tournamentSize > popSize) errors.push('Tournament size cannot exceed population size');
  // Stealth block: enabled/band/aspects are not plain numeric inputs.
  cfg.stealth.enabled = !!$('in_stealth_enabled')?.checked;
  cfg.stealth.band = $('stealthBand')?.value || cfg.stealth.band || 'S';
  const aspects = checkedAspects();
  if (!aspects.length) errors.push('Stealth: select at least one aspect angle');
  cfg.stealth.aspectAngles_deg = aspects;
  cfg.stealth.aspectLabels = aspects.map((a) => (a === 0 ? 'nose-on' : a === 90 ? 'beam' : `${a} deg`));
  if (blueprint?.file) cfg.blueprint = { file: blueprint.file, label: blueprint.label };
  const seeds = checkedSeeds(); // only the current model's designs are rendered, so all are valid
  if (seeds.length) cfg.seedDesigns = seeds;
  // Always sent, so unticking every blueprint clears the defaults.json list.
  cfg.seedBlueprints = [...bpSeedSel];
  return { cfg, errors };
}

// ---------- mission profiles (browser localStorage) ---------------------------------
const PROFILE_KEY = 'uavEvolver.missionProfiles';
const profiles = () => { try { return JSON.parse(localStorage.getItem(PROFILE_KEY)) || {}; } catch { return {}; } };
function refreshProfiles() {
  const p = profiles();
  $('profileSelect').innerHTML = '<option value="">— saved profiles —</option>' + Object.keys(p).sort().map((n) => `<option>${esc(n)}</option>`).join('');
}
function currentProfile() { const { cfg } = readConfig(); return { vehicleModel: cfg.vehicleModel, mission: cfg.mission, weights: cfg.weights, fitness: cfg.fitness, stealth: cfg.stealth, seedBlueprints: cfg.seedBlueprints, ...(cfg.seedDesigns && { seedDesigns: cfg.seedDesigns }), ...(cfg.blueprint && { blueprint: cfg.blueprint }) }; }
function applyProfile(p) {
  if (!p || typeof p.mission !== 'object') throw new Error('Not a mission profile (expected {mission, weights})');
  // Optional gene bounds (e.g. pin nNodes to 2 for a twin) apply on top of the model defaults.
  applyConfig({ vehicleModel: p.vehicleModel, mission: p.mission, weights: p.weights, fitness: p.fitness, stealth: p.stealth, blueprint: p.blueprint, genes: Array.isArray(p.genes) ? p.genes : [], seedDesigns: p.seedDesigns, seedBlueprints: p.seedBlueprints });
}

// ---------- run controls -------------------------------------------------------------
const LIVE_STATES = ['launching', 'starting', 'running', 'paused', 'exporting'];
function setStatus(status, message = '', resumable = runResumable) {
  runStatus = status; runResumable = resumable;
  const pill = $('runPill');
  pill.textContent = message ? `${status}: ${message}` : status;
  pill.title = message || status;
  pill.className = `pill ${status === 'paused' ? 'paused' : LIVE_STATES.includes(status) ? 'busy' : ['error', 'aborted'].includes(status) ? 'bad' : status === 'idle' ? '' : 'ok'}`;
  const isLive = LIVE_STATES.includes(status);
  $('btnStart').disabled = isLive;
  $('btnPause').disabled = status !== 'running';
  $('btnResume').disabled = !(status === 'paused' || (['aborted', 'error', 'stopped'].includes(status) && resumable && runId));
  $('btnStop').disabled = !['running', 'paused', 'starting'].includes(status);
}

function resetLive() {
  live = { gen: [], best: [], mean: [], div: [] };
  drawLive(null);
}
function drawLive(last) {
  convChart.set(live.gen, [{ name: 'best', values: live.best, color: seriesColor(0) }, { name: 'mean', values: live.mean, color: seriesColor(1) }]);
  divChart.set(live.gen, [{ name: 'diversity', values: live.div, color: seriesColor(2) }]);
  if (!last) { $('genCounter').textContent = ''; $('livePerf').innerHTML = ''; return; }
  const G = runCfg?.ea?.generations;
  $('genCounter').textContent = `gen ${last.gen}${G ? ` / ${G}` : ''} · best ${fmt(last.best)} · ${fmt(last.elapsed)} s`;
  const g = last.design.geometry;
  viewLive?.update(g);
  $('liveGeomInfo').textContent = `a=${fmt(g.a)} b=${fmt(g.b)} c=${fmt(g.c)} m${g.wing ? ` · span ${fmt(g.wing.span_m)} m` : ''} · ${g.nNodes} ${g.wing ? 'engines' : 'nodes'} · t=${fmt(g.thickness_mm)} mm`;
  const req = runCfg?.mission || readConfig().cfg.mission;
  const p = last.design.performance;
  const st = runCfg?.stealth || readConfig().cfg.stealth;
  $('livePerf').innerHTML = '<tr><th>Metric</th><th>Requested</th><th>Predicted</th><th>Ratio</th></tr>'
    + METRICS.map(([n, k, u]) => `<tr><td>${n} <span class="muted">${u}</span></td><td>${fmt(req[k])}</td><td>${fmt(p[k])}</td><td>${fmt((100 * p[k]) / req[k])} %</td></tr>`).join('')
    + `<tr><td>gross mass <span class="muted">kg</span></td><td>≤ ${fmt(req.maxGrossMass_kg)}</td><td>${fmt(p.grossMass_kg)}</td><td></td></tr>`
    + (last.design.stealth ? [].concat(last.design.stealth.angles_deg).map((a, i) => `<tr><td>RCS ${a}° <span class="muted">dBsm</span></td><td>≤ ${fmt(st.targetRCS_dBsm ?? last.design.stealth.target_dBsm)}</td><td>${fmt(last.design.stealth.rcs_dBsm[i])}</td><td class="${last.design.stealth.rcs_dBsm[i] <= (st.targetRCS_dBsm ?? last.design.stealth.target_dBsm) ? 'okc' : 'badc'}">${last.design.stealth.rcs_dBsm[i] <= (st.targetRCS_dBsm ?? last.design.stealth.target_dBsm) ? '✓' : '✗'}</td></tr>`).join('') : '');
  if (last.design.stealth) {
    lastStealth = last.design.stealth;
    rcsLiveChart.set({ angles: [].concat(last.design.stealth.angles_deg), values: [].concat(last.design.stealth.rcs_dBsm), target: last.design.stealth.target_dBsm, source: last.design.stealth.source });
    $('rcsLiveInfo').textContent = `gen ${last.gen} · target ≤ ${fmt(last.design.stealth.target_dBsm)} dBsm`;
  } else {
    $('rcsLiveInfo').textContent = `gen ${last.gen} · next RCS update at generation ${Math.ceil((last.gen + 1) / 10) * 10}`;
  }
}
function addGens(gens) {
  for (const l of gens) { live.gen.push(l.gen); live.best.push(l.best); live.mean.push(l.mean); live.div.push(l.diversity); }
  drawLive(gens[gens.length - 1]);
}

async function attachRun(id) {
  runId = id;
  const info = await api('GET', `/api/runs/${id}`);
  runCfg = info.job?.config || null;
  resetLive();
  const prog = await api('GET', `/api/runs/${id}/progress`);
  if (prog.length) addGens(prog);
  setStatus(info.state.status, info.state.message, info.state.resumable);
}

$('btnStart').onclick = async () => {
  const { cfg, errors } = readConfig();
  if (errors.length) { showBanner(`Fix the inputs first:\n• ${errors.join('\n• ')}`); return; }
  // Locked spec section 2: generation 0 is exactly the 100 historical seeds.
  const seedCount = Array.isArray(cfg.seedBlueprints) ? cfg.seedBlueprints.length : 0;
  if (seedCount !== 100) {
    showBanner(`Locked spec (section 2): the population is exactly 100 fully-seeded aircraft, zero random individuals. ${seedCount} of 100 blueprint seeds selected. Press "All" in the blueprint panel to select every seed (research ablations use config files with allowRandomFill).`);
    return;
  }
  if ($('fastMode').checked) {
    cfg.ea = { ...cfg.ea, ...defaults.fastMode };
    cfg.stealth.validateBest = false; // fast mode is for UI/EA testing; full-wave validation stays on for normal runs
  }
  hideBanner();
  try {
    const { id } = await api('POST', '/api/runs', { config: cfg, name: $('runName').value + ($('fastMode').checked ? ' [fast]' : '') });
    runId = id; runCfg = cfg; resetLive(); $('log').innerHTML = '';
    log([`[ui] run ${id} created${$('fastMode').checked ? ' (fast mode)' : ''}; starting MATLAB, this takes ~25 s…`], 's');
    setStatus('launching', 'Starting MATLAB (~25 s)…');
    selectTab('live');
  } catch (e) { showBanner(`Could not start run: ${e.message}`); }
};
const control = (action) => async () => {
  try { const r = await api('POST', `/api/runs/${runId}/control`, { action }); if (r.relaunched) { log([`[ui] relaunching MATLAB from checkpoint…`], 's'); setStatus('launching', 'Resuming from checkpoint (~25 s)…'); } }
  catch (e) { showBanner(`${action} failed: ${e.message}`); }
};
$('btnPause').onclick = control('pause');
$('btnResume').onclick = control('resume');
$('btnStop').onclick = control('stop');

// ---------- server events (SSE) ------------------------------------------------------
function connectEvents() {
  const es = new EventSource('/api/events');
  es.addEventListener('hello', async (e) => {
    const d = JSON.parse(e.data); hideBanner();
    if (d.active) await attachRun(d.active.id);
  });
  es.addEventListener('status', (e) => {
    const d = JSON.parse(e.data);
    if (d.id !== runId) return;
    if (d.reset) resetLive();
    setStatus(d.status, d.message, d.resumable);
    onFinished(d);
  });
  es.addEventListener('reset', (e) => { if (JSON.parse(e.data).id === runId) resetLive(); });
  es.addEventListener('gens', (e) => { const d = JSON.parse(e.data); if (d.id === runId) addGens(d.gens); });
  es.addEventListener('log', (e) => { const d = JSON.parse(e.data); if (d.id === runId) log(d.lines); });
  es.addEventListener('done', async (e) => {
    const d = JSON.parse(e.data);
    if (d.id !== runId) return;
    setStatus(d.status, d.message, d.resumable);
    refreshRuns();
    onFinished(d);
  });
  es.onerror = () => { showBanner('Lost connection to the local server — retrying… (start it with `node server/server.js`)'); $('matlabPill').className = 'pill bad'; $('matlabPill').textContent = 'server offline'; };
  es.onopen = () => checkHealth();
}
// result.json is written before MATLAB reports completed/stopped, so show it
// on that status rather than waiting for the process to exit.
let finishedKey = '';
async function onFinished(d) {
  const key = `${d.id}|${d.status}`;
  if (key === finishedKey) return;
  if (d.status === 'error') { finishedKey = key; showBanner(`Run failed: ${d.message}`); }
  if (['completed', 'stopped'].includes(d.status)) {
    finishedKey = key;
    try { await showBest(d.id); showBanner(`Run ${d.status}. Results are in the Best design tab.`, 'info'); refreshRuns(); } catch (e) { showBanner(e.message); }
  }
}
async function checkHealth() {
  try {
    const h = await api('GET', '/api/health');
    $('matlabPill').className = `pill ${h.matlabFound ? 'ok' : 'bad'}`;
    $('matlabPill').textContent = h.matlabFound ? 'MATLAB ready' : 'MATLAB not found';
    $('matlabPill').title = h.matlabExe;
    if (!h.matlabFound) showBanner(`MATLAB executable not found (${h.matlabExe}). Set the MATLAB_EXE environment variable and restart the server.`);
    if (h.tools) {
      $('toolStatus').innerHTML = '<table class="tbl"><tr><th>Tool</th><th>Status</th><th>MCP</th></tr>' + h.tools.map((t) =>
        `<tr><td title="${esc(t.path)}">${esc(t.name)}</td><td class="${t.found ? 'okc' : 'badc'}">${t.found ? 'ready' : 'not found'}</td><td>${esc(t.mcp || '')}</td></tr>`).join('') + '</table>';
      const hertz = h.tools.find((t) => /Hertzon/i.test(t.name));
      $('stealthSource').textContent = hertz?.found ? 'Hertzon installed — RCS surrogate is Hertzon-calibrated when models/rcs_surrogate.mat exists.' : 'Hertzon not found: RCS falls back to the analytic physical-optics model (still fast, not full-wave calibrated).';
      if (hertz && !hertz.found) showBanner('Hertzon is not reachable. Stealth runs use the analytic RCS fallback; install Hertzon to enable the full-wave surrogate. Restart the server after installing.', 'info');
    }
  } catch (e) { $('matlabPill').className = 'pill bad'; $('matlabPill').textContent = 'server offline'; showBanner(e.message); }
}

// ---------- best design (post-run inspection) ------------------------------------------
async function showBest(id) {
  const { result, job, state } = await api('GET', `/api/runs/${id}`);
  if (!result) { showBanner(`Run ${id} has no results (${state.status}).`); return; }
  bestRunId = id;
  const b = result.best; const g = b.geometry; const p = b.performance;
  $('bestTitle').innerHTML = `<b>${esc(job?.name || id)}</b> · ${esc(result.status)} after ${result.generationsCompleted} generations · best fitness <b>${fmt(result.bestFitness)}</b> · ${fmt(result.elapsedSec)} s · MATLAB ${esc(result.matlabVersion)}${result.config.modelLabel ? ` · ${esc(result.config.modelLabel)}` : ''}`;
  viewBest?.update(g); viewBest?.fit();
  const cmp = [].concat(result.comparison);
  $('perfTable').innerHTML = '<tr><th>Metric</th><th>Type</th><th>Requested</th><th>Achieved</th><th>Achieved/req.</th><th>Met</th></tr>' + cmp.map((r) =>
    `<tr><td>${esc(r.metric)} <span class="muted">${esc(r.unit)}</span></td><td>${esc(r.kind)}</td><td>${fmt(r.requested)}</td><td>${fmt(r.achieved)}</td><td>${fmt((100 * r.achieved) / r.requested)} %</td><td class="${r.ok ? 'okc' : 'badc'}">${r.ok ? '✓ yes' : '✗ no'}</td></tr>`).join('');
  perfChart.set(cmp.filter((r) => r.kind === 'target' || r.metric === 'thrustToWeight').map((r) => ({ label: r.metric, pct: (100 * r.achieved) / r.requested })));
  const st = b.stealth || {};
  const val = st.validation || result.rcsValidation || {};
  rcsBestChart.set({ angles: [].concat(st.angles_deg ?? []), values: [].concat(st.rcs_dBsm ?? []), target: st.target_dBsm, source: st.source });
  $('rcsBestInfo').textContent = st.rcs_dBsm ? `target ≤ ${fmt(st.target_dBsm)} dBsm · ${st.source}` : 'no stealth result';
  if (st.surrogate_r2_cv) {
    $('rcsBestInfo').textContent += ` · LOOCV R² ${[].concat(st.surrogate_r2_cv).map(fmt).join(' / ')} · RMSE ${[].concat(st.surrogate_rmse_cv_db).map(fmt).join(' / ')} dB`;
  }
  $('rcsTable').innerHTML = st.rcs_dBsm ? '<tr><th>Aspect</th><th>Surrogate (dBsm)</th><th>Hertzon (dBsm)</th><th>Δ (dB)</th><th>Met</th></tr>'
    + [].concat(st.angles_deg).map((a, i) => {
      const j = [].concat(val.angles_deg ?? []).indexOf(a);
      const hv = j >= 0 ? [].concat(val.hertzon_dBsm)[j] : null;
      const dv = j >= 0 ? [].concat(val.error_dB)[j] : null;
      return `<tr><td>${a}°</td><td>${fmt(st.rcs_dBsm[i])}</td><td>${fmt(hv)}</td><td>${dv == null ? '–' : fmt(dv)}</td><td class="${st.rcs_dBsm[i] <= st.target_dBsm ? 'okc' : 'badc'}">${st.rcs_dBsm[i] <= st.target_dBsm ? '✓' : '✗'}</td></tr>`;
    }).join('') + (val.available ? `<tr><td colspan="5" class="muted">Hertzon ${esc(val.hertzonVersion || '')}: full-wave validation below; ${esc(val.note || '')}</td></tr>` : `<tr><td colspan="5" class="muted">${esc(val.note || 'Hertzon validation not available for this run')}</td></tr>`)
    : '<tr><td class="muted">No RCS data (stealth disabled).</td></tr>';
  const genes = [].concat(result.config.genes);
  const extra = [['Semi-axes a / b / c', `${fmt(g.a)} / ${fmt(g.b)} / ${fmt(g.c)} m`], ['CG position', `[${[].concat(g.cg_m).map(fmt).join(', ')}] m`],
    ['Node / engine positions', g.layout ? `${g.nNodes} engines${g.nNodes % 2 ? ' (nose + wing pairs)' : ' on the wing'}, inner pair at ${fmt(100 * g.engineSpan)} % semi-span` : `${g.nNodes} on latitude ${fmt(g.nodeLat_deg)}°`], ['Envelope / fuselage volume', `${fmt(p.volume_m3)} m³`], ['Surface area', `${fmt(p.area_m2)} m²`],
    ['Fineness / Cd', `${fmt(p.fineness)} / ${fmt(p.Cd)}`], ['Min shell / skin thickness', `${fmt(p.tMin_mm)} mm`], ['Gross mass', `${fmt(p.grossMass_kg)} kg`],
    ['Thrust / weight', fmt(p.thrustToWeight)], ['Stability margin', fmt(p.stabilityMargin)]];
  // Model-specific rows: only the fields MATLAB actually sent for this model.
  const src = { p, g, w: g.wing || {} };
  for (const [s, k, label, unit] of DERIVED_OPT) if (src[s][k] != null) extra.push([`${label}${unit ? ` (${unit})` : ''}`, fmt(src[s][k])]);
  const t = g.tail;
  if (t) extra.push(['Horizontal / vertical tail area', `${fmt(t.S_h_m2)} / ${fmt(t.S_v_m2)} m²`], ['Tail volume coeff. V_H / V_V', `${fmt(t.V_H)} / ${fmt(t.V_V)}`],
    ['Tail arm', `${fmt(t.arm_m)} m`], ['Required V_V (engine-out)', fmt(t.V_V_required)]);
  const cs = g.controlSurfaces ? [].concat(g.controlSurfaces) : [];
  const nodes = Array.isArray(g.nodes_m?.[0]) ? g.nodes_m : [g.nodes_m];
  $('paramTable').innerHTML = '<tr><th>Gene</th><th>Value</th><th>lb</th><th>ub</th></tr>'
    + genes.map((gn, i) => `<tr><td title="${esc(gn.help)}">${esc(gn.label)} <span class="muted">${esc(gn.unit)}</span></td><td><b>${fmt([].concat(b.genome)[i])}</b></td><td>${fmt(gn.lb)}</td><td>${fmt(gn.ub)}</td></tr>`).join('')
    + '<tr><th>Derived</th><th colspan="3">Value</th></tr>' + extra.map(([k, v]) => `<tr><td>${k}</td><td colspan="3">${v}</td></tr>`).join('')
    + (cs.length ? '<tr><th>Control surface</th><th>on / span (m)</th><th>chord %</th><th>area (m²)</th></tr>'
      + cs.map((c) => `<tr><td>${esc(c.name)}</td><td>${esc(c.part)} / ${fmt(c.span_m)}</td><td>${fmt(100 * c.chordFrac)}</td><td>${fmt(c.area_m2)}</td></tr>`).join('') : '')
    + '<tr><th>Node/engine</th><th>x (m)</th><th>y (m)</th><th>z (m)</th></tr>' + nodes.map((n, i) => `<tr><td>#${i + 1}</td><td>${fmt(n[0])}</td><td>${fmt(n[1])}</td><td>${fmt(n[2])}</td></tr>`).join('');
  $('exports').innerHTML = EXPORTS.map(([f, label]) => `<a href="/api/runs/${id}/files/${f}" download>${esc(label)}</a>`).join('')
    + `<a href="/api/runs/${id}/files/report.html?inline" target="_blank" rel="noopener">Open report ↗</a>`;
  renderSeedReport(result.seedReport, result);
  const h = result.history;
  bestConvChart.set([].concat(h.generation), [{ name: 'best', values: [].concat(h.bestFitness), color: seriesColor(0) }, { name: 'mean', values: [].concat(h.meanFitness), color: seriesColor(1) }]);
}
// Published figures of each seeded reference UAV vs what this model predicts for its (clipped) genome.
const SEED_ROWS = [['altitude / ceiling', 'ceiling_m', 'altitude_m', 'm'], ['range', 'range_km', 'range_km', 'km'], ['speed: published cruise vs predicted max', 'cruiseSpeed_ms', 'speed_ms', 'm/s'],
  ['speed: published max vs predicted max', 'maxSpeed_ms', 'speed_ms', 'm/s'], ['endurance', 'endurance_h', 'endurance_h', 'h'], ['MTOW vs predicted gross mass', 'mtow_kg', 'grossMass_kg', 'kg']];
// Seeds are evaluated at their published payload, so payload is an input there, not a prediction.
function renderSeedReport(report, runResult) {
  const seeds = [].concat(report ?? []);
  if (!seeds.length) { $('seedTable').innerHTML = '<tr><td class="muted">No seed designs in this run.</td></tr>'; return; }
  const bestPerf = runResult?.best?.performance || {};
  const bestRcs = runResult?.best?.stealth || {};
  const freq = Number(runResult?.config?.stealth?.frequency_GHz ?? 3);
  const baselineBand = (s) => {
    const bands = [].concat(s.baselineRcs?.bands ?? []);
    return bands.find((b) => Math.abs(Number(b.frequency_GHz) - freq) < 1e-6) || bands[0] || null;
  };
  $('seedTable').innerHTML = seeds.map((s) => {
    const pub = s.published || {}; const pred = s.predicted || {}; const clipped = [].concat(s.clipped ?? []);
    let rows = SEED_ROWS.filter(([, pk]) => pub[pk] != null).map(([label, pk, qk, u]) =>
      `<tr><td>${esc(label)} <span class="muted">${u}</span></td><td>${fmt(pub[pk])}</td><td>${fmt(pred[qk])}</td><td>${fmt(bestPerf[qk])}</td></tr>`).join('');
    const pr = s.predictedRcs || {};
    const band = baselineBand(s);
    rows += [].concat(pr.angles_deg ?? []).map((a, i) => {
      const br = [].concat(band?.angles ?? []).find((r) => Number(r.angle_deg) === Number(a));
      const bi = [].concat(bestRcs.angles_deg ?? []).indexOf(a);
      const baseText = br ? `${fmt(br.sigma_dbsm)} dBsm${br.converged === true ? '' : ' (non-conv.)'}` : 'n/a';
      return `<tr><td>RCS ${fmt(a)}° <span class="muted">dBsm</span></td><td>${baseText}</td><td>${fmt(pr.rcs_dBsm?.[i])}</td><td>${bi >= 0 ? fmt(bestRcs.rcs_dBsm?.[bi]) : 'n/a'}</td></tr>`;
    }).join('');
    return `<tr><th colspan="4" style="text-align:left">${esc(s.name || s.id)} <span class="muted">· evaluated at ${fmt(s.predictedAtPayload_kg)} kg payload · fitness ${fmt(s.fitness)} · rank in gen 1: ${esc(s.rankGen1 ?? '–')}${clipped.length ? ` · clipped: ${esc(clipped.join(', '))}` : ' · no genes clipped'}</span></th></tr>
      <tr><th>Metric</th><th>Historical / published${band ? ' (mesh RCS)' : ''}</th><th>Seed genome predicted</th><th>Evolved best predicted</th></tr>${rows}`;
  }).join('');
}
$('btnShot').onclick = () => { if (!viewBest) return; const a = document.createElement('a'); a.href = viewBest.png(); a.download = `${bestRunId || 'design'}_3d.png`; a.click(); };
$('btnFitBest').onclick = () => viewBest?.fit();
$('btnFitLive').onclick = () => viewLive?.fit();

// ---------- runs list + comparison ------------------------------------------------------
async function refreshRuns() {
  let runs;
  try { runs = await api('GET', '/api/runs'); } catch (e) { $('runsTable').innerHTML = `<tr><td>${esc(e.message)}</td></tr>`; return; }
  $('runsTable').innerHTML = '<tr><th>Compare</th><th>Name</th><th>Status</th><th>Generations</th><th>Best fitness</th><th>Created</th><th></th></tr>' + runs.map((r) => `
    <tr><td><input type="checkbox" data-id="${r.id}" ${compareSel.includes(r.id) ? 'checked' : ''} ${r.bestFitness == null ? 'disabled' : ''} aria-label="compare ${esc(r.name)}"></td>
    <td>${r.bestFitness != null ? `<a data-open="${r.id}">${esc(r.name)}</a>` : esc(r.name)} <span class="muted">${r.id}</span></td>
    <td title="${esc(r.message)}">${esc(r.status)}</td><td>${r.generationsCompleted ?? r.gen ?? ''}</td><td>${fmt(r.bestFitness)}</td>
    <td>${r.createdUtc ? new Date(r.createdUtc).toLocaleString() : ''}</td>
    <td>${r.resumable && ['aborted', 'error'].includes(r.status) ? `<button class="small" data-resume="${r.id}">Resume</button>` : ''}</td></tr>`).join('');
}
$('runsTable').addEventListener('click', async (e) => {
  const t = e.target;
  if (t.dataset.open) { await showBest(t.dataset.open); selectTab('best'); }
  if (t.dataset.resume) { if (LIVE_STATES.includes(runStatus)) { showBanner('Another run is active.'); return; } await attachRun(t.dataset.resume); await control('resume')(); selectTab('live'); }
  if (t.dataset.id) {
    const i = compareSel.indexOf(t.dataset.id);
    if (t.checked && i < 0) { if (compareSel.length >= 8) { t.checked = false; showBanner('Compare at most 8 runs.'); return; } compareSel.push(t.dataset.id); }
    if (!t.checked && i >= 0) compareSel.splice(i, 1);
    renderCompare();
  }
});
async function renderCompare() {
  const data = await Promise.all(compareSel.map((id) => api('GET', `/api/runs/${id}`).catch(() => null)));
  const ok = data.map((d, i) => d?.result && { ...d, color: seriesColor(i) }).filter(Boolean); // color follows selection slot
  compareChart.set([], ok.map((d) => ({ name: d.job?.name || d.id, x: [].concat(d.result.history.generation), values: [].concat(d.result.history.bestFitness), color: d.color })));
  const rows = [['Model', (d) => d.result.config.vehicleModel || 'airship'], ['Status', (d) => d.result.status], ['Generations', (d) => d.result.generationsCompleted], ['Best fitness', (d) => fmt(d.result.bestFitness)],
    ['Population / seed', (d) => `${d.result.config.ea.popSize} / ${d.result.config.ea.seed}`],
    ['R (m)', (d) => fmt(d.result.best.geometry.R)], ['a / b / c (m)', (d) => ['a', 'b', 'c'].map((k) => fmt(d.result.best.geometry[k])).join(' / ')],
    ['Nodes', (d) => d.result.best.geometry.nNodes], ['Shell t (mm)', (d) => fmt(d.result.best.geometry.thickness_mm)],
    ...METRICS.map(([n, k, u]) => [`${n} (${u}) achieved / req.`, (d) => `${fmt(d.result.best.performance[k])} / ${fmt(d.result.config.mission[k])}`]),
    ['Gross mass (kg)', (d) => fmt(d.result.best.performance.grossMass_kg)],
    ...[0, 45, 90].map((a) => [`RCS ${a}° (dBsm)`, (d) => {
      const st = d.result.best.stealth || {}; const i = [].concat(st.angles_deg ?? []).indexOf(a);
      return i >= 0 ? fmt(st.rcs_dBsm[i]) : 'n/a';
    }])];
  $('compareTable').innerHTML = ok.length ? `<tr><th></th>${ok.map((d) => `<th><span class="tooltip-k" style="display:inline-block;width:12px;height:3px;background:${d.color};vertical-align:middle"></span> ${esc(d.job?.name || d.id)}</th>`).join('')}</tr>`
    + rows.map(([k, fn]) => `<tr><td>${k}</td>${ok.map((d) => `<td>${esc(fn(d))}</td>`).join('')}</tr>`).join('') : '<tr><td class="muted">Tick finished runs above to compare them.</td></tr>';
}
$('btnRefreshRuns').onclick = refreshRuns;

// ---------- tabs, config import/export, profiles -----------------------------------------
function selectTab(name) {
  document.querySelectorAll('.tab').forEach((t) => t.classList.toggle('active', t.dataset.tab === name));
  document.querySelectorAll('.tabpane').forEach((p) => p.classList.toggle('active', p.id === `tab-${name}`));
  if (name === 'runs') refreshRuns();
}
document.querySelectorAll('.tab').forEach((t) => { t.onclick = () => selectTab(t.dataset.tab); });
$('btnClearLog').onclick = () => { $('log').innerHTML = ''; };
$('btnCfgExport').onclick = () => download('uav_config.json', JSON.stringify(readConfig().cfg, null, 2));
$('cfgFile').onchange = async (e) => { try { const c = await readFile(e.target); if (typeof c !== 'object' || !c.ea) throw new Error('Not a config file (missing "ea")'); applyConfig({ vehicleModel: 'airship', ...c }); hideBanner(); } catch (err) { showBanner(err.message); } };
const defaultConfig = () => ({ ...defaults, genes: defaults.models[defaults.vehicleModel].genes, seedDesigns: [] });
$('btnCfgReset').onclick = () => applyConfig(defaultConfig());
$('btnProfileSave').onclick = () => {
  const name = $('profileName').value.trim(); if (!name) { showBanner('Enter a profile name.'); return; }
  const p = profiles(); p[name] = currentProfile(); localStorage.setItem(PROFILE_KEY, JSON.stringify(p)); refreshProfiles(); $('profileSelect').value = name; hideBanner();
};
$('btnProfileLoad').onclick = () => { const p = profiles()[$('profileSelect').value]; if (p) applyProfile(p); };
$('btnProfileDelete').onclick = () => { const n = $('profileSelect').value; if (!n || !confirm(`Delete profile "${n}"?`)) return; const p = profiles(); delete p[n]; localStorage.setItem(PROFILE_KEY, JSON.stringify(p)); refreshProfiles(); };
$('btnProfileExport').onclick = () => download(`mission_${($('profileName').value.trim() || 'profile').replace(/\W+/g, '_')}.json`, JSON.stringify(currentProfile(), null, 2));
$('profileFile').onchange = async (e) => { try { applyProfile(await readFile(e.target)); hideBanner(); } catch (err) { showBanner(err.message); } };
$('fastMode').onchange = () => { if ($('fastMode').checked) showBanner(`Fast mode: next run uses population ${defaults.fastMode.popSize} and ${defaults.fastMode.generations} generations, and skips final full-wave validation. Your settings are unchanged.`, 'info'); else hideBanner(); };

// ---------- boot -------------------------------------------------------------------------
(async () => {
  try { defaults = await api('GET', '/api/defaults'); } catch (e) { showBanner(e.message); return; }
  buildForms(); await loadReferences(); await loadBlueprints(); applyConfig(defaultConfig()); refreshProfiles(); setStatus('idle');
  resetLive(); connectEvents(); refreshRuns();
})();
