function model = uav_rcs_build_surrogate(cfg, nSamples, opts)
%UAV_RCS_BUILD_SURROGATE Offline workflow: LHS DoE -> Hertzon -> surrogate.
%   model = uav_rcs_build_surrogate(cfg)
%   model = uav_rcs_build_surrogate(cfg, nSamples, struct('includeBlueprint', true))
%
%   (a) Latin-hypercube sample of the genome bounds (base MATLAB, no toolbox)
%   (b) one Hertzon FEM RCS solve per sample and requested aspect angle
%   (c) ridge-polynomial surrogate fitted to the residual of the analytic
%       physical-optics baseline (uav_rcs_fit)
%   (d) writes models/rcs_surrogate.mat, which the EA loads in uav_rcs_predict
%
%   Run this once per band/aspect set, or when the gene bounds change.  It is
%   deliberately outside the EA loop: 100,000 evaluations never call FEM.

if nargin < 2 || isempty(nSamples), nSamples = cfg.stealth.doeSamples; end
if nargin < 3, opts = struct(); end
nSamples = max(round(nSamples), 6);
old = rng;
rng(cfg.ea.seed + 7919, 'twister');
X = uav_lhs(nSamples, cfg.lb, cfg.ub, cfg.ea.seed + 7919);
rng(old);

% Always include the blueprint and any reference seeds in the DoE: the
% surrogate is most accurate where the EA will actually search.
if isfield(opts, 'includeBlueprint') && opts.includeBlueprint && isfield(cfg, 'seedGenomes') && ~isempty(cfg.seedGenomes)
    X = [cfg.seedGenomes(1, :); X];
end

fprintf('Building RCS surrogate from %d LHS samples...\n', size(X, 1));
[sigma, rep] = uav_rcs_hertzon(X, cfg, opts);
angles = rep.angles_deg;
samples = repmat(struct('x', zeros(1, numel(cfg.lb)), 'sigmaDb', zeros(1, numel(angles))), size(X, 1), 1);
for k = 1:size(X, 1)
    samples(k).x = X(k, :);
    samples(k).sigmaDb = 10 * log10(max(sigma(k, :), 1e-12));
end
here = fileparts(mfilename('fullpath'));
outFile = cfg.stealth.surrogateFile;
if isempty(outFile), outFile = fullfile(here, '..', 'models', 'rcs_surrogate.mat'); end
if ~(numel(outFile) > 2 && (outFile(2) == ':' || outFile(1) == '/'))
    outFile = fullfile(here, '..', outFile);
end
model = uav_rcs_fit(samples, cfg, outFile, struct('hertzonVersion', rep.hertzon, ...
    'angles_deg', angles, ...
    'notes', sprintf('LHS %d samples; ka=%.2f; f=%.3f GHz', size(X, 1), cfg.stealth.kaModel, cfg.stealth.frequency_GHz)));

% Human-readable DoE table next to the .mat.
csv = fullfile(fileparts(outFile), 'rcs_doe.csv');
fid = fopen(csv, 'w');
fprintf(fid, 'sample,sigma_dBsm_%s\n', strjoin(arrayfun(@(a) sprintf('a%g', a), angles, 'UniformOutput', false), ',sigma_dBsm_'));
for k = 1:size(X, 1)
    fprintf(fid, '%d,%s\n', k, strjoin(arrayfun(@(v) sprintf('%.6g', v), samples(k).sigmaDb, 'UniformOutput', false), ','));
end
fclose(fid);
fprintf('RCS surrogate: LOOCV R^2 = %s, train R^2 = %s, file %s\n', ...
    mat2str(round(model.r2Cv, 3)), mat2str(round(model.r2Train, 3)), outFile);
end
