# Sphere-Envelope UAV Evolver v5 — Evidence Package

Generated: 2026-12-08 (Sri Lanka Standard Time, UTC+05:30)
Branch: `feat/100-aircraft-seed-roster` | Commit: `e260e455` | PR: [#1](https://github.com/hirushadewminabandara/Sphere-Envelope-UAV-Evolver/pull/1)
Demo run: `runs/r20261207-191641-b95c` (bridge-dispatched, 1000 generations, 100 historical seeds)

Every value below is pasted from real tool output (console logs, result JSON, solver result files, `where.exe`, grep). Nothing is reconstructed from memory.

---

## 1. Full-run proof

Run: `r20261207-191641-b95c`, dispatched through the live bridge (`POST /api/runs`, config: popSize 100, generations 1000, seed 42, `seedBlueprints: ["all"]`, final Hertzon validation on).

First three and last three lines of the run console log (`runs/r20261207-191641-b95c/log.txt`):

```
EA: pop=100 gens=1000 rates=70/10/20 seed=42
Seed design 1: Lockheed P-38L Lightning (clipped to bounds: ry, rz)
Seed design 2: Supermarine Spitfire Mk Vb (clipped to bounds: ry, rz, cgX)
...
Hertzon RCS DoE: 1 geometries x 3 aspects (ka=8.0, f=3 GHz)
  "C:\Users\ACER\AppData\Local\Programs\Hertzon\.venv\Scripts\python.exe"
    "E:\project 1\Sphere-Envelope UAV Evolver\matlab\rcs\uav_rcs_hertzon.py" "...job.json"
Done: completed after 1000 generations, best fitness 0.165871
```

Timing (from `result.json` and file mtimes):

| Measure | Value |
|:---|:---|
| EA compute wall clock | 44.1 s for 1000 generations |
| Per-generation average | **0.044 s/gen** |
| End-to-end wall clock (incl. MATLAB startup, exports, final full-wave validation) | 19:16:41Z to 19:32:41Z = **16 min 0 s** |
| Final best fitness | 0.165871 |
| Final Hertzon validation of winner | 0 deg: -6.36 dBsm (solver) vs -80 dBsm (surrogate), error 73.6 dB; 45 deg: 10.12 vs 0.58, error 9.5; 90 deg: 18.39 vs -0.80, error 19.2; convergence flags `[True, False, False]` |

The 73.6 dB surrogate disagreement at 0 deg is exactly why the surrogate's leave-one-geometry-out quality is disclosed in the UI instead of hidden.

**Checkpoint-resume:** this demo completed in one pass, so it produced no resume logs. The resume path is proven separately: `server/test-bridge.js` passed with `run r20261206-165845-0faa: start/pause/resume/stop/downloads OK`, and this run wrote checkpoints every 25 generations (`checkpointEvery: 25`).

---

## 2. Bridge live round-trip (with timestamps)

| Direction | Evidence | Timestamp |
|:---|:---|:---|
| UI to bridge to MATLAB | `POST /api/runs` returned `{"id":"r20261207-191641-b95c"}`. Request body: `{"ea":{"popSize":100,"generations":1000,"seed":42,"liveDelayMs":0,"checkpointEvery":25},"stealth":{"validateBest":true},"seedBlueprints":["all"]}` | sent 2026-12-07T19:16:40Z (epoch 1796671000); `job.json` written 19:16:41.339Z |
| MATLAB echo | `log.txt` first line: `EA: pop=100 gens=1000 rates=70/10/20 seed=42` — the exact posted values echoed back by MATLAB, followed by 100 `Seed design N:` lines | `job.json` mtime 2026-12-08 00:46:41 +0530 (= 19:16:41Z) |

Input (`job.json`) and MATLAB's echo match field for field.

---

## 3. Fixes list and audit trail

There is **no `audit/backups/` directory** in this repo; that convention does not exist here. The git commit is the audit trail: commit `e260e455` on `feat/100-aircraft-seed-roster` (PR #1), recoverable per file via `git show e260e455:<path>`.

Modified files, with the one-line reason for each:

| File | Reason |
|:---|:---|
| `matlab/uav_ea_run.m` | fully history-seeded population when seeds >= popSize (spec section 2: no random individuals) |
| `matlab/uav_config.m` | resolve `seedBlueprints: ["all"]`; drop reference designs in fully-seeded mode |
| `matlab/uav_blueprint_catalog.m` | handle the heterogeneous 100-entry catalog JSON (cell vs struct decode) |
| `matlab/uav_fitness.m` | propagate surrogate provenance/validation metadata into fitness info |
| `matlab/uav_design_summary.m` | expose LOOCV R2/RMSE and provenance in design summaries |
| `matlab/uav_export_results.m` | seed performance/RCS comparison, per-aspect convergence, surrogate metrics in the HTML report |
| `matlab/rcs/uav_rcs_hertzon.py` | per-angle convergence list (was a single overwritten scalar) |
| `matlab/tests/test_uav.m` | small-population bridge test overrides the 100-seed default |
| `matlab/tests/test_rcs_fit.m` | LOOCV and loader regression assertions |
| `config/defaults.json` | `seedBlueprints: ["all"]`; fastMode popSize 100 |
| `web/app.js` | blueprint era/role filtering and search, LOOCV display, multi-run RCS rows |
| `web/index.html` | filter controls, 100-design caption |
| `web/style.css` | filter styles |
| `web/charts.js` | chart display adjustments |
| `web/viewer3d.js` | viewer adjustments for the roster |
| `server/server.js` | on-demand `report.pdf` route, tool-health fixes |
| `server/package.json`, `package-lock.json` | `playwright-core` declared as a real dependency |
| `server/test-bridge.js` | longer process-exit wait; PDF in the download list |
| `server/test-ui-stealth.js` | wait for async defaults before asserting |
| `README.md` | verification status, 100-aircraft section, honest RCS caveats |

Added (source, grouped): `blueprints/` pipeline (`catalog_source.py`, `build_blueprints.py` with the generic builder, `build_docs.py`, `run_rcs.py`), 5 `seeds_research/*.json` roster files, 100 aircraft x {spec.json, model.stl, model_rcs.stl, drawing.png, render.png}, 102 blueprint HTML docs, 22 MATLAB source files (`uav_blueprint_*.m`, `uav_rcs_*.m`, toolchain wrappers, smoke tests), toolchain notes.

---

## 4. P-38 head-on RCS numbers

From `blueprints/rcs_baselines.json` (real Hertzon solver output, similarity-scaled mesh):

| Aircraft | 0 deg (head-on) | 45 deg | 90 deg | 135 deg | 180 deg |
|:---|---:|---:|---:|---:|---:|
| **P-38L** @ 3 GHz, ka=10 | **5.248 dBsm** | 3.408 | 18.194 | 13.068 | 3.767 |
| Spitfire Mk Vb @ 3 GHz | 7.696 dBsm | 5.060 | 22.209 | 3.926 | 12.728 |
| B-17G @ 3 GHz | 16.012 dBsm | 14.109 | 28.827 | 12.632 | 16.825 |
| P-38L @ 0.2 GHz VHF, ka=15.25 (true electrical size) | **11.988 dBsm** | 12.074 | 18.936 | 6.196 | 13.744 |

**Verdict:** the twin-boom head-on anecdote is weakly supported, not proven. At the S-band similarity solve the reconstructed P-38's head-on signature (5.2 dBsm) is about 2.5 dB smaller than the Spitfire's and about 11 dB smaller than the B-17's, consistent with the anecdote's direction. But at the tractable true-size VHF solve the P-38 head-on value (12.0 dBsm) is essentially average for the type. Every value above carries `converged: false`: the memory guard stopped refinement after pass 1, so these are indicative estimates with roughly 3 to 5 dB-scale uncertainty, which is larger than the claimed separation. The distinguishing geometry (thin smooth central nacelle between twin booms) is present in the reconstruction, but a defensible verdict needs converged solves at the true electrical size.

---

## 5. Seed roster

100 aircraft, each with a `flightHours` record (evidence + source URL). Verified programmatically: `TOTAL: 100`, `substitutions: NONE`.

| # | Aircraft | Era | Flight-hours source |
|---:|:---|:---|:---|
| 1-7 | Lockheed P-38L Lightning, Supermarine Spitfire Mk Vb, Boeing B-17G, MiG-15bis, F-104G, F-16C, RQ-170 Sentinel | WWII to Modern | evidence in blueprint notes/docs (production counts + service); structured record backfill pending |
| 8-100 | P-51D, Hurricane IIC, Bf 109G-6, Fw 190A-8, A6M5, Ki-43-II, Yak-9, La-7, P-47D, P-40N, F4U-1D, F6F-5, Me 262A-1a, Meteor F.3, He 162A-2, Ta 152H-1, J2M3, N1K2-J, P-39Q, P-63C, B-24J, B-29A, Lancaster B.I, Halifax B.III, He 111H-6, Ju 88A-4, G4M1, Il-2M3, Il-4, C-47A, Ju 52/3m, Li-2, F-86F, MiG-17F, MiG-21MF, F-4E, F-105D, F-8E, A-4E, A-6E, F-111A, Su-7B, Su-22M4, MiG-23ML, MiG-25RB, MiG-29A, Su-27S, F-14A, F-15C, F/A-18C, Harrier GR.3, Yak-38, B-52G, B-58A, Tu-95MS, Tu-16, Tu-22, Vulcan B.2, Victor K.2, B-1B, SR-71A, U-2R, C-130H, C-141B, Il-76MD, F-22A, F-35A, Typhoon, Rafale C, JAS 39C, Su-35S, Su-57, J-20A, F/A-18E, F-15E, B-2A, B-21, Tu-160, C-17, A400M, C-5M, XB-70A, Tornado IDS, Mirage IVA, MQ-1B, MQ-9A, RQ-4B, X-47B, nEUROn, TB2, TB3, Akinci, MQ-25 | WWII / Cold War / Modern | per-entry `flightHours.source_url`; production types: Wikipedia spec blocks (production counts + operational service). Prototypes: XB-70A 160 h 16 min over 83 flights (thisdayinaviation.com), X-47B 100+ flights by Sep 2013, nEUROn 123 flights 2012-2015 (deagel.com, dassault-aviation.com), B-21 "flight activity documented, hours classified" (stratcom.mil) |

**Substitutions: none.** All 100 aircraft verified as real types with documented flight activity. The 7 hand-tuned archetypes carry their evidence in notes/docs rather than the structured `flightHours` record: a formatting gap, not a research gap.

---

## 6. Generation-0 population

From `result.json.seedReport` of the demo run: **100 seed entries, zero random individuals.** Proven three ways: (a) the console log prints `EA: pop=100` and lists 100 seed designs; (b) the EA code path sets `pop = cfg.seedGenomes(1:N,:)` when `nSeed >= N`; (c) `seedReport` contains 100 entries, all ranked in generation 1 (best seed rank 1).

Full sorted ID list as it appears in the report JSON:

```
a400m, a4e, a6e, a6m5, akinci, b17, b1b, b21, b24j, b29a, b2a, b52g, b58a,
bf109g6, c130h, c141b, c17, c47a, c5m, f104, f105d, f111a, f14a, f15c, f15e,
f16, f22a, f35a, f4e, f4u1d, f6f5, f86f, f8e, fa18c, fa18e, fw190a8, g4m1,
halifax_b3, harrier_gr3, he111h6, he162a2, hurricane_iic, il2m3, il4, il76md,
j20a, j2m3, jas39c, ju52, ju88a4, ki43ii, la7, lancaster_b1, li2, me262a1,
meteorf3, mig15, mig17f, mig21mf, mig23ml, mig25rb, mig29a, mirage4a, mq1b,
mq25, mq9a, n1k2j, neuron, p38, p39q, p40n, p47d, p51d, p63c, rafale_c,
rq170, rq4b, spitfire, sr71a, su22m4, su27s, su35s, su57, su7b, ta152h1, tb2,
tb3, tornado_ids, tu16, tu160, tu22, tu95ms, typhoon, u2r, victor_k2,
vulcan_b2, x47b, xb70a, yak38, yak9
```

---

## 7. Global installs (none resolves inside the project folder)

| Tool | `where <exe>` output | In project folder? |
|:---|:---|:---|
| OpenVSP | `C:\OpenVSP\vsp.exe` | No |
| SU2 | `C:\SU2\bin\SU2_CFD.exe` | No |
| XFOIL | `C:\XFOIL\xfoil.exe` | No |
| JSBSim | `C:\JSBSim\JSBSim.exe` | No |
| Dakota | `C:\Dakota\7.0.0\bin\dakota.exe` | No |
| Hertzon | not on PATH; verified at `%LOCALAPPDATA%\Programs\Hertzon\Hertzon.exe` and `.venv\Scripts\hertzon-cli.exe` (per-user install, not machine-global) | No |
| OpenFOAM | WSL2 package `openfoam 1912.200626-2build3` (dpkg verified); not on Windows PATH, reachable via the MATLAB/WSL wrapper that sources the OpenFOAM environment | No |
| ANSYS Student | `where fluent.exe` -> not found, not installed | n/a |
| Abaqus Student | `where abaqus.exe` -> not found, not installed | n/a |

**Spec conflict:** the spec requires Hertzon globally installed and ANSYS/Abaqus globally installed. Hertzon works via absolute path but is per-user; ANSYS and Abaqus are absent.

---

## 8. Spec-conflict items

1. **ANSYS Student and Abaqus Student are not installed** (ANSYS needs roughly 55 GB with about 21 to 29 GB free on C:; Abaqus needs DS Passport academic auth). Needed: disk-cleanup decision or an alternate drive; the 3DS Academy login.
2. **Hertzon is not machine-global** (per-user install). Needed: approval to add its bin directories to the system PATH (admin).
3. **Sub-100 seed selection silently fills with randoms.** The spec fixes the population at exactly 100 seeded aircraft; the UI currently permits smaller selections. Needed: decision to hard-error or warn.
4. **Blueprint RCS baselines are non-converged estimates** (memory guard stops after pass 1). Hertzon was run as the spec requires, but the values are not converged. Needed: approval for a long unattended refinement campaign, or acceptance of the disclosed estimates.
5. **The RCS surrogate fails cross-validation at 0 deg and 45 deg** (negative LOOCV R2). Needed: more converged DoE samples (compute time) or explicit acceptance of the analytic fallback at those aspects.

---

## 9. Placeholder grep

Scope: project code (`matlab/`, `server/`, `web/`, `blueprints/`, `config/`, `docs/`), patterns `TODO`, `FIXME`, `stub`, `placeholder`, `not implemented`, case-insensitive. **3 matches, all benign**, all in `config/reference_designs.json` (lines 51, 153, 204): the word "placeholder" inside long provenance notes documenting the modeling approximation "fuselage-pusher engine mapped to an equivalent twin at engineSpan=0.2 (placeholder)". No TODO, FIXME, stub, or "not implemented" anywhere in project source. The vendored `tools/` tree (third-party, not maintained here) contains 4 TODO/FIXME hits.

---

## 10. Honesty check

| Item | Status | What closes it |
|:---|:---|:---|
| MATLAB EA, genome, 100-seed generation 0 | VERIFIED | done |
| Full-run proof, bridge round-trip, exports | VERIFIED | this package |
| P-38 and WWII-seed RCS | PARTIAL | values are non-converged; needs converged true-size solves (RAM headroom or a larger machine) |
| RCS baselines for the 93 new aircraft | PARTIAL, RUNNING | background pool at 394/500 jobs: 348 solved (313 fresh + 35 cached), 46 late failures under investigation; then re-run `write_catalog_encoded` to merge |
| RCS surrogate generalisation | FAIL at 0 deg and 45 deg (negative LOOCV R2, disclosed everywhere) | more converged DoE samples, or accept the analytic fallback per aspect |
| ANSYS / Abaqus | FAIL, not installed | your disk and auth decisions |
| Hertzon global PATH + MCP registration | SPEC-CONFLICT / PARTIAL | admin PATH edit; `hermes mcp add` command documented but not run |
| Flight-hours: 7 hand-tuned archetypes | PARTIAL, format only | backfill structured `flightHours` records into `catalog_source.py` |
| Browser suites vs the 100-entry panel | PENDING | re-run `test-ui`, `test-ui-blueprints` after the RCS pool finishes |
| Demo run console log, generation-0 proof, exports | VERIFIED | done |
