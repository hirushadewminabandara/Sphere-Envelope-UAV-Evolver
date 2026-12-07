#!/usr/bin/env python3
"""Re-solve one blueprint aspect with more adaptive passes and report convergence.

The production baselines used MaximumPasses=2 but stopped after one pass because
the second pass would have exceeded the memory available while two solves were
running.  This script re-runs a single aspect with no competing solver, records
every pass, and writes a JSON next to the baseline so the uncertainty can be
quoted instead of assumed.

    python run_convergence.py --id p38 --freq 3.0 --angle 0 --ka 10 --passes 5
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent
HZ_PY = Path(os.environ.get(
    "HERTZON_PYTHON",
    r"C:\Users\ACER\AppData\Local\Programs\Hertzon\.venv\Scripts\python.exe"))
DRIVER = REPO / "matlab" / "rcs" / "uav_rcs_mesh.py"
TEMPLATE = REPO / "matlab" / "rcs" / "SphereRCS.hzn"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--id", default="p38")
    ap.add_argument("--freq", type=float, default=3.0)
    ap.add_argument("--angle", type=float, default=0.0)
    ap.add_argument("--ka", type=float, default=10.0)
    ap.add_argument("--passes", type=int, default=5)
    ap.add_argument("--lambda", dest="lambda_target", type=float, default=None,
                    help="coarser LambdaTarget for a memory-bounded convergence study")
    ap.add_argument("--max-refinement", dest="max_refinement", type=int, default=None,
                    help="cap on refined tetrahedra so a second pass fits in RAM")
    ap.add_argument("--stl", default=None,
                    help="alternative STL (default <id>/model_rcs.stl)")
    ap.add_argument("--timeout", type=int, default=3600)
    args = ap.parse_args()

    tag = f"{args.id}_{args.freq:g}GHz_a{int(args.angle)}_ka{args.ka:g}_p{args.passes}"
    if args.lambda_target:
        tag += f"_lam{args.lambda_target:g}"
    if args.max_refinement:
        tag += f"_mr{args.max_refinement}"
    if args.stl:
        tag += "_convmesh"
    work = ROOT / "rcs" / "work" / tag
    work.mkdir(parents=True, exist_ok=True)
    out = ROOT / "rcs" / f"{tag}.json"
    job = dict(template=str(TEMPLATE), frequency_GHz=args.freq, kaModel=args.ka,
               maxPasses=args.passes, workDir=str(work), resultFile=str(out),
               timeout_s=args.timeout,
               samples=[dict(id=args.id, stl=str(Path(args.stl) if args.stl else (ROOT / args.id / "model_rcs.stl")),
                             angles_deg=[args.angle])])
    if args.lambda_target:
        job["lambdaTarget"] = args.lambda_target
    if args.max_refinement:
        job["maxRefinement"] = args.max_refinement
    jf = work / "job.json"
    jf.write_text(json.dumps(job, indent=1), encoding="utf-8")
    t0 = time.time()
    proc = subprocess.run([str(HZ_PY), str(DRIVER), str(jf)],
                          capture_output=True, text=True, timeout=args.timeout + 300)
    (work / "run.log").write_text((proc.stdout or "") + "\n" + (proc.stderr or ""),
                                  encoding="utf-8")
    print(f"driver rc={proc.returncode} in {time.time() - t0:.0f} s")
    if not out.exists():
        print("no result written; see", work / "run.log")
        return 1
    d = json.loads(out.read_text(encoding="utf-8"))
    s = d["samples"][0]
    conv = work / f"{args.id}_a{int(args.angle)}_results" / "convergence.json"
    passes = json.loads(conv.read_text(encoding="utf-8"))["passes"] if conv.exists() else []
    print(f"sigma={s['sigma_m2'][0]:.4f} m2  ({s['rcs_dbsm'][0]:.3f} dBsm)  "
          f"converged={s.get('converged')}  tets={passes[-1]['tets'] if passes else '?'}")
    # rcs_passes.json stores the monostatic value of every adaptive pass, which
    # is the direct measure of pass-to-pass numerical drift.
    rp = work / f"{args.id}_a{int(args.angle)}_results" / "rcs_passes.json"
    vals = []
    if rp.exists():
        data = json.loads(rp.read_text(encoding="utf-8"))
        for sphere, rows in data.items():
            for row in rows:
                tot = row.get("MonostaticRCSTotal") or row.get("MonostaticRCSTheta")
                if tot:
                    vals.append((row.get("pass"), float(tot[0])))
    for p in passes:
        print(f"  pass {p['pass']}: {p['tets']} tets, {p['time']:.0f} s")
    for p, v in vals:
        print(f"  pass {p}: model sigma {v:.6g} m2 ({10 * __import__('math').log10(v):.3f} dB)")
    if len(vals) > 1:
        span = max(v for _, v in vals) / min(v for _, v in vals)
        print(f"  pass-to-pass spread: {10 * __import__('math').log10(span):.2f} dB")
    print(f"  passes completed: {len(passes)} (the production baseline had 1)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
