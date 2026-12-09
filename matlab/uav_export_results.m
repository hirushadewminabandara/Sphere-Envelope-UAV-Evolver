function uav_export_results(result, cfg, outDir)
%UAV_EXPORT_RESULTS Write all run artefacts into outDir:
%   result.json, result.mat, history.csv, best_genome.csv, performance.csv,
%   final_population.csv, convergence.png, diversity.png, best_design.png,
%   performance.png, report.html (self-contained).
if ~isfolder(outDir), mkdir(outDir); end
F = @(n) fullfile(outDir, n);
best = uav_design_summary(result.bestGenome, cfg);
seedReport = seed_report(result, cfg);
cmp = comparison_table(best.performance, cfg.mission, cfg.vehicleModel, best.stealth);

% Full-wave validation of the final design (outside the EA loop).
rcsVal = struct('available', false, 'angles_deg', cfg.stealth.aspectAngles_deg, ...
    'surrogate_dBsm', best.stealth.rcs_dBsm, 'hertzon_dBsm', [], 'error_dB', [], ...
    'note', 'validation disabled', 'seconds', NaN);
if cfg.stealth.enabled && cfg.stealth.validateBest && strcmp(cfg.vehicleModel, 'airship')
    fprintf('Validating the best design with Hertzon (full-wave RCS)...\n');
    rcsVal = uav_rcs_validate(result.bestGenome, cfg);
elseif cfg.stealth.enabled && cfg.stealth.validateBest
    % The Hertzon surrogate and the validation sweep are defined on the
    % sphere-envelope genome; a fixed-wing run keeps the analytic estimate.
    rcsVal.note = 'Full-wave validation applies to the sphere-envelope airship model.';
end
result.rcsValidation = rcsVal;
best.stealth.validation = rcsVal;
result.best = best;
result.seedReport = seedReport;

% ---- Data files ---------------------------------------------------------
out = struct('status', result.status, 'generationsCompleted', result.generationsCompleted, ...
    'bestFitness', result.bestFitness, 'elapsedSec', result.elapsedSec, ...
    'counts', result.counts, 'config', rmfield(cfg, {'lb', 'ub'}), 'best', best, ...
    'seedReport', {seedReport}, 'comparison', table2struct(cmp), 'history', table2struct(result.history, 'ToScalar', true), ...
    'rcsValidation', rcsVal, ...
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
% Figures are wrapped as a group: a failed render (e.g. transient memory
% pressure while Hertzon workers run) must not cost the run its report, its
% exports or its final status. report_html skips whatever did not render.
try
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
    ax = gca; uav_plot_layout(ax, geo.layout);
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

% RCS polar view (surrogate + full-wave validation points when available).
fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 560 520]);
ang = best.stealth.angles_deg; db = best.stealth.rcs_dBsm;
if numel(ang) == 1, ang = [0 180]; db = [db db]; end
th = deg2rad([ang ang(1)]); r = [db db(1)];
rmin = floor(min(r) - 2); rmax = ceil(max(r) + 2); if rmax - rmin < 4, rmax = rmin + 4; end
polarplot(th, r - rmin, 'LineWidth', 1.8); hold on;
polarplot(th, r - rmin, 'o', 'MarkerSize', 4);
if rcsVal.available
    polarplot(deg2rad([rcsVal.angles_deg rcsVal.angles_deg(1)]), ...
        [rcsVal.hertzon_dBsm rcsVal.hertzon_dBsm(1)] - rmin, 's--', 'LineWidth', 1.4);
    legend('Surrogate', '', 'Hertzon full-wave', 'Location', 'southoutside');
end
axr = gca; axr.ThetaZeroLocation = 'right'; axr.ThetaDir = 'counterclockwise';
rticks(linspace(0, rmax - rmin, 5));
rticklabels(arrayfun(@(v) sprintf('%g dBsm', v + rmin), linspace(0, rmax - rmin, 5), 'UniformOutput', false));
title(sprintf('Monostatic RCS at %.2f GHz (radial: %g..%g dBsm)', cfg.stealth.frequency_GHz, rmin, rmax));
exportgraphics(fig, F('rcs.png'), 'Resolution', 140); close(fig);

% RCS heatmap over frequency and aspect.
[fGHz, aDeg, mapDb] = uav_rcs_map(result.bestGenome, cfg);
fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 760 420]);
imagesc(aDeg, fGHz, mapDb); axis xy; colorbar; colormap(parula);
xlabel('Aspect angle (deg)'); ylabel('Frequency (GHz)');
title('RCS surrogate: dBsm over frequency and aspect');
exportgraphics(fig, F('rcs_heatmap.png'), 'Resolution', 140); close(fig);

fig = figure('Visible', 'off', 'Theme', 'light', 'Position', [0 0 900 420]);
bar(categorical(cmp.metric, cmp.metric), 100 * cmp.achieved ./ cmp.requested);
yline(100, 'r--', 'requested'); grid on; ylabel('Achieved / requested (%)');
title('Achieved vs requested');
exportgraphics(fig, F('performance.png'), 'Resolution', 130); close(fig);
catch figME
    fprintf(2, 'export: figure rendering failed (%s); report continues without the failed figure\n', figME.message);
    close all;
end

writeText(F('report.html'), report_html(result, cfg, best, cmp, genes, rcsVal, F));
end

function rep = seed_report(result, cfg)
% Each seed: published data + mission/RCS predictions + any Hertzon mesh baseline.
rep = {};
here = fileparts(mfilename('fullpath'));
bpRcs = jsondecode(fileread(fullfile(here, '..', 'blueprints', 'rcs_baselines.json')));
for k = 1:size(cfg.seedGenomes, 1)
    s = uav_design_summary(cfg.seedGenomes(k, :), cfg);          % fitness on this mission
    cPub = cfg;                                                    % performance at its own published payload
    if isfield(cfg.seedInfo(k).published, 'payload_kg') && isfinite(cfg.seedInfo(k).published.payload_kg)
        cPub.mission.payload_kg = cfg.seedInfo(k).published.payload_kg;
    end
    [~, p] = uav_fitness(cfg.seedGenomes(k, :), cPub);
    rank = NaN;
    if numel(result.seedRankGen1) >= k, rank = result.seedRankGen1(k); end
    baselineRcs = [];
    if isfield(bpRcs, cfg.seedInfo(k).id)
        baselineRcs = bpRcs.(cfg.seedInfo(k).id);
    end
    rep{end+1} = struct('id', cfg.seedInfo(k).id, 'name', cfg.seedInfo(k).name, ...
        'clipped', {cfg.seedInfo(k).clipped}, 'fitness', s.fitness, 'rankGen1', rank, ...
        'published', cfg.seedInfo(k).published, 'notes', cfg.seedInfo(k).notes, ...
        'predictedRcs', s.stealth, 'baselineRcs', baselineRcs, ...
        'predictedAtPayload_kg', cPub.mission.payload_kg, ...
        'predicted', struct('altitude_m', p.altitude_m, 'range_km', p.range_km, 'speed_ms', p.speed_ms, ...
            'endurance_h', p.endurance_h, 'payload_kg', p.payload_kg, 'grossMass_kg', p.grossMass_kg)); %#ok<AGROW>
end
end

function T = comparison_table(p, m, model, stealth)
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
% RCS rows: lower is better, target is a maximum.
if nargin >= 4 && isstruct(stealth) && isfield(stealth, 'rcs_dBsm')
    n = numel(stealth.angles_deg);
    for k = 1:n
        label = sprintf('RCS %.0f°', stealth.angles_deg(k));
        T = [T; table(string(label), "dBsm", "max", stealth.target_dBsm, ...
            stealth.rcs_dBsm(k), stealth.rcs_dBsm(k) <= stealth.target_dBsm, ...
            'VariableNames', T.Properties.VariableNames)]; %#ok<AGROW>
    end
end
end

function html = report_html(result, cfg, best, cmp, genes, rcsVal, F)
% A figure that failed to render must not fail the report.
img = @(n) makeImg(n, F);
    function s = makeImg(n, F)
        if ~isfile(F(n)), s = sprintf('<p><i>figure %s unavailable (render failed)</i></p>', n); return; end
        s = sprintf('<img src="data:image/png;base64,%s" style="max-width:100%%">', ...
            matlab.net.base64encode(fileread_bytes(F(n))));
    end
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
    "<h2>Stealth: monostatic RCS</h2>" + rcs_html(best, rcsVal, cfg) + img('rcs.png') + img('rcs_heatmap.png')
    "<h2>Historical / reference seed benchmark</h2>" + seed_report_html(result.seedReport, best, cfg)
    "<h2>Convergence</h2>" + img('convergence.png') + img('diversity.png')
    "<h2>EA settings</h2><table>" + hdr(eaT) + rows(eaT) + "</table>"
    "</body></html>"], newline);
end

function h = rcs_html(best, rcsVal, cfg)
s = best.stealth;
rows = strjoin(arrayfun(@(k) sprintf('<tr><td>%.0f deg</td><td>%.2f dBsm</td><td>%.2f dBsm</td></tr>', ...
    s.angles_deg(k), s.rcs_dBsm(k), s.target_dBsm), 1:numel(s.angles_deg), 'UniformOutput', false), '');
h = sprintf('<p>Band %.3f GHz (%s), target &le; %.2f dBsm, stealth weight %.2f. Surrogate: %s.</p>', ...
    cfg.stealth.frequency_GHz, cfg.stealth.band, s.target_dBsm, cfg.stealth.weight, s.source);
if isfield(s, 'surrogate_r2_cv')
    h = [h sprintf(['<p><b>Surrogate validation:</b> leave-one-geometry-out R^2 = %s; ' ...
        'RMSE = %s dB. Training R^2 = %s. Negative R^2 means the model is worse than ' ...
        'the mean training residual at that aspect, so the full-wave comparison below is essential.</p>'], ...
        mat2str(round(s.surrogate_r2_cv, 3)), mat2str(round(s.surrogate_rmse_cv_db, 3)), ...
        mat2str(round(s.surrogate_r2_train, 3)))];
end
h = [h '<table><tr><th>Aspect</th><th>Predicted RCS</th><th>Requested max</th></tr>' rows '</table>'];
if rcsVal.available
    vrows = strjoin(arrayfun(@(k) sprintf(['<tr><td>%.0f deg</td><td>%.2f dBsm</td>' ...
        '<td>%.2f dBsm</td><td>%+.2f dB</td><td>%s</td></tr>'], rcsVal.angles_deg(k), rcsVal.hertzon_dBsm(k), ...
        rcsVal.surrogate_dBsm(k), rcsVal.error_dB(k), convergence_text(rcsVal.converged, k)), ...
        1:numel(rcsVal.angles_deg), 'UniformOutput', false), '');
    h = [h sprintf('<p><b>Hertzon validation</b> (%s): %s</p>', rcsVal.hertzonVersion, rcsVal.note)];
    h = [h '<table><tr><th>Aspect</th><th>Full-wave</th><th>Surrogate</th><th>Difference</th><th>Solver</th></tr>' vrows '</table>'];
else
    h = [h sprintf('<p><b>Hertzon validation status:</b> %s</p>', rcsVal.note)];
end
end

function s = convergence_text(c, k)
s = 'not reported';
try
    if iscell(c) && k <= numel(c) && ~isempty(c{k})
        if c{k}, s = 'converged'; else, s = 'non-converged'; end
    elseif (islogical(c) || isnumeric(c)) && k <= numel(c)
        if c(k), s = 'converged'; else, s = 'non-converged'; end
    end
catch
end
end

function h = seed_report_html(seeds, best, cfg)
% Side-by-side published/Hertzon seed baselines, seed-genome predictions,
% and the evolved best. Historical mesh RCS is deliberately not conflated
% with the ellipsoid-genome surrogate prediction.
if isempty(seeds)
    h = '<p>No historical or reference seeds in this run.</p>';
    return;
end
h = ['<p>Each seed was injected before the random individuals of generation 1. ' ...
    'Historical mesh RCS values are non-converged unless explicitly marked otherwise; ' ...
    'they describe the reconstructed aircraft, not its clipped ellipsoid genome.</p>'];
defs = {'Altitude / ceiling', 'ceiling_m', 'altitude_m', 'm'; ...
        'Range', 'range_km', 'range_km', 'km'; ...
        'Published cruise vs predicted max speed', 'cruiseSpeed_ms', 'speed_ms', 'm/s'; ...
        'Published max vs predicted max speed', 'maxSpeed_ms', 'speed_ms', 'm/s'; ...
        'Endurance', 'endurance_h', 'endurance_h', 'h'; ...
        'MTOW vs predicted gross mass', 'mtow_kg', 'grossMass_kg', 'kg'};
for k = 1:numel(seeds)
    s = seeds{k};
    h = [h sprintf('<h3>%s &mdash; fitness %.6g, generation-1 rank %g</h3>', ...
        html_escape(s.name), s.fitness, s.rankGen1)]; %#ok<AGROW>
    h = [h '<table><tr><th>Metric</th><th>Historical / published</th>' ...
        '<th>Seed genome predicted</th><th>Evolved best predicted</th></tr>']; %#ok<AGROW>
    for j = 1:size(defs, 1)
        pk = defs{j, 2}; qk = defs{j, 3};
        if isfield(s.published, pk) && isfield(s.predicted, qk) && isfield(best.performance, qk)
            h = [h sprintf('<tr><td>%s (%s)</td><td>%.5g</td><td>%.5g</td><td>%.5g</td></tr>', ...
                defs{j, 1}, defs{j, 4}, s.published.(pk), s.predicted.(qk), best.performance.(qk))]; %#ok<AGROW>
        end
    end
    pr = s.predictedRcs;
    for j = 1:numel(pr.angles_deg)
        a = pr.angles_deg(j);
        [br, conv] = baseline_at(s.baselineRcs, a, cfg.stealth.frequency_GHz);
        baseText = 'n/a';
        if ~isempty(br)
            baseText = sprintf('%.3f dBsm (%s)', br.sigma_dbsm, conv);
        end
        bi = find(best.stealth.angles_deg == a, 1);
        bestText = 'n/a';
        if ~isempty(bi), bestText = sprintf('%.3f', best.stealth.rcs_dBsm(bi)); end
        h = [h sprintf('<tr><td>RCS %.0f deg (dBsm)</td><td>%s</td><td>%.3f</td><td>%s</td></tr>', ...
            a, baseText, pr.rcs_dBsm(j), bestText)]; %#ok<AGROW>
    end
    h = [h '</table>']; %#ok<AGROW>
end
end

function [row, conv] = baseline_at(baseline, angle, freq)
row = []; conv = 'n/a';
if ~isstruct(baseline) || ~isfield(baseline, 'bands'), return; end
bands = baseline.bands;
for j = 1:numel(bands)
    if iscell(bands), b = bands{j}; else, b = bands(j); end
    if abs(double(b.frequency_GHz) - double(freq)) > 1e-6, continue; end
    rows = b.angles;
    for q = 1:numel(rows)
        if iscell(rows), r = rows{q}; else, r = rows(q); end
        if double(r.angle_deg) == double(angle)
            row = r;
            if isfield(r, 'converged') && ~isempty(r.converged) && islogical(r.converged) && r.converged
                conv = 'converged';
            else
                conv = 'non-converged';
            end
            return;
        end
    end
end
end

function s = html_escape(s)
s = char(string(s));
s = strrep(s, '&', '&amp;');
s = strrep(s, '<', '&lt;');
s = strrep(s, '>', '&gt;');
end

function b = fileread_bytes(p)
fid = fopen(p, 'r'); b = fread(fid, Inf, 'uint8=>uint8')'; fclose(fid);
end

function writeText(path, txt)
fid = fopen(path, 'w', 'n', 'UTF-8'); fprintf(fid, '%s', txt); fclose(fid);
end
