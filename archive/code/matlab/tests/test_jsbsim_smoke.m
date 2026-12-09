function test_jsbsim_smoke()
% TEST_JSBSIM_SMOKE MATLAB smoke test for JSBSim 6-DOF solver.

fprintf('=== [SMOKE TEST] JSBSim 6-DOF Flight Dynamics Engine ===\n');

opts = struct();
opts.rootDir = 'C:\JSBSim';
opts.scriptName = 'scripts/c1721.xml';
opts.simEndTime = 2.0;

res = jsbsim_run(opts);

fprintf('Exit code: %d\n', res.status);
if res.status == 0 && res.isSuccess
    fprintf('JSBSIM_SMOKE_TEST_SUCCESS: JSBSim simulation completed cleanly\n');
    fprintf('Vehicle: Cessna C-172r 6-DOF state integrated.\n');
else
    fprintf('JSBSIM_SMOKE_TEST_FAILED\n');
    disp(res.rawOutput(1:min(500, length(res.rawOutput))));
    error('JSBSim smoke test failed with status %d', res.status);
end

end
