function cat = uav_blueprint_catalog(cfg)
%UAV_BLUEPRINT_CATALOG Historical blueprints mapped onto the 13-gene genome.
%
%   cat = uav_blueprint_catalog()      % uses uav_config() bounds
%   cat = uav_blueprint_catalog(cfg)   % uses the run's (possibly edited) bounds
%
% Reads blueprints/catalog.json (written by blueprints/build_blueprints.py),
% which is the single source of truth for every published number, citation,
% approximation, mesh statistic and RCS baseline.  This function performs the
% sphere-envelope mapping in MATLAB so the web UI never computes a genome.
%
% Mapping (documented in README section 4):
%   a,b,c     semi-axes of the mesh bounding box (length, span, height)
%   R_eq      = (a*b*c)^(1/3), the equal-volume sphere radius
%   rx,ry,rz  = a/R_eq, b/R_eq, c/R_eq, the proportional envelope, clipped
%               to the editable gene bounds; R = R_eq clipped to [R_lo,R_hi]
%   coverage  = [R*rx/a, R*ry/b, R*rz/c] - 1 means the envelope matches that
%               axis; negative means the genome cannot enclose the aircraft
%               (expected for the 20-30 m bombers, whose span needs R>5 m).
% Bounds are enforced exactly as uav_seed_designs does, and every clipped
% gene is reported in cat(k).mapping.clipped.

if nargin < 1 || isempty(cfg)
    cfg = uav_config();
end
here = fileparts(mfilename('fullpath'));
file = fullfile(here, '..', 'blueprints', 'catalog.json');
if ~isfile(file)
    error('uav:blueprint:catalog', ...
        'Blueprint catalogue not found: %s\nRun "python blueprints/build_blueprints.py" first.', file);
end
raw = jsondecode(fileread(file));
% The 100-entry catalogue is heterogeneous (hand-tuned and research entries
% carry slightly different field sets), so jsondecode returns a cell array.
% Normalise both shapes to a cell of structs.
if isstruct(raw)
    entries = arrayfun(@(k) raw(k), 1:numel(raw), 'UniformOutput', false);
elseif iscell(raw)
    entries = raw;
else
    error('uav:blueprint:catalog', 'Unexpected catalog.json shape: %s', class(raw));
end
names = {cfg.genes.name};
lb = [cfg.genes.lb];
ub = [cfg.genes.ub];

cat = struct('id', {}, 'name', {}, 'short', {}, 'era', {}, 'year', {}, ...
    'origin', {}, 'role', {}, 'genome', {}, 'genes', {}, 'mapping', {}, 'spec', {});
for i = 1:numel(entries)
    s = entries{i};
    bb = s.mesh_stats.bbox_m(:)';
    a = max(bb(1), 1e-6) / 2;
    b = max(bb(2), 1e-6) / 2;
    c = max(bb(3), 1e-6) / 2;
    rEq = (a * b * c) ^ (1/3);

    want = struct();
    want.radius = rEq;
    want.rx = a / rEq;
    want.ry = b / rEq;
    want.rz = c / rEq;
    want.thickness = 0.15 + 0.30 * (rEq / 3);            % estimate, mm
    want.nNodes = round(2 + s.published.wingArea_m2 / 12);
    want.nodePower = 150 + 0.08 * s.published.mtow_kg;   % W, class default
    want.battFrac = s.mass.fuel / max(s.published.grossMass_kg, 1e-9);
    want.nodePhase = 0.5;                                % symmetric ring
    want.cgY = 0;
    want.nodeLat = NaN;
    want.cgX = NaN;
    want.cgZ = NaN;

    % Values that need the clipped envelope (they are ratios of it).
    kR = strcmp(names, 'radius');
    R = min(max(want.radius, lb(kR)), ub(kR));
    kx = strcmp(names, 'rx'); ky = strcmp(names, 'ry'); kz = strcmp(names, 'rz');
    rx = min(max(want.rx, lb(kx)), ub(kx));
    ry = min(max(want.ry, lb(ky)), ub(ky));
    rz = min(max(want.rz, lb(kz)), ub(kz));
    zWing = 0;
    if isfield(s.body, 'z_wing_m') && ~isempty(s.body.z_wing_m)
        zWing = double(s.body.z_wing_m);
    end
    want.nodeLat = asind(max(-1, min(1, zWing / max(R * rz, 1e-9))));
    want.cgX = (s.published.length_m / 2 - s.published.cgFromNose_m) / max(R * rx, 1e-9);
    want.cgZ = zWing / max(R * rz, 1e-9);

    x = zeros(1, numel(names));
    clipped = {};
    for j = 1:numel(names)
        v = want.(names{j});
        if ~isfinite(v)
            error('uav:blueprint:mapping', 'Blueprint "%s": could not derive gene %s.', s.id, names{j});
        end
        if v < lb(j) || v > ub(j)
            clipped{end+1} = names{j}; %#ok<AGROW>
        end
        x(j) = min(max(v, lb(j)), ub(j));
    end

    % Report what the clipped envelope actually covers.
    cov = [R * rx / a, R * ry / b, R * rz / c];
    dims = [R * rx, R * ry, R * rz];
    mapping = struct( ...
        'bbox_m', bb, ...
        'semi_axes_m', [a b c], ...
        'r_eq_m', rEq, ...
        'r_gene_m', R, ...
        'ideal_scales', [a / rEq, b / rEq, c / rEq], ...
        'final_scales', [rx ry rz], ...
        'envelope_semi_axes_m', dims, ...
        'coverage', cov, ...
        'coverage_pct', 100 * (cov - 1), ...
        'clipped', {clipped}, ...
        'node_lat_deg', want.nodeLat, ...
        'notes', sprintf(['Envelope = %.2f x %.2f x %.2f m (semi-axes). ' ...
        'Coverage vs the clean mesh bounding box: %.0f%%, %.0f%%, %.0f%%. ' ...
        'A negative coverage is the genome bound, not an error: the span of ' ...
        'a 20-30 m bomber cannot fit inside R<=5 m.'], ...
        dims(1), dims(2), dims(3), 100 * cov(1), 100 * cov(2), 100 * cov(3)));

    g = struct('name', names, 'value', num2cell(x), 'unit', {cfg.genes.unit}, ...
        'lb', num2cell(lb), 'ub', num2cell(ub));

    cat(end+1) = struct('id', s.id, 'name', s.name, 'short', s.short, ...
        'era', s.era, 'year', s.year, 'origin', s.origin, 'role', s.role, ...
        'genome', x, 'genes', g, 'mapping', mapping, 'spec', s); %#ok<AGROW>
end
end
