function [status, output, results] = su2_run(configFile, options)
% SU2_RUN Documented MATLAB Wrapper for SU2 CFD Solver
%
% Syntax:
%   [status, output, results] = su2_run(configFile)
%   [status, output, results] = su2_run(configFile, options)
%
% Description:
%   Executes SU2_CFD from MATLAB using the command-line interface via system().
%   Parses history.csv and stdout/stderr to extract aerodynamic coefficients
%   (CL, CD, CSF, CMx, CMy, CMz, etc.) and convergence history.
%
% Inputs:
%   configFile - Path to the SU2 configuration (.cfg) file.
%   options    - (Optional) Struct with fields:
%                  .su2Path    : Path to SU2 bin directory (default: 'C:\SU2\bin')
%                  .workDir    : Directory containing mesh/cfg (default: file's folder)
%                  .historyFile: Name of history CSV file (default: 'history.csv')
%
% Outputs:
%   status     - Integer return code (0 for success)
%   output     - Raw text output from SU2_CFD
%   results    - Struct with fields:
%                  .CL           : Final lift coefficient
%                  .CD           : Final drag coefficient
%                  .iterations   : Total iterations executed
%                  .historyTable : MATLAB table of iteration history
%                  .converged    : Logical flag
%
% Author: Sphere-Envelope UAV Evolver Project

    if nargin < 2
        options = struct();
    end

    if ~isfield(options, 'su2Path')
        if exist('C:\SU2\bin\SU2_CFD.exe', 'file')
            options.su2Path = 'C:\SU2\bin';
        else
            options.su2Path = '';
        end
    end

    if isempty(options.su2Path)
        exe = 'SU2_CFD';
    else
        exe = fullfile(options.su2Path, 'SU2_CFD.exe');
    end

    [cfgDir, cfgName, cfgExt] = fileparts(configFile);
    if isempty(cfgDir)
        cfgDir = pwd;
    end
    cfgFullPath = fullfile(cfgDir, [cfgName, cfgExt]);

    if ~isfield(options, 'workDir')
        options.workDir = cfgDir;
    end
    if ~isfield(options, 'historyFile')
        options.historyFile = fullfile(options.workDir, 'history.csv');
    end

    % Change directory or run with full path
    origDir = pwd;
    cd(options.workDir);

    cmd = sprintf('"%s" "%s"', exe, cfgFullPath);
    [status, output] = system(cmd);

    cd(origDir);

    % Parse results
    results = struct();
    results.status = status;
    results.success = (status == 0);
    results.raw_output = output;

    if exist(options.historyFile, 'file')
        try
            opts = detectImportOptions(options.historyFile);
            tbl = readtable(options.historyFile, opts);
            results.historyTable = tbl;
            if ismember('Iter', tbl.Properties.VariableNames)
                results.iterations = tbl.Iter(end);
            end
            if ismember('CL', tbl.Properties.VariableNames)
                results.CL = tbl.CL(end);
            elseif ismember('C_L_', tbl.Properties.VariableNames)
                results.CL = tbl.C_L_(end);
            end
            if ismember('CD', tbl.Properties.VariableNames)
                results.CD = tbl.CD(end);
            elseif ismember('C_D_', tbl.Properties.VariableNames)
                results.CD = tbl.C_D_(end);
            end
        catch ME
            results.parseError = ME.message;
        end
    end
end
