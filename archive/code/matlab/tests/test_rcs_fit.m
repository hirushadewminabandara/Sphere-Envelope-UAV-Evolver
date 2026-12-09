function model = test_rcs_fit(outFile)
%TEST_RCS_FIT Verify honest surrogate metrics using the shipped Hertzon DoE.
%   test_rcs_fit() uses a temporary output. test_rcs_fit(outFile) also writes
%   the refitted model, which is used to migrate older shipped DoE files.
here = fileparts(mfilename('fullpath'));
addpath(fullfile(here, '..'));
cfg = uav_config();
file = fullfile(here, '..', '..', 'models', 'rcs_surrogate.mat');
S = load(file);
assert(isfield(S, 'model') && ~isempty(S.model.samples), 'missing shipped DoE genomes');
old = S.model;
% The shipped DoE may cover more aspect angles than the default config: the
% fit and the analytic baseline must see the same aspect list.
cfg.stealth.aspectAngles_deg = old.angles_deg;
% Migrate the legacy flattened samples vector in memory for this test.
if isvector(old.samples) && numel(old.samples) > numel(cfg.genes)
    old.samples = reshape(old.samples, numel(cfg.genes), [])';
elseif size(old.samples, 1) == numel(cfg.genes) && size(old.samples, 2) ~= numel(cfg.genes)
    old.samples = old.samples';
end
T = readtable(fullfile(here, '..', '..', 'models', 'rcs_doe.csv'));
sigmaDb = table2array(T(:, 2:end));
assert(size(old.samples, 1) == size(sigmaDb, 1), 'DoE genome/RCS row mismatch');
n = size(old.samples, 1);
A = size(sigmaDb, 2);
samples = repmat(struct('x', zeros(1, size(old.samples, 2)), 'sigmaDb', zeros(1, A)), n, 1);
for k = 1:n
    samples(k).x = old.samples(k, :);
    samples(k).sigmaDb = sigmaDb(k, :);
end
if nargin < 1
    out = [tempname '.mat']; cleanup = true;
else
    out = outFile; cleanup = false;
end
model = uav_rcs_fit(samples, cfg, out, struct('angles_deg', old.angles_deg));
assert(isfile(out), 'fit did not save a model');
% The shipped legacy quadratic interpolant is intentionally replaced by the
% current compact model. Verify that the loader actually applies this file.
cfg.stealth.surrogateFile = out;
g = uav_decode(samples(1).x, cfg);
[~, ~, predInfo] = uav_rcs_predict(g, cfg.stealth);
% The LOOCV gate may declare the analytic fallback for some aspects; the
% source string must disclose whichever path actually ships.
if any(strcmp(model.method, 'analytic'))
    assert(contains(predInfo.source, 'analytic'), 'fallback aspects not disclosed in the applied source');
else
    assert(contains(predInfo.source, 'Hertzon-calibrated'), 'refitted model is not applied by uav_rcs_predict');
end
assert(isequal(size(model.cvPredictionsDb), [n A]), 'LOOCV prediction shape');
assert(all(isfinite(model.cvPredictionsDb(:))), 'non-finite LOOCV prediction');
shipped = ~strcmp(model.method, 'analytic');
assert(all(isfinite(model.r2Cv(shipped))) && all(isfinite(model.rmseCvDb(shipped))), 'non-finite CV metrics on shipped aspects');
if any(~shipped)
    assert(all(isnan(model.r2Cv(~shipped))), 'fallback aspects must carry NaN shipped scores');
    assert(isfield(model, 'gate') && isfield(model, 'r2Attempted'), 'gate disclosure missing');
end
assert(isequaln(model.r2, model.r2Cv), 'headline R2 must be cross-validated');
assert(isfield(model, 'r2Train') && isfield(model, 'validationMethod'), 'training/validation provenance missing');
if cleanup, delete(out); end
fprintf('test_rcs_fit: PASS; train R2=%s, LOOCV R2=%s (NaN = declared analytic fallback), RMSE=%s dB, gate=%s\n', ...
    mat2str(round(model.r2Train, 4)), mat2str(round(model.r2Cv, 4)), mat2str(round(model.rmseCvDb, 4)), ...
    mat2str(model.gate.failedAspectAngles_deg));
end
