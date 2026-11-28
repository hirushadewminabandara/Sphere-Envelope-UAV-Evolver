# Sphere-Envelope UAV Evolver v5

An evolutionary algorithm that evolves the geometry of an ellipsoidal ("sphere-envelope") UAV to match
the mission requirements you enter in a live web UI. Two vehicle models are available: a
helium-buoyant, battery-electric **airship** (default) and a conventional **fixed-wing** aircraft with
piston engines (fuselage, tapered wing, tail, control surfaces, wing-mounted engines; see *Vehicle models*).
Fixed-wing runs can be seeded with published reference UAVs (see *Seed designs*).
**All computation (EA, genome decoding, fitness, performance model, exports) runs in MATLAB.** The
browser only collects inputs and displays what MATLAB produces.

![live run](demo/ui_live_run.png)

## Quick start

Requirements: MATLAB (tested on **R2026b**, base MATLAB only, no toolboxes), Node.js ≥ 18, and a modern
browser with WebGL.

```bat
start.cmd                       :: installs three.js on first run, opens http://localhost:8080
```

Or manually:

```bat
cd server
npm install                     :: one dependency: three (served locally, works offline)
node server.js                  :: http://localhost:8080
```

* MATLAB is auto-detected from `MATLAB_EXE`, then `PATH`, then `C:\Program Files\MATLAB\R*\bin\matlab.exe`.
  To override it: `set MATLAB_EXE=D:\MATLAB\R2026b\bin\matlab.exe`. To use another port: `set PORT=9000`.
* Click **Start**. MATLAB's start-up takes about 25 s and the status pill shows this. After that the
  charts, the 3D view and the console update every generation.
* Headless (no UI): `matlab -batch "addpath('matlab'); r = uav_ea_run(uav_config()); disp(r.bestPerformance)"`

### Tests

```bat
matlab -batch "addpath('matlab'); addpath('matlab/tests'); test_uav"   :: EA + model + bridge self-check
cd server && node test-bridge.js                                        :: real server + MATLAB: start/pause/resume/stop/downloads/unreachable
cd server && npm i --no-save playwright-core && node test-ui.js         :: optional browser E2E (server running; uses installed Edge, BROWSER=... to override)
```

`test_uav` asserts the following:
* The rates must sum to 100. The operator counts are exactly 10/70/20.
* The same seed gives a bit-identical run.
* All genes stay within bounds, and elitism keeps the best fitness monotone.
* **Checkpoint-resume and pause leave the run bit-identical.**
* Stop returns the best design found so far.
* **Every gene affects fitness** (there are no neutral genes).
* The file bridge works end to end and produces all 11 exports.
* **Airship energy-loophole regression:** a heavier-than-air design with almost no battery, run against
  the maritime-patrol requirements, must *not* reach the 15 240 m ceiling or the 500 kg payload.
* **Fixed-wing model:** `vehicleModel: "fixedwing"` loads its 17 genes, an unknown model name is
  rejected, a 60-generation EA run improves the best fitness, no gene is neutral (including
  `engineSpan`, `hTailVol` and `vTailVol`), and the exports (report, figures) are written.
* **Seed designs:** `seedDesigns` loads the requested references into the config, a fixed-wing seed
  in an airship run is rejected, a seeded run is reproducible, every seed gets a gen-1 rank, the
  gen-1 best is at least as good as the first seed (the seed is in the population), and
  `result.json` contains the seed report.

## Architecture and bridge choice

```
Browser (web/)  <-- SSE + JSON/HTTP -->  Node server (server/server.js)  <-- files in runs/<id>/ -->  MATLAB -batch uav_bridge_run
   inputs, charts, Three.js                spawns MATLAB, tails progress,         EA, model, fitness, exports
                                           writes control.json
```

**Choice: a Node server that spawns `matlab -batch` per run and talks to it through a per-run file protocol.**

| file in `runs/<id>/` | writer | purpose |
|---|---|---|
| `job.json` | server | full config sent by the UI |
| `control.json` | server | `{"command": "run" \| "pause" \| "stop"}`, read by MATLAB once per generation |
| `progress.jsonl` | MATLAB | **append-only**, one JSON line per generation (stats + decoded best design + its predicted performance) |
| `state.json` | MATLAB | status, generation and a heartbeat (≤ 0.5 s) |
| `checkpoint.mat` | MATLAB | full EA state, including the RNG state, every `checkpointEvery` generations |
| `error.json`, `log.txt` | MATLAB / server | failure details and the MATLAB console |
| `result.json`, exports | MATLAB | see *Outputs* |

Why this design:
* **The compute stays in MATLAB, and the Node side needs no MATLAB-specific dependency.** The MATLAB
  Engine for Python does not support the Python 3.15 installed here, and MATLAB's own HTTP server
  would need an extra toolbox or a hand-written socket loop.
* **Robustness:**
  * Control is file-based, so pause, resume and stop survive a browser reload, and even a server
    restart. The server re-attaches to a live run by its heartbeat; this was verified by killing
    and restarting the server mid-run.
  * MATLAB is spawned `detached`, with stdout/stderr written straight to `log.txt` rather than
    piped. The server tails that file, so MATLAB never blocks on a dead pipe.
  * A MATLAB crash or a killed process shows up as `aborted` (stale heartbeat) or `error`
    (`error.json`, non-zero exit code). **Resume relaunches MATLAB from `checkpoint.mat`**, and the
    resumed run is bit-identical to an uninterrupted one.
  * Progress is append-only and tailed by byte offset, so no generation is lost and there is no
    rename race on Windows.
  * Stop has a force-kill fallback (`taskkill /T`) if MATLAB ignores the request for 120 s.
* **Security:**
  * The server binds to `127.0.0.1` only and caps request bodies at 256 KB.
  * Run IDs are generated by the server and checked against a regex. Downloads are limited to a
    fixed allow-list of file names.
  * User input never reaches the MATLAB command line; it travels only through `job.json`.
  * Only one run is active at a time (a second Start returns 409).

Trade-off: each run pays MATLAB's start-up time (~25 s). A full 1000-generation default run then takes ~35 s.

## Vehicle models

The model is chosen by `vehicleModel` in the config: `"airship"` (default) or `"fixedwing"`.
Each model has its own gene set in `config/defaults.json` under `models.<name>.{label, genes}`
(there is no top-level `genes` any more). `uav_config` copies the selected model's genes into
`cfg.genes`, and `uav_performance.m` dispatches to `uav_perf_<name>.m`.

* Old configs and `job.json` files without `vehicleModel` load as **airship**. Gene bounds in an
  override must belong to the selected model, otherwise `uav_config` raises an error.
* The UI has a **Vehicle model** selector. Changing it swaps the gene-bounds table to that model's genes.
* `uav_decode` turns every gene into a field of the same name, so model-specific genes
  (e.g. `g.wingSpan`) need no decoder change. The shared helpers are `uav_node_efficiency.m`
  (hull interference and thrust-line trim of the nodes) and `uav_ceiling.m` (highest altitude
  reachable from the ground on the altitude grid).

**Adding a third model:**
1. Write `matlab/uav_perf_<name>.m` with signature `p = f(decodedGeometry, mission)`, vectorised over N designs.
2. Add a `case '<name>'` to `uav_performance.m`.
3. Add `models.<name>` (`label`, `genes` with lb/ub/unit/help) to `config/defaults.json`. The genes
   `radius`, `thickness`, `rx`, `ry`, `rz`, `nNodes` and `cgX/Y/Z` are used by the decoder, so keep
   them (`nodeLat`/`nodePhase` are only needed if the model uses the ring placement of `uav_nodes.m`).
4. Return the common fields (N x 1): `altitude_m`, `range_km`, `speed_ms`, `endurance_h`,
   `payload_kg`, `thrustToWeight`, `grossMass_kg`, `stabilityMargin`, `tMin_mm`, `cannotFly`
   (> 0 = infeasible), `extraViolation` (N x m, may be N x 0) and `extraViolationNames` (1 x m cell).
5. Run `test_uav` and add the model to its checks.

## Airship genome (13 real-valued genes)

The bounds live in `config/defaults.json` (`models.airship.genes`) and can be edited in the UI.

| # | gene | unit | lb | ub | decoding / effect |
|---|---|---|---|---|---|
| 1 | `radius` R | m | 0.5 | 5.0 | base sphere radius |
| 2 | `thickness` t | mm | 0.05 | 2.0 | envelope laminate gauge: adds mass; must be ≥ the hoop-stress minimum |
| 3 | `rx` | – | 0.6 | 2.5 | semi-axis a = R·rx (forward) |
| 4 | `ry` | – | 0.6 | 1.6 | semi-axis b = R·ry (lateral) |
| 5 | `rz` | – | 0.6 | 1.6 | semi-axis c = R·rz (vertical) |
| 6 | `nNodes` | – | 3 | 12 | number of thruster nodes, **rounded** when decoded |
| 7 | `nodeLat` | deg | −60 | 60 | latitude of the thruster ring on the ellipsoid |
| 8 | `nodePhase` | frac | 0 | 1 | azimuth of the first node, as a fraction of the spacing 360°/n |
| 9 | `nodePower` | W | 50 | 3000 | installed shaft power per node *(extension gene)* |
| 10 | `battFrac` | – | 0.05 | 0.9 | share of the sea-level spare lift given to battery *(extension gene)* |
| 11–13 | `cgX`, `cgY`, `cgZ` | frac of a, b, c | ±0.3, ±0.3, [−0.6, 0.3] | | CG offset from the centre of buoyancy (origin) |

**Node placement** (`uav_nodes.m`): node i sits at
`(a·cosφ·cosλᵢ, b·cosφ·sinλᵢ, c·sinφ)`, where φ = nodeLat and λᵢ = 2π(i−1+phase)/n. Every node thrusts along +x.

Genes 9 and 10 are **extensions beyond the spec's list**. Without propulsion power and battery
allocation, speed, range and endurance would not depend on the genome at all. Frame: x forward, y lateral, z up.

## Airship performance model (`matlab/uav_perf_airship.m`, v1.1: analytical, low fidelity)

> **This is a replaceable module.** Any function with the same signature
> (`p = f(decodedGeometry, mission)`) that returns the same fields can replace it (see *Vehicle
> models*). All constants are in `uav_model_constants.m`.

Vectorised over the population:
* **Geometry:**
  * volume V = 4/3·π·abc
  * surface area S from the Knud-Thomsen approximation
  * fineness f = a/√(bc)
  * Cd = 0.05 + 0.42/f^1.5 (a sphere comes out at ≈ 0.47), using frontal area πbc
  * trim drag: Cd × (1 + 1.5(|cgX|+|cgY|))
* **Atmosphere and buoyancy:**
  * ISA density (troposphere, plus an isothermal stratosphere above 11 km)
  * helium lift per m³ = ρ(h)·(1 − M_He/M_air), assuming a full envelope with a ballonet
* **Mass:**
  * shell = ρ_laminate·S·t, plus 25 % for frames
  * motors: 0.4 kg/kW of installed power
  * avionics: 2 kg
  * battery = battFrac × (sea-level spare lift), at 250 Wh/kg with 85 % usable
  * gross mass = empty mass + requested payload
* **Thrust:**
  * static thrust = 0.08 N/W × installed power × (ρ/ρ₀)^⅓, falling linearly to zero at 35 m/s
  * hull interference: front-facing nodes lose up to 30 % (this depends on n, phase and latitude)
  * thrust-line/CG mismatch: thrust is divided by (1 + 0.8·|sinφ − cgZ|)
* **Sustainable vertical thrust (v1.1):** carrying heaviness (weight − buoyancy) costs hover power, and
  the battery must be able to supply it for `K.tHold_h` = 1 h:
  vertical thrust = min(fVert·thrust(h), (E/tHold − P_avionics)·kT·σ^⅓), with fVert = 0.3, E the
  usable battery energy and σ = ρ/ρ₀.
* **Predicted capabilities:**
  * *Max altitude:* the highest h at which the heaviness is ≤ the sustainable vertical thrust
    (grid search plus linear interpolation, up to 25 km).
  * *Max speed* (at the requested altitude): solves ½ρCdA·V² = T₀(1 − V/V_p). T₀ is the thrust left
    after carrying any heaviness.
  * *Endurance:* battery energy divided by the power needed to hold station against the design
    wind speed, P(V) = ½ρCdA·V³/η + P_hover + P_avionics.
  * *Range:* still-air range at the best-range airspeed V\* = (P₀η/2a)^⅓, clamped to [wind speed, V_max].
  * *Payload capability:* buoyancy plus the sustainable vertical thrust, minus the empty mass, at the requested altitude.
  * *Thrust/weight* at the requested altitude, and *stability margin* = −cgZ.
  * *Hoop-stress minimum gauge:* t_min = Δp·R_max·SF/(2σ), with Δp = 250 Pa + 1.5·q(V_max), SF = 4 and σ = 60 MPa.

**Why v1.1:** in v1 the ceiling and payload capability only checked that 30 % of the thrust could
carry the heaviness, not that the battery could power it. A test of the maritime-patrol mission showed a
near-zero-battery design "meeting" a 15 km ceiling and a 500 kg payload with 0.0004 h endurance.
With the hold-time limit, an altitude or payload that the battery can hold for only seconds no longer
counts (regression test in `test_uav`).

**Limitations:**
* There is no CFD and no added-mass or aero-elastic modelling.
* The drag correlation is empirical. Superheat and pressure-height effects are ignored, and so are
  gondola and fin drag.
* Thrusters are idealised: one ring, all pointing forward, with an ideal thrust-per-watt figure.
* Range is still-air range, and endurance is a single-speed estimate.
* The results are useful for comparing designs, not for certification.

## Fixed-wing genome (17 real-valued genes)

`vehicleModel: "fixedwing"`, bounds in `models.fixedwing.genes`. The genes describe a **conventional
aircraft** (fuselage, wing, tail, wing-mounted piston engines; see *Fixed-wing layout*). The wing
aerodynamic centre is at x = 0. Compared with the v1 genome, `nodeLat`/`nodePhase` were removed and
`engineSpan`, `hTailVol` and `vTailVol` were added.

| # | gene | unit | lb | ub | decoding / effect |
|---|---|---|---|---|---|
| 1 | `radius` R | m | 0.2 | 1.5 | fuselage maximum radius |
| 2 | `thickness` t | mm | 0.5 | 5.0 | composite skin gauge: adds mass; must be ≥ the minimum skin gauge |
| 3 | `rx` | – | 2.0 | 12.0 | fuselage half-length a = R·rx (length 2a): tail arm, internal volume, wetted area |
| 4 | `ry` | – | 0.6 | 1.6 | half-width b = R·ry |
| 5 | `rz` | – | 0.6 | 1.6 | half-height c = R·rz |
| 6 | `nNodes` | – | 2 | 4 | number of engines, **rounded**: even = wing pairs, odd = wing pairs + nose engine |
| 7 | `engineSpan` | frac | 0.12 | 0.6 | wing-engine span station, fraction of the semi-span |
| 8 | `nodePower` | W | 20 000 | 400 000 | rated sea-level shaft power per engine |
| 9 | `fuelFrac` | – | 0.05 | 0.65 | fuel mass / take-off mass |
| 10 | `wingSpan` | m | 5 | 45 | wing span |
| 11 | `aspectRatio` | – | 6 | 30 | wing area = span²/AR |
| 12 | `turboAlt` | m | 0 | 16 000 | turbocharger critical altitude |
| 13 | `hTailVol` | – | 0.3 | 1.0 | horizontal tail volume V_H = S_h·l_t/(S·MAC): sizes the tailplane, sets the static margin |
| 14 | `vTailVol` | – | 0.02 | 0.12 | vertical tail volume V_V = S_v·l_t/(S·b): sizes the fin, must cover engine-out |
| 15 | `cgX` | frac of a | −0.1 | 0.1 | CG offset from the wing AC: static margin and trim drag |
| 16 | `cgY` | frac of b | −0.1 | 0.1 | lateral offset: trim drag |
| 17 | `cgZ` | frac of c | −0.3 | 0.3 | vertical offset: mismatch with the under-wing thrust line costs efficiency |

In this model `minStabilityMargin` is the **static margin as a fraction of the MAC**.

**Engine span station trade-offs** (`engineSpan`):
* Outboard engines relieve wing bending: wing mass × max(1 − m_wing-engines/m_TO · η_engine, 0.5).
* Outboard engines need a bigger fin: the engine-out yaw arm y_critical grows (see `engineOutControl`).
* Inboard engines lose thrust when the propeller disc overlaps the fuselage: up to 15 % per engine
  for full overlap. A nose engine loses a fixed 5 % to fuselage blockage.

## Fixed-wing layout (`matlab/uav_fw_sizing.m`, `matlab/uav_fw_layout.m`)

Added after user feedback that the v1 rendering (ellipsoid with engine pods) "did not look like an
aircraft". `uav_fw_sizing` computes the dimensions and is shared by the performance model and the 3D
layout, so the drawing and the physics describe the same aircraft. `uav_fw_layout` turns them into
drawable bodies, panels and propeller discs; `uav_plot_layout` draws them in MATLAB figures.

| part | geometry |
|---|---|
| fuselage | length 2a, nose 0.38·L ahead of the wing AC. Profile: elliptic nose to 20 % of the length, constant section to 62 %, linear tail cone to 15 % radius. Volume and wetted area are integrated from the profile (Ramanujan perimeter of the b × c section) |
| wing | shoulder-mounted (root at 0.55·c), taper 0.45, unswept quarter-chord line, 3° dihedral |
| horizontal tail | area S_h = V_H·S·MAC/l_t, AR 4.5, taper 0.6 |
| vertical tail | area S_v = V_V·S·b/l_t, AR 1.5, taper 0.55, leading edge swept 35° |
| tail arm l_t | the tail root trailing edge sits at the fuselage end, so l_t depends on the tail chord (iterated, 8 steps) |
| engines | under-slung nacelles on the wing at `engineSpan` (a second pair 0.25 semi-span further out for 4 engines), plus a nose engine when the count is odd; nacelle diameter 0.055·√kW, length 3.2 × diameter; propeller diameter 0.6·kW^0.25 |

Control surfaces (standard span/chord fractions; **layout only**, not modelled aerodynamically beyond
the tail volumes):

| surface | span | chord fraction |
|---|---|---|
| ailerons | 60–95 % of the semi-span | 25 % |
| flaps | fuselage side to 58 % of the semi-span | 28 % |
| elevators | 5–95 % of the tail semi-span | 35 % |
| rudder | 5–95 % of the fin height | 35 % |

## Fixed-wing piston performance model (`matlab/uav_perf_fixedwing.m`, v2: analytical)

Vectorised over the population. The constants are in `uav_model_constants.m` (struct `K.fw`), the
dimensions come from `uav_fw_sizing.m`.
* **Fuselage:** volume and wetted area from the profile (see *Fixed-wing layout*); fineness
  f = a/√(bc); form factor FF = 1 + 60/f³ + f/400.
* **Mass** (fixed-point iteration on the take-off mass, 25 iterations):
  * fuselage = (4 kg/m² + (1 + 0.6) × 1600 kg/m³ × t) × S_fus (areal structure floor plus skin and frames)
  * engines = 0.9 kg/kW × installed power × (1 + 0.3·turboAlt/10 km)
  * wing = 4 kg/m² × S × (AR/10)^0.8 × (m_TO/2000 kg)^0.3 × engine relief (see `engineSpan`)
  * tail = 6 kg/m² × (S_h + S_v)
  * systems and landing gear: 10 % of m_TO; avionics: 60 kg (mission sensors count as payload)
  * empty = kStruct × (fuselage + wing + tail + systems) + engines + avionics, with kStruct = 1.0
    (see *Validation against reference aircraft*)
  * m_TO = (empty + payload)/(1 − fuelFrac), capped at 10⁶ kg for divergent designs
  * the end weight keeps a 10 % fuel reserve, which is not used for range or endurance
* **Drag polar:** CD = CD0 + k·CL², with k = 1/(π·e·AR) and e = 0.8.
  CD0 = [Cf·(FF·S_fus + 1.1·2.05·S + 1.05·2.05·(S_h + S_v) + 1.25·S_nac)/S + 0.004] × trim, with
  Cf = 0.004, S_nac the nacelle wetted area, and trim = 1 + |cgY| + 0.5·|SM − 0.10| (trim drag grows
  either side of SM 0.10, so `cgX` and `hTailVol` always matter).
* **Propulsion:** thrust power = P_inst·lapse(h)·η, with η = 0.8 × propeller/fuselage interference
  (see `engineSpan`) × thrust-line trim 1/(1 + 0.8·|z_engine/c − cgZ|). Full power up to `turboAlt`,
  then the **Gagg–Ferrar** lapse 1.132·σ′ − 0.132, where σ′ = ρ(h)/ρ(turboAlt), clamped to [0, 1].
* **Slowest usable speed:** max(minimum-power speed, 1.2 × stall speed), with CLmax = 1.5.
* **Service ceiling** (at take-off weight): the highest h at which power available − power required at
  the slowest usable speed ≥ W × 0.5 m/s (the climb reserve), and that speed is below **Mach 0.6**
  (propeller limit).
* **Cruise altitude** h_c = min(requested altitude, ceiling). Speed, range and endurance are evaluated
  there, so a design that misses the ceiling slightly still gets a gradient. The altitude deviation
  already penalises the shortfall.
* **Max speed** at h_c: bisection on P_req(V) = P_av between the slowest usable speed and the Mach 0.6
  cap. It is 0 if the aircraft cannot fly level there.
* **Range:** Breguet for propeller aircraft, R = η/(bsfc·g)·(L/D)·ln(W0/W1), with bsfc = 0.25 kg/kWh
  (heavy-fuel piston at altitude). L/D is taken at the minimum-drag speed at the mean weight √(W0·W1), clamped to
  [slowest usable speed, V_max].
* **Endurance:** propeller Breguet endurance η/(bsfc·g)·CL^1.5/CD·√(2ρS)·(W1^−½ − W0^−½), flown at the
  design wind speed (clamped to [slowest usable speed, V_max]).
* **Payload capability:** the heaviest weight that still holds the requested altitude with the climb
  reserve (bisection), minus the empty and fuel mass. It is capped at 1.2 × the design payload, because
  the structure is sized for the requested payload.
* **Internal volume** (constraint `internalVolume`): the fuel (800 kg/m³) fills the wing tanks first
  (0.5 × 0.65 airfoil area factor × 0.12 t/c × MAC × S); the overflow plus the payload, packaged at
  250 kg/m³, must fit in 60 % of the fuselage volume. This replaced the v1 `fuelVolume` constraint
  after the optimiser found a 1.7 t aircraft carrying a 500 kg payload with no room for it.
* **Engine-out control** (constraint `engineOutControl`): the fin and rudder must hold the aircraft
  straight with the critical (outermost) engine out:
  V_V ≥ T_engine·y_critical / (CY_rud·q_mc·S·b), with T_engine = 0.03 N/W × nodePower, q_mc at
  1.2 × stall speed at sea level, and CY_rud = 0.6.
* **Static margin** = 0.43·V_H − 0.10 + cgX·a/MAC (tail contribution minus the destabilising fuselage
  term, plus the CG offset).
* **Thrust/weight** = 0.03 N/W × P_inst / W0 (static, take-off thrust).
* **Minimum skin gauge:** max(0.6 mm, q·max(b,c)·SF/(2σ)), with q = ½ρ₀V_max² (worst case: sea level), the
  cross-section radius max(b,c), SF = 1.5 and σ = 300 MPa. In practice the 0.6 mm gauge governs.
* **Cannot fly:** the sea-level power margin (including the climb reserve) at take-off weight is negative.

**Limitations:**
* No compressibility effects beyond the Mach 0.6 cap; propeller efficiency is constant.
* No take-off or landing field length, no climb or descent fuel, no icing, no weather.
* Generic statistical structure masses (wing, tail, systems); no load cases, flutter or fatigue.
* Control surfaces are drawn but not modelled; the tail is represented only by its volume
  coefficients (static margin, engine-out fin sizing, mass and drag).
* Single-point mission: range, endurance, speed and payload are evaluated independently at the
  requested altitude, not as one flown profile.
* Idealised engines: constant BSFC and a simple turbocharger lapse; no cooling or installation losses.
* Useful for comparing designs, not for sizing a real aircraft.

### Validation against reference aircraft

The model evaluated at each reference design's genome (see *Seed designs*) and its **published
payload**; values are predicted / published.

| design | payload kg | ceiling m | range km | endurance h | MTOW kg |
|---|---|---|---|---|---|
| RQ-4B Global Hawk | 1360 | 14 161 / 18 288 | 16 811 / 22 800 | 46.3 / 34 | 10 654 / 14 628 |
| TB-001 | 1200 | 5 942 / 8 000 | 4 771 / 6 000 | 24.6 / 35 | 2 864 / 2 800 |
| CH-5 | 1000 | 9 169 / 9 000 | 7 108 / 10 000 | 30.5 / 60 (30 armed) | 3 133 / 3 300 |
| Wing Loong II | 480 | 13 732 / 9 900 | 6 674 / n/a | 22.2 / 32 | 2 457 / 4 200 |

* For the piston designs (TB-001, CH-5) the predicted MTOW is within ±5 %, so the structural-mass
  factor `kStruct` stays at 1.0. A global fit over all four gives 1.46, but would make the piston
  twins 17–23 % too heavy; the jet/turboprop deviations come from the propulsion substitution (see
  below), not from the structure.
* Range and endurance are 20–30 % conservative for the piston designs. CH-5's 30.5 h matches its
  published 30 h armed endurance.
* Many reference genes are **estimates**: aspect ratios, fuselage sections, tail volumes and the
  fuel fractions of the Chinese designs. The RQ-4B (turbofan) and Wing Loong II (turboprop) are mapped
  to an equivalent piston twin, so their figures test the mapping as much as the model; for the RQ-4B
  the power and turbo altitude also sit at the upper gene bounds.

## Fitness (minimised, `matlab/uav_fitness.m`)

```
d_k   = (pred_k − req_k) / req_k          k ∈ {altitude, range, speed, payload, endurance}
dev_k = w_k · ( max(−d_k,0) + overshootFactor · max(d_k,0) )
f     = Σ dev_k + penaltyWeight · Σ violation_j + massWeight · grossMass / maxGrossMass
```

* With `overshootFactor = 1` (the default), dev_k is the plain weighted |pred − req|/req deviation
  ("best meets the requested capabilities"). Set it to 0 to treat the requirements as minimums.
* `massWeight` (default 0) rewards light designs directly: "the lightest design that meets the
  mission". Why: with `overshootFactor` > 0 on minimum-style requirements, the EA was rewarded for
  *adding* drag (an oversized fin, excess static margin) to slow the aircraft down to the requested
  speed. A mass term expresses the intended preference without that perversion.
* The constraint violations are normalised and summed:
  * `cannotFly`, supplied by the model (airship: cannot lift its own structure; fixed-wing: cannot
    hold level flight with the climb reserve at sea level)
  * shell thinner than the minimum gauge `tMin_mm` (hoop stress for the airship, skin load for the fixed-wing)
  * thrust/weight below the minimum
  * gross mass above the maximum
  * stability margin below the minimum
  * model-specific extra violations (`extraViolation`; fixed-wing: `internalVolume` and `engineOutControl`)
* All weights, `overshootFactor`, `penaltyWeight` and `massWeight` can be edited in the UI ("Fitness weights & penalties").

## Seed designs (reference UAVs)

`config/reference_designs.json` holds published reference designs for the fixed-wing model, each with
its published figures, sources and an approximate 17-gene mapping:

| id | design | mapping notes (full list in each design's `notes`) |
|---|---|---|
| `rq4b` | Northrop Grumman RQ-4B Global Hawk | single turbofan mapped to an equivalent piston twin; `nodePower` and `turboAlt` clipped to the upper bounds |
| `tb001` | Sichuan Tengden TB-001 Twin-tailed Scorpion | turbocharged piston twin (twin-boom; mapped to the conventional layout) |
| `ch5` | CASC CH-5 Rainbow | single turbocharged piston pusher mapped to an equivalent piston twin |
| `wingloong2` | AVIC/CAIG Wing Loong II | single turboprop pusher mapped to an equivalent piston twin |

* Config key `seedDesigns: [ids]` (UI: "Seed designs" checkboxes, filtered to the selected vehicle
  model). A seed for a different vehicle model, an unknown id, or more seeds than the population
  size is an error. GET `/api/references` serves the catalogue to the UI.
* Seeds (`uav_seed_designs.m`) are clipped to the current gene bounds (the clipped genes are
  recorded) and replace the first individuals of generation 1 **after** the random initial draw, so
  the RNG stream and reproducibility are unchanged.
* Each seed's rank in generation 1 is recorded (`result.seedRankGen1`, preserved through checkpoints).
* `result.seedReport` (in `result.json`, shown on the *Best design* tab) lists, per seed: its
  fitness on the current mission, its gen-1 rank, and the model's prediction at the seed's own
  published payload next to the published figures (see *Validation against reference aircraft*).

**Seeding effect** on the maritime-patrol mission (population 100, 1000 generations, seed 42, twin pinned):

| seeds | gen-1 best fitness | within 5 % of final at gen | final fitness |
|---|---|---|---|
| none | 1.033 | 530 | 0.0270 |
| all four | 0.717 (Global Hawk ranks #1 in gen 1) | 399 | 0.0263 |

## EA and operator settings (`matlab/uav_ea_run.m`)

| setting | default | notes |
|---|---|---|
| population | 100 | initialised uniformly at random within the bounds; optional seed designs replace the first individuals |
| generations | 1000 | |
| crossover | 70 % | **SBX** (η = 15, each gene crossed with p = 0.5) on parents from **tournament selection** (k = 3) |
| replication | 10 % | the top-ranked individuals are cloned unchanged (**elitism**, so the best is always kept) |
| mutation | 20 % | **Gaussian**, σ = 0.1 × gene range, per-gene probability 0.3, at least one gene per mutant |
| seed | 42 | `rng(seed, 'twister')` |

Each generation runs these steps:
1. Evaluate the population and rank it by fitness.
2. Log the best, mean and standard deviation of fitness, plus diversity (the mean normalised
   distance to the population centroid ÷ √n_genes). This goes to the MATLAB console, to
   `progress.jsonl` and to the UI.
3. Build the next generation: elites + SBX children + mutants, with sizes round(10 %·N), round(70 %·N)
   and the remainder. The rates must sum to 100 %, and the UI and MATLAB both validate this.

**Fast mode** (a UI toggle) runs with population 40 and 100 generations (`fastMode` in
`config/defaults.json`) without changing your settings. **Live display delay** (10 ms per
generation by default) only slows the loop down so it can be watched, and has no effect on results.

## Outputs (per run, in `runs/<id>/`; downloadable from the *Best design* tab)

| file | contents |
|---|---|
| `result.mat` | `result` (history table, best genome, final population, …), `cfg`, `best`, `cmp` |
| `result.json` | everything the UI shows, including `seedReport` for seeded runs |
| `history.csv` | per-generation statistics |
| `best_genome.csv` | the best genome |
| `performance.csv` | achieved vs requested |
| `final_population.csv` | the final population |
| `convergence.png`, `diversity.png`, `best_design.png`, `performance.png` | figures rendered by MATLAB |
| `report.html` | self-contained run report: parameter table, performance comparison, 3D figure, convergence plots, EA settings |

The UI also offers:
* rotating and zooming the best design in 3D, with a PNG snapshot
* a full parameter table, including node coordinates
* an achieved-vs-requested table and chart
* a **comparison** of several saved runs (overlaid convergence curves plus a side-by-side table)
* JSON import/export of the configuration
* named **mission profiles** (saved in browser localStorage, with JSON import/export)

## Mission profiles

Sample mission files live in `missions/` and can be loaded through the UI's JSON import.

* `missions/maritime_patrol.json`: a twin-piston maritime patrol UAV (`vehicleModel: "fixedwing"`):
  15 240 m (50 000 ft) ceiling, 15 000 km range, 102.9 m/s (200 kn), 30 h endurance, gross mass
  ≤ 8000 kg, static margin ≥ 0.05. The 500 kg payload (radar, AIS, EO/IR) is an **assumption**.
  The requirements are "30+ h"-style minimums: `overshootFactor` is 0 and `massWeight` is 0.1, so
  the EA looks for the *lightest* aircraft that meets them. (With both at 0 every feasible design
  scores exactly 0 and the geometry is arbitrary; the earlier `overshootFactor` 0.05 rewarded adding
  drag, see *Fitness*.) The profile also pins `nNodes` to [1.5, 2.49], which rounds to **2 engines
  (twin)**. Profiles may carry optional gene bounds like this.

### Maritime patrol test results

Fixed-wing model v2 (conventional layout), the profile above, **all four reference designs as seeds**,
population 100, 1000 generations, seed 42, run through the GUI. It took 69 s and reached **best fitness 0.0263**.
Every requirement and constraint is met:

| metric | requested | achieved |
|---|---|---|
| altitude (ceiling) | 15 240 m (50 000 ft) | 15 245 m |
| range | 15 000 km | 15 001 km |
| max speed at 15 240 m | 102.9 m/s (200 kn) | 118.1 m/s (230 kn) |
| payload | 500 kg | 502 kg |
| endurance | 30 h | 43.0 h |
| thrust/weight | ≥ 0.2 | 0.22 |
| take-off mass | ≤ 8000 kg | 2102 kg |
| static margin | ≥ 0.05 | 0.077 |
| engine-out fin (V_V ≥ required) | ≥ 0.0125 | 0.020 |
| internal volume (fuel overflow + payload) | ≤ 100 % | 100 % (active) |

The best design is a conventional **twin**:
* 8.2 m fuselage, 1.17 × 0.78 m section
* 23.2 m tapered shoulder wing, aspect ratio 30, 18.0 m²
* 2 × 74 kW turbocharged piston engines (critical altitude 13.6 km) in under-wing nacelles at 13 % semi-span
* tail: 1.47 m² horizontal tail (V_H 0.46) and a 1.83 m² swept fin (V_V 0.020)
* control surfaces: ailerons 2 × 0.62 m², flaps 2 × 1.51 m², elevators 2 × 0.23 m², rudder 0.58 m²
* masses: empty 765 kg (wing 174 kg, engines 188 kg), fuel 837 kg (fuel fraction 0.40); L/D 29.5

Files: `demo/maritime_patrol/` contains:
* MATLAB figures and report: best_design.png (the full aircraft), convergence.png, performance.png, report.html
* GUI screenshots: ui_best_design.png, ui_3d_rear.png, ui_seed_report.png, ui_live_run.png
* all data exports

**Read this result with care:**
* The optimiser drives the aspect ratio to its upper bound (30). That is sailplane territory: the
  Global Hawk is about 25 and MALE UAVs are about 15–20. The wing-mass and L/D model is probably
  optimistic there, and that is what makes such a light aircraft possible.
* For a more conservative design, lower the `aspectRatio` upper bound (e.g. to 22) in the Gene bounds panel.
* Compare with the TB-001, the closest real aircraft: a 2.8 t twin piston with a published 6 000 km range.

The same mission on the **airship** model (v1, before the energy fix) reached only 0–34 % of
range, speed and endurance. The airship model cannot fly faster than about 35 m/s, and it cannot
represent piston engines at all.

## Changing the optimisation target

* **Different vehicle:** choose the vehicle model in the UI (or set `vehicleModel`).
* **Different mission:** edit the mission requirements, or load a profile, then click Start. The EA
  re-optimises the geometry against the new targets.
* **Different priorities:** change the weights (for example set the speed weight to 0 to ignore
  speed), or lower `overshootFactor` to treat targets as minimums.
* **New requirement:**
  1. Add the field to `mission` in `config/defaults.json`.
  2. Compute the prediction in every `uav_perf_<model>.m`.
  3. Add a deviation term or a constraint in `uav_fitness.m`.
  4. Add a weight and a UI field (`FIELDS` in `web/app.js`).
* **New gene:** add it to `models.<model>.genes` in `config/defaults.json` and use it in that model's
  `uav_perf_<model>.m` (`uav_decode` exposes it as `g.<name>`). The UI picks up the bounds automatically. `test_uav` will fail if the gene is neutral.

## Reproducibility

* Same config + same seed ⇒ a bit-identical history and best genome (asserted in `test_uav`).
* Seed designs are inserted after the random initial draw, so they never shift the RNG stream; a
  seeded run is as reproducible as an unseeded one.
* Pause, the live display delay and checkpoints never draw random numbers. Resuming from a
  checkpoint restores the RNG state, so interrupted and resumed runs equal uninterrupted ones.
* Every run stores the exact config it used (`job.json`, and `config` inside `result.json` and `result.mat`).
* The landscape is multimodal, so different seeds can settle in different local optima. With the
  original stricter demo mission (350 km, 16 m/s), seeds 42/1/7/99 reached fitness 0.32/0.31/0.32/0.19.
  For hard missions, run several seeds and use the comparison view.

## Demo run (default config, airship, seed 42), in `demo/`

1000 generations with population 100, 45 s (including the 10 ms per generation display delay), **best fitness 0.0111**. Every requirement is met (re-run with airship model v1.1):

| metric | requested | achieved |
|---|---|---|
| altitude | 3000 m | 3003 m |
| range | 290 km | 288.3 km |
| speed | 14 m/s | 14.0 m/s |
| payload | 25 kg | 25.1 kg |
| endurance | 10 h | 10.0 h |
| thrust/weight | ≥ 0.2 | 0.200 |
| gross mass | ≤ 600 kg | 273.1 kg |
| stability margin | ≥ 0.08 | 0.349 |

The best design:
* envelope semi-axes a/b/c = 10.27 / 2.47 / 3.09 m (R = 4.11 m, fineness 3.7), shell 0.22 mm
* 12 thrusters of 616 W each on a ring at −19.1° latitude
* CG 0.35·c below the centre of buoyancy

Demo files:
* `demo/convergence.png`, `demo/best_design.png`, `demo/performance.png`, `demo/report.html`
* the full data exports
* UI screenshots: `demo/ui_live_run.png`, `demo/ui_best_design.png`

![best design](demo/best_design.png) ![convergence](demo/convergence.png)

## Project layout

```
config/defaults.json      single source of defaults (EA, vehicleModel, models.<name>.{label, genes}, mission, weights, fitness)
config/reference_designs.json  reference UAVs (published figures, sources, gene mapping) used as seed designs
missions/                 sample mission profiles (maritime_patrol.json)
matlab/                   uav_config, uav_decode, uav_nodes, uav_isa, uav_fitness, uav_ea_run,
                          uav_performance (model dispatcher), uav_perf_airship, uav_perf_fixedwing,
                          uav_fw_sizing (fixed-wing dimensions), uav_fw_layout (3D layout primitives),
                          uav_plot_layout (MATLAB drawing), uav_seed_designs (reference genomes),
                          uav_model_constants, uav_node_efficiency, uav_ceiling,
                          uav_design_summary, uav_bridge_run, uav_export_results, tests/test_uav
server/server.js          local bridge + static server (incl. GET /api/references); test-bridge.js integration test
web/                      index.html, style.css, app.js (UI), charts.js (canvas charts), viewer3d.js (Three.js)
runs/                     one folder per run (created at runtime)
demo/                     default-seed demo artefacts
```
