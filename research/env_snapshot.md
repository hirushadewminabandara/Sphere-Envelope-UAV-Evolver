# Environment Snapshot

```json
{
 "generated": "2026-12-09",
 "os": "Windows-11-10.0.26300-SP0",
 "python": "3.14.9",
 "matlab": "R2026b (C:/Program Files/MATLAB/R2026b/bin/matlab.exe)",
 "stats_toolbox": false,
 "tests_implemented_in": "python stdlib (Wilcoxon signed-rank/rank-sum, Friedman, Cliff delta, bootstrap)",
 "cpu": "Intel64 Family 6 Model 186 Stepping 2, GenuineIntel",
 "machine": "AMD64",
 "campaign": {
  "arms": {
   "seeded_ga": {
    "n": 30,
    "best_mean": 4.3659,
    "best_std": 0.3053,
    "wall_mean_s": 8.94,
    "wall_total_s": 268.2
   },
   "unseeded_ga": {
    "n": 30,
    "best_mean": 4.2033,
    "best_std": 0.1681,
    "wall_mean_s": 9.93,
    "wall_total_s": 297.8
   },
   "random_search": {
    "n": 30,
    "best_mean": 5.0237,
    "best_std": 0.1275,
    "wall_mean_s": 8.33,
    "wall_total_s": 249.9
   }
  },
  "ablations": [
   "abl_rates_50_10_40",
   "abl_rates_90_5_5",
   "seeded variants"
  ],
  "static_baseline_c": 29.160925,
  "static_baseline_id": "rq170",
  "seeding_bug": "unseeded arm first pass ran seeded (uav_config seedBlueprints default); re-run with allowRandomFill=true"
 },
 "project_root": "E:\\project 1\\Sphere-Envelope UAV Evolver"
}
```
