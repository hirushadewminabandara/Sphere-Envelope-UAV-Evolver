function test_rcs_predict_truth(outFile)
%TEST_RCS_PREDICT_TRUTH Known-truth regression for the surrogate prediction.
%   test_rcs_predict_truth()          - checks the SHIPPED model in place.
%   test_rcs_predict_truth(outFile)   - checks a candidate model file.
%
%   Purpose (2026-12-09, pivot integrity Step 1): the residual application
%   in uav_rcs_predict used 10.^resid (dB residuals applied as log10, 10x
%   too strong).  This test predicts DoE training samples whose full-wave
%   truth is known from the DoE itself and asserts the prediction error is
%   within 2x the shipped LOOCV RMSE at that aspect.  On a training sample
%   the expected error is near the interpolation floor, so 2x RMSE is a
%   generous but meaningful bound.

if nargin < 1, outFile = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'models', 'rcs_surrogate.mat'); end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(fullfile(root, 'matlab'));

S = load(outFile); mdl = S.model;
cfg = uav_config();
cfg.stealth.aspectAngles_deg = mdl.angles_deg;

% Known-truth samples: 18 (the former "305 dBsm" case), 4 (fully converged
% across all aspects), 27 (smallest geometry).  Truth = the DoE's solved
% dBsm from rcs_doe.csv (the same values the fit trained on).
T = readtable(fullfile(root, 'models', 'rcs_doe.csv'));
sigTruth = table2array(T(:, 2:end));            % n x A, dBsm
ids = [18, 4, 27];
i90 = find(abs(mdl.angles_deg - 90) < 1e-9, 1);
assert(~isempty(i90), 'the shipped model has no 90 deg aspect');

for m = 1:numel(ids)
    k = ids(m);
    g = uav_decode(mdl.samples(k, :), cfg);
    [~, dbg, info] = uav_rcs_predict(g, cfg.stealth);
    a90 = find(abs(info.angles_deg - 90) < 1e-9);
    err = dbg(a90) - sigTruth(k, i90);
    rmse90 = mdl.rmseCvDb(i90);
    assert(abs(err) < 2 * rmse90, ...
        'sample %d: 90 deg prediction error %.2f dB exceeds 2 x LOOCV RMSE (%.2f dB)', k, err, 2 * rmse90);
    fprintf('sample %2d: predict %.3f dBsm | truth %.3f dBsm | error %+.3f dB (< 2 x RMSE %.2f dB) OK\n', ...
        k, dbg(a90), sigTruth(k, i90), err, 2 * rmse90);
end
% The unit-truth assertion inside uav_rcs_predict ran on every call above.
fprintf('test_rcs_predict_truth: PASS (3 known-truth samples, unit-truth assertion active)\n');
end
