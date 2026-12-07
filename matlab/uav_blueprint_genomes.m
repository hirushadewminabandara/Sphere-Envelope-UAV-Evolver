function [X, info] = uav_blueprint_genomes(cfg, ids)
%UAV_BLUEPRINT_GENOMES Genome rows + seed info for selected blueprints.
%   [X, info] = uav_blueprint_genomes(cfg, {'p38','b17'})
%   [X, info] = uav_blueprint_genomes(cfg, 'all')
%
% info has the same shape as uav_seed_designs' info so the two seed sources
% can be concatenated and reported by the UI without special cases.

if nargin < 2 || isempty(ids)
    X = zeros(0, numel(cfg.genes));
    info = struct('id', {}, 'name', {}, 'clipped', {}, 'published', {}, 'notes', {});
    return;
end
if ischar(ids) || isstring(ids)
    ids = cellstr(string(ids));
end
ids = ids(:)';

cat = uav_blueprint_catalog(cfg);
known = {cat.id};
X = zeros(0, numel(cfg.genes));
info = struct('id', {}, 'name', {}, 'clipped', {}, 'published', {}, 'notes', {});
for k = 1:numel(ids)
    if any(strcmpi(ids{k}, {'all', '*'}))
        idx = 1:numel(cat);
    else
        idx = find(strcmp(known, ids{k}), 1);
        if isempty(idx)
            error('uav:blueprint:unknown', ...
                'Unknown blueprint "%s". Available: %s.', ids{k}, strjoin(known, ', '));
        end
    end
    for i = idx
        X(end+1, :) = cat(i).genome; %#ok<AGROW>
        pub = cat(i).spec.published;
        info(end+1) = struct('id', cat(i).id, 'name', cat(i).name, ...
            'clipped', {cat(i).mapping.clipped}, 'published', pub, ...
            'notes', cat(i).mapping.notes); %#ok<AGROW>
    end
end
end
