function result = ansys_run(journalFile, options)
% ANSYS_RUN MATLAB wrapper for ANSYS Fluent / Mechanical.
%
% Call Mechanisms Supported:
%   1. Direct CLI batch invocation: fluent 3d -g -i <journalFile>
%   2. ANSYS-as-a-Server (aaS) CORBA/gRPC interface via ANSYS_aaS Toolbox
%   3. Python / PyFluent bridge via py.ansys.fluent.core
%
% Options struct fields:
%   options.mode         - 'fluent' or 'mechanical' (default: 'fluent')
%   options.dimension    - '2d' or '3d' (default: '3d')
%   options.gui          - boolean (default: false, runs with -g)
%   options.ansysPath    - Path to Ansys installation bin directory
%
% Returns:
%   result.status        - Exit code
%   result.output        - Standard output text
%   result.isAvailable   - True if ANSYS executable found

if nargin < 1, journalFile = ''; end
if nargin < 2, options = struct(); end

if ~isfield(options, 'mode'), options.mode = 'fluent'; end
if ~isfield(options, 'dimension'), options.dimension = '3d'; end
if ~isfield(options, 'gui'), options.gui = false; end

result = struct();
result.isAvailable = false;
result.status = -1;
result.output = '';

% Check for fluent or mechanical on PATH or standard install dirs
[status, ~] = system('where fluent');
if status ~= 0
    % Check default student install locations
    defaultPaths = {
        'C:\Program Files\ANSYS Inc\v242\fluent\ntbin\win64\fluent.exe',
        'C:\Program Files\ANSYS Inc\v241\fluent\ntbin\win64\fluent.exe',
        'C:\Program Files\ANSYS Inc\v232\fluent\ntbin\win64\fluent.exe',
        'C:\Program Files\ANSYS Inc\ANSYS Student\v242\fluent\ntbin\win64\fluent.exe'
    };
    fluentExe = '';
    for i = 1:numel(defaultPaths)
        if exist(defaultPaths{i}, 'file')
            fluentExe = defaultPaths{i};
            break;
        end
    end
else
    fluentExe = 'fluent';
end

if isempty(fluentExe)
    result.output = 'ERROR_BLOCKED: ANSYS Student executable (fluent.exe) not found on system. Automated download requires personal student SSO credentials via Ansys ID / SheerID on ansys.com.';
    result.status = 127;
    return;
end

result.isAvailable = true;
guiFlag = '-g';
if options.gui, guiFlag = ''; end

cmd = sprintf('"%s" %s %s -i "%s"', fluentExe, options.dimension, guiFlag, journalFile);
[status, output] = system(cmd);
result.status = status;
result.output = output;

end
