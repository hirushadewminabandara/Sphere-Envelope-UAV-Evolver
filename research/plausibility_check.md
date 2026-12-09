# Plausibility Check — Phase 3 gate (CC-1 / CC-2 / CC-3 + exploitability analysis)

**Date:** 2026-12-09 | **Status:** required gate before any pre-registered-branch declaration
is treated as final and before any paper drafting. Reviewer-added gate (Phase 3 continuation).

---

## CC-1 — Fitness direction, mission targets, and the RQ-170 baseline win

- **Direction: LOWER is better.** `uav_fitness` computes
  f = Σ_k w_k · dev_k + 10 · Σ violations, where dev_k is the *relative deviation* from the
  mission target (shortfall + 1.0 × overshoot). Minimisation.
- **Exact mission targets** (`config/defaults.json`): altitude **3000 m**, range **290 km**,
  speed **14 m/s**, payload **25 kg**, endurance **10 h**; wind 8 m/s; min T/W 0.2; max gross
  mass 600 kg; min stability margin 0.08. Weights: payload 1.5, all others 1.0.
- **Why RQ-170 wins the static baseline:** the mission profile (slow — 14 m/s — long-endurance
  10 h, 25 kg payload, 3000 m) **is a reconnaissance/ISR profile**, and RQ-170 is a
  reconnaissance UAV. Its mapped envelope genes yield the smallest total relative deviation
  among the 100 historical designs under the analytical model. The baseline win is consistent
  with the mission being recon-like, not an anomaly.

## CC-2 — The two GA winners' genomes

**Correction to the smoke-test observation (disclosed honestly):** the smoke test reported
identical seeded/unseeded winners and initially read as "same basin from different starting
points." That reading was **wrong — it was an execution bug**: `uav_config()` populates
`cfg.seedGenomes` with all 100 blueprints by default (`seedBlueprints: "all"`), so the "unseeded"
smoke arm and the first campaign pass of the unseeded arm were **also fully seeded** (which is
also why the EA's locked-spec guard never fired). The unseeded arm and the unseeded ablation
variants were re-run correctly on 2026-12-09 with `seedGenomes` emptied and the EA's documented
`allowRandomFill = true` research-ablation path. The corrected 30-seed results are in
`research/phase3_results.md`.

Post-correction, the seeded (seed01) and unseeded (seed01) winners are **GENUINELY DIFFERENT
designs from different trajectories**; their fitness distributions differ significantly
(Wilcoxon rank-sum p = 7.1e-04). The smoke test's "identical genomes" claim is retracted as an
artifact of the double-seeding bug, not evidence about the fitness landscape.

## CC-3 — Physical plausibility of the winning design

Decoded winner (best seeded genome, campaign-wide; the best unseeded genome is similar in
class): **R = 1.805 m, shell thickness = 0.05 mm (AT THE GENE BOUND), rx/ry/rz =
1.469/0.614/1.572 (ry 2.3% above its 0.6 bound; rz 1.7% below its 1.6 bound), 4.84 nodes,
node power 1947 W, battery fraction 0.517.**

Derived physical quantities:
- Envelope semi-axes: **2.65 × 1.11 × 2.84 m** → 5.3 m long × 2.2 m wide × 5.7 m tall — a
  real small-UAV-scale envelope.
- Volume **34.9 m³**, surface 60.6 m², **fineness 1.49** (plausible airship-class fineness).
- Masses: shell **3.33 kg** (at the 50 µm bound), motors 3.89 kg, battery 13.88 kg
  (2.95 kWh), spare lift 26.8 kg, payload 25 kg → gross mass ~55-60 kg, well under the
  600 kg cap.
- **Bound-value genes: thickness AT the lower bound; ry and rz within ~2% of theirs.**
- Aspect ratios are physically sensible; nothing non-physical (no zero/negative parameters).

## Fitness-function exploitability analysis

1. **Thickness axis is monotonic and the optimum sits at the bound.** Probing fitness at the
   winner with all other genes fixed: t = 0.05 → **4.167**; 0.10 → 5.021; 0.20 → 6.229;
   0.40 → 18.23; 0.80 → 30.18; 1.20 → 42.25; 2.00 → 65.33. The GA is bound-limited, not
   physics-limited: thinner is always better, and 0.05 mm coincides with the model's own
   hoop-stress minimum (`tMin_mm = 0.0500` at this radius/pressure). A 50 µm laminate is
   balloon-grade; structural airship envelopes at this scale run ~0.1-0.5 mm. **The model
   under-penalises thin shells and the GA exploits it.**
2. **Radius has a legitimate interior optimum**: 0.5 → 88.99; 0.8 → 27.18; 1.2 → 5.60;
   1.805 → 4.17; 2.5 → 7.63; 3.5 → 15.11; 5.0 → 36.74. Not a bound artifact.
3. **No artificially-infeasible configurations found** beyond the thickness concern: the
   winner satisfies the model's own constraint set (spare lift positive, T/W ≥ 0.2, stability
   margin met, cannotFly = 0).
4. **The GA exploits exactly one axis** (thickness) plus mild flattening (ry near bound).

## Verdict: **MIXED**

- **Plausible:** envelope scale (5.3 × 2.2 × 5.7 m), fineness 1.49, interior radius optimum,
  mass breakdown (~60 kg class for 25 kg payload + 10 h endurance), constraint satisfaction.
  The design "looks like" a small surveillance airship.
- **Degenerate:** shell thickness at the gene bound with a monotonic fitness axis — the
  largest single contributor to the "7× better than history" margin that the model's
  physics floor permits but real manufacturing practice would not (0.05 mm is not a
  handling/UV/repair-surviving envelope at this size). ry/rz near bounds compound it.

## Implication for the paper

Per the reviewer's gate rule: **report both.** The pre-registered statistics stand **as
computed** (`research/phase3_results.md`, branch **NO** on the pre-registered rule — the seeded
GA loses to the unseeded GA), and the exploitation finding is carried alongside: the margin
over the static historical baseline is real under the model but rests partly on the model's
permissive shell-thickness physics. The paper's contribution shifts accordingly: the
static-historical-baseline framing measures what it measures — and under this analytical
model, with a full statistical treatment, **pure historical seeding underperforms a random
initialisation**, consistent with EvoRobogami (GECCO 2022). No sugarcoating: the winner is a
model-optimal envelope with a balloon-grade shell, not a manufacturable aircraft.
