#!/usr/bin/env python3
"""Run and merge Hertzon RCS baselines for the catalogue blueprint meshes.

Each (blueprint, frequency, aspect) is one independent solver job, so the run
is resumable: an existing result JSON with a finite sigma is skipped.

    python run_rcs.py --freq 3.0 --workers 2
    python run_rcs.py --freq 0.2 --ka 15.25 --ids p38 --workers 1

The 3 GHz baselines use ka = 10 similarity (the S-band electrical size of a
15 m aircraft is ka ~ 230, far beyond an FEM solve); the 0.2 GHz P-38 case is
solved at its *true* electrical size ka = 15.25, because that is tractable and
is the band the twin-boom anecdote refers to.  Both choices are recorded in
the merged JSON.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent
HZ_PY = Path(os.environ.get(
    "HERTZON_PYTHON",
    r"C:\Users\ACER\AppData\Local\Programs\Hertzon\.venv\Scripts\python.exe"))
DRIVER = REPO / "matlab" / "rcs" / "uav_rcs_mesh.py"
TEMPLATE = REPO / "matlab" / "rcs" / "SphereRCS.hzn"

import catalog_source  # noqa: E402  (same directory)

ALL_IDS = catalog_source.all_ids()   # all 100 catalogue entries, not just the hand-built 7


def job_path(pid, freq, ang, ka):
    return ROOT / "rcs" / f"{pid}_{freq:g}GHz_a{int(ang)}_ka{ka:g}.json"


def free_ram_gb():
    """Free physical RAM in GB (ctypes; psutil is not installed)."""
    import ctypes

    class MEMORYSTATUSEX(ctypes.Structure):
        _fields_ = [("dwLength", ctypes.c_ulong), ("dwMemoryLoad", ctypes.c_ulong),
                    ("ullTotalPhys", ctypes.c_ulonglong), ("ullAvailPhys", ctypes.c_ulonglong),
                    ("ullTotalPageFile", ctypes.c_ulonglong), ("ullAvailPageFile", ctypes.c_ulonglong),
                    ("ullTotalVirtual", ctypes.c_ulonglong), ("ullAvailVirtual", ctypes.c_ulonglong),
                    ("ullAvailExtendedVirtual", ctypes.c_ulonglong)]

    s = MEMORYSTATUSEX()
    s.dwLength = ctypes.sizeof(MEMORYSTATUSEX)
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(s))
    return s.ullAvailPhys / 2**30


def run_one(pid, freq, ang, ka, max_passes, timeout, lambda_target=None, max_refinement=None):
    out = job_path(pid, freq, ang, ka)
    if out.exists():
        try:
            d = json.loads(out.read_text(encoding="utf-8"))
            s = d["samples"][0]["sigma_m2"]
            # Valid solve: finite, positive, and above the solver's noise floor.
            # uav_rcs_mesh.py clamps sigma at 1e-12 m^2 (-120 dBsm); a clamped
            # value means the FEM produced no usable field (e.g. the tet mesher
            # left zero-volume tetrahedra: me262a1). -110 dBsm = 1e-11 m^2.
            if s and s[0] is not None and s[0] > 1e-11 and not out.with_suffix(".rerun").exists():
                return pid, ang, "cached", s[0], 0.0
        except Exception:  # noqa: BLE001
            pass
    # RAM pre-flight: a 40k-face solve needs up to ~8 GB; starting one with
    # too little free RAM risks an OOM kill of the whole process tree
    # (measured: c47a 45deg, chain v2, ~5 h lost).  Threshold calibrated to
    # the LARGEST mesh in the queue (D1): 66 driver-log statements scanned,
    # max need 8.6 GB (me262a1, 132155 tets; sr71a 8.5 GB), and that solve
    # SUCCEEDED at 7.0-7.1 GB available (standby reclaim covers the gap,
    # 1089 s, valid result).  7.0 GB = demonstrated-working floor at the
    # largest mesh; 1-worker serialization remains the primary guard.  A job
    # whose need exceeds what the machine can ever free hits the 4 h
    # ram-timeout and is reported failed (PARTIAL), never OOM-killing the
    # tree.
    waited = 0
    while free_ram_gb() < 7.0:
        print(f"throttling: free RAM {free_ram_gb():.1f} GB < 7.0 GB; waiting 60 s ({pid} {ang}deg)", flush=True)
        time.sleep(60)
        waited += 60
        if waited >= 4 * 3600:
            print(f"RAM pre-flight gave up after 4 h for {pid} {ang}deg", flush=True)
            return pid, ang, "ram-timeout", None, float(waited)
    work = ROOT / "rcs" / "work" / f"{pid}_{freq:g}GHz_a{int(ang)}_ka{ka:g}"
    work.mkdir(parents=True, exist_ok=True)
    job = dict(template=str(TEMPLATE), frequency_GHz=freq, kaModel=ka,
               maxPasses=max_passes, workDir=str(work), resultFile=str(out),
               timeout_s=timeout,
               samples=[dict(id=pid, stl=str(ROOT / pid / "model_rcs.stl"),
                             angles_deg=[ang])])
    if lambda_target is not None:
        job["lambdaTarget"] = lambda_target
    if max_refinement is not None:
        job["maxRefinement"] = max_refinement
    jf = work / "job.json"
    jf.write_text(json.dumps(job, indent=1), encoding="utf-8")
    t0 = time.time()
    proc = subprocess.run([str(HZ_PY), str(DRIVER), str(jf)],
                          capture_output=True, text=True, timeout=timeout + 300)
    (work / "run.log").write_text((proc.stdout or "") + "\n" + (proc.stderr or ""),
                                  encoding="utf-8")
    try:
        d = json.loads(out.read_text(encoding="utf-8"))
        s = d["samples"][0]["sigma_m2"][0]
    except Exception:  # noqa: BLE001
        s = None
    return pid, ang, "ok" if s is not None else "failed", s, time.time() - t0


def merge(freq, ka):
    merged_path = ROOT / "rcs_baselines.json"
    merged = {}
    if merged_path.exists():
        try:
            merged = json.loads(merged_path.read_text(encoding="utf-8"))
        except Exception:  # noqa: BLE001
            merged = {}
    for pid in ALL_IDS:
        rows = []
        for ang in (0, 45, 90, 135, 180):
            p = job_path(pid, freq, ang, ka)
            if not p.exists():
                continue
            try:
                d = json.loads(p.read_text(encoding="utf-8"))
                s = d["samples"][0]
            except Exception:  # noqa: BLE001
                continue
            # Noise-floor clamp (-120 dBsm = 1e-12 m^2) means no usable FEM
            # field; keep it out of the merged baselines.
            if s["sigma_m2"][0] is None or s["sigma_m2"][0] <= 1e-11:
                continue
            rows.append(dict(angle_deg=ang, sigma_m2=s["sigma_m2"][0],
                             sigma_dbsm=s["rcs_dbsm"][0], converged=s.get("converged"),
                             seconds=s.get("seconds")))
        if rows:
            entry = merged.setdefault(pid, {})
            entry["mesh"] = "model_rcs.stl"
            # "bands" is a list, not an object keyed by frequency: JSON object keys
            # like "3" become x3/x0_2 when MATLAB jsondecode renames struct fields.
            bands = entry.get("bands")
            if not isinstance(bands, list):
                bands = []
                for k, blk in (entry.pop("frequency_GHz", None) or {}).items():
                    try:
                        f0 = float(k)
                    except (TypeError, ValueError):
                        continue
                    bands.append(dict(frequency_GHz=f0, kaModel=blk.get("kaModel"),
                                      angles=blk.get("angles", [])))
            bands = [b for b in bands if abs(float(b.get("frequency_GHz", -1)) - freq) > 1e-9]
            bands.append(dict(frequency_GHz=freq, kaModel=ka,
                              angles=sorted(rows, key=lambda r: r["angle_deg"])))
            bands.sort(key=lambda b: float(b.get("frequency_GHz", 0)))
            entry["bands"] = bands
    merged_path.write_text(json.dumps(merged, indent=1), encoding="utf-8")
    return merged


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--freq", type=float, default=3.0)
    ap.add_argument("--ka", type=float, default=0.0)
    ap.add_argument("--ids", default=",".join(ALL_IDS))
    ap.add_argument("--angles", default="0,45,90,135,180")
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--passes", type=int, default=2)
    ap.add_argument("--lambda-target", type=float, default=None,
                    help="coarser initial mesh target (wavelengths) so adaptive pass 2 fits RAM")
    ap.add_argument("--max-refinement", type=int, default=None,
                    help="cap on refined mesh size so pass 2 fits RAM")
    ap.add_argument("--timeout", type=int, default=3600)
    args = ap.parse_args()
    ka = args.ka or (15.25 if args.freq < 1 else 10.0)
    ids = [s for s in args.ids.split(",") if s]
    angles = [float(s) for s in args.angles.split(",") if s]
    tasks = [(pid, a) for pid in ids for a in angles]
    print(f"{len(tasks)} jobs: freq={args.freq} GHz, ka={ka}, workers={args.workers}")
    results = []
    with ThreadPoolExecutor(max_workers=args.workers) as ex:
        futs = {ex.submit(run_one, pid, args.freq, a, ka, args.passes, args.timeout,
                          args.lambda_target, args.max_refinement): (pid, a)
                for pid, a in tasks}
        for i, f in enumerate(as_completed(futs), 1):
            pid, ang, state, s, dt = f.result()
            results.append((pid, ang, state, s))
            print(f"[{i}/{len(tasks)}] {pid} {ang:g}deg {state} "
                  f"sigma={s if s is None else round(s, 4)} ({dt:.0f} s)", flush=True)
    merge(args.freq, ka)
    bad = [r for r in results if r[2] == "failed"]
    print(f"done; {len(bad)} failed")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
