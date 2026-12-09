# Surrogate Hardening Plan (Phase 3 proposal — DRAFT, awaiting approval)

**Status:** Phase 3 proposal only. Nothing here is implemented at gate v1. The shipped
surrogate and all gate v1 numbers are untouched by this document.

## Why the current surrogate cannot be hardened in place

Gate v1 evidence (see `audit/report_fix.md`, `audit/surrogate_deception_index.csv`):

1. The 31-sample LHS DoE sampled the full gene cube, including degenerate geometry
   scales. Converged FEM solves at those scales return up to ~305 dBsm while the
   analytic baseline reads ~18 dBsm — a ~100+ dB divergence that is a property of the
   sampled geometries, not of either model alone (Tier B, Q1).
2. The residual-target surrogate therefore learns the DoE's degenerate-scale structure.
   Its LOOCV quality (R² 0.94-0.99 on shipped aspects) describes that distribution, not
   the blueprint-class geometries the project cares about.
3. The deception index proves the transfer failure: ~-110 dB signed error on the
   P-38/Spitfire/B-17 references, and 11-15 dB errors on the EA's own winners at 90°.
4. The 31-sample budget also leaves 2 of 7 aspects with too few converged solves to fit
   at all (45°: 7, 120°: 9).

## Proposed work items

### (0) DoE resampling with physical plausibility bounds — prerequisite for everything else
- Tighten the LHS domain to realistic airframe scales (bounds derived from the 100
  blueprint seeds' gene ranges, padded ~20%), or add a rejection test on decoded
  geometry (mass/scale sanity) before a DoE sample is accepted.
- Re-solve the DoE: 31 geometries x 7 aspects at the corrected knobs
  (lambdaTarget 0.33, maxRefinement 100000) ≈ 217 solves ≈ 11-13 h at 1 worker
  (measured trio pace 165-285 s/solve).
- Expected effect: removes the ~200 dB residual span so the residual target becomes a
  meaningful correction.

### (i) Direct-dBsm surrogate target (Tier B carried into production)
- Tier B analysis (gate v1): the absolute-dBsm target beats the residual target on
  LOOCV R² at every fittable aspect (0°: 0.817 vs 0.495; 30°: 0.882 vs 0.169;
  60°: 0.991 vs 0.944; 90°: 0.988 vs 0.967; 180°: 0.835 vs 0.562) on the CURRENT DoE.
- Adopt it after the (0) resampling; absolute-RCS prediction also removes the analytic
  baseline's structural errors from the EA's fitness path.

### (ii) Triple acceptance gate
- Ship an aspect's surrogate only if: LOOCV R² > 0.7 **AND** LOOCV RMSE ≤ 3 dB
  **AND** 95th-percentile held-out error ≤ 6 dB. Gate v1 evidence: the R²-only
  criterion passed 90° at RMSE 9.8 dB (Tier B, converged data) — insufficient alone.
- Failing aspects ship the declared analytic fallback exactly as gate v1 does.

### (iii) Adaptive infill / EGO loop
- 3-5 rounds: run the EA on the current surrogate → Hertzon-solve the winner plus the
  top-k uncertain genomes (k≈8-10) → augment the DoE → refit → repeat.
- Compute: ~(3-5) x 10 solves ≈ 350-700 extra solves ≈ 17-34 h at 1 worker at the
  measured pace — 2-4 overnight runs, fits a weekend only if (0) is NOT re-solved the
  same weekend. Do (0) and (iii) on separate weekends.

### (iv) GP-variance penalty in the EA fitness
- Add the surrogate's predictive variance to the fitness so the EA cannot exploit
  surrogate uncertainty (the optimizer's-curse effect measured at gate v1: LOOCV RMSE
  ~1 dB class on the DoE while the winner errs 14.9 dB at 90°).
- Requires a variance-capable model (GP or ensemble); pairs naturally with (i).

## Compute accounting (1 worker, measured 165-285 s/solve)
| Item | Solves | Wall time |
|---|---|---|
| (0) resampled DoE | ~217 | 11-13 h |
| (iii) EGO rounds (3-5 x 10) | 350-700 | 17-34 h |
| (iv) fitness variant (no new solves) | 0 | ~0 (EA time only, minutes) |
| Validation trio after each refit | 15 | ~1 h |

## Acceptance
Each item lands only with: per-aspect triple-gate table, deception index re-run
(references within ±3 dB is the success bar), and a fresh gated EA re-run whose
winner's direct-Hertzon errors are reported in full.
