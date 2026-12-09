# Paper Artefact Plan (post-campaign, post-literature-pass)

**Date:** 2026-12-09 | **Status:** deliverable map for the 6-page KDU IRC artefact, updated
with (a) the literature pass (related work expands to ~0.9 pages — Flag 1 fallback applied),
(b) the campaign's actual outcome (pre-registered branch **NO**), and (c) the Plausibility
Gate verdict (**MIXED**).

## Framing consequence of the NO branch + MIXED verdict

The paper's headline is no longer "seeding helps." The honest structure:

1. **Result 1 (strong):** both GA forms decisively beat the best historical aircraft
   (30/30 seeds, p = 1.7e-06) and random search (p ≤ 1.6e-08) under the analytical model —
   *with the Plausibility Gate caveat that the margin partly rides on the model's permissive
   shell-thickness physics* (MIXED verdict, `research/plausibility_check.md`).
2. **Result 2 (the finding):** pure historical seeding significantly **hurts** versus random
   initialisation (p = 7.1e-04, Cliff's δ = −0.51) — EvoRobogami's pure-initialization-hinders
   result replicated in aircraft geometry, with the diversity mechanism (Note C) named.
3. **Framing contribution (survives):** the static-historical-baseline comparison arm — no
   precedent found in aircraft design — is what makes Result 2 visible and quantified.
   "Does evolution add value beyond the best starting design?" is answered YES (30/30),
   while "does history as the whole initial population help?" is answered NO.

## Artefact set (6 pages, two-column A4)

| # | Item | Width | Content source | Page fraction |
|---|---|---|---|---|
| Fig 1 | Example evolved geometry, 3D render | 1 col | best unseeded genome export | ~0.35 — **first to drop to supplementary if pages overrun** |
| Fig 2 | Convergence curves: seeded vs unseeded vs random (mean ± 95% CI) | 1 col | 30-seed traces | ~0.40 |
| Fig 3 | Box plot, final fitness across arms | 1 col | final populations | ~0.35 |
| Fig 4 | **"Does EA beat history?"** — best-of-arm vs static baseline (c), log scale | 1 col | all arms + (c) | ~0.40 |
| Table 1 | Statistical matrix: signed-rank vs (c) (median diff, bootstrap CI, proportion), rank-sum pairs, Friedman, Cliff's δ | 1 col | `research/phase3_results.md` | ~0.40 |
| Table 2 | Ablation results (operator rates × seeding) | 1 col | 10-seed runs | ~0.30 — **second to drop** |
| — | Post-hoc Hertzon validation | prose | `results/posthoc_validation_*.json` | 0 (folded, Flag 2) |
| — | Plausibility/discussion note (thickness exploit + diversity trapping) | prose | `research/plausibility_check.md` | within discussion |

Estimated: figures/tables ≈ 2.2 + text ≈ 3.0 (intro 0.7, **related 0.9**, method 0.9, results
0.6, discussion 0.3... compressed to fit) + references 0.4 → **≈ 6.0 pages, at the limit**;
cut order Fig 1 → Table 2 → supplementary.

## Related-work anchors (from the literature pass; to verify before submission)

Surry & Radcliffe 1996 (inoculation); Powell et al. 1989 (expert-system seeding, cited
therein); case-retrieval seeding (IJCIA 2001); CBR + GATE turbine discs (ASME 2010);
Case-DeSC (ASME ESDA 2006); EvoRobogami (GECCO 2022); Lipson & Pollack (hand-designed
comparisons); quasi-random initial populations (2020); Hamming-distance GA initialisation
(AGV); UAV path-planning MOEA benchmark (2025); 30-years EA design review (2023); aircraft
conceptual design via EA (2024). **Mechanism published; the static-historical-baseline
framing for aircraft design: no precedent found.**

## Not in the artefact

No stealth/RCS fitness claims; the post-hoc validation appears only as integrity prose. The
double-blind rule: no institution names, no repo links, re-rendered figures.
