#!/usr/bin/env python3
"""Compare the committed (old-mesh) rcs_baselines.json against the rebuilt
results, flagging per aircraft/angle whether the value moved materially.

Requirement 1: for each aircraft, flag > 1 dB (material change) or < 1 dB
(noise).  Run AFTER the final sweep + merge.  Output:
  blueprints/baseline_changes_report.json (machine-readable)
  stdout table (human-readable)
"""
import json, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
OLD = json.loads(subprocess.run(
    ["git", "show", "e260e45:blueprints/rcs_baselines.json"],   # the original OLD-mesh baseline (pre mesh rebuilds)
    cwd=str(ROOT.parent), capture_output=True, text=True).stdout or "{}")

# merge current results into a fresh dict (same logic as run_rcs.merge)
sys.path.insert(0, str(ROOT))
import run_rcs  # noqa: E402

new = run_rcs.merge(3.0, 10.0)   # the 3 GHz / ka=10 baseline set (default job naming)

rows = []
def _band_rows(entry, freq=3.0):
    """Return the 3 GHz angle rows for an rcs_baselines entry (bands list)."""
    for b in entry.get("bands", []):
        if abs(float(b.get("frequency_GHz", -1)) - freq) < 1e-9:
            return b.get("angles", [])
    return []

for pid, entry in sorted(new.items()):
    old_entry = OLD.get(pid, {})
    old_by_ang = {r["angle_deg"]: r for r in _band_rows(old_entry)}
    for r in _band_rows(entry):
        ang = r["angle_deg"]
        o = old_by_ang.get(ang)
        old_db = o["sigma_dbsm"] if o else None
        d = (r["sigma_dbsm"] - old_db) if (old_db is not None) else None
        rows.append(dict(id=pid, angle_deg=ang,
                         old_dbsm=old_db, new_dbsm=r["sigma_dbsm"],
                         delta_db=None if d is None else round(d, 2),
                         material=None if d is None else (abs(d) > 1.0),
                         old_converged=None if o is None else o.get("converged"),
                         new_converged=r.get("converged"),
                         note=entry.get("note")))

out = ROOT / "baseline_changes_report.json"
out.write_text(json.dumps(dict(generated_utc=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                               rows=rows), indent=1), encoding="utf-8")
mat = [r for r in rows if r["material"]]
noise = [r for r in rows if r["material"] is False]
newonly = [r for r in rows if r["old_dbsm"] is None]
print(f"compare_baselines: {len(rows)} rows -> {out}")
print(f"  material (>1 dB): {len(mat)} | noise (<1 dB): {len(noise)} | new-only: {len(newonly)}")
per_aircraft = {}
for r in rows:
    per_aircraft.setdefault(r["id"], []).append(r)
for pid, rr in sorted(per_aircraft.items()):
    flags = ",".join(("M" if x["material"] else "n") if x["material"] is not None else "NEW"
                     for x in sorted(rr, key=lambda z: z["angle_deg"]))
    deltas = [x["delta_db"] for x in rr if x["delta_db"] is not None]
    print(f"  {pid:14s} [{flags}]  max|d|={max((abs(d) for d in deltas), default=0):7.2f} dB")
