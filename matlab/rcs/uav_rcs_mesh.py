#!/usr/bin/env python3
"""Hertzon RCS driver for arbitrary triangle meshes (blueprint baselines).

Job file:
{
  "template": ".../SphereRCS.hzn",
  "frequency_GHz": 3.0,
  "kaModel": 10.0,
  "maxPasses": 3,
  "workDir": "...",
  "resultFile": "...",
  "timeout_s": 3600,
  "samples": [{"id": "p38", "stl": ".../model.stl",
               "angles_deg": [0,45,90,135,180]}]
}

Method and conventions
----------------------
* The mesh is kept upright (nose +x, starboard +y, up +z).  The incident plane
  wave is rotated instead: for aspect angle a the radar sits at
  r = (cos a, sin a, 0), so K = -r and the vertical polarisation is E = +z.
  a = 0 is nose-on, 90 starboard beam, 180 tail-on.  This is the standard
  upright-aircraft / horizontal-incidence convention and keeps VV polarisation
  at every aspect (unlike rotating the body, which would roll it).
* Maxwell scaling: the body is solved at a fixed normalised size
  ka = 2*pi*R_eq/lambda with R_eq = (a*b*c)^(1/3) of the bounding-box
  semi-axes, then sigma_actual = sigma_model * (R_eq/R_model)^2.
  R_model = ka*lambda/(2*pi).
* One solver run per (sample, angle).  The STL is written once per sample at
  model scale; only the excitation vectors change between angles.
"""
from __future__ import annotations

import json
import math
import os
import shutil
import struct
import subprocess
import sys
import time
from pathlib import Path

import numpy as np

C0 = 299792458.0


# ---------------------------------------------------------------------------
# STL I/O (binary and ascii, no external dependency)
# ---------------------------------------------------------------------------

def read_stl(path):
    data = Path(path).read_bytes()
    if len(data) >= 84 and data[:5] != b"solid":
        n = struct.unpack("<I", data[80:84])[0]
        if 84 + 50 * n == len(data):
            arr = np.frombuffer(data, dtype=np.uint8, count=50 * n, offset=84)
            arr = arr.reshape(n, 50)
            tri = arr[:, 12:48].copy().view("<f4").reshape(n, 3, 3).astype(np.float64)
            return tri
    # ascii fallback
    verts = []
    for line in data.decode("ascii", "ignore").splitlines():
        s = line.strip()
        if s.startswith("vertex"):
            verts.append([float(x) for x in s.split()[1:4]])
    v = np.asarray(verts, dtype=np.float64)
    if v.size == 0 or len(v) % 3:
        raise ValueError(f"could not parse STL: {path}")
    return v.reshape(-1, 3, 3)


def write_stl(path, tri):
    tri = np.asarray(tri, dtype=np.float64)
    n = len(tri)
    with open(path, "wb") as f:
        f.write(b"uav-rcs".ljust(80, b" "))
        f.write(struct.pack("<I", n))
        for t in tri:
            e1 = t[1] - t[0]
            e2 = t[2] - t[0]
            nn = np.cross(e1, e2)
            ln = np.linalg.norm(nn)
            nn = nn / ln if ln > 0 else np.zeros(3)
            f.write(struct.pack("<12fH", *nn, *t[0], *t[1], *t[2], 0))


# ---------------------------------------------------------------------------
# project construction
# ---------------------------------------------------------------------------

def make_project(template, stl, freq_ghz, passes, out_hzn, kvec, evec, theta_step=15,
                 lambda_target=None, max_refinement=None):
    proj = json.loads(Path(template).read_text(encoding="utf-8"))
    des = proj["designs"][0]
    des["units"] = "m"
    des["name"] = "BlueprintRCS"
    des["objects"] = [{
        "name": "Airframe",
        "history": [{
            "kind": "Import",
            "props": {"File": str(stl), "Body": "0", "Dim": "3", "Simplify": "0"},
            "suppressed": False}],
        "material": "pec", "solve_inside": False, "model": True,
        "color": "#b8c0c8", "transparency": 0.0, "wireframe": False,
        "visible": True, "consumed_by": None, "group": "", "orientation": "Global"}]
    des["variables"] = {}
    des["reports"] = []
    des["field_plots"] = []
    des["boundaries"] = []
    des["mesh_ops"] = []
    des["excitations"] = [{
        "name": "IncPWave1", "kind": "Incident Plane Wave",
        "props": {"VectorInput": "Cartesian",
                  "E0Vector": f"{evec[0]:.6g},{evec[1]:.6g},{evec[2]:.6g}",
                  "KVector": f"{kvec[0]:.6g},{kvec[1]:.6g},{kvec[2]:.6g}",
                  "Theta": "0deg", "Phi": "0deg", "Polarization": "0deg",
                  "ZeroPhasePosition": "0,0,0", "EMagnitude": "1"},
        "objects": [], "edges": [], "enabled": True}]
    setup = des["setups"][0]
    setup["name"] = "Setup1"
    p = setup["props"]
    p["Frequency"] = f"{freq_ghz}GHz"
    p["MaximumPasses"] = str(int(passes))
    p["MinimumPasses"] = "2"
    p["MinimumConvergedPasses"] = "1"
    p["MaximumDeltaEnergy"] = "0.005"
    if lambda_target is not None:
        # Coarser initial mesh for the convergence study: the default target
        # makes the second pass request more RAM than this workstation has.
        p["LambdaTarget"] = f"{float(lambda_target):g}"
    if max_refinement is not None:
        # Cap the refined mesh so a second adaptive pass fits in available RAM.
        p["MaximumRefinement"] = str(int(max_refinement))
    # Only the monostatic far field is needed; saving volumetric fields costs
    # ~6 minutes per angle of post-processing (measured) and 45 MB per run.
    p["SaveFields"] = "False"
    p["CurvedElements"] = "True"
    p["BasisOrder"] = "Second Order"
    p["RefinementMethod"] = "hzAURA (EMerge)"
    des["spheres"] = [{
        "name": "Infinite Sphere1",
        "props": {"CoordinateSystem": "Global", "PhiStart": "0deg", "PhiStop": "360deg",
                  "PhiStep": f"{theta_step}deg", "ThetaStart": "0deg", "ThetaStop": "180deg",
                  "ThetaStep": f"{theta_step}deg"}}]
    Path(out_hzn).write_text(json.dumps(proj, indent=1), encoding="utf-8")


def parse_rcs(results_dir):
    cands = sorted(Path(results_dir).glob("farfield_*_LastAdaptive.npz"))
    if not cands:
        cands = sorted(Path(results_dir).glob("farfield_*.npz"))
    if not cands:
        return None
    ff = np.load(cands[0])
    keys = sorted(k for k in ff.files if k.startswith("Emono_"))
    if not keys:
        return None
    E = np.asarray(ff[keys[0]]).ravel()
    E0 = float(np.ravel(ff["E0"])[0]) if "E0" in ff.files else 1.0
    return 4 * math.pi * float(np.sum(np.abs(E) ** 2)) / max(E0 ** 2, 1e-30)


def main():
    if len(sys.argv) != 2:
        print("usage: uav_rcs_mesh.py job.json", file=sys.stderr)
        return 2
    job = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
    root = Path(__file__).resolve().parent
    template = job.get("template") or str(root / "SphereRCS.hzn")
    freq_ghz = float(job["frequency_GHz"])
    ka = float(job["kaModel"])
    passes = int(job.get("maxPasses", 3))
    work = Path(job.get("workDir") or (root.parent.parent / "rcs_mesh_work"))
    work.mkdir(parents=True, exist_ok=True)

    version = "unknown"
    try:
        import hertzon  # noqa: F401
        version = getattr(hertzon, "__version__", "installed")
    except Exception as exc:  # noqa: BLE001
        print(f"hertzon import failed: {exc}", file=sys.stderr)

    lam = C0 / (freq_ghz * 1e9)
    r_model = ka * lam / (2 * math.pi)
    out = {"hertzon": version, "frequency_GHz": freq_ghz, "kaModel": ka,
           "lambda_m": lam, "r_model_m": r_model, "samples": [], "errors": []}

    for s in job["samples"]:
        sid = str(s.get("id"))
        stl_in = Path(s["stl"])
        tri = read_stl(stl_in)
        lo = tri.reshape(-1, 3).min(axis=0)
        hi = tri.reshape(-1, 3).max(axis=0)
        semi = 0.5 * (hi - lo)
        # equal-volume sphere radius of the bounding ellipsoid
        r_eq = float(np.prod(np.maximum(semi, 1e-6)) ** (1.0 / 3.0))
        scale = r_model / r_eq
        tri_m = tri * scale
        stl_model = work / f"{sid}_ka{ka:g}_{freq_ghz:g}.stl"
        write_stl(stl_model, tri_m)

        rec = {"id": sid, "stl": str(stl_in), "bbox_m": [round(float(x), 3) for x in (hi - lo)],
               "r_eq_m": r_eq, "scale": scale, "r_model_m": r_model,
               "angles_deg": list(s["angles_deg"]), "sigma_model_m2": [], "sigma_m2": [],
               "rcs_dbsm": [], "converged": None, "seconds": 0.0,
               "triangles": int(len(tri))}
        t0 = time.time()
        for ang in s["angles_deg"]:
            a = math.radians(float(ang))
            # radar unit vector in the horizontal plane; wave travels toward -r
            rx, ry = math.cos(a), math.sin(a)
            kvec = (-rx, -ry, 0.0)
            evec = (0.0, 0.0, 1.0)  # vertical polarisation for horizontal incidence
            tag = f"{sid}_a{int(round(float(ang)))}"
            hzn = work / f"{tag}.hzn"
            resdir = work / f"{tag}_results"
            make_project(template, stl_model, freq_ghz, passes, hzn, kvec, evec,
                         lambda_target=job.get("lambdaTarget"),
                         max_refinement=job.get("maxRefinement"))
            if resdir.exists():
                shutil.rmtree(resdir, ignore_errors=True)
            resdir.mkdir(parents=True, exist_ok=True)
            env = dict(os.environ)
            env.update(PYTHONUNBUFFERED="1", PYTHONIOENCODING="utf-8", PYTHONUTF8="1")
            cmd = [sys.executable, "-m", "hertzon.solver.run", str(hzn),
                   "BlueprintRCS", "Setup1", str(resdir)]
            t1 = time.time()
            try:
                proc = subprocess.run(cmd, cwd=str(work), env=env, capture_output=True,
                                      text=True, timeout=float(job.get("timeout_s", 3600)))
            except subprocess.TimeoutExpired:
                out["errors"].append({"id": sid, "angle": ang, "error": "timeout"})
                rec["sigma_model_m2"].append(None); rec["sigma_m2"].append(None)
                rec["rcs_dbsm"].append(None)
                continue
            (resdir / "driver.log").write_text((proc.stdout or "") + "\n" + (proc.stderr or ""),
                                               encoding="utf-8")
            sigma = parse_rcs(resdir)
            cj = resdir / "convergence.json"
            if cj.exists():
                try:
                    rec["converged"] = json.loads(cj.read_text(encoding="utf-8")).get("converged")
                except Exception:  # noqa: BLE001
                    pass
            if sigma is None:
                out["errors"].append({"id": sid, "angle": ang,
                                      "error": f"solver rc={proc.returncode}; see {resdir/'driver.log'}"})
                rec["sigma_model_m2"].append(None); rec["sigma_m2"].append(None)
                rec["rcs_dbsm"].append(None)
            else:
                sa = float(sigma) / (scale ** 2)
                rec["sigma_model_m2"].append(float(sigma))
                rec["sigma_m2"].append(sa)
                rec["rcs_dbsm"].append(round(10 * math.log10(max(sa, 1e-12)), 3) if sa > 0 else None)
            print(f"[{tag}] {time.time() - t1:.1f} s  "
                  f"sigma={rec['sigma_m2'][-1]:.4g} m^2", flush=True)
        rec["seconds"] = round(time.time() - t0, 1)
        out["samples"].append(rec)
        print(f"[{sid}] total {rec['seconds']} s", flush=True)
    Path(job["resultFile"]).write_text(json.dumps(out, indent=1), encoding="utf-8")
    return 0 if not out["errors"] else 1


if __name__ == "__main__":
    sys.exit(main())
