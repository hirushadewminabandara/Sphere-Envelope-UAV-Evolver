function [x, rep] = uav_blueprint_decode(file, cfg, label)
%UAV_BLUEPRINT_DECODE Convert the user's aircraft blueprint to one genome.
%   [x, rep] = uav_blueprint_decode(file, cfg, label)
%
%   Supported inputs (all free / already installed):
%     .json / .txt  parameter file with the sphere-envelope or semi-axis
%                   parameters (preferred: exact mapping, no approximation)
%     .stl          ASCII or binary mesh: an axis-aligned bounding box gives
%                   the three semi-axes; thickness, node layout and CG are
%                   defaults because a surface mesh carries no mass model
%     .step/.stp    text STEP file: CARTESIAN_POINT entities give the
%                   bounding box (exact geometry, no mass properties)
%     .obj          text mesh: vertex lines give the bounding box
%
%   The decoder never fabricates precision it does not have.  Every field it
%   had to assume is listed in rep.approximations and the UI shows it.  The
%   genome is clipped to the current bounds and rep.clipped names the genes.

if nargin < 3 || isempty(label), label = ''; end
if ~isfile(file), error('uav:blueprint', 'Blueprint not found: %s', file); end
[~, stem, ext] = fileparts(file);
ext = lower(ext);
if isempty(label), label = stem; end
names = {cfg.genes.name};
vals = nominalGenome(names);
approx = {};
format = ext;

switch ext
    case '.json'
        S = jsondecode(fileread(file));
        [vals, approx] = fromJson(S, vals, names);
        format = 'JSON parameter file';
    case '.stl'
        V = readStl(file);
        [vals, approx] = fromMesh(V, vals, names, 'STL mesh');
        format = 'STL mesh (bounding-box fit)';
    case '.obj'
        V = readObj(file);
        [vals, approx] = fromMesh(V, vals, names, 'OBJ mesh');
        format = 'OBJ mesh (bounding-box fit)';
    case {'.step', '.stp'}
        V = readStepPoints(file);
        [vals, approx] = fromMesh(V, vals, names, 'STEP');
        format = 'STEP (bounding-box fit)';
    otherwise
        % Last resort: a JSON parameter file with an unusual extension.
        try
            S = jsondecode(fileread(file));
            [vals, approx] = fromJson(S, vals, names);
            format = 'JSON parameter file (detected)';
        catch
            error('uav:blueprint', 'Unsupported blueprint format "%s" (use JSON, STL, STEP or OBJ).', ext);
        end
end

x = zeros(1, numel(names));
for k = 1:numel(names)
    x(k) = vals.(names{k});
end
below = x < cfg.lb; above = x > cfg.ub;
clipped = names(below | above);
x = min(max(x, cfg.lb), cfg.ub);

g = uav_decode(x, cfg);
V = 4/3 * pi * g.a * g.b * g.c;
rep = struct('name', label, 'file', file, 'format', format, ...
    'genome', x, 'approximations', {approx}, 'clipped', {clipped}, ...
    'semiAxes_m', [g.a g.b g.c], 'volume_m3', V, ...
    'summary', sprintf('%s: %s; a/b/c = %.2f/%.2f/%.2f m; %d approximations%s', ...
        label, format, g.a, g.b, g.c, numel(approx), ...
        ternary(isempty(clipped), '', sprintf('; clipped: %s', strjoin(clipped, ', ')))));
end

function vals = nominalGenome(names)
% Middle of each bound, with the airship's engineering defaults where known.
d = uav_rcs_defaults(); %#ok<NASGU>
vals = struct('radius', 2.0, 'thickness', 0.2, 'rx', 2.0, 'ry', 1.0, 'rz', 1.0, ...
    'nNodes', 6, 'nodeLat', 0, 'nodePhase', 0, 'nodePower', 1500, 'battFrac', 0.25, ...
    'cgX', 0, 'cgY', 0, 'cgZ', -0.15);
for k = 1:numel(names)
    if ~isfield(vals, names{k}), vals.(names{k}) = 0; end
end
end

function [vals, approx] = fromJson(S, vals, names)
approx = {};
if ~isstruct(S), error('uav:blueprint', 'Blueprint JSON must be an object.'); end
% Accept parameters at the top level, under "genes", or under "envelope".
sources = {S};
if isfield(S, 'genes'), sources{end+1} = S.genes; end
if isfield(S, 'envelope'), sources{end+1} = S.envelope; end
if isfield(S, 'parameters'), sources{end+1} = S.parameters; end
given = struct();
for k = 1:numel(sources)
    src = sources{k};
    if ~isstruct(src), continue; end
    for j = 1:numel(names)
        f = names{j};
        if isfield(src, f) && isfinite(double(src.(f)))
            vals.(f) = double(src.(f));
            given.(f) = true;
        end
    end
end
% semi_axes are a fallback for a blueprint that gives no gene values; an
% explicit radius/rx/ry/rz always wins (the user's parameter file is exact).
if ~any(isfield(given, {'radius', 'rx', 'ry', 'rz'}))
    for k = 1:numel(sources)
        src = sources{k};
        if ~isstruct(src) || ~isfield(src, 'semi_axes'), continue; end
        ax = double(src.semi_axes(:)');
        if numel(ax) == 3
            R = (ax(1) * ax(2) * ax(3))^(1/3);
            vals.radius = R; vals.rx = ax(1) / R; vals.ry = ax(2) / R; vals.rz = ax(3) / R;
            approx{end+1} = 'semi_axes mapped to radius R=(abc)^(1/3) and rx=a/R, ry=b/R, rz=c/R';
            break;
        end
    end
end
for f = {'thickness', 'nNodes', 'nodeLat', 'nodePhase', 'nodePower', 'battFrac', 'cgX', 'cgY', 'cgZ'}
    if ~any(cellfun(@(s) isstruct(s) && isfield(s, f{1}), sources))
        approx{end+1} = sprintf('%s not given: used the model default', f{1}); %#ok<AGROW>
    end
end
end

function [vals, approx] = fromMesh(V, vals, names, what)
if isempty(V), error('uav:blueprint', '%s contains no vertices.', what); end
mn = min(V, [], 1); mx = max(V, [], 1);
ext = mx - mn;
a = max(ext(1) / 2, 1e-3); b = max(ext(2) / 2, 1e-3); c = max(ext(3) / 2, 1e-3);
R = (a * b * c)^(1/3);
vals.radius = R; vals.rx = a / R; vals.ry = b / R; vals.rz = c / R;
vals.cgX = 0; vals.cgY = 0; vals.cgZ = 0;
approx = { ...
    sprintf('%s: semi-axes from the axis-aligned bounding box (a=%.3f, b=%.3f, c=%.3f m)', what, a, b, c), ...
    'shell thickness is not recoverable from a surface mesh: model default used', ...
    'thruster node count, ring latitude and azimuth phase: model defaults used', ...
    'CG assumed at the geometric centre (mesh carries no mass distribution)'};
if ~any(strcmp(names, 'wingSpan'))
    approx{end+1} = 'envelope-only decode; the fixed-wing wing/engine genes are not present in this mesh mapping';
end
end

function V = readStl(file)
fid = fopen(file, 'r');
if fid < 0, error('uav:blueprint', 'Cannot open %s', file); end
head = fread(fid, 5, 'uint8=>char')';
fseek(fid, 0, 'eof'); sz = ftell(fid); fseek(fid, 0, 'bof');
if strcmpi(head, 'solid')
    txt = fread(fid, Inf, 'uint8=>char')';
    fclose(fid);
    tok = regexp(txt, 'vertex\s+([-+0-9.eE]+)\s+([-+0-9.eE]+)\s+([-+0-9.eE]+)', 'tokens');
    if isempty(tok)
        % A binary file can still begin with "solid"; fall through to binary.
        V = readStlBinary(file, sz);
    else
        V = cell2mat(cellfun(@(t) str2double(t), tok(:), 'UniformOutput', false));
    end
else
    fclose(fid); V = readStlBinary(file, sz);
end
end

function V = readStlBinary(file, sz)
fid = fopen(file, 'r'); fseek(fid, 80, 'bof');
n = fread(fid, 1, 'uint32');
if 84 + 50 * n > sz + 1, fclose(fid); error('uav:blueprint', 'STL is neither valid ASCII nor binary.'); end
V = zeros(3 * n, 3);
for k = 1:n
    fseek(fid, 84 + (k - 1) * 50 + 12, 'bof');
    v = fread(fid, 9, 'float32');
    V(3 * k - 2:3 * k, :) = reshape(v, 3, 3)';
end
fclose(fid);
end

function V = readObj(file)
txt = fileread(file);
tok = regexp(txt, '(?m)^\s*v\s+([-+0-9.eE]+)\s+([-+0-9.eE]+)\s+([-+0-9.eE]+)', 'tokens');
V = cell2mat(cellfun(@(t) str2double(t), tok(:), 'UniformOutput', false));
end

function V = readStepPoints(file)
txt = fileread(file);
tok = regexp(txt, 'CARTESIAN_POINT\s*\([^,]*,\s*\(([^)]*)\)', 'tokens');
P = zeros(numel(tok), 3);
for k = 1:numel(tok)
    v = str2double(strtrim(strsplit(tok{k}{1}, ',')));
    if numel(v) >= 3, P(k, :) = v(1:3); end
end
V = P(all(isfinite(P), 2), :);
end

function out = ternary(c, a, b)
if c, out = a; else, out = b; end
end
