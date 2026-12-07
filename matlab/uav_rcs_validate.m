function v = uav_rcs_validate(x, cfg)
%UAV_RCS_VALIDATE Full Hertzon run of the final best design vs the surrogate.
%   v = uav_rcs_validate(bestGenome, cfg)
%   v.available, v.angles_deg, v.surrogate_dBsm, v.hertzon_dBsm,
%   v.error_dB, v.hertzonVersion, v.note, v.seconds
%
%   This is the only full-wave call after the EA.  A failure is reported in
%   the run (and the UI) instead of aborting the export: the surrogate result
%   is still shown, clearly marked as unvalidated.

v = struct('available', false, 'angles_deg', cfg.stealth.aspectAngles_deg(:)', ...
    'surrogate_dBsm', [], 'hertzon_dBsm', [], 'error_dB', [], 'converged', [], ...
    'hertzonVersion', '', 'note', '', 'seconds', NaN, 'workDir', '', 'logFile', '');
t0 = tic;
try
    [~, sigDb] = uav_rcs_predict(uav_decode(x, cfg), cfg.stealth);
    v.surrogate_dBsm = sigDb(1, :);
    [sig, rep] = uav_rcs_hertzon(x, cfg, struct('maxPasses', 4, 'timeout_s', 900));
    v.hertzon_dBsm = 10 * log10(max(sig(1, :), 1e-12));
    v.error_dB = v.hertzon_dBsm - v.surrogate_dBsm;
    v.hertzonVersion = rep.hertzon;
    v.workDir = rep.workDir;
    v.logFile = rep.logFile;
    s1 = rep.samples(1);
    if isfield(s1, 'converged'), v.converged = s1.converged; end
    nConv = countTrue(v.converged);
    v.available = true;
    v.note = sprintf(['Full-wave Hertzon validation (%d aspect angles); %d/%d mesh-converged. ' ...
        'Any non-converged value is an estimate, not a validated RCS.'], ...
        numel(v.angles_deg), nConv, numel(v.angles_deg));
catch ME
    v.note = ['Hertzon validation unavailable: ' ME.message];
end
v.seconds = toc(t0);
end

function n = countTrue(c)
n = 0;
if isempty(c), return; end
if iscell(c)
    for k = 1:numel(c)
        n = n + (islogical(c{k}) && c{k});
    end
elseif islogical(c) || isnumeric(c)
    n = sum(c(:) == 1);
end
end
