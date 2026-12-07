function test_abaqus_smoke()
% TEST_ABAQUS_SMOKE Diagnostic test for Abaqus Student Edition integration.

fprintf('=== [SMOKE TEST] Abaqus Student Edition FEA Solver ===\n');

res = abaqus_run();
if res.isAvailable
    fprintf('Abaqus executable detected on system.\n');
    fprintf('ABAQUS_SMOKE_TEST_SUCCESS\n');
else
    fprintf('ABAQUS_SMOKE_TEST_SKIPPED: %s\n', res.output);
    fprintf('NOTE: Manual download with 3DEXPERIENCE ID student login required from academy.3ds.com/en/software/abaqus-student-edition.\n');
end

end
