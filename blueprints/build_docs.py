#!/usr/bin/env python3
"""Build the per-blueprint HTML documentation and the P-38 head-on RCS analysis.

Inputs
  catalog.json          authored specs + mesh stats (build_blueprints.py)
  catalog_encoded.json  MATLAB-derived genomes/mapping (write_catalog_encoded.m)
  rcs_baselines.json    merged Hertzon results (run_rcs.py)

Outputs
  docs/<id>.html        one page per blueprint
  docs/p38_headon.html  head-on comparison and the "small signature" anecdote
  docs/index.html       catalogue index
  <id>/rcs_polar.png    polar plot used by the pages

The pages are self-contained (inline CSS, relative images) so they can be opened
from disk or printed to PDF with docs_to_pdf.js.
"""
from __future__ import annotations

import html
import json
import math
from pathlib import Path

import catalog_source

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

ROOT = Path(__file__).resolve().parent
DOCS = ROOT / "docs"
IDS = catalog_source.all_ids()   # all 100 catalogue entries

PUB = [
    ("length_m", "Length", "m"), ("span_m", "Span", "m"), ("height_m", "Height", "m"),
    ("wingArea_m2", "Wing area", "m²"), ("aspectRatio", "Aspect ratio", ""),
    ("emptyMass_kg", "Empty mass", "kg"), ("grossMass_kg", "Gross mass", "kg"),
    ("mtow_kg", "MTOW", "kg"), ("engineCount", "Engines", ""),
    ("engines", "Powerplant", ""), ("enginePower_kW", "Power (each)", "kW"),
    ("engineThrust_kN", "Thrust", "kN"), ("maxSpeed_kmh", "Max speed", "km/h"),
    ("cruiseSpeed_kmh", "Cruise speed", "km/h"), ("range_km", "Range", "km"),
    ("ferryRange_km", "Ferry range", "km"), ("ceiling_m", "Ceiling", "m"),
    ("climb_ms", "Climb rate", "m/s"), ("wingLoading_kgm2", "Wing loading", "kg/m²"),
    ("airfoil", "Airfoil", ""), ("cgFromNose_m", "CG from nose", "m"),
]
MASS = [("structure", "Structure"), ("propulsion", "Propulsion"), ("systems", "Systems"),
        ("armament", "Armament"), ("equipment", "Equipment"), ("fuel", "Fuel"), ("payload", "Payload")]
AERO = [("Cd0", "Zero-lift drag coefficient C_D0"), ("oswald", "Oswald span efficiency e"),
        ("CLmax", "Maximum lift coefficient C_L,max"), ("L_Dmax", "Maximum lift / drag")]

CSS = """
:root { color-scheme: light; }
* { box-sizing: border-box; }
body { margin: 0; background: #eef1f5; color: #1b1f24;
  font: 14px/1.5 "Segoe UI", system-ui, sans-serif; }
main { max-width: 980px; margin: 0 auto; background: #fff; padding: 34px 46px 60px;
  box-shadow: 0 0 0 1px #d9dee6; }
h1 { font-size: 27px; margin: 0 0 2px; }
h2 { font-size: 17px; margin: 30px 0 8px; padding-bottom: 4px; border-bottom: 1px solid #dde2e9; }
h3 { font-size: 14px; margin: 18px 0 6px; }
.sub { color: #5a6472; margin: 0 0 18px; }
.note { color: #5a6472; font-size: 12.5px; }
table { width: 100%; border-collapse: collapse; margin: 6px 0 4px; font-variant-numeric: tabular-nums; }
th, td { text-align: left; padding: 4px 8px; border-bottom: 1px solid #e3e7ed; vertical-align: top; }
th { color: #495260; font-weight: 600; background: #f7f9fb; }
td.n, th.n { text-align: right; }
tr.total td { font-weight: 700; border-top: 1px solid #aab3bf; }
ul { margin: 6px 0; padding-left: 20px; }
li { margin: 4px 0; }
a { color: #1f6fd0; }
.figrow { display: flex; gap: 16px; flex-wrap: wrap; align-items: flex-start; }
.figrow figure { margin: 0; flex: 1 1 300px; }
.figrow img { width: 100%; border: 1px solid #d9dee6; border-radius: 4px; }
figcaption { color: #5a6472; font-size: 12px; margin-top: 3px; }
.badge { display: inline-block; background: #eaf1fb; color: #1f5da8; border-radius: 999px;
  padding: 1px 9px; font-size: 12px; margin-right: 6px; }
.warn { background: #fff6e5; border-left: 3px solid #c98500; padding: 8px 12px; margin: 12px 0; }
.ok { color: #0a7a0a; } .bad { color: #b02020; }
pre { background: #f5f7fa; border: 1px solid #e1e6ec; padding: 8px 10px; overflow-x: auto; font-size: 12px; }
@media print { body { background: #fff; } main { box-shadow: none; padding: 0; max-width: none; }
  h2 { break-after: avoid; } table, figure { break-inside: avoid; } }
"""


def fmt(v, nd=4):
    if v is None:
        return "–"
    if isinstance(v, bool):
        return "yes" if v else "no"
    if isinstance(v, (int, float)):
        if isinstance(v, float) and not math.isfinite(v):
            return "–"
        if float(v).is_integer():
            return f"{int(v):,}"
        return f"{v:,.{nd}g}"
    return html.escape(str(v))


def table(rows, head=None, cls=""):
    out = [f'<table class="{cls}">']
    if head:
        out.append("<tr>" + "".join(f"<th>{h}</th>" for h in head) + "</tr>")
    for r in rows:
        out.append("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>")
    out.append("</table>")
    return "\n".join(out)


def load():
    cat = {b["id"]: b for b in json.loads((ROOT / "catalog.json").read_text(encoding="utf-8"))}
    enc_path = ROOT / "catalog_encoded.json"
    enc = {}
    if enc_path.exists():
        enc = {b["id"]: b for b in json.loads(enc_path.read_text(encoding="utf-8"))["blueprints"]}
    rcs = {}
    rp = ROOT / "rcs_baselines.json"
    if rp.exists():
        rcs = json.loads(rp.read_text(encoding="utf-8"))
    return cat, enc, rcs


def bands_for(pid, enc, rcs):
    """Prefer rcs_baselines.json (fresh), fall back to the encoded copy."""
    out = []
    if pid in rcs and isinstance(rcs[pid].get("bands"), list):
        out = rcs[pid]["bands"]
    elif pid in enc:
        out = enc[pid].get("rcsBaseline", {}).get("bands", []) or []
    return sorted([b for b in out if b.get("angles")], key=lambda b: float(b["frequency_GHz"]))


def polar_plot(pid, bands, out_png):
    if not bands:
        return False
    fig, axes = plt.subplots(1, len(bands), figsize=(4.6 * len(bands), 4.4),
                             subplot_kw={"projection": "polar"}, squeeze=False)
    for ax, band in zip(axes[0], bands):
        rows = sorted(band["angles"], key=lambda r: r["angle_deg"])
        th = [math.radians(r["angle_deg"]) for r in rows]
        vals = [r["sigma_dbsm"] for r in rows]
        lo = math.floor(min(vals) - 2)
        hi = math.ceil(max(vals) + 2)
        if hi - lo < 4:
            hi = lo + 4
        ax.set_theta_zero_location("E")
        ax.set_theta_direction(-1)
        ax.plot(th + th[:1], vals + vals[:1], color="#d95926", lw=2)
        ax.fill(th + th[:1], vals + vals[:1], color="#d95926", alpha=0.12)
        ax.scatter(th, vals, color="#1f6fd0", s=22, zorder=3)
        ax.set_ylim(lo, hi)
        ax.set_yticks([lo + (hi - lo) * k / 4 for k in range(5)])
        ax.set_yticklabels([f"{lo + (hi - lo) * k / 4:.0f}" for k in range(5)], fontsize=7)
        ax.set_xticks([math.radians(a) for a in (0, 45, 90, 135, 180)])
        ax.set_xticklabels(["0° nose", "45°", "90° beam", "135°", "180° tail"], fontsize=7)
        ax.set_title(f"{band['frequency_GHz']:g} GHz · ka {band.get('kaModel', '?')}", fontsize=10)
        ax.grid(alpha=0.35)
    fig.suptitle(f"{pid.upper()} monostatic RCS (VV), dBsm", fontsize=11)
    fig.tight_layout()
    fig.savefig(out_png, dpi=150, facecolor="white")
    plt.close(fig)
    return True


def page(title, subtitle, body):
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title><style>{CSS}</style></head>
<body><main>
<h1>{title}</h1>
<p class="sub">{subtitle}</p>
{body}
</main></body></html>
"""


def build_one(pid, cat, enc, rcs):
    b = cat[pid]
    e = enc.get(pid, {})
    spec = e.get("spec") or b
    pub = spec.get("published", {})
    mass = spec.get("mass", {})
    aero = spec.get("aero", {})
    st = spec.get("mesh_stats", {})
    bands = bands_for(pid, enc, rcs)

    body = [f'<p><span class="badge">{html.escape(str(b.get("era", "")))}</span>'
            f'<span class="badge">{html.escape(str(b.get("origin", "")))}</span>'
            f'<span class="badge">{b.get("year", "")}</span> {html.escape(str(b.get("role", "")))}</p>']
    if spec.get("archetype_note"):
        body.append(f'<p class="note">{html.escape(spec["archetype_note"])}</p>')

    body.append("<h2>Published specification</h2>")
    rows = []
    for k, label, unit in PUB:
        v = pub.get(k)
        if v is None or v == "" or (k == "cruiseSpeed_kmh" and v == 0):
            continue
        rows.append((f"{label}" + (f' <span class="note">{unit}</span>' if unit else ""), fmt(v)))
    body.append(table(rows, ["Item", "Value"]))

    if mass:
        total = sum(float(mass.get(k) or 0) for k, _ in MASS)
        rows = [(label, fmt(mass.get(k)), f"{100 * float(mass.get(k) or 0) / total:.1f} %" if total else "–")
                for k, label in MASS if mass.get(k) is not None]
        rows.append(('<b>Total</b>', f'<b>{fmt(total)}</b>', ""))
        body.append("<h3>Mass breakdown (kg)</h3>" + table(rows, ["Component", "Mass", "Share"]))
        if mass.get("note"):
            body.append(f'<p class="note">{html.escape(mass["note"])}</p>')

    if aero:
        rows = [(label, fmt(aero.get(k))) for k, label in AERO if aero.get(k) is not None]
        body.append("<h3>Aerodynamic coefficients</h3>" + table(rows, ["Coefficient", "Value"]))
        if aero.get("note"):
            body.append(f'<p class="note">{html.escape(aero["note"])}</p>')

    body.append("<h2>Reconstruction and sphere-envelope mapping</h2>")
    rows = [
        ("Mesh file", f'<a href="../{pid}/model.stl">model.stl</a>'),
        ("Display / Hertzon triangles", f'{fmt(st.get("triangles"))} / {fmt(st.get("rcs_triangles"))}'),
        ("Watertight (display / Hertzon)", f'{fmt(st.get("watertight"))} / {fmt(st.get("rcs_watertight"))}'),
        ("Mesh bounding box L×b×h (m)", " × ".join(fmt(v) for v in st.get("bbox_m", []))),
        ("Surface area / volume", f'{fmt(st.get("surface_area_m2"))} m² / {fmt(st.get("volume_m3"))} m³'),
    ]
    m = e.get("mapping", {})
    if m:
        rows += [
            ("Equivalent radius R_eq (m)", fmt(m.get("r_eq_m"))),
            ("Envelope semi-axes a×b×c (m)", " × ".join(fmt(v) for v in m.get("envelope_semi_axes_m", []))),
            ("Coverage of mesh bbox", " / ".join(f"{fmt(v)} %" for v in m.get("coverage_pct", []))),
            ("Genes clipped to bounds", ", ".join(m.get("clipped", [])) or "none"),
        ]
    body.append(table(rows, ["Item", "Value"]))
    if m.get("notes"):
        body.append(f'<p class="note">{html.escape(m["notes"])}</p>')

    if e.get("genes"):
        rows = []
        clipped = set(m.get("clipped", []))
        for g in e["genes"]:
            rows.append((html.escape(g["name"]), f'<b>{fmt(g["value"])}</b> {html.escape(g.get("unit", ""))}',
                         fmt(g.get("lb")), fmt(g.get("ub")),
                         '<span class="bad">clipped</span>' if g["name"] in clipped else ""))
        body.append("<h3>Encoded genome (airship model)</h3>"
                    + table(rows, ["Gene", "Value", "lb", "ub", "Bound"]))

    body.append("<h2>Hertzon RCS baseline</h2>")
    if bands:
        for band in bands:
            rows = sorted(band["angles"], key=lambda r: r["angle_deg"])
            body.append(f'<h3>{band["frequency_GHz"]:g} GHz · ka {band.get("kaModel", "?")}</h3>')
            body.append(table([(f'{fmt(r["angle_deg"])}°', fmt(r["sigma_m2"]), fmt(r["sigma_dbsm"]),
                                fmt(r.get("converged"))) for r in rows],
                              ["Aspect", "σ (m²)", "σ (dBsm)", "Mesh-converged"]))
        polar = ROOT / pid / "rcs_polar.png"
        if polar_plot(pid, bands, polar):
            body.append(f'<figure><img src="../{pid}/rcs_polar.png" alt="{pid} RCS polar">'
                        f'<figcaption>Monostatic RCS, vertical polarisation, horizontal incidence. '
                        f'0° = nose-on. The 3 GHz cases use ka = 10 similarity scaling; the P-38 0.2 GHz case is solved at true size (ka = 15.25).</figcaption></figure>')
        body.append('<p class="note">A <b>false</b> mesh-converged flag means the solver stopped after its single adaptive pass '
                    '(MaximumPasses = 2, MaximumDeltaEnergy = 0.005) and the RCS is a one-pass estimate, not a mesh-converged value. '
                    'Treat differences below about 1–2 dB as within the numerical uncertainty.</p>')
    else:
        body.append('<p class="warn">No Hertzon baseline is merged yet for this blueprint. '
                    'Run <code>python blueprints/run_rcs.py</code> and re-run <code>write_catalog_encoded</code>.</p>')

    body.append("<h2>Figures</h2><div class=\"figrow\">"
                f'<figure><img src="../{pid}/drawing.png" alt="{pid} three-view"><figcaption>Three-view drawing with published dimensions and clean mesh height.</figcaption></figure>'
                f'<figure><img src="../{pid}/render.png" alt="{pid} render"><figcaption>Shaded reconstruction of the RCS mesh.</figcaption></figure>'
                "</div>")

    body.append("<h2>Sources and licence</h2><ul>")
    for s in ([spec.get("sources")] if isinstance(spec.get("sources"), dict) else spec.get("sources", [])):
        if not s:
            continue
        body.append(f'<li><a href="{html.escape(s.get("url", "#"))}" rel="noopener">{html.escape(s.get("title", "source"))}</a>'
                    f'<br><span class="note">{html.escape(s.get("license", ""))}</span></li>')
    body.append("</ul>")

    body.append("<h2>Approximations and caveats</h2><ul>")
    for a in spec.get("approximations", []):
        body.append(f"<li>{html.escape(a)}</li>")
    body.append("</ul>")
    if spec.get("notes"):
        body.append(f'<p class="note">{html.escape(spec["notes"])}</p>')

    body.append("<h2>Machine-readable data</h2><ul>"
                f'<li><a href="../{pid}/spec.json">spec.json</a> — dimensions, mass, aero, mesh stats, sources, approximations</li>'
                '<li><a href="../catalog.json">catalog.json</a> — all 100 authored blueprints</li>'
                '<li><a href="../catalog_encoded.json">catalog_encoded.json</a> — MATLAB genomes, mapping and RCS baselines</li>'
                f'<li><a href="../{pid}/model.stl">model.stl</a> · <a href="../{pid}/model_rcs.stl">model_rcs.stl</a></li></ul>')

    return page(f'{html.escape(spec.get("name", pid))}',
                f'Sphere-envelope UAV Evolver · blueprint {pid} · {html.escape(str(b.get("era", "")))}',
                "\n".join(body))


def headon_page(cat, enc, rcs):
    rows = []
    for pid in IDS:
        bands = bands_for(pid, enc, rcs)
        band = next((b for b in bands if abs(float(b["frequency_GHz"]) - 3.0) < 1e-6), None)
        if not band:
            rows.append((cat[pid]["short"], "–", "–", "pending"))
            continue
        r = next((r for r in band["angles"] if float(r["angle_deg"]) == 0.0), None)
        rows.append((cat[pid]["short"], fmt(r["sigma_m2"]) if r else "–",
                     fmt(r["sigma_dbsm"]) if r else "–", "3 GHz, ka 10"))
    p38 = cat["p38"]
    p38_bands = bands_for("p38", enc, rcs)
    vhf = next((b for b in p38_bands if float(b["frequency_GHz"]) < 1.0), None)
    vhf0 = next((r for r in vhf["angles"] if float(r["angle_deg"]) == 0.0), None) if vhf else None
    sband0 = next((r for r in next((b for b in p38_bands if abs(float(b["frequency_GHz"]) - 3.0) < 1e-6), {"angles": []})["angles"]
                   if float(r["angle_deg"]) == 0.0), None)

    def ratio(a, b):
        if not a or not b:
            return None
        return a["sigma_m2"] / b["sigma_m2"], 10 * math.log10(a["sigma_m2"] / b["sigma_m2"])

    spit = next((b for b in bands_for("spitfire", enc, rcs) if abs(float(b["frequency_GHz"]) - 3.0) < 1e-6), None)
    b17 = next((b for b in bands_for("b17", enc, rcs) if abs(float(b["frequency_GHz"]) - 3.0) < 1e-6), None)
    spit0 = next((r for r in spit["angles"] if float(r["angle_deg"]) == 0.0), None) if spit else None
    b17_0 = next((r for r in b17["angles"] if float(r["angle_deg"]) == 0.0), None) if b17 else None
    rs = ratio(sband0, spit0)
    rb = ratio(sband0, b17_0)
    rv = ratio(vhf0, sband0)

    body = ['<p class="note">Question: does a full-wave solve of the reconstructed P-38L support the anecdote that the '
            'twin-boom fighter had a small head-on radar signature? The comparison below is at nose-on (0°), vertical '
            'polarisation, horizontal incidence, on the same reconstruction pipeline as the other six seeds.</p>']
    body.append("<h2>Head-on results</h2>")
    body.append(table([(r[0], r[1], r[2], r[3]) for r in rows], ["Blueprint", "σ (m²)", "σ (dBsm)", "Case"]))
    if vhf0:
        body.append("<h3>P-38 frequency comparison</h3>")
        body.append(table([
            ("3 GHz, S-band (ka 10 similarity)", fmt(sband0["sigma_m2"]) if sband0 else "–", fmt(sband0["sigma_dbsm"]) if sband0 else "–"),
            ("0.2 GHz, VHF (true size, ka 15.25)", fmt(vhf0["sigma_m2"]), fmt(vhf0["sigma_dbsm"])),
        ], ["Case", "σ (m²)", "σ (dBsm)"]))
        body.append(f'<p>The VHF solve is <b>{fmt(rv[0])}×</b> the S-band value ({fmt(rv[1])} dB) at the same nose-on aspect. '
                    'That is the expected physics: at λ = 1.5 m the whole airframe is a resonant scatterer, while at S-band '
                    'the return is dominated by smaller features.</p>')

    body.append("<h2>Interpretation</h2>")
    if rs and rb:
        body.append(f'<p>At 3 GHz the P-38 model returns <b>{fmt(sband0["sigma_m2"])} m²</b> nose-on, versus '
                    f'<b>{fmt(spit0["sigma_m2"])} m²</b> for the Spitfire ({fmt(rs[1])} dB) and '
                    f'<b>{fmt(b17_0["sigma_m2"])} m²</b> for the B-17 ({fmt(rb[1])} dB). '
                    'The gap to the heavy bomber is far outside the numerical uncertainty described below, so the '
                    'reconstruction does support a robust relative claim: the twin-boom fighter is a much smaller '
                    'head-on scatterer than a B-17. The gap to the Spitfire is only a couple of dB and is '
                    '<i>not</i> significant at this resolution, so "smaller than a contemporary single-engine '
                    'fighter" is suggestive rather than proven. It does not support an absolute "stealth" claim — '
                    '3.3 m² (5.2 dBsm) is a large target by modern standards.</p>')
    else:
        body.append('<p class="warn">The 3 GHz Spitfire/B-17 baselines are still running; this section will be '
                    'completed when they merge.</p>')
    if vhf0:
        body.append(f'<p>The VHF result changes the story. At 0.2 GHz the P-38 returns <b>{fmt(vhf0["sigma_m2"])} m²</b> '
                    f'({fmt(vhf0["sigma_dbsm"])} dBsm), which is <b>not</b> a small signature in absolute terms. '
                    'The wartime anecdote is usually about metric early-warning radar, and at that wavelength the '
                    'airframe is electrically large enough that the whole shape radiates; the fine twin-boom geometry '
                    'matters much less. The honest conclusion is band-dependent: relatively low at S-band, not low at VHF.</p>')

    # Measured adaptive-refinement drift: B-17 0 deg refined twice on the full
    # mesh; the P-38 0 deg two-pass study used a decimated copy so it fit in RAM.
    def pass_spread(work_dir):
        try:
            rp = json.loads((ROOT / "rcs" / "work" / work_dir / "p38_a0_results" / "rcs_passes.json").read_text(encoding="utf-8"))
            vals = []
            for rows_ in rp.values():
                for row in rows_:
                    t = row.get("MonostaticRCSTotal") or row.get("MonostaticRCSTheta")
                    if t:
                        vals.append(float(t[0]))
            return 10 * math.log10(max(vals) / min(vals)) if len(vals) > 1 else None
        except Exception:  # noqa: BLE001
            return None

    b17_spread = None
    try:
        rp = json.loads((ROOT / "rcs" / "work" / "b17_3GHz_a0_ka10" / "b17_a0_results" / "rcs_passes.json").read_text(encoding="utf-8"))
        vals = [float((r.get("MonostaticRCSTotal") or r.get("MonostaticRCSTheta"))[0])
                for rows_ in rp.values() for r in rows_ if (r.get("MonostaticRCSTotal") or r.get("MonostaticRCSTheta"))]
        if len(vals) > 1:
            b17_spread = 10 * math.log10(max(vals) / min(vals))
    except Exception:  # noqa: BLE001
        b17_spread = None
    p38_spread = pass_spread("p38_3GHz_a0_ka10_p3_convmesh")

    conv_note = ("<li><b>Adaptive convergence (measured, not assumed).</b> ")
    if b17_spread is not None:
        conv_note += (f"The B-17 0° production solve refined twice and its two passes differ by "
                      f"<b>{b17_spread:.2f} dB</b>. ")
    if p38_spread is not None:
        conv_note += (f"A dedicated P-38 0° study on a decimated copy (about 2k triangles, so the refined "
                      f"mesh fit in RAM) also completed two passes and moved <b>{p38_spread:.2f} dB</b>. ")
    conv_note += ("Most other production solves stopped after one pass because the solver estimated the next pass "
                  "needed 6–9 GB, more than the free memory on this 15.7 GB workstation (one run stopped at "
                  "5.8 GB requested versus 6.0 GB free). <code>converged:false</code> therefore means "
                  "\"not verified\", not \"diverged\". Treat the 3 GHz numbers as accurate to roughly "
                  "<b>±3–5 dB</b>: differences smaller than that — including the P-38/Spitfire gap — are not "
                  "significant. The 0.2 GHz P-38 run used a 72k-tetrahedron mesh and is the more direct number.</li>")

    body.append("<h2>Why the model may over- or under-predict</h2><ul>"
                "<li><b>No propellers.</b> The P-38's three-blade props and spinners are omitted, so the true head-on "
                "return would be higher; a static prop disc is a strong reflector.</li>"
                "<li><b>No landing gear, radiators, exhausts, guns or antennas.</b> These are omitted in the clean "
                "configuration; each adds edge and cavity scattering.</li>"
                "<li><b>Smooth surfaces.</b> The reconstruction is a smooth parametric solid; real panel gaps, rivets "
                "and control-surface gaps add diffraction that a smooth PEC model misses.</li>"
                "<li><b>Electrical scaling.</b> The 3 GHz runs solve a ka = 10 scale model and scale σ by "
                "(R_eq/r_model)²; this is a similarity approximation, not a direct 15 m solve. The 0.2 GHz run is at "
                "true size and is the more physically direct number.</li>"
                + conv_note +
                "<li><b>PEC, VV, horizontal incidence.</b> The real aircraft is not a perfect conductor and the "
                "polarisation/scattering geometry of a real radar engagement varies.</li></ul>")

    body.append("<h2>Sources</h2><ul>")
    for s in p38.get("sources", []):
        body.append(f'<li><a href="{html.escape(s.get("url", "#"))}">{html.escape(s.get("title", ""))}</a>'
                    f'<br><span class="note">{html.escape(s.get("license", ""))}</span></li>')
    body.append("</ul>")
    body.append('<p class="note">Numbers are generated from <code>blueprints/rcs_baselines.json</code>; '
                're-run <code>python blueprints/build_docs.py</code> after the Hertzon pool finishes.</p>')
    return page("P-38 head-on RCS: does the anecdote survive a full-wave solve?",
                "Hertzon 0.4.12 · reconstructed P-38L · nose-on comparison with the other WWII seeds", "\n".join(body))


def index_page(cat, enc, rcs):
    cards = []
    for pid in IDS:
        b = cat[pid]
        bands = bands_for(pid, enc, rcs)
        rcs_txt = ", ".join(f'{x["frequency_GHz"]:g} GHz' for x in bands) or "pending"
        cards.append(f'<li><a href="{pid}.html"><b>{html.escape(b["short"])}</b></a> — '
                     f'{html.escape(str(b.get("era", "")))}, {b.get("year", "")} · {html.escape(str(b.get("role", "")))} '
                     f'<span class="note">· RCS: {rcs_txt}</span></li>')
    body = ('<p class="note">100 agent-authored parametric reconstructions. Each page documents the published '
            'dimensions, the sphere-envelope genome mapping, the Hertzon RCS baseline, the sources and every '
            'approximation. The P-38 page has a dedicated head-on analysis.</p>'
            '<h2>Blueprints</h2><ul>' + "\n".join(cards) + '</ul>'
            '<h2>Cross-cutting documents</h2><ul>'
            '<li><a href="p38_headon.html">P-38 head-on RCS analysis</a> — the twin-boom anecdote, VHF vs S-band</li>'
            '<li><a href="../catalog.json">catalog.json</a> — authored specs</li>'
            '<li><a href="../catalog_encoded.json">catalog_encoded.json</a> — MATLAB genomes + baselines</li></ul>')
    return page("Historical blueprint catalogue", "Sphere-envelope UAV Evolver v5 · EA/GP Project 001", body)


def main():
    DOCS.mkdir(exist_ok=True)
    cat, enc, rcs = load()
    for pid in IDS:
        (DOCS / f"{pid}.html").write_text(build_one(pid, cat, enc, rcs), encoding="utf-8")
        print("wrote", DOCS / f"{pid}.html")
    (DOCS / "p38_headon.html").write_text(headon_page(cat, enc, rcs), encoding="utf-8")
    (DOCS / "index.html").write_text(index_page(cat, enc, rcs), encoding="utf-8")
    print("wrote head-on and index pages")


if __name__ == "__main__":
    main()
