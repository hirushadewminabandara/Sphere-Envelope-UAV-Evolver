function [etaInt, etaTrim] = uav_node_efficiency(g, K)
%UAV_NODE_EFFICIENCY Thrust efficiency factors from node (thruster/engine) placement.
%   etaInt : mean hull-interference factor; a node facing straight forward at
%            the equator loses K.kInt of its thrust.
%   etaTrim: thrust-line vs CG vertical mismatch, 1/(1 + K.kTrimZ*|sin(lat) - cgZ|).
lat = deg2rad(g.nodeLat);
j = 0:max(g.nNodes)-1;
lam = 2*pi .* (j + g.nodePhase) ./ g.nNodes;                % N x nMax azimuths
mask = j < g.nNodes;
etaInt = sum(mask .* (1 - K.kInt .* max(cos(lam), 0) .* cos(lat)), 2) ./ g.nNodes;
etaTrim = 1 ./ (1 + K.kTrimZ .* abs(sin(lat) - g.cgFrac(:, 3)));
end
