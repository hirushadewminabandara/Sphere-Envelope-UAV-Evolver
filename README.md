# Sphere-Envelope UAV Evolver v5

[![MATLAB](https://img.shields.io/badge/MATLAB-R2026b%2B-orange.svg)](https://www.mathworks.com/products/matlab.html)
[![Node.js](https://img.shields.io/badge/Node.js-%E2%89%A518-green.svg)](https://nodejs.org/)
[![Three.js](https://img.shields.io/badge/Three.js-r170-black.svg)](https://threejs.org/)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](#license)

An end-to-end evolutionary design system that synthesizes, sizes, and optimizes unmanned aerial vehicle (UAV) geometries from high-level mission requirements. 

Supports two vehicle physics models:
1. **Long-Endurance Fixed-Wing UAV** (conventional layout with twin under-wing turbocharged piston powerplants, high-aspect-ratio composite wing, tailored empennage, control surfaces, and internal volume constraints, seedable with real-world MALE/HALE reference aircraft).
2. **Helium-Buoyant Airship** (ellipsoidal envelope with perimeter electric thruster ring, hoop-stress gauge sizing, and battery energy station-keeping).

All evolutionary computation, aerodynamic analysis, physics simulations, and graphics rendering run natively in **MATLAB**, interfaced via an asynchronous local file bridge to a modern **HTML5 / WebGL (Three.js)** live dashboard.

---

![Maritime Patrol UAV UI Live Run](demo/maritime_patrol/ui_live_run.png)

---

## Current verification status (9 December 2026 — gate v1 submitted)

| Area | Last verified result |
|:---|:---|
| Phase 2 gate v1 | **SUBMITTED** — `audit/report_fix.md` / `report_fix.json`; RQ2 verdict: methodological finding, not a stealthy-geometry claim |
| Surrogate acceptance gate | Applied: 5 of 7 aspects ship a declared analytic fallback; 60°/90° ship the ridge (LOOCV R² 0.944 / 0.967, RMSE 6.5 / 9.8 dB) |
| Surrogate regression | `test_rcs_fit`: PASS (gate contract incl. NaN shipped scores + disclosure fields for fallback aspects) |
| Deception index | `audit/surrogate_deception_index.csv`: ungated winner +50.7 dB phantom (the gate's proof of value); gated winners −2.6/−6.8/+14.9 dB; P-38/Spitfire/B-17 references ~−110 dB (surrogate inapplicable outside the DoE regime) |
| Trio re-run (corrected knobs) | 15/15 solved, 0 failed, ~50 min; **0/15 converged** — hardware wall: pass 2 needs ~11.1 GB vs ~7.7 GB available on 16 GB machines |
| EA runs | Gated v2 winner direct-Hertzon [5.68, 4.64, 14.91] dBsm at 0/45/90°; first converged EA validations in project history (0°, 90°) |
| Baseline comparison | 9 material changes (>1 dB, all trio aircraft), 26 noise; scope PARTIAL for rows without a committed old-mesh counterpart (`blueprints/baseline_changes_report.json`) |
| MATLAB EA and exports | `test_uav`: PASS |
| Node bridge | `test-bridge`: PASS |
| Hertzon sphere tutorial | PASS: converged in 3 adaptive passes; final monostatic RCS 0.0443408 m² at 1 GHz |
| A2 supersession | All Evidence Package §4 P-38/Spitfire/B-17 values were pass-1 estimates (MaxRefinement tet-cap bug); superseded by the corrected-knob trio — dated note in `audit/changes.md` C-17 |
| Phase 3 | Not started — hard stop until the reviewer approves `audit/report_fix.*`; proposal: `research/surrogate_hardening_plan.md` |

The fixed-wing maritime showcase below is a completed surrogate-model demonstration, not an experimental flight qualification. The historical blueprint RCS values are non-converged full-wave estimates, and the shipped RCS surrogate carries a declared analytic fallback at 5 of 7 aspects with variance-relative accuracy even where it ships. Read the caveats in the RCS and historical-blueprint sections, the deception index, and the gate report before using any RCS number.

---

## Flagship Showcase: High-Altitude Maritime Patrol UAV

The flagship benchmark optimizes an ultra-long-range, high-altitude maritime patrol mission using the **Fixed-Wing Vehicle Model** seeded with four operational reference UAVs (**RQ-4B Global Hawk**, **TB-001 Twin-tailed Scorpion**, **CH-5 Rainbow**, and **Wing Loong II**).

### Evolved Design Overview (`demo/maritime_patrol/`)

The evolutionary algorithm converged in 1,000 generations (population: 100, seed: 42, runtime: ~68.6 s) to an optimal twin-engine configuration that **fully satisfies all mission requirements and feasibility constraints** with a final fitness penalty of **0.0263**.

| Mission Parameter | Target Requirement | Evolved UAV Achievement | Compliance |
|:---|:---:|:---:|:---:|
| **Operating Ceiling** | 15,240 m (50,000 ft) | **15,245 m** | Met |
| **Ferry Range** | 15,000 km | **15,001 km** | Met |
| **Max Cruise Speed (@ Ceiling)** | 102.9 m/s (200 kn) | **118.1 m/s (230 kn)** | Met |
| **Payload Capacity** | 500 kg (Radar / EO / AIS) | **501.9 kg** | Met |
| **Flight Endurance** | 30.0 h | **42.98 h** | Met (+43% margin) |
| **Thrust-to-Weight Ratio** | $\ge 0.20$ | **0.215** | Validated |
| **Max Gross Takeoff Mass (MTOW)** | $\le 8,000$ kg | **2,101.6 kg** | -73.7% lighter than cap |
| **Static Stability Margin** | $\ge 0.05$ MAC | **0.0767 MAC** | Positive static stability |
| **Engine-Out Fin Volume ($V_V$)** | $\ge 0.0125$ | **0.0200** | Directional control guaranteed |
| **Internal Volume Packaging** | $\le 100\%$ | **99.99%** | Fuel & payload fully enclosed |

---

### Aerodynamic & Structural Breakdown

```
========================================================================================
EVOLVED MARITIME PATROL UAV GEOMETRY & SYSTEM SPECIFICATION
========================================================================================
Fuselage Dimensions      : Length = 8.24 m (2a), Width = 1.17 m (2b), Height = 0.78 m (2c)
Fuselage Skin            : 0.615 mm carbon composite (t_min structural gauge = 0.600 mm)
Wing Configuration       : High-wing, Span = 23.24 m, Area = 18.01 m², Aspect Ratio = 30.0
Lift-to-Drag Ratio (L/D) : 29.53 (clean cruise polar)
Propulsion System        : 2 x 73.98 kW (99.2 hp) turbocharged piston engines
Nacelle Placement        : Under-wing stations at +/-1.56 m (13.4% semi-span)
Turbocharger Altitude    : 13,638 m critical manifold pressure altitude
Fuel Fraction            : 39.83% (Fuel Mass = 837.1 kg; 10% reserve protected)
Mass Breakdown           : Structural Empty = 764.5 kg, Fuel = 837.1 kg, Payload = 500.0 kg
Empennage Dimensions     : Horizontal Tail Area = 1.47 m² (V_H = 0.460), Fin Area = 1.83 m²
Control Surfaces         : Ailerons (2x 0.62 m²), Flaps (2x 1.51 m²), Elevators (2x 0.23 m²), Rudder (0.58 m²)
========================================================================================
```

---

## Visual Gallery (`demo/maritime_patrol/`)

### Interactive 3D WebGL Dashboard & Rear Perspective
| WebGL Best Design View | 3D Empennage & Engine Nacelles View |
|:---:|:---:|
| ![UI Best Design](demo/maritime_patrol/ui_best_design.png) | ![UI 3D Rear](demo/maritime_patrol/ui_3d_rear.png) |

### Real-World Seed Benchmark & Performance Verification
| Reference Aircraft Seeding Report | Target vs. Achieved Capabilities |
|:---:|:---:|
| ![Seed Report](demo/maritime_patrol/ui_seed_report.png) | ![Performance Comparison](demo/maritime_patrol/performance.png) |

### Convergence & Population Diversity
| Fitness Convergence (1,000 Generations) | Population Diversity Index |
|:---:|:---:|
| ![Convergence Curve](demo/maritime_patrol/convergence.png) | ![Diversity Curve](demo/maritime_patrol/diversity.png) |

### Complete MATLAB 3-View & Orthographic Projection
![MATLAB CAD Rendering](demo/maritime_patrol/best_design.png)

---

## System Architecture

The architecture enforces a strict separation of concerns: heavy numerical computation, matrix evaluations, and physics modeling remain exclusively in MATLAB, while user interaction and 3D visualization occur in the browser.

```mermaid
flowchart LR
    subgraph UI ["Client Layer (web/)"]
        direction TB
        Browser["Modern Browser<br/>(WebGL / Canvas)"]
        Three["Three.js 3D Viewer<br/>(viewer3d.js)"]
        Charts["Telemetry Charts<br/>(charts.js)"]
    end

    subgraph Server ["Bridge Layer (server/)"]
        direction TB
        Node["Node.js Server<br/>(server.js)"]
        SSE["Server-Sent Events<br/>& HTTP REST API"]
        FileQueue["Per-Run File Protocol<br/>(runs/r<id>/)"]
    end

    subgraph Compute ["Simulation Engine (matlab/)"]
        direction TB
        Batch["MATLAB Headless<br/>(-batch uav_bridge_run)"]
        EA["Genetic Operators<br/>(SBX, Tournament, Elitism)"]
        Aero["Physics & Aerodynamics<br/>(uav_perf_*.m)"]
        Export["Renderers & Reporters<br/>(uav_export_results.m)"]
    end

    Browser <--> SSE
    Three <--> Browser
    Charts <--> Browser
    SSE <--> Node
    Node <--> FileQueue
    FileQueue <--> Batch
    Batch --> EA --> Aero --> Export --> FileQueue
```

### File-Based Bridge Protocol

Every run creates a sandbox folder under `runs/r<timestamp>-<hash>/`:

| File | Direction | Role & Description |
|:---|:---:|:---|
| `job.json` | Server $\to$ MATLAB | Immutable run specification containing EA settings, selected vehicle model, mission goals, weights, and gene bounds. |
| `control.json` | Server $\to$ MATLAB | Runtime control state polling: `{"command": "run" \| "pause" \| "stop"}`. |
| `progress.jsonl` | MATLAB $\to$ Server | **Append-only streaming log**: one JSON line emitted per generation with fitness stats, decoded best geometry, and performance metrics. |
| `state.json` | MATLAB $\to$ Server | Real-time status update, current generation index, and 500 ms heartbeat. |
| `checkpoint.mat` | MATLAB | Complete workspace checkpoint (population matrix, RNG twister state) saved every $K$ generations for zero-loss resumption. |
| `result.json` & `.mat` | MATLAB $\to$ Server | Final dataset including best genome, convergence, seed performance/RCS comparisons, final RCS validation, and constraint checks. |
| `rcs_surrogate.mat` | MATLAB (offline) | Compact ridge-residual RCS surrogate built from the Hertzon DoE; loaded read-only by EA runs. Stores training and leave-one-geometry-out metrics. |
| `rcs_doe.csv` | MATLAB (offline) | Human-readable DoE table: sample index and Hertzon RCS per aspect. |
| Report & Images | MATLAB | Automated generation of `report.html`, `best_design.png`, `convergence.png`, `performance.png`, `diversity.png`, `rcs.png`, and `rcs_heatmap.png`. |
| `report.pdf` | Node/Chromium | Generated on demand from MATLAB's self-contained HTML report; no physics is computed by the browser. |

### Why a file-based bridge (and not the MATLAB Engine API)

Three options were considered:

| Option | Why not chosen |
|:---|:---|
| MATLAB Engine for Python (`matlab.engine`) | Adds a second runtime and a pinned MATLAB/Python version pair to the Node server; the engine is synchronous and an engine crash takes the web session with it. |
| MATLAB Production Server / MATLAB Web App Server | Requires a separate licensed server product; overkill for a single-user local tool. |
| **Per-run file protocol + SSE (chosen)** | MATLAB runs as an ordinary `matlab -batch` process with no extra dependency. The run folder is the complete state, so a crash is inspectable, a run is resumable from `checkpoint.mat`, and the browser only needs HTTP. |

The trade-off is a small latency: the server polls `state.json`/`progress.jsonl`
(~200 ms) and pushes new lines to the browser over Server-Sent Events, so the
UI still updates once per generation without the browser ever calling MATLAB.
All numbers in the UI are produced by MATLAB; the browser only sends the
`job.json` config and renders what MATLAB writes back.

---

## Quick Start

### Prerequisites
- **MATLAB** R2022b or later (Base MATLAB only; **no toolboxes required**).
- **Node.js** $\ge 18$ (LTS recommended).
- Modern web browser with WebGL support (Chrome, Edge, Firefox, Safari).

### One-Click Launch (Windows)
```cmd
start.cmd
```
*Automatically installs local npm dependencies (`three.js`), detects your MATLAB installation, starts the Node bridge on `http://localhost:8080`, and opens your default browser.*

### Manual Startup
```bash
# 1. Install server dependencies
cd server
npm install

# 2. Launch the local bridge
node server.js
# Access the UI at http://localhost:8080
```

### Environment Overrides
- Explicit MATLAB binary: `set MATLAB_EXE=C:\Program Files\MATLAB\R2026b\bin\matlab.exe`
- Alternate Port: `set PORT=9000`

### Headless Execution (No Browser)
Run directly inside MATLAB without launching the web server:
```matlab
addpath('matlab');
cfg = uav_config();
% To run the maritime patrol mission:
cfg = uav_config('missions/maritime_patrol.json');
results = uav_ea_run(cfg);
disp(results.bestPerformance);
```

---

## Vehicle Physics Models

### 1. Fixed-Wing Aircraft (`uav_perf_fixedwing.m`)
Designed for conventional configuration autonomous aircraft (fuselage, tapered wing, empennage, wing/nose engines).

- **Fuselage Aerodynamics**: Elliptic nose, cylindrical mid-body, conical tail-cone; wetted area computed via Ramanujan elliptic integration; fineness ratio form factors.
- **Wing Aerodynamics & Polar**: High-aspect-ratio tapered planform; lift-dependent induced drag $k = \frac{1}{\pi e AR}$; parasitic friction drag build-up with component interference factors.
- **Propulsion & Turbocharger Lapse**: Sea-level installed shaft power maintained flat up to `turboAlt` via turbo-normalization; Gagg–Ferrar lapse modeling applied above critical altitude:
  $$\sigma' = \frac{\rho(h)}{\rho(h_{\text{turbo}})}, \quad \text{Lapse} = 1.132\,\sigma' - 0.132$$
- **Breguet Cruise & Loiter**:
  - *Range*: Propeller Breguet formula with heavy-fuel BSFC = $0.25\text{ kg/(kW}\cdot\text{h)}$.
  - *Endurance*: Propeller Breguet loiter equation evaluated at minimum-power velocity and station-keeping wind envelope.
- **Service Ceiling**: Highest altitude sustaining $\ge 0.5\text{ m/s}$ rate of climb at take-off mass below propeller Mach limit ($M \le 0.60$).
- **Multi-Disciplinary Feasibility Constraints**:
  - `cannotFly`: Sea-level climb power deficit.
  - `internalVolume`: Internal wing tanks and fuselage cargo space must enclose all reserve/mission fuel and payload packaging ($250\text{ kg/m}^3$).
  - `engineOutControl`: Minimum vertical tail volume coefficient $V_V$ guaranteeing directional trim and rudder authority during critical asymmetric engine failure.
  - `stabilityMargin`: Tail volume $V_H$ and CG placement ensure static longitudinal margin $\ge 0.05$ MAC.

### 2. Buoyant Airship (`uav_perf_airship.m`)
Designed for persistent stratospheric or low-altitude loiter envelopes.

- **Envelope Modeling**: Tri-axial ellipsoid ($a \times b \times c$) sized by Knud-Thomsen surface area formula and $V = \frac{4}{3}\pi abc$.
- **Aerostatics & Buoyancy**: Standard ISA atmospheric density profile; gross buoyant lift calculated with pure Helium displacement minus envelope air ballonet allowance.
- **Envelope Sizing**: Composite laminate gauge calculated from internal overpressure and dynamic aerodynamic pressure with a 4.0 safety factor:
  $$t_{\text{min}} = \frac{\Delta p \cdot R_{\text{max}} \cdot \text{SF}}{2 \sigma_{\text{yield}}}$$
- **Electric Propulsion & Station-Keeping**: Distributed forward-facing electric thrusters arranged around an azimuthal perimeter ring; battery storage sized at $250\text{ Wh/kg}$ (85% depth-of-discharge) with a mandatory 1-hour hover hold capability.

---

## Stealth / RCS Workflow (Hertzon)

Stealth is a first-class objective, but full-wave FEM is far too slow to call inside a 100,000-evaluation evolutionary loop. The project therefore uses a **decoupled offline/online workflow**. The EA only ever evaluates a fast deterministic surrogate; Hertzon is used to build that surrogate and to validate the final winner.

```mermaid
flowchart LR
    A["Genome bounds<br/>(13 airship genes)"] --> B["Latin-hypercube DoE<br/>uav_lhs.m"]
    B --> C["Hertzon FEM solves<br/>uav_rcs_hertzon.m + .py"]
    C --> D["Analytic PO baseline<br/>uav_rcs_analytic.m"]
    D --> E["Ridge polynomial residual fit<br/>uav_rcs_fit.m"]
    E --> F["models/rcs_surrogate.mat"]
    F --> G["EA fitness (milliseconds)<br/>uav_rcs_predict.m"]
    G --> H["Final best design"]
    H --> I["Full Hertzon re-solve<br/>uav_rcs_validate.m"]
```

### 1. Design of experiments (offline, once per band/aspect set)
`uav_rcs_build_surrogate(cfg)` draws `stealth.doeSamples` (default **12**) Latin-hypercube genomes from the active gene bounds, optionally prepending the blueprint genome. Each sample is decoded to a watertight tri-axial ellipsoid STL plus conducting thruster-node scatterers, written as a Hertzon project, solved, and the monostatic RCS is read back at the requested aspect angles. The raw table is saved to `models/rcs_doe.csv`.

### 2. Electrical scaling (the one deliberate RCS approximation)
A real 0.5–5 m envelope at 3 GHz is thousands of wavelengths across; a direct FEM mesh is impractical. Hertzon solves a geometrically similar model at `kaModel` (default **8**, i.e. circumference / wavelength), then the result is scaled by the square of the electrical-size ratio:

$$\sigma_{\text{actual}} = \sigma_{\text{model}} \left(\frac{R_{\text{eq,actual}}}{R_{\text{eq,model}}}\right)^2$$

This preserves the shape-dependent scattering pattern while keeping the mesh tractable. It is labelled in every output (`source`, `validation`) so no result is presented as an unscaled full-scale solve.

### 3. Surrogate and validation metrics
`uav_rcs_fit` fits a compact **linear ridge residual model** on eight selected features. The residual is measured against the analytic physical-optics baseline (`uav_rcs_analytic.m`, projected ellipsoid area plus thruster-node scattering). Predicted residuals are clipped to the range observed in the DoE to limit extrapolation. This is not the old 31-coefficient quadratic interpolant.

The model stores one genome per row, feature normalisation, coefficients, per-aspect training metrics, and **leave-one-geometry-out cross-validation (LOOCV)** metrics. Every held-out geometry has all of its aspect solves excluded together, and feature scaling is refitted inside each fold. Since the gate-v1 refit, aspects are fitted **only on converged DoE solves** (an aspect with too few converged solves is gate-failed as INSUFFICIENT DATA); the shipped 31-sample DoE produces:

| Aspect | Converged solves | Shipped method | LOOCV R² (shipped) | LOOCV RMSE | Gate reason |
|:---|---:|:---|---:|---:|:---|
| 0° | 18 | analytic fallback | (0.495 attempted) | — | R² gate |
| 30° | 15 | analytic fallback | (0.173 attempted) | — | R² gate |
| 45° | 7 | analytic fallback | — | — | insufficient data |
| 60° | 14 | **ridge ships** | 0.944 | 6.49 dB | — |
| 90° | 17 | **ridge ships** | 0.967 | 9.82 dB | — |
| 120° | 9 | analytic fallback | — | — | insufficient data |
| 180° | 10 | analytic fallback | (0.562 attempted) | — | R² gate |

Negative LOOCV R² would mean the model is worse than the mean training residual at that aspect. **The shipped RCS surrogate does not meet the acceptance criterion at 0°, 30°, 45°, 120° or 180°** (0°/30°/180° fail the LOOCV R² > 0.7 gate even on converged DoE solves; 45°/120° have too few converged solves to fit) and ships a declared analytic fallback at those aspects instead. At 60° and 90° it passes the R² gate (0.944 / 0.967) but its LOOCV RMSE is 6.5 dB / 9.8 dB, and the gated winner's direct-Hertzon errors are 2.6 / 6.8 / 14.9 dB at 0°/45°/90° — the 90° error exceeds the shipped RMSE class because the EA selects exactly the atypical geometry (see `audit/surrogate_deception_index.csv`: the same surrogate errs by ~110 dB on the P-38/Spitfire/B-17 references). **R² is variance-relative; it does not bound absolute error.** The authoritative per-aspect table, the deception index, and the Phase-3 hardening proposal (`research/surrogate_hardening_plan.md`: DoE resampling with plausibility bounds, direct-dBsm target, R² + RMSE + p95 triple gate, adaptive infill, GP-variance penalty) are in `audit/report_fix.md`.

A Gaussian-process/Kriging model was compared per aspect and not selected: it lost to the ridge on LOOCV R² at every aspect on the current DoE. The compact ridge model is deterministic and inexpensive, but that does not make its predictions accurate.

### 4. EA-time evaluation
`uav_rcs_predict` loads `models/rcs_surrogate.mat` once and evaluates all aspects in microseconds. The current refitted file is confirmed to apply a Hertzon residual and report a Hertzon-calibrated source. Missing or unreadable models fall back to the analytic baseline and report that source. **The EA never spawns Python or Hertzon.**

The stealth term added to the fitness is

$$f_{\text{stealth}} = w_{\text{rcs}} \cdot \operatorname{mean}_{\theta}\left[\max\left(0, \frac{\sigma(\theta)-\sigma_{\text{target}}}{\sigma_{\text{target}}}\right)\right]$$

with $\sigma$ linear m² and the target converted from dBsm. Defaults: 3 GHz (S-band), aspects 0°/45°/90° (nose-on, 45°, beam), target **0 dBsm**, weight **0.30**. All are editable in the UI and in `config/defaults.json`.

### 5. Full-wave validation of the winner
After the EA stops, `uav_rcs_validate` re-solves the actual best genome with Hertzon at every requested aspect, compares it with the surrogate, and writes the error in dB into `result.json`, the comparison table, `rcs.png`, and the HTML/PDF report. Per-aspect convergence flags, solver log paths, and work directories are recorded. A completed solve with `converged: false` is an estimate, not a validated RCS value. Failure to reach Hertzon is non-fatal: the report records the failure and keeps the surrogate values.

Normal runs enable this final validation. **Fast mode deliberately skips it** so UI/EA tests do not spend minutes on full-wave solves; this choice is shown in the UI.

### Hertzon driver details and sphere verification
- The GUI/CLI refuses plane-wave projects, so `matlab/rcs/uav_rcs_hertzon.py` invokes the solver module directly: `python -m hertzon.solver.run PROJECT DESIGN SETUP OUTDIR`.
- Results are parsed from `farfield_*_LastAdaptive.npz` (`Emono_*` keys); the template project is `matlab/rcs/SphereRCS.hzn`.
- Set `HERTZON_PYTHON` to the venv interpreter if auto-detection fails. The default per-user install path is `%LOCALAPPDATA%\Programs\Hertzon\.venv\Scripts\python.exe`.
- The bundled sphere tutorial was run successfully: exit 0, 3 adaptive passes, 7,352 tetrahedra, `converged: true`, and final monostatic RCS **0.0443408 m² at 1 GHz**. Evidence is under `verification/hertzon_sphere/`.
- Rebuild the surrogate with:
```matlab
addpath('matlab');
cfg = uav_config();
model = uav_rcs_build_surrogate(cfg, 12);   % writes models/rcs_surrogate.mat
```
- Recompute metrics from the saved DoE without repeating FEM solves:
```matlab
addpath('matlab', 'matlab/tests');
model = test_rcs_fit('models/rcs_surrogate.mat');
```

---

## Genome Definitions

### Fixed-Wing Genome (17 Real-Valued Genes)
| Gene | Symbol | Unit | Bounds [Min, Max] | Description |
|:---|:---:|:---:|:---:|:---|
| `radius` | $R$ | m | $[0.2, 1.5]$ | Baseline fuselage radius |
| `thickness` | $t$ | mm | $[0.5, 5.0]$ | Fuselage composite skin thickness |
| `rx` | $r_x$ | – | $[2.0, 12.0]$ | Fuselage axial elongation ($a = R \cdot r_x$) |
| `ry` | $r_y$ | – | $[0.6, 1.6]$ | Fuselage lateral half-width ratio ($b = R \cdot r_y$) |
| `rz` | $r_z$ | – | $[0.6, 1.6]$ | Fuselage vertical half-height ratio ($c = R \cdot r_z$) |
| `nNodes` | $N_{\text{eng}}$ | – | $[1.5, 2.49]$ | Engine count (rounds to 2: twin-engine layout) |
| `engineSpan` | $\eta_{\text{eng}}$ | frac | $[0.12, 0.60]$ | Semi-span station of wing nacelles |
| `nodePower` | $P_{\text{eng}}$ | W | $[20\,000, 400\,000]$ | Sea-level rated shaft power per engine |
| `fuelFrac` | $f_{\text{fuel}}$ | – | $[0.05, 0.65]$ | Usable fuel fraction of total gross takeoff weight |
| `wingSpan` | $b_w$ | m | $[5.0, 45.0]$ | Total wingspan tip-to-tip |
| `aspectRatio` | $AR$ | – | $[6.0, 30.0]$ | Wing aspect ratio ($b_w^2 / S_w$) |
| `turboAlt` | $h_{\text{turbo}}$ | m | $[0, 16\,000]$ | Turbocharger critical manifold altitude |
| `hTailVol` | $V_H$ | – | $[0.30, 1.00]$ | Horizontal tail volume coefficient |
| `vTailVol` | $V_V$ | – | $[0.02, 0.12]$ | Vertical tail volume coefficient |
| `cgX` | $\Delta x_{\text{cg}}$ | frac | $[-0.10, 0.10]$ | Longitudinal CG position relative to wing AC |
| `cgY` | $\Delta y_{\text{cg}}$ | frac | $[-0.10, 0.10]$ | Lateral CG offset |
| `cgZ` | $\Delta z_{\text{cg}}$ | frac | $[-0.30, 0.30]$ | Vertical CG offset relative to thrust centerline |

### Airship Genome (13 Real-Valued/Integer Genes)
| Gene | Symbol | Unit | Bounds [Min, Max] | Description |
|:---|:---:|:---:|:---:|:---|
| `radius` | $R$ | m | $[0.5, 5.0]$ | Equivalent envelope radius |
| `thickness` | $t$ | mm | $[0.05, 2.0]$ | Envelope laminate gauge |
| `rx` | $r_x$ | – | $[0.6, 2.5]$ | Axial semi-axis ratio ($a = R r_x$) |
| `ry` | $r_y$ | – | $[0.6, 1.6]$ | Lateral semi-axis ratio ($b = R r_y$) |
| `rz` | $r_z$ | – | $[0.6, 1.6]$ | Vertical semi-axis ratio ($c = R r_z$) |
| `nNodes` | $N$ | – | $[3, 12]$ | Thruster nodes (integer, rounded after decode) |
| `nodeLat` | $\phi$ | deg | $[-60, 60]$ | Thruster-ring latitude |
| `nodePhase` | $\psi$ | frac | $[0, 1]$ | Ring azimuthal phase |
| `nodePower` | $P$ | W | $[50, 3000]$ | Rated power per thruster |
| `battFrac` | $f_b$ | – | $[0.05, 0.90]$ | Battery mass fraction |
| `cgX` | $\Delta x$ | frac | $[-0.30, 0.30]$ | Longitudinal CG offset |
| `cgY` | $\Delta y$ | frac | $[-0.30, 0.30]$ | Lateral CG offset |
| `cgZ` | $\Delta z$ | frac | $[-0.60, 0.30]$ | Vertical CG offset |

All bounds live in `config/defaults.json` (`models.<model>.genes`) and are echoed in every `job.json`. Integer genes are rounded after decode; the EA carries them as reals and the operators are applied in the normalised space.

---

## Real-World Reference Seeding

To accelerate convergence in difficult multimodal search spaces, the algorithm can ingest published reference aircraft configurations into Generation 1:

| Reference Aircraft | Class | Published Payload | Published Range / Endurance | Seeding Role |
|:---|:---:|:---:|:---:|:---|
| **Northrop Grumman RQ-4B** | HALE Turbofan | 1,360 kg | 22,800 km / 34 h | High-altitude aerodynamic baseline |
| **Tengden TB-001** | MALE Piston Twin | 1,200 kg | 6,000 km / 35 h | Twin-piston propulsion & twin-boom baseline |
| **CASC CH-5 Rainbow** | MALE Piston | 1,000 kg | 10,000 km / 60 h | High-efficiency loiter baseline |
| **AVIC Wing Loong II** | MALE Turboprop | 480 kg | ~6,000 km / 32 h | Medium-payload multi-role baseline |

*Seeding is purely additive: candidate genomes are injected into the initial generation without disrupting the RNG sequence.*

---

## Blueprint Seeding

The UI (and `cfg.blueprint.file`) accepts a customer **parameter file (JSON)**, **STL**, **STEP**, or **OBJ** and injects the decoded design as the **first individual of generation 1**. The rest of the initial population is still random, so the blueprint is a strong starting point rather than a constraint.

`uav_blueprint_decode.m` supports:

| Format | Decode method | Approximations reported |
|:---|:---|:---|
| JSON parameter file | Direct gene lookup (also `genes`, `parameters`, top level); `semi_axes` fallback only when no `radius`/`rx`/`ry`/`rz` are given | None when all genes are present |
| STL | Read triangles, compute axis-aligned bounding box, derive $R$, $r_x$, $r_y$, $r_z$; estimate shell thickness from wall sample spacing | Bounding-box fit; thickness estimated |
| STEP | ASCII entity scrape for CARTESIAN_POINT coordinates → bounding box | Bounding-box fit; no exact B-rep eval |
| OBJ | Vertex bounding box | Bounding-box fit |

Every decoded genome is clipped to the configured bounds; each clip and approximation is listed in the seed report (`result.seedReport`, the UI seed table, and the report). The demo parameter blueprint is `blueprints/airship_demo_blueprint.json` and maps exactly (0 approximations).

The seed report compares the blueprint and every reference seed against the final best, including **achieved vs requested** mission metrics and **predicted vs requested RCS**. The blueprint is never silently discarded.

---

## Historical Blueprint Seeds (100 Aircraft)

`blueprints/` contains **100 original, parameterised reconstructions** of historically significant aircraft spanning WWII through the modern UAV era, built only from published dimensions and public-domain reference material. No proprietary drawings, factory loft lines, or copyrighted scans are used. Each is mapped into the same 13-gene sphere-envelope genome, and every one of the 100 is injected into generation 0 by default (`seedBlueprints: ["all"]`), giving a fully history-grounded initial population with no random individuals.

| File | Count | Era | Examples |
|:---|---:|:---|:---|
| `blueprints/catalog_source.py` (hand-tuned) | 7 | WWII-Modern | P-38L, Spitfire Mk Vb, B-17G, MiG-15bis, F-104G, F-16C, RQ-170 |
| `blueprints/seeds_research/wwii_fighters.json` | 20 | WWII | P-51D, Hurricane IIC, Bf 109G-6, Fw 190A-8, A6M5, Me 262A-1a, Meteor F.3 |
| `blueprints/seeds_research/wwii_bombers.json` | 12 | WWII | B-24J, B-29A, Lancaster B.I, He 111H-6, Il-2M3, C-47A |
| `blueprints/seeds_research/cold_war_fighters.json` | 20 | Early Cold War / Cold War | F-86F, MiG-17F, MiG-21MF, F-4E, MiG-29A, Su-27S, Harrier GR.3 |
| `blueprints/seeds_research/cold_war_bombers_transports.json` | 13 | Cold War | B-52G, Tu-95MS, Vulcan B.2, SR-71A, C-130H, Il-76MD |
| `blueprints/seeds_research/modern_uav.json` | 28 | Modern | F-22A, F-35A, B-2A, B-21, C-17, X-47B, nEUROn, TB2, Akinci |

### Flight-hour verification policy

Every entry must have documented real flight activity equivalent to at least 100 flight hours. For production types, production count plus operational service (both cited) establish this. For prototypes and test assets, actual recorded hours are cited where published: XB-70A (160 h 16 min over 83 flights), X-47B (100+ flights by Sep 2013), nEUROn (123 flights 2012-2015). B-21 Raider is retained with "flight activity documented, hours classified" evidence; all B-21/B-2/RQ-4 numerical values that are not public are marked as estimates. Each entry carries a `flightHours` record with evidence and source URL, and any substituted aircraft would be documented in its place (no substitutions were needed: all 100 verified).

| # | Blueprint | Era | Published span × length (m) | Hertzon σ 0° (m²) | σ 90° (m²) | σ 180° (m²) |
|:-:|:---|:---|:---:|:---:|:---:|:---:|
| 1 | Lockheed P-38L Lightning | WWII, 1944 | 15.85 × 11.53 | **3.35** | 66.0 | 2.38 |
| 2 | Supermarine Spitfire Mk Vb | WWII, 1941 | 11.23 × 9.12 | 5.88 | 166.3 | 18.74 |
| 3 | Boeing B-17G Flying Fortress | WWII, 1943 | 31.62 × 22.66 | 39.92 | 763.2 | 48.13 |
| 4 | Mikoyan-Gurevich MiG-15bis | Early Cold War, 1950 | 10.09 × 10.10 | 6.41 | 92.9 | 0.22 |
| 5 | Lockheed F-104G Starfighter | Cold War, 1961 | 6.68 × 16.69 | 5.34 | 283.5 | 1.94 |
| 6 | General Dynamics F-16C Block 50 | Modern, 1991 | 9.96 × 15.06 | 4.22 | 168.2 | 0.77 |
| 7 | Lockheed Martin RQ-170 Sentinel | Modern, 2007 | 11.58 × 4.50 | 4.17 | 0.8 | 0.72 |

All values are monostatic, VV polarisation, aircraft upright, radar in the horizontal plane, 3 GHz (S-band) at the similarity size **ka = 10**; σ is scaled to the real airframe by `(R_eq/r_model)²`. Angles: 0° nose-on, 90° beam, 180° tail-on. See `blueprints/docs/` for the full 5-point polar of every type and `docs/p38_headon.html` for the VHF analysis.

### Reconstruction pipeline

1. `blueprints/catalog_source.py` — one entry per archetype: cited published dimensions, mass breakdown, propulsion, aero coefficients, body primitives (`z_wing_m`, boom/fin layout), RCS bands and aspects, sources, and an explicit approximations list. This is the single source of truth.
2. `blueprints/build_blueprints.py` — occupancy grid → Euclidean distance transform → signed distance field → marching cubes → watertight STL. Writes `model.stl` (~26k triangles, display), `model_rcs.stl` (~9k triangles, Hertzon boundary setup cost scales with triangle count), `spec.json`, `drawing.png` (labelled 3-view) and `render.png`, then merges `catalog.json`.
3. `matlab/uav_blueprint_catalog.m` + `uav_blueprint_genomes.m` — map each mesh bounding box to the airship genome: `R_eq = (a·b·c)^(1/3)`, `R = clip(R_eq)`, `rx/ry/rz = a/R_eq …` clipped to gene bounds. Every clipped gene and the bounding-box coverage percentages are reported; negative coverage for 20–30 m bombers is expected and documented (the envelope bound is R ≤ 5 m).
4. `matlab/rcs/uav_rcs_mesh.py` — arbitrary-STL Hertzon driver with a rotating incident wave (K = −(cos α, sin α, 0), E = +z) and Maxwell size scaling. `blueprints/run_rcs.py` runs the 35 (7 types × 5 aspects) jobs in a resumable parallel pool and merges `rcs_baselines.json`.
5. `matlab/write_catalog_encoded.m` — merges genomes + RCS into `blueprints/catalog_encoded.json`, served to the UI by `GET /api/blueprints`.
6. `blueprints/build_docs.py` — generates `blueprints/docs/<id>.html`, `index.html` and `p38_headon.html`; `server/export_docs_pdf.js` prints them to A4 PDF.

### P-38 head-on signature

The P-38 is the only type also solved at its **true electrical size**: 0.2 GHz (VHF, λ = 1.5 m), ka = 15.25, model span 15.9 m. The result is **σ₀° = 15.81 m² (11.99 dBsm)**. That is not "stealthy" in absolute terms — VHF resonance makes any 16 m aircraft a large scatterer — but it is the **lowest nose-on return of the three WWII seeds** at the 3 GHz similarity size (3.35 m² vs 5.88 for the Spitfire and 39.9 for the B-17), which is consistent with the wartime anecdote that the twin-boom layout presented a small frontal silhouette. The full analysis, including the caveat that a single adaptive pass carries roughly ±1–2 dB uncertainty, is in `blueprints/docs/p38_headon.html`.

### UI and exports

The dashboard's **Historical blueprints** tab lists all 100 seeds with era/role filtering plus per-type checkboxes (All/None), a live Three.js STL viewer, published spec and mass breakdown, the encoded genome and mapping/coverage, the Hertzon RCS polar with band selection and table, sources, approximations, and the labelled drawing/render downloads. The selected set is written to the run config as `seedBlueprints`; the MATLAB side injects those genomes into generation 0 and warns/ignores them for the fixed-wing gene set (17 genes vs the airship 13).

End-to-end browser test: `cd server && node test-ui-blueprints.js` (writes `blueprints/ui_blueprints.png`).

---

## Toolchain and Install Paths

External tools are optional for basic evolution (the EA itself is pure MATLAB), but **the stealth/RCS findings in this work are not reproducible without Hertzon and the Python RCS pipeline — they are a required dependency for the RCS results, not an optional extra.** The bridge reports their availability in `/api/health` and the UI toolchain panel.

| Tool | Version found | Path / status |
|:---|:---|:---|
| MATLAB | R2026b | `C:\Program Files\MATLAB\R2026b\bin\matlab.exe` |
| OpenVSP | 3.57.1 | `C:\OpenVSP\vsp.exe` (on `PATH`) |
| SU2 | 8.6.0 “Harrier” | `C:\SU2\bin\SU2_CFD.exe` (on `PATH`) |
| XFOIL | 6.99 | `C:\XFOIL\xfoil.exe` (on `PATH`) |
| JSBSim | 1.3.3 | `C:\JSBSim\JSBSim.exe` (on `PATH`) |
| Hertzon | 0.4.12 | `%LOCALAPPDATA%\Programs\Hertzon\` with `.venv`; RCS solver driver |
| OpenFOAM | not installed | `Foam-Agent` wrapper present under `tools/`; no Windows OpenFOAM runtime |
| ANSYS Student | not installed | Requires a licensed student account and multi-GB installer |
| Abaqus Student | not installed | Requires a licensed student account; student release 6.14 not MCP-compatible |
| Dakota | 7.0 (released 17 Nov 2026) | `C:\Dakota\7.0.0\bin\dakota.exe` (CLI zip; add `bin` to `PATH`) |

Install attempts that fail are logged verbatim; the project does not fake a tool version. The full probe output, the package-manager failure, and the reason each missing tool is optional are in [`docs/toolchain_install_report.md`](docs/toolchain_install_report.md). The RCS path works with Hertzon alone, and the aerodynamic path works with the existing MATLAB models even when no external CFD tool is present.

---

## Test Suite & Quality Assurance

Comprehensive automated unit and regression tests guarantee numerical integrity, physics correctness, and bridge resilience:

```bat
:: Run complete MATLAB test suite
matlab -batch "addpath('matlab'); addpath('matlab/tests'); test_uav"

:: Run Node.js bridge integration test
cd server && node test-bridge.js

:: Optional End-to-End Browser UI test
cd server && npm i --no-save playwright-core && node test-ui.js
```

### Stealth UI smoke test
```bat
cd server && node test-ui-stealth.js
```
Checks the stealth form, aspect preselection, RCS canvases, toolchain table, and post-run RCS table with no browser errors.

### Blueprint UI test
```bat
cd server && node test-ui-blueprints.js
```
Loads the catalogue entries, checks the seed checkboxes round-trip into
`seedBlueprints`, verifies the STL viewer, RCS polar, drawing/render assets, the
fixed-wing disable path, and the RCS-mesh toggle. Writes
`blueprints/ui_blueprints.png`.

### Blueprint document export
```bat
python blueprints/build_docs.py
cd server && node export_docs_pdf.js
```
`build_docs.py` regenerates `blueprints/docs/*.html` (including the P-38
head-on analysis) and the RCS polar PNGs; `export_docs_pdf.js` prints every page
to A4 PDF with backgrounds.

### Verified Assertions
- **Operator Invariance**: Crossover (70%), Replication (10%), and Mutation (20%) strictly sum to 100%.
- **Bit-Identical Reproducibility**: Fixed RNG seeds yield identical multi-generation histories across runs.
- **Checkpoint Resilience**: Pausing, resuming, or recovering from interrupted runs produces output bit-identical to uninterrupted runs.
- **Non-Neutrality**: Every single gene demonstrably exerts a statistically measurable gradient on fitness.
- **Energy Conservation**: Airship energy loopholes (e.g. impossible payload/ceiling combinations with negligible battery capacity) are strictly penalized.

---

## Repository Directory Structure

```
.
├── config/
│   ├── defaults.json            # Base system configuration and gene bound definitions
│   └── reference_designs.json   # Seed library (RQ-4B, TB-001, CH-5, Wing Loong II)
├── demo/
│   ├── maritime_patrol/         # Flagship fixed-wing demo artifacts, figures, logs, report
│   │   ├── best_design.png      # 3-view and isometric projection of evolved UAV
│   │   ├── best_genome.csv      # Optimal 17-gene parameter values
│   │   ├── convergence.png      # Generational fitness convergence plot
│   │   ├── diversity.png        # Population diversity index plot
│   │   ├── performance.png      # Achieved vs. requested comparison chart
│   │   ├── report.html          # Self-contained interactive run report
│   │   ├── result.json / .mat   # Full telemetry and state exports
│   │   └── ui_*.png             # High-resolution dashboard screenshots
│   └── (baseline airship demo)  # Reference airship run outputs
├── matlab/
│   ├── uav_ea_run.m             # Core generational EA engine (SBX, tournament, elitism)
│   ├── uav_fitness.m            # Objective evaluation & multi-constraint penalizer
│   ├── uav_performance.m        # Vehicle physics dispatcher
│   ├── uav_perf_fixedwing.m     # Fixed-wing aerodynamics, propulsion, and mass closure
│   ├── uav_perf_airship.m       # Buoyant airship aerostatics & station-keeping model
│   ├── uav_fw_sizing.m          # Parametric fixed-wing geometry calculator
│   ├── uav_fw_layout.m          # 3D surface mesh & control surface panelizer
│   ├── uav_bridge_run.m         # Headless file-protocol driver
│   ├── uav_export_results.m     # Automated reporting & graphic export generator
│   ├── uav_rcs_analytic.m       # Physical-optics baseline
│   ├── uav_rcs_features.m       # Dimensionless surrogate features
│   ├── uav_rcs_fit.m            # Ridge quadratic residual fit
│   ├── uav_rcs_predict.m        # Fast EA-facing RCS evaluation + analytic fallback
│   ├── uav_rcs_build_surrogate.m# Offline LHS -> Hertzon -> surrogate workflow
│   ├── uav_rcs_validate.m       # Full-wave validation of the final best
│   ├── uav_blueprint_decode.m   # JSON/STL/STEP/OBJ -> genome + approximations
│   └── tests/test_uav.m         # Complete automated validation suite
├── missions/
│   ├── maritime_patrol.json     # Flagship 15,000 km / 50,000 ft twin-engine mission profile
│   └── airship_default.json     # Baseline low-altitude buoyant mission profile
├── blueprints/
│   └── airship_demo_blueprint.json  # Exact parameter blueprint injected as individual 1
├── models/
│   └── rcs_surrogate.mat        # Generated by uav_rcs_build_surrogate (not committed)
├── matlab/rcs/
│   ├── uav_rcs_hertzon.py       # STL ellipsoid writer, Hertzon solve, RCS parser
│   └── SphereRCS.hzn            # Hertzon project template
├── server/
│   ├── server.js                # Express & SSE bridge server with MATLAB process supervisor
│   ├── test-bridge.js           # Integration test for server-MATLAB communication
│   └── package.json             # Server dependency specification
├── web/
│   ├── index.html               # Single-page responsive application interface
│   ├── viewer3d.js              # Three.js interactive 3D WebGL vehicle visualizer
│   ├── charts.js                # Real-time multi-metric canvas charting
│   ├── app.js                   # Application state machine & SSE event handler
│   └── style.css                # Dark-mode dashboard styling
└── start.cmd                    # Zero-configuration Windows launcher script
```

---

## Operators, Reproducibility, and Performance

### Evolutionary operators
| Operator | Share | Implementation |
|:---|:---:|:---|
| Crossover | **70%** | Simulated binary crossover (SBX, $\eta_c = 15$) over normalised genes |
| Elitist replication | **10%** | Top-ranked individuals copied unchanged into the next generation |
| Mutation | **20%** | Gaussian mutation ($\sigma = 0.1$ of the range) with per-gene probability 0.3 |

Selection is tournament ($k = 3$). Population **100**, generations **1000**, seed **42** by default; all four values are editable in the UI and overridable in `job.json`. Counts are asserted in `test_uav` and must sum to 100%.

### Reproducibility
- The RNG is seeded once from `ea.seed`; checkpoints store the MATLAB Twister state, so pause/resume and crash recovery reproduce an uninterrupted run bit-for-bit.
- Blueprint and reference seeds are injected **without consuming RNG draws**, so adding or removing a blueprint does not change the random part of generation 1.
- The Hertzon DoE uses its own deterministic LHS seed (`ea.seed + 7919`) and does not touch the EA RNG.
- The surrogate is deterministic; its coefficients, feature normalisation, and metadata are stored in the `.mat` file.
- `test_uav` checks bit-identical histories for a fixed seed.

### Performance model
- **Fixed-wing**: wetted-area drag build-up, induced drag $k = 1/(\pi e AR)$, turbo-normalised power lapse, Breguet range/endurance, climb-limited ceiling, mass closure, internal-volume packaging, tail volume, and static margin. No external solver is called during evolution.
- **Airship**: ISA buoyancy, Knud-Thomsen envelope area, hoop-stress gauge with safety factor 4, perimeter electric thrusters, battery sizing at 250 Wh/kg and 85% DoD, and one-hour hover reserve.
- **RCS**: analytic PO baseline plus Hertzon residual surrogate, evaluated per aspect and reduced to a mean shortfall penalty. Full-wave validation is performed once, after the run.
- Evolution cost is dominated by MATLAB fitness evaluation (~ms per individual); the browser only renders streamed data and never computes physics.

---

## License

This project is licensed under the MIT License — see the repository files for details.
