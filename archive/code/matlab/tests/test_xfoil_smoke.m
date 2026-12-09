% TEST_XFOIL_SMOKE Verification smoke test for XFOIL from MATLAB
fprintf('=== XFOIL Smoke Test Starting ===\n');

addpath(fullfile(pwd, 'matlab'));

% Run polar for NACA 0012 at Re = 500,000 for alpha = 0, 2, 4, 6 deg
alphas = [0, 2, 4, 6];
Re = 5e5;
[status, polarData, output] = xfoil_run('NACA 0012', alphas, Re);

fprintf('XFOIL Exit Status Code: %d\n', status);

if status == 0 && ~isempty(polarData) && height(polarData) > 0
    fprintf('=== XFOIL Smoke Test PASSED ===\n');
    fprintf('Polar points successfully computed: %d\n', height(polarData));
    disp(polarData);
else
    fprintf('XFOIL raw output:\n%s\n', output);
    error('XFOIL Smoke Test FAILED: non-zero exit code or empty polar table.');
end
