function p = uav_performance(g, mission, model)
%UAV_PERFORMANCE Dispatch to the performance model of the vehicle type.
%   p = uav_performance(decodedGeometry, mission, vehicleModel)
%   Every model returns (N x 1): altitude_m, range_km, speed_ms, endurance_h,
%   payload_kg, thrustToWeight, grossMass_kg, stabilityMargin, tMin_mm,
%   cannotFly (>0 = infeasible), extraViolation (N x m) + extraViolationNames,
%   plus model-specific diagnostics. Add a model: new case + uav_perf_<name>.m
%   + a "models" entry in config/defaults.json.
if nargin < 3, model = 'airship'; end
switch model
    case 'airship',   p = uav_perf_airship(g, mission);
    case 'fixedwing', p = uav_perf_fixedwing(g, mission);
    otherwise, error('uav:model', 'Unknown vehicle model "%s".', model);
end
end
