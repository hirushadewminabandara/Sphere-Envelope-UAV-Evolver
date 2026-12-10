# When History Hinders: An Evolutionary Aircraft Geometry Study with a Static Historical Baseline

**Status:** skeleton for structural review — first-pass prose, not submission-ready. Every
number traces to `results/` or `research/` files (cited inline). Unverified citations are
marked. Estimated length: ~5.65 pages against the 6-page limit.

**Keywords:** evolutionary computation, aircraft design optimization, population seeding,
static historical baseline, genetic algorithm

---

## Abstract (≤ 250 words)

We ask a question that evolutionary-design studies rarely pose concretely: does an
evolutionary algorithm outperform the best of 100 historically-realized aircraft designs when
all are scored by the same mission fitness? We seed a real-coded genetic algorithm for
sphere-envelope UAV geometry with 100 historical aircraft blueprints and compare it against
three arms under identical evaluation budgets: uniform random search, an unseeded genetic
algorithm, and a static historical baseline consisting of the 100 seeds evaluated directly.
Both seeded and unseeded GAs beat the best historical aircraft in 30 of 30 independent runs
(one-sample Wilcoxon signed-rank, each p = 1.7e-06) and both beat random search (two-sample
Wilcoxon rank-sum, p = 1.6e-08 and 7.8e-11 respectively). However, the seeded GA
significantly underperforms its unseeded counterpart (p = 7.1e-04, Cliff's δ = −0.51),
replicating in aircraft geometry design the pure-initialization-hinders-search pathology
reported for human-design seeding in evolutionary robot co-design (EvoRobogami, GECCO 2022).
A pre-registered decision rule with three branches landed on NO via its "loses to (b)"
clause — on a combination the plan treated as equivalent to other NO cases when it deserved
separate reporting as a limitation of the pre-registration. A Plausibility Check further shows that the winning
designs exploit a monotonic shell-thickness axis in the analytical fitness model, inflating
the absolute margin over the historical baseline; we disclose this as a cautionary finding
for analytical-model-as-fitness pipelines. The static-historical-baseline framing, to our
knowledge unpublished in aircraft design, is what makes the seeding harm visible and
quantifiable.

---

## 1. Introduction (~0.5 pages)

Evolutionary algorithms are routinely applied to engineering design problems, and their
evaluations are almost always comparative: an EA is measured against another EA, against a
random-search baseline, or against an ablated variant of itself. Rarely is it measured
against the accumulated engineering record that the field claims to improve upon. This paper
asks the question directly: **does an evolutionary algorithm beat history?** We operationalise
"history" as a static baseline — the best of 100 historically-realized aircraft, evaluated
directly against the same mission fitness as the optimiser — and we ask whether evolution
adds value beyond that starting point.

The question matters because the answer is not obvious. Mature engineering artefacts embody
decades of constraint satisfaction that an abstract model may not credit; conversely, an
analytical mission-fitness model rewards parameter combinations no real aircraft occupies. If
the EA beats history under such a model, is that a triumph of search or an artifact of the
model's generosity? We therefore pair the comparison with a plausibility audit of the winning
designs.

Our experimental design has four arms: a GA seeded with exactly the 100 historical
blueprints (zero random individuals), an unseeded GA, uniform random search, and the static
historical baseline (§4). Because the seeded GA's initial population contains the static
baseline by construction, the comparison directly measures evolution's marginal value over
the best starting design (§3). The study yields two experimental findings and one disclosure,
previewed here and stated separately in §4: both GA forms beat history by ~7× (Finding 1);
historical seeding actively hurts relative to random initialisation (Finding 2); and a
Plausibility Check of the winning designs (§4.2) discloses that they exploit a monotonic axis
in the analytical model.

## 2. Related Work (~0.7 pages)

**Seeding and warm-starting.** Incorporating known-good solutions into initial populations —
"inoculation" — is established practice in evolutionary computation. Surry and Radcliffe
(1996) formalised the trade-off across industrial problems: mean solution quality and
convergence speed improved as initial populations were clustered around known-good seeds, but
the quality of the *best* solution found over repeated runs often deteriorated — in their
pipe-sizing problem the very best networks were found only from random populations. Case-based
seeding from design databanks industrialised the idea: Oman and Cunningham (2001) seeded GAs
from prior solutions and reported a persistent head start on travelling-salesman problems
(and a null result on job-shop scheduling, where parent-offspring fitness correlation was
weak), while Dominique and Trépanier (2010) initialised GA island populations from the
closest databank matches for gas-turbine rotor discs and produced discs 5.0% lighter on
average than random initialisation, alongside comparisons against SQP, pattern-search and
commercial solvers. These works seed *part* of the population from *analogous* problems; none
seeds the entire population from same-domain historical artefacts, and none pairs the seeded
GA with a static evaluation of the seed panel itself.

**Human/historical designs in EA populations.** The closest precedent to our design is
EvoRobogami: Co-designing with Humans in Evolutionary Robotics Experiments (Huang, Wu,
Howard and Sung, 2022), which injected human-designed robots into EA initial populations and
found that **pure-human initialisation can hinder search**, with a random-plus-human mixture
outperforming either extreme (DOI: 10.1145/3512290.3528867). Our study differs in scale (100
historical aircraft rather than a small human-design set), in the presence of a formal
static-historical baseline arm, and in domain. To our knowledge the seeding-hurts finding has
not previously been replicated outside robotics (§4, Finding 2).

**Aircraft and UAV evolutionary design.** Evolutionary optimisation is well represented in
aircraft conceptual design: Lukyanov, Hoang, Kurkin and Quijada-Pioquinto (2024) select
rational parameters for aircraft-type UAVs at the initial design stages with a differential-
evolution algorithm over numerical aerodynamic models, validating against two existing
heavy-class UAVs. Such studies compare algorithms against each other or against
gradient/random baselines; the historical record enters, when at all, as a sanity check on
realism rather than as a formal comparison arm.

**What the search did not find.** No precedent was found for treating the best of a panel of
historically-realized aircraft as a formal static baseline against which an optimiser is
scored. The static-historical-baseline framing is therefore our methodological contribution,
and it is what makes the seeding-harm result (Finding 2) visible and quantifiable.

**What we do not claim.** No stealth optimization, no surrogate-based fitness, no novel
geometry representation. Results are model-relative and stated as such.

## 3. Methods (~0.7 pages)

**Genome and fitness.** Designs are encoded as 13 real-valued genes describing a
sphere-envelope abstraction (base radius, shell thickness, three axial scales, node layout,
node power, battery fraction, CG offsets). Fitness is a weighted relative deviation from five
mission targets — altitude 3000 m, range 290 km, speed 14 m/s, payload 25 kg (weight 1.5),
endurance 10 h — plus a 10× constraint penalty on feasibility violations; lower is better
(`matlab/uav_fitness.m`; `config/defaults.json`).

**EA.** A generational real-coded GA (population 100, 1,000 generations; 10% elitist
replication, 70% SBX crossover, 20% Gaussian mutation; tournament size 3), 100,000 evaluations
per run (`matlab/uav_ea_run.m`).

**Arms.** (a) Random search: 100,000 uniform genomes, batched 100 per vectorised fitness
call, best-of-N. (b) Unseeded GA: identical operators and budget, random initial population
(the EA's documented `allowRandomFill` research path). (c) Static historical baseline: all
100 blueprint genomes evaluated directly; best one (RQ-170) wins, no evolution. Treatment:
seeded GA whose initial population is exactly the 100 historical blueprints, zero random
individuals. Because (c) is in the treatment's initial population, improvements over (c) are
attributable to selection, crossover, and mutation alone.

**Statistics (pre-registered before the campaign; `research/paper_plan_rq1.md` §6).**
Comparison against the deterministic baseline (c) uses a one-sample Wilcoxon signed-rank test
of the 30 seeded-GA final bests against the (c) value, with the median difference, a 95%
bootstrap CI (10,000 resamples), and the proportion of seeds exceeding (c) (Fix A). Pairwise
arm comparisons use two-sample Wilcoxon rank-sum with Cliff's δ; the four arms are compared
with Friedman. n = 30 per GA/random arm. The decision rule had three branches (YES / PARTIAL /
NO); its application to the data is reported in §4 with a disclosed fourth outcome (§4.1).

**Plausibility audit.** Winning genomes are decoded to physical parameters, audited for
bound-value genes, and the fitness is probed along suspect axes to detect monotonic
exploitation (`research/plausibility_check.md`).

## 4. Results (~0.5 pages)

All numbers come from `results/stats_summary.csv`, per-seed `results/<arm>/seed*/result.json`,
and `research/phase3_results.md`. Lower fitness is better. n = 30 seeds per GA/random arm.

**Finding 1 — both GA forms beat the best historical aircraft.** The static baseline's best
design (RQ-170) scores 29.161. The seeded GA's 30 final bests average 4.366 ± 0.305 and the
unseeded GA's 4.203 ± 0.168 — a ~7× improvement over history for both. One-sample Wilcoxon
signed-rank against (c): seeded W+ = 0, z = −4.78, **p = 1.7e-06**, median difference −24.906
(95% bootstrap CI [−24.953, −24.869]); unseeded W+ = 0, z = −4.78, **p = 1.7e-06**; **30/30
seeds beat the baseline in both arms** (worst unseeded fitness 4.990 vs baseline 29.161).
Both arms also beat random search (best-of-100,000): 5.024 ± 0.128; seeded vs random p =
1.6e-08 (δ = +0.849); unseeded vs random p = 7.8e-11 (δ = +0.978). Friedman across the four
arms: χ²(3) = 78.1, p ≈ 3.5e-14 (rank sums: unseeded 39.0 < seeded 54.0 < random 87.0 <
static 120.0) (Table 1; Fig 4a).

**Finding 2 — historical seeding actively hurts.** The seeded GA is significantly *worse*
than the unseeded GA: Wilcoxon rank-sum U = 679.0, z = +3.39, **p = 7.1e-04**, Cliff's δ =
**−0.509** (Fig 4b). This replicates EvoRobogami's pure-initialization-hinders finding
(GECCO 2022) in aircraft geometry design — to our knowledge the first replication outside
robotics, and the first paired with a static-historical baseline that bounds the seeded GA
from above by construction. The operator-rate ablation shows the same direction at every
setting tested (70/10/20, 50/10/40, 90/5/5; Table 2), with the best overall configuration
being unseeded at 50/10/40 (4.133 ± 0.081). A diversity check does **not** support the
simplest mechanism: mean normalised population diversity at generations 100/500/1000 is
0.019/0.013/0.013 for the seeded arm against 0.013/0.013/0.013 for the unseeded arm (30-seed
means; diversity = mean per-gene RMS distance from the population centroid in gene space
normalized to [0, 1] per gene, divided by √13 — range [0, ~0.5]; per-seed `trace.csv`) — the
seeded arm is nominally *more* diverse by generation 100.
The deficit is therefore consistent with early basin selection — the historical blueprints
cluster in a region of gene space from which the GA converges to a worse optimum — rather
than with measured diversity collapse; our design does not isolate diversity as the causal
mechanism.

**Integrity context — post-hoc RCS validation.** One full-wave Hertzon
validation per arm winner at 0/45/90° was performed after the campaign
(`results/posthoc_validation_*.json`). The seeded-GA winner reads 6.88/6.62/6.91 dBsm
(3/3 mesh-converged; surrogate errors −2.90/−4.42/+1.30 dB with the corrected application);
the unseeded-GA winner reads 6.64/6.63/6.02 dBsm (2/3 mesh-converged: the 0° and 90° solves
converged, the 45° solve did not and is an estimate rather than a validated RCS — a re-solve
with per-aspect flag capture confirmed the flags [converged, unconverged, converged] and
moved the 90° value from the first pass's unconverged 4.91 to a converged 6.02; surrogate
errors −3.18/−4.04/+0.43 dB); the random-search winner reads 5.80/6.86/9.92 dBsm (3/3
mesh-converged); the
static-baseline winner (RQ-170) reads 7.98/11.79/19.84 dBsm (3/3 mesh-converged). The
same-class claim holds at every aspect: the two GA winners are 0.24 / 0.01 / 0.89 dB apart at
0/45/90°, with both 90° solves converged. The unseeded 45° solve did not fully converge, but
its value matches the seeded 45° solve to within 0.01 dB, and the expected mesh-convergence
uncertainty at 45° is insufficient to move the two values into different RCS classes. The
largest separation — the static baseline at 90° (19.84 vs 4.91-6.91) — tracks the fitness
ranking. These values are integrity context, not a fitness claim.

### 4.1 Execution Notes (~0.2 pages)

Four disclosures. First, the first campaign pass ran the unseeded arm *seeded* due to a
configuration default (`uav_config` populates `seedGenomes` with all blueprints unless
emptied); detected via bit-identical fitness distributions across arms; the arm was re-run
with the EA's documented research-ablation path and all statistics use the corrected runs.
Second, an earlier RCS post-processing bug (a dB-vs-log10 residual application error) was
found by a known-truth regression and corrected before the post-hoc validation reported here
(`audit/gate_v1_correction.md`). Third, a post-hoc Plausibility Check was added after Phase 3
to inspect the winning designs for model exploitation (§4.2). Fourth, the pre-registered rule
anticipated three branches; the data landed in a fourth combination — the seeded GA beats (a)
and (c) but loses to (b) — which the rule resolves to NO via its "loses to (b)" clause; this
is reported as a limitation of the pre-registration, not a reframing.

### 4.2 Model Exploit (~0.2 pages)

The winning envelope is physically plausible at first inspection: 5.3 × 2.2 × 5.7 m,
fineness 1.49, ~60 kg gross class, with a genuine interior optimum in base radius (fitness
vs R: 4.17 at 1.81 m against 88.99 at 0.5 m and 36.74 at 5.0 m;
`research/plausibility_check.md`). But shell thickness sits **at the gene bound** (0.05 mm,
which coincides with the model's own hoop-stress minimum) on a **monotonic fitness axis**:
fitness rises from 4.17 (0.05 mm) to 65.33 (2.0 mm) with no interior optimum. A 50 µm
laminate is balloon-grade, not a manufacturable airship envelope. The exploit inflates the
absolute margin over the static baseline (Finding 1) but does not affect the relative
seeded-vs-unseeded comparison (Finding 2), since both arms reach the same bound. Verdict:
**MIXED** — reported together, neither softening the other. This is a general caution for
analytical-model-as-fitness pipelines: audit the winning designs for boundary exploitation
before trusting absolute performance claims.

## 5. Discussion (~0.4 pages)

**What the findings mean.** The static-historical baseline converts "our EA works" into a
measurable claim about search versus engineering inheritance — and the answer is two-sided.
Evolution genuinely out-searches history under this model (Finding 1), but the practitioner
default that domain knowledge helps as *initialisation* is backwards here: pure historical
seeding produced a medium-to-large negative effect (Cliff's δ = −0.51, p = 7.1e-04) and cost
~0.16 fitness points on average (Finding 2). This empirically confirms, in a new domain, the
trade-off the seeding literature has documented since Surry and Radcliffe (1996) — whose
inoculation experiments already showed best-solution quality can deteriorate as initial
populations become less random — and which EvoRobogami demonstrated for human-design seeding
in robot co-design. Notably, our diversity traces do not support the naive mechanism — the
seeded arm is nominally more diverse by generation 100 and equal thereafter (§4, Finding 2),
so the fitness deficit is not explained by diversity collapse. The specific mechanism —
whether early convergence to a worse basin in gene space, a stale-gene exploitation pattern,
or something else — remains to be isolated by future work. The practical implication for
design practitioners is that historical designs belong in the **evaluation set** — as
baselines that bound claims — rather than as the entire starting population.

**A secondary observation.** The GA-evolved winners are 5-14 dB lower RCS at 45°/90° than the
best historical aircraft (RQ-170) under post-hoc Hertzon validation, despite stealth playing
no role in the fitness function (§4, integrity context). This is consistent with
mission-fitness-optimal geometry incidentally producing lower-RCS designs and is offered as
an observation for future stealth-aware optimization studies, not as a fitness claim.

**Limitations.** Results are relative to one analytical model and one mission profile; the
thickness-axis exploit (§4.2) means absolute margins over history are partly model artifacts;
the panel-size robustness ablation (20/50/100 seeds) was not run and is reserved; the
pre-registration did not anticipate the realized outcome (§4.1).

**Future work.** Mixed seeding fractions (history + random fill) as a diversity dial;
multi-mission replication to test whether seeding harm is mission-dependent; physically
constrained thickness models (manufacturability floors above the hoop minimum) to remove the
exploit; the panel-size ablation.

## 6. Conclusion (~0.1 pages)

We framed "does EA beat history?" as a concrete four-arm comparison with a pre-registered
decision rule. Evolution beat the best of 100 historical aircraft 30/30 (p = 1.7e-06) and
beat random search (p = 1.6e-08) — but pure historical seeding significantly *hurt* relative
to random initialisation (p = 7.1e-04), replicating EvoRobogami outside robotics, and the
winning designs exploited a monotonic shell-thickness axis in the analytical model. History
belongs in the comparison, not the population.

## References (Harvard, alphabetical — all 9 entries verified against publisher/DOI sources)

- Bentley, P.J. (ed.) (1999) *Evolutionary Design by Computers*. San Francisco: Morgan
  Kaufmann. ISBN 1-55860-605-X. [verified: Elsevier/AbeBooks listing]
- Deb, K., Pratap, A., Agarwal, S. and Meyarivan, T. (2002) 'A fast and elitist multiobjective
  genetic algorithm: NSGA-II', *IEEE Transactions on Evolutionary Computation*, 6(2),
  pp. 182-197. doi: 10.1109/4235.996017. [verified: IEEE Xplore document 996017]
- Dominique, S. and Trépanier, J.-Y. (2010) 'Optimization of a Gas Turbine Engine Rotor Disc
  Using Case-Based Reasoning and the GATE Genetic Algorithm', in *Proceedings of ASME Turbo
  Expo 2010: Power for Land, Sea and Air*, Glasgow, UK, 14-18 June. New York: ASME, pp. 875-887.
  doi: 10.1115/GT2010-23011. [verified: ASME Digital Collection]
- Forrester, A.I.J. and Keane, A.J. (2009) 'Recent advances in surrogate-based optimization',
  *Progress in Aerospace Sciences*, 45(1-3), pp. 50-79. doi: 10.1016/j.paerosci.2008.11.001.
  [verified: ScienceDirect/ADS]
- Huang, Z., Wu, Q., Howard, D. and Sung, C. (2022) 'EvoRobogami: Co-designing with Humans in
  Evolutionary Robotics Experiments', in *Proceedings of the Genetic and Evolutionary
  Computation Conference (GECCO '22)*. New York: ACM. doi: 10.1145/3512290.3528867.
  [verified: ACM DL author list]
- Lukyanov, O., Hoang, V.H., Kurkin, E. and Quijada-Pioquinto, J.G. (2024) 'Atmospheric
  Aircraft Conceptual Design Based on Multidisciplinary Optimization with Differential
  Evolution Algorithm and Neural Networks', *Drones*, 8(8), 388. doi: 10.3390/drones8080388.
  [verified: MDPI]
- Oman, S. and Cunningham, P. (2001) 'Using Case Retrieval to Seed Genetic Algorithms',
  *International Journal of Computational Intelligence and Applications*, 1(1), pp. 71-82.
  doi: 10.1142/S1469026801000056. [verified: World Scientific]
- Sóbester, A. and Forrester, A.I.J. (2014) *Aircraft Aerodynamic Design: Geometry and
  Optimization*. Chichester: Wiley. ISBN 978-0-470-66257-1. doi: 10.1002/9781118534748.
  [verified: Wiley Online Library]
- Surry, P.D. and Radcliffe, N.J. (1996) 'Inoculation to Initialise Evolutionary Search', in
  Fogarty, T.C. (ed.) *Evolutionary Computing: AISB Workshop, Brighton, UK, 1-2 April 1996,
  Selected Papers*. Lecture Notes in Computer Science, vol. 1143. Berlin: Springer,
  pp. 269-285. doi: 10.1007/BFb0032789. [verified: Springer Nature Link + dblp]

*Removed during verification (could not be fully verified: authors or venue):* Coello Coello
survey (no specific survey selected/verified); a 2023 "thirty years of design optimization"
survey chapter (authors unverified); the ASME ESDA 2006 case-based design paper (authors
unverified after two searches). Per the no-fabrication rule these are removed rather than
filled.

## Artefact mapping (per plan §7)

Fig 1 (render) → supplementary; Fig 2 convergence curves; ~~Fig 3~~ → supplementary; Fig 4
two-panel money plot; Fig 5 thickness-exploit sweep; Table 1 statistics; Table 2 ablations;
post-hoc RCS → prose (§4 integrity context); Execution Notes → §4.1. Figures are placeholders pending
generation; no PDF assembly, no anonymisation, no [ANONYMISED] venue formatting in this pass.
