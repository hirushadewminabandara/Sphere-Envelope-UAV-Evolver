# D3 sweep diagnosis — 10/10 jobs failed at EMerge geometry import (2026-12-10)

**Status: PARTIAL — unresolved, does not block the paper deliverables.**

## What happened

The leftover-sweep re-run (`run_rcs.py --freq 3e9 --ids neuron,me262a1 --angles
0,45,90,135,180 --workers 1`) failed all 10 jobs deterministically at ~20 s each with
`sigma=None`. driver.log (all jobs):

> RuntimeError: Geometry error in 'Airframe': Cannot import
> '...\me262a1_ka10_3e+09.stl': Could not create line (in step 'Building geometry')

## Ruled out

1. **Empty/corrupt STL**: job STLs are 1.68-1.97 MB, 33628/39352 triangles, byte-exact
   binary STL sizes, 0 NaN/inf floats.
2. **Degenerate geometry**: 0 duplicate-vertex triangles, 0 zero-area triangles in the
   me262a1 job STL.
3. **Job definition**: the failed job's `.hzn` is structurally identical to the successful
   trio job's `.hzn` (same settings, same Import history kind, same Body/Dim/Simplify props).
4. **Solver version**: EMerge 3.0.6.post202611281136, installed 2026-11-30 — unchanged since
   the trio solved successfully.
5. **Mesh regression in git**: `blueprints/{me262a1,neuron,b17}/model.stl` all unchanged since
   commit `e260e45` (the roster commit); same file sizes as when earlier imports succeeded.

## Remaining suspects (for a dedicated diagnostic pass)

- **EMerge-side import state after the PC restart** (the only successful blueprint-path solves
  predate the restart; the post-restart solves that worked are all DoE-path synthesized
  ellipsoids via `uav_rcs_hertzon.py`, not blueprint meshes via `uav_rcs_mesh.py`).
- **Edge-count/vertex-count limit in EMerge's STL import** ("Could not create line" fires
  while creating edges): the failed job STLs sit at 33628-39352 triangles, just under the
  40000-triangle CAD cap; the trio's b17 job STL should be compared (size + triangle count +
  a direct EMerge import probe of both files).
- **Mesh provenance**: neuron and me262a1 are exactly the two aircraft whose meshes were
  rebuilt through the ladder's fallback paths (coarse-grid re-extraction / undecimated
  round-trip survivor) — the fallback meshes may carry a feature (e.g., edge fan patterns)
  the importer rejects in some build states.

## Recommended next steps

1. Direct EMerge import probe: load `me262a1_ka10_3e+09.stl` and the trio's
   `b17_ka10_3.stl` in isolation and diff the importer's failure point.
2. Re-extract neuron + me262a1 on a coarser grid (190/170/150) per the ladder recipe and
   retry one job.
3. If an EMerge rebuild (venv reinstall of the pinned version) fixes it, re-run the sweep;
   otherwise keep the 8 jobs as PARTIAL inventory in `audit/leftover_sweep_jobs.json`.

The paper deliverables (draft, figures, captions, statistics) do not depend on the D3 sweep.
