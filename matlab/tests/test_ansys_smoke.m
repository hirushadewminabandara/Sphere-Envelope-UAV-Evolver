function test_ansys_smoke()
% TEST_ANSYS_SMOKE Diagnostic test for ANSYS Student integration.

fprintf('=== [SMOKE TEST] ANSYS Student (Fluent / Mechanical) ===\n');

res = ansys_run();
if res.isAvailable
    fprintf('ANSYS executable detected on system.\n');
    fprintf('ANSYS_SMOKE_TEST_SUCCESS\n');
else
    fprintf('ANSYS_SMOKE_TEST_SKIPPED: %s\n', res.output);
    fprintf('NOTE: Manual download with student credentials required from ansys.com/academic/students/ansys-student.\n');
end

end
