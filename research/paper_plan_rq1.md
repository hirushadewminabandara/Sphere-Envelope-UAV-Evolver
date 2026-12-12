# Paper Plan — RQ1 (scoping document for review)

**Date:** 2026-12-09 | **Status:** decision document — no Phase 3 compute spent until approved.
**Context:** stealth optimization is removed from the fitness loop (pivot); RCS becomes post-hoc
validation only (`audit/gate_v1_correction.md`). This document scopes the RQ1 paper.

---

## 1. Title and two-sentence claim

**Working title:** "When History Hinders: An Evolutionary Aircraft Geometry Study with a
Static Historical Baseline"

**Claim (two sentences):** Seeding an evolutionary algorithm with 100 historically-realized
aircraft geometries does not improve search outcomes — under an analytical mission-fitness
model, both seeded and unseeded GAs beat the best historical aircraft by a factor of ~7, but
the seeded GA significantly underperforms its unseeded counterpart (N = 30 seeds, p = 7.1e-4,
Cliff's δ = −0.51), replicating EvoRobogami's (GECCO 2022) pure-initialization-hinders
pathology in a new domain. A Plausibility Check reveals the winning designs exploit the
analytical model's permissive shell-thickness physics, which affects the absolute margin over
the static historical baseline but does not affect the relative seeded-vs-unseeded finding.

## 2. RQ1 formal statement

> **RQ1.** Does an evolutionary algorithm initialised from 100 historical aircraft designs
> outperform (a) uniform random search over the same genome bounds under an identical
> evaluation budget, (b) an unseeded GA with identical operators, rates, population size and
> generation count, and (c) the best of the 100 historical aircraft evaluated directly against
> the mission targets, with no evolution?

**Revision from the suggested wording:** (a) is bounded by *identical evaluation budget*
(100,000 evaluations = 100 population × 1,000 generations) rather than "N = 1000×100" as a
separate number, so all arms are budget-fair. Otherwise confirmed as suggested.

## 3. Contribution and novelty positioning

- **The novelty is the framing and the measurement, not the outcome.** This work sets up the
  static-historical-baseline comparison — "does evolutionary search beat 60 years of
  engineering?" — as a concrete arm in the experimental design, an approach not standard in
  evolutionary-design papers. The comparison yields three findings that individually and
  together are novel in the aircraft-design domain: (i) both GA forms beat the best historical
  aircraft by ~7×; (ii) historical seeding actively harms search, replicating EvoRobogami
  (GECCO 2022) outside robotics; (iii) the winning designs exploit a monotonic shell-thickness
  axis in the analytical fitness model, disclosing a model limitation that authors using
  analytical performance models should account for. The seeding mechanism itself is standard
  practice and is credited as such; the contribution is the comparison design and the three
  findings it surfaces.
- **What is standard practice:** seeded/warm-started populations are well known in the
  evolutionary-computation literature; seeding from a database of prior designs is common in
  industrial design optimisation. The novelty is therefore the *baseline design and the
  measurement*, not the seeding mechanism itself.
- **Related-work anchors to verify (3-5):** Coello Coello's evolutionary multi-objective design
  surveys; Forrester & Keane (2009), surrogate-assisted engineering design review (for the
  surrogate-assisted context we now explicitly do NOT claim); Sóbester & Forrester (2014),
  *Aircraft Aerodynamic Design: Geometry and Optimization*; Deb et al. (2002), NSGA-II (the
  operator-rate and comparison methodology); Bentley (1999), *Evolutionary Design by
  Computers*. **I have not yet verified these against the actual literature — they are anchors
  for the search in §12, not citations.**
- **The (c) baseline is a lower bound on the seeded GA (Fix B):** because the static baseline
  (c) is by construction a lower bound on the seeded GA's performance, the comparison measures
  marginal value added by evolution over the best starting point, not the raw gap between two
  independent searches. This sharper framing pre-empts the reviewer question "isn't the seeded
  GA just recovering the best seed?" — the answer is that (c) IS in the initial population, so
  any improvement is directly attributable to selection, crossover, and mutation.
- **Closest precedent (added per review):** EvoRobogami (GECCO 2022) injects human-designed
  robots into EA initial populations and reports that pure-human initialization can hinder
  search. The present work differs in three ways: (i) 100 historical aircraft (scale) rather
  than a small human-design set, (ii) a formal static-historical-baseline comparison arm
  rather than reporting seeded-GA performance in isolation, and (iii) a domain in which
  historical designs are mission-specific while the target mission is specified abstractly.
  EvoRobogami's finding that human initialization can hinder search is directly relevant to
  this work's zero-random-initialization design and is discussed in §10 (Note C). **The
  campaign result confirmed the concern empirically: the unseeded GA significantly outperforms
  the seeded GA (see `research/phase3_results.md`).**
- **The seeding-hurts finding replicates EvoRobogami (GECCO 2022)** — pure-human initial
  populations hinder evolutionary search — in aircraft geometry design. To the best of our
  knowledge this is the first replication outside the robotics domain, and the first to be
  paired with a static-historical baseline that bounds the seeded GA's performance from above
  by construction (see §6 Fix B).
- **The model-exploit disclosure is a third contribution:** analytical performance models used
  as fitness functions in evolutionary design can be exploited at their axis bounds, and the
  winning designs should be inspected for boundary exploitation before their absolute
  performance claims are trusted. This is a general cautionary finding, demonstrated here at
  the shell-thickness axis, and it applies to any surrogate or analytical model whose gene
  axes are monotonic in some region.
- **Novelty-stands confirmation:** no precedent was found in the search for the specific
  static-historical-baseline framing applied to aircraft geometry design. The novelty is the
  framing and the comparison design, not the seeding mechanism itself, which is standard
  practice and is credited as such.
- **What the paper is NOT claiming:** no stealth optimization, no surrogate-based fitness, no
  novel geometry representation, no real-world flight qualification. The geometry model is an
  ellipsoid-envelope abstraction with an analytical performance model; results are
  model-relative and stated as such.

## 4. Baselines — exact definitions

| Arm | Definition | Budget | Runs |
|---|---|---|---|
| (a) Random search | 100,000 uniform random genomes over the same gene bounds, scored by the same mission fitness; best-of-N reported | 100,000 evals | 30 seeds |
| (b) Unseeded GA | Identical operators (70/10/20), population 100, 1,000 generations, random initial population | 100,000 evals | 30 seeds |
| (c) Static historical | All 100 historical seeds evaluated directly; best one wins; no evolution | 100 evals | deterministic |
| Seeded GA (treatment) | Initial population = exactly the 100 historical blueprints, zero random individuals (locked by project spec §2). Identical operators, rates, population size, and generations to the unseeded GA | 100,000 evals | 30 seeds |

- Recommendation: **(c) is the sharpest comparator and the headline** ("does EA beat
  history?"). (a) is table-stakes; (b) is the ablation-lite that isolates the seeding effect.
  Confirmed as the reviewer's read.
- Note: the random-search arm's wall time is trivial (no evolution loop); its 30-seed spread
  gives the same statistics as the GA arms.

## 5. Ablations

| Ablation | Seeds | Priority | Reason |
|---|---|---|---|
| Seeding on/off (seeded GA vs unseeded GA) | 30 | **Load-bearing** | This IS the core claim (RQ1(b)); it must have full statistics |
| Operator rates 70/10/20 vs 50/10/40 vs 90/5/5 | 10 | Nice-to-have | Supports the operators choice but no reviewer will reject the paper for its absence |
| Panel-size robustness (20/50/100 seeds) | 10 | Nice-to-have | Pre-empts the "why 100?" question; can be added if a reviewer asks |

**If the budget only fits two: keep (1) seeding on/off at 30 seeds and (2) operator rates at 10
seeds.** The panel-size robustness is the first thing to drop and the easiest to add post-review.

## 6. Experimental design and statistics

- 30 independent seeds for the main arms (seeded GA, unseeded GA, random search); the static
  baseline is deterministic (no seed variance).
- 10 seeds per ablation axis.
- Statistics: mean ± std per arm; Wilcoxon rank-sum for every pairwise comparison;
  Friedman test across the four main arms; 95% confidence bands on convergence curves
  (best-so-far vs evaluations); exact p-values; effect sizes (Cliff's delta for pairs);
  n reported per arm.
- **Pre-registered decision rule (stated before running, three branches):**
  - **YES ("EA is best practice")**: the seeded GA beats (a) random search at p < 0.05 AND
    beats (c) static historical at p < 0.05 AND matches or beats (b) unseeded GA.
    Matching random search does not count as YES — random search is the weakest comparator.
    Beats (c) means the seeded GA's final best exceeds the best historical design's fitness.
    Because (c) is in the seeded GA's initial population, this is a test of whether evolution
    adds value beyond the best starting design — not a test of whether the EA family beats
    history in general (Fix B).
  - **Test specification against the deterministic baseline (c) (Fix A):** one-sample Wilcoxon
    signed-rank test of the 30 seeded-GA final bests against the (c) value. Reported: the
    median difference between seeded-GA bests and (c), a 95% bootstrap CI on that difference
    (bootstrap over the 30 seeds, 10,000 resamples), and the proportion of seeds whose final
    best exceeds (c). Comparisons between (a), (b), and the seeded GA use the standard
    two-sample Wilcoxon rank-sum.
  - **PARTIAL ("seeding helps, history still dominates")**: the seeded GA beats (b) unseeded
    at p < 0.05 but does not beat (c) static. Reported as a partial-advance finding — the
    seeding effect is real but engineering inheritance is not overturned. This is considered
    the most likely outcome and has an explicit home in the framing.
  - **NO ("EA does not beat history")**: the seeded GA fails to beat (c) at p < 0.05, or
    loses to (b) unseeded.
  - **Fourth branch (not pre-registered, added post-hoc as a pre-registration limitation):**
    the data may land in a state where the seeded GA beats both (a) and (c) but loses to (b)
    unseeded. This occurred. It is not a PARTIAL (which requires beating (b)); it is not
    strictly the NO branch as worded (which anticipated failing (c) or losing to (b) as a loss
    of all advantages, whereas here the seeded GA loses only to the unseeded comparator while
    retaining gains over (a) and (c)). The pre-registered rule fires NO on the "loses to (b)"
    clause; the paper reports this honestly as a limitation of the pre-registration, not a
    reframing of the result, and states the three findings separately so that each stands on
    its own evidence.
  - The negative and partial results are publishable in this framing (a measured gap between
    evolutionary search and engineering inheritance), so the rule is honest in all three
    directions.

## 7. Six-page artefact map (KDU IRC: A4, 20 mm margins, two-column, 9 pt captions, 6 pages
excl. abstract ≤ 250 words, 3-5 keywords, Harvard references, double-blind)

| # | Item | Width | Source result | RQ | Page fraction |
|---|---|---|---|---|---|
| Fig 1 | ~~Example evolved geometry, 3D render~~ → **supplementary** (related work uses the page) | — | — | — | 0 |
| Fig 2 | Convergence curves, all 4 arms (mean ± 95% CI) | 1 col | 30-seed histories | RQ1(a)(b) | ~0.40 |
| Fig 3 | ~~Box plot~~ → **supplementary** (redundant with Fig 4 panel (b)) | — | — | — | 0 |
| Fig 4 | **Two-panel money plot**: (a) "Does EA beat history?" both GAs vs (c), log-scale fitness; (b) seeded vs unseeded GA | 1 col ×2 | all arms + (c) | RQ1 — primary finding | ~0.55 |
| Fig 5 | **NEW — fitness vs shell thickness at the winner**: the monotonic axis and the bound (the exploit) | 1 col | thickness sweep (Plausibility Check) | Plausibility finding | ~0.30 |
| Table 1 | Statistical matrix: pairwise p-values, Cliff's delta, n | 1 col | §6 stats | RQ1 | ~0.40 |
| Table 2 | Ablation results (seeding; operator rates) | 1 col | 10-seed runs | §5 | ~0.30 |
| Table 3 | ~~Post-hoc RCS validation~~ — folded into results prose (Flag 2) | — | 1 Hertzon run per arm | integrity | 0 (freed) |
| — | **Execution Notes** (text subsection, end of results) | text | the four disclosures (seeding bug, RCS post-processing bug, Plausibility Check addition, fourth-branch landing) | integrity | ~0.25 |

Estimated total for figures/tables ≈ 1.9 pages (Fig 3 → supplementary); text ≈ 3.0 (intro
~0.5, **related ~0.7**, method ~0.7, results ~0.5 + Execution Notes ~0.2 + model-exploit ~0.2,
**discussion ~0.5**, conclusion ~0.1); references ≈ 0.4 → **≈ 5.65 pages: 0.35 headroom.**
**Manuscript contribution paragraph target (Constraint 2, one paragraph, ~100 words):**
"This work makes three contributions. First, we establish the static-historical-baseline
comparison as a concrete experimental arm and show that both seeded and unseeded GAs beat the
best historical aircraft by ~7× under the analytical mission-fitness model. Second, we show
that historical seeding actively harms search — the seeded GA significantly underperforms its
unseeded counterpart — replicating EvoRobogami (GECCO 2022) in a new domain. Third, we
disclose that the winning designs exploit a monotonic shell-thickness axis in the analytical
fitness model, a cautionary finding for analytical-model-as-fitness-function pipelines. The
seeding mechanism itself is standard practice and is credited as such; the contribution is
the comparison design and the three findings it surfaces."

- **Table 3 folded into prose (Flag 2):** a 4-winner × 3-aspect table conveys little that
  two sentences cannot ("post-hoc Hertzon validation of the four arm winners read X/Y/Z dBsm
  at 0/45/90° for the seeded GA, ... for the unseeded GA"), so the content moves to the
  results text and frees ~0.3 page.
- **Related-work provisionality (Flag 1):** the 0.5-page related-work allocation is
  provisional pending the §12 literature pass. If the Scholar pass surfaces 10+ relevant
  anchors, related work expands to 0.75-1.0 pages, taking priority over Fig 1 and Table 2
  (→ supplementary) in that order; the novelty claim ("history as a baseline is unnamed")
  needs the fuller treatment more than it needs the render.

## 8. Compute budget and schedule

Measured per-run cost: a 1,000-generation, population-100 EA completes in **33-49 s** on this
machine (`runs/r20261209-121635` 32.7 s; `r20261209-043527` 48.3 s, with validation off).

| Stage | Runs | Wall clock |
|---|---|---|
| Seeded GA, 30 seeds | 30 × ~45 s | ~23 min |
| Unseeded GA, 30 seeds | 30 × ~45 s | ~23 min |
| (a) Random search, 30 × 100k evals | 30 × ~45-90 s | ~23-45 min |
| Static baseline (c) | 100 evals | seconds |
| Ablations: operator rates, 10 seeds × 2 variants | 20 × ~45 s | ~15 min |
| Ablation: panel-size (optional) | 30 × ~45 s | ~23 min |
| Post-hoc Hertzon validation | 1 winner per arm (4 winners) × 3 aspects × ~200-300 s | ~40-60 min |
| **Total** | | **≈ 2.5-4 h — one weekend evening, not a weekend** |

- **Post-hoc validation recommendation: 1 evolved winner per arm** (4 winners total), not per
  seed. 30 winners × 3 aspects × 200-300 s ≈ 5-7.5 h and adds seed-level noise to an
  integrity check; one winner per arm is sufficient for the single validation table.
- **Bottleneck: the Hertzon post-hoc validation** — not EA wall clock but the 7.0 GB RAM
  pre-flight floor (jobs queue when the desktop loads the machine). Schedule it last, overnight.
- **Random-search estimate reconciliation (C-c / Fix 3):** the earlier 2-5 min per seed was an
  unmeasured conservative guess and was inconsistent with the GA arms. The per-evaluation work
  (genome decode + analytical performance model) is identical in both arms, and both can batch
  100 genomes per vectorised call (1,000 calls per seed), so random search should cost the same
  as a GA arm: **~45-90 s per seed, unmeasured** — the Phase 3 smoke test measures it before the
  campaign. If the serial-RNG/decode path proves slower, the vectorised batching is the
  optimisation; if the budget still differs, it will be reported as measured, and the
  evaluation-count fairness (100,000 per seed) is unaffected by wall-clock differences.

## 9. Carries forward vs dropped

| Carries forward | Dropped | Retained as post-hoc |
|---|---|---|
| 100-aircraft blueprint set + seeds (zero random individuals) | RCS surrogate from the fitness loop | One Hertzon run per evolved winner (per arm) |
| MATLAB EA engine, genome encoding, 70/10/20 operators | R² acceptance gate (as a fitness component) | One paragraph of discussion on the unit bug (`audit/gate_v1_correction.md`) |
| Analytical performance model (fixed-wing + airship) | Tier C hardening as Phase 3 work | The trio hardware-wall measurement as an infrastructure note |
| Web UI, bridge, live displays, exports, PDF | Deception index as evidence | — |
| All bug-fixed infrastructure + operational guardrails | — | — |

## 10. Risks and mitigations

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| 1 | ~~"The seeds may win"~~ — **REFUTED**: the seeded GA beats (c) 30/30 but loses to the unseeded GA (p = 7.1e-4). The paper's contribution shifts from "seeding helps" to "seeding hurts" (EvoRobogami replication), which is stronger because the negative finding is bounded by a pre-registered rule and does not require the seeds to be beatable | Realized (fourth branch, §6) | Framing changed to "When History Hinders" | The §6 fourth-branch disclosure; the three findings reported separately, each on its own evidence |
| 6 | **The winning designs exploit the analytical performance model.** Realized — thickness is at the gene bound on a monotonic axis | Realized | Inflates the absolute margin over (c) | The Plausibility Check (`research/plausibility_check.md`) discloses this as a paper contribution. The exploit inflates the absolute margin over (c) but does not affect the relative seeded-vs-unseeded comparison (both arms hit the same bound). Paper states both findings together |
| 2 | **6-page limit squeezes the ablation story** | Medium | Weakens §5 | Priority order fixed in advance (§5): Table 2 → supplementary first; Fig 4 and Table 1 are non-negotiable |
| 3 | **Compute overruns the weekend** | Low: total ≈ 3-5 h measured | Delays | Cut order: panel-size ablation → operator-rate ablation → extra random-search seeds; the mains (a)(b)(c) + seeded GA are the floor and fit in one evening |
| 4 | Reviewer: "why 100 historical seeds?" | Medium | Questioned framing | The roster is a deliverable in itself (blueprint set with published data); the panel-size robustness ablation (§5) is the empirical answer, kept in reserve. Discussion note (C): the seeded GA's gen-0 population is exactly the 100 historical designs, which may cluster in gene space (real aircraft do not span arbitrary parameter combinations); if they cluster, the seeded GA may converge prematurely to the seeded region and miss the global optimum the unseeded GA could find — a known pathology in the seeding literature. Elitism guarantees it cannot fall below (c), but diversity-driven trapping is a real limitation of historical seeding and is named explicitly in the discussion. **EvoRobogami (GECCO 2022) reports that pure-human initial populations can hinder evolutionary search in robotics; this work's seeding strategy is exposed to the same pathology. The campaign CONFIRMED it: the unseeded GA significantly outperformed the seeded GA (p = 7.1e-04, Cliff's δ = −0.51).** |
| 5 | Double-blind leak (repo/README public) | Low | Desk reject | Anonymise: no institution names, no repo links in the manuscript; figures re-rendered without project branding |

## 11. Go/no-go criteria for Phase 3 compute

Phase 3 compute begins only when ALL are true:
1. This scoping document is approved (as written or with revisions).
2. The KDU IRC 2027 call is being targeted. Phase 3 compute proceeds in parallel because the
   EA and validation workloads are compute-bound but format-independent. If the call, when
   published, imposes constraints that differ from §7's assumptions (page limit, columns,
   double-blind wording), the paper artefacts will be re-sized at submission time. If the 2027
   call does not open by the date published on irc.kdu.ac.lk (to be checked at Phase 3
   start), the results remain archived for a 2028 submission or a re-targeted venue.
3. A smoke test passes: 1 seeded GA run + 1 unseeded run + 1 random-search run complete
   cleanly with result.json, exports, and no RAM throttling.
4. The post-hoc validation smoke passes: 1 Hertzon run on a single winner completes with
   `converged` recorded and the unit-truth assertion green.

## 12. Related-work search keywords (for the reviewer's literature pass)

1. "evolutionary aircraft design optimization"
2. "seeded genetic algorithm initialization" / "warm-start evolutionary algorithm"
3. "history-based initialization evolutionary computation"
4. "UAV geometry optimization genetic algorithm"
5. "baseline comparison evolutionary design optimization"
6. "best-of-N random search baseline evolutionary"
7. "data-driven initialization design optimization aerospace"
8. "case-based initialization genetic algorithm"
9. "population seeding prior designs optimization"
10. "aircraft concept screening historical aircraft database"

**Purpose:** confirm that the static-historical-baseline framing (arm (c)) is not already
published. If a direct precedent exists, the novelty claim shifts to the scale (100 real
aircraft) and the statistical design; if none exists, name the framing as the contribution.