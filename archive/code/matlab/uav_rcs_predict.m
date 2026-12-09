function [sigmaLin, sigmaDb, info] = uav_rcs_predict(g, stealth)
%UAV_RCS_PREDICT Fast monostatic RCS of decoded designs (m^2 and dBsm).
%   [sigmaLin, sigmaDb, info] = uav_rcs_predict(g, stealth)
%
%   This is the only RCS routine the EA calls.  It evaluates the analytic
%   physical-optics baseline and adds the residual correction of the
%   Hertzon-calibrated surrogate stored in stealth.surrogateFile.  A
%   missing/unreadable surrogate is not an error: the analytic baseline is
%   returned and info.source says so.  Full-wave FEM is never executed inside
%   the EA loop.
%
%   sigmaLin : N x A (m^2), sigmaDb : N x A (dBsm), A = requested aspects.

persistent cache
mdl = struct('beta', [], 'mu', [], 'sd', [], 'source', 'analytic physical optics', ...
    'angles_deg', [], 'frequency_GHz', [], 'kaModel', [], 'createdUtc', '');

angles = [0 45 90];
if isfield(stealth, 'aspectAngles_deg') && ~isempty(stealth.aspectAngles_deg)
    angles = double(stealth.aspectAngles_deg(:)');
end
file = '';
if isfield(stealth, 'surrogateFile') && ~isempty(stealth.surrogateFile)
    file = char(stealth.surrogateFile);
    if ~isAbsolute(file)
        here = fileparts(mfilename('fullpath'));
        file = fullfile(here, '..', file);
    end
end

if ~isempty(file) && isfile(file)
    st = dir(file);
    key = sprintf('%s|%.0f', file, st.datenum * 86400);
    if isempty(cache) || ~strcmp(cache.key, key)
        try
            S = load(file);
            if isfield(S, 'model'), mdl = S.model; end
            cache = struct('key', key, 'model', mdl);
        catch
            cache = struct('key', key, 'model', mdl);
        end
    else
        mdl = cache.model;
    end
end

[sigmaLin, sigmaDb, detail] = uav_rcs_analytic(g, stealth);

% Apply the calibrated residual, one coefficient set per aspect angle.
if ~isempty(mdl.beta) && isfield(mdl, 'beta')
    % Only apply a fitted residual at an aspect angle the DoE actually saw.
    % Otherwise a changed aspect list would silently reuse the wrong column.
    fitAngles = angles;
    if isfield(mdl, 'angles_deg') && ~isempty(mdl.angles_deg)
        fitAngles = double(mdl.angles_deg(:)');
    end
    applied = false;
    for k = 1:numel(angles)
        j = find(abs(fitAngles - angles(k)) < 1e-9, 1);
        if isempty(j) || j > size(mdl.beta, 2), continue; end
        [X, ~] = uav_rcs_features(g, angles(k));
        if isfield(mdl, 'featureIndex') && ~isempty(mdl.featureIndex)
            X = X(:, mdl.featureIndex);
        end
        useAnalytic = isfield(mdl, 'method') && numel(mdl.method) >= j ...
            && any(strcmp(mdl.method(j), {'analytic', '"analytic"'}));
        if useAnalytic
            % LOOCV acceptance gate (R2 > 0.7) failed for this aspect: the
            % analytic PO baseline stands and NO surrogate residual is
            % applied.  Declared in model.gate / model.source - never silent.
            continue;
        end
        useGp = isfield(mdl, 'method') && numel(mdl.method) >= j && isfield(mdl, 'gp') ...
            && isfield(mdl.gp, 'Xs') && j <= size(mdl.gp.alpha, 2) ...
            && any(strcmp(mdl.method(j), {'gp', '"gp"'}));
        if useGp
            % Kriging residual: kernel vector between the query point and the
            % stored standardized DoE samples, applied to the fitted alpha.
            zq = (X - mdl.mu) ./ mdl.sd;
            gp = mdl.gp;
            kv = gp.sf2(j) * exp(-0.5 * sum(((gp.Xs - zq).^2) / gp.ell(j)^2, 2));
            resid = kv' * gp.alpha(:, j);
        else
            Z = (X - mdl.mu) ./ mdl.sd;
            if isfield(mdl, 'polynomialDegree') && mdl.polynomialDegree > 1
                Z = [ones(size(Z, 1), 1), Z, Z.^2];
            else
                Z = [ones(size(Z, 1), 1), Z];
            end
            % A surrogate fitted with a different feature set (or an older .mat
            % without featureIndex) must not be applied with the wrong columns.
            if size(Z, 2) ~= size(mdl.beta, 1)
                continue;
            end
            resid = Z * mdl.beta(:, j);
        end
        if isfield(mdl, 'residualRange') && size(mdl.residualRange, 1) >= j
            resid = min(max(resid, mdl.residualRange(j, 1)), mdl.residualRange(j, 2));
        end
        % UNIT TRUTH (2026-12-09): the residual model is trained on
        % sigmaDb - baselineDb, i.e. resid is in DECIBELS. The application
        % must therefore be sigmaLin .* 10.^(resid/10) (= +resid dB).
        % The former 10.^(resid) applied dB residuals as log10 - 10x too
        % strong - and silently distorted every surrogate prediction and
        % every EA stealth fitness evaluation since the first surrogate.
        sigmaLin(:, k) = sigmaLin(:, k) .* 10.^(resid / 10);
        applied = true;
        % Permanent unit-truth assertion: the returned dB must equal
        % baseline dB + applied residual dB to 1e-6 (multiplicative in
        % linear space is additive in dB).  sigmaDb still holds the
        % analytic baseline in dB at this point (it is recomputed after
        % the loop).
        if isfield(mdl, 'residualRange') && size(mdl.residualRange, 1) >= j
            assert(max(abs(10 * log10(max(sigmaLin(:, k), 1e-300)) ...
                - (sigmaDb(:, k) + resid))) < 1e-6, ...
                'uav:rcs:unitTruth', ...
                'RCS prediction violated the dB unit-truth identity at aspect %.1f deg', angles(k));
        end
    end
    if applied
        mdl.source = ['Hertzon-calibrated surrogate (' mdl.source ')'];
    end
end
sigmaLin = max(sigmaLin, 1e-8);
sigmaDb = 10 * log10(sigmaLin);

info.source = mdl.source;
info.angles_deg = angles;
info.surrogateFile = file;
info.frequency_GHz = getf(stealth, 'frequency_GHz', 3.0);
info.kaModel = getf(stealth, 'kaModel', 8.0);
info.baseline = detail;
info.model = mdl;
end

function tf = isAbsolute(p)
p = char(p);
tf = false;
if isempty(p), return; end
if numel(p) >= 2 && p(2) == ':', tf = true; return; end
if p(1) == '/' || p(1) == '\', tf = true; end
end

function v = getf(s, name, def)
if isfield(s, name) && ~isempty(s.(name)), v = double(s.(name)); else, v = def; end
end
