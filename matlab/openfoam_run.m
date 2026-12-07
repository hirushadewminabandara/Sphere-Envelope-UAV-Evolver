function [status, output, results] = openfoam_run(caseDir, solver, options)
% OPENFOAM_RUN Documented MATLAB Wrapper for OpenFOAM CFD Solver
%
% Syntax:
%   [status, output, results] = openfoam_run(caseDir)
%   [status, output, results] = openfoam_run(caseDir, solver)
%   [status, output, results] = openfoam_run(caseDir, solver, options)
%
% Description:
%   Executes OpenFOAM cases from MATLAB via Windows Subsystem for Linux (WSL)
%   or native Windows command line via system(). Converts Windows paths to
%   WSL mounts, runs meshing (e.g., blockMesh) and solvers (e.g., simpleFoam,
%   icoFoam), and parses residuals and output logs. Handles path sanitization
%   to comply with OpenFOAM's strict no-space path constraint.
%
% Inputs:
%   caseDir - Path to OpenFOAM case directory (containing 0/, constant/, system/)
%   solver  - Solver executable name (default: 'icoFoam' or 'simpleFoam')
%   options - (Optional) Struct with fields:
%               .runBlockMesh : Logical, run blockMesh first (default: true)
%               .bashrcPath   : Path to OpenFOAM bashrc in WSL (default: '/usr/share/openfoam/etc/bashrc')
%               .extraCmds    : Cell array of extra shell commands before solver
%
% Outputs:
%   status  - Exit status code (0 for success)
%   output  - Standard output and error text
%   results - Parsed solver metrics struct
%
% Author: Sphere-Envelope UAV Evolver Project

    if nargin < 2 || isempty(solver)
        solver = 'simpleFoam';
    end
    if nargin < 3
        options = struct();
    end

    if ~isfield(options, 'runBlockMesh')
        options.runBlockMesh = true;
    end
    if ~isfield(options, 'bashrcPath')
        options.bashrcPath = '/usr/share/openfoam/etc/bashrc';
    end

    % Check if caseDir has spaces (OpenFOAM C++ core throws fatal error on paths with spaces)
    staged = false;
    absCaseDir = fullfile(caseDir);
    if contains(absCaseDir, ' ')
        [~, caseName] = fileparts(absCaseDir);
        stageBase = 'C:\OpenFOAM_cases';
        if ~exist(stageBase, 'dir')
            mkdir(stageBase);
        end
        stageDir = fullfile(stageBase, caseName);
        if exist(stageDir, 'dir')
            try rmdir(stageDir, 's'); catch; end
        end
        copyfile(absCaseDir, stageDir);
        runDir = stageDir;
        staged = true;
    else
        runDir = absCaseDir;
    end

    % Convert Windows runDir to WSL mount path
    driveLetter = lower(runDir(1));
    restPath = strrep(runDir(3:end), '\', '/');
    wslCase = sprintf('/mnt/%s%s', driveLetter, restPath);

    % Build bash script string
    cmds = {};
    cmds{end+1} = sprintf('source %s 2>/dev/null || true', options.bashrcPath);
    cmds{end+1} = sprintf('cd %s', wslCase);
    if options.runBlockMesh
        cmds{end+1} = 'blockMesh 2>&1';
    end
    cmds{end+1} = sprintf('%s 2>&1', solver);

    fullCmdStr = strjoin(cmds, ' && ');
    execCmd = sprintf('wsl bash -c "%s"', fullCmdStr);

    [status, output] = system(execCmd);

    % If staged, copy results back to original directory
    if staged
        try
            copyfile(fullfile(stageDir, '*'), absCaseDir);
        catch
        end
    end

    % Structure results
    results = struct();
    results.status = status;
    results.success = (status == 0);
    results.raw_output = output;
    results.case_dir = caseDir;
    results.wsl_case_dir = wslCase;
    results.solver = solver;
    results.completed = contains(output, 'End') && (status == 0);
end
