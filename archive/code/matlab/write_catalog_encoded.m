function outFile = write_catalog_encoded(outFile)
%WRITE_CATALOG_ENCODED Write blueprints/catalog_encoded.json for the web UI.
%   Combines the authored catalogue (catalog.json) with the MATLAB-computed
%   sphere-envelope genomes and the Hertzon RCS baselines (rcs_baselines.json).
%   MATLAB remains the only place a genome is derived; the browser merely
%   displays the result.
if nargin < 1 || isempty(outFile)
    here = fileparts(mfilename('fullpath'));
    outFile = fullfile(here, '..', 'blueprints', 'catalog_encoded.json');
end
cfg = uav_config();
cat = uav_blueprint_catalog(cfg);

% RCS baselines are optional: the catalogue is usable before the long
% Hertzon jobs finish, and the UI labels them "not solved yet".
rcsFile = fullfile(fileparts(outFile), 'rcs_baselines.json');
rcs = struct();
if isfile(rcsFile)
    try
        rcs = jsondecode(fileread(rcsFile));
    catch err
        warning('uav:blueprint:rcs', 'Could not read %s: %s', rcsFile, err.message);
    end
end

out = struct('generated', datestr(now, 31), ...
    'ea', cfg.ea, 'mission', cfg.mission, 'stealth', cfg.stealth, ...
    'genes', cfg.genes, 'blueprints', cat);
for i = 1:numel(out.blueprints)
    id = out.blueprints(i).id;
    if isstruct(rcs) && isfield(rcs, id)
        out.blueprints(i).rcsBaseline = rcs.(id);
    else
        out.blueprints(i).rcsBaseline = struct();
    end
end
fid = fopen(outFile, 'w', 'n', 'UTF-8');
if fid < 0, error('uav:blueprint:write', 'Cannot write %s', outFile); end
fwrite(fid, jsonencode(out), 'char');
fclose(fid);
fprintf('wrote %s (%d blueprints)\n', outFile, numel(out.blueprints));
end
