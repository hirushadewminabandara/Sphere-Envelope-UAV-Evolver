function uav_bridge_run(runDir, resume)
%UAV_BRIDGE_RUN Entry point used by the web server (matlab -batch).
%   File protocol inside runDir (see README "Bridge"):
%     job.json        in   {config: {...}}               (written by server)
%     control.json    in   {command: run|pause|stop}     (written by server)
%     progress.jsonl  out  one JSON line per generation  (append-only)
%     state.json      out  {status, gen, heartbeat, message}
%     checkpoint.mat  out  resumable EA state every cfg.ea.checkpointEvery gens
%     error.json      out  on failure
%     result.json + exports (uav_export_results)
if nargin < 2, resume = false; end
F = @(name) fullfile(runDir, name);
lastBeat = 0;
cmdCache = 'run';
gen = 0;

try
    % A previous failed attempt may have left error.json behind; the UI treats
    % its presence as the current run's failure state.
    if isfile(F('error.json')), delete(F('error.json')); end
    writeState('starting', 0, 'MATLAB started', true);
    job = jsondecode(fileread(F('job.json')));
    if isfield(job, 'config'), cfg = uav_config(job.config); else, cfg = uav_config(); end

    hooks.onGeneration = @onGeneration;
    hooks.poll = @poll;
    hooks.onCheckpoint = @onCheckpoint;
    if resume
        if ~isfile(F('checkpoint.mat')), error('uav:resume', 'No checkpoint.mat to resume from.'); end
        S = load(F('checkpoint.mat'));
        hooks.resume = S.state;
        trimProgress(S.state.nextGen - 1);
        fprintf('Resuming from checkpoint at generation %d\n', S.state.nextGen);
    elseif isfile(F('progress.jsonl'))
        delete(F('progress.jsonl'));
    end

    fprintf('EA: pop=%d gens=%d rates=%g/%g/%g seed=%d\n', cfg.ea.popSize, cfg.ea.generations, ...
        cfg.ea.crossoverPct, cfg.ea.replicationPct, cfg.ea.mutationPct, cfg.ea.seed);
    for k = 1:numel(cfg.seedInfo)
        fprintf('Seed design %d: %s%s\n', k, cfg.seedInfo(k).name, ...
            clippedNote(cfg.seedInfo(k).clipped));
    end
    result = uav_ea_run(cfg, hooks);
    writeState('exporting', result.generationsCompleted, 'Writing exports', true);
    uav_export_results(result, cfg, runDir);
    writeState(result.status, result.generationsCompleted, ...
        sprintf('Run %s, best fitness %.6g', result.status, result.bestFitness), true);
    fprintf('Done: %s after %d generations, best fitness %.6g\n', ...
        result.status, result.generationsCompleted, result.bestFitness);
catch ME
    fprintf(2, 'ERROR: %s\n', ME.message);
    err = struct('message', ME.message, 'identifier', ME.identifier, ...
        'stack', {arrayfun(@(s) sprintf('%s:%d', s.name, s.line), ME.stack, 'UniformOutput', false)});
    writeText(F('error.json'), jsonencode(err));
    writeState('error', gen, ME.message, true);
    rethrow(ME);
end

    function onGeneration(g, stats, pop, ~)
        gen = g;
        line = stats;
        line.design = uav_design_summary(pop(1, :), cfg);
        if isfield(stats, 'includeRcs') && ~stats.includeRcs
            line.design = rmfield(line.design, 'stealth');   % polar view refreshes every 10 gens
        end
        fid = fopen(F('progress.jsonl'), 'a', 'n', 'UTF-8');
        fprintf(fid, '%s\n', jsonencode(line));
        fclose(fid);
        fprintf('[gen %5d] best=%.6g mean=%.6g std=%.4g div=%.4f\n', ...
            g, stats.best, stats.mean, stats.std, stats.diversity);
        writeState('running', g, '', false);
        if cfg.ea.liveDelayMs > 0, pause(cfg.ea.liveDelayMs / 1000); end
    end

    function cmd = poll(g)
        cmd = readCommand();
        announced = false;
        while strcmp(cmd, 'pause')
            if ~announced, fprintf('Paused at generation %d\n', g); announced = true; end
            writeState('paused', g, 'Paused', false);
            pause(0.2);
            cmd = readCommand();
        end
        if announced && strcmp(cmd, 'run'), fprintf('Resumed at generation %d\n', g); end
        if strcmp(cmd, 'stop'), fprintf('Stop requested at generation %d\n', g); end
    end

    function onCheckpoint(state) %#ok<INUSD>  (saved by name below)
        tmp = F('checkpoint.tmp.mat');
        save(tmp, 'state');
        movefile(tmp, F('checkpoint.mat'), 'f');
    end

    function cmd = readCommand()
        % Tolerates a missing or half-written control file: keep last command.
        try
            c = jsondecode(fileread(F('control.json')));
            if any(strcmp(c.command, {'run', 'pause', 'stop'})), cmdCache = c.command; end
        catch
        end
        cmd = cmdCache;
    end

    function writeState(status, g, msg, force)
        now_ = posixtime(datetime('now', 'TimeZone', 'UTC'));
        if ~force && now_ - lastBeat < 0.5, return; end
        lastBeat = now_;
        writeText(F('state.json'), jsonencode(struct('status', status, 'gen', g, ...
            'heartbeat', now_, 'message', msg, 'pid', feature('getpid'))));
    end

    function trimProgress(keep)
        if ~isfile(F('progress.jsonl')), return; end
        L = splitlines(string(fileread(F('progress.jsonl'))));
        L = L(strlength(L) > 0);
        L = L(1:min(keep, numel(L)));
        writeText(F('progress.jsonl'), strjoin(L + newline, ''));
    end
end

function s = clippedNote(c)
s = '';
if ~isempty(c), s = sprintf(' (clipped to bounds: %s)', strjoin(c, ', ')); end
end

function writeText(path, txt)
% Direct (non-rename) write: Windows rename-over fails while a reader has
% the file open; readers must tolerate a partial file and retry.
for attempt = 1:5
    fid = fopen(path, 'w', 'n', 'UTF-8');
    if fid >= 0
        fprintf(fid, '%s', txt);
        fclose(fid);
        return;
    end
    pause(0.05);
end
end
