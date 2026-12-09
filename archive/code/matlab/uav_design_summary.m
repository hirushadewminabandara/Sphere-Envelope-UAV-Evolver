function s = uav_design_summary(x, cfg)
%UAV_DESIGN_SUMMARY Decoded geometry + predicted performance of one genome
%(row vector) in a JSON-friendly struct. Used by the live stream and exports.
g = uav_decode(x, cfg);
[f, perf, info] = uav_fitness(x, cfg);

s.fitness = f;
s.vehicleModel = cfg.vehicleModel;
s.genome = x;
geo = struct('R', g.R, 'thickness_mm', g.t_mm, 'rx', g.rx, 'ry', g.ry, 'rz', g.rz, ...
    'a', g.a, 'b', g.b, 'c', g.c, 'nNodes', g.nNodes, 'nodePower_W', g.nodePower, ...
    'cgFrac', g.cgFrac, 'cg_m', g.cg);
if strcmp(cfg.vehicleModel, 'fixedwing')
    [layout, tail, surfaces] = uav_fw_layout(g, 1);
    tail.V_V_required = perf.VV_required;
    geo.layout = layout;                 % full aircraft as drawable primitives
    geo.tail = tail;
    geo.controlSurfaces = surfaces;      % cell -> JSON array
    geo.nodes_m = cell2mat(cellfun(@(p) p.center, layout.props(:), 'UniformOutput', false));   % propeller hubs
    geo.engineSpan = g.engineSpan;
    geo.wing = struct('span_m', g.wingSpan, 'chord_m', g.wingChord, 'area_m2', g.wingArea, ...
        'aspectRatio', g.aspectRatio, 'thickness_m', uav_model_constants().fw.tc * g.wingChord);
    geo.fuelFrac = g.fuelFrac;
    geo.turboAlt_m = g.turboAlt;
else
    geo.nodeLat_deg = g.nodeLat;
    geo.nodePhase = g.nodePhase;
    geo.nodes_m = uav_nodes(g, 1);
    geo.battFrac = g.battFrac;
end
s.geometry = geo;
s.performance = rmfield(perf, {'extraViolation', 'extraViolationNames'});
s.deviation = cell2struct(num2cell(info.deviation), info.metricNames, 2);
s.violation = cell2struct(num2cell(info.violation), info.violationNames, 2);

% Stealth result of this design (fast surrogate, never FEM in the EA loop).
if isfield(info, 'rcs_dBsm')
    s.stealth = struct('angles_deg', info.rcsAspects_deg, ...
        'rcs_dBsm', info.rcs_dBsm(1, :), ...
        'rcs_m2', info.rcs_lin(1, :), ...
        'target_dBsm', info.stealthTarget_dBsm, ...
        'weight', cfg.stealth.weight, ...
        'source', info.stealthSource);
    if isfield(info, 'rcsModel') && isfield(info.rcsModel, 'r2Cv') && ~isempty(info.rcsModel.r2Cv)
        s.stealth.surrogate_r2_cv = info.rcsModel.r2Cv;
        s.stealth.surrogate_rmse_cv_db = info.rcsModel.rmseCvDb;
        s.stealth.surrogate_r2_train = info.rcsModel.r2Train;
        s.stealth.surrogate_validation_method = info.rcsModel.validationMethod;
    end
end
end
