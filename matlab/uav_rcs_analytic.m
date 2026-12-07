function [sigmaLin, sigmaDb, detail] = uav_rcs_analytic(g, stealth)
%UAV_RCS_ANALYTIC Fast physical-optics baseline for the sphere-envelope UAV.
%   [sigmaLin, sigmaDb, detail] = uav_rcs_analytic(g, stealth)
%
%   Default surrogate ("documented, replaceable").  For a smooth perfectly
%   conducting ellipsoid the physical-optics specular return in a principal
%   direction equals the projected area.  The projected area of a tri-axial
%   ellipsoid for a unit look direction n is
%       A(n) = pi*a*b*c*sqrt((nx/a)^2 + (ny/b)^2 + (nz/c)^2)
%   which gives pi*b*c nose-on and pi*a*c beam-on.  A cosine roll-off models
%   the loss of the specular return between the principal axes.  Thruster
%   nodes are added as small PEC scatterers (lambda^2 scale) modulated by
%   ring latitude, azimuth phase and installed power.  The terms are all
%   analytical and vectorised; no solver is called.
%
%   Angles are monostatic aspect angles in the x-y plane:
%       0 deg   = nose-on (look along -x)
%       90 deg  = beam-on (look along -y)
%
%   The result is the *analytic* baseline.  uav_rcs_predict applies the
%   Hertzon-calibrated residual surrogate on top of it.

if nargin < 2, stealth = struct(); end
angles = stealthAngles(stealth);
lam = 299792458 / (getf(stealth, 'frequency_GHz', 3.0) * 1e9);   % m

a = g.a(:); b = g.b(:); c = g.c(:);
lat = getg(g, 'nodeLat', 0); phase = getg(g, 'nodePhase', 0);
N = numel(a); A = numel(angles);
sigmaLin = zeros(N, A);
nodeTerm = zeros(N, A);

for k = 1:A
    th = deg2rad(angles(k));
    n = [cos(th), sin(th), 0];
    Aproj = pi * a .* b .* c .* sqrt((n(1)./a).^2 + (n(2)./b).^2 + (n(3)./c).^2);
    % 1 at a principal axis, 0.55 at 45 deg: the specular point is not a
    % surface normal of the illuminated facet there.
    specular = 1 - 0.45 * abs(sin(2 * th));
    sigmaLin(:, k) = Aproj .* (0.72 * specular + 0.28) + 0.02 * Aproj;

    % Distributed thruster nodes: each is a small PEC scatterer.  A node ring
    % at latitude lat is seen less from the beam; the azimuth phase sets the
    % lobe pattern.  nNodes and nodePower change the total scattered power.
    vis = 0.35 + 0.65 * abs(cos(deg2rad(lat))) .* ...
        abs(cosd(angles(k) - 360 * phase));
    nodeTerm(:, k) = g.nNodes .* 0.025 .* lam^2 .* ...
        max(g.nodePower / 1000, 0.01).^(1/3) .* vis;
    sigmaLin(:, k) = sigmaLin(:, k) + nodeTerm(:, k);
end

sigmaLin = max(sigmaLin, 1e-6);
sigmaDb = 10 * log10(sigmaLin);

detail.lambda_m = lam;
detail.angles_deg = angles;
detail.nodeTerm_m2 = nodeTerm;
detail.model = 'physical optics + node scattering (analytic baseline)';
end

function v = getg(g, name, def)
if isfield(g, name), v = g.(name); else, v = def * ones(numel(g.a), 1); end
end

function v = getf(s, name, def)
if isfield(s, name) && ~isempty(s.(name)), v = double(s.(name)); else, v = def; end
end

function a = stealthAngles(s)
if isfield(s, 'aspectAngles_deg') && ~isempty(s.aspectAngles_deg)
    a = double(s.aspectAngles_deg(:)');
else
    a = [0 45 90];
end
a = max(min(a, 180), 0);
end
