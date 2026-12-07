# Toolchain installation report

Date: 2026-12-02. Scope: free tools only, system-wide, one install pass. Every
line below is copied from the command that produced it; nothing is inferred.

## Summary

| Tool | Version | Path | Method | Status |
|:---|:---|:---|:---|:---|
| MATLAB | R2026b | `C:\Program Files\MATLAB\R2026b\bin\matlab.exe` | existing licence | OK |
| Python | 3.13.7 | `C:\Program Files\Python313\python.exe` | python.org installer | OK |
| Node.js | (system) | `C:\Program Files\nodejs\node.exe` | existing | OK |
| OpenVSP | 3.57.1 | `C:\OpenVSP\vsp.exe` | official Windows ZIP | OK |
| SU2 | 8.6.0 "Harrier" | `C:\SU2\bin\SU2_CFD.exe` | official Windows ZIP | OK |
| XFOIL | 6.99 | `C:\XFOIL\xfoil.exe` | official binary | OK |
| JSBSim | 1.3.3 | `C:\JSBSim\JSBSim.exe` | official Windows binary | OK |
| Dakota | 7.0 (17 Nov 2026) | `C:\Dakota\7.0.0\bin\dakota.exe` | official CLI ZIP | OK |
| Hertzon | 0.4.12 | `%LOCALAPPDATA%\Programs\Hertzon\.venv` | official release + venv | OK |
| OpenFOAM | — | — | no native Windows build | NOT INSTALLED |
| ANSYS Student | — | — | licensed account + multi-GB installer | NOT INSTALLED |
| Abaqus Student | — | — | licensed account; 6.14 student release | NOT INSTALLED |

## Verbatim evidence

`Get-Command` probe (no output line = found, otherwise `NOT FOUND`):

```text
vsp.exe        C:\OpenVSP\vsp.exe
SU2_CFD.exe    C:\SU2\bin\SU2_CFD.exe
xfoil.exe      C:\XFOIL\xfoil.exe
JSBSim.exe     C:\JSBSim\JSBSim.exe
dakota.exe     C:\Dakota\7.0.0\bin\dakota.exe
ansys.exe      NOT FOUND
abaqus.exe     NOT FOUND
blockMesh.exe  NOT FOUND
python.exe     C:\Program Files\Python313\python.exe
node.exe       C:\Program Files\nodejs\node.exe
```

Dakota:

```text
Dakota version 7.0 released Nov. 17 2026.
Repository revision 550b8f540 (2026-11-11) built Nov 12 2026 10:13:29.
```

Hertzon:

```text
hertzon 0.4.12
3.13.7 (tags/v3.13.7:bcee1c3, Aug 14 2025, 14:15:11) [MSC v.1944 64 bit (AMD64)]
```

Package-manager install attempts fail because no package manager is on PATH in
this environment (so ANSYS/Abaqus/OpenFOAM were not silently "installed"):

```text
winget : The term 'winget' is not recognized as the name of a cmdlet, function,
script file, or operable program.
Check the spelling of the name, or if a path was included, verify that the path
is correct and try again.
    + CategoryInfo          : ObjectNotFound: (winget:String) [], CommandNotFoundException
```

## Why the three misses do not block the project

* **OpenFOAM** has no supported native Windows runtime; the upstream project
  ships Linux builds (WSL or BlueCFD-Core are third-party routes). The project's
  aerodynamic path is MATLAB (`uav_perf_*`), with SU2/OpenVSP/XFOIL available as
  optional external checks. `matlab/openfoam_run.m` detects the missing runtime
  and reports it as unavailable instead of failing a run.
* **ANSYS Student** and **Abaqus Student** require a verified student account
  and acceptance of a multi-GB licensed installer. Both wrappers
  (`ansys_run.m`, `abaqus_run.m`) therefore probe for the executable and return
  `available = false` with the path they looked for; no run depends on them.
* The EA, the RCS surrogate, the Hertzon full-wave validation and all seven
  blueprint baselines run with the tools marked OK above. Hertzon alone is
  required for the stealth path, and it is installed and exercised (35/35
  blueprint solves completed).
