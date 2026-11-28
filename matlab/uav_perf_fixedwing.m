function p = uav_perf_fixedwing(g, mission)
%UAV_PERF_FIXEDWING  *** FIXED-WING PISTON PERFORMANCE MODEL v2 (analytical) ***
%   Conventional layout from uav_fw_sizing: fuselage (nose / constant section
%   / tail cone), tapered shoulder wing, horizontal + vertical tail sized by
%   volume coefficients, wing-mounted engine nacelles (+ nose engine when the
%   engine count is odd). Fully vectorised.
%   Physics: parabolic drag polar, turbocharged piston power lapse
%   (Gagg-Ferrar above the critical altitude), service ceiling (climb
%   reserve), Breguet range/endurance for propeller aircraft, fuel volume,
%   static margin from tail volume, engine-out directional control.
K = uav_model_constants(); F = K.fw; gr = K.g;
z = uav_fw_sizing(g, K);
a = g.a; b = g.b; c = g.c;
S = z.S; AR = g.aspectRatio; cw = z.mac;
N = numel(a);

% ---- Fuselage geometry & drag ------------------------------------------
Vfus = z.fusVolume;
Sfus = z.fusWetted;
fineness = a ./ sqrt(b .* c);
FF = 1 + 60 ./ fineness.^3 + fineness ./ 400;              % fuselage form factor
Snac = z.nWing .* 0.8 .* pi .* z.nacD .* z.nacL;            % nacelle wetted area

% ---- Masses (fixed point on take-off mass) -------------------------------
Pinst = g.nNodes .* g.nodePower;                            % rated SL power, W
mEng  = F.engKgPerW .* Pinst .* (1 + F.kTurbo .* g.turboAlt / 10000);
mEngWing = mEng .* z.nWing ./ g.nNodes;                     % engine mass carried by the wing
etaEng = (z.etaInner + (z.nWing >= 4) .* z.etaOuter) ./ max(z.nWing / 2, 1);   % mean span station
mFus  = (F.fusArealMass + (1 + F.kFrameFus) .* F.rhoSkin .* g.t_mm / 1000) .* Sfus;
mTail = F.tailArealMass .* (z.Sh + z.Sv);
mPay  = mission.payload_kg;
mTO = 3 * (mFus + mEng + mPay + F.mAvionics);
for it = 1:25
    relief = max(1 - F.kRelief .* mEngWing ./ mTO .* etaEng, 0.5);   % outboard engines unload the wing
    mWing  = F.wingArealMass .* S .* (AR / 10).^F.wingARexp .* (mTO / 2000).^F.wingMassExp .* relief;
    mEmpty = F.kStruct .* (mFus + mWing + mTail + F.sysFrac .* mTO) + mEng + F.mAvionics;   % kStruct: calibrated to reference UAVs
    mTO = min((mEmpty + mPay) ./ (1 - g.fuelFrac), 1e6);    % cap divergent designs
end
mFuel = g.fuelFrac .* mTO;
W0 = mTO .* gr;                                             % take-off weight
W1 = W0 - mFuel .* (1 - F.reserve) .* gr;                   % end weight (reserve kept)

% ---- Aerodynamics -----------------------------------------------------------
SM = F.npPerVH .* g.hTailVol - F.npFus + g.cgX .* a ./ cw;  % static margin (frac MAC)
trim = 1 + F.kTrimY .* abs(g.cgY) + F.kTrimSM .* abs(SM - 0.10);   % trim drag grows away from SM 0.10
CD0 = (F.Cf .* (FF .* Sfus + 1.1 * 2.05 .* S + 1.05 * 2.05 .* (z.Sh + z.Sv) + 1.25 .* Snac) ./ S ...
    + F.CD0misc) .* trim;
Kind = 1 ./ (pi * F.e .* AR);
[etaInt, etaTrim] = engine_efficiency(g, z, F, K);
etaP = F.etaProp .* etaInt .* etaTrim;                      % effective propulsive efficiency

T = @(h) max(288.15 - 0.0065 .* h, 216.65);
sound = @(h) sqrt(1.4 * 287.053 .* T(h));
% Turbocharged: full power to turboAlt, then Gagg-Ferrar on the density ratio.
lapse = @(h) max(min(1.132 .* uav_isa(h) ./ uav_isa(min(h, g.turboAlt)) - 0.132, 1), 0);
Pav = @(h) Pinst .* lapse(h) .* etaP;                       % thrust power available, W
Preq = @(V, W, rho) 0.5 .* rho .* S .* CD0 .* V.^3 + 2 .* Kind .* W.^2 ./ (rho .* S .* V);
vMinPower = @(W, rho) sqrt(2 .* W ./ (rho .* S)) .* (Kind ./ (3 .* CD0)).^0.25;
vStall = @(W, rho) sqrt(2 .* W ./ (rho .* S .* F.CLmax));
vSlow = @(W, rho) max(vMinPower(W, rho), 1.2 .* vStall(W, rho));  % slowest usable speed
% Climb-reserve margin at altitude h with weight W (N x numel(h)); Mach-limited.
marginAt = @(h, W) Pav(h) - Preq(vSlow(W, uav_isa(h)), W, uav_isa(h)) - W .* F.climbReserve ...
    - 1e9 .* (vSlow(W, uav_isa(h)) > F.Mmax .* sound(h));

% ---- Ceiling (take-off weight) ---------------------------------------------
h = K.hGrid;
margin = marginAt(h, W0);
alt = uav_ceiling(margin, h);

% ---- Speed at the cruise altitude (bisection on Preq = Pav) -------------------
% Cruise at the requested altitude, or at the ceiling if that is lower (the
% altitude deviation already penalises the shortfall; avoids a zero cliff).
hr = mission.altitude_m;
hc = min(hr, alt);
rho = uav_isa(hc);
PavR = Pav(hc);
lo = vSlow(W0, rho);
vCap = F.Mmax .* sound(hc);
hi = vCap;
canFly = Preq(lo, W0, rho) <= PavR & lo <= vCap;
for it = 1:50
    mid = 0.5 .* (lo + hi);
    up = Preq(mid, W0, rho) <= PavR;
    lo(up) = mid(up); hi(~up) = mid(~up);
end
Vmax = lo;
Vmax(~canFly) = 0;

% ---- Range (Breguet, best L/D speed) & endurance (loiter) at hr ----------------
breguet = etaP ./ (F.bsfc .* gr);                           % m
Wavg = sqrt(W0 .* W1);
vSlowR = vSlow(Wavg, rho);
vMD = sqrt(2 .* Wavg ./ (rho .* S)) .* (Kind ./ CD0).^0.25;  % min-drag speed
vR = min(max(vMD, vSlowR), max(Vmax, vSlowR));
CL = 2 .* Wavg ./ (rho .* S .* vR.^2);
LD = CL ./ (CD0 + Kind .* CL.^2);
range = breguet .* LD .* log(W0 ./ W1) / 1000;              % km
vE = min(max(vSlowR, mission.windSpeed_ms), max(Vmax, vSlowR));
CLe = 2 .* Wavg ./ (rho .* S .* vE.^2);
endurance = breguet .* CLe.^1.5 ./ (CD0 + Kind .* CLe.^2) .* sqrt(2 .* rho .* S) ...
    .* (W1.^-0.5 - W0.^-0.5) / 3600;                        % h
range(~canFly) = 0; endurance(~canFly) = 0;

% ---- Payload capability at hr: heaviest weight that still holds hr --------------
wLo = zeros(N, 1); wHi = W0 + (F.nMaxGross - 1) .* mPay .* gr;   % structure sized for 1.2x design payload
for it = 1:50
    wMid = 0.5 .* (wLo + wHi);
    ok = marginAt(hr, wMid) >= 0;                        % must hold the requested altitude
    wLo(ok) = wMid(ok); wHi(~ok) = wMid(~ok);
end
payloadMax = wLo ./ gr - mEmpty - mFuel;

% ---- Structure, fuel volume -----------------------------------------------------
qMax = 0.5 .* K.rho0 .* Vmax.^2;                            % worst case: max speed at sea level
tMin = max(F.tGauge, qMax .* max([b c], [], 2) .* F.SF ./ (2 * F.sigma) * 1000);   % mm, cross-section radius
% Internal volume: fuel fills the wing tanks first; the overflow plus the
% payload (sensors/avionics at F.rhoPayload) must fit in the usable fuselage.
wingTank = F.wingTankFrac .* F.airfoilArea .* F.tc .* cw .* S;
fuelVol = mFuel ./ F.rhoFuel;
fusNeed = max(fuelVol - wingTank, 0) + mPay ./ F.rhoPayload;
volRatio = fusNeed ./ (F.fusUsableFrac .* Vfus);
fuelVolRatio = fuelVol ./ (wingTank + F.fusUsableFrac .* Vfus);
margin0 = marginAt(0, W0);
% Engine-out: the fin + rudder must balance the critical engine at 1.2 Vstall (sea level).
qMC = 0.5 .* K.rho0 .* (1.2 .* vStall(W0, K.rho0)).^2;
VVreq = F.kT .* g.nodePower .* z.yCritical ./ (F.CYrud .* qMC .* S .* z.span);

p.altitude_m      = alt;
p.range_km        = range;
p.speed_ms        = Vmax;
p.endurance_h     = endurance;
p.payload_kg      = payloadMax;
p.thrustToWeight  = F.kT .* Pinst ./ W0;                 % static (take-off) thrust
p.grossMass_kg    = mTO;
p.stabilityMargin = SM;
p.cannotFly       = max(0, -margin0 ./ W0 ./ 10) + (margin0 < 0);   % cannot fly even at sea level
p.extraViolation  = [max(0, volRatio - 1), max(0, VVreq ./ g.vTailVol - 1)];
p.extraViolationNames = {'internalVolume', 'engineOutControl'};
p.tMin_mm     = tMin;
p.volume_m3   = Vfus;
p.area_m2     = Sfus;
p.fineness    = fineness;
p.Cd          = CD0;
p.wingArea_m2 = S;
p.LD          = LD;
p.mEmpty_kg   = mEmpty;
p.mWing_kg    = mWing;
p.mEngine_kg  = mEng;
p.mFuel_kg    = mFuel;
p.fuelVolumeRatio = fuelVolRatio;
p.internalVolumeRatio = volRatio;   % (fuselage fuel + payload) / usable fuselage volume
p.installedPower_kW = Pinst / 1000;
p.etaInterference = etaInt;
p.etaTrim     = etaTrim;
p.cruiseAltitude_m = hc;
p.mTail_kg    = mTail;
p.tailArea_h_m2 = z.Sh;
p.tailArea_v_m2 = z.Sv;
p.VV_required = VVreq;
end

function [etaInt, etaTrim] = engine_efficiency(g, z, F, K)
% Propeller discs overlapping the fuselage lose thrust; a nose engine is
% partly blocked by the fuselage. Thrust line below/above the CG costs trim.
overlap = min(max((z.bf + z.propR - z.yInner) ./ z.propR, 0), 1);
wingLoss = F.kPropFus .* overlap;
etaInt = 1 - (z.nWing .* wingLoss + z.hasNose .* F.kNoseEngine) ./ g.nNodes;
etaTrim = 1 ./ (1 + K.kTrimZ .* abs(z.zEngine ./ z.cf - g.cgZ));
end
