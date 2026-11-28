# Sphere-Envelope UAV Evolver v5

[![MATLAB](https://img.shields.io/badge/MATLAB-R2026b%2B-orange.svg)](https://www.mathworks.com/products/matlab.html)
[![Node.js](https://img.shields.io/badge/Node.js-%E2%89%A518-green.svg)](https://nodejs.org/)
[![Three.js](https://img.shields.io/badge/Three.js-r128-black.svg)](https://threejs.org/)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](#license)

An end-to-end evolutionary design system that synthesizes, sizes, and optimizes unmanned aerial vehicle (UAV) geometries from high-level mission requirements. 

Supports two vehicle physics models:
1. **Long-Endurance Fixed-Wing UAV** (conventional layout with twin under-wing turbocharged piston powerplants, high-aspect-ratio composite wing, tailored empennage, control surfaces, and internal volume constraints, seedable with real-world MALE/HALE reference aircraft).
2. **Helium-Buoyant Airship** (ellipsoidal envelope with perimeter electric thruster ring, hoop-stress gauge sizing, and battery energy station-keeping).

All evolutionary computation, aerodynamic analysis, physics simulations, and graphics rendering run natively in **MATLAB**, interfaced via an asynchronous local file bridge to a modern **HTML5 / WebGL (Three.js)** live dashboard.

---

![Maritime Patrol UAV UI Live Run](demo/maritime_patrol/ui_live_run.png)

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
| `result.json` & `.mat` | MATLAB $\to$ Server | Final comprehensive dataset including best genome, full convergence series, reference comparisons, and constraint checks. |
| Report & Images | MATLAB | Automated generation of `report.html`, `best_design.png`, `convergence.png`, `performance.png`, and `diversity.png`. |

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
│   └── tests/test_uav.m         # Complete automated validation suite
├── missions/
│   ├── maritime_patrol.json     # Flagship 15,000 km / 50,000 ft twin-engine mission profile
│   └── airship_default.json     # Baseline low-altitude buoyant mission profile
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

## License

This project is licensed under the MIT License — see the repository files for details.
