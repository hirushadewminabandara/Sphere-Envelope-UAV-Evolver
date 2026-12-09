# Gate v1 Correction Note

**Date:** 2026-12-09 | **Status:** integrity note — supersedes the RCS numbers in
`audit/report_fix.md`/`.json` and `audit/changes.md` C-14 through C-18 where they
conflict. Written for citation by the paper (one-paragraph integrity note).

## The bug

`uav_rcs_predict.m` applied the surrogate's residual with `10.^(resid)` where `resid`
is trained in decibels (`sigmaDb − baselineDb`, both 10·log10 of m²). `10^x` adds
10·x dB, so every surrogate prediction with a non-zero residual was **10× too strong
in dB**, from the first surrogate onward. The correct application is `10.^(resid/10)`.
A permanent unit-truth assertion (returned dB = baseline dB + residual dB, tolerance
1e-6) now runs on every prediction, and `matlab/tests/test_rcs_predict_truth.m`
regresses three known-truth DoE samples (18, 4, 27) against 2× the shipped LOOCV RMSE.

During the same investigation, a second error — the 2026-12-09 "RMSE ×10 fix" — was
reverted: the fit's residual `y = sigmaDb − baselineDb` was always in dB, so the
original stored `rmseCvDb`/`rmseTrainDb`/`cvPredictionsDb` values (0.649 / 0.982 /
1.4456 dB class) were correct; the ×10 "fix" corrupted them. Also retracted: the
"275-305 dBsm degenerate LHS geometries" claim (an analyst ×10 error on an
already-dBsm CSV — true scaled values 17.8-30.5 dBsm, physically plausible; the LHS
gene vectors are ordinary aircraft; the "~200 dB residual span" was the same ×10
error — true span ~20 dB).

## What was affected

- **Every EA stealth fitness evaluation in project history** (10× too aggressive).
- Every stored surrogate validation value with a non-zero residual, including the
  gated winners' 90° surrogate readings and the deception index.
- NOT affected: direct Hertzon solves (all trio/baseline/validation truth values),
  the R² gate decision (R²-only criterion), the LOOCV machinery (verified
  bit-identical by independent recomputation), the trio hardware-wall measurement.

## Corrected numbers

- **Deception index** (`audit/surrogate_deception_index.csv`, regenerated):
  P-38 90° **−9.33 dB**, Spitfire **−4.09**, B-17 **−1.01**; gated v1 winner
  −2.58/−1.61/**−0.44**; gated v2 winner −2.64/−6.84/**+1.84** (0/45/90°). The
  previously reported −117/−112/−109 dB and the 11.3/14.9 dB winner errors were
  artifacts of the application bug.
- **Shipped surrogate RMSE (reverted, true dB)**: 60° 0.649, 90° 0.982.
- Shipped surrogate aspect table unchanged otherwise: ridge ships at 60°/90°
  (LOOCV R² 0.944/0.967); analytic fallback at 0/30/45/120/180°.

## What the paper will claim about RCS

RCS is **post-hoc validation only** — it is no longer a fitness term. One Hertzon run
on the evolved winner per comparison arm will be reported in a single table as
integrity evidence, with this one-paragraph note: the surrogate pipeline carried a
residual-application unit bug (dB residuals applied as log10, 10× too strong) that was
found by a known-truth regression, fixed with a permanent unit-truth assertion, and its
historical outputs (including an initial 50.7 dB surrogate-vs-FEM discrepancy) are
retracted. The stealth/RCS work does not support the paper's claim and is disclosed
only as validation context.
