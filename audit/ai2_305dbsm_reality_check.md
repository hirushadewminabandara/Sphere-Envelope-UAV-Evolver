# AI-2 — "305 dBsm" reality check — **VERDICT: THE CLAIM DISSOLVES; HALT INVOKED**

**Date:** 2026-12-09 | **Result of the investigation ordered at gate review.**
**This document OVERTURNS parts of gate v1 and invokes the reviewer's PART 5 halt rule
("if AI-1 reveals any conclusion changed, halt the pass and report before continuing").**
The conclusion that changed is larger than AI-1's: see §5.

## 1. The 305 dBsm conversion — confirmed, and it is impossible

305 dBsm = 10^30.5 m² = **3.16 × 10³⁰ m²**. For scale: the cross-section of the Sun's disk
seen from Earth is ~3.4 × 10¹⁶ m²; the Arecibo Observatory's radar echo from Mercury is a
few × 10¹¹ m². No aircraft geometry produces a 10³⁰ m² radar cross-section — the value is
not physically real regardless of any solver flag.

## 2. The value was never real — it was an analyst unit error (mine)

The DoE job records store the scaling chain explicitly
(`audit/backups/fix1/rcs_doe_results.json`):

| sample | σ_model @ka=8 (dBsm) | r_model (m) | r_eq (m) | ratio² | **σ_actual (dBsm)** | converged |
|---|---|---|---|---|---|---|
| 18 | −1.25 | 0.1272 | 4.925 | 1498 | **30.51** | true |
| 25 | −3.92 | 0.1272 | 4.973 | 1528 | **27.92** | true |
| 27 | −2.70 | 0.1272 | 1.355 | 113 | **17.84** | true |
| 3 | −4.49 | 0.1272 | 5.065 | 1585 | **27.51** | true |

The raw solver outputs on the 0.127 m models are **sane** (−1.25 to −5 dBsm). The
ka-similarity scaling (`σ_actual = σ_model · (r_eq/r_model)²`, ratio² ≈ 113-1585 →
+20 to +32 dB) yields **17.8-30.5 dBsm** — entirely plausible beam-aspect RCS for
aircraft-class shapes. **The "275-305 dBsm" values were produced by my Tier B analysis
script multiplying an already-dBsm CSV column by 10** — the same class of unit error as
AI-1's, in my own tooling, not in the pipeline.

## 3. The "degenerate LHS scales" hypothesis is also dead

The gene vectors (decoded, all 13 genes in range):
- sample 18: a=8.95, b=5.36, c=2.49 m; 7 nodes, 1.1 kW — an ~18 m aircraft
- sample 25: a=6.39, b=6.35, c=3.03 m; 6 nodes, 2.9 kW
- sample 27: a=2.63, b=1.28, c=0.74 m; 8 nodes, 1.9 kW — small-UAV class
- sample 3: a=8.02, b=5.22, c=3.11 m; 5 nodes, 0.9 kW

All aspect ratios are ordinary (1.7-3.6). **The LHS never sampled absurd scales** — the
gene bounds (`radius [0.5, 5]`, `thickness [0.05, 2]`, `rx [0.6, 2.5]`, ...) keep the
design space physical. Consequently:
- the ~200 dB "residual span" was also the same ×10 error — the true 90° residual span
  across the DoE is **~20 dB** (physically normal, exactly the reviewer's "10-30 dB");
- the "31-sample DoE is insufficient / degenerate-scale sampling" limitation is
  **withdrawn**; the DoE is better than the gate draft claimed.

## 4. What the investigation exposed instead — a REAL pipeline bug

With the absurd values gone, one anomaly remained and it is decisive:
`uav_rcs_predict(sample 18)` returns **135.54 dBsm against a truth of 30.51 dBsm — on the
surrogate's own training sample.** Root cause chain (all three links verified in source):

1. `uav_rcs_build_surrogate.m`: `sigmaDb = 10 * log10(sigma)` → residuals trained in **dB**.
2. `uav_rcs_fit.m`: `y = sigmaDb − base` (both dBsm) → the model's coefficients are in **dB**.
3. `uav_rcs_predict.m` line 100: `sigmaLin .* 10.^(resid)` → `10^x` adds **10·x dB**, so a
   residual trained as +11.97 dB is applied as **+119.7 dB**. The correct expression is
   `10.^(resid/10)`.

**This bug has been in every surrogate prediction since the first surrogate.** It poisons:
the EA's stealth fitness term (10× too aggressive — every optimization run in project
history), all winner validations, and the deception index.

Corrected expectations (analytic, from the trained residuals):
- gated v1 winner, 90°: surrogate-correct = 12.37 + (−1.3) = 11.07 dBsm vs Hertzon 10.68
  → **0.39 dB error** (not 11.3 dB)
- P-38 reference, 90°: 16.04 + 11.97 = 28.01 dBsm vs trio 18.68 → **+9.33 dB** (not −117 dB)
- Spitfire / B-17 rows and the gated v2 winner: must be recomputed after the fix.

## 5. Verdict

**Neither Branch (a) nor Branch (b) holds — the posed dichotomy dissolves.**
- The LHS geometries are physically plausible (§3); there are no degenerate scales.
- The solver's converged=true on these samples is trustworthy as far as the evidence
  goes: the raw model-space outputs are sane and the scaling is deterministic arithmetic.
- The 275-305 dBsm values were an error in my analysis script (dBsm × 10).

**The real findings, replacing the gate draft's §1/§3/§4 evidence chain:**
1. **A shipped-code unit bug**: `uav_rcs_predict.m` applies dB residuals as log10
   (10× too strong). Every stealth fitness evaluation and surrogate validation in project
   history is affected. This is a Phase-1 product fix (`10.^(resid/10)`), plus a full
   re-run of the EA evidence chain under the corrected fitness.
2. **Two analyst unit errors in the gate cycle** (the Tier B/A1 ×10 inflation; the
   "RMSE unit bug fix" of AI-1 — the original stored `rmseCvDb` values 0.649/0.982/1.446
   were already correct dB; my ×10 "fix" corrupted them and must be reverted).
3. The honest post-fix methodological finding is milder and still real: the surrogate's
   residual model transfers imperfectly from the DoE to the reference aircraft
   (~+9 dB class at the P-38 90°) — an in-hull/out-of-sample generalisation gap, not a
   structural inapplicability.

## 6. Halt

Per the reviewer's PART 5 rule ("if AI-1 reveals any conclusion changed, halt the pass
and report before continuing — do not silently correct and proceed"), this pass is
**HALTED**. Conclusions that changed: the deception index (primary evidence of
D-Gate-1), the winner-error findings of D-Gate-2, the §1/§3/§4 evidence chain of the
gate report, and the rmseCvDb "fix" of AI-1 itself. No code or artefact has been changed
in this halt — the shipped surrogate, `uav_rcs_predict.m`, the deception CSV, and the
stored rmseCvDb fields remain exactly as reviewed, pending the reviewer's direction on
the correction sequence.
