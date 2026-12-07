// Minimal canvas charts (no dependencies): line chart with crosshair tooltip,
// horizontal bar chart with a 100 % reference line. Display only.
const css = (v) => getComputedStyle(document.documentElement).getPropertyValue(v).trim();
export const seriesColor = (i) => css(`--series-${(i % 8) + 1}`);
const P_MIN_W = 200; // skip drawing while the canvas is hidden/zero-width
const tip = () => document.getElementById('tooltip');
const fmt = (v) => (typeof v !== 'number' || !isFinite(v) ? '–' : Math.abs(v) >= 1e4 || (Math.abs(v) < 1e-3 && v !== 0) ? v.toExponential(2) : +v.toPrecision(4) + '');

function setup(canvas) {
  const dpr = window.devicePixelRatio || 1;
  const w = canvas.clientWidth; const h = canvas.clientHeight;
  if (canvas.width !== w * dpr || canvas.height !== h * dpr) { canvas.width = w * dpr; canvas.height = h * dpr; }
  const ctx = canvas.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  ctx.font = '11px Segoe UI, sans-serif';
  return { ctx, w, h };
}

function niceTicks(lo, hi, n = 5) {
  const step0 = (hi - lo) / n || 1;
  const mag = 10 ** Math.floor(Math.log10(step0));
  const step = [1, 2, 5, 10].map((m) => m * mag).find((s) => s >= step0);
  const out = [];
  for (let v = Math.ceil(lo / step) * step; v <= hi + 1e-12; v += step) out.push(+v.toPrecision(12));
  return out;
}

export class LineChart {
  /** @param {HTMLCanvasElement} canvas @param {{log?:boolean, xLabel?:string}} opts */
  constructor(canvas, opts = {}) {
    this.c = canvas; this.opts = opts; this.x = []; this.series = []; this.hover = null; this.pending = false;
    canvas.addEventListener('mousemove', (e) => { this.hover = e.offsetX; this.draw(); });
    canvas.addEventListener('mouseleave', () => { this.hover = null; tip().classList.add('hidden'); this.draw(); });
    new ResizeObserver(() => this.request()).observe(canvas);
  }
  /** series: [{name, values:[...], color, x?:[...] }] (x defaults to shared x) */
  set(x, series) { this.x = x; this.series = series; this.request(); }
  request() { if (!this.pending) { this.pending = true; requestAnimationFrame(() => { this.pending = false; this.draw(); }); } }

  draw() {
    const { ctx, w, h } = setup(this.c);
    if (w < P_MIN_W) return;
    const log = !!this.opts.log;
    const tr = (v) => (log ? Math.log10(Math.max(v, 1e-6)) : v);
    const P = { l: 56, r: 12, t: this.series.length > 1 ? 22 : 8, b: 26 };
    const all = this.series.flatMap((s) => (s.x || this.x).map((xv, i) => [xv, s.values[i]])).filter(([, v]) => v != null && isFinite(v));
    ctx.fillStyle = css('--text-muted');
    if (!all.length) { ctx.fillText('waiting for data…', P.l, h / 2); return; }
    let x0 = Math.min(...all.map((p) => p[0])); let x1 = Math.max(...all.map((p) => p[0]));
    if (x1 === x0) x1 = x0 + 1;
    let y0 = Math.min(...all.map((p) => tr(p[1]))); let y1 = Math.max(...all.map((p) => tr(p[1])));
    if (log) { y0 = Math.floor(y0); y1 = Math.ceil(y1); if (y1 === y0) y1 += 1; } else { const pad = (y1 - y0) * 0.08 || 1; y0 -= pad; y1 += pad; }
    const X = (v) => P.l + ((v - x0) / (x1 - x0)) * (w - P.l - P.r);
    const Y = (v) => h - P.b - ((tr(v) - y0) / (y1 - y0)) * (h - P.t - P.b);

    // recessive grid + axes labels
    ctx.strokeStyle = css('--border'); ctx.lineWidth = 1; ctx.fillStyle = css('--text-muted');
    const yt = log ? Array.from({ length: y1 - y0 + 1 }, (_, i) => 10 ** (y0 + i)) : niceTicks(y0, y1);
    ctx.textAlign = 'right'; ctx.textBaseline = 'middle';
    for (const v of yt) { const y = Y(v); ctx.beginPath(); ctx.moveTo(P.l, y); ctx.lineTo(w - P.r, y); ctx.stroke(); ctx.fillText(fmt(v), P.l - 6, y); }
    ctx.textAlign = 'center'; ctx.textBaseline = 'top';
    for (const v of niceTicks(x0, x1, 6)) ctx.fillText(fmt(v), X(v), h - P.b + 6);

    // series: 2px lines
    this.series.forEach((s) => {
      const xs = s.x || this.x;
      ctx.strokeStyle = s.color; ctx.lineWidth = 2; ctx.lineJoin = 'round'; ctx.beginPath();
      let started = false;
      xs.forEach((xv, i) => { const v = s.values[i]; if (v == null || !isFinite(v)) return; const px = X(xv); const py = Y(v); if (started) ctx.lineTo(px, py); else { ctx.moveTo(px, py); started = true; } });
      ctx.stroke();
    });
    // legend (>= 2 series)
    if (this.series.length > 1) {
      let lx = P.l; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
      for (const s of this.series) {
        ctx.fillStyle = s.color; ctx.fillRect(lx, 9, 14, 3);
        ctx.fillStyle = css('--text-secondary'); ctx.fillText(s.name, lx + 18, 10);
        lx += 26 + ctx.measureText(s.name).width;
      }
    }
    // crosshair + tooltip
    if (this.hover != null && this.hover >= P.l) {
      const xv = x0 + ((this.hover - P.l) / (w - P.l - P.r)) * (x1 - x0);
      ctx.strokeStyle = css('--text-muted'); ctx.beginPath(); ctx.moveTo(this.hover, P.t); ctx.lineTo(this.hover, h - P.b); ctx.stroke();
      const rows = this.series.map((s) => {
        const xs = s.x || this.x; if (!xs.length) return null;
        let k = 0; let best = Infinity;
        xs.forEach((v, i) => { const d = Math.abs(v - xv); if (d < best) { best = d; k = i; } });
        const v = s.values[k];
        if (v != null && isFinite(v)) { ctx.fillStyle = s.color; ctx.beginPath(); ctx.arc(X(xs[k]), Y(v), 4, 0, 7); ctx.fill(); ctx.strokeStyle = css('--surface-1'); ctx.lineWidth = 2; ctx.stroke(); }
        return `<div><span class="k" style="background:${s.color}"></span>${s.name}: <b>${fmt(v)}</b> <span style="opacity:.6">@ ${xs[k]}</span></div>`;
      }).filter(Boolean);
      const r = this.c.getBoundingClientRect(); const t = tip();
      t.innerHTML = `<div style="opacity:.7">${this.opts.xLabel || 'generation'} ≈ ${Math.round(xv)}</div>${rows.join('')}`;
      t.style.left = `${Math.min(r.left + this.hover + 14, window.innerWidth - 240)}px`; t.style.top = `${r.top + 10}px`;
      t.classList.remove('hidden');
    }
  }
}

/** Horizontal bars of achieved/requested %, with a 100 % reference line. */
export class BarChart {
  constructor(canvas) { this.c = canvas; this.rows = []; new ResizeObserver(() => this.draw()).observe(canvas); }
  /** rows: [{label, pct, text}] */
  set(rows) { this.rows = rows; this.draw(); }
  draw() {
    const { ctx, w, h } = setup(this.c);
    if (!this.rows.length || w < P_MIN_W) return;
    const P = { l: 110, r: 70, t: 8, b: 18 };
    const max = Math.max(150, ...this.rows.map((r) => Math.min(r.pct, 400)));
    const X = (p) => P.l + (Math.min(Math.max(p, 0), max) / max) * (w - P.l - P.r);
    const bh = Math.min(22, (h - P.t - P.b) / this.rows.length - 6);
    this.rows.forEach((r, i) => {
      const y = P.t + i * (bh + 6);
      ctx.fillStyle = css('--series-1');
      const x1 = X(r.pct); const rad = Math.max(0, Math.min(4, (x1 - P.l) / 2, bh / 2));
      ctx.beginPath(); ctx.moveTo(P.l, y); ctx.lineTo(x1 - rad, y); ctx.arcTo(x1, y, x1, y + rad, rad); ctx.lineTo(x1, y + bh - rad); ctx.arcTo(x1, y + bh, x1 - rad, y + bh, rad); ctx.lineTo(P.l, y + bh); ctx.fill();
      ctx.fillStyle = css('--text-secondary'); ctx.textAlign = 'right'; ctx.textBaseline = 'middle'; ctx.fillText(r.label, P.l - 8, y + bh / 2);
      ctx.fillStyle = css('--text-primary'); ctx.textAlign = 'left'; ctx.fillText(`${fmt(r.pct)} %`, x1 + 6, y + bh / 2);
    });
    const xr = X(100);
    ctx.strokeStyle = css('--text-primary'); ctx.setLineDash([4, 3]); ctx.beginPath(); ctx.moveTo(xr, P.t - 4); ctx.lineTo(xr, h - P.b + 2); ctx.stroke(); ctx.setLineDash([]);
    ctx.fillStyle = css('--text-muted'); ctx.textAlign = 'center'; ctx.textBaseline = 'top'; ctx.fillText('100 % = requested', xr, h - P.b + 4);
  }
}

/** Polar RCS plot: angle (deg) around the circle, dBsm radial. */
export class RcsChart {
  constructor(canvas) { this.c = canvas; this.data = null; this.opts = {}; new ResizeObserver(() => this.draw()).observe(canvas); }
  /** set({angles:[deg], values:[dBsm], target?:dBsm, source?:string}) */
  set(data) { this.data = data; this.draw(); }
  draw() {
    const { ctx, w, h } = setup(this.c);
    if (w < P_MIN_W || !this.data) return;
    const { angles = [], values = [], target } = this.data;
    const cx = w / 2; const cy = h / 2 + 4; const R = Math.min(w, h) * 0.38;
    const all = values.filter((v) => v != null && isFinite(v)).concat(target != null && isFinite(target) ? [target] : []);
    if (!all.length) { ctx.fillStyle = css('--text-muted'); ctx.fillText('waiting for RCS…', 10, h / 2); return; }
    let lo = Math.floor(Math.min(...all) - 2); let hi = Math.ceil(Math.max(...all) + 2);
    if (hi - lo < 4) hi = lo + 4;
    const rad = (db) => R * (db - lo) / (hi - lo);
    const pt = (a, db) => { const t = (a * Math.PI) / 180; return [cx + rad(db) * Math.cos(t), cy - rad(db) * Math.sin(t)]; };
    ctx.strokeStyle = css('--border'); ctx.fillStyle = css('--text-muted'); ctx.lineWidth = 1;
    for (let k = 0; k <= 4; k++) {
      const r = R * k / 4;
      ctx.beginPath(); ctx.arc(cx, cy, r, 0, 2 * Math.PI); ctx.stroke();
      ctx.textAlign = 'left'; ctx.textBaseline = 'middle'; ctx.fillText(`${Math.round(lo + (hi - lo) * k / 4)}`, cx + r + 3, cy);
    }
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    for (const a of [0, 45, 90, 135, 180, 225, 270, 315]) {
      const [x, y] = pt(a, hi);
      ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(x, y); ctx.stroke();
      const [lx, ly] = pt(a, lo - (hi - lo) * 0.12);
      ctx.fillText(`${a}°`, lx, ly);
    }
    if (target != null && isFinite(target)) {
      ctx.strokeStyle = css('--danger'); ctx.setLineDash([4, 3]);
      ctx.beginPath(); ctx.arc(cx, cy, rad(target), 0, 2 * Math.PI); ctx.stroke(); ctx.setLineDash([]);
    }
    ctx.strokeStyle = css('--series-2'); ctx.lineWidth = 2; ctx.beginPath();
    const pts = angles.map((a, i) => pt(a, values[i])).filter((p, i) => values[i] != null && isFinite(values[i]));
    pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
    if (pts.length) { const [x, y] = pts[0]; ctx.lineTo(x, y); ctx.stroke(); }
    ctx.fillStyle = css('--series-1');
    pts.forEach(([x, y]) => { ctx.beginPath(); ctx.arc(x, y, 3, 0, 7); ctx.fill(); });
    ctx.fillStyle = css('--text-secondary'); ctx.textAlign = 'left'; ctx.textBaseline = 'top';
    const src = this.data.source ? ` · ${this.data.source}` : '';
    ctx.fillText(`${lo}…${hi} dBsm${src}`, 8, 6);
  }
}

export { fmt };
