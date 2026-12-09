function [freqsGHz, anglesDeg, mapDb] = uav_rcs_map(x, cfg, nFreq, nAngle)
%UAV_RCS_MAP RCS surrogate over frequency and aspect for the best design.
%   [freqsGHz, anglesDeg, mapDb] = uav_rcs_map(bestGenome, cfg)
%   mapDb is nFreq x nAngle in dBsm.  The frequency axis sweeps +/-50 % of
%   the requested band centre; the surrogate's shape correction is reused.
if nargin < 3, nFreq = 25; end
if nargin < 4, nAngle = 37; end
f0 = cfg.stealth.frequency_GHz;
freqsGHz = linspace(max(0.05, 0.5 * f0), 1.5 * f0, nFreq);
anglesDeg = linspace(0, 180, nAngle);
g = uav_decode(x, cfg);
mapDb = zeros(nFreq, nAngle);
st = cfg.stealth;
for i = 1:nFreq
    st.frequency_GHz = freqsGHz(i);
    st.aspectAngles_deg = anglesDeg;
    [~, db] = uav_rcs_predict(g, st);
    mapDb(i, :) = db(1, :);
end
end
