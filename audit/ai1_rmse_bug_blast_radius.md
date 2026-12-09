# AI-1 — RMSE unit bug blast radius audit

**Date:** 2026-12-09 | **Bug:** `uav_rcs_fit.m` stored `rmseCvDb` / `rmseTrainDb` / `cvPredictionsDb` in
log10(m²) units while labelling them dB (a log10 residual of 0.982 is 9.82 dB, not "0.98 dB").
**Fixed:** the fit now stores `10 * rmseShip` / `10 * rmseTrain` / `10 * cvPred`; model regenerated; `test_rcs_fit: PASS`.

## 1. Artefact inventory (every place the pre-fix value could appear)

| # | Artefact | Pre-fix value shown | Post-fix / true value | Regenerated? | Status |
|---|---|---|---|---|---|
| 1 | `models/rcs_surrogate.mat` fields `rmseCvDb`, `rmseTrainDb`, `cvPredictionsDb` | 0.649 / 0.982 (log10) | 6.49 / 9.82 dB | YES — refit 2026-12-09, `test_rcs_fit: PASS` | Corrected |
| 2 | `uav_rcs_fit.m` console print "LOOCV RMSE = ... dB" | printed log10 with a dB label | now prints true dB | YES — code fixed, refit rerun | Corrected |
| 3 | `README.md` old 12-sample table (0° 4.9761, 45° 3.2026, 90° 2.0480 "dB") | log10 mislabeled (true 49.8 / 32.0 / 20.5 dB) | replaced by the shipped 7-aspect gate table (true dB) | YES — README gate-v1 update (`9cf13ed`) | Corrected |
| 4 | `audit/changes.md` C-06 re-test quote `LOOCV RMSE=[4.9761 3.2026 2.048] dB` | log10 mislabeled (true 49.8 / 32.0 / 20.5 dB) | historical console quote; value untouched in the quote | NO — historical record, corrected by reference to this document | Flagged |
| 5 | `audit/changes.md` C-14 line "90 deg (0.940, LOOCV RMSE 1.45 dB) and 120 deg (0.772, 1.44 dB)" | log10 mislabeled (true 14.46 / 14.40 dB) | — | NO — historical entry, corrected by reference | Flagged |
| 6 | `audit/changes.md` C-14 re-test quote `RMSE=[NaN NaN NaN NaN 1.4456 1.4399 NaN] dB` | log10 mislabeled (true 14.46 / 14.40 dB) | — | NO — historical quote | Flagged |
| 7 | `audit/changes.md` C-17 "the leftover absolute accuracy is the LOOCV RMSE = 14.5 dB" | 14.5 dB — this one was CORRECT (computed via the A1 script, which multiplied by 10 before printing) | 14.46 dB | n/a | Correct as written |
| 8 | `audit/changes.md` C-18 shipped scores "60 deg ... 6.49 dB, 90 deg ... 9.82 dB" | post-fix | 6.49 / 9.82 dB | n/a | Correct |
| 9 | `audit/report_fix.md` §1 "LOOCV RMSE was 14.5 dB" (original fit) | 14.5 dB — CORRECT (×10 applied in prose) | 14.46 dB | n/a | Correct as written |
| 10 | `audit/report_fix.md` §4 table (60° 6.49, 90° 9.82) | post-fix | correct | n/a | Correct |
| 11 | `runs/*/result.json` (all three EA runs) | no RMSE fields stored | — | n/a | Unaffected |
| 12 | UI design summaries (`uav_design_summary.m` → `surrogate_rmse_cv_db`) | served the model's mislabeled field at summary time | serves the corrected model field | YES for future summaries; no stored pre-fix artefact exists (result.json carries no RMSE) | Corrected forward |
| 13 | Evidence Package.md | mentions "expose LOOCV R2/RMSE" as a route only; no numeric RMSE quoted | — | n/a | Unaffected |

## 2. Code-path proofs

**Deception index independence.** `audit/surrogate_deception_index.csv` contains zero RMSE-derived
inputs (verified: `git grep rmse -- audit/surrogate_deception_index.csv` → no matches). Its inputs are
(i) the three EA validation records (`runs/*/result.json` → `rcsValidation.surrogate_dBsm` /
`hertzon_dBsm` — direct dBsm values from the solver, not from the fit), (ii) the trio's
direct-Hertzon dBsm values (`audit/trio_corrected_results.json`), and (iii) the Q3 MATLAB probe
(`uav_rcs_predict` dBsm outputs for the three reference genomes). None pass through `rmseCvDb`.

**Gate criterion independence.** The acceptance gate fired on R² alone:
`matlab/uav_rcs_fit.m` lines 170-173:
```matlab
GATE_R2 = 0.7;
r2Best  = r2Cv;  r2Best(useGp) = gpR2Cv(useGp);
gateFail = (r2Best <= GATE_R2) | gateInsufficient;   % NaN R2 (insufficient) fails via the flag
```
No RMSE comparison participates in `gateFail`. R² is unit-free and was never affected by the bug.
The INSUFFICIENT-DATA branch keys on `nv < numel(idx)+2` (a count), not on RMSE.

## 3. Conclusion walk-back (C-12 → C-18 and the gate report)

| Claim that referenced an RMSE | Computed from | Conclusion changes with the correct value? |
|---|---|---|
| C-14: "Only 90° and 120° clear the locked 0.7 gate" | R² only | NO — R²-based; stands |
| C-17 / gate §1: "R² 0.94 passed while RMSE was 14.5 dB" | ×10 value (correct) | NO — 14.46 dB confirmed |
| C-17: winner's 11.3 dB error "exactly the LOOCV RMSE class" | 14.46 dB | NO — 11.3 < 14.46, same class; stands |
| Gate §1: "RMSE must be a co-required criterion" | direction only | NO — strengthened: the true RMSEs (6.5-14.5 dB) are all above the proposed 3 dB ceiling, so the triple gate would still reject every aspect as shipped |
| README Tier A: "RMSE 6.5 dB / 9.8 dB" | post-fix | NO — already the corrected values |
| D-Gate-2 framing: v1 RMSE 14.46 dB vs v2 9.82 dB | post-fix + correct prose | NO — both values correct as the reviewer quoted them |
| Old README/Evidence-era "2.0480 dB" (12-sample 90°) | log10 mislabeled (true 20.5 dB) | NO conclusion rested on it; table replaced |

## 4. Verdict

**No conclusions changed.** Every conclusion that cited an RMSE either used the correct ×10
value in prose (C-17, gate §1, D-Gate-2) or was decided on R² alone (the gate criterion —
code path above). The mislabeled numbers survive only as historical console quotes inside
audit entries (items 4-6), each now corrected by reference to this document. No artefact
required regeneration beyond the model file, the fit print, and the README table, all of
which were regenerated before this audit. The deception index CSV is proven independent of
the bug by input inventory.
