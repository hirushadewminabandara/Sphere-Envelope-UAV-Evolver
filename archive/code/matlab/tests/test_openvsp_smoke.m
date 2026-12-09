% TEST_OPENVSP_SMOKE Verification smoke test for OpenVSP from MATLAB
fprintf('=== OpenVSP Smoke Test Starting ===\n');

addpath(fullfile(pwd, 'matlab'));

% Define trivial AngelScript for OpenVSP
scriptCode = sprintf([...
    'void main() {\n', ...
    '    Print("OPENVSP_SMOKE_TEST_SUCCESS: AngelScript engine active\\n");\n', ...
    '    string geomId = AddGeom("POD");\n', ...
    '    Print("OPENVSP_GEOM_CREATED: " + geomId + "\\n");\n', ...
    '}\n']);

[status, output, results] = openvsp_run(scriptCode);

fprintf('OpenVSP Status Code: %d\n', status);
fprintf('OpenVSP Raw Output:\n%s\n', output);

if status == 0 && contains(output, 'OPENVSP_SMOKE_TEST_SUCCESS')
    fprintf('=== OpenVSP Smoke Test PASSED ===\n');
else
    error('OpenVSP Smoke Test FAILED: non-zero exit code or missing confirmation string.');
end
