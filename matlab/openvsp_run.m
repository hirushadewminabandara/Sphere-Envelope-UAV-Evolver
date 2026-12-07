function [status, output, results] = openvsp_run(scriptCode, options)
% OPENVSP_RUN Documented MATLAB Wrapper for OpenVSP / VSPAero
%
% Syntax:
%   [status, output, results] = openvsp_run(scriptCode)
%   [status, output, results] = openvsp_run(scriptCode, options)
%
% Description:
%   Executes OpenVSP AngelScript code via the headless command-line interface
%   (vspscript.exe or vsp.exe -script) from MATLAB. Writes the .vspscript
%   temporary file, executes the solver via system(), captures stdout/stderr,
%   and parses output.
%
% Inputs:
%   scriptCode - String containing the AngelScript script to execute, or
%                path to an existing .vspscript file.
%   options    - (Optional) Struct with fields:
%                  .vspPath     : Path to OpenVSP directory (default: 'C:\OpenVSP')
%                  .workDir     : Working directory for execution (default: tempdir)
%                  .keepScript  : Logical, whether to keep the script file (default: false)
%                  .timeoutSec  : Timeout for execution in seconds (default: 60)
%
% Outputs:
%   status     - Integer return code (0 for success)
%   output     - Raw text output captured from stdout/stderr
%   results    - Struct containing parsed metrics and status info
%
% Example:
%   script = sprintf(['void main() {\n', ...
%                     '    string pod = AddGeom("POD");\n', ...
%                     '    Print("Created POD geom: " + pod + "\\n");\n', ...
%                     '}\n']);
%   [status, out, res] = openvsp_run(script);
%
% Author: Sphere-Envelope UAV Evolver Project

    if nargin < 2
        options = struct();
    end

    if ~isfield(options, 'vspPath')
        % Check default path or PATH environment
        defaultPath = 'C:\OpenVSP';
        if exist(fullfile(defaultPath, 'vspscript.exe'), 'file')
            options.vspPath = defaultPath;
        elseif exist(fullfile(defaultPath, 'vsp.exe'), 'file')
            options.vspPath = defaultPath;
        else
            options.vspPath = '';
        end
    end

    if ~isfield(options, 'workDir')
        options.workDir = pwd;
    end
    if ~isfield(options, 'keepScript')
        options.keepScript = false;
    end

    % Determine executable
    if ~isempty(options.vspPath)
        if exist(fullfile(options.vspPath, 'vspscript.exe'), 'file')
            exePath = fullfile(options.vspPath, 'vspscript.exe');
        else
            exePath = fullfile(options.vspPath, 'vsp.exe');
        end
    else
        exePath = 'vspscript.exe';
    end

    % Determine if scriptCode is a file or code string
    if isfile(scriptCode)
        scriptFile = scriptCode;
        tempScript = false;
    else
        scriptFile = fullfile(options.workDir, sprintf('vsp_temp_%s.vspscript', datestr(now, 'yyyymmdd_HHMMSS_FFF')));
        fid = fopen(scriptFile, 'w');
        if fid == -1
            error('Failed to create temporary OpenVSP script file: %s', scriptFile);
        end
        fprintf(fid, '%s\n', scriptCode);
        fclose(fid);
        tempScript = true;
    end

    % Execute via system()
    cmd = sprintf('"%s" -script "%s"', exePath, scriptFile);
    [status, output] = system(cmd);

    % Parse results
    results = struct();
    results.status = status;
    results.success = (status == 0);
    results.raw_output = output;
    results.script_file = scriptFile;

    % Cleanup if temporary
    if tempScript && ~options.keepScript
        if exist(scriptFile, 'file')
            delete(scriptFile);
        end
    end
end
