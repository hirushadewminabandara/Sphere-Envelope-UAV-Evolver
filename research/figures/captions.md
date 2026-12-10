# Figure captions (exact text for the PDF pass)

All figures: Cambria, single-column width 3.3 in (Fig 4: full-width 6.8 in two-panel),
PNG 300 DPI + vector PDF in `research/figures/`. No branding.

---

**Fig 2** (`fig2_convergence.png/.pdf`) — Convergence of the four-arm comparison. Mean best
fitness so far (log scale) across 30 seeds for the seeded GA (100 historical blueprints) and
the unseeded GA, with 95% confidence bands, plotted against evaluations (population 100 x
generations). The static historical baseline (c) — the best of the 100 historical designs,
RQ-170 at 29.16 — is a dotted horizontal line. Random search has no per-generation trace by
design (best-of-N records only the final best); its dashed reference line shows the 30-seed
mean final value (5.02), not a trajectory.

**Fig 4** (`fig4_money_plot.png/.pdf`) — Primary result. (a) Final best fitness (log scale)
for the unseeded GA, seeded GA and random search (box plots over 30 seeds each); the dotted
line marks the static historical baseline (c) = 29.16 (RQ-170): both GA forms beat the best
historical aircraft in 30/30 seeds. (b) The Finding 2 comparison — the seeded GA is
significantly worse than the unseeded GA (two-sample Wilcoxon rank-sum p = 7.1e-04, Cliff's
δ = −0.51); the annotation marks this test. Both panels use the same 30-seed final fitness
values (`results/<arm>/seed*/result.json`).

**Fig 5** (`fig5_thickness_exploit.png/.pdf`) — The model exploit. Fitness of the winning
genome as shell thickness varies from 0.05 to 2.0 mm with all 12 other genes held at the
winner's values — a one-dimensional probe, not a re-optimisation. Fitness rises monotonically
with thickness, so the optimum sits at the gene bound (0.05 mm, red dashed line), which
coincides with the analytical model's own hoop-stress minimum at this radius: the model
under-penalises thin shells and the GA exploits it. Sweep values from
`research/plausibility_check.md`.

**Fig 7** (`fig7_rcs_comparison.png/.pdf`) — Post-hoc Hertzon RCS validation of the four arm
winners (0/45/90°, all mesh-converged except the unseeded 45° solve, disclosed in §4). The
evolved GA winners are 5-14 dB lower than the best historical aircraft (RQ-170) at 45°/90°
(45°: 11.79 vs 6.62/6.63; 90°: 19.84 vs 6.91/6.02), despite stealth not being part of the
fitness function — an observation for future stealth-aware optimization studies, not a
fitness claim. Source: `results/posthoc_validation_*.json`.

**Fig 6** (`fig6_diversity.png/.pdf`, optional) — Population diversity (mean per-gene RMS
distance from the population centroid in gene space normalised to [0, 1] per gene, divided by
√13; range [0, ~0.5]), 30-seed mean ± 95% CI, seeded vs unseeded GA. The seeded arm starts
from the historical blueprints (deterministic diversity 0.166 at generation 1) against 0.284
for the random initialisation, but is nominally more diverse by generation 100 and equal
thereafter — diversity collapse does not explain the seeded GA's fitness deficit (Finding 2).
Source: per-seed `trace.csv` diversity column.
