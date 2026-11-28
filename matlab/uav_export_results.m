function uav_export_results(result, cfg, outDir)
%UAV_EXPORT_RESULTS Write all run artefacts into outDir:
%   result.json, result.mat, history.csv, best_genome.csv, performance.csv,
%   final_population.csv, convergence.png, diversity.png, best_design.png,
%   performance.png, report.html (self-contained).
if ~isfolder(outDir), mkdir(outDir); end
F = @(n) fullfile(outDir, n);
best = uav_design_summary(result.bestGenome, cfg);
seedReport = seed_report(result, cfg);
cmp = comparison_table(best.performance, cfg.mission, cfg.vehicleModel);

% ---- Data files ---------------------------------------------------------
out = struct('status', result.status, 'generationsCompleted', result.generationsCompleted, ...
    'bestFitness', result.bestFitness, 'elapsedSec', result.elapsedSec, ...
    'counts', result.counts, 'config', rmfield(cfg, {'lb', 'ub'}), 'best', best, ...
    'seedReport', {seedReport}, 'comparison', table2struct(cmp), 'history', table2struct(result.history, 'ToScalar', true), ...
    'matlabVersion', version, 'createdUtc', char(datetime('now', 'TimeZone', 'UTC', ...
    'Format', 'yyyy-MM-dd''T''HH:mm:ss''Z''')));
writeText(F('result.json'), jsonencode(out));
save(F('result.mat'), 'result', 'cfg', 'best', 'cmp');
writetable(result.history, F('history.csv'));
genes = table(string({cfg.genes.name})', string({cfg.genes.unit})', result.bestGenome', cfg.lb', cfg.ub', ...
    'VariableNames', {'gene', 'unit', 'value', 'lb', 'ub'});
writetable(genes, F('best_genome.csv'));
writetable(cmp, F('performance.csv'));
pop = array2table(result.finalPopulation, 'VariableNames', {cfg.genes.name});
pop.fitness = result.finalFitness;
writetable(pop, F('final_population.csv'));

% ---- Figures ------------------------------------------------------------
h = result.history;
fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 900 450]);
semilogy(h.generation, h.bestFitness, 'LineWidth', 1.8); hold on;
semilogy(h.generation, h.meanFitness, 'LineWidth', 1.2);
grid on; xlabel('Generation'); ylabel('Fitness (lower is better)');
legend('Best', 'Mean'); title('Convergence');
exportgraphics(fig, F('convergence.png'), 'Resolution', 130); close(fig);

fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 900 350]);
plot(h.generation, h.diversity, 'LineWidth', 1.5); grid on;
xlabel('Generation'); ylabel('Diversity (normalised)'); title('Population diversity');
exportgraphics(fig, F('diversity.png'), 'Resolution', 130); close(fig);

geo = best.geometry;
fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 900 650]);
if isfield(geo, 'layout')   % fixed-wing: full conventional aircraft
    uav_plot_layout(gca, geo.layout);
    title(sprintf('Best design (fixed-wing): span %.1f m, length %.1f m, %d engines', ...
        geo.wing.span_m, 2 * geo.a, geo.nNodes));
else
    [x, y, z] = ellipsoid(0, 0, 0, geo.a, geo.b, geo.c, 48);
    surf(x, y, z, 'FaceColor', [0.3 0.6 0.9], 'FaceAlpha', 0.55, 'EdgeColor', 'none'); hold on;
    n = geo.nodes_m;
    scatter3(n(:, 1), n(:, 2), n(:, 3), 80, [1 0.5 0.1], 'filled');
    quiver3(n(:, 1), n(:, 2), n(:, 3), ones(size(n, 1), 1) * geo.a * 0.25, zeros(size(n, 1), 1), ...
        zeros(size(n, 1), 1), 0, 'Color', [1 0.5 0.1]);
    cg = geo.cg_m;
    plot3(cg(1), cg(2), cg(3), 'kp', 'MarkerSize', 16, 'MarkerFaceColor', 'y');
    axis equal; grid on; camlight; lighting gouraud; view(35, 20);
    xlabel('x fwd (m)'); ylabel('y (m)'); zlabel('z (m)');
    title(sprintf('Best design (airship): a=%.2f b=%.2f c=%.2f m, %d nodes', geo.a, geo.b, geo.c, geo.nNodes));
end
exportgraphics(fig, F('best_design.png'), 'Resolution', 130); close(fig);

fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 900 420]);
bar(categorical(cmp.metric, cmp.metric), 100 * cmp.achieved ./ cmp.requested);
yline(100, 'r--', 'requested'); grid on; ylabel('Achieved / requested (%)');
title('Achieved vs requested');
exportgraphics(fig, F('performance.png'), 'Resolution', 130); close(fig);

writeText(F('report.html'), report_html(result, cfg, best, cmp, genes, F));
end

function rep = seed_report(result, cfg)
% Each reference design: this model's prediction vs its published figures.
rep = {};
for k = 1:size(cfg.seedGenomes, 1)
    s = uav_design_summary(cfg.seedGenomes(k, :), cfg);          % fitness on this mission
    cPub = cfg;                                                    % performance at its own published payload
    pubPay = cfg.seedInfo(k).published.payload_kg;
    if isfinite(pubPay), cPub.mission.payload_kg = pubPay; end
    [~, p] = uav_fitness(cfg.seedGenomes(k, :), cPub);
    rank = NaN;
    if numel(result.seedRankGen1) >= k, rank = result.seedRankGen1(k); end
    rep{end+1} = struct('id', cfg.seedInfo(k).id, 'name', cfg.seedInfo(k).name, ...
        'clipped', {cfg.seedInfo(k).clipped}, 'fitness', s.fitness, 'rankGen1', rank, ...
        'published', cfg.seedInfo(k).published, 'notes', cfg.seedInfo(k).notes, ...
        'predictedAtPayload_kg', cPub.mission.payload_kg, ...
        'predicted', struct('altitude_m', p.altitude_m, 'range_km', p.range_km, 'speed_ms', p.speed_ms, ...
            'endurance_h', p.endurance_h, 'payload_kg', p.payload_kg, 'grossMass_kg', p.grossMass_kg)); %#ok<AGROW>
end
end

function T = comparison_table(p, m, model)
metric = ["altitude"; "range"; "speed"; "payload"; "endurance"; "thrustToWeight"; "grossMass"; "stabilityMargin"];
smUnit = "frac c"; if strcmp(model, 'fixedwing'), smUnit = "frac MAC"; end
unit = ["m"; "km"; "m/s"; "kg"; "h"; "-"; "kg"; smUnit];
kind = ["target"; "target"; "target"; "target"; "target"; "min"; "max"; "min"];
requested = [m.altitude_m; m.range_km; m.speed_ms; m.payload_kg; m.endurance_h; ...
    m.minThrustToWeight; m.maxGrossMass_kg; m.minStabilityMargin];
achieved = [p.altitude_m; p.range_km; p.speed_ms; p.payload_kg; p.endurance_h; ...
    p.thrustToWeight; p.grossMass_kg; p.stabilityMargin];
ok = achieved >= 0.98 * requested;   % target capability met (within 2 %)
ok(kind == "min") = achieved(kind == "min") >= requested(kind == "min");
ok(kind == "max") = achieved(kind == "max") <= requested(kind == "max");
T = table(metric, unit, kind, requested, achieved, ok);
end

function html = report_html(result, cfg, best, cmp, genes, F)
img = @(n) sprintf('<img src="data:image/png;base64,%s" style="max-width:100%%">', ...
    matlab.net.base64encode(fileread_bytes(F(n))));
rows = @(T) strjoin(arrayfun(@(i) "<tr><td>" + strjoin(string(table2cell(T(i, :))), "</td><td>") + "</td></tr>", ...
    1:height(T)), newline);
hdr = @(T) "<tr><th>" + strjoin(string(T.Properties.VariableNames), "</th><th>") + "</th></tr>";
ea = cfg.ea;
eaT = table(string(fieldnames(ea)), string(struct2cell(ea)), 'VariableNames', {'parameter', 'value'});
pf = best.performance;
diagT = table(string(fieldnames(pf)), string(cellfun(@(v) sprintf('%.4g', v), struct2cell(pf), 'UniformOutput', false)), ...
    'VariableNames', {'quantity', 'value'});
html = strjoin([ ...
    "<!doctype html><html><head><meta charset=""utf-8""><title>UAV Evolver run report</title>"
    "<style>body{font-family:Segoe UI,Arial;margin:2em;max-width:1000px}table{border-collapse:collapse;margin:1em 0}td,th{border:1px solid #bbb;padding:4px 8px;text-align:right}th{background:#eee}</style></head><body>"
    "<h1>Sphere-Envelope UAV Evolver &mdash; run report</h1>"
    sprintf("<p>Vehicle model: <b>%s</b>. Status: <b>%s</b>, generations: %d, best fitness: <b>%.6g</b>, elapsed %.1f s, MATLAB %s</p>", ...
        cfg.modelLabel, result.status, result.generationsCompleted, result.bestFitness, result.elapsedSec, version)
    "<h2>Achieved vs requested</h2><table>" + hdr(cmp) + rows(cmp) + "</table>" + img('performance.png')
    "<h2>Best design parameters</h2><table>" + hdr(genes) + rows(genes) + "</table>"
    sprintf("<p>Semi-axes a/b/c = %.3f / %.3f / %.3f m; CG = [%.3f %.3f %.3f] m; envelope/fuselage volume %.1f m&sup3;</p>", ...
        best.geometry.a, best.geometry.b, best.geometry.c, best.geometry.cg_m, best.performance.volume_m3)
    "<h3>Model diagnostics</h3><table>" + hdr(diagT) + rows(diagT) + "</table>"
    img('best_design.png')
    "<h2>Convergence</h2>" + img('convergence.png') + img('diversity.png')
    "<h2>EA settings</h2><table>" + hdr(eaT) + rows(eaT) + "</table>"
    "</body></html>"], newline);
end

function b = fileread_bytes(p)
fid = fopen(p, 'r'); b = fread(fid, Inf, 'uint8=>uint8')'; fclose(fid);
end

function writeText(path, txt)
fid = fopen(path, 'w', 'n', 'UTF-8'); fprintf(fid, '%s', txt); fclose(fid);
end
