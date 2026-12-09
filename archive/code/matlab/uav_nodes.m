function [P, azimuthDeg] = uav_nodes(g, i)
%UAV_NODES Thruster node coordinates (n x 3, metres) on the ellipsoid surface
%for decoded individual i: one ring at latitude nodeLat, evenly spaced in
%azimuth, first node offset by nodePhase * (360/n).
if nargin < 2, i = 1; end
n   = g.nNodes(i);
lat = deg2rad(g.nodeLat(i));
lam = 2*pi*((0:n-1)' + g.nodePhase(i)) / n;
P = [g.a(i)*cos(lat)*cos(lam), g.b(i)*cos(lat)*sin(lam), g.c(i)*sin(lat)*ones(n,1)];
azimuthDeg = rad2deg(lam);
end
