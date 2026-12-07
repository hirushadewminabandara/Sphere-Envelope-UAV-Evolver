function model = uav_rcs_fit(samples, cfg, outFile, meta)
%UAV_RCS_FIT Fit the fast RCS residual surrogate from Hertzon DoE samples.
%   model = uav_rcs_fit(samples, cfg, outFile, meta)
%
%   samples(k).x        genome row (1 x nGenes)
%   samples(k).sigmaDb  1 x A monostatic RCS in dBsm from Hertzon
%
%   The surrogate is a ridge-regularised linear model on a compact,
%   physically relevant subset of uav_rcs_features.  It learns the *residual*
%   between the full-wave result and the analytic physical-optics baseline.
%   With ~12 DoE samples a 15-feature quadratic would be pure interpolation
%   (and oscillate between samples), so the fit deliberately uses 8 features
%   and no cross terms, and the applied residual is clipped to the range seen
%   in the DoE.  Outside the sampled box it therefore degrades to the
%   analytic model instead of extrapolating wildly.  Linear ridge regression
%   is chosen over Kriging because a DoE of this size cannot support a stable
%   GP in 15 dimensions; the interface is the same if a GP is substituted.

if nargin < 3 || isempty(outFile)
    here = fileparts(mfilename('fullpath'));
    outFile = fullfile(here, '..', 'models', 'rcs_surrogate.mat');
end
if nargin < 4, meta = struct(); end
n = numel(samples);
if n < 6
    error('uav:rcs', 'At least 6 DoE samples are needed to fit the RCS surrogate (got %d).', n);
end
if isfield(meta, 'angles_deg') && ~isempty(meta.angles_deg)
    angles = double(meta.angles_deg(:)');
else
    error('uav:rcs', 'meta.angles_deg is required so the surrogate knows which aspect each coefficient set belongs to.');
end
A = numel(angles);
if numel(samples(1).sigmaDb) ~= A
    error('uav:rcs', 'Each sample needs %d RCS values (one per DoE aspect), got %d.', ...
        A, numel(samples(1).sigmaDb));
end
base = zeros(n, A);
y = zeros(n, A);
X0 = cell(1, A);
for k = 1:n
    g = uav_decode(samples(k).x, cfg);
    b = uav_rcs_analytic(g, cfg.stealth);
    base(k, :) = 10 * log10(max(b, 1e-12))';
end
for a = 1:A
    X0{a} = [];
    for k = 1:n
        gk = uav_decode(samples(k).x, cfg);
        [f, ~] = uav_rcs_features(gk, angles(a));
        X0{a}(k, :) = f;
    end
end
y = reshape([samples.sigmaDb], A, n)';   % n x A
y = y - base;                            % residual in log10(m^2)

% Feature subset: projected area / fineness / electrical size, node layout,
% and CG-Z.  Kept small enough (8 + intercept) for a ~12-sample DoE.
idx = [1 3 5 6 7 9 12 15];
beta = zeros(numel(idx) + 1, A); mu = []; sd = [];
r2Train = zeros(1, A); rmseTrain = zeros(1, A);
r2Cv = zeros(1, A); rmseCv = zeros(1, A); cvPred = nan(n, A);
residRange = zeros(A, 2);
lam = 0.01 * n;
for a = 1:A
    X = X0{a}(:, idx);
    if a == 1
        mu = mean(X, 1);
        sd = std(X, 0, 1);
        sd(sd < 1e-9) = 1;
    end
    Z = [ones(n, 1), (X - mu) ./ sd];    % linear ridge, no cross terms
    P = eye(size(Z, 2)); P(1, 1) = 0;
    betaA = (Z' * Z + lam * P) \ (Z' * y(:, a));
    pred = Z * betaA;
    r2Train(a) = 1 - sum((y(:, a) - pred).^2) / max(sum((y(:, a) - mean(y(:, a))).^2), eps);
    rmseTrain(a) = sqrt(mean((y(:, a) - pred).^2));
    residRange(a, :) = [min(y(:, a)), max(y(:, a))];
    beta(:, a) = betaA;

    % Leave one complete geometry out at a time. All of its aspect solves are
    % excluded together, so the score measures generalisation to new shapes,
    % not interpolation of the training set. Scaling is refitted inside each
    % fold to avoid leaking the held-out sample into the normalisation.
    for holdout = 1:n
        tr = true(n, 1); tr(holdout) = false;
        muCv = mean(X0{1}(tr, idx), 1);
        sdCv = std(X0{1}(tr, idx), 0, 1); sdCv(sdCv < 1e-9) = 1;
        Ztr = [ones(n - 1, 1), (X(tr, :) - muCv) ./ sdCv];
        Zte = [1, (X(holdout, :) - muCv) ./ sdCv];
        betaCv = (Ztr' * Ztr + lam * P) \ (Ztr' * y(tr, a));
        cvPred(holdout, a) = Zte * betaCv;
    end
    r2Cv(a) = 1 - sum((y(:, a) - cvPred(:, a)).^2) / max(sum((y(:, a) - mean(y(:, a))).^2), eps);
    rmseCv(a) = sqrt(mean((y(:, a) - cvPred(:, a)).^2));
end

model.beta = beta;
model.mu = mu;
model.sd = sd;
[~, allNames] = uav_rcs_features(uav_decode(samples(1).x, cfg), angles(1));
model.featureNames = allNames(idx);
% Backward-compatible headline scores now mean cross-validated quality.
% Training scores are retained separately and must never be presented as
% evidence that the surrogate generalises.
model.r2 = r2Cv;
model.rmseLog10 = rmseCv;
model.r2Train = r2Train;
model.rmseTrainDb = rmseTrain;
model.r2Cv = r2Cv;
model.rmseCvDb = rmseCv;
model.cvPredictionsDb = cvPred;
model.validationMethod = 'leave-one-geometry-out cross-validation; all aspect solves held out together';
model.angles_deg = angles;
model.featureIndex = idx;
model.residualRange = residRange;
model.polynomialDegree = 1;
model.nSamples = n;
model.source = 'Hertzon FEM DoE, LHS + ridge polynomial residual';
model.createdUtc = datestr(now, 'yyyy-mm-dd HH:MM:SS');
model.frequency_GHz = getf(cfg.stealth, 'frequency_GHz', 3.0);
model.kaModel = getf(cfg.stealth, 'kaModel', 8.0);
model.samples = vertcat(samples.x);   % one genome per row; legacy files used 13 x N
if isfield(meta, 'hertzonVersion'), model.hertzonVersion = meta.hertzonVersion; end
if isfield(meta, 'notes'), model.notes = meta.notes; end

d = fileparts(outFile);
if ~isfolder(d), mkdir(d); end
save(outFile, 'model');
fprintf('RCS surrogate: %d samples, train R^2 = %s, LOOCV R^2 = %s, LOOCV RMSE = %s dB, saved %s\n', n, ...
    mat2str(round(r2Train, 3)), mat2str(round(r2Cv, 3)), mat2str(round(rmseCv, 3)), outFile);
end

function v = getf(s, name, def)
if isfield(s, name) && ~isempty(s.(name)), v = double(s.(name)); else, v = def; end
end
