function [status, polarData, output] = xfoil_run(airfoil, alphaSeq, Re, Mach, options)
% XFOIL_RUN Documented MATLAB Wrapper for XFOIL 6.99
%
% Syntax:
%   [status, polarData, output] = xfoil_run(airfoil, alphaSeq, Re)
%   [status, polarData, output] = xfoil_run(airfoil, alphaSeq, Re, Mach)
%   [status, polarData, output] = xfoil_run(airfoil, alphaSeq, Re, Mach, options)
%
% Description:
%   Automates 2D airfoil analysis using XFOIL from MATLAB via system().
%   Generates an automated command input script, feeds it to xfoil.exe,
%   and parses the resulting aerodynamic polar file into a MATLAB table/struct.
%   Uses short relative filenames to avoid Fortran buffer limits and space issues.
%
% Inputs:
%   airfoil  - String specifying 4- or 5-digit NACA airfoil (e.g. '0012',
%              'NACA 0012') or path to an airfoil .dat coordinate file.
%   alphaSeq - Vector of angles of attack in degrees (e.g. 0:1:6 or [-2, 0, 2, 4])
%   Re       - Reynolds number (e.g. 1e5 or 5e5). If 0 or omitted, runs inviscid.
%   Mach     - (Optional) Mach number (default: 0.0)
%   options  - (Optional) Struct with fields:
%                .xfoilExe : Path to xfoil executable (default: 'C:\XFOIL\xfoil.exe')
%                .iter     : Max boundary layer iterations (default: 100)
%                .workDir  : Working directory for input/output files (default: tempdir)
%
% Outputs:
%   status    - Exit status code (0 for success)
%   polarData - MATLAB table containing columns: [alpha, CL, CD, CDp, CM, Top_Xtr, Bot_Xtr]
%   output    - Raw text output from xfoil execution
%
% Author: Sphere-Envelope UAV Evolver Project

    if nargin < 3 || isempty(Re)
        Re = 0; % inviscid default
    end
    if nargin < 4 || isempty(Mach)
        Mach = 0.0;
    end
    if nargin < 5
        options = struct();
    end

    if ~isfield(options, 'xfoilExe')
        if exist('C:\XFOIL\xfoil.exe', 'file')
            options.xfoilExe = 'C:\XFOIL\xfoil.exe';
        else
            options.xfoilExe = 'xfoil.exe';
        end
    end
    if ~isfield(options, 'iter')
        options.iter = 100;
    end
    if ~isfield(options, 'workDir')
        options.workDir = pwd;
    end

    % Short relative filenames to prevent Fortran 80-char limit / space corruption
    tag = num2str(randi([10000, 99999]));
    cmdRel = sprintf('xcmd_%s.inp', tag);
    polRel = sprintf('xpol_%s.txt', tag);

    cmdFile = fullfile(options.workDir, cmdRel);
    polFile = fullfile(options.workDir, polRel);

    % Normalize airfoil input
    airfoilStr = upper(strtrim(airfoil));
    if startsWith(airfoilStr, 'NACA')
        nacaCode = strtrim(strrep(airfoilStr, 'NACA', ''));
        loadCmd = sprintf('NACA %s\n', nacaCode);
    elseif isfile(airfoil)
        loadCmd = sprintf('LOAD %s\n', airfoil);
    else
        loadCmd = sprintf('NACA %s\n', airfoilStr);
    end

    % Construct XFOIL command stream
    fid = fopen(cmdFile, 'w');
    if fid == -1
        error('Cannot create temporary XFOIL command file: %s', cmdFile);
    end

    fprintf(fid, 'PLOP\nG\n\n'); % Disable graphics
    fprintf(fid, '%s', loadCmd);
    fprintf(fid, 'PANE\n');
    fprintf(fid, 'OPER\n');
    if Re > 0
        fprintf(fid, 'VISC %g\n', Re);
    end
    if Mach > 0
        fprintf(fid, 'MACH %g\n', Mach);
    end
    fprintf(fid, 'ITER %d\n', options.iter);
    fprintf(fid, 'PACC\n%s\n\n', polRel); % Relative filename

    for a = alphaSeq
        fprintf(fid, 'ALFA %g\n', a);
    end

    fprintf(fid, 'PACC\n'); % Close polar file
    fprintf(fid, '\nQUIT\n');
    fclose(fid);

    % Execute via system()
    origDir = pwd;
    cd(options.workDir);

    cmd = sprintf('"%s" < "%s"', options.xfoilExe, cmdRel);
    [status, output] = system(cmd);

    cd(origDir);

    % Parse polar file
    polarData = table();
    if exist(polFile, 'file')
        try
            lines = readlines(polFile);
            startIdx = 0;
            for i = 1:length(lines)
                if contains(lines(i), '------')
                    startIdx = i + 1;
                    break;
                end
            end
            if startIdx > 0 && startIdx <= length(lines)
                rawVals = [];
                for i = startIdx:length(lines)
                    lineStr = strtrim(char(lines(i)));
                    if ~isempty(lineStr)
                        vals = sscanf(lineStr, '%f');
                        if length(vals) >= 7
                            rawVals(end+1, :) = vals(1:7)';
                        end
                    end
                end
                if ~isempty(rawVals)
                    polarData = array2table(rawVals, 'VariableNames', ...
                        {'alpha', 'CL', 'CD', 'CDp', 'CM', 'Top_Xtr', 'Bot_Xtr'});
                end
            end
        catch ME
            warning('Failed to parse polar file: %s', ME.message);
        end
    end

    % Cleanup
    if exist(cmdFile, 'file'), delete(cmdFile); end
    if exist(polFile, 'file'), delete(polFile); end
end
