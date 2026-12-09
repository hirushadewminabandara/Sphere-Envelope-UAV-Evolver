function z = uav_fw_sizing(g, K)
%UAV_FW_SIZING Conventional-aircraft dimensions for decoded fixed-wing designs.
%   Vectorised (N x 1 fields). Shared by the performance model and the 3D
%   layout so the drawing and the physics always describe the same aircraft.
%   Frame: x forward (wing aerodynamic centre at x = 0), y left, z up.
F = K.fw;
[xi, r] = fuselage_profile();

% ---- Fuselage: rounded nose, constant section, tapered tail cone --------
z.L = 2 .* g.a;                                   % length, m
z.bf = g.b; z.cf = g.c;                           % max half-width / half-height
z.xNose = F.noseFrac .* z.L;
z.xTail = z.xNose - z.L;
Pe = pi .* (3 .* (z.bf + z.cf) - sqrt((3 .* z.bf + z.cf) .* (z.bf + 3 .* z.cf)));  % Ramanujan perimeter
z.fusVolume = pi .* z.bf .* z.cf .* z.L .* trapz(xi, r.^2);
z.fusWetted = Pe .* z.L .* trapz(xi, r);
z.profXi = xi; z.profR = r;

% ---- Wing: tapered, unswept quarter-chord, dihedral, shoulder mounted ----
lam = F.taper;
z.span = g.wingSpan; z.S = g.wingArea;
z.cRoot = 2 .* z.S ./ (z.span .* (1 + lam));
z.cTip = lam .* z.cRoot;
z.mac = 2/3 .* z.cRoot .* (1 + lam + lam^2) ./ (1 + lam);
z.zWing = F.wingZfrac .* z.cf;

% ---- Tail sized by volume coefficients -----------------------------------
% Tail root trailing edge sits at the fuselage end; the arm depends on the
% tail chord, so iterate (converges in a few steps).
z.arm = (F.tailPos - F.noseFrac) .* z.L;          % initial guess: wing AC -> tail AC
for it = 1:8
    z.Sh = g.hTailVol .* z.S .* z.mac ./ z.arm;
    z.bh = sqrt(F.ARh .* z.Sh);
    z.crh = 2 .* z.Sh ./ (z.bh .* (1 + F.taperH));
    z.arm = max(-(z.xTail + 0.75 .* z.crh), 0.3 .* z.L);
end
z.Sv = g.vTailVol .* z.S .* z.span ./ z.arm;
z.hv = sqrt(F.ARv .* z.Sv);
z.crv = 2 .* z.Sv ./ (z.hv .* (1 + F.taperV));
z.xTailAC = -z.arm;

% ---- Engines: wing pairs (+ a nose engine when the count is odd) ---------
n = g.nNodes;
z.nWing = 2 .* floor(n ./ 2);
z.hasNose = mod(n, 2) == 1;
z.etaInner = g.engineSpan;
z.etaOuter = min(g.engineSpan + 0.25, 0.9);       % second pair (4-engine designs)
z.yInner = z.etaInner .* z.span ./ 2;
z.yOuter = z.etaOuter .* z.span ./ 2;
z.yCritical = z.yInner;                           % engine-out yaw arm
z.yCritical(z.nWing >= 4) = z.yOuter(z.nWing >= 4);
Pkw = g.nodePower ./ 1000;
z.nacD = F.nacDiam .* sqrt(Pkw);
z.nacL = F.nacLen .* z.nacD;
z.propR = 0.5 .* F.propDiam .* Pkw.^0.25;
z.zEngine = z.zWing + z.yInner .* tand(F.dihedral_deg) - 0.35 .* z.nacD;   % under-slung
end

function [xi, r] = fuselage_profile()
% Normalised radius vs station xi (0 = nose, 1 = tail): elliptic nose to
% 20 %, constant section to 62 %, linear tail cone to 15 % radius.
xi = linspace(0, 1, 201);
r = ones(size(xi));
nose = xi < 0.2;
r(nose) = sqrt(1 - ((0.2 - xi(nose)) / 0.2).^2);
cone = xi > 0.62;
r(cone) = 1 - 0.85 .* (xi(cone) - 0.62) ./ 0.38;
end
