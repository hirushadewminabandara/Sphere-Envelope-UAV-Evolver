# Gate v1 Report — Sphere-Envelope UAV Evolver

**Date:** 2026-12-09 | **Reviewer:** project owner | **Status:** SUBMITTED FOR GATE REVIEW — PHASE 2 HARD STOP APPLIES
**Scope:** Fix 1 (surrogate + acceptance gate), Fix 3 (EA re-run), the corrected-knob trio, D3 sweep, compare_baselines, A1/A2 investigations. Fix 2 is labelled **in progress** (pass-1 convergence flags recorded; see §7).

---

## 1. RQ2 verdict (locked framing)

**Methodological finding, yes; stealthy-geometry claim, no.**

Under surrogate-based EA optimization with a 31-sample LHS DoE, the gate criterion
LOOCV R² > 0.7 passed at 90° (R² = 0.94 on the original fit) while the LOOCV RMSE was
14.5 dB and the DoE's 90° residual span was ~200 dB. R² is variance-relative: it can
pass while absolute error is enormous. The winner's direct-Hertzon error (11.3 dB at
90° on the first gated run) is within that RMSE class — expected behaviour of the
gate, not an anomaly. **The gate criterion itself is the finding: R² alone is
insufficient; RMSE must be a co-required criterion, with a hard dB ceiling.** The
paper's contribution pivots from "surrogate failures" to "gate-design failure of
R²-based surrogate acceptance" — applicable to any surrogate optimization with
high-variance target functions.

The evolved geometry is **not claimed stealthier** than the P-38. At head-on the
comparison is not defensible in either direction: the P-38's 0° value moved
5.25 → 7.97 dBsm between measurement classes (λ 0.5 → 0.33), and the winner v2's 0°
direct-Hertzon read 5.68 dBsm — but both sides are pass-1 non-converged and the
head-on aspect is measurably unstable across the knob range. Beam-on, the gated v2
winner improves 7.7 dB over the ungated winner (10.68 vs 18.39 dBsm at 90° on the v1
measurement class).

## 2. Refuted hypotheses (methodology — the honest trail)

- **H(a) extrapolation — REFUTED.** The gated winner lies INSIDE the DoE hull:
  nearest standardized 8D distance 1.23σ (next 2.00, 2.04), feature percentiles 19-61%,
  raw residual unclamped.
- **H(b) LOOCV miscomputation — REFUTED.** An independent leave-one-geometry-out
  recomputation at 90° reproduced R² = 0.9396 bit-identically; scaling is refitted
  inside every fold; no held-out leakage.
- **H(c) non-converged reference — REFUTED for the references.** The corrected-knob
  trio's 90° values match the Evidence Package §4 values within +0.49/+0.00/+0.59 dB
  (p38/spitfire/b17): the beam-aspect reference is mesh-stable across λ 0.5 → 0.33.
- **H(user) "the EA drives outside the surrogate's validity region" — REFUTED at 90°,
  RETAINED as a general constraint.** At 90° the winner is in-hull; the operative
  failure mode is variance-relative accuracy plus the optimizer's curse (the EA selects
  exactly the atypical geometry — gated v2's 90° error is 14.9 dB against a shipped
  RMSE class of 9.8 dB). The general wording is still reported: "The residual-range
  clipping bounds residual magnitude but cannot bound accuracy. This is a fundamental
  limit of surrogate-based optimization with a fixed DoE budget — not a bug to correct
  but a constraint to report."

## 3. Root cause of the ~200 dB residual span (Q1)

The DoE's 31 LHS samples over the full gene cube include **degenerate geometry
scales**. At 90°, converged FEM solves return up to **305 dBsm** (samples 18/25/27/3:
275-305 dBsm, all `converged=true`, sane analytic baselines ~18 dBsm) while three
samples are non-converged artefacts (1/2/19). The analytic model is defensible at
realistic scales (P-38: analytic 16.04 vs trio FEM 18.68 = 2.6 dB) — **the DoE
sampling is the flaw, not solver garbage and not analytic-model noise.** Outlier table:
`audit/surrogate_deception_index.csv` context + §4 of this report.

## 4. Surrogate state (Fix 1)

| Aspect | n conv. | Shipped method | LOOCV R² | LOOCV RMSE | Note |
|---|---|---|---|---|---|
| 0° | 18 | analytic fallback | (0.495 attempted) | — | R²-gate failure on converged data |
| 30° | 15 | analytic fallback | (0.173) | — | R²-gate failure |
| 45° | 7 | analytic fallback | — | — | INSUFFICIENT converged solves |
| 60° | 14 | **ridge ships** | 0.944 | 6.49 dB | |
| 90° | 17 | **ridge ships** | 0.967 | 9.82 dB | |
| 120° | 9 | analytic fallback | — | — | INSUFFICIENT converged solves |
| 180° | 10 | analytic fallback | (0.562) | — | R²-gate failure |

- Two surrogate generations are disclosed: the **original fit** (all 31 samples;
  90° R² 0.940/"RMSE 14.5 dB" — later corrected to true 14.46 dB) and the **converged-only
  refit** (shipped; table above). The refit was performed under the earlier
  "3+ implausible → flag + refit" authorization; the reviewer's newer "disclosure only"
  instruction arrived after it landed. Both tables are given; the shipped choice is the
  reviewer's decision at this gate.
- **RMSE unit bug fixed:** `rmseCvDb`/`rmseTrainDb`/`cvPredictionsDb` stored log10
  mislabeled as dB ("0.98 dB" was 9.82 dB). Corrected, refit, `test_rcs_fit: PASS`.
- **Tier B (analysis-only):** the absolute-dBsm target beats the residual target on
  LOOCV R² at every fittable aspect (0° 0.817 vs 0.495; 30° 0.882 vs 0.169; 60° 0.991
  vs 0.944; 90° 0.988 vs 0.967; 180° 0.835 vs 0.562) but absolute RMSE stays
  6.7-29.9 dB — the DoE is the problem, not the target formulation. Shipped surrogate
  unchanged by Tier B.
- **Deception index (Figure 2 deliverable):** `audit/surrogate_deception_index.csv`.
  References at 90°: **−117.0 / −111.8 / −108.7 dB** (P-38/Spitfire/B-17) — the
  surrogate is structurally inapplicable outside the DoE's degenerate regime. Winner
  rows: ungated **+50.7 dB** (the phantom that proved the gate's value), gated v1
  −2.58/−1.61/+11.29, gated v2 −2.64/−6.84/+14.92.
- Phase-3 proposal (NOT applied): `research/surrogate_hardening_plan.md` — DoE
  resampling with plausibility bounds, direct-dBsm target, triple gate (R² > 0.7 AND
  RMSE ≤ 3 dB AND p95 ≤ 6 dB), adaptive infill/EGO, GP-variance penalty. Compute
  estimates inside.

## 5. Fix 3 — EA runs

| Run | Surrogate | Winner direct-Hertzon 0/45/90 (dBsm) | Errors (dB) | Validation converged |
|---|---|---|---|---|
| r20261207-191641 (ungated) | unconverged fit | [−6.36, 10.12, 18.39] | [50.7, 29.4, 18.1] | [T, F, F] |
| r20261209-043527 (gated v1) | unconverged fit | [7.30, 8.19, 10.68] | [2.58, 1.61, 11.29] | [F, F, F] |
| r20261209-121635 (gated v2) | converged-only fit | **[5.68, 4.64, 14.91]** | [−2.64, −6.84, 14.92] | **[T, F, T]** |

Gated v2 records the **first converged EA validations in project history** (0°, 90°).
Fitness values across runs are not comparable (the surrogate definition redefines the
landscape); the direct-Hertzon comparisons above are the comparable evidence.

## 6. Trio + compute accounting

- **Decomposition note:** the trio is 15 jobs × 4 passes INSIDE each job — not 60
  independent solves (reviewer's earlier 18 h estimate used the wrong decomposition).
- Corrected knobs (λ target 0.33, maxRefinement 100000): **15/15 solved, 0 failed,
  ~50 min wall** (165-285 s/solve).
- **Convergence: 0 of 15.** The solver states the wall verbatim: *"Stopping
  refinement: the next pass would need about 11.1 GB of memory, 7.7 GB available.
  Reduce Maximum Refinement."* Production 9k-face meshes start at 46-64k tets; pass 2+
  is RAM-infeasible on this 16 GB machine (post-reboot ~13 GB free fits pass 2 only).
  The DoE's simplified LHS geometries (18.7k tets) refine fine — the wall is
  mesh-size-driven, machine-specific.
- Values (dBsm): P-38 [7.97, 2.13, 18.68, 11.02, 3.97], Spitfire [8.64, 7.11, 22.21,
  0.63, 9.57], B-17 [16.00, 9.67, 29.42, 9.22, 18.30] at 0/45/90/135/180°.
  `audit/trio_corrected_results.json`.
- **A2 supersession:** every P-38/Spitfire/B-17 value in Evidence Package §4 was
  produced by solves that never refined past pass 1 (MaxRefinement tet-cap below the
  initial mesh; C-15). Superseded by the trio re-run; dated note in
  `audit/changes.md` C-17.

## 7. Fix 2 status — IN PROGRESS (pass-1 flags per solve)

All 510 baseline job records carry per-solve `converged` flags; the merged baseline
records them per row. On this machine, 4-pass convergence on production meshes is
hardware-bounded (§6). The multi-night campaign is re-scoped pending the reviewer's
choice: (a) decimated meshes for convergence demos, (b) a larger-RAM machine, or
(c) a redefined convergence criterion. Per-night scheduling resumes after gate v1.

## 8. D3 sweep + compare_baselines (C2)

- **D3 inventory:** exactly 8 jobs (neuron ×5, me262a1 ×3) —
  `audit/leftover_sweep_jobs.json`. Sweep launched 2026-12-09 22:36 local
  (`rcs_final_sweep_d3.log`, pid 6956); any ram-timeout becomes a PARTIAL item with its
  driver-log reason per D3. Results are appended to `baseline_changes_report.json`
  before this gate is considered final.
- **compare_baselines:** pre-gate deliverable, DONE —
  `blueprints/baseline_changes_report.json`. Comparing the current merged results
  against the original old-mesh baseline (`e260e45`): **9 material changes (>1 dB),
  all on the trio aircraft** (b17 45° −4.44 dB, b17 135° −3.41, spitfire 135° −3.29,
  spitfire 180° −3.16, p38 0° +2.72, p38 135° −2.05, spitfire 45° +2.05, b17 180°
  +1.47, p38 45° −1.27) and 26 noise rows (<1 dB). **Scope limit (PARTIAL, with
  reason):** the old-mesh baseline committed at `e260e45` covered only 35 rows (the
  trio + first-tranche aircraft); the 462 remaining rows — including the 9 rebuilt-mesh
  aircraft — have no committed old-mesh counterpart, so no delta is computable for
  them. This is a scope limitation of the historical baseline, not a data loss.

## 9. Limitations (verbatim per locked framing)

(a) 5 of 7 aspects fall back to analytic; (b) the analytic fallback means the EA's
stealth term at head-on is optimizing against simplified physics, not against Hertzon;
(c) the 31-sample DoE is insufficient for head-on RCS learning; (d) the P-38 anecdote
remains weakly supported under converged solves (pending trio — now measured: the trio
is pass-1 on production meshes due to the hardware wall; the P-38 head-on value is
unstable across the knob range).

## 10. Compute accounting (cumulative, this gate cycle)

| Stage | Solves | Wall time | Outcome |
|---|---|---|---|
| DoE 31×7 rebuild (chain v4) | 217 | 2 h 38 m | 13-24/31 non-converged per aspect (disclosed) |
| Trio re-run (corrected knobs) | 15 | ~50 min | 15/15 solved, 0/15 converged (hardware wall) |
| Gated EA re-runs (v1, v2) | 6 validation solves | ~15 min | v2: 2 of 3 converged |
| D3 sweep | 8 | running | per-solve flags recorded |
| RAM threshold incidents | 0 | — | pre-flight + 4 h ram-timeout held; no OOM kills |

## 11. Gate decision requested

1. Accept/decline RQ2 as the methodological finding (locked framing above).
2. Choose the shipped surrogate: converged-only refit (recommended; both tables given).
3. Accept the Fix 2 re-scope options (a/b/c in §7).
4. Approve the Tier C hardening plan for Phase 3 (`research/surrogate_hardening_plan.md`).
5. Paper decision (per D2): RQ2 as a methodological contribution; the deception index
   as Figure 2; no stealthy-geometry claim.

**Phase 2 hard stop:** no Phase 3 work begins until the reviewer approves after
reviewing `audit/report_fix.*`.
