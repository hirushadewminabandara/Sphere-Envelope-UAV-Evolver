function p = uav_perf_airship(g, mission)
%UAV_PERF_AIRSHIP  *** AIRSHIP PERFORMANCE MODEL v1.1 (analytical, low fidelity) ***
%   Maps decoded geometry (struct of N x 1 columns from uav_decode) to
%   predicted capabilities of a helium-buoyant, electrically propelled
%   ellipsoidal ("sphere-envelope") UAV.  Fully vectorised over N designs.
%   v1.1: ceiling and payload capability require enough battery energy to
%   sustain the hover power of that state for K.tHold_h hours.
%
%   Outputs (N x 1 each): altitude_m, range_km, speed_ms, endurance_h,
%   payload_kg, thrustToWeight, grossMass_kg, stabilityMargin, and
%   diagnostics (volume_m3, area_m2, Cd, battery_Wh, tMin_mm, ...).

K = uav_model_constants();
gr = K.g;

% ---- Geometry ---------------------------------------------------------
a = g.a; b = g.b; c = g.c;
V = 4/3*pi .* a .* b .* c;                                  % envelope volume
q = 1.6075;                                                 % Knud Thomsen
S = 4*pi .* (((a.*b).^q + (a.*c).^q + (b.*c).^q) / 3).^(1/q);  % surface area
fineness = a ./ sqrt(b .* c);
Cd = K.Cd0 + K.CdShape ./ fineness.^1.5;                    % frontal-area based
cgF = g.cgFrac;                                             % [x y z] fractions
CdEff = Cd .* (1 + K.kTrimXY .* (abs(cgF(:,1)) + abs(cgF(:,2))));  % trim drag
CdA = CdEff .* pi .* b .* c;

% ---- Masses -----------------------------------------------------------
mShell  = K.rhoShell .* S .* g.t_mm / 1000;
mStruct = (1 + K.kFrame) .* mShell;
mMotor  = K.kMotor .* g.nNodes .* g.nodePower;
mDry    = mStruct + mMotor + K.mAvionics;
liftPerM3 = @(h) uav_isa(h) .* (1 - K.MHe / K.Mair);    % kg lift per m^3
spare0  = liftPerM3(0) .* V - mDry;                         % sea-level spare lift
mBatt   = g.battFrac .* max(spare0, 0);
energyWh = mBatt .* K.eBatt .* K.usable;
mEmpty  = mDry + mBatt;
mTotal  = mEmpty + mission.payload_kg;                      % with requested payload

% ---- Propulsion -------------------------------------------------------
Pinst = g.nNodes .* g.nodePower;                            % installed power, W
thrust = @(h) K.kT .* Pinst .* (uav_isa(h) / K.rho0).^(1/3);  % static thrust, N
[etaInt, etaTrim] = uav_node_efficiency(g, K);

% Vertical thrust that can be both produced (fVert reserve) and sustained
% by the battery for K.tHold_h at hover efficiency.
holdPower = max(energyWh ./ K.tHold_h - K.Pavionics, 0);    % W available for hover
vertThrust = @(h) min(K.fVert .* thrust(h), holdPower .* K.kT .* (uav_isa(h) / K.rho0).^(1/3));

% ---- Ceiling: max h where heaviness <= sustainable vertical thrust -----
h = K.hGrid;                                                % 1 x H
margin = vertThrust(h) - (mTotal - liftPerM3(h) .* V) .* gr;   % N x H
alt = uav_ceiling(margin, h);

% ---- Operating point at the requested altitude --------------------------
hr = mission.altitude_m;
rho = uav_isa(hr);
Ts = thrust(hr);
heavy = mTotal - liftPerM3(hr) .* V;                        % kg (neg = light)
Tv = min(max(heavy, 0) .* gr, Ts);                          % vertical thrust needed
T0 = Ts .* etaInt .* etaTrim .* sqrt(max(1 - (Tv ./ Ts).^2, 0));
aD = 0.5 .* rho .* CdA;
bP = T0 ./ K.Vpitch;                                        % thrust lapse with speed
Vmax = (-bP + sqrt(bP.^2 + 4 .* aD .* T0)) ./ (2 .* aD);
P0 = Tv ./ (K.kT .* (rho / K.rho0)^(1/3)) + K.Pavionics;   % power at zero airspeed
Pof = @(v) aD .* v.^3 ./ K.etaProp + P0;

vw = mission.windSpeed_ms;
vHold = min(vw, Vmax);
held = min(1, Vmax ./ max(vw, eps));                        % fraction of wind countered
endurance = energyWh ./ Pof(vHold) .* held;
vStar = (P0 .* K.etaProp ./ (2 .* aD)).^(1/3);             % best-range airspeed
vR = min(max(vStar, vw), Vmax);
range = energyWh .* 3.6 .* vR ./ Pof(vR);                   % km (Wh*3600*m/s/W/1000)
payloadMax = liftPerM3(hr) .* V + vertThrust(hr) ./ gr - mEmpty;

% ---- Structure: hoop-stress minimum gauge -------------------------------
qDyn = 0.5 .* rho .* Vmax.^2;
dp = K.dp0 + K.kq .* qDyn;                                  % required superpressure
tMin = max(K.tGauge, dp .* max([a b c], [], 2) .* K.SF ./ (2 * K.sigma) * 1000);   % mm

% ---- Output -------------------------------------------------------------
p.altitude_m      = alt;
p.range_km        = range;
p.speed_ms        = Vmax;
p.endurance_h     = endurance;
p.payload_kg      = payloadMax;
p.thrustToWeight  = Ts ./ (mTotal .* gr);
p.grossMass_kg    = mTotal;
p.stabilityMargin = -cgF(:,3);
p.cannotFly       = max(0, -spare0 ./ max(V, eps)) + (spare0 <= 0);   % cannot lift its own structure
p.extraViolation  = zeros(numel(V), 0);
p.extraViolationNames = {};
p.volume_m3   = V;
p.area_m2     = S;
p.fineness    = fineness;
p.Cd          = CdEff;
p.mShell_kg   = mShell;
p.mMotor_kg   = mMotor;
p.mBattery_kg = mBatt;
p.battery_Wh  = energyWh;
p.spareLift0_kg = spare0;
p.tMin_mm     = tMin;
p.etaInterference = etaInt;
p.etaTrim     = etaTrim;
end
