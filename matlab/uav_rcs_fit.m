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

% ---- Kriging/GP comparison (base MATLAB, no toolbox) -----------------------
% The task spec asks for a Kriging/GP surrogate.  With 31 samples in 8
% features a GP is viable, so fit one per aspect (squared-exponential kernel,
% isotropic length scale, hyperparameters by log-marginal-likelihood grid,
% leave-one-geometry-out CV exactly like the ridge) and ship, per aspect,
% whichever method has the higher LOOCV R^2.  Both scores are stored.
gpR2Cv = zeros(1, A); gpRmseCv = zeros(1, A); gpPredCv = nan(n, A);
gpHyp = nan(3, A);   % [ell; sf2; sn2] per aspect (fitted on all samples)
gpAlpha = nan(n, A);
for a = 1:A
    Xall = X0{1}(:, idx);
    Za = (Xall - mu) ./ sd;
    [predCv, hyp] = uav_gp_loocv(Za, y(:, a), struct('folds', n));
    gpPredCv(:, a) = predCv;
    gpR2Cv(a) = 1 - sum((y(:, a) - predCv).^2) / max(sum((y(:, a) - mean(y(:, a))).^2), eps);
    gpRmseCv(a) = sqrt(mean((y(:, a) - predCv).^2));
    gpHyp(:, a) = hyp;
    % Deployment fit on all samples with the selected hyperparameters.
    [~, alphaAll] = uav_gp_fit(Za, y(:, a), hyp(1), hyp(2), hyp(3));
    gpAlpha(:, a) = alphaAll;
end
useGp = gpR2Cv > r2Cv;
method = arrayfun(@(k) string("ridge"), 1:A);
method(useGp) = "gp";

% LOOCV acceptance gate (locked spec, Fix 1): any aspect whose shipped
% surrogate does not reach LOOCV R^2 > 0.7 falls back to the analytic PO
% baseline - the surrogate residual is NOT applied there.  The attempted
% score is retained for disclosure (model.r2Attempted); the headline scores
% are NaN for fallback aspects so no surrogate quality is claimed where the
% gate failed, and the fallback is named in the model source string.
GATE_R2 = 0.7;
r2Best = r2Cv;
r2Best(useGp) = gpR2Cv(useGp);
gateFail = r2Best <= GATE_R2;
method(gateFail) = "analytic";
r2Ship = r2Cv;   r2Ship(useGp) = gpR2Cv(useGp);
rmseShip = rmseCv; rmseShip(useGp) = gpRmseCv(useGp);
r2Ship(gateFail) = NaN;
rmseShip(gateFail) = NaN;
model.beta = beta;
model.mu = mu;
model.sd = sd;
model.method = cellstr(method);
model.gate = struct('threshold', GATE_R2, 'failedAspectAngles_deg', angles(gateFail), ...
    'action', 'analytic PO fallback (no surrogate residual applied)');
model.ridgeR2Cv = r2Cv;
model.ridgeRmseCvDb = rmseCv;
model.gpR2Cv = gpR2Cv;
model.gpRmseCvDb = gpRmseCv;
model.gp = struct('Xs', (X0{1}(:, idx) - mu) ./ sd, 'alpha', gpAlpha, ...
    'ell', gpHyp(1, :), 'sf2', gpHyp(2, :), 'sn2', gpHyp(3, :), ...
    'residualRange', residRange);
[~, allNames] = uav_rcs_features(uav_decode(samples(1).x, cfg), angles(1));
model.featureNames = allNames(idx);
% Backward-compatible headline scores now mean cross-validated quality of the
% SHIPPED method (ridge, GP, or the declared analytic fallback per aspect).
% Training scores and the attempted-but-gate-failed scores are retained
% separately and must never be presented as evidence that the surrogate
% generalises.
model.r2 = r2Ship;
model.rmseLog10 = rmseShip;
model.r2Train = r2Train;
model.rmseTrainDb = rmseTrain;
model.r2Cv = r2Ship;
model.rmseCvDb = rmseShip;
model.r2Attempted = r2Best;
model.cvPredictionsDb = cvPred;
model.gpPredictionsCv = gpPredCv;
model.validationMethod = 'leave-one-geometry-out cross-validation; all aspect solves held out together';
model.methodNote = sprintf(['%d of %d aspects ship the ridge residual, %d the GP; ' ...
    '%d aspect(s) below the LOOCV R2 > %.1f gate fall back to the analytic PO baseline: %s deg'], ...
    nnz(method == "ridge"), A, nnz(method == "gp"), nnz(gateFail), GATE_R2, ...
    strjoin(string(angles(gateFail)), '/'));
model.angles_deg = angles;
model.featureIndex = idx;
model.residualRange = residRange;
model.polynomialDegree = 1;
model.nSamples = n;
if any(gateFail)
    model.source = sprintf('Hertzon FEM DoE, LHS + per-aspect ridge-or-GP residual; analytic PO fallback (LOOCV R2 <= %.1f gate) for aspects: %s deg', ...
        GATE_R2, strjoin(string(angles(gateFail)), '/'));
else
    model.source = 'Hertzon FEM DoE, LHS + per-aspect ridge-or-GP residual';
end
model.createdUtc = datestr(now, 'yyyy-mm-dd HH:MM:SS');
model.frequency_GHz = getf(cfg.stealth, 'frequency_GHz', 3.0);
model.kaModel = getf(cfg.stealth, 'kaModel', 8.0);
model.samples = vertcat(samples.x);   % one genome per row; legacy files used 13 x N
if isfield(meta, 'hertzonVersion'), model.hertzonVersion = meta.hertzonVersion; end
if isfield(meta, 'notes'), model.notes = meta.notes; end

d = fileparts(outFile);
if ~isfolder(d), mkdir(d); end
save(outFile, 'model');
fprintf('RCS surrogate: %d samples, train R^2 = %s, LOOCV R^2 = %s, LOOCV RMSE = %s dB, %s, saved %s\n', n, ...
    mat2str(round(r2Train, 3)), mat2str(round(r2Ship, 3)), mat2str(round(rmseShip, 3)), ...
    model.methodNote, outFile);
end

function v = getf(s, name, def)
if isfield(s, name) && ~isempty(s.(name)), v = double(s.(name)); else, v = def; end
end

function [pred, hyp] = uav_gp_loocv(Z, y, opts) %#ok<INUSD>
%UAV_GP_LOOCV Leave-one-out CV of a squared-exponential GP whose
% hyperparameters (ell, sf2, sn2) are re-selected inside every fold by
% maximising the log marginal likelihood on a small fixed grid.
n = size(Z, 1);
pred = nan(n, 1);
grid = struct('ell', [0.25 0.5 1 2 4], 'sf2', [1 4 16], 'sn2', [1e-4 1e-3 1e-2 1e-1]);
for holdout = 1:n
    tr = true(n, 1); tr(holdout) = false;
    best = struct('lml', -inf, 'ell', 1, 'sf2', 1, 'sn2', 1e-2);
    for ell = grid.ell
        for sf2 = grid.sf2
            for sn2 = grid.sn2
                K = uav_gp_kernel(Z(tr, :), ell, sf2) + (sn2 + 1e-10) * eye(sum(tr));
                lml = uav_gp_lml(y(tr), K);
                if isfinite(lml) && lml > best.lml
                    best = struct('lml', lml, 'ell', ell, 'sf2', sf2, 'sn2', sn2);
                end
            end
        end
    end
    pred(holdout) = uav_gp_predict(Z(tr, :), y(tr), Z(holdout, :), best.ell, best.sf2, best.sn2);
end
% Deployment hyperparameters: same grid, fitted on all samples.
best = struct('lml', -inf, 'ell', 1, 'sf2', 1, 'sn2', 1e-2);
for ell = grid.ell
    for sf2 = grid.sf2
        for sn2 = grid.sn2
            K = uav_gp_kernel(Z, ell, sf2) + (sn2 + 1e-10) * eye(n);
            lml = uav_gp_lml(y, K);
            if isfinite(lml) && lml > best.lml
                best = struct('lml', lml, 'ell', ell, 'sf2', sf2, 'sn2', sn2);
            end
        end
    end
end
hyp = [best.ell; best.sf2; best.sn2];
end

function K = uav_gp_kernel(Z, ell, sf2)
D2 = max(sum(Z.^2, 2) + sum(Z.^2, 2)' - 2 * (Z * Z'), 0);
K = sf2 * exp(-0.5 * D2 / ell^2);
end

function lml = uav_gp_lml(y, K)
[R, p] = chol(K);
if p > 0, lml = -inf; return; end
a = R' \ (R \ y);
lml = -0.5 * (y' * a) - sum(log(diag(R))) - numel(y) / 2 * log(2 * pi);
end

function [mu, alpha] = uav_gp_fit(Z, y, ell, sf2, sn2)
K = uav_gp_kernel(Z, ell, sf2) + (sn2 + 1e-10) * eye(size(Z, 1));
[R, p] = chol(K);
if p > 0, K = K + 1e-8 * eye(size(K, 1)); [R, ~] = chol(K); end
alpha = R' \ (R \ y);
mu = []; %#ok<NASGU>
end

function mu = uav_gp_predict(Ztr, ytr, z, ell, sf2, sn2)
k = sf2 * exp(-0.5 * sum(((Ztr - z).^2) / ell^2, 2));
K = uav_gp_kernel(Ztr, ell, sf2) + (sn2 + 1e-10) * eye(size(Ztr, 1));
[R, p] = chol(K);
if p > 0, K = K + 1e-8 * eye(size(K, 1)); [R, ~] = chol(K); end
a = R' \ (R \ ytr);
mu = k' * a;
end
