function test_uav()
%TEST_UAV Assert-based self-check. Run: matlab -batch "addpath('matlab'); addpath('matlab/tests'); test_uav"
cfg = uav_config();
cfg.ea.generations = 40;
cfg.ea.liveDelayMs = 0;
cfg.stealth.validateBest = false;   % the full-wave path is exercised separately

% 1. Rates must sum to 100; operator counts follow the rates.
bad = struct('ea', struct('crossoverPct', 70, 'replicationPct', 10, 'mutationPct', 25));
assertError(@() uav_config(bad), 'uav:config');
r1 = uav_ea_run(cfg);
assert(isequal([r1.counts.elite r1.counts.crossover r1.counts.mutation], [10 70 20]), 'operator counts');

% 2. Fixed seed => bit-identical runs.
r2 = uav_ea_run(cfg);
assert(isequal(r1.history{:, 2:end}, r2.history{:, 2:end}), 'reproducibility');
assert(isequal(r1.bestGenome, r2.bestGenome), 'reproducible best');

% 3. Bounds respected; elitism => best fitness never worsens.
assert(all(r1.finalPopulation >= cfg.lb & r1.finalPopulation <= cfg.ub, 'all'), 'bounds');
assert(all(diff(r1.history.bestFitness) <= 1e-12), 'elitism monotone');

% 4. Checkpoint + resume == uninterrupted run; pause path draws no randoms.
cfg.ea.checkpointEvery = 15;
uav_ea_run(cfg, struct('onCheckpoint', @(s) store(s)));
ck = store();
assert(ck.nextGen == 16, 'checkpoint generation');
r3 = uav_ea_run(cfg, struct('resume', ck));
assert(isequal(r3.history{:, 2:end}, r1.history{:, 2:end}), 'resume reproducibility');
r4 = uav_ea_run(cfg, struct('poll', @(g) pauseOnce(g)));
assert(isequal(r4.history{:, 2:end}, r1.history{:, 2:end}), 'pause does not alter run');

% 5. Stop returns the evaluated best so far.
r5 = uav_ea_run(cfg, struct('poll', @(g) stopAt(g, 12)));
assert(strcmp(r5.status, 'stopped') && r5.generationsCompleted == 12, 'stop');

% 6. Every gene affects fitness (no neutral genes).
assertNoNeutralGenes(r1.bestGenome, cfg);

% 8. Airship energy loophole closed: a heavier-than-air design with almost no
%    battery cannot claim a ceiling it could only hold for seconds.
mpa = struct('altitude_m', 15240, 'range_km', 15000, 'speed_ms', 102.9, 'payload_kg', 500, ...
    'endurance_h', 30, 'maxGrossMass_kg', 6000);
genes = struct('name', {'radius', 'nodePower'}, 'lb', {0.5, 50}, 'ub', {40, 50000});
cA = uav_config(struct('mission', mpa, 'genes', genes));
xA = [4.5 0.24 2.36 0.6 0.6 12 0 0.5 50000 0.05 0 0 -0.36];
[~, pA] = uav_fitness(xA, cA);
assert(pA.altitude_m < 15240 && pA.payload_kg < 500, 'airship loophole: zero-battery design meets ceiling/payload');

% 9. Fixed-wing model: valid config, no neutral genes, EA converges, exports work.
cF = uav_config(struct('vehicleModel', 'fixedwing', 'mission', mpa, 'ea', struct('generations', 60, 'liveDelayMs', 0)));
cF.stealth.validateBest = false;
assert(numel(cF.lb) == 17 && strcmp(cF.vehicleModel, 'fixedwing'), 'fixedwing config');
assertError(@() uav_config(struct('vehicleModel', 'rocket')), 'uav:config');
rF = uav_ea_run(cF);
assert(rF.history.bestFitness(end) < rF.history.bestFitness(1), 'fixedwing EA improves');
assertNoNeutralGenes(rF.bestGenome, cF);
dF = tempname; uav_export_results(rF, cF, dF);
assert(isfile(fullfile(dF, 'report.html')) && isfile(fullfile(dF, 'best_design.png')), 'fixedwing exports');
rmdir(dF, 's');

% 10. Seed designs: injected as the first gen-1 individuals, reproducible, reported.
cS = cF; cS = uav_config(struct('vehicleModel', 'fixedwing', 'mission', mpa, ...
    'ea', struct('generations', 15, 'liveDelayMs', 0), 'seedDesigns', {{'tb001', 'ch5'}}));
assert(size(cS.seedGenomes, 1) == 2 && strcmp(cS.seedInfo(1).id, 'tb001'), 'seed config');
assertError(@() uav_config(struct('seedDesigns', {{'tb001'}})), 'uav:seed');   % airship run, fixed-wing seed
rS1 = uav_ea_run(cS); rS2 = uav_ea_run(cS);
assert(isequal(rS1.history{:, 2:end}, rS2.history{:, 2:end}), 'seeded reproducibility');
assert(numel(rS1.seedRankGen1) == 2 && all(rS1.seedRankGen1 >= 1), 'seed ranks');
assert(rS1.history.bestFitness(1) <= uav_fitness(cS.seedGenomes(1, :), cS) + 1e-12, 'seed present in gen 1');
dS = tempname; uav_export_results(rS1, cS, dS);
J = jsondecode(fileread(fullfile(dS, 'result.json')));
assert(numel(J.seedReport) == 2, 'seed report');
rmdir(dS, 's');

% 7. Bridge end-to-end + exports.
d = tempname; mkdir(d);
job.config = struct('ea', struct('generations', 8, 'popSize', 20, 'liveDelayMs', 0));
job.config.stealth = struct('validateBest', false);
job.config.seedBlueprints = {};   % popSize 20 cannot hold the 100-seed default roster
fid = fopen(fullfile(d, 'job.json'), 'w'); fprintf(fid, '%s', jsonencode(job)); fclose(fid);
uav_bridge_run(d);
L = splitlines(strtrim(fileread(fullfile(d, 'progress.jsonl'))));
assert(numel(L) == 8, 'progress lines');
line = jsondecode(L{end});
assert(isfield(line, 'design') && size(line.design.geometry.nodes_m, 2) == 3, 'progress payload');
st = jsondecode(fileread(fullfile(d, 'state.json')));
assert(strcmp(st.status, 'completed'), 'state completed');
for n = ["result.json" "result.mat" "history.csv" "best_genome.csv" "performance.csv" ...
         "final_population.csv" "convergence.png" "diversity.png" "best_design.png" "performance.png" "report.html"]
    assert(isfile(fullfile(d, n)), "missing export " + n);
end
rmdir(d, 's');
disp('test_uav: ALL TESTS PASSED');
end

function assertNoNeutralGenes(x, cfg)
f0 = uav_fitness(x, cfg);
for k = 1:numel(x)
    xp = x; span = cfg.ub(k) - cfg.lb(k);
    if strcmp(cfg.genes(k).name, 'nNodes')          % change the decoded integer count
        xp(k) = round(x(k)) + 1;
        if xp(k) > cfg.ub(k), xp(k) = round(x(k)) - 1; end
    else
        xp(k) = x(k) + 0.05 * span;                   % step away from the nearer bound
        if xp(k) > cfg.ub(k), xp(k) = x(k) - 0.05 * span; end
    end
    assert(uav_fitness(xp, cfg) ~= f0, sprintf('%s: gene %s is neutral (x=%g -> %g, f=%g)', cfg.vehicleModel, cfg.genes(k).name, x(k), xp(k), f0));
end
end

function out = store(s)
persistent last
if nargin, if isempty(last) || s.nextGen == 16, last = s; end, end
out = last;
end

function c = pauseOnce(g)
persistent done
if g == 5 && isempty(done), done = true; pause(0.05); end
c = 'run';
end

function c = stopAt(g, k)
if g >= k, c = 'stop'; else, c = 'run'; end
end

function assertError(fn, id)
try, fn(); catch ME, assert(strcmp(ME.identifier, id), ME.message); return; end
error('expected error %s', id);
end
