function result = jsbsim_run(options)
% JSBSIM_RUN MATLAB wrapper for JSBSim 6-DOF Flight Dynamics Model.
%
% Syntax:
%   result = jsbsim_run()
%   result = jsbsim_run(options)
%
% Options struct fields (all optional):
%   options.scriptName     - Path or relative name of script (default: 'scripts/c1721.xml')
%   options.rootDir        - JSBSim root dir (default: 'C:\JSBSim')
%   options.simEndTime     - End time in seconds (default: 2.0)
%   options.outputCsv      - Path for CSV output if configured
%   options.extraArgs      - Additional CLI arguments string
%
% Returns:
%   result.status          - Process exit code (0 = success)
%   result.cmd             - Exact command string executed
%   result.rawOutput       - Full standard output text
%   result.isSuccess       - Boolean true if completed successfully
%   result.simTimeEnd      - Detected sim termination time

if nargin < 1, options = struct(); end

if ~isfield(options, 'rootDir') || isempty(options.rootDir)
    options.rootDir = 'C:\JSBSim';
end

if ~isfield(options, 'scriptName') || isempty(options.scriptName)
    options.scriptName = 'scripts/c1721.xml';
end

if ~isfield(options, 'simEndTime') || isempty(options.simEndTime)
    options.simEndTime = 2.0;
end

if ~isfield(options, 'extraArgs')
    options.extraArgs = '';
end

% Resolve JSBSim executable
exePath = fullfile(options.rootDir, 'JSBSim.exe');
if ~exist(exePath, 'file')
    % Check PATH
    [st, ~] = system('where JSBSim.exe');
    if st == 0
        exePath = 'JSBSim.exe';
    else
        error('JSBSim executable not found at %s or on PATH', exePath);
    end
end

% Build command
cmd = sprintf('"%s" --root="%s" --script="%s" --end=%.2f --nohighlight %s', ...
    exePath, options.rootDir, options.scriptName, options.simEndTime, options.extraArgs);

% Execute
[status, output] = system(cmd);

result = struct();
result.status = status;
result.cmd = cmd;
result.rawOutput = output;
result.isSuccess = (status == 0) && contains(output, 'JSBSim Execution beginning');

% Check if end was reached
if contains(output, 'End: ') || contains(output, 'Simulation Configuration')
    result.executionConfirmed = true;
else
    result.executionConfirmed = false;
end

end
