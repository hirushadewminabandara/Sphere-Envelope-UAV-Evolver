function K = uav_model_constants()
%UAV_MODEL_CONSTANTS Physical/technology constants of performance model v1.
K.g        = 9.80665;     % m/s^2
K.rho0     = 1.225;       % sea-level air density, kg/m^3
K.MHe      = 4.0026;      % helium molar mass, g/mol
K.Mair     = 28.965;      % air molar mass, g/mol
K.rhoShell = 1100;        % envelope laminate density, kg/m^3
K.kFrame   = 0.25;        % frames/fins/gondola as fraction of shell mass
K.kMotor   = 0.0004;      % motor+prop+ESC mass per installed watt, kg/W
K.mAvionics = 2.0;        % fixed avionics mass, kg
K.Pavionics = 30;         % avionics/payload electrical load, W
K.eBatt    = 250;         % battery specific energy, Wh/kg
K.usable   = 0.85;        % usable depth of discharge
K.kT       = 0.08;        % static thrust per shaft watt at sea level, N/W
K.Vpitch   = 35;          % airspeed at which propeller thrust falls to zero, m/s
K.etaProp  = 0.7;         % propulsive efficiency in cruise
K.fVert    = 0.3;         % max fraction of thrust usable to carry heaviness
K.kInt     = 0.3;         % hull-interference loss of a fully front-facing node
K.kTrimZ   = 0.8;         % thrust-line/CG vertical mismatch loss coefficient
K.kTrimXY  = 1.5;         % trim-drag growth per unit |cgX|+|cgY| fraction
K.Cd0      = 0.05;        % skin-friction floor of the drag coefficient
K.CdShape  = 0.42;        % shape drag term (sphere: Cd0+CdShape ~ 0.47)
K.dp0      = 250;         % baseline superpressure, Pa
K.kq       = 1.5;         % superpressure per unit dynamic pressure
K.SF       = 4;           % envelope safety factor
K.sigma    = 60e6;        % allowable laminate stress (Vectran-class), Pa
K.tGauge   = 0.05;        % minimum manufacturable gauge, mm
K.hGrid    = 0:100:25000; % ceiling search grid, m
K.tHold_h  = 1.0;         % airship: ceiling/payload must be sustainable on battery this long, h

% ---- Fixed-wing piston model (uav_perf_fixedwing) ----------------------
F.rhoSkin       = 1600;      % composite skin density, kg/m^3
F.kFrameFus     = 0.6;       % fuselage frames/floor as fraction of skin mass
F.fusArealMass  = 4.0;       % fuselage structure floor per m^2 of wetted area, kg/m^2
F.nMaxGross     = 1.2;       % payload capability limit: structure sized for 1.2x the design payload
F.wingArealMass = 4.0;       % wing mass per m^2 at AR 10 and 2 t take-off mass, kg/m^2
F.wingARexp     = 0.8;       % wing mass growth with aspect ratio
F.wingMassExp   = 0.3;       % wing mass growth with take-off mass
F.sysFrac       = 0.10;      % landing gear + systems, fraction of take-off mass
F.kStruct       = 1.0;       % structural-mass factor; 1.0 validated: TB-001/CH-5 MTOW within 5 % at published payload
F.mAvionics     = 60;        % flight avionics, kg (mission sensors are payload)
F.engKgPerW     = 0.0009;    % installed piston engine mass, kg per rated W
F.kTurbo        = 0.3;       % engine mass growth per 10 km of turbo critical altitude
F.bsfc          = 0.25 / 3.6e6;  % heavy-fuel piston BSFC at altitude, kg/J (0.25 kg/kWh)
F.etaProp       = 0.8;       % propeller efficiency
F.Cf            = 0.0040;    % equivalent skin-friction coefficient
F.CD0misc       = 0.004;     % interference, antennas, cooling drag
F.e             = 0.8;       % Oswald efficiency
F.CLmax         = 1.5;       % clean maximum lift coefficient
F.Mmax          = 0.6;       % propeller Mach limit
F.climbReserve  = 0.5;       % service-ceiling climb rate, m/s
F.reserve       = 0.10;      % fuel reserve fraction (not used for range/endurance)
F.rhoFuel       = 800;       % fuel density, kg/m^3
F.fusUsableFrac = 0.6;       % fuselage volume usable for fuel + payload
F.rhoPayload    = 250;       % packaged sensor/avionics payload density, kg/m^3
F.wingTankFrac  = 0.5;       % usable wing-box volume for fuel
F.tc            = 0.12;      % wing thickness/chord
F.airfoilArea   = 0.65;      % airfoil section area / (t*c)
F.kTrimY        = 1.0;       % trim drag per unit |cgY| fraction
F.kTrimSM       = 0.5;       % trim drag per unit static margin above 0.10
F.kT            = 0.03;      % static thrust per rated watt, N/W
F.tGauge        = 0.6;       % minimum skin gauge, mm
F.SF            = 1.5;       % skin safety factor
F.sigma         = 300e6;     % allowable skin stress, Pa
% Conventional layout (uav_fw_sizing / uav_fw_layout)
F.noseFrac      = 0.38;      % nose sits 0.38*L ahead of the wing aerodynamic centre (x = 0)
F.tailPos       = 0.92;      % tail aerodynamic centres at 92 % of fuselage length from the nose
F.taper         = 0.45;      % wing taper ratio (unswept quarter-chord line)
F.dihedral_deg  = 3;         % wing dihedral
F.wingZfrac     = 0.55;      % wing root height as fraction of fuselage half-height (shoulder wing)
F.ARh = 4.5;  F.taperH = 0.6;                    % horizontal tail planform
F.ARv = 1.5;  F.taperV = 0.55; F.sweepV_deg = 35;  % vertical tail planform (height^2/area)
F.tailArealMass = 6.0;       % tail structure, kg per m^2 of planform
F.kRelief       = 1.0;       % wing-mass relief per unit (wing-engine mass/mTO * span station)
F.npPerVH       = 0.43;      % neutral-point shift per unit horizontal tail volume (frac MAC)
F.npFus         = 0.10;      % destabilising fuselage contribution (frac MAC)
F.CYrud         = 0.6;       % fin side-force coefficient with full rudder (engine-out sizing)
F.nacDiam       = 0.055;     % nacelle diameter per sqrt(kW), m
F.nacLen        = 3.2;       % nacelle length / diameter
F.propDiam      = 0.6;       % propeller diameter per kW^0.25, m
F.kPropFus      = 0.15;      % thrust loss of a propeller disc fully overlapping the fuselage
F.kNoseEngine   = 0.05;      % thrust loss of a nose (fuselage-blocked) engine
F.ailSpan  = [0.60 0.95]; F.ailChord  = 0.25;    % aileron span (frac semi-span) / chord fraction
F.flapSpan = [0.00 0.58]; F.flapChord = 0.28;    % flap from fuselage side to 58 % semi-span
F.elevChord = 0.35; F.rudChord = 0.35; F.rudSpan = [0.05 0.95];
K.fw = F;
end
