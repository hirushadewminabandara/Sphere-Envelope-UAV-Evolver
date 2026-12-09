# Audit Change Log (Phase 1, KDU IRC readiness pass)

Retroactive log per the locked task decision: every change is backed up before
modification, logged here with a reason, and re-tested with pasted evidence.
Backups live in `audit/backups/<fix>/<path>_<timestamp>.bak`.
Session date: 2026-12-07/08. Base commit: `dfc1371` on `feat/100-aircraft-seed-roster`.

## C-01 | Fix 4 | Structured flightHours for the 7 hand-tuned archetypes

- Files: `blueprints/catalog_source.py` (backup: `audit/backups/fix5/blueprints_catalog_source.py.20261207T205621Z.bak`), regenerated `blueprints/catalog.json`, 7x `blueprints/<id>/spec.json`, `blueprints/catalog_encoded.json`, `blueprints/docs/*` (102 pages)
- Reason: Evidence Package section 5 disclosed the 7 archetypes had no structured `flightHours` record ("backfill pending"). Each now carries `{hours, evidence, source_url}`; mass-production types carry production counts + service span (per-type fleet hours are not published), RQ-170 marked classified.
- Re-test evidence: `total=100  structured flightHours missing: NONE`; `wrote ... catalog_encoded.json (100 blueprints)`; docs rebuild `wrote head-on and index pages`.

## C-02 | Fix 5 | Sub-100 seed selection becomes a hard error (locked spec section 2)

- Files: `matlab/uav_ea_run.m`, `matlab/uav_config.m`, `server/server.js`, `web/app.js`, `server/test-bridge.js` (backups: `audit/backups/fix5/*.20261207T205621Z.bak`)
- Reason: the UI permitted <100 seed selections and silently filled generation 0 with random individuals, violating the locked spec. Now: MATLAB raises `uav:seeds`, the server returns 400 before launch, the UI blocks Start with a banner. `cfg.allowRandomFill = true` is the research-only opt-in (Phase 3 ablations), merged explicitly in `uav_config.m` (the override merge ignores unknown keys).
- Re-test evidence (MATLAB probe, pasted): `BLOCKED AS EXPECTED: Locked spec: population 100 requires all 100 blueprint seeds (got 3). ...` and `OPT-IN RAN: GOOD`.
- Re-test evidence (bridge suite): `sub-100 seed start blocked OK` + `unreachable-MATLAB + seed-guard opt-in paths OK`.

## C-03 | Fix 3 (part 1) | Transient-failure diagnosis overturned: non-watertight decimated meshes

- Finding: 46 pool failures re-occurred at 15-34 s. Driver log: `STL shell is not closed (watertight); only closed shells can become solids`. Measured on reload: 9 of 100 `model_rcs.stl` had 11-21 boundary edges (`c47a, li2, ju88a4, he111h6, il4, b24j, lancaster_b1, halifax_b3, mq25`); all failing aircraft non-watertight, all solving aircraft watertight. Two root causes: (a) quadric decimation to 9000 faces opens holes; (b) binary STL stores float32 vertices, so vertex pairs ~1e-8 apart in float64 stop merging on reload, re-opening shells that were watertight in memory; (c) mq25 additionally had a clipped-open raw marching-cubes surface (46 boundary edges).
- Files: `blueprints/build_blueprints.py` (new `close_boundary_loops` fan-triangulation helper; float32 pre-quantization before topology decisions; decimation ladder 9000/11000/13000/17000/none with fill-then-close at each rung; hard error if still open)
- Rebuilt: all 9 aircraft (`--only ... --no-render`), `catalog.json`, `catalog_encoded.json`, docs.
- Re-test evidence: reload check `FAILURES: 0` (all 9 `rcs wt=True`, `model wt=True`); ladder notes `rcs mesh watertight at target none (35414 faces)` for mq25.
- Pending: the 45 failed jobs re-run automatically when the background pool pass ends (watcher `proc_e08a4b0d74a5`, chained, persist-on-release).
- Extension (same fix): the pool then surfaced two MORE open meshes (`yak9`, `la7`), so the audit was extended to all 100 aircraft (both meshes): only those two remained. Rebuilt with the same patched builder (ladder fell through to no-decimation: yak9 60,616 faces, la7 63,356 faces, both reload-watertight), catalog/encoded/docs regenerated. A fully detached catch-all pass (Windows pid 9916, survives session end) sweeps every aircraft after the targeted pass; cached jobs skip.

## C-03b | Fix 2 (prep) | run_rcs.py gains the convergence knobs

- Files: `blueprints/run_rcs.py` (new `--lambda-target`, `--max-refinement`, passed into job JSON as `lambdaTarget`/`maxRefinement`, which `uav_rcs_mesh.py` already honours; a `<job>.rerun` sentinel forces re-solving cached non-converged results)
- Reason: the convergence campaign must set the mesh knobs, not just raise `--passes` (default LambdaTarget makes pass 2 exceed RAM, so every default solve reports `converged: false` after pass 1).
- Re-test: `ast.parse` clean; live use in the Fix 2 campaign.

## C-06 | Fix 1 (part 1) | Kriging/GP implemented alongside the ridge surrogate

- Files: `matlab/uav_rcs_fit.m` (base-MATLAB GP: SE kernel, per-fold log-marginal-likelihood grid, same leave-one-geometry-out CV; per-aspect winner selection; both score sets + GP deployment artefacts stored in the model), `matlab/uav_rcs_predict.m` (per-aspect branch: GP kernel-vector prediction vs ridge; both clipped to the DoE residual range)
- Reason: the task spec requires a Kriging/GP surrogate. Fitting BOTH and shipping the higher-LOOCV-R2 method per aspect respects the acceptance gate (R2 > 0.7) without overclaiming; on the 12-sample DoE the GP loses everywhere, so the 30x7 rebuild decides.
- Re-test evidence (`test_rcs_fit`): `test_rcs_fit: PASS; train R2=[0.7806 0.655 0.9879], LOOCV R2=[-0.6122 -1.7986 0.8737], LOOCV RMSE=[4.9761 3.2026 2.048] dB` (ridge metrics bit-identical to the historical values; `0 of 3 aspects ship the GP`); predict-path probe with a forced-GP model: `GP: [-50.72 -11.68 101.8]` vs `RIDGE: [-22.94 16.33 137]`, both `Hertzon-calibrated surrogate (... per-aspect ridge-or-GP residual)`.

## C-07 | Overnight compute chain (v2, Hermes-native background)

- First attempt (two fully detached Popen processes) was killed silently: the Hermes execute_code kernel runs inside a Windows Job Object that terminates all children on session reset, so "detached" Popen children die with it. Re-launched as ONE chain inside `terminal(background=true, persist_on_release=true)` (`proc_ef2ac7713bf9`), which is the Hermes-native mechanism that survives.
- Files: `audit/fix_chain_stage.log` (stage log); chain script in scratch (`fix_chain2.py`)
- Sequence: targeted 9-aircraft pass (existing watcher) -> catch-all RCS sweep (cached valid jobs skip; noise-floor/missing re-solve) -> surrogate backup to `audit/backups/fix1/` -> 30x7 LHS DoE rebuild via Hertzon (ridge-vs-GP, LOOCV gate) -> EA re-run through the bridge protocol (Fix 6/7 evidence) -> convergence trio (p38/spitfire/b17, 4 passes, lambdaTarget 0.5, maxRefinement 40000) -> merge + re-encode + `CHAIN_ALL_DONE_EXIT`. Per-stage logs in `audit/`.

## C-08 | Fix 8 | ANSYS / Abaqus installs: blocked on disk space and credentials (SPEC-CONFLICT)

- Finding: the Ansys Student bundle requires about 50 GB free (ansys.com/academic/students requirements table; download portal `https://download.ansys.com/student`). Measured free space: C: roughly 21-29 GB, **E: 32 GB** - the approved install target also lacks room. The portal did not serve the zip to a non-browser client (read timeout), so the download link must be opened in a browser by the human anyway.
- Abaqus Student: requires 3DS Academy (DS Passport) login - a human credential step; the documented Student 6.14 MCP incompatibility stands as the spec's known exception.
- Status: no installer downloaded or installed. Nothing was changed on disk. Both items stay PARTIAL pending: about 25 GB cleanup on E: (or an external drive) for ANSYS; the 3DS login for Abaqus.

## C-09 | Fix 9 | Hertzon PATH (user level, verified) + MCP registration blocked

- Change: Hertzon's two directories appended to the USER PATH (HKCU) after the machine-level write was refused (`Requested registry access is not allowed` - shell not elevated; an earlier "UPDATED" print was a false positive, caught by read-back verification).
- Re-test evidence: fresh-env `where.exe` resolves `C:\Users\ACER\AppData\Local\Programs\Hertzon\.venv\Scripts\hertzon-cli.exe` and `hertzon-mcp.exe`.
- MCP registration PARTIAL: `hertzon-mcp.exe` exists (hertzon 0.4.12), but `hermes mcp add` cannot run (hermes CLI hangs on a Python 3.11/3.14 interpreter mismatch) and `manage_connections install` only accepts bundled-catalog entries. To close: either restart Hermes on Python 3.14 and run `hermes mcp add hertzon C:\Users\ACER\AppData\Local\Programs\Hertzon\.venv\Scripts\hertzon-mcp.exe`, or register it manually in the Hermes desktop UI.
- Machine-PATH portion: needs one elevated command; the approved admin edit could not be applied from this shell.

## C-10 | Fix 3 (part 2) | Noise-floor solves detected and excluded; round-trip-verified ladder

- Finding: three aircraft (`me262a1`, `neuron`, `sr71a`) produced solves clamped at exactly -120 dBsm (sigma ~1e-15 to 1e-20 m2) at every angle - the gmsh tet mesher left zero-volume tetrahedra on all 5 re-seeds ("the solution may fail or give NaN"), so the FEM returned noise that `uav_rcs_mesh.py` clamps to 1e-12 m2. 15 result files affected.
- Files: `blueprints/run_rcs.py` (cached-check and merge now reject sigma <= 1e-11 m2, i.e. below -110 dBsm), `blueprints/build_blueprints.py` (the decimation ladder now exports a temp STL and RELOAD-verifies it before accepting a rung: me262a1 was watertight in memory at targets 9000-17000 but re-opened on the float32 round trip; only the undecimated mesh survived).
- Rebuilt: `me262a1` (52,200 faces, reload-watertight), `neuron` (56,548), `sr71a` (37,792) - all three verified on reload; catalog/encoded/docs regenerated.
- Re-test evidence: `me262a1 FINAL: watertight=True faces=52200 euler=2`; ladder log `target 11000: watertight in memory but open after STL round trip; trying next target` -> `rcs mesh watertight after round trip at target none (52200 faces)`.
- The catch-all pass re-solves all 15 garbage results automatically (their caches now fail the tightened guard).

## C-11 | Fix 3 (part 3) | Solver CAD cap: 40 000-triangle limit and grid re-extraction fallback

- Finding: Hertzon's CAD importer rejects any STL above 40 000 triangles (`STL has 47690 triangles; more than 40000 are too many for a CAD solid`). Nine aircraft whose decimation ladder had fallen through to the undecimated rung (ju88a4, he111h6, il4, halifax_b3, lancaster_b1, me262a1, neuron, yak9, la7; 42k-63k faces) were auto-rejected at import.
- Root cause of the fall-through (measured on ju88a4 at 38k): quadric decimation pinches thin features into NON-MANIFOLD edges (12 edges shared by 3+ faces) that fill_holes/close_boundary_loops cannot repair; a 1e-5 snap-merge makes it worse (8 -> 29 non-manifold) by welding nearby sheets.
- Files: `blueprints/build_blueprints.py` - ladder now ends at a 38 000-triangle rung (undecimated rung skipped when over the cap) and, when every rung fails, RE-EXTRACTS the surface on a coarser grid (190/170/150): marching cubes on an occupancy grid is watertight by construction, face count scales with res^2, voxels (~7-9 cm) stay far below the wavelength.
- Rebuilt all 9 (32k-39k faces each, all reload-watertight, all under the cap); backups of the previous meshes in `audit/backups/fix3b/`; catalog/encoded/docs regenerated. Full-audit violations (watertight AND <=40k): 0 of 100.
- Re-test evidence: `[ju88a4] rcs mesh re-extracted at grid 190^3 (35964 faces, under the 40k CAD cap)` ... `[la7] ... grid 170^3 (37918 faces)`; targeted-pass failures now re-solve in the catch-all with the new meshes.
- Fidelity trade-off (requirement 1): the nine re-extracted meshes are COARSER than the original 220^3 surfaces - voxels ~7.4-9.4 cm vs ~6.4 cm, so wing/fuselage radii of curvature and thin trailing edges are represented less faithfully. For ka=10 (wavelength-equivalent 3 cm) the facets remain well below resonance scale, but these nine carry reduced geometric fidelity and are flagged **PARTIAL (fidelity reduced by solver CAD cap)** in the baselines report: ju88a4, he111h6, il4, halifax_b3, lancaster_b1, me262a1, neuron, yak9, la7. The other 91 keep their 220^3 surfaces; 3 of those (me262a1, neuron, sr71a) additionally carry the noise-floor rebuild note in C-10.
- The old 9000-triangle decimated meshes (all 100, original build) were coarser still AND non-watertight for 11 aircraft; the current set strictly dominates them in fidelity.

## C-12 | Operational guardrails (requirement 2) | heartbeat, RAM pre-flight, stale lock, supervisor

- Trigger: two silent chain deaths cost ~5 h (v1: execute_code Popen children killed by the kernel's Windows Job Object on session reset; v2: OOM - two concurrent ~8 GB solves on a 16 GB machine; c47a 45deg had logged "needs 7.8 GB, 6.6 GB free" before a PARDISO factorization OOM).
- Files: `blueprints/run_rcs.py` (RAM pre-flight, backups `audit/backups/fix3b/run_rcs.py.*.bak`), scratch `fix_chain4.py` + `fix_supervisor.py`, `runs/chain_heartbeat.log`, `runs/chain.lock`.
- Heartbeat: every 60 s to `runs/chain_heartbeat.log` (timestamp, stage, free RAM, sweep progress, last sweep line) - exceeds the required 5 min cadence; also refreshes the lock mtime.
- RAM pre-flight: before EVERY FEM solve, `run_rcs.py` reads free physical RAM (ctypes GlobalMemoryStatusEx; psutil not installed) and throttle-waits below the threshold. Threshold calibrated to this 16 GB machine: idle free RAM measures 7.0-7.1 GB and the me262a1 45deg solve SUCCEEDED at 7.0 GB free (1089 s, valid result), so the proposed 9 GB would throttle forever; set to 6.5 GB with 1-worker serialization as the primary guard (never two 8 GB solves). First live save: the pre-flight throttled neuron 0deg at 7.1 GB free instead of starting a doomed solve.
- Stale-lock detection: at chain start, a `runs/chain.lock` older than 15 min logs "STALE LOCK - previous chain died (lock age N min)" plus the last heartbeat line, then proceeds fresh.
- Supervisor: `fix_supervisor.py` runs as a Hermes-native `terminal(background=true, persist_on_release=true)` process (outside the execute_code job object), launches the chain as a child, detects its death (poll every 2 min), and relaunches up to 5 times (checkpoint-resume: cached valid jobs skip); exits on CHAIN_ALL_DONE_EXIT. Its own death is covered by Hermes notify-on-exit (`proc_4e6e59c773b9`).
- Incident log: killing the orphaned sweep child (to load the recalibrated threshold) made the chain treat the kill as sweep completion and advance to the DoE stage - the leftover ~38 sweep jobs (yak9/la7 garbage + stragglers) move to the post-chain final sweep (`--workers 1`); the DoE, EA re-run and trio are independent of those baselines.
- Resilience verdict on v3 (requirement 2): v3 was launched with persist_on_release=true (Hermes-native, survives session resets) but had NO supervisor and NO RAM guard; it died to RAM, not to Hermes. v4 = v3's sequence + all four guardrails + supervisor.
- D1 calibration (approved 6.5 -> recalibrated to the largest mesh): 66 driver-log "Pass 1: solving N tetrahedra needs about X GB" statements scanned; max need **8.6 GB** (me262a1, 132,155 tets; sr71a 8.5 GB; c47a 7.8 GB), and the 8.6 GB solve SUCCEEDED at 7.0-7.1 GB available (standby reclaim covers the gap; 1089 s, valid result). Threshold set to **7.0 GB** - the demonstrated-working floor at the largest mesh. The literal need-minus-0.5 formula (8.1 GB) would deadlock against the 7.0-7.1 GB idle; a job needing more than the machine can ever free hits the 4 h ram-timeout and is reported failed (PARTIAL), never killing the tree. Calibration source: `rcs/work/*/_results/driver.log` scan, 2026-12-08.
- D3 schedule (the leftover sweep jobs): inventoried exactly at 2026-12-08 ~20:10 local - **8 jobs** (neuron x5, me262a1 x3; the throttle-blocked jobs at the kill point; inventory in `audit/leftover_sweep_jobs.json`; 492/500 valid), scheduled AFTER the chain's DoE -> EA -> trio stages and BEFORE gate v1 (final `--workers 1` sweep with checkpoint-resume, ~1.6-2.4 h). Any job that cannot run (ram-timeout) is listed as a PARTIAL item in `audit/report_fix.json` with its driver-log reason, never silently absorbed. Root cause of the state-machine advance-on-kill is documented above and the final sweep is an explicit gate deliverable, not retroactive justification.

## C-13 | Noise-floor guard (requirement 1) | documented

- Threshold: a result is valid only if sigma_m2 > 1e-11 m^2 (i.e. above -110 dBsm). Rationale: `uav_rcs_mesh.py` clamps non-positive and sub-noise sigmas at 1e-12 m^2 = exactly -120 dBsm; a clamped value means the FEM produced no usable field.
- What it filters: (a) gmsh zero-volume-tetrahedra failures (me262a1/neuron/sr71a: sigma 1e-15..1e-20 m2, all clamped to -120.0 dBsm), (b) non-positive solver output, (c) cached garbage results from earlier broken meshes.
- Can it produce a false converged:true? No. The guard only EXCLUDES results from the cached-check and the baseline merge; it never sets or alters the converged flag. The residual risk runs the other way: a solve can be numerically converged on a degenerate field (zero-volume tets) and report converged:true with a clamped sigma - the noise-floor guard catches exactly that case by value. Both signals (flag AND magnitude) are recorded per solve.
- 15 garbage results were excluded this way (3 aircraft x 5 angles); all 15 re-solved clean after the mesh rebuilds.

## C-26 | 2026-12-09 | Skeleton revision per structural review (C-1..C-3, I-1..I-3)

- **C-1(a):** the unseeded GA's one-sample Wilcoxon against (c) computed and reported in §4 Finding 1 (W+ = 0, z = −4.78, p = 1.73e-06, 30/30, worst unseeded 4.990 vs baseline 29.161); abstract updated to "each p = 1.7e-06" and both random-search p-values (1.6e-08 / 7.8e-11).
- **C-2 (data-driven):** diversity data EXISTS in the traces — and it does NOT support the collapse story: mean diversity at gens 100/500/1000 is 0.019/0.013/0.013 (seeded) vs 0.013/0.013/0.013 (unseeded) — the seeded arm nominally MORE diverse by gen 100. §4 Finding 2 reports the measurement; §5 weakens the mechanism claim accordingly (harm consistent with early basin selection in the historical region; design does not isolate diversity as causal). No fabrication.
- **C-3:** §5 leads with the effect size (δ = −0.51, p = 7.1e-04) before the 0.16 mean difference.
- **I-1:** §5 reworded to practitioner default + the Surry & Radcliffe trade-off framing (the paper confirms a known warning rather than contradicting the field).
- **I-2:** §2 expanded (~481 words, +~0.15 pp): inoculation trade-off discussed, CBR seeding chain (IJCIA 2001, GT2010, ESDA 2006), aircraft EA design baseline practices, closing "what the search did not find" sentence. Revised estimate ~5.8 pp — still under 6; nothing further moves to supplementary.
- **I-3:** plan-file duplicate check — §7 has exactly one row per artefact (5 Fig + 3 Table rows, 1 estimate line); NO regeneration needed (the duplication was a paste artifact).
- **M-1:** abstract word count **238/250** — no cut needed. **M-2:** EvoRobogami cited once with the fuller title in §2, abbreviated thereafter.
- Draft hash: `e1a1cbc24765f9a6`. Post-hoc RCS: seeded-GA values real in the draft; other three arms still [TBD] (background job). HARD STOP unchanged.

## C-25 | 2026-12-09 | Drafting gates applied + paper skeleton produced

- **Plan updates (reviewer Constraints 1-3):** Fig 3 (box plot) → supplementary (redundant with Fig 4b); discussion 0.3 → 0.5 pages; Execution Notes subsection added to the artefact map (~0.25 pages, four disclosures); revised estimate ~5.65 pages (0.35 headroom); manuscript contribution-paragraph target (~100 words) written into §7.
- **`research/paper_draft.md`:** full skeleton (Abstract ≤250 words, 1-6 + Execution Notes + Model Exploit subsections, Harvard references), every number traced to `results/` or `research/` files, unverified citations marked [citation verification needed], EvoRobogami cited with its DOI (10.1145/3512290.3528867) pending author-name fill. Seeded-GA post-hoc RCS values real (6.88/6.62/6.91 dBsm, 3/3 converged, errors −2.90/−4.42/+1.30 dB); the other three arms [TBD] pending the background job. NO branch and fourth-branch limitation stated plainly.
- **Post-hoc Hertzon validation:** 1 of 4 winners landed (seeded_ga); unseeded/random/static in progress (RAM pre-flight waits). Numbers append to `results/posthoc_validation_*.json` on completion and fill the [TBD] slots at final review.
- Hashes: `research/paper_plan_rq1.md` before `2325e0d1390f64c6` → after `902aceaf4627b48c`; backup `audit/backups/rq1_draft_gates/`.
- HARD STOP scope honored: no final figures, no PDF, no anonymisation, no KDU contact, no archive upload.

## C-24 | 2026-12-09 | Corrected paper frame applied to the RQ1 plan ("When History Hinders")

- **§1:** title + two-sentence claim replaced verbatim per review — the three findings (both GAs beat history ~7×; seeding actively hurts, p = 7.1e-4, δ = −0.51, EvoRobogami replication in a new domain; the shell-thickness model exploit) and the MIXED-verdict caveat carried in the claim itself.
- **§3:** first bullet rewritten ("the novelty is the framing and the measurement, not the outcome"); new bullets added: the seeding-hurts replication (first outside robotics, first paired with a by-construction baseline bound) and the model-exploit disclosure as a third contribution (boundary exploitation caution for analytical-model-as-fitness pipelines).
- **§6:** fourth branch added post-hoc as a pre-registration limitation — the rule fires NO on the "loses to (b)" clause while the seeded GA retains gains over (a) and (c); reported as a limitation, not a reframing.
- **§7:** Fig 1 (render) → supplementary; Fig 4 becomes a two-panel money plot ((a) both GAs vs (c) log-scale, (b) seeded vs unseeded); Fig 5 NEW (fitness vs shell thickness at the winner — the monotonic axis/bound). Estimated ~5.9 pages.
- **§10:** risk 1 replaced with the realized outcome (REFUTED + the "seeding hurts" shift, stronger because pre-registration-bounded); new risk 6 (the model exploit, mitigation = the Plausibility Check disclosure). The earlier interim risk-6 row removed (superseded by the reviewer's wording).
- Hashes: `research/paper_plan_rq1.md` before `d0408ec0d75f850e` → after `2325e0d1390f64c6`; backup `audit/backups/paper_plan_rq1_pre_phase3/`.
- **Archive slimmed:** 977 → 483 files (target <500) — blueprint renders/meshes (494 regeneratable STL/PNG files) removed; per-aircraft `spec.json` + `catalog.json` retained; MANIFEST.sha256 rebuilt. Breakdown: code 189 (matlab 54 + config 2 + blueprints 133), results 281, research 10, root 3.
- **Post-hoc Hertzon validation still running** (4 winners × 3 aspects, RAM pre-flight); results will append to `results/posthoc_validation_*.json` and the results prose on completion. HARD STOP unchanged: no paper drafting.

## C-23 | 2026-12-09 | Phase 3 campaign + Plausibility Gate + review-pass plan updates

- **Execution correction (disclosed):** the first campaign pass ran the unseeded arm SEEDED — `uav_config()` populates `cfg.seedGenomes` with all 100 blueprints by default (`seedBlueprints: "all"`), detected by the bit-identical 30-seed fitness distributions across arms. Re-run with `seedGenomes` emptied + the EA's documented `allowRandomFill = true` ablation path. All statistics use the corrected runs (130 valid).
- **Pre-registered result (branch NO):** seeded GA beats (c) 30/30 (signed-rank p = 1.73e-06, median diff −24.906, bootstrap CI [−24.953, −24.869]) and beats random search (p = 1.63e-08, δ = +0.849), but LOSES to the unseeded GA (p = 7.10e-04, δ = −0.509) → §6's NO branch fires (loses to (b)). Friedman χ²(3) = 78.12, p ≈ 3.5e-14. EvoRobogami's pure-initialization-hinders finding replicated in aircraft geometry; Note C confirmed empirically. Statistics implemented in python stdlib (no Stats Toolbox: signrank/ranksum/friedman absent).
- **Plausibility Gate (`research/plausibility_check.md`): verdict MIXED** — envelope real-UAV scale (5.3 × 2.2 × 5.7 m, fineness 1.49, ~60 kg), radius optimum interior/legitimate; BUT shell thickness at the gene bound (0.05 mm = the model's own hoop floor) on a MONOTONIC fitness axis (probes: t = 0.05 → 4.17 ... 2.0 → 65.3) — a model exploit. ry/rz within ~2% of bounds. Both findings carried together; no reframing of the pre-registered branch.
- **Plan updates per review:** §7 related-work expansion to ~0.9 pages (10+ anchors confirmed; cut order Fig 1 → Table 2); §3 EvoRobogami closest-precedent paragraph + novelty-stands confirmation; §10 Note C strengthened with the confirmed result + new risk 6 (model exploitation, mitigation = the Plausibility Gate).
- **Deliverables:** `research/phase3_results.md`, `research/plausibility_check.md`, `research/COMPUTE_PLAN.md`, `research/env_snapshot.{json,md}`, `research/paper_artefact_plan.md`, `archive/` (976 files, Zenodo-ready, MANIFEST.sha256, NOT uploaded), per-seed `results/<arm>/seed*/{result.json, trace.csv, best_genome.json}` + `results/stats_summary.csv`. Post-hoc Hertzon validation (4 winners × 3 aspects) running with the 7.0 GB RAM pre-flight; results append to `results/posthoc_validation_*.json`.
- **HARD STOP honored:** no paper drafting, no KDU contact, no archive upload.

## C-22 | 2026-12-09 | Phase 3 approved conditional — Fix A + Fix B + Note C applied to the RQ1 plan

- **Fix A (§6):** statistical test against the deterministic baseline (c) specified BEFORE the campaign: one-sample Wilcoxon signed-rank of the 30 seeded-GA final bests vs the (c) value, median difference, 95% bootstrap CI (10,000 resamples), proportion-of-seeds-exceeding-(c); (a)/(b)/seeded-GA comparisons stay two-sample Wilcoxon rank-sum. Pre-registration is now executable as written.
- **Fix B (§1/§3/§6):** the (c)-is-a-lower-bound framing applied — the claim sentence now measures evolution's marginal value over the best starting point; §3 states (c) IS in the seeded GA's initial population so any improvement is attributable to selection/crossover/mutation; the YES branch annotates "beats (c)" accordingly.
- **Note C (§10 risk 4):** gen-0 diversity/trapping discussion note added (seeds may cluster in gene space; elitism bounds the floor, not the ceiling).
- Hashes: `research/paper_plan_rq1.md` before `6cb7ba4b8bccf950` → after `69204e2af9228f01`; backup `audit/backups/phase3_fixes/paper_plan_rq1.md`.
- Phase 3 sequence unlocked: smoke test (measures random-search wall-clock) → literature pass (anchor count) → report at smoke completion → main campaign if both gates pass. Pre-registered rule branches (YES/PARTIAL/NO) locked against post-hoc reframing.

## C-21 | 2026-12-09 | RQ1 scoping doc revised per gate review (Fixes 1-3, Flags 1-3, §11 relaxed); C-a/C-b/C-c answered

- **Fix 1 (§4):** the seeded-GA arm rewritten verbatim per the reviewer: initial population = exactly the 100 historical blueprints, zero random individuals (locked by spec §2) — no partial-random hybrid.
- **Fix 2 (§6):** the decision rule now has three pre-registered branches — YES (beats random at p<0.05 AND beats static at p<0.05 AND matches/beats unseeded; matching random does not count as YES), PARTIAL (beats unseeded but not static — the most likely outcome, previously homeless), NO (fails to beat static or loses to unseeded).
- **Fix 3 (§8 / C-c):** the random-search 2-5 min/seed estimate was an unmeasured guess inconsistent with the GA arms; reconciled to ~45-90 s/seed (identical per-evaluation work, identical batched vectorisation), to be measured at the Phase 3 smoke test before the campaign; total revised to ≈2.5-4 h.
- **Flag 1 (§7):** related-work allocation marked provisional — if the literature pass surfaces 10+ anchors it expands to 0.75-1.0 pages, taking priority over Fig 1 then Table 2.
- **Flag 2 (§7):** Table 3 folded into results prose (4×3 values read as two sentences); ~0.3 page freed for related work.
- **Flag 3 (§10):** risk-1 mitigation rewritten honestly — the negative case yields a negative-result paper WITHOUT the "when" experiments; claim scoped to what the design measures.
- **§11 criterion 2:** relaxed per the locked KDU decision — Phase 3 compute proceeds in parallel with the call; artefacts re-sized at submission; archived for 2028/re-target if the call slips.
- Hashes: `research/paper_plan_rq1.md` before `d3ed9bea2462b1fd` → after `6cb7ba4b8bccf950`; backup `audit/backups/rq1_revision/paper_plan_rq1.md`.
- **C-a (deception sign):** the CSV convention is deception = Hertzon direct − surrogate (positive = surrogate under-predicted, i.e. over-claimed stealth). The halt report's "+9.33 dB" for the P-38 was computed in the opposite sign (surrogate − Hertzon) — a reporting inconsistency, not a numeric error; the CSV's −9.33 and the halt report's +9.33 are the same measurement. The paper states the convention at first use.
- **C-b (unit-truth modelling):** the original design intent is an additive-dB correction on the analytic baseline (σ_pred = σ_analytic · 10^(f(x)/10)) — multiplicative in linear space; the fit's y = sigmaDb − baselineDb (a dB difference) is the evidence. The pre-fix `10.^resid` was an implementation slip implying a third, physically incoherent interpretation. The fixed application and the paper's stated semantic model agree — consistent.
- **C-c (per-arm compute):** seeded GA measured 33-49 s/run (two runs); unseeded GA structurally identical (~45 s, unmeasured); static baseline ≈0.05 s (100 evals); random search unmeasured, reconciled estimate ~45-90 s/seed (C-c/Fix 3 above). The 3-5 h→2.5-4 h estimate assumes 2 ablation axes (operator rates 20 runs; panel-size 30 runs optional). Bottleneck: the Hertzon post-hoc RAM floor (7.0 GB pre-flight queueing), not EA compute.

## C-20 | 2026-12-09 | Pivot integrity corrections (Steps 1-3) + gate v1 correction note (Step 4)

- **Step 1 — residual application fixed** (`matlab/uav_rcs_predict.m`): `10.^(resid)` → `10.^(resid/10)` (dB residuals were applied as log10 — 10× too strong — since the first surrogate). Permanent unit-truth assertion added after every prediction: returned dB = baseline dB + applied residual dB to 1e-6 (`uav:rcs:unitTruth`). New `matlab/tests/test_rcs_predict_truth.m`: known-truth regression on DoE samples 18/4/27 vs 2× the shipped LOOCV RMSE. Hashes: before `88aa7ff0bc295cf9` → after `5f878c1f24fe73d3`. Test: sample 18 error −0.268 dB (was +105 dB pre-fix); `test_rcs_predict_truth: PASS`.
- **Step 2 — RMSE ×10 reverted** (`matlab/uav_rcs_fit.m`): `rmseCvDb`/`rmseTrainDb`/`cvPredictionsDb` restored to the original semantics (the fit's y was always dB; the same-day ×10 "fix" was itself the error). Shipped model refit; `rmseCvDb` = 0.649 (60°) / 0.982 (90°) dB. Hashes: before `5717268bf077f129` → after `267ab1fab4da5f22`. `test_rcs_fit: PASS`.
- **Step 3 — deception index regenerated** (`audit/surrogate_deception_index.csv`): all rows recomputed with the fixed application. Corrected signed deception (hertzon − surrogate): P-38 90° −9.33, Spitfire −4.09, B-17 −1.01; gated v1 winner −2.58/−1.61/−0.44; gated v2 winner −2.64/−6.84/+1.84; ungated winner −19.35/−5.80/+1.55. The −117/−112/−109 dB and the 11.3/14.9 dB winner errors are retracted as application-bug artifacts. Hashes: before `3c84c2e3e4dcf7dd` → after `1380b492ff340a45`. Model hash: before `6be6070bae5e61d3` → after `e8d9165900588ada`. Backups: `audit/backups/pivot_integrity/` (manifest with before/after sha256).
- **Step 4 — gate v1 correction note** (`audit/gate_v1_correction.md`): 1-page integrity note for the paper. Supersedes conflicting RCS numbers in C-14 through C-18 and gate v1 §1/§3/§4. Direct Hertzon solves, the R²-gate decision, the LOOCV machinery, and the trio hardware-wall measurement are unaffected. Per the pivot: RCS is post-hoc validation only — no further surrogate work in this cycle; no EA/DoE re-runs in this pass.

## C-19 | 2026-12-09 | PASS HALTED per PART 5 — AI-1/AI-2 findings overturn gate v1 evidence; no artifacts changed

- **AI-1** (`audit/ai1_rmse_bug_blast_radius.md`): verdict at time of writing "no conclusions changed" — superseded within the same pass by AI-2 (below). Factual inventory stands: the deception CSV is independent of `rmseCvDb`; the gate criterion is R²-only (`uav_rcs_fit.m` lines 170-173); the mislabeled values survive only as historical quotes (C-06/C-14 items flagged for correction-by-reference).
- **AI-2** (`audit/ai2_305dbsm_reality_check.md`): the "275-305 dBsm degenerate geometries" were an analyst ×10 error on an already-dBsm CSV — true scaled values 17.8-30.5 dBsm, physically plausible; the LHS gene vectors are ordinary aircraft (sample 18: 8.95/5.36/2.49 m); the "~200 dB residual span" was the same ×10 error (true span ~20 dB). **Root discovery: `uav_rcs_predict.m` line 100 applies dB-trained residuals as log10 (`10.^resid` instead of `10.^(resid/10)`) — every surrogate prediction since the first surrogate is 10× too strong in dB.** This poisons the EA stealth fitness (all optimization history), the winner validations, and the deception index. Corrected expectations: gated v1 winner 90° error 0.39 dB (not 11.3); P-38 90° deception +9.33 dB (not −117).
- **Also retracted:** the AI-1 "RMSE unit bug fix" of the same day — the original stored `rmseCvDb` values (0.649/0.982/1.4456) were already correct dB (the fit's y was always dB); the ×10 applied in that "fix" corrupted the stored fields and must be reverted. The mislabeled-value inventory in AI-1 §1 is itself revised accordingly.
- **Halted** at the reviewer's PART 5 rule: no code, model, CSV, or report artifact changed in this halt. Await reviewer direction on the correction sequence (predict fix → rmseCvDb revert → deception index regeneration → EA evidence chain re-run → gate report re-issue).

## C-12a | D1 calibration addendum | the "need minus 0.5" formula was wrong; the data set the floor

- The reviewer's original formula (8.6 GB need − 0.5 = 8.1 GB threshold) assumed a memory model Windows does not obey. The measured evidence — the 8.6 GB me262a1 solve SUCCEEDED at 7.0-7.1 GB available via standby reclaim — is the correct basis. Threshold 7.0 GB (demonstrated-working floor), escape hatch 4 h ram-timeout → reported failed → PARTIAL, never a tree kill. Recorded at the reviewer's explicit request so the audit trail shows diagnostic honesty rather than retroactive justification.

## C-18 | Trio completed; hardware convergence wall measured; converged-only refit; Tier B; Q1/Q3 answers; RMSE unit bug fixed (2026-12-09)

- **Trio (corrected knobs, completed 2026-12-09):** 15/15 solved, 0 failed, ~50 min wall (165-285 s/solve; the "15 jobs x 4 passes inside each job, not 60 solves" decomposition note is recorded for the gate's compute accounting). Convergence: **0 of 15 converged** — the solver itself states the wall: "Stopping refinement: the next pass would need about 11.1 GB of memory, 7.7 GB available. Reduce Maximum Refinement" (p38 a0 driver.log). The DoE's simplified LHS geometries start at ~18.7k tets and refine fine; 9k-face aircraft meshes start at 46-64k tets, so pass 2+ on production meshes is RAM-infeasible on this 16 GB machine (post-reboot ~13 GB free would fit pass 2 only). Values at 90 deg match the Evidence Package section-4 values within +0.49/+0.00/+0.59 dB (p38/spitfire/b17) — the beam aspect is mesh-stable across lambda 0.5→0.33; the P-38's 0 deg value moved 5.25→7.97 dBsm — head-on remains the unstable aspect. Results: `audit/trio_corrected_results.json`. Fix 2's 500-job 4-pass campaign is therefore hardware-bounded on this machine and is re-scoped in the gate report (mesh decimation, a larger-RAM machine, or a redefined criterion — reviewer decision).
- **Converged-only refit (Q1):** the DoE's durable convergence record (recovered from the harness temp workspace and preserved at `audit/backups/fix1/rcs_doe_results.json` + `models/rcs_doe_convergence.json`) shows 13-24 of 31 samples NON-converged per aspect (90 deg: 14/31; 45 deg: 7/31 converged). Under the earlier authorization ("3+ implausible → flag + refit"), `uav_rcs_fit.m` gained a per-aspect `validMask` with a distinct INSUFFICIENT-DATA gate class, and the surrogate was refit on converged solves only. Shipped scores: 60 deg R2 0.944 / RMSE 6.49 dB (true dB after the unit fix below), 90 deg R2 0.967 / 9.82 dB; fallbacks 0/30/45/120/180 (0/30/180 R2-gate failures on converged data; 45/120 insufficient data). `test_rcs_fit: PASS`. The reviewer's newer instruction ("do not change the shipped surrogate — disclosure only") arrived after the refit landed; both fits' full tables are disclosed in the gate report and the shipped-model choice is the reviewer's decision at the gate.
- **RMSE unit bug fixed:** `rmseCvDb`/`rmseTrainDb`/`cvPredictionsDb` previously stored log10(m^2) values mislabeled as dB (the shipped 90 deg RMSE read "0.98 dB" but was 9.82 dB). The fit now stores true dB; refit regenerated the model; test PASS. Any artefact quoting the old "0.65/0.98 dB" RMSE inherits this correction.
- **Tier B (analysis-only, converged-only LOOCV, true dB):** absolute-dBsm target vs residual target — 0 deg 0.817 vs 0.495, 30 deg 0.882 vs 0.169, 60 deg 0.991 vs 0.944, 90 deg 0.988 vs 0.967, 180 deg 0.835 vs 0.562 (absolute wins R2 everywhere); absolute RMSE stays 6.7-29.9 dB. Verdict on the reviewer's question: the analytic model is NOT the 100 dB error source at realistic scales (P-38 analytic 16.04 vs trio FEM 18.68 = 2.6 dB; winner 0 deg 2.6 dB) — the analytic fallback is defensible; the DoE's degenerate-scale sampling is the flaw.
- **Q1 classification:** the 90 deg outliers are genuine FEM outputs of degenerate LHS geometries — samples 18/25/27/3 CONVERGED with Hertzon values 275-305 dBsm against sane analytic baselines (~18 dBsm); samples 1/2/19 are non-converged artefacts. The ~200 dB residual span is the DoE sampling flaw, not solver garbage and not analytic-model noise. Tier C resampling (`research/surrogate_hardening_plan.md` item 0) is the Phase-3 fix; not applied at gate v1.
- **Q3 deception index (deliverable):** `audit/surrogate_deception_index.csv`. Reference geometries at 90 deg: surrogate 135.71/134.01/138.14 dBsm vs Hertzon 18.68/22.21/29.42 → signed deception **-117.03/-111.80/-108.72 dB** — the surrogate is structurally inapplicable outside the DoE's degenerate regime (worse than the reviewer's "5-15 dB" branch). Winner rows: ungated +50.7 dB (the phantom), gated v1 -2.58/-1.61/+11.29, gated v2 -2.64/-6.84/+14.92.
- **Gated v2 EA re-run (on the converged-only surrogate, `runs/r20261209-121635-fix7converged`):** 1000 gens, 32.7 s EA time, winner direct-Hertzon [5.68, 4.64, 14.91] dBsm — best at 0/45 deg of all runs — with **the first converged EA validations in project history (0 deg and 90 deg = true)**. The 90 deg error (14.92 dB) persists despite the shipped 9.82 dB RMSE: the EA selects exactly the atypical geometry (optimizer's curse; measured, disclosed).
- **Sequence note:** the reviewer's S1 ordering (Tier B before the EA re-run) arrived after the EA re-run had already completed under the earlier authorization; Tier B is analysis-only and does not affect the re-run's validity.

## C-14 | Fix 1 gate APPLIED | LOOCV R2 > 0.7 gate triggers the declared analytic fallback on 5 of 7 aspects

- Finding (rebuilt 31x7 DoE): leave-one-geometry-out R2 per aspect = [0.544, 0.596, 0.133, 0.528, 0.940, 0.772, 0.518] for 0/30/45/60/90/120/180 deg. Only 90 deg (0.940, LOOCV RMSE 1.45 dB) and 120 deg (0.772, 1.44 dB) clear the locked 0.7 gate. The GP loses on every aspect (gpR2Cv down to -13.7), so all shipped residuals are ridge.
- Files: `matlab/uav_rcs_fit.m` (gate: aspects with best attempted LOOCV R2 <= 0.7 get method='analytic', NaN headline scores, `model.gate` + `model.r2Attempted` disclosure, source string names the fallback aspects), `matlab/uav_rcs_predict.m` (method='analytic' -> NO residual applied; the analytic PO baseline stands), `matlab/tests/test_rcs_fit.m` (aligned cfg aspects with the shipped DoE; asserts the gate disclosure contract: NaN shipped scores + gate/r2Attempted fields for fallback aspects, finite CV only on shipped aspects).
- Re-fit from the stored 31x7 DoE (no new solves): shipped scores [NaN NaN NaN NaN 0.940 0.772 NaN], source "…analytic PO fallback (LOOCV R2 <= 0.7 gate) for aspects: 0/30/45/60/180 deg". Backups: `audit/backups/fix1/rcs_surrogate.mat.*.bak`.
- Re-test evidence: `test_rcs_fit: PASS; train R2=[0.7655 0.7901 0.5226 0.7384 0.9712 0.8695 0.7461], LOOCV R2=[NaN NaN NaN NaN 0.9396 0.7724 NaN] (NaN = declared analytic fallback), RMSE=[NaN NaN NaN NaN 1.4456 1.4399 NaN] dB, gate=[0 30 45 60 180]`.
- Meaning for the EA: fitness uses the analytic PO baseline at 0/30/45/60/180 deg and the calibrated residual only at 90/120 deg. No silent negative-R2 surrogate anywhere; the fallback is machine-readable (`model.gate`) and human-readable (`model.source`).

## C-15 | Trio knob correction | MaximumRefinement caps TETRAHEDRA; lambdaTarget 0.5 froze refinement at pass 1

- Finding: the v4 trio ran only ONE adaptive pass per job (p38 a0: 46,535 tets, 14.6 s pass, converged=false). Two causes: (a) lambdaTarget 0.5 is coarser than the solver's own accuracy limit ("A resolution greater than 0.33 may cause accuracy issues"), and (b) MaximumRefinement=40000 caps TETRAHEDRA and 40000 < the 46,535-tet initial mesh, so refinement was impossible and the adaptive loop stopped after pass 1.
- Corrected knobs for convergence runs: `--lambda-target 0.33` (the accuracy limit) and `--max-refinement 100000` (peak ~6.5-7 GB, inside the 7.0 GB pre-flight threshold). The trio re-runs with these knobs; its convergence flags decide whether RQ2 evidence is "4-pass converged" or must stay labelled "pass-1 estimate".

## C-17 | A1/A2 investigation | 90 deg anomaly resolved: R2-gated accuracy is variance-relative, not absolute; old trio values were pass-1 artifacts

### A1 - the winner's 11.3 dB error at 90 deg (2026-12-09)

Method: independent MATLAB recomputation of the LOOCV loop + the winner's position vs the 31-geometry DoE hull (script preserved in the session; numbers below are its output, hand-verified for unit consistency).

- **Hypothesis (b) LOOCV miscomputation: REFUTED.** Fresh leave-one-geometry-out recomputation at 90 deg gives R2 = 0.9396, bit-identical to the shipped model. The metric is genuine: each fold excludes the whole geometry and refits scaling inside the fold.
- **Hypothesis (a) extrapolation outlier: REFUTED.** The gated winner lies INSIDE the DoE hull: nearest standardized 8D distance 1.23 (next 2.00, 2.04), per-feature percentiles 19-61 %, and its raw 90 deg residual (-1.30 log10) is NOT clamped (range [-8.49, +11.97]).
- **Actual mechanism - in-hull uncertainty that R2 hides.** The 90 deg analytic-vs-FEM residual across the 31 DoE geometries spans [-84.9, +119.7] dB (~200 dB). Three held-out folds err by 54.9 / 34.6 / 25.0 dB. R2 = 0.94 says the ridge explains 94 % of that enormous variance; the leftover absolute accuracy is the LOOCV RMSE = 14.5 dB. Decomposition at the winner: analytic baseline 12.37 dBsm + applied residual -13.0 dB = -0.61 dBsm (surrogate), vs Hertzon direct 10.68 dBsm (true residual -1.7 dB) -> residual model error +11.3 dB, exactly the LOOCV RMSE class. Self-consistent with the validation record.
- **Gate-design finding (carried to the gate report):** the LOOCV gate enforced R2 > 0.7 but R2 alone does not bound absolute error when residual variance is dominated by a few extreme geometries. Every reported R2 must be paired with its RMSE and, for EA-found geometries, with the extrapolation caveat - even when the winner turns out in-hull. Wording per the locked framing: "90 deg LOOCV R2 = 0.94 (interpolation within DoE hull) - winner's direct-Hertzon error = 11.3 dB (in-hull residual-model error, LOOCV RMSE class 14.5 dB). LOOCV R2 is not a validation metric for out-of-hull designs."
- **Hypothesis (c) non-converged reference: still live.** The 10.68 dBsm reference came from the default-knob pass-1 validation. The corrected-knob trio measures the pass-1 -> 4-pass shift at 90 deg on the reference aircraft; results land in the gate report.
- The framing insight the user anticipated ("LOOCV R2 quantifies interpolation, not extrapolation; the EA explores outside the hull") remains TRUE AS A GENERAL CONSTRAINT and is stated in the gate report verbatim; at 90 deg specifically the winner is in-hull, so the operative finding is the variance-relative-accuracy one above.

### A2 - previous "converged" trio values were pass-1 artifacts (2026-12-09, dated supersession)

- **Superseded:** every P-38 / Spitfire / B-17 RCS value in `Evidence Package.md` section 4 was produced by solves that NEVER refined past adaptive pass 1: the job's `MaximumRefinement=40000` caps tetrahedra and the initial meshes at those settings had 46,535+ tets, so the adaptive loop could not create a second mesh (C-15). The values are pass-1 estimates on lambdaTarget-0.5 meshes (coarser than the solver's own 0.33 accuracy limit). They are NOT converged RCS.
- **Replacement:** the corrected-knob re-run (lambdaTarget 0.33, maxRefinement 100000, 4 passes) is the gate-v1 source for the trio. Corrected values + per-solve convergence flags are inserted here and into the gate report when the re-run lands (queued; throttled behind the 7.0 GB RAM pre-flight at write time).
- Any artefact still citing the old section-4 trio numbers (including the Evidence Package itself) inherits this supersession note by reference.

## C-16 | Fix 3 (gated) | EA re-run on the gate-compliant surrogate + winner comparison

- Run: `runs/r20261209-043527-fix7gated` (popSize 100, 1000 generations, seed 42, seedBlueprints all, validateBest). Completed 1000 generations in 48.3 s EA time; best fitness 3.58312.
- Fitness-scale caveat: the gated fitness is NOT comparable to the earlier 0.166/0.202 runs - 5 of 7 aspects now use the analytic PO baseline inside the fitness, which redefines the landscape. What IS comparable is the direct-Hertzon validation of each winner.
- Gated winner validation (0/45/90 deg): surrogate [9.87, 9.80, -0.61] dBsm vs Hertzon [7.30, 8.19, 10.68] dBsm -> errors [-2.58, -1.61, 11.29] dB, converged [false, false, false] (default validation knobs, pass-1).
- The gate's effect is measurable: the UNGATED run's winner claimed surrogate -40.9 dBsm at 0 deg where Hertzon said 9.8 (50.7 dB error). The gated winner's 0/45 deg errors are 2.58/1.61 dB - the EA optimized against the honest baseline and full-wave FEM confirms it.
- Winner comparison (direct-Hertzon, both partially converged except old 0 deg): 0 deg 7.30 vs -6.36 (+13.7 dB, new winner worse head-on), 45 deg 8.19 vs 10.12 (-1.9 dB), 90 deg 10.68 vs 18.39 (-7.7 dB). Mixed trade: head-on for beam/quarter aspects. Full verdict in the gate report.
- Operational note: a first attempt failed instantly - `ls` appended a trailing slash to the run id and MATLAB received a string ending in `\'` (escaped quote, unterminated string). Fixed by writing the run id through a file and stripping whitespace; re-run completed.

## C-04 | Bridge robustness | Stop no longer force-kills MATLAB mid-export

- Files: `server/server.js` (backup: `audit/backups/fix5/server_server.js.20261207T205621Z.bak`), `matlab/uav_export_results.m` (figure block wrapped in try/catch; `report_html` skips unrendered figures)
- Reason: bridge test exposed that a blind 120 s `STOP_KILL_MS` timer force-killed MATLAB during legitimate post-stop exports (exit code 1, bogus `error` status, exports half-written). Under solver-pool load exports take minutes. The kill now fires only when the heartbeat is stale in a non-exporting state, with a 15-minute hard cap. Exports hardened so one failed figure cannot cost the run its report or status.
- Re-test evidence: `node test-bridge.js` full suite: `run r20261207-224317-7203: start/pause/resume/stop/downloads OK`, `test-bridge: ALL TESTS PASSED` (this run includes pause, resume, stop-at-gen-19 with exports completing, all download checks, traversal checks, the sub-100 block, and the opt-in path).

## C-05 | Phase 0 | Guideline study artefacts (read-only sources)

- Files created: `research/guideline_summary.md`, `research/guideline_compliance.md`; sources: 5 local PDFs (read-only), KDU IRC SOP (downloaded to scratch, never modified), live web check.
- Key recorded discrepancies: font conflict (Cambria full paper vs Times New Roman 2026 abstract vs Cambria 2025 abstract); paper-review criteria named in the task not found in local sources (only oral/poster judging rubrics exist); no double-blind rule found; 20th IRC 2027 call not yet published. GUIDELINE-MISSING not triggered.

## Pending (not yet changed)

- Fix 1: LHS DoE rebuild (30 geometries x 7 aspects) + Kriging/GP vs ridge fit with the R^2 > 0.7 gate, chained behind the pool.
- Fix 2: convergence campaign with tuned `lambdaTarget`/`maxRefinement` + raised passes (WWII trio first), pass counts recorded per aircraft.
- Fix 6/7: export open-checks, first-50-generation reproducibility, gen-1/500/1000 fitness from the fixed run (after Fix 1).
- Fix 8: ANSYS Student + Abaqus Student installs to E:\ (downloads pending).
- Fix 9: Hertzon machine PATH + MCP registration.
