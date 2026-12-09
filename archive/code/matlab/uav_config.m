function cfg = uav_config(override)
%UAV_CONFIG Load defaults from config/defaults.json, merge an optional
%override struct (e.g. decoded job.json from the UI) and validate.
%   cfg = uav_config()            -> defaults
%   cfg = uav_config(overrideCfg) -> defaults overridden section-by-section

here = fileparts(mfilename('fullpath'));
cfg = jsondecode(fileread(fullfile(here, '..', 'config', 'defaults.json')));
if nargin < 1, override = []; end

% Vehicle model selects the gene set (and the performance model).
if isfield(override, 'vehicleModel'), cfg.vehicleModel = char(override.vehicleModel); end
if ~isfield(cfg.models, cfg.vehicleModel)
    error('uav:config', 'Unknown vehicleModel "%s" (expected: %s).', cfg.vehicleModel, strjoin(fieldnames(cfg.models), ', '));
end
cfg.modelLabel = cfg.models.(cfg.vehicleModel).label;
cfg.genes = cfg.models.(cfg.vehicleModel).genes;
cfg = rmfield(cfg, 'models');

if ~isempty(override)
    for sec = ["ea", "mission", "weights", "fitness"]
        if isfield(override, sec)
            src = override.(sec);
            for f = string(fieldnames(src))'
                if isfield(cfg.(sec), f)   % ignore unknown keys
                    cfg.(sec).(f) = double(src.(f));
                end
            end
        end
    end
    if isfield(override, 'genes')
        g = override.genes;
        if iscell(g), g = [g{:}]; end
        for i = 1:numel(g)
            k = find(strcmp({cfg.genes.name}, g(i).name), 1);
            if isempty(k), error('uav:config', 'Gene "%s" does not belong to vehicle model "%s".', g(i).name, cfg.vehicleModel); end
            cfg.genes(k).lb = double(g(i).lb);
            cfg.genes(k).ub = double(g(i).ub);
        end
    end
    if isfield(override, 'stealth') && ~isempty(override.stealth)
        cfg.stealth = mergeStealth(cfg.stealth, override.stealth);
    end
end
if ~isfield(cfg, 'stealth') || isempty(cfg.stealth), cfg.stealth = uav_rcs_defaults(); end
cfg.stealth = mergeStealth(uav_rcs_defaults(), cfg.stealth);

validate(cfg);
cfg.lb = [cfg.genes.lb];
cfg.ub = [cfg.genes.ub];

% Reference designs injected as the first individuals of generation 1.
cfg.seedDesigns = {};
if isfield(override, 'seedDesigns') && ~isempty(override.seedDesigns)
    cfg.seedDesigns = cellstr(string(override.seedDesigns(:)'));
end
% Research opt-in: permit a sub-100 random-filled population (ablations only).
% The locked shipped spec keeps the hard error in uav_ea_run.
if isfield(override, 'allowRandomFill') && ~isempty(override.allowRandomFill)
    cfg.allowRandomFill = logical(override.allowRandomFill);
end
[cfg.seedGenomes, cfg.seedInfo] = uav_seed_designs(cfg, cfg.seedDesigns);

% ---- Historical blueprint seeds (4-7 designs, injected before the random
% individuals of generation 1).  The default list lives in defaults.json and
% can be overridden per run by the UI; "all" selects every catalog entry.
if isfield(cfg, 'seedBlueprints') && ~isempty(cfg.seedBlueprints)
    bpIds = cellstr(string(cfg.seedBlueprints(:)'));
else
    bpIds = {};
end
if isfield(override, 'seedBlueprints')
    if isempty(override.seedBlueprints)
        bpIds = {};
    else
        bpIds = cellstr(string(override.seedBlueprints(:)'));
    end
end
if numel(bpIds) == 1 && any(strcmpi(bpIds{1}, {'all', '*'}))
    bpIds = {'all'};
end
% The blueprint catalogue is encoded in the 13-gene airship genome. A fixed-wing
% run has a different gene set, so refuse to mix the two rather than silently
% building a mis-sized seed matrix.
if ~strcmp(cfg.vehicleModel, 'airship') && ~isempty(bpIds)
    warning('uav:blueprint:model', ...
        'Blueprint seeds use the airship genome; ignoring %d blueprint seed(s) for vehicle model "%s".', ...
        numel(bpIds), cfg.vehicleModel);
    bpIds = {};
end
cfg.seedBlueprints = bpIds;
if ~isempty(bpIds)
    [bx, binfo] = uav_blueprint_genomes(cfg, bpIds);
    cfg.seedGenomes = [bx; cfg.seedGenomes];
    cfg.seedInfo = [binfo; cfg.seedInfo];
end

% ---- Blueprint seed (section 4): decode the user's aircraft into the genome ----
cfg.blueprint = struct('file', '', 'label', '', 'report', []);
if isfield(override, 'blueprint') && ~isempty(override.blueprint)
    b = override.blueprint;
    if isfield(b, 'file') && ~isempty(b.file), cfg.blueprint.file = char(b.file); end
    if isfield(b, 'label') && ~isempty(b.label), cfg.blueprint.label = char(b.label); end
end
if ~isempty(cfg.blueprint.file)
    if ~isfile(cfg.blueprint.file)
        error('uav:blueprint', 'Blueprint file not found: %s', cfg.blueprint.file);
    end
    [bx, brep] = uav_blueprint_decode(cfg.blueprint.file, cfg, cfg.blueprint.label);
    cfg.blueprint.report = brep;
    label = brep.name;
    cfg.seedGenomes = [bx; cfg.seedGenomes];
    si = struct('id', 'blueprint', 'name', label, 'clipped', {brep.clipped}, ...
        'published', struct(), 'notes', brep.summary);
    cfg.seedInfo = [si; cfg.seedInfo];
end
if size(cfg.seedGenomes, 1) > cfg.ea.popSize
    error('uav:config', 'More seed designs (%d) than population size (%d).', size(cfg.seedGenomes, 1), cfg.ea.popSize);
end
end

function s = mergeStealth(s, src)
% Merge stealth fields from a JSON struct (arrays and strings included).
f = {'enabled', 'frequency_GHz', 'band', 'weight', 'targetRCS_dBsm', ...
     'surrogateFile', 'doeSamples', 'kaModel', 'useHertzon', 'validateBest', 'hertzonPython'};
for k = 1:numel(f)
    if isfield(src, f{k}) && ~isempty(src.(f{k})), s.(f{k}) = src.(f{k}); end
end
if isfield(src, 'aspectAngles_deg') && ~isempty(src.aspectAngles_deg)
    s.aspectAngles_deg = double(src.aspectAngles_deg(:)');
end
if isfield(src, 'aspectLabels') && ~isempty(src.aspectLabels)
    s.aspectLabels = cellstr(string(src.aspectLabels(:)'));
end
if numel(s.aspectAngles_deg) ~= numel(s.aspectLabels)
    s.aspectLabels = arrayfun(@(a) sprintf('%g deg', a), s.aspectAngles_deg, 'UniformOutput', false);
end
end

function validate(cfg)
ea = cfg.ea;
mustInt(ea.popSize, 'popSize', 4, 5000);
mustInt(ea.generations, 'generations', 1, 100000);
mustInt(ea.seed, 'seed', 0, 2^32 - 1);
mustInt(ea.tournamentSize, 'tournamentSize', 1, ea.popSize);
mustInt(ea.checkpointEvery, 'checkpointEvery', 1, 1e6);
pct = [ea.crossoverPct ea.replicationPct ea.mutationPct];
if any(pct < 0) || abs(sum(pct) - 100) > 1e-9
    error('uav:config', 'Crossover + replication + mutation must sum to 100%% (got %g).', sum(pct));
end
if round(ea.popSize * ea.replicationPct / 100) < 1
    error('uav:config', 'Replication %% too small: at least one elite is required to preserve the best.');
end
mustRange(ea.sbxEta, 'sbxEta', 0, 1000);
mustRange(ea.mutationSigma, 'mutationSigma', 1e-6, 1);
mustRange(ea.mutationGeneProb, 'mutationGeneProb', 0, 1);
mustRange(ea.liveDelayMs, 'liveDelayMs', 0, 5000);

lb = [cfg.genes.lb]; ub = [cfg.genes.ub];
bad = find(~isfinite(lb) | ~isfinite(ub) | lb >= ub, 1);
if ~isempty(bad)
    error('uav:config', 'Gene "%s": lower bound must be < upper bound.', cfg.genes(bad).name);
end
k = strcmp({cfg.genes.name}, 'nNodes');
if lb(k) < 1 || ub(k) > 64
    error('uav:config', 'nNodes bounds must lie within [1, 64].');
end
r = strcmp({cfg.genes.name}, 'radius') | strcmp({cfg.genes.name}, 'thickness');
if any(lb(r) <= 0), error('uav:config', 'radius and thickness bounds must be positive.'); end

m = cfg.mission;
for f = ["altitude_m" "range_km" "speed_ms" "payload_kg" "endurance_h"]
    mustRange(m.(f), f, 1e-9, 1e7);
end
mustRange(m.windSpeed_ms, 'windSpeed_ms', 0, 200);
mustRange(m.minThrustToWeight, 'minThrustToWeight', 0, 100);
mustRange(m.maxGrossMass_kg, 'maxGrossMass_kg', 1e-9, 1e7);
mustRange(m.minStabilityMargin, 'minStabilityMargin', 0, 1);
for f = string(fieldnames(cfg.weights))'
    mustRange(cfg.weights.(f), "weight " + f, 0, 1e6);
end
mustRange(cfg.fitness.overshootFactor, 'overshootFactor', 0, 100);
mustRange(cfg.fitness.penaltyWeight, 'penaltyWeight', 0, 1e9);
mustRange(cfg.fitness.massWeight, 'massWeight', 0, 1e6);

s = cfg.stealth;
mustRange(s.frequency_GHz, 'stealth.frequency_GHz', 0.001, 100);
mustRange(s.weight, 'stealth.weight', 0, 1e6);
mustRange(s.targetRCS_dBsm, 'stealth.targetRCS_dBsm', -100, 60);
mustInt(s.doeSamples, 'stealth.doeSamples', 4, 200);
mustRange(s.kaModel, 'stealth.kaModel', 0.4, 40);
if isempty(s.aspectAngles_deg) || any(~isfinite(s.aspectAngles_deg)) || any(s.aspectAngles_deg < 0 | s.aspectAngles_deg > 180)
    error('uav:config', 'stealth.aspectAngles_deg must be one or more angles in [0, 180].');
end
if ~ischar(s.surrogateFile) && ~isstring(s.surrogateFile)
    error('uav:config', 'stealth.surrogateFile must be a path string.');
end
end

function mustRange(v, name, lo, hi)
if ~isscalar(v) || ~isnumeric(v) || ~isfinite(v) || v < lo || v > hi
    error('uav:config', '%s must be a number in [%g, %g].', name, lo, hi);
end
end

function mustInt(v, name, lo, hi)
mustRange(v, name, lo, hi);
if v ~= round(v), error('uav:config', '%s must be an integer.', name); end
end
