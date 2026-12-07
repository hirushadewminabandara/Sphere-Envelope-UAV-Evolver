#!/usr/bin/env python3
"""Hertzon RCS DoE driver for the Sphere-Envelope UAV Evolver.

Reads job.json:
{
  "template": ".../SphereRCS.hzn",
  "frequency_GHz": 3.0,
  "kaModel": 8.0,
  "maxPasses": 4,
  "samples": [{"id": 1, "a": 2.1, "b": 1.3, "c": 1.1,
               "angles_deg": [0, 45, 90]}, ...]
}
Writes results.json:
{"hertzon": "...", "samples": [{"id":1,"sigma_m2":[..],"sigma_model_m2":[..],
  "scale":..,"seconds":..,"converged":[true,false]}], "errors":[...]}

Method
------
Full-wave FEM at the real electrical size of a 0.5-5 m envelope in X-band is
not tractable (thousands of wavelengths).  Maxwell's equations are
scale-invariant, so each body is solved at a fixed normalised electrical size
ka = 2*pi*R_eq/lambda = kaModel and the result is mapped back with
sigma_actual = sigma_model * (R_eq/R_model)^2.  The surrogate therefore learns
the *shape* dependence at a representative ka; the analytic baseline supplies
the absolute level and the frequency/band dependence.  This is documented in
README.md and is the only approximation in the Hertzon link.

Aspect convention: 0 deg = nose-on, 90 deg = beam-on in the x-y plane.
The body is rotated so the requested body axis points at the radar; the
incident plane wave stays +z and the monostatic far field is read from
Emono_* in the solver's farfield NPZ.
"""
import json
import math
import os
import subprocess
import sys
import time
from pathlib import Path

import numpy as np

C0 = 299792458.0


def make_stl(path, a, b, c, angle_deg, nu=48, nv=24):
    """Closed ellipsoid surface, rotated so the aspect angle faces +z."""
    al = math.radians(angle_deg)
    # body axes in world coordinates: nose direction n, lateral u, dorsal v
    n = np.array([math.sin(al), 0.0, -math.cos(al)])
    u = np.array([0.0, 1.0, 0.0])
    v = np.cross(n, u)
    verts = []
    for i in range(nv + 1):
        th = math.pi * i / nv
        for j in range(nu):
            ph = 2 * math.pi * j / nu
            p = np.array([a * math.sin(th) * math.cos(ph),
                          b * math.sin(th) * math.sin(ph),
                          c * math.cos(th)])
            verts.append((p[0] * n) + (p[1] * u) + (p[2] * v))
    tris = []
    for i in range(nv):
        for j in range(nu):
            j2 = (j + 1) % nu
            p0 = verts[i * nu + j]
            p1 = verts[i * nu + j2]
            p2 = verts[(i + 1) * nu + j]
            p3 = verts[(i + 1) * nu + j2]
            tris.append((p0, p1, p2))
            tris.append((p1, p3, p2))
    with open(path, "w", encoding="ascii") as f:
        f.write("solid uav\n")
        for t in tris:
            f.write(" facet normal 0 0 0\n  outer loop\n")
            for p in t:
                f.write("   vertex %.9g %.9g %.9g\n" % (p[0], p[1], p[2]))
            f.write("  endloop\n endfacet\n")
        f.write("endsolid uav\n")


def make_project(template, stl, freq_ghz, passes, out_hzn, theta_step=5):
    proj = json.loads(Path(template).read_text(encoding="utf-8"))
    des = proj["designs"][0]
    des["units"] = "m"
    des["name"] = "UAVRCS"
    des["objects"] = [{
        "name": "Envelope", "history": [{
            "kind": "Import",
            "props": {"File": str(stl), "Body": "0", "Dim": "3", "Simplify": "0"},
            "suppressed": False}],
        "material": "pec", "solve_inside": False, "model": True,
        "color": "#d6a45c", "transparency": 0.0, "wireframe": False,
        "visible": True, "consumed_by": None, "group": "", "orientation": "Global"}]
    des["variables"] = {}
    des["reports"] = []
    des["field_plots"] = []
    des["boundaries"] = []
    des["mesh_ops"] = []
    des["excitations"] = [{
        "name": "IncPWave1", "kind": "Incident Plane Wave",
        "props": {"VectorInput": "Cartesian", "E0Vector": "1,0,0", "KVector": "0,0,1",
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
    p["SaveFields"] = "True"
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
    """Return sigma (m^2) at the monostatic direction from the farfield NPZ."""
    cands = sorted(Path(results_dir).glob("farfield_*_LastAdaptive.npz"))
    if not cands:
        cands = sorted(Path(results_dir).glob("farfield_*.npz"))
    if not cands:
        return None, None
    ff = np.load(cands[0])
    keys = sorted(k for k in ff.files if k.startswith("Emono_"))
    if not keys:
        return None, None
    k = keys[0]
    E = np.asarray(ff[k]).ravel()
    E0 = float(np.ravel(ff["E0"])[0]) if "E0" in ff.files else 1.0
    sigma = 4 * math.pi * float(np.sum(np.abs(E) ** 2)) / max(E0 ** 2, 1e-30)
    freq = float(np.ravel(ff[f"freq_{k.split('_')[1]}"])[0]) if f"freq_{k.split('_')[1]}" in ff.files else None
    return sigma, freq


def main():
    if len(sys.argv) != 2:
        print("usage: uav_rcs_hertzon.py job.json", file=sys.stderr)
        return 2
    job = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
    root = Path(__file__).resolve().parent
    template = job.get("template") or str(root.parent / "rcs" / "SphereRCS.hzn")
    freq_ghz = float(job["frequency_GHz"])
    ka = float(job["kaModel"])
    passes = int(job.get("maxPasses", 4))
    work = Path(job.get("workDir") or (root.parent.parent / "rcs_work"))
    work.mkdir(parents=True, exist_ok=True)

    # Version probe (reported in the surrogate metadata).
    version = "unknown"
    try:
        import hertzon  # noqa: F401
        version = getattr(hertzon, "__version__", "installed")
    except Exception as exc:  # noqa: BLE001
        print(f"hertzon import failed: {exc}", file=sys.stderr)

    samples = job["samples"]
    if isinstance(samples, dict):
        samples = [samples]

    def run_sample(s):
        a, b, c = float(s["a"]), float(s["b"]), float(s["c"])
        req = (a * b * c) ** (1.0 / 3.0)
        r_model = ka * C0 / (2 * math.pi * freq_ghz * 1e9)
        scale = r_model / req
        sample_out = {"id": s.get("id"), "scale": scale, "r_model_m": r_model,
                      "r_eq_m": req, "sigma_model_m2": [], "sigma_m2": [],
                      "angles_deg": s["angles_deg"], "seconds": 0.0, "converged": []}
        errors = []
        t0 = time.time()
        for ang in s["angles_deg"]:
            tag = f"s{s.get('id')}_{int(round(ang))}"
            stl = work / f"{tag}.stl"
            hzn = work / f"{tag}.hzn"
            resdir = work / f"{tag}_results"
            make_stl(stl, a * scale, b * scale, c * scale, float(ang))
            make_project(template, stl, freq_ghz, passes, hzn)
            if resdir.exists():
                import shutil
                shutil.rmtree(resdir, ignore_errors=True)
            resdir.mkdir(parents=True, exist_ok=True)
            env = dict(os.environ)
            env.update(PYTHONUNBUFFERED="1", PYTHONIOENCODING="utf-8", PYTHONUTF8="1")
            cmd = [sys.executable, "-m", "hertzon.solver.run", str(hzn), "UAVRCS", "Setup1", str(resdir)]
            try:
                proc = subprocess.run(cmd, cwd=str(work), env=env, capture_output=True, text=True,
                                      timeout=float(job.get("timeout_s", 900)))
            except subprocess.TimeoutExpired:
                errors.append({"id": s.get("id"), "angle": ang, "error": "timeout"})
                sample_out["sigma_model_m2"].append(None)
                sample_out["sigma_m2"].append(None)
                continue
            (resdir / "driver.log").write_text((proc.stdout or "") + "\n" + (proc.stderr or ""), encoding="utf-8")
            sigma, _ = parse_rcs(resdir)
            conv = None
            cj = resdir / "convergence.json"
            if cj.exists():
                try:
                    conv = json.loads(cj.read_text(encoding="utf-8")).get("converged")
                except Exception:  # noqa: BLE001
                    pass
            sample_out["converged"].append(conv)
            if sigma is None:
                errors.append({"id": s.get("id"), "angle": ang,
                               "error": f"solver rc={proc.returncode}; see {resdir / 'driver.log'}"})
                sample_out["sigma_model_m2"].append(None)
                sample_out["sigma_m2"].append(None)
            else:
                sample_out["sigma_model_m2"].append(float(sigma))
                sample_out["sigma_m2"].append(float(sigma) / (scale ** 2))
        sample_out["seconds"] = round(time.time() - t0, 2)
        print(f"[hertzon] sample {s.get('id')} done in {sample_out['seconds']} s", flush=True)
        return sample_out, errors

    # Samples are independent; each sample's aspects run in order (the mesh is
    # rebuilt per aspect). Two workers is the measured memory-safe maximum.
    workers = max(1, int(job.get("workers", 1)))
    if workers > 1:
        from concurrent.futures import ThreadPoolExecutor
        with ThreadPoolExecutor(max_workers=workers) as ex:
            results = list(ex.map(run_sample, samples))
    else:
        results = [run_sample(s) for s in samples]
    out = {"hertzon": version, "samples": [], "errors": []}
    for sample_out, errors in sorted(results, key=lambda r: int(r[0].get("id") or 0)):
        out["samples"].append(sample_out)
        out["errors"].extend(errors)
    Path(job["resultFile"]).write_text(json.dumps(out, indent=1), encoding="utf-8")
    return 0 if not out["errors"] else 1


if __name__ == "__main__":
    sys.exit(main())
