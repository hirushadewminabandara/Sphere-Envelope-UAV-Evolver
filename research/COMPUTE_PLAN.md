# Phase 3 Compute Plan — projected vs actual

**Date:** 2026-12-09 | Companion to `research/paper_plan_rq1.md` §8.

| Stage | Projected | Actual | Note |
|---|---|---|---|
| Smoke test (3 arms) | 3 × ~45-90 s | 12.3 + 10.7 + 8.1 s | headless runs 3× faster than the 33-49 s bridge-attached estimate |
| Seeded GA, 30 seeds | ~23 min | **4.5 min** (8.9 s/seed) | |
| Unseeded GA, 30 seeds | ~23 min | **4.4 min** (8.7 s/seed) + a discarded first pass (ran seeded — see below) | |
| Random search, 30 × 100k | ~23-45 min (reconciled) | **4.2 min** (8.3 s/seed) | Fix 3 reconciliation confirmed: random search ≈ 0.9× a GA arm |
| Static baseline (c) | seconds | ~0.05 s | deterministic |
| Ablations: operator rates, 10 × 2 × 2 | ~15 min | ~7.5 min | |
| **EA/random total** | 2.5-4 h | **13.6 min** | the plan's estimate was 10× conservative (bridge-attached wall clocks were the wrong baseline) |
| Post-hoc Hertzon, 4 winners × 3 aspects | ~40-60 min | running (RAM pre-flight 7.0 GB floor) | the true bottleneck, as projected |

## Execution incidents (disclosed)

1. **Seeding bug (first campaign pass):** `uav_config()` populates `cfg.seedGenomes` with all
   100 blueprints by default (`seedBlueprints: "all"`), so the unseeded arm ran seeded —
   detected because all 30 seeds produced bit-identical fitness distributions across arms.
   Re-run with `seedGenomes` emptied + `allowRandomFill = true` (the EA's documented ablation
   path). Cost: one wasted 30-run pass (~5 min) + one wasted ablation set. All reported
   statistics use the corrected runs.
2. **Two foreground timeouts** (595 s cap) — resumed as background jobs; no data loss
   (idempotent per-seed result.json writes with existence checks).

## Bottleneck (confirmed)

The Hertzon post-hoc validation — RAM-floor queueing, not compute. EA wall clock is
negligible (~9 s per 100,000-evaluation run headless).
