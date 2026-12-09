% TEST_OPENFOAM_SMOKE Verification smoke test for OpenFOAM from MATLAB
fprintf('=== OpenFOAM Smoke Test Starting ===\n');

addpath(fullfile(pwd, 'matlab'));

caseDir = fullfile(pwd, 'tools', 'openfoam_sample', 'cavity');
opts = struct();
opts.runBlockMesh = true;

[status, output, results] = openfoam_run(caseDir, 'icoFoam', opts);

fprintf('OpenFOAM Exit Status Code: %d\n', status);
if status == 0 && (contains(output, 'End') || results.completed)
    fprintf('=== OpenFOAM Smoke Test PASSED ===\n');
    fprintf('OpenFOAM tutorial cavity solved successfully via MATLAB system() route.\n');
else
    fprintf('OpenFOAM Output snippet:\n%s\n', output(1:min(length(output), 500)));
    error('OpenFOAM Smoke Test FAILED: non-zero exit code or execution error.');
end
