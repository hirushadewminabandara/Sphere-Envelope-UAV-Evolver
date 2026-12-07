import sys
import subprocess

if len(sys.argv) < 2:
    print("Usage: python tools/run_matlab.py <matlab_expression>")
    sys.exit(1)

expr = sys.argv[1]
matlab_exe = r"C:\Program Files\MATLAB\R2026b\bin\matlab.exe"

full_cmd = f"cd('E:/project 1/Sphere-Envelope UAV Evolver'); addpath('matlab'); addpath('matlab/tests'); {expr}"
print(f"Running in MATLAB: {full_cmd}")

res = subprocess.run([matlab_exe, "-batch", full_cmd], capture_output=True, text=True)
print("=== STDOUT ===")
print(res.stdout)
if res.stderr:
    print("=== STDERR ===")
    print(res.stderr)
print(f"Exit Code: {res.returncode}")
sys.exit(res.returncode)
