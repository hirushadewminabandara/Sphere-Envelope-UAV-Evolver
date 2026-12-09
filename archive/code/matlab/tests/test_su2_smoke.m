% TEST_SU2_SMOKE Verification smoke test for SU2 from MATLAB
fprintf('=== SU2 Smoke Test Starting ===\n');

addpath(fullfile(pwd, 'matlab'));
if exist('C:\CFDTool\cfdtool-master', 'dir')
    addpath('C:\CFDTool\cfdtool-master');
    fprintf('CFDTool path added to MATLAB.\n');
end

cfgFile = fullfile(pwd, 'tools', 'su2_sample', 'quick_test.cfg');
[status, output, results] = su2_run(cfgFile);

fprintf('SU2 Exit Status Code: %d\n', status);

if status == 0 && (contains(output, 'SU2_CFD') || contains(output, 'Euler'))
    fprintf('=== SU2 Smoke Test PASSED ===\n');
    if isfield(results, 'iterations')
        fprintf('SU2 Iterations completed: %d\n', results.iterations);
    end
    if isfield(results, 'CL')
        fprintf('SU2 Lift Coefficient CL: %f\n', results.CL);
    end
else
    error('SU2 Smoke Test FAILED: non-zero exit code or execution error.');
end
