#!/usr/bin/env python3
"""Build the seven historical blueprint meshes, drawings, renders and catalog.

Pipeline per archetype:
  1. assemble the aircraft from analytic solids (lofted fuselage, tapered /
     elliptical wings, fins, booms, nacelles) sampled on a voxel grid;
  2. convert the occupancy grid to a signed distance field with an exact EDT,
     then extract a watertight surface with marching cubes;
  3. decimate to a solver-friendly triangle count, verify manifoldness, and
     write binary STL in metres;
  4. render a labelled three-view drawing and a shaded three-quarter view;
  5. write per-archetype spec JSON and one combined catalog.json.

Why an occupancy grid: the union of analytic solids is not a single closed
implicit surface, but an occupancy grid *is* one closed set by construction.
The distance transform makes the extracted surface smooth and watertight,
which is what the Hertzian FEM mesher needs.  Surfaces thinner than ~2 voxels
are locally thickened so they do not disappear; this is recorded per model.

Usage:  python build_blueprints.py [--only p38,spitfire] [--no-render]
"""
from __future__ import annotations

import argparse
import json
import math
import sys
import time
from pathlib import Path

import numpy as np
from scipy.ndimage import distance_transform_edt
from skimage import measure

from catalog_source import BLUEPRINTS

ROOT = Path(__file__).resolve().parent
TARGET_FACES = 26000

# ---------------------------------------------------------------------------
# analytic solids  (arrays X, Y, Z are broadcastable 3-D float32 coordinates)
# ---------------------------------------------------------------------------


def ellipsoid(X, Y, Z, c, r):
    return ((X - c[0]) / r[0]) ** 2 + ((Y - c[1]) / r[1]) ** 2 + ((Z - c[2]) / r[2]) ** 2 <= 1.0


def capsule(X, Y, Z, p0, p1, rad):
    p0 = np.asarray(p0, dtype=np.float32)
    p1 = np.asarray(p1, dtype=np.float32)
    d = p1 - p0
    L2 = float(d @ d)
    t = ((X - p0[0]) * d[0] + (Y - p0[1]) * d[1] + (Z - p0[2]) * d[2]) / L2
    t = np.clip(t, 0.0, 1.0)
    dx = X - (p0[0] + t * d[0])
    dy = Y - (p0[1] + t * d[1])
    dz = Z - (p0[2] + t * d[2])
    return dx * dx + dy * dy + dz * dz <= rad * rad


def loft(X, Y, Z, x0, x1, wmax, hmax, zc=0.0, p=2.3, nose=1.0, yc=0.0):
    """Elliptical-section fuselage lofted along x.

    `p` controls the fullness of the section (2 = ellipse); `nose` > 1 makes
    the forward end sharper than the aft end.
    """
    xc = 0.5 * (x0 + x1)
    half = 0.5 * (x1 - x0)
    u_raw = (X - xc) / half
    u = np.clip(u_raw, -1.0, 1.0)
    au = np.abs(u)
    # superellipse profile: 1 at u=0, 0 at |u|=1
    prof = np.clip(1.0 - au ** p, 0.0, 1.0) ** (1.0 / p)
    w = wmax * prof
    h = hmax * prof
    # sharpen the nose (u>0 is forward)
    w = np.where(u > 0, w * (1.0 - 0.45 * u ** 3 * (nose - 1.0)), w)
    h = np.where(u > 0, h * (1.0 - 0.45 * u ** 3 * (nose - 1.0)), h)
    return (np.abs(u_raw) <= 1.0) & (
        ((Y - yc) / np.maximum(w, 1e-6)) ** 2 + ((Z - zc) / np.maximum(h, 1e-6)) ** 2 <= 1.0)


def wing(X, Y, Z, span, chord_root, chord_tip, x_le_root, sweep_deg, z0,
         dihedral_deg=0.0, tc_root=0.12, tc_tip=0.10, min_half=0.0,
         elliptical=False, sweep_te_deg=None):
    """Tapered (or elliptical) lifting surface with an airfoil thickness law.

    The section is a symmetric lens: half-thickness = 0.5*tc*chord*sqrt(1-u^2).
    `sweep_te_deg` (if given) sets the trailing-edge sweep instead of the
    leading edge, which produces the cropped-delta planforms.
    """
    sy_raw = np.abs(Y) / (0.5 * span)
    sy = np.clip(sy_raw, 0.0, 1.0)
    if elliptical:
        chord = chord_root * np.sqrt(np.maximum(0.0, 1.0 - sy ** 2))
    else:
        chord = chord_root + (chord_tip - chord_root) * sy
    if sweep_te_deg is None:
        xle = x_le_root - math.tan(math.radians(sweep_deg)) * np.abs(Y)
    else:
        xte = (x_le_root - chord_root) + math.tan(math.radians(sweep_te_deg)) * np.abs(Y)
        xle = xte + chord
    xmid = xle - 0.5 * chord
    u = (X - xmid) / np.maximum(0.5 * chord, 1e-6)
    tc = tc_root + (tc_tip - tc_root) * sy
    half = 0.5 * tc * chord * np.sqrt(np.maximum(0.0, 1.0 - u ** 2))
    half = np.maximum(half, min_half)
    zc = z0 - math.tan(math.radians(dihedral_deg)) * np.abs(Y)
    return (sy_raw <= 1.0) & (np.abs(u) <= 1.0) & (np.abs(Z - zc) <= half)


def fin(X, Y, Z, y0, height, chord_root, chord_tip, x_le_root, sweep_deg,
        z0, tc=0.06, min_half=0.0):
    """Vertical surface in the x-z plane at lateral station y0."""
    sz_raw = (Z - z0) / height
    sz = np.clip(sz_raw, 0.0, 1.0)
    chord = chord_root + (chord_tip - chord_root) * sz
    xle = x_le_root - math.tan(math.radians(sweep_deg)) * (Z - z0)
    xmid = xle - 0.5 * chord
    u = (X - xmid) / np.maximum(0.5 * chord, 1e-6)
    half = np.maximum(0.5 * tc * chord * np.sqrt(np.maximum(0.0, 1.0 - u ** 2)), min_half)
    return (sz_raw >= 0.0) & (sz_raw <= 1.0) & (np.abs(u) <= 1.0) & (np.abs(Y - y0) <= half)


def cone_x(X, Y, Z, x0, x1, rad, zc=0.0, yc=0.0):
    """Solid cone with base at x0 and tip at x1 (x1 > x0)."""
    t = np.clip((X - x0) / (x1 - x0), 0.0, 1.0)
    r = rad * (1.0 - t)
    return (X >= x0) & (X <= x1) & ((Y - yc) ** 2 + (Z - zc) ** 2 <= np.maximum(r, 1e-6) ** 2)


def disc_x(X, Y, Z, x0, rad, thick, yc=0.0, zc=0.0):
    return (np.abs(X - x0) <= 0.5 * thick) & ((Y - yc) ** 2 + (Z - zc) ** 2 <= rad ** 2)


# ---------------------------------------------------------------------------
# the seven reconstructions
# ---------------------------------------------------------------------------

def build_p38(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    # central gondola
    m |= loft(X, Y, Z, -1.45, 5.30, 0.55, 0.65, 0.10, p=2.4, nose=1.15)
    # cockpit canopy
    m |= ellipsoid(X, Y, Z, (0.55, 0.0, 0.62), (1.05, 0.30, 0.32))
    # twin booms
    for y in (-2.55, 2.55):
        m |= capsule(X, Y, Z, (-5.15, y, -0.10), (4.15, y, -0.10), 0.33)
        # engine nacelle at the front of each boom
        m |= loft(X, Y, Z, 2.85, 5.35, 0.52, 0.52, -0.08, p=2.2, yc=y)
        m |= ellipsoid(X, Y, Z, (5.28, y, -0.08), (0.30, 0.36, 0.36))
        # spinner
        m |= cone_x(X, Y, Z, 5.45, 5.77, 0.28, zc=-0.08, yc=y)
        # tail fin
        m |= fin(X, Y, Z, y, 1.55, 1.20, 0.75, -4.55, 18.0, -0.10, tc=0.07, min_half=v)
    # main wing
    m |= wing(X, Y, Z, 15.85, 2.75, 1.05, 1.72, 5.0, -0.18,
              dihedral_deg=0.0, tc_root=0.16, tc_tip=0.12, min_half=v)
    # tailplane between the booms
    m |= wing(X, Y, Z, 5.20, 1.20, 0.75, -4.55, 6.0, -0.08,
              tc_root=0.09, tc_tip=0.08, min_half=v)
    return m


def build_spitfire(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    m |= loft(X, Y, Z, -4.35, 4.30, 0.42, 0.56, 0.02, p=2.2, nose=1.1)
    m |= ellipsoid(X, Y, Z, (0.35, 0.0, 0.48), (0.95, 0.28, 0.27))
    m |= cone_x(X, Y, Z, 4.28, 4.56, 0.30, zc=0.02)
    m |= wing(X, Y, Z, 11.23, 2.55, 0.55, 1.02, 0.0, -0.32,
              dihedral_deg=6.0, tc_root=0.13, tc_tip=0.09, min_half=v, elliptical=True)
    m |= wing(X, Y, Z, 3.35, 0.90, 0.50, -3.62, 8.0, 0.14,
              tc_root=0.09, tc_tip=0.08, min_half=v)
    m |= fin(X, Y, Z, 0.0, 1.30, 1.00, 0.55, -3.55, 16.0, 0.10, tc=0.07, min_half=v)
    return m


def build_b17(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    m |= loft(X, Y, Z, -11.00, 10.85, 0.66, 1.02, 0.12, p=2.6, nose=1.25)
    # stepped cockpit / chin
    m |= ellipsoid(X, Y, Z, (9.55, 0.0, 0.68), (1.20, 0.55, 0.55))
    m |= wing(X, Y, Z, 31.62, 5.20, 2.05, 4.35, 8.0, -0.28,
              dihedral_deg=4.5, tc_root=0.18, tc_tip=0.10, min_half=v)
    for y in (-7.25, -3.30, 3.30, 7.25):
        m |= loft(X, Y, Z, 0.75, 4.95, 0.62, 0.62, -0.36, p=2.1, yc=y)
        m |= ellipsoid(X, Y, Z, (4.90, y, -0.36), (0.35, 0.55, 0.55))
        m |= cone_x(X, Y, Z, 4.90, 5.25, 0.40, zc=-0.36, yc=y)
    m |= wing(X, Y, Z, 10.70, 2.85, 1.50, -8.35, 10.0, 0.45,
              tc_root=0.10, tc_tip=0.09, min_half=v)
    m |= fin(X, Y, Z, 0.0, 3.05, 2.20, 1.20, -8.95, 22.0, 0.25, tc=0.08, min_half=v)
    return m


def build_mig15(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    m |= loft(X, Y, Z, -5.05, 4.95, 0.52, 0.62, 0.05, p=2.2, nose=1.3)
    m |= ellipsoid(X, Y, Z, (1.15, 0.0, 0.55), (0.95, 0.32, 0.30))
    # intake lip + shock cone
    m |= ellipsoid(X, Y, Z, (4.80, 0.0, 0.05), (0.35, 0.40, 0.40))
    m |= cone_x(X, Y, Z, 4.70, 5.05, 0.28, zc=0.05)
    m |= wing(X, Y, Z, 10.08, 3.10, 1.10, 1.02, 35.0, -0.16,
              dihedral_deg=-2.0, tc_root=0.10, tc_tip=0.08, min_half=v)
    m |= wing(X, Y, Z, 3.90, 1.00, 0.55, -3.30, 30.0, 0.32,
              tc_root=0.08, tc_tip=0.07, min_half=v)
    m |= fin(X, Y, Z, 0.0, 1.75, 1.35, 0.55, -2.75, 45.0, 0.28, tc=0.07, min_half=v)
    return m


def build_f104(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    m |= loft(X, Y, Z, -8.35, 8.30, 0.44, 0.52, 0.05, p=2.0, nose=1.9)
    m |= ellipsoid(X, Y, Z, (4.15, 0.0, 0.43), (1.30, 0.28, 0.26))
    m |= cone_x(X, Y, Z, 8.05, 8.35, 0.16, zc=0.05)
    m |= wing(X, Y, Z, 6.68, 3.95, 1.45, 0.35, 0.0, -0.02,
              dihedral_deg=-10.0, tc_root=0.0336, tc_tip=0.0336, min_half=v)
    # T-tail
    m |= fin(X, Y, Z, 0.0, 1.95, 1.25, 0.60, -6.40, 30.0, 0.02, tc=0.05, min_half=v)
    m |= wing(X, Y, Z, 3.30, 1.05, 0.60, -7.20, 15.0, 1.95,
              tc_root=0.05, tc_tip=0.05, min_half=v)
    # ventral fin
    m |= fin(X, Y, Z, 0.0, 0.55, 1.30, 0.50, -6.85, 35.0, -0.55, tc=0.05, min_half=v)
    return m


def build_f16(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    m |= loft(X, Y, Z, -7.55, 7.50, 0.52, 0.62, 0.05, p=2.4, nose=1.5)
    # bubble canopy
    m |= ellipsoid(X, Y, Z, (3.10, 0.0, 0.58), (1.45, 0.34, 0.34))
    m |= cone_x(X, Y, Z, 7.25, 7.53, 0.20, zc=0.05)
    # ventral intake
    m |= ellipsoid(X, Y, Z, (1.60, 0.0, -0.42), (1.95, 0.40, 0.34))
    # cropped-delta wing: leading edge swept, trailing edge slightly forward
    m |= wing(X, Y, Z, 9.96, 4.55, 1.35, 1.55, 40.0, -0.10,
              dihedral_deg=0.0, tc_root=0.05, tc_tip=0.04, min_half=v,
              sweep_te_deg=15.0)
    # strake / leading-edge root extension
    m |= wing(X, Y, Z, 3.60, 5.20, 3.10, 4.05, 52.0, -0.02,
              tc_root=0.04, tc_tip=0.04, min_half=v)
    m |= wing(X, Y, Z, 5.60, 1.60, 0.70, -5.90, 8.0, 0.05,
              tc_root=0.07, tc_tip=0.06, min_half=v)
    m |= fin(X, Y, Z, 0.0, 1.90, 1.30, 0.55, -5.20, 40.0, 0.18, tc=0.06, min_half=v)
    return m


def build_rq170(X, Y, Z, v):
    m = np.zeros(X.shape, dtype=bool)
    # blended lambda wing
    m |= wing(X, Y, Z, 11.58, 4.10, 0.80, 2.00, 20.0, 0.0,
              dihedral_deg=0.0, tc_root=0.10, tc_tip=0.08, min_half=v,
              sweep_te_deg=12.0)
    # centre body and sensor/intake hump
    m |= ellipsoid(X, Y, Z, (0.15, 0.0, 0.12), (2.15, 1.55, 0.42))
    m |= ellipsoid(X, Y, Z, (0.70, 0.0, 0.36), (1.25, 0.95, 0.28))
    return m


def make_generic(bp):
    """Parametric reconstruction driven only by the published spec + body fields.

    Used for the 93 research-seeded aircraft that have no hand-tuned builder.
    The result is a clean-configuration approximation of the real airframe:
    fuselage loft + tapered wing + tail surfaces + engine installation, all
    sized from published dimensions and class-typical tail volume coefficients.
    Every simplification is recorded in the blueprint's approximations list.
    """
    p = bp["published"]
    body = bp.get("body", {})
    L = float(p["length_m"])
    b = float(p["span_m"])
    S = float(p.get("wingArea_m2") or 0.18 * L * b)
    taper = float(body.get("taper", 0.45) or 0.45)
    sweep = float(body.get("sweep_deg", 0.0) or 0.0)
    dih = float(body.get("dihedral_deg", 0.0) or 0.0)
    zw = float(body.get("z_wing_m", 0.0) or 0.0)
    w = float(body.get("width_m", 0.9) or 0.9)
    hh = float(body.get("height_m", 1.1) or 1.1)
    tail = body.get("tailType", "conventional")
    elay = body.get("engineLayout", "nose_piston")
    cr = 2.0 * S / max(b * (1.0 + taper), 1e-6)
    ct = taper * cr
    mac = S / max(b, 1e-6)
    lt = max(0.45 * L, 1e-3)
    Sh = 0.55 * S * mac / lt if tail != "none" else 0.0
    Sv = 0.045 * S * b / lt
    bh = 0.38 * b
    ch = Sh / max(bh, 1e-6)
    hv = max(0.9, min(0.20 * b, 1.65 * hh))
    cv = Sv / max(hv, 1e-6)
    nac = float(body.get("nacelleSpanFrac", 0.35) or 0.35)

    def fn(X, Y, Z, v):
        m = np.zeros(X.shape, dtype=bool)
        if elay == "flying_wing_buried":
            m |= wing(X, Y, Z, b, cr, ct, 0.08 * L + 0.5 * cr, sweep, zw,
                      dihedral_deg=dih, tc_root=0.11, tc_tip=0.08, min_half=v)
            m |= ellipsoid(X, Y, Z, (0.10 * L, 0.0, 0.10),
                           (0.16 * L, max(0.9, 0.10 * b), max(0.45, 0.32 * hh)))
            return m
        # fuselage + canopy
        m |= loft(X, Y, Z, -0.52 * L, 0.47 * L, 0.5 * w, 0.5 * hh, 0.0, p=2.3, nose=1.4)
        m |= ellipsoid(X, Y, Z, (0.18 * L, 0.0, 0.42 * hh), (0.09 * L, 0.30 * w, 0.28 * hh))
        # main wing
        m |= wing(X, Y, Z, b, cr, ct, 0.05 * L + 0.5 * cr, sweep, zw,
                  dihedral_deg=dih, tc_root=0.13, tc_tip=0.09, min_half=v)
        # tail surfaces
        if tail in ("conventional", "twin_boom", "cruciform"):
            m |= wing(X, Y, Z, bh, ch, 0.55 * ch, -0.44 * L + ch, 8.0, 0.04 * hh,
                      tc_root=0.09, tc_tip=0.08, min_half=v)
        if tail in ("conventional", "twin_boom", "cruciform", "t_tail"):
            m |= fin(X, Y, Z, 0.0, hv, cv, 0.55 * cv, -0.44 * L + cv, 35.0, 0.02,
                     tc=0.07, min_half=v)
        if tail == "t_tail":
            m |= wing(X, Y, Z, bh, ch, 0.55 * ch, -0.44 * L + cv + 0.3 * ch, 8.0, hv,
                      tc_root=0.09, tc_tip=0.08, min_half=v)
        # engines
        if elay == "nose_piston":
            m |= cone_x(X, Y, Z, 0.45 * L, 0.52 * L, 0.24 * min(w, hh))
        elif elay == "wing_piston":
            for sy in (-1.0, 1.0):
                y = sy * nac * 0.5 * b
                m |= loft(X, Y, Z, 0.05 * L, 0.30 * L, 0.30, 0.30, zw - 0.06, p=2.1, yc=y)
                m |= cone_x(X, Y, Z, 0.28 * L, 0.34 * L, 0.22, zc=zw - 0.06, yc=y)
        elif elay == "wing_jet":
            for sy in (-1.0, 1.0):
                y = sy * nac * 0.5 * b
                m |= loft(X, Y, Z, -0.10 * L, 0.22 * L, 0.28, 0.28, zw - 0.10, p=2.1, yc=y)
        elif elay == "twin_boom_piston":
            for sy in (-1.0, 1.0):
                y = sy * min(0.16 * b, 2.6)
                m |= capsule(X, Y, Z, (-0.45 * L, y, -0.05), (0.30 * L, y, -0.05), 0.20)
                m |= loft(X, Y, Z, 0.18 * L, 0.36 * L, 0.28, 0.28, -0.05, p=2.1, yc=y)
                m |= cone_x(X, Y, Z, 0.34 * L, 0.40 * L, 0.20, zc=-0.05, yc=y)
                m |= fin(X, Y, Z, y, 0.75 * hv, 0.8 * cv, 0.5 * cv, -0.42 * L + cv,
                         18.0, -0.05, tc=0.07, min_half=v)
        elif elay == "fuselage_jet":
            m |= ellipsoid(X, Y, Z, (0.44 * L, 0.0, 0.0),
                           (0.30, 0.36 * w + 0.05, 0.36 * hh + 0.05))
            m |= disc_x(X, Y, Z, -0.50 * L, 0.16 * min(w, hh), 0.12)
        return m

    return fn


BUILDERS = {
    "p38": (build_p38, 240),
    "spitfire": (build_spitfire, 240),
    "b17": (build_b17, 240),
    "mig15": (build_mig15, 250),
    "f104": (build_f104, 320),
    "f16": (build_f16, 285),
    "rq170": (build_rq170, 260),
}


# ---------------------------------------------------------------------------
# grid -> mesh
# ---------------------------------------------------------------------------

def occupancy(bp, res):
    p = bp["published"]
    L, b, h = p["length_m"], p["span_m"], p["height_m"]
    pad = 1.06
    # Height is the published parked height; the clean mesh is shorter, so use
    # it only as the grid allowance, not as a target.
    padx, pady, padz = 1.18, 1.12, 1.35
    x0, x1 = -0.5 * L * padx, 0.5 * L * padx
    y0, y1 = -0.5 * b * pady, 0.5 * b * pady
    z0, z1 = -0.5 * h * padz, 0.5 * h * padz
    vox = max(x1 - x0, y1 - y0, z1 - z0) / res
    nx = int(math.ceil((x1 - x0) / vox)) + 1
    ny = int(math.ceil((y1 - y0) / vox)) + 1
    nz = int(math.ceil((z1 - z0) / vox)) + 1
    xs = np.linspace(0.5 * (x0 + x1) - 0.5 * (nx - 1) * vox,
                     0.5 * (x0 + x1) + 0.5 * (nx - 1) * vox, nx, dtype=np.float32)
    ys = np.linspace(0.5 * (y0 + y1) - 0.5 * (ny - 1) * vox,
                     0.5 * (y0 + y1) + 0.5 * (ny - 1) * vox, ny, dtype=np.float32)
    zs = np.linspace(0.5 * (z0 + z1) - 0.5 * (nz - 1) * vox,
                     0.5 * (z0 + z1) + 0.5 * (nz - 1) * vox, nz, dtype=np.float32)
    X, Y, Z = np.meshgrid(xs, ys, zs, indexing="ij")
    min_half = 1.25 * vox
    key = bp["mesh"]
    fn = make_generic(bp) if key == "generic" else BUILDERS[key][0]
    m = fn(X, Y, Z, min_half)
    return m, (float(xs[0]), float(ys[0]), float(zs[0])), vox


def mesh_from_occ(occ, origin, vox):
    # exact Euclidean distance to the boundary, in voxels, positive inside
    pad = 1
    o = np.pad(occ, pad, mode="constant", constant_values=False)
    d_out = distance_transform_edt(~o)
    d_in = distance_transform_edt(o)
    sdf = (d_in - d_out)[tuple(slice(pad, -pad) for _ in range(3))]
    verts, faces, _n, _v = measure.marching_cubes(sdf, level=0.0, spacing=(vox, vox, vox))
    verts = verts + np.asarray(origin, dtype=np.float64) - 0.5 * vox
    return verts, faces


def close_boundary_loops(m, max_rounds=8):
    """Fan-triangulate every open boundary loop (marching-cubes clip or
    decimation hole larger than fill_holes' tri/quad cases)."""
    import collections
    import numpy as np
    import trimesh
    for _ in range(max_rounds):
        ec = collections.Counter(tuple(sorted((int(a), int(b)))) for a, b in m.edges)
        bnd = [e for e, c in ec.items() if c == 1]
        if not bnd:
            return m
        # chain boundary edges into loops (each clean boundary vertex touches 2)
        adj = collections.defaultdict(list)
        for a, b in bnd:
            adj[a].append(b); adj[b].append(a)
        seen_e = set(); loops = []
        for a, b in bnd:
            if (a, b) in seen_e:
                continue
            loop = [a, b]; seen_e.add((a, b)); seen_e.add((b, a))
            while True:
                nxt = [v for v in adj[loop[-1]]
                       if (loop[-1], v) not in seen_e and (v, loop[-1]) not in seen_e]
                if not nxt:
                    break
                v = nxt[0]
                seen_e.add((loop[-1], v)); seen_e.add((v, loop[-1]))
                loop.append(v)
            if len(loop) >= 4 and loop[-1] == loop[0]:
                loops.append(loop[:-1])
        if not loops:
            break
        extra_v = []; extra_f = []
        base = len(m.vertices)
        for loop in loops:
            pts = m.vertices[loop]
            c = pts.mean(axis=0)
            ci = base + len(extra_v)
            extra_v.append(c)
            for i in range(len(loop)):
                extra_f.append([loop[i], loop[(i + 1) % len(loop)], ci])
        m = trimesh.Trimesh(
            vertices=np.vstack([m.vertices, np.asarray(extra_v, dtype=m.vertices.dtype)]),
            faces=np.vstack([m.faces, np.asarray(extra_f, dtype=np.int64)]),
            process=False)
        m.merge_vertices(); m.remove_unreferenced_vertices()
        trimesh.repair.fix_normals(m)
    return m


def _closure(adj, loop):
    """Return the vertex that closes the walk (loop[-1] -> loop[0]) or None."""
    return loop[0] if loop[0] in adj.get(loop[-1], ()) else None


def clean_mesh(verts, faces, target=TARGET_FACES):
    import trimesh
    m = trimesh.Trimesh(vertices=verts, faces=faces, process=True)
    m.merge_vertices()
    if len(m.faces) > target:
        try:
            m = m.simplify_quadric_decimation(face_count=target)
        except Exception as exc:  # noqa: BLE001
            print(f"  decimation unavailable ({exc}); keeping {len(m.faces)} faces")
    m.update_faces(m.nondegenerate_faces())
    m.update_faces(m.unique_faces())
    m.remove_unreferenced_vertices()
    trimesh.repair.fix_normals(m)
    m = close_boundary_loops(m)
    trimesh.repair.fix_normals(m)
    return m


# ---------------------------------------------------------------------------
# rendering
# ---------------------------------------------------------------------------

def _load_mpl():
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    return plt


def draw_views(mesh, bp, out_png):
    plt = _load_mpl()
    from matplotlib.patches import Rectangle
    v = mesh.vertices
    f = mesh.faces
    # silhouette rasters from the mesh triangles (z-buffer free: fill each
    # triangle projected orthographically into its view plane)
    p = bp["published"]
    L, b, h = p["length_m"], p["span_m"], p["height_m"]
    ext = dict(top=(-L / 2, L / 2, -b / 2, b / 2),
               side=(-L / 2, L / 2, v[:, 2].min(), v[:, 2].max()),
               front=(-b / 2, b / 2, v[:, 2].min(), v[:, 2].max()))
    fig, axes = plt.subplots(2, 2, figsize=(15, 11), dpi=130)
    ax_top, ax_side, ax_front, ax_note = axes.ravel()

    def silhouette(ax, uidx, vidx, xlim, ylim, title, xlabel, ylabel, color):
        from matplotlib.collections import PolyCollection
        polys = [[(v[a, uidx], v[a, vidx]), (v[b2, uidx], v[b2, vidx]),
                  (v[c, uidx], v[c, vidx])] for a, b2, c in f]
        ax.add_collection(PolyCollection(polys, facecolors=color, edgecolors="none", alpha=0.95))
        ax.set_xlim(*xlim); ax.set_ylim(*ylim); ax.set_aspect("equal")
        ax.set_title(title, fontsize=12, weight="bold")
        ax.set_xlabel(xlabel); ax.set_ylabel(ylabel)
        ax.grid(True, ls=":", lw=0.5, alpha=0.6)
        ax.add_patch(Rectangle((xlim[0], ylim[0]), xlim[1] - xlim[0], ylim[1] - ylim[0],
                               fill=False, ec="0.7", lw=0.8))

    silhouette(ax_top, 1, 0, (-b / 2, b / 2), (-L / 2, L / 2),
               "Plan view", "y (m, +starboard)", "x (m, +forward)", "#3a6ea5")
    silhouette(ax_side, 0, 2, ext["side"][0:2], ext["side"][2:4],
               "Side view", "x (m, +forward)", "z (m, +up)", "#6b8e6b")
    silhouette(ax_front, 1, 2, ext["front"][0:2], ext["front"][2:4],
               "Front view", "y (m, +starboard)", "z (m, +up)", "#a5744a")

    # dimension annotations on the plan view (above the nose, clear of the x label)
    ax_top.set_ylim(-L / 2 * 1.05, L / 2 * 1.14)
    ax_top.annotate("", xy=(-b / 2, L / 2 * 1.05), xytext=(b / 2, L / 2 * 1.05),
                    arrowprops=dict(arrowstyle="<->", color="k", lw=1.1))
    ax_top.text(0, L / 2 * 1.07, f"span {b:.2f} m  ·  length {L:.2f} m", ha="center", va="bottom", fontsize=9)
    ax_side.annotate("", xy=(L / 2 * 1.02, ext["side"][2]), xytext=(L / 2 * 1.02, ext["side"][3]),
                     arrowprops=dict(arrowstyle="<->", color="k", lw=1.1))
    ax_side.text(L / 2 * 1.04, 0.5 * (ext["side"][2] + ext["side"][3]),
                 f"clean height\n{ext['side'][3] - ext['side'][2]:.2f} m", fontsize=8,
                 ha="left", va="center", rotation=90)

    ax_note.axis("off")
    txt = [f"{bp['name']}  ({bp['year']}, {bp['origin']})", "",
           bp["role"], "",
           f"presented height (parked, published) : {h:.2f} m",
           f"mesh bounding box                   : {L:.2f} x {b:.2f} x "
           f"{ext['side'][3] - ext['side'][2]:.2f} m",
           f"triangles                           : {len(f):,}",
           f"watertight                          : {mesh.is_watertight}",
           "", "Reconstruction from published dimensions;",
           "approximations are listed in the JSON spec", "and in the blueprint report.",
           "", "Sources:"]
    for s in bp["sources"][:4]:
        txt.append("  - " + s["title"][:78])
    ax_note.text(0.0, 1.0, "\n".join(txt), va="top", ha="left", fontsize=8.6, family="DejaVu Sans")
    fig.suptitle(f"Three-view drawing — {bp['short']}", fontsize=15, weight="bold")
    fig.tight_layout(rect=(0, 0, 1, 0.96))
    fig.savefig(out_png, facecolor="white")
    plt.close(fig)


def draw_render(mesh, bp, out_png):
    plt = _load_mpl()
    from matplotlib.collections import PolyCollection
    v = mesh.vertices.copy()
    f = mesh.faces
    c = v.mean(axis=0)
    v = v - c
    az, el = math.radians(35), math.radians(22)
    # camera basis
    fwd = np.array([math.cos(el) * math.cos(az), -math.cos(el) * math.sin(az), -math.sin(el)])
    right = np.array([math.sin(az), math.cos(az), 0.0])
    up = np.cross(right, fwd)
    P = np.stack([v @ right, v @ up, v @ fwd], axis=1)
    depth = P[:, 2]
    tri2 = P[f][:, :, :2]
    vn = mesh.vertex_normals
    n = vn[f].mean(axis=1)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    L1 = np.array([-0.40, -0.50, 0.77]); L1 /= np.linalg.norm(L1)
    L2 = np.array([0.65, 0.20, 0.35]); L2 /= np.linalg.norm(L2)
    shade = 0.42 + 0.58 * np.clip(n @ L1, 0.0, 1.0) + 0.16 * np.clip(n @ L2, 0.0, 1.0)
    base = np.array([0.72, 0.75, 0.79])
    cols = np.clip(shade[:, None] * base[None, :], 0, 1)
    order = np.argsort(depth[f].mean(axis=1))
    fig, ax = plt.subplots(figsize=(10, 7), dpi=150)
    ax.add_collection(PolyCollection(tri2[order], facecolors=cols[order],
                                     edgecolors="none", antialiased=False))
    ax.autoscale(); ax.set_aspect("equal"); ax.axis("off")
    ax.set_title(f"{bp['short']} — parametric reconstruction", fontsize=13, weight="bold")
    fig.tight_layout()
    fig.savefig(out_png, facecolor="#eef1f5")
    plt.close(fig)


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--no-render", action="store_true")
    ap.add_argument("--res", type=int, default=0, help="override grid resolution")
    args = ap.parse_args()
    only = {s.strip() for s in args.only.split(",") if s.strip()}
    catalog = []
    for bp in BLUEPRINTS:
        if only and bp["id"] not in only:
            continue
        t0 = time.time()
        outdir = ROOT / bp["id"]
        outdir.mkdir(parents=True, exist_ok=True)
        res = args.res or (220 if bp["mesh"] == "generic" else BUILDERS[bp["mesh"]][1])
        print(f"[{bp['id']}] grid {res}^3 ...", flush=True)
        occ, origin, vox = occupancy(bp, res)
        if not occ.any():
            raise RuntimeError(f"{bp['id']}: empty occupancy")
        verts, faces = mesh_from_occ(occ, origin, vox)
        mesh = clean_mesh(verts, faces)
        # recentre on the bounding-box centre so the RCS rotation is about the body centre
        mesh.apply_translation(-mesh.bounds.mean(axis=0))
        stl = outdir / "model.stl"
        mesh.export(stl)
        # A lighter copy for the FEM solver: the boundary/far-field setup cost
        # scales with the surface triangle count, while ka~10 does not need
        # 26k facets.  Kept watertight by construction, verified below.
        # Hertzon only imports closed shells: quadric decimation can leave
        # small holes (measured: 9 of 100 aircraft had 11-21 boundary edges).
        # Fill holes; if any hole is too large to fill, retry decimation at a
        # coarser target (up to no decimation) before refusing to ship.
        import trimesh
        # Hertzon only imports closed shells.  Three measured failure modes:
        # (a) the raw marching-cubes surface can be clipped open (mq25: 46
        #     boundary edges); (b) quadric decimation opens 11-21-edge holes
        #     (9 of 100 aircraft); (c) a binary STL stores float32 vertices,
        #     and vertex pairs ~1e-8 apart in float64 stop merging on reload,
        #     re-opening shells that were watertight in memory.  Order the
        #     fixes accordingly: close loops, quantize, decimate, close again.
        base = clean_mesh(verts, faces, target=10 ** 9)
        base.vertices = base.vertices.astype(np.float32).astype(np.float64)
        base.merge_vertices()
        trimesh.repair.fix_normals(base)
        rcs_mesh = None
        # Hertzon's CAD importer rejects any STL above 40 000 triangles
        # ("more than 40000 are too many for a CAD solid"), so the ladder
        # ends at a 38 000-triangle rung; the undecimated rung only applies
        # when the raw surface is already under the cap.
        RCS_TRI_CAP = 40000
        for rcs_target in (9000, 11000, 13000, 17000, 38000, 0):
            if rcs_target == 0 and len(base.faces) > RCS_TRI_CAP:
                print(f"  [{bp['id']}] undecimated mesh ({len(base.faces)} faces) exceeds the solver's 40000-triangle CAD cap; skipping")
                continue
            cand = base.copy()
            if rcs_target and len(cand.faces) > rcs_target:
                try:
                    cand = cand.simplify_quadric_decimation(face_count=rcs_target)
                except Exception as exc:  # noqa: BLE001
                    print(f"  [{bp['id']}] decimation to {rcs_target} unavailable ({exc}); keeping {len(cand.faces)} faces")
                cand.update_faces(cand.nondegenerate_faces())
                cand.update_faces(cand.unique_faces())
                cand.remove_unreferenced_vertices()
                cand.vertices = cand.vertices.astype(np.float32).astype(np.float64)
                # Merge at a tolerance COARSER than the float32 ULP at aircraft
                # scale (~2.4e-6 m at 10 m): pairs within 1e-5 collapse to one
                # vertex, so the float32 round trip cannot re-split them.
                cand.merge_vertices(digits_vertex=5)
            trimesh.repair.fix_normals(cand)
            if not cand.is_watertight:
                trimesh.repair.fill_holes(cand)
                cand.remove_unreferenced_vertices()
                cand.vertices = cand.vertices.astype(np.float32).astype(np.float64)
                cand.merge_vertices()
            if not cand.is_watertight:
                cand = close_boundary_loops(cand)
                cand.vertices = cand.vertices.astype(np.float32).astype(np.float64)
                cand.merge_vertices()
            if not cand.is_watertight:
                continue
            # Only the exported FILE is the deliverable: verify the float32
            # round trip (translate + write + reload) before accepting a rung.
            cand.apply_translation(-cand.bounds.mean(axis=0))
            tmp_stl = outdir / "model_rcs.tmp.stl"
            cand.export(tmp_stl)
            reloaded = trimesh.load(tmp_stl)
            # File-level closure fallback: if the round trip re-opened the
            # shell, first snap-merge the reloaded vertices onto a 1e-5 grid
            # (collapses the f32-split pairs deterministically; grid values
            # are f32-stable so the re-export cannot re-split), then
            # fan-triangulate any remaining boundary loops and re-export.
            # Up to 3 rounds.  Degenerate faces are NOT removed here: in a
            # closed shell every edge is shared twice, so removing one opens
            # the shell again.
            for _round in range(3):
                if reloaded.is_watertight:
                    break
                reloaded.vertices = np.round(reloaded.vertices, 5).astype(np.float32).astype(np.float64)
                reloaded.merge_vertices(digits_vertex=5)
                reloaded.remove_unreferenced_vertices()
                trimesh.repair.fix_normals(reloaded)
                reloaded = close_boundary_loops(reloaded)
                trimesh.repair.fix_normals(reloaded)
                reloaded.export(tmp_stl)
                reloaded = trimesh.load(tmp_stl)
            if reloaded.is_watertight:
                tmp_stl.replace(outdir / "model_rcs.stl")
                rcs_mesh = reloaded
                if rcs_target != 9000:
                    print(f"  [{bp['id']}] rcs mesh watertight after round trip at target {rcs_target or 'none'} ({len(reloaded.faces)} faces)")
                break
            print(f"  [{bp['id']}] target {rcs_target or 'none'}: watertight in memory but open after STL round trip; trying next target")
        if rcs_mesh is None:
            # Every decimation rung failed: quadric decimation pinches thin
            # features into non-manifold edges (measured on ju88a4: 12 edges
            # shared by 3+ faces) that no hole filling repairs, and the
            # undecimated surface exceeds the solver's 40k CAD cap.  Re-extract
            # the surface on a coarser grid instead: marching cubes on an
            # occupancy grid is watertight by construction, the face count
            # scales with res^2, and at grid>=150 the voxels (~7-9 cm) are
            # still far below the 3 cm wavelength at 10 GHz-equivalent ka.
            for rcs_res in (190, 170, 150):
                occ2, origin2, vox2 = occupancy(bp, rcs_res)
                if not occ2.any():
                    continue
                verts2, faces2 = mesh_from_occ(occ2, origin2, vox2)
                cand = trimesh.Trimesh(vertices=verts2, faces=faces2, process=True)
                cand.merge_vertices()
                cand.vertices = cand.vertices.astype(np.float32).astype(np.float64)
                cand.merge_vertices()
                trimesh.repair.fix_normals(cand)
                if not cand.is_watertight:
                    trimesh.repair.fill_holes(cand)
                    cand.remove_unreferenced_vertices()
                    cand.vertices = cand.vertices.astype(np.float32).astype(np.float64)
                    cand.merge_vertices()
                if not cand.is_watertight:
                    cand = close_boundary_loops(cand)
                    cand.vertices = cand.vertices.astype(np.float32).astype(np.float64)
                    cand.merge_vertices()
                if not cand.is_watertight or len(cand.faces) > RCS_TRI_CAP:
                    print(f"  [{bp['id']}] grid {rcs_res}^3: {len(cand.faces)} faces, watertight={cand.is_watertight}; trying coarser grid")
                    continue
                cand.apply_translation(-cand.bounds.mean(axis=0))
                tmp_stl = outdir / "model_rcs.tmp.stl"
                cand.export(tmp_stl)
                reloaded = trimesh.load(tmp_stl)
                if reloaded.is_watertight:
                    tmp_stl.replace(outdir / "model_rcs.stl")
                    rcs_mesh = reloaded
                    print(f"  [{bp['id']}] rcs mesh re-extracted at grid {rcs_res}^3 ({len(reloaded.faces)} faces, under the 40k CAD cap)")
                    break
                print(f"  [{bp['id']}] grid {rcs_res}^3: re-extraction open after round trip; trying coarser grid")
        if rcs_mesh is None:
            raise RuntimeError(f"{bp['id']}: model_rcs.stl watertight at no decimation target; refusing to ship an open shell")
        bb = mesh.extents
        spec = dict(bp)
        spec["mesh_stats"] = dict(
            file="model.stl", triangles=int(len(mesh.faces)), vertices=int(len(mesh.vertices)),
            watertight=bool(mesh.is_watertight), winding_consistent=bool(mesh.is_winding_consistent),
            volume_m3=round(float(mesh.volume), 4),
            surface_area_m2=round(float(mesh.area), 3),
            bbox_m=[round(float(x), 3) for x in bb],
            grid=[res, res, res], voxel_m=round(float(vox), 4),
            thin_surface_padding_m=round(float(2.5 * vox), 4),
            rcs_file="model_rcs.stl",
            rcs_triangles=int(len(rcs_mesh.faces)),
            rcs_watertight=bool(rcs_mesh.is_watertight),
            note=("Clean configuration. Landing gear, propellers/rotors, pylons, stores, "
                  "antennas and most excrescences are omitted; surfaces thinner than about "
                  "2.5 voxels are locally thickened so the STL stays resolvable."),
        )
        (outdir / "spec.json").write_text(json.dumps(spec, indent=1), encoding="utf-8")
        if not args.no_render:
            draw_views(mesh, bp, outdir / "drawing.png")
            draw_render(mesh, bp, outdir / "render.png")
        catalog.append(spec)
        print(f"[{bp['id']}] {len(mesh.faces)} tris, bbox "
              f"{bb[0]:.2f}x{bb[1]:.2f}x{bb[2]:.2f} m, watertight={mesh.is_watertight}, "
              f"{time.time() - t0:.1f} s", flush=True)
    # merge with any previously built entries
    cat_path = ROOT / "catalog.json"
    existing = {}
    if cat_path.exists():
        try:
            for e in json.loads(cat_path.read_text(encoding="utf-8")):
                existing[e["id"]] = e
        except Exception:  # noqa: BLE001
            existing = {}
    for e in catalog:
        existing[e["id"]] = e
    merged = [existing[b["id"]] for b in BLUEPRINTS if b["id"] in existing]
    cat_path.write_text(json.dumps(merged, indent=1), encoding="utf-8")
    print(f"catalog: {cat_path} ({len(merged)} entries)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
