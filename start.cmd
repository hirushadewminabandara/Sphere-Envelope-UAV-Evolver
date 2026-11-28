@echo off
rem Starts the local bridge server and opens the UI. Set MATLAB_EXE / PORT beforehand to override.
cd /d "%~dp0server"
if not exist node_modules\three (
  echo Installing three.js ...
  call npm install --no-audit --no-fund || exit /b 1
)
if "%PORT%"=="" set PORT=8080
start "" http://localhost:%PORT%
node server.js
