function [sigmaLin, rep] = uav_rcs_hertzon(X, cfg, opts)
%UAV_RCS_HERTZON Run the Hertzon full-wave RCS driver for genome rows X.
%   [sigmaLin, rep] = uav_rcs_hertzon(X, cfg, opts)
%
%   X        N x nGenes genome rows (airship / sphere-envelope model)
%   sigmaLin N x A monostatic RCS in m^2 at cfg.stealth.aspectAngles_deg
%   rep      driver metadata, errors, per-sample timing, solver version
%
%   Requires the Hertzon Python environment (installed by Hertzon-Setup).
%   The driver is matlab/rcs/uav_rcs_hertzon.py; see its docstring for the
%   electrical-scaling argument that keeps each FEM solve bounded.

if nargin < 3, opts = struct(); end
here = fileparts(mfilename('fullpath'));
py = hertzonPython(cfg);
if isempty(py)
    error('uav:rcs:hertzon', ['Hertzon Python environment not found. Install Hertzon from ' ...
        'https://github.com/c8501024/Hertzon/releases and set HERTZON_PYTHON if it is not in the default location.']);
end
st = cfg.stealth;
angles = double(st.aspectAngles_deg(:)');
g = uav_decode(X, cfg);
work = tempname;
mkdir(work);
job.samples = cell(1, size(X, 1));
for k = 1:size(X, 1)
    s = struct('id', k, 'a', g.a(k), 'b', g.b(k), 'c', g.c(k), 'angles_deg', angles);
    job.samples{k} = s;
end
job.frequency_GHz = st.frequency_GHz;
job.kaModel = st.kaModel;
job.template = fullfile(here, 'rcs', 'SphereRCS.hzn');
job.workDir = work;
job.resultFile = fullfile(work, 'results.json');
job.maxPasses = getf(opts, 'maxPasses', 4);
job.workers = getf(opts, 'workers', 2);   % independent samples, memory-safe max 2
job.timeout_s = getf(opts, 'timeout_s', 900);
writeJson(fullfile(work, 'job.json'), job);

driver = fullfile(here, 'rcs', 'uav_rcs_hertzon.py');
cmd = sprintf('"%s" "%s" "%s"', py, driver, fullfile(work, 'job.json'));
fprintf('Hertzon RCS DoE: %d geometries x %d aspects (ka=%.1f, f=%.3g GHz)\n', ...
    size(X, 1), numel(angles), st.kaModel, st.frequency_GHz);
fprintf('  %s\n', cmd);
[rc, out] = system(cmd);
logFile = fullfile(work, 'driver.log');
writeText(logFile, out);
if rc ~= 0
    error('uav:rcs:hertzon', 'Hertzon RCS driver failed (exit %d). Log: %s\n%s', rc, logFile, tail(out));
end
if ~isfile(job.resultFile)
    error('uav:rcs:hertzon', 'Hertzon driver produced no results.json. Log: %s', logFile);
end
R = jsondecode(fileread(job.resultFile));
S = R.samples;
if iscell(S), S = [S{:}]; end
sigmaLin = nan(size(X, 1), numel(angles));
for k = 1:numel(S)
    v = S(k).sigma_m2;
    if iscell(v), v = cell2mat(v); end
    v = double(v(:)');
    if numel(v) == numel(angles), sigmaLin(S(k).id, :) = v; end
end
if any(~isfinite(sigmaLin(:)))
    bad = find(~isfinite(sigmaLin));
    error('uav:rcs:hertzon', 'Hertzon returned no RCS for %d of %d solves. Log: %s', ...
        numel(bad), numel(sigmaLin), logFile);
end
rep = R;
rep.python = py;
rep.logFile = logFile;
rep.workDir = work;
rep.angles_deg = angles;
rep.frequency_GHz = st.frequency_GHz;
rep.kaModel = st.kaModel;
end

function py = hertzonPython(cfg)
py = '';
cand = {};
if isfield(cfg.stealth, 'hertzonPython') && ~isempty(cfg.stealth.hertzonPython)
    cand{end+1} = cfg.stealth.hertzonPython;
end
if ~isempty(getenv('HERTZON_PYTHON')), cand{end+1} = getenv('HERTZON_PYTHON'); end
la = getenv('LOCALAPPDATA');
if ~isempty(la)
    cand{end+1} = fullfile(la, 'Programs', 'Hertzon', '.venv', 'Scripts', 'python.exe');
end
cand{end+1} = 'C:\Program Files\Hertzon\.venv\Scripts\python.exe';
cand{end+1} = 'C:\Hertzon\.venv\Scripts\python.exe';
for k = 1:numel(cand)
    if isfile(cand{k}), py = cand{k}; return; end
end
end

function v = getf(s, name, def)
if isfield(s, name) && ~isempty(s.(name)), v = double(s.(name)); else, v = def; end
end

function t = tail(s)
lines = splitlines(string(s));
lines = lines(strlength(lines) > 0);
t = strjoin(lines(max(1, end - 12):end), newline);
end

function writeJson(p, s)
fid = fopen(p, 'w', 'n', 'UTF-8'); fprintf(fid, '%s', jsonencode(s)); fclose(fid);
end

function writeText(p, txt)
fid = fopen(p, 'w', 'n', 'UTF-8'); fprintf(fid, '%s', txt); fclose(fid);
end
