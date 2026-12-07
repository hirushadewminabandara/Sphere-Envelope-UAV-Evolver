# Solver Toolchain - Install & MATLAB-Call Notes (Sphere-Envelope UAV Evolver v5)

One-pass install + verification performed 2026-12-06, Windows 11 x64, MATLAB R2026b
(`C:\Program Files\MATLAB\R2026b`). Every PASSED row was verified by running a smoke
test *from inside MATLAB* (`matlab -batch`), not just from the shell.

Smoke tests live in `matlab/tests/test_*_smoke.m`; wrappers in `matlab/*.m`.
Run tests by name from the project root (they use pwd-relative paths; do NOT use
`run()` on them - `run()` cd's into the script folder and breaks `fullfile(pwd,...)`):

```matlab
cd('E:\project 1\Sphere-Envelope UAV Evolver')
addpath('matlab', 'matlab\tests')
test_openvsp_smoke   % etc.
```

## Summary table

| Tool | Version installed | Install path | MATLAB call mechanism | Smoke-test result | MCP installed? | Notes |
|---|---|---|---|---|---|---|
| OpenVSP / VSPAero | 3.57.1 (zip distro) | `C:\OpenVSP` | `openvsp_run.m` -> `system('"C:\OpenVSP\vsp.exe" -script tmp.vspscript')` | **PASSED** (AngelScript engine active, POD geom created) | Y - `openvsp-mcp` 0.2.0 | vsp.exe on user PATH; also `vspscript.exe` not present, wrapper falls back to vsp.exe |
| SU2 | v8.6.0 "Harrier" | `C:\SU2` | `su2_run.m` -> `system('SU2_CFD.exe cfg.cfg')`; CFDTool at `C:\CFDTool\cfdtool-master` (auto-addpath in test) | **PASSED** (NACA0012 Euler case, exit 0) | Y - `su2-mcp` 0.5.0 | `C:\SU2\bin` on user PATH |
| OpenFOAM | 7 (1912, Ubuntu pkg) | WSL2 Ubuntu (`wsl -e`) | `openfoam_run.m` -> `system('wsl -e bash ... icoFoam')` | **PASSED** (icoFoam cavity via MATLAB, exit 0) | N - Foam-Agent sources only (`tools/Foam-Agent-main`), not a server | Native-Windows build skipped per disk constraints; WSL route works from MATLAB |
| XFOIL | 6.99 | `C:\XFOIL` | `xfoil_run.m` -> scripted `xfoil.exe` stdin via `system()`, parses polar | **PASSED** (NACA 0012, Re=5e5, alphas 0/2/4/6 deg, 4 polar rows) | Y - `xfoil-mcp` 0.1.1 | `C:\XFOIL` on user PATH |
| JSBSim | 1.3.3 (build 2002, Oct 2026) | `C:\JSBSim` | `jsbsim_run.m` -> `system('JSBSim.exe script.xml')`; S-function sources in `C:\JSBSim\matlab` (mex build needs a compiler - none installed) | **PASSED** (C-172 6-DOF, 2 s run, clean exit) | Y - `jsbsim-mcp` (Flask app in `tools/jsbsim-mcp-main`, deps installed) | `C:\JSBSim` on user PATH; Python `jsbsim` 1.3.3 also installed in solver-mcp venv |
| ANSYS Student | NOT INSTALLED | - | wrapper `ansys_run.m` ready (Fluent journal via `system()`) | **BLOCKED - DISK** | N | Needs ~27 GB zip + ~30 GB extract + ~25 GB install; machine has C: 29 GB / E: 35 GB free. Physically impossible without freeing 30+ GB. |
| Abaqus Student | NOT INSTALLED | - | wrapper `abaqus_run.m` ready (`abaqus job=x input=x.inp interactive`) | **BLOCKED - AUTH** | N (per spec: no MCP for SE) | Download is behind DS Passport / 3DS Academy student login (only the user can pass). Note: 6.14 SE is no longer distributed; edu.3ds.com currently offers SE 2019-2024. |
| Dakota | 7.0 (Nov 2026, rev 550b8f540) | `C:\Dakota\7.0.0` | Black-box file interface + MATLAB COM driver: `dakota -i dakota_matlab_rosenbrock.in` with `matlab_rosen_bb_simulator.vbs` -> MATLAB `rosenbrock.m` | **PASSED** - Rosenbrock converged: x=(0.99973, 0.99947), f=7.7e-08, 91 obj evals / 30 gradient evals, all via MATLAB COM | N per spec (none exists) | `C:\Dakota\7.0.0\bin` on user PATH; example staged at `C:\Dakota\rosen_conv_test` |

## Exact call syntax (verified)

### OpenVSP (from MATLAB)
```matlab
[status, output, results] = openvsp_run(scriptCodeOrFile);
% options: .vspPath ('C:\OpenVSP'), .workDir, .keepScript
% shell form: system('"C:\OpenVSP\vsp.exe" -script "file.vspscript"')
```

### SU2 (from MATLAB)
```matlab
[status, output, results] = su2_run('tools\su2_sample\quick_test.cfg', options);
% options.workDir -> cd() before system() call
% shell form: system('"C:\SU2\bin\SU2_CFD.exe" config.cfg')   (run from case dir)
```

### OpenFOAM (from MATLAB, WSL2)
```matlab
opts = struct('runBlockMesh', true);
[status, output, results] = openfoam_run('tools\openfoam_sample\cavity', 'icoFoam', opts);
% stages case to temp dir, then: system('wsl -e bash -c "... icoFoam ... > log"')
```

### XFOIL (from MATLAB)
```matlab
[status, polarData, output] = xfoil_run('NACA 0012', [0 2 4 6], 5e5);
% polarData: table(alpha, CL, CD, CDp, CM, Top_Xtr, Bot_Xtr)
```

### JSBSim (from MATLAB)
```matlab
opts = struct('rootDir', 'C:\JSBSim', 'scriptName', 'scripts/c1721.xml', 'simEndTime', 2.0);
result = jsbsim_run(opts);   % result.status==0 && result.isSuccess == clean run
```

### Dakota (from MATLAB / MATLAB as analysis driver)
File-based black-box (the officially supported Windows route; Dakota 7.0 Windows
binaries ship no Python API):
```
dakota -i dakota_matlab_rosenbrock.in -o dakota.out
% driver chain: Dakota -> cscript matlab_rosen_bb_simulator.vbs
%   -> MATLAB COM Automation Server -> matlab_rosen_wrapper.m -> results.out.N
% MATLAB-side: write params.in.N, Dakota reads results.out.N (files in study dir)
```
Verified run: 30 iterations, 91 objective evaluations through MATLAB COM,
converged to f = 7.7e-08 at (1, 1) (Rosenbrock optimum).

## MCP layer (optional convenience - all working)

Single venv: `C:\Users\ACER\solver-mcp\venv` (Python 3.12.14, uv-managed).

| MCP server | Version | Entry point | Status |
|---|---|---|---|
| openvsp-mcp | 0.2.0 | `...\Scripts\openvsp-mcp.exe` (--transport stdio/sse/streamable-http) | executes OK |
| su2-mcp | 0.5.0 | `...\Scripts\su2-mcp.exe` (+ `su2-mcp-check.exe` runtime check OK) | executes OK |
| xfoil-mcp | 0.1.1 | `...\Scripts\xfoil-mcp.exe` | executes OK |
| jsbsim-mcp | local (`tools\jsbsim-mcp-main`) | `python app.py` (Flask; needs `jsbsim` + `flask`, both installed) | deps OK, app not started |

`ansys-fluent-mcp`, `abaqus-mcp`: not installed - respective solvers absent
(abaqus-mcp additionally requires Abaqus >= 2019, excluded by spec for SE).

## Failures / blockers (verbatim context)

1. **ANSYS Student - BLOCKED (disk space).** No installer was run. Space required by
   the single monolithic student zip (extract -> setup): ~27 GB download + ~30 GB
   extraction + ~25 GB installed. Free space at install time: C: 29 GB, E: 35 GB.
   Even zip-only on E: leaves no room for extraction. Cache cleanup (npm/pip/uv/temp)
   already reclaimed ~8 GB on C: this session. Needs 30+ GB freed on one drive, or an
   external/network drive, before the download (https://ansys.synopsys.com/academic/students/ansys-student)
   and install can proceed. `ansys_run.m` + `test_ansys_smoke.m` are ready for when it lands.

2. **Abaqus Student Edition - BLOCKED (authentication).** The download is gated behind
   DS Passport / 3DS Academy login with student verification
   (https://edu.3ds.com -> get-software -> Abaqus Student Edition). No public direct
   link exists (UPM course mirror unreachable from this network; HEAD requests to
   download.ansys.com stalled). Also: the spec pins 6.14-2 SE, but 3DS no longer
   distributes 6.14 - current SE offerings are 2019-2024 (newer SE would actually
   unlock abaqus-mcp; spec forbids relying on it either way). Once the user downloads
   the SE installer (1.77 GB for 6.14-2), install to E: is feasible (~7 GB) and
   `abaqus_run.m` + `test_abaqus_smoke.m` are ready.

3. **JSBSim S-function compile - DEFERRED.** `C:\JSBSim\matlab\JSBSimSimulinkCompile.m`
   requires a MEX-compatible C++ compiler; none installed (no MSVC/MinGW found).
   The `system()` route is fully verified and is the documented Windows path; the
   S-function is an optional Simulink convenience.

4. **MATLAB note for future test runs:** invoke smoke tests by NAME with project root
   as cwd (`cd root; addpath matlab, matlab\tests; test_su2_smoke`). Calling
   `run('matlab\tests\test_su2_smoke.m')` breaks the pwd-relative sample paths
   (run() changes folder to the script's dir). OpenVSP/XFOIL tests are path-agnostic
   and pass either way.
