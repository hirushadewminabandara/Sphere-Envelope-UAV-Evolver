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
end

validate(cfg);
cfg.lb = [cfg.genes.lb];
cfg.ub = [cfg.genes.ub];

% Reference designs injected as the first individuals of generation 1.
cfg.seedDesigns = {};
if isfield(override, 'seedDesigns') && ~isempty(override.seedDesigns)
    cfg.seedDesigns = cellstr(string(override.seedDesigns(:)'));
end
[cfg.seedGenomes, cfg.seedInfo] = uav_seed_designs(cfg, cfg.seedDesigns);
if size(cfg.seedGenomes, 1) > cfg.ea.popSize
    error('uav:config', 'More seed designs (%d) than population size (%d).', size(cfg.seedGenomes, 1), cfg.ea.popSize);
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
