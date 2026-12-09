function [L, tail, surfaces] = uav_fw_layout(g, i)
%UAV_FW_LAYOUT Full 3D layout of fixed-wing design i (decoded struct g) as
%drawable primitives (MATLAB frame: x forward, y left, z up; metres):
%   L.bodies  {fuselage, nacelles}: stations x, half-width ry, half-height rz, axis offset y0, z0
%   L.panels  {wing, tails, ailerons, flaps, elevators, rudder}: 4 planform corners + thickness
%   L.props   propeller discs: center, radius, axis
%   L.cg      centre of gravity
% tail: areas and volume coefficients; surfaces: control-surface table.
% Dimensions come from uav_fw_sizing, the same numbers the physics uses.
K = uav_model_constants(); F = K.fw;
z = structfun(@(v) pick(v, i), uav_fw_sizing(g, K), 'UniformOutput', false);
gi = structfun(@(v) v(i, :), g, 'UniformOutput', false);
half = z.span / 2; lam = F.taper; dih = tand(F.dihedral_deg);

% ---- Fuselage ------------------------------------------------------------
k = round(linspace(1, numel(z.profXi), 41));
bodies = {body('fuselage', 'fuselage', z.xNose - z.profXi(k) * z.L, z.bf * z.profR(k), z.cf * z.profR(k), 0, 0)};

% ---- Wing (+ ailerons, flaps) ----------------------------------------------
cw = @(y) z.cRoot * (1 - (1 - lam) * abs(y) / half);
wingZ = @(y) z.zWing + abs(y) * dih;
panels = {};
surfaces = {};
for s = [1 -1]
    side = sideName(s);
    panels{end+1} = trapezoid(['wing ' side], 'wing', 0, s * half, cw, @(y) 0.25 * cw(y), wingZ, 0.10 * z.mac); %#ok<AGROW>
    [panels{end+1}, surfaces{end+1}] = flapPanel(['aileron ' side], 'aileron', 'wing', s * F.ailSpan * half, F.ailChord, cw, @(y) 0.25 * cw(y), wingZ, 0.05 * z.mac); %#ok<AGROW>
    flapY = s * [max(F.flapSpan(1) * half, z.bf * 1.05), F.flapSpan(2) * half];
    [panels{end+1}, surfaces{end+1}] = flapPanel(['flap ' side], 'flap', 'wing', flapY, F.flapChord, cw, @(y) 0.25 * cw(y), wingZ, 0.05 * z.mac); %#ok<AGROW>
end

% ---- Horizontal tail (+ elevators) --------------------------------------------
crh = 2 * z.Sh / (z.bh * (1 + F.taperH)); hh = z.bh / 2;
ch = @(y) crh * (1 - (1 - F.taperH) * abs(y) / hh);
leH = @(y) z.xTailAC + 0.25 * ch(y);
zH = @(y) 0 * y;
for s = [1 -1]
    side = sideName(s);
    panels{end+1} = trapezoid(['htail ' side], 'htail', 0, s * hh, ch, leH, zH, 0.08 * crh); %#ok<AGROW>
    [panels{end+1}, surfaces{end+1}] = flapPanel(['elevator ' side], 'elevator', 'horizontal tail', s * [0.05 0.95] * hh, F.elevChord, ch, leH, zH, 0.04 * crh); %#ok<AGROW>
end

% ---- Vertical tail (+ rudder), swept leading edge ----------------------------------
crv = z.crv;
xiTE = (z.xNose - (z.xTail + crv)) / z.L;                     % fuselage station under the fin root
rTail = 1 - 0.85 * max(min(xiTE, 1) - 0.62, 0) / 0.38;
zRoot = 0.8 * rTail * z.cf;
leRoot = z.xTail + crv;                                         % fin root trailing edge at the fuselage end
cv = @(t) crv * (1 - (1 - F.taperV) * t);                       % t = 0 root .. 1 tip
leV = @(t) leRoot - t * z.hv * tand(F.sweepV_deg);
vpt = @(t, frac) [leV(t) - frac * cv(t), 0, zRoot + t * z.hv];
panels{end+1} = struct('name', 'fin', 'kind', 'vtail', 'verts', [vpt(0, 0); vpt(1, 0); vpt(1, 1); vpt(0, 1)], 'thickness', 0.08 * crv);
t0 = F.rudSpan(1); t1 = F.rudSpan(2); hf = 1 - F.rudChord;
panels{end+1} = struct('name', 'rudder', 'kind', 'rudder', 'verts', [vpt(t0, hf); vpt(t1, hf); vpt(t1, 1); vpt(t0, 1)], 'thickness', 0.04 * crv);
surfaces{end+1} = struct('name', 'rudder', 'part', 'vertical tail', 'span_m', (t1 - t0) * z.hv, ...
    'chordFrac', F.rudChord, 'area_m2', F.rudChord * integral(@(t) cv(t), t0, t1) * z.hv);

% ---- Engines: nacelles + propellers ------------------------------------------------
props = {};
ys = [];
if z.nWing >= 2, ys = [ys z.yInner]; end
if z.nWing >= 4, ys = [ys z.yOuter]; end
nk = 0;
for y = ys
    for s = [1 -1]
        nk = nk + 1;
        yy = s * y;
        zE = wingZ(yy) - 0.35 * z.nacD;
        xF = 0.25 * cw(yy) + 0.45 * z.nacL;                 % nacelle nose ahead of the leading edge
        nxi = [0 0.08 0.25 0.7 1]; nr = [0.35 0.85 1 0.85 0.3];
        bodies{end+1} = body(sprintf('nacelle %d', nk), 'nacelle', xF - nxi * z.nacL, nr * z.nacD / 2, nr * z.nacD / 2, yy, zE); %#ok<AGROW>
        props{end+1} = struct('name', sprintf('prop %d', nk), 'center', [xF + 0.05, yy, zE], 'radius', z.propR, 'axis', [1 0 0]); %#ok<AGROW>
    end
end
if z.hasNose
    props{end+1} = struct('name', 'prop nose', 'center', [z.xNose + 0.05, 0, 0], 'radius', z.propR, 'axis', [1 0 0]);
end

L.bodies = bodies; L.panels = panels; L.props = props;
L.cg = gi.cg;
tail = struct('S_h_m2', z.Sh, 'S_v_m2', z.Sv, 'V_H', gi.hTailVol, 'V_V', gi.vTailVol, 'arm_m', z.arm, ...
    'span_h_m', z.bh, 'height_v_m', z.hv);   % V_V_required is added by uav_design_summary (from the physics)
end

function v = pick(v, i)
if size(v, 1) >= i && size(v, 2) == 1, v = v(i); end
end

function s = sideName(sgn)
if sgn > 0, s = 'L'; else, s = 'R'; end
end

function b = body(name, kind, x, ry, rz, y0, z0)
b = struct('name', name, 'kind', kind, 'x', x, 'ry', ry, 'rz', rz, 'y0', y0, 'z0', z0);
end

function p = trapezoid(name, kind, y0, y1, chord, le, zf, th)
% Planform quad between span stations y0 and y1: LE-root, LE-tip, TE-tip, TE-root.
p = struct('name', name, 'kind', kind, 'verts', ...
    [le(y0), y0, zf(y0); le(y1), y1, zf(y1); le(y1) - chord(y1), y1, zf(y1); le(y0) - chord(y0), y0, zf(y0)], ...
    'thickness', th);
end

function [p, row] = flapPanel(name, kind, part, ys, frac, chord, le, zf, th)
% Trailing-edge control surface occupying the aft `frac` of the local chord.
hinge = @(y) le(y) - (1 - frac) * chord(y);
te = @(y) le(y) - chord(y);
y0 = ys(1); y1 = ys(2);
p = struct('name', name, 'kind', kind, 'verts', ...
    [hinge(y0), y0, zf(y0); hinge(y1), y1, zf(y1); te(y1), y1, zf(y1); te(y0), y0, zf(y0)], 'thickness', th);
row = struct('name', name, 'part', part, 'span_m', abs(y1 - y0), 'chordFrac', frac, ...
    'area_m2', frac * abs(y1 - y0) * (chord(y0) + chord(y1)) / 2);
end
