function result = uav_ea_run(cfg, hooks)
%UAV_EA_RUN Generational real-coded EA for the sphere-envelope UAV.
%   result = uav_ea_run(cfg)          headless run
%   result = uav_ea_run(cfg, hooks)   with bridge hooks (all optional):
%     hooks.onGeneration(gen, stats, popSorted, fSorted)  -- I/O only
%     hooks.poll(gen) -> 'run' | 'stop'   (may block while paused)
%     hooks.onCheckpoint(state)           -- state struct to persist
%     hooks.resume                        -- a saved checkpoint state
%   Each generation: rank -> elites (replication %) + SBX children of
%   tournament parents (crossover %) + Gaussian mutants of tournament
%   parents (mutation %).  Hooks never consume random numbers, so pause,
%   throttle and checkpoint/resume leave the run bit-identical.

if nargin < 2, hooks = struct(); end
ea = cfg.ea; lb = cfg.lb; ub = cfg.ub; nv = numel(lb);
N = ea.popSize; G = ea.generations;
nElite = round(N * ea.replicationPct / 100);
nCross = round(N * ea.crossoverPct / 100);
nMut   = N - nElite - nCross;

if isfield(hooks, 'resume') && ~isempty(hooks.resume)
    s = hooks.resume;
    pop = s.pop; gen0 = s.nextGen; hist = s.history; rng(s.rngState);
    t0 = tic; tPrev = s.elapsed;
else
    rng(ea.seed, 'twister');
    nSeed = 0;
    if isfield(cfg, 'seedGenomes'), nSeed = size(cfg.seedGenomes, 1); end
    if nSeed >= N
        % Fully history-seeded population: generation 0 consists only of the
        % blueprint genomes (spec: no random individuals when seeds fill N).
        pop = cfg.seedGenomes(1:N, :);
    else
        % Locked spec: population 100 must be exactly the 100 blueprint seeds.
        % A sub-100 selection silently filling with randoms violated section 2;
        % it is now a hard error unless the caller opts in for research
        % ablations (seeding on/off) via cfg.allowRandomFill.
        allowFill = isfield(cfg, 'allowRandomFill') && ~isempty(cfg.allowRandomFill) && cfg.allowRandomFill;
        if ~allowFill && N == 100
            error('uav:seeds', ['Locked spec: population 100 requires all 100 blueprint seeds (got %d). ' ...
                'Select the full blueprint set, or set cfg.allowRandomFill = true for research ablations.'], nSeed);
        end
        pop = lb + rand(N, nv) .* (ub - lb);
        pop(1:nSeed, :) = cfg.seedGenomes(1:nSeed, :);   % after rand(): RNG stream unchanged
    end
    gen0 = 1; hist = zeros(0, 5); t0 = tic; tPrev = 0;
end
seedRank = [];
if isfield(hooks, 'resume') && ~isempty(hooks.resume) && isfield(hooks.resume, 'seedRank')
    seedRank = hooks.resume.seedRank;
end

status = 'completed';
gen = gen0 - 1;
for gen = gen0:G
    [f, ~] = uav_fitness(pop, cfg);
    [f, order] = sort(f);
    pop = pop(order, :);
    if gen == 1 && isfield(cfg, 'seedGenomes') && ~isempty(cfg.seedGenomes)
        [~, seedRank] = ismember(1:size(cfg.seedGenomes, 1), order);   % rank of each seed in gen 1
    end

    Xn = (pop - lb) ./ (ub - lb);
    diversity = mean(sqrt(sum((Xn - mean(Xn, 1)).^2, 2))) / sqrt(nv);
    stats = struct('gen', gen, 'best', f(1), 'mean', mean(f), 'std', std(f), ...
                   'diversity', diversity, 'elapsed', tPrev + toc(t0));
    hist(gen, :) = [gen f(1) stats.mean stats.std diversity];
    % The live UI needs the full design each generation, but the RCS polar
    % view is refreshed at a lower rate (every 10 generations) as specified.
    stats.rcsEvery = 10;
    stats.includeRcs = (gen == 1 || mod(gen, 10) == 0 || gen == G);
    stats.stealth = struct('angles_deg', cfg.stealth.aspectAngles_deg, ...
        'target_dBsm', cfg.stealth.targetRCS_dBsm, 'weight', cfg.stealth.weight);
    if isfield(hooks, 'onGeneration'), hooks.onGeneration(gen, stats, pop, f); end

    cmd = 'run';
    if isfield(hooks, 'poll'), cmd = hooks.poll(gen); end
    if strcmp(cmd, 'stop'), status = 'stopped'; break; end
    if gen == G, break; end

    % ---- Breed the next generation (pop is sorted: row 1 is best) ------
    elites = pop(1:nElite, :);
    nPairs = ceil(nCross / 2);
    P1 = pop(tournament(N, nPairs, ea.tournamentSize), :);
    P2 = pop(tournament(N, nPairs, ea.tournamentSize), :);
    [C1, C2] = sbx(P1, P2, ea.sbxEta, lb, ub);
    kids = [C1; C2];
    kids = kids(1:nCross, :);
    mutants = mutate(pop(tournament(N, nMut, ea.tournamentSize), :), ea, lb, ub);
    pop = [elites; kids; mutants];

    if isfield(hooks, 'onCheckpoint') && mod(gen, ea.checkpointEvery) == 0
        hooks.onCheckpoint(struct('pop', pop, 'nextGen', gen + 1, 'history', hist, ...
            'rngState', rng, 'elapsed', tPrev + toc(t0), 'seedRank', seedRank));
    end
end

[fAll, perfAll, info] = uav_fitness(pop, cfg);   % pop is sorted & evaluated
result.status = status;
result.generationsCompleted = gen;
result.history = array2table(hist(1:gen, :), ...
    'VariableNames', {'generation', 'bestFitness', 'meanFitness', 'stdFitness', 'diversity'});
result.bestGenome = pop(1, :);
result.bestFitness = fAll(1);
result.finalPopulation = pop;
result.finalFitness = fAll;
perfAll = rmfield(perfAll, {'extraViolation', 'extraViolationNames'});   % matrix/cell fields
result.bestPerformance = structfun(@(v) v(1), perfAll, 'UniformOutput', false);
result.bestDeviation = info.deviation(1, :);
result.bestViolation = info.violation(1, :);
result.fitnessInfo = rmfield(info, {'deviation', 'violation'});
result.elapsedSec = tPrev + toc(t0);
result.counts = struct('elite', nElite, 'crossover', nCross, 'mutation', nMut);
result.seedRankGen1 = seedRank;
end

function idx = tournament(N, m, k)
% Population is sorted, so the lowest index in a random draw wins.
idx = min(randi(N, m, k), [], 2);
end

function [C1, C2] = sbx(P1, P2, eta, lb, ub)
% Simulated binary crossover, each gene crossed with probability 0.5.
u = rand(size(P1));
beta = (2 * u).^(1 / (eta + 1));
hi = u > 0.5;
beta(hi) = (1 ./ (2 * (1 - u(hi)))).^(1 / (eta + 1));
swap = rand(size(P1)) < 0.5;
beta(~swap) = 1;                          % beta = 1 -> child equals parent
C1 = 0.5 * ((1 + beta) .* P1 + (1 - beta) .* P2);
C2 = 0.5 * ((1 - beta) .* P1 + (1 + beta) .* P2);
C1 = min(max(C1, lb), ub);
C2 = min(max(C2, lb), ub);
end

function X = mutate(X, ea, lb, ub)
% Gaussian mutation, sigma as a fraction of each gene's range; every
% mutant changes at least one gene.
[m, nv] = size(X);
mask = rand(m, nv) < ea.mutationGeneProb;
mask(sub2ind([m nv], (1:m)', randi(nv, m, 1))) = true;
X = X + mask .* (ea.mutationSigma .* (ub - lb)) .* randn(m, nv);
X = min(max(X, lb), ub);
end
