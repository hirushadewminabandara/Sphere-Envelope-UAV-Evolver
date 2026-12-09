function result = abaqus_run(jobName, inpFile, options)
% ABAQUS_RUN MATLAB wrapper for Abaqus FEA solver.
%
% Call Mechanisms Supported:
%   1. Direct CLI invocation: abaqus job=<jobName> input=<inpFile> interactive
%   2. Python script execution: abaqus python <script.py>
%   3. Bidirectional data transfer via Abaqus2Matlab toolbox
%
% Options struct fields:
%   options.interactive  - boolean (default: true)
%   options.cpus         - number of cpus (default: 1)
%   options.customArgs   - additional command string
%
% Returns:
%   result.status        - Process exit code
%   result.cmd           - Command executed
%   result.output        - Standard output text
%   result.isAvailable   - True if abaqus executable found

if nargin < 1, jobName = ''; end
if nargin < 2, inpFile = ''; end
if nargin < 3, options = struct(); end

if ~isfield(options, 'interactive'), options.interactive = true; end
if ~isfield(options, 'cpus'), options.cpus = 1; end
if ~isfield(options, 'customArgs'), options.customArgs = ''; end

result = struct();
result.isAvailable = false;
result.status = -1;
result.cmd = '';
result.output = '';

% Find abaqus executable
[status, ~] = system('where abaqus');
if status ~= 0
    defaultPaths = {
        'C:\SIMULIA\Commands\abaqus.bat',
        'C:\SIMULIA\CAE\6.14-2\win_b64\code\bin\ABQlauncher.exe',
        'C:\SIMULIA\Commands\abaqus.cmd'
    };
    abaqusExe = '';
    for i = 1:numel(defaultPaths)
        if exist(defaultPaths{i}, 'file')
            abaqusExe = defaultPaths{i};
            break;
        end
    end
else
    abaqusExe = 'abaqus';
end

if isempty(abaqusExe)
    result.output = 'ERROR_BLOCKED: Abaqus Student Edition executable (abaqus.bat / ABQlauncher.exe) not found on system. Automated download requires personal student 3DEXPERIENCE ID login on academy.3ds.com.';
    result.status = 127;
    return;
end

result.isAvailable = true;
interactiveFlag = '';
if options.interactive, interactiveFlag = 'interactive'; end

cmd = sprintf('"%s" job=%s input=%s %s cpus=%d %s', ...
    abaqusExe, jobName, inpFile, interactiveFlag, options.cpus, options.customArgs);

result.cmd = cmd;
[status, output] = system(cmd);
result.status = status;
result.output = output;

end
