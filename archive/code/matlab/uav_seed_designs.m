function [X, info] = uav_seed_designs(cfg, ids)
%UAV_SEED_DESIGNS Genome rows for reference designs (config/reference_designs.json).
%   [X, info] = uav_seed_designs(cfg, {'rq4b', 'tb001'})
%   X: k x nGenes, clipped to the current gene bounds. info(k): id, name,
%   clipped (genes outside the bounds), published figures, notes.
X = zeros(0, numel(cfg.lb));
info = struct('id', {}, 'name', {}, 'clipped', {}, 'published', {}, 'notes', {});
if isempty(ids), return; end
here = fileparts(mfilename('fullpath'));
file = fullfile(here, '..', 'config', 'reference_designs.json');
if ~isfile(file), error('uav:seed', 'Seed designs requested but config/reference_designs.json is missing.'); end
cat = jsondecode(fileread(file));
D = cat.designs;
if iscell(D), D = [D{:}]; end
names = {cfg.genes.name};
for k = 1:numel(ids)
    d = D(strcmp({D.id}, ids{k}));
    if isempty(d), error('uav:seed', 'Unknown seed design "%s".', ids{k}); end
    if ~strcmp(d.vehicleModel, cfg.vehicleModel)
        error('uav:seed', 'Seed design "%s" is a %s design; the run uses %s.', d.id, d.vehicleModel, cfg.vehicleModel);
    end
    x = zeros(1, numel(names));
    for j = 1:numel(names)
        if ~isfield(d.genes, names{j}), error('uav:seed', 'Seed "%s" has no value for gene %s.', d.id, names{j}); end
        x(j) = d.genes.(names{j});
    end
    out = x < cfg.lb | x > cfg.ub;
    X(end+1, :) = min(max(x, cfg.lb), cfg.ub); %#ok<AGROW>
    pub = d.published;                         % JSON null decodes to []: keep it null (NaN)
    for f = string(fieldnames(pub))'
        if isnumeric(pub.(f)) && isempty(pub.(f)), pub.(f) = NaN; end
    end
    info(end+1) = struct('id', d.id, 'name', d.name, 'clipped', {names(out)}, ...
        'published', pub, 'notes', d.notes); %#ok<AGROW>
end
end
