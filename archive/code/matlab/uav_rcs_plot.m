function uav_rcs_plot(anglesDeg, sigmaDb, outFile, titleText)
%UAV_RCS_PLOT Polar RCS plot (dBsm vs aspect angle) for the run report.
if nargin < 4, titleText = 'Monostatic RCS vs aspect angle'; end
anglesDeg = double(anglesDeg(:)');
sigmaDb = double(sigmaDb(:)');
if numel(anglesDeg) < 2
    anglesDeg = [0 360];
    sigmaDb = [sigmaDb sigmaDb];
end
th = deg2rad([anglesDeg anglesDeg(1)]);
r = [sigmaDb sigmaDb(1)];
% Map dBsm to a positive radius; keep the true values in the labels.
rmin = floor(min(r) - 2);
rmax = ceil(max(r) + 2);
if rmax - rmin < 4, rmax = rmin + 4; end
rad = r - rmin;
fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 560 520]);
polarplot(th, rad, 'LineWidth', 1.8); hold on;
polarplot(th, rad, 'o', 'MarkerSize', 4);
ax = gca; ax.ThetaZeroLocation = 'right'; ax.ThetaDir = 'counterclockwise';
rticks(linspace(0, rmax - rmin, 5));
rticklabels(arrayfun(@(v) sprintf('%g dBsm', v + rmin), linspace(0, rmax - rmin, 5), 'UniformOutput', false));
title(sprintf('%s (radial: %g to %g dBsm)', titleText, rmin, rmax));
exportgraphics(fig, outFile, 'Resolution', 140); close(fig);
end
