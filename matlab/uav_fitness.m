function [f, perf, info] = uav_fitness(X, cfg)
%UAV_FITNESS Fitness (lower is better) of genome rows X.
%   f = sum_k w_k * dev_k + penaltyWeight * sum_j viol_j
%   dev_k = shortfall_k + overshootFactor * overshoot_k, with
%   d_k = (pred_k - req_k) / req_k, shortfall = max(-d,0), overshoot = max(d,0).
%   overshootFactor = 1 gives the plain |pred - req| / req deviation.
%   + massWeight * grossMass / maxGrossMass (0 by default).

g = uav_decode(X, cfg);
perf = uav_performance(g, cfg.mission, cfg.vehicleModel);
m = cfg.mission; w = cfg.weights; os = cfg.fitness.overshootFactor;

metrics = {'altitude', 'altitude_m'; 'range', 'range_km'; 'speed', 'speed_ms'; ...
           'payload', 'payload_kg'; 'endurance', 'endurance_h'};
dev = zeros(size(X, 1), size(metrics, 1));
for k = 1:size(metrics, 1)
    d = (perf.(metrics{k, 2}) - m.(metrics{k, 2})) ./ m.(metrics{k, 2});
    dev(:, k) = w.(metrics{k, 1}) .* (max(-d, 0) + os .* max(d, 0));
end

viol = [ ...
    perf.cannotFly, ...                                                                 % cannot fly at all
    max(0, (perf.tMin_mm - g.t_mm) ./ perf.tMin_mm), ...                               % hoop stress
    max(0, (m.minThrustToWeight - perf.thrustToWeight) ./ max(m.minThrustToWeight, eps)), ...
    max(0, (perf.grossMass_kg - m.maxGrossMass_kg) ./ m.maxGrossMass_kg), ...
    max(0, (m.minStabilityMargin - perf.stabilityMargin) ./ max(m.minStabilityMargin, 0.01)), ...
    perf.extraViolation];                                                               % model-specific

% Optional preference for light designs (e.g. "smallest aircraft that meets the mission").
massTerm = cfg.fitness.massWeight .* perf.grossMass_kg ./ m.maxGrossMass_kg;
f = sum(dev, 2) + cfg.fitness.penaltyWeight .* sum(viol, 2) + massTerm;
f(~isfinite(f)) = 1e12;

info.metricNames = metrics(:, 1)';
info.deviation = dev;
info.violationNames = [{'cannotFly', 'thickness', 'thrustToWeight', 'grossMass', 'stability'}, perf.extraViolationNames];
info.violation = viol;
end
