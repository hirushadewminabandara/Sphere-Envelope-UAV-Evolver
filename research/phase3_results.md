# Phase 3 Results — RQ1 (pre-registered rule applied literally)

**Date:** 2026-12-09 | **Campaign:** 30 seeds × 3 EA/random arms + deterministic static baseline
+ 2 operator-rate ablations × (seeded, unseeded) × 10 seeds = **130 runs + (c)**.
**Pre-registration:** `research/paper_plan_rq1.md` §6 (Fix A + Fix B applied BEFORE the campaign).

---

## Execution correction (disclosed first)

The first campaign pass ran the unseeded arm **seeded**: `uav_config()` populates
`cfg.seedGenomes` with all 100 blueprints by default (`seedBlueprints: "all"`), so both GA arms
were identical seeded runs (bit-identical results across all 30 seeds — the tell). The unseeded
arm and the unseeded ablation variants were re-run with `seedGenomes` emptied and the EA's
documented `allowRandomFill = true` ablation path. **All statistics below use the corrected
runs.** The seeded, random-search, and static arms were unaffected by the bug.

## Per-arm results (30 seeds each; lower fitness is better)

| Arm | mean ± std | min | max | mean wall/seed |
|---|---|---|---|---|
| Seeded GA (treatment) | 4.3659 ± 0.3053 | 4.1303 | 5.1077 | 8.9 s |
| Unseeded GA (b) | **4.2033 ± 0.1681** | **4.0278** | 4.9899 | 8.7 s |
| Random search (a) | 5.0237 ± 0.1275 | 4.7403 | 5.2580 | 8.3 s |
| Static historical (c) | 29.1609 (deterministic, RQ-170) | — | — | ~0 s |

## Pre-registered statistics (per §6 exactly)

**Fix A — seeded GA vs the deterministic baseline (c):**
- One-sample Wilcoxon signed-rank (n = 30): W+ = 0, W− = 465, z = −4.782,
  **p = 1.73e-06** — the seeded GA beats (c) in **30/30 seeds** (proportion 1.00).
- Median difference: **−24.906** fitness points; 95% bootstrap CI
  **[−24.953, −24.869]** (10,000 resamples over seeds).

**Two-sample Wilcoxon rank-sum (pairwise):**

| Comparison | U | z | p | Cliff's δ |
|---|---|---|---|---|
| Seeded vs unseeded | 679.0 | +3.386 | **7.10e-04** | **−0.509** (seeded WORSE) |
| Seeded vs random | 68.0 | −5.648 | **1.63e-08** | +0.849 (seeded better) |
| Unseeded vs random | 10.0 | −6.505 | **7.76e-11** | +0.978 (unseeded better) |

**Friedman across the four arms** (30 blocks): χ²(3) = 78.12, **p ≈ 3.5e-14**.
Rank sums (1 = best): unseeded 39.0 < seeded 54.0 < random 87.0 < static (c) 120.0.

**Ablations (operator rates; 10 seeds each):**

| Rates | Seeded | Unseeded |
|---|---|---|
| 70/10/20 (main) | 4.3659 ± 0.3053 | 4.2033 ± 0.1681 |
| 50/10/40 | 4.2717 ± 0.2756 | **4.1332 ± 0.0807** |
| 90/5/5 | 4.5127 ± 0.3783 | 4.2984 ± 0.2617 |

Seeding does not help at any operator-rate setting tested; the 50/10/40 unseeded setting is the
best overall.

## Pre-registered branch: **NO**

Applying §6's rule literally:
- **YES** requires the seeded GA to beat (a) at p < 0.05 ✓, beat (c) at p < 0.05 ✓, AND match
  or beat (b) — **FAILED**: the seeded GA is significantly *worse* than the unseeded GA
  (p = 7.1e-04, δ = −0.51).
- **PARTIAL** requires beating (b) — **FAILED** for the same reason.
- **NO** fires on "loses to (b) unseeded" → **the data land in NO.**

**Reading (stated as computed, not reframed):** evolutionary search beats both random search
and the best historical aircraft under this model (both GA forms do, p < 1e-7 class), but
**the paper's proposed contribution — pure historical seeding — actively hurts**: the unseeded
GA significantly outperforms the seeded GA. This replicates EvoRobogami's (GECCO 2022)
pure-initialization-hinders-search finding in the aircraft-geometry domain, and confirms the
plan's Note C pathology (§10 risk 4) empirically. By construction (Fix B), the seeded GA's
elitism guarantees it cannot fall below (c); the measured harm is the loss of exploration
diversity, not a floor violation.

## Plausibility Gate

`research/plausibility_check.md` — verdict **MIXED**: the winning envelope is real-UAV scale
(5.3 × 2.2 × 5.7 m, fineness 1.49, ~60 kg class) with a legitimate interior radius optimum,
but the shell thickness sits at the gene bound (0.05 mm = the model's own hoop floor) on a
**monotonic fitness axis** — a model exploit. Both findings are carried together; neither
softens the other.

## Post-hoc Hertzon validation

One winner per arm, 3 aspects each (`results/posthoc_validation_*.json`): values recorded with
the unit-truth assertion active and the solver convergence note preserved per solve. Reported
as integrity context in the results prose (Flag 2), not as a fitness claim.

## Limitations (scoped to what this design measures)

1. One abstract analytical model, one mission profile — the NO branch is model-relative.
2. The thickness-axis exploit (Plausibility Gate) inflates the absolute margin over (c).
3. One ablation axis completed (operator rates); the panel-size robustness ablation was not
   run (optional per §5) and remains the reserved answer to "why 100 seeds?".
4. The first-pass seeding bug (disclosed above) invalidated one arm mid-campaign; it was
   detected by the identical-distribution signature and fully re-run before statistics.

## D3 sweep status (2026-12-10)

The 3-GHz 234-aircraft panel sweep for neuron + me262a1 (10 jobs: 5 angles each) is **PARTIAL - 0/10 solved**: all jobs fail deterministically at EMerge geometry import ("Could not create line") on the regenerated job STLs. Full diagnosis in `audit/d3_sweep_diagnosis.md`. The paper is unaffected: all RCS values quoted here come from the four arm-winner validations (`results/posthoc_validation_*.json`), not the panel sweep. Deferred per review decision (infrastructure, not paper content).
