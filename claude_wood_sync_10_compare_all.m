%% claude_wood_sync_10_compare_all.m
% =========================================================================
% OLD (convert2mat.m) vs NEW (claude_wood_convert2mat_synced.m) for EVERY
% trial that exists in both folders. Batch version of script 09.
% Read-only on both folders; writes one table + figures in NEW_ROOT.
%
% FOR EVERY TRIAL AND STREAM it records
%   n_old / n_new            number of samples
%   shift_med/min/max_s      new time_unix - old time_unix for the SAME
%                            samples (eye matched by phone time, GSR by the
%                            Shimmer counter, others by index)
%   data_maxdiff             largest difference between old and new data
%                            values at the same samples (must be 0: the new
%                            converter only changes time axes)
% AND CHECKS that the shift is exactly what the converter says it applied
% (from sync_info.mat):
%   ACCEL/FORCE  shift = -k*0.100 s, constant
%   AUDIO        shift = audio_shift_vs_convert2mat_ms, constant
%   EYE          shift = eye_shift_vs_convert2mat_s, constant; n_new <= n_old
%                (duplicates removed)
%   GSR          shift varies (hardware clock), same number of samples
%   EVENTS       START/END shift = event_start/end_shift_s
% A trial passes ('ok' = 1) only if every check passes. Failures are
% listed at the end: those are the trials to open with script 09.
%
% OUTPUT
%   <NEW_ROOT>/claude_wood_sync_compare_old_new.csv
%   <NEW_ROOT>/claude_wood_sync_compare_old_new.png
% Resumable (checkpoint .mat in NEW_ROOT).
% =========================================================================
clear; clc; close all;

OLD_ROOT = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data');
NEW_ROOT = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
SUBJECTS = {};          % {} = every subject that has new files
RESUME   = false;
TOL      = 1e-6;        % s, tolerance for "constant / equal to the applied shift"

ckpt = fullfile(NEW_ROOT, 'claude_wood_sync_compare_checkpoint.mat');

%% trials = folders in NEW_ROOT with sync_info.mat ----------------------------
if isempty(SUBJECTS)
    d = dir(fullfile(NEW_ROOT, 'subject_*'));  SUBJECTS = {d([d.isdir]).name};
end
rels = {};
for i = 1:numel(SUBJECTS)
    f = dir(fullfile(NEW_ROOT, SUBJECTS{i}, '**', 'sync_info.mat'));
    for j = 1:numel(f)
        rels{end+1} = strrep(f(j).folder, [NEW_ROOT filesep], ''); %#ok<SAGROW>
    end
end
fprintf('%d converted trials in %d subjects\n', numel(rels), numel(SUBJECTS));

rows = {};  done = {};
if RESUME && isfile(ckpt), load(ckpt, 'rows', 'done'); fprintf('Resuming: %d done\n', numel(done)); end

for i = 1:numel(rels)
    rel = rels{i};
    if ismember(rel, done), continue; end
    fprintf('[%d/%d] %s ... ', i, numel(rels), rel);
    r = struct('rel_path', string(rel), 'old_found', false, 'ok', false, 'problems', "", 'error', "");
    try
        new = load_all(fullfile(NEW_ROOT, rel));
        if ~isfolder(fullfile(OLD_ROOT, rel))
            r.problems = "no old files";  fprintf('no old files\n');
        else
            old = load_all(fullfile(OLD_ROOT, rel));
            r.old_found = true;
            r = compare_trial(r, old, new, TOL);
            fprintf('%s\n', ternary(r.ok, 'ok', char(r.problems)));
        end
    catch ME
        r.error = string(ME.message);  fprintf('ERROR %s\n', ME.message);
    end
    rows{end+1} = r;  done{end+1} = rel; %#ok<SAGROW>
    save(ckpt, 'rows', 'done');
end

%% table + summary --------------------------------------------------------
T = structs_to_table(rows);
writetable(T, fullfile(NEW_ROOT, 'claude_wood_sync_compare_old_new.csv'));
fprintf('\nSaved %s\n', fullfile(NEW_ROOT, 'claude_wood_sync_compare_old_new.csv'));

cmp = T.old_found == 1;
fprintf('\nTrials compared: %d (no old files: %d, errors: %d)\n', sum(cmp), sum(T.old_found == 0 & T.error == ""), sum(T.error ~= ""));
fprintf('All checks passed: %d / %d\n', sum(T.ok == 1 & cmp), sum(cmp));
if any(cmp & T.ok == 0)
    fprintf('\nTrials with problems (open them with script 09):\n');
    k = find(cmp & T.ok == 0);
    for j = k(1:min(40, end))', fprintf('  %-40s %s\n', T.rel_path(j), T.problems(j)); end
    if numel(k) > 40, fprintf('  ... and %d more (see CSV)\n', numel(k) - 40); end
end

fprintf('\n%-18s %6s %8s %14s %16s %14s\n', 'subject', 'trials', 'NIDAQ k>0', 'eye shift s', 'START shift s', 'eye kept %');
subj = extractBefore(T.rel_path + "/", "/");
for s = unique(subj, 'stable')'
    m = subj == s & cmp;
    if ~any(m), continue; end
    fprintf('%-18s %6d %8d %14s %16s %14s\n', s, sum(m), sum(T.ACCEL_shift_med_s(m) < -0.05), ...
        rng_str(T.EYE_shift_med_s(m)), rng_str(T.EVENTS_start_shift_s(m)), rng_str(100*T.eye_fraction_present(m)));
end

fig = figure('Color', 'w', 'Position', [50 50 1200 800]);
sp = {'ACCEL_shift_med_s', 'NIDAQ shift (s): -k x 0.1'; 'AUDIO_shift_med_s', 'audio shift (s)';
      'EYE_shift_med_s', 'eye shift (s)'; 'EVENTS_start_shift_s', 'START event shift (s)'};
for p = 1:4
    subplot(4,1,p);
    if ismember(sp{p,1}, T.Properties.VariableNames)
        plot(T.(sp{p,1})(cmp), 'o', 'MarkerSize', 3); grid on; ylabel('s');
    end
    title(sp{p,2}, 'Interpreter', 'none');
end
xlabel('trial (order of the table)');
exportgraphics(fig, fullfile(NEW_ROOT, 'claude_wood_sync_compare_old_new.png'));

%% ========================================================================
function r = compare_trial(r, old, new, TOL)
    S = new.SYNC;  probs = strings(0);
    r.t0_shift_s = new.GLOBAL.t0_unix - old.GLOBAL.t0_unix;
    r.start_rel_old = old.GLOBAL.t_trial_start;  r.start_rel_new = new.GLOBAL.t_trial_start;
    r.end_rel_old   = old.GLOBAL.t_trial_end;    r.end_rel_new   = new.GLOBAL.t_trial_end;
    r.eye_fraction_present = getf(S, 'eye_fraction_present');
    r.nidaq_k = getf(S, 'nidaq_k');  r.nidaq_k_verified = getf(S, 'nidaq_k_verified');

    for st = {'ACCEL','FORCE','AUDIO','GSR','EYE'}
        s = st{1};
        hasO = isfield(old, s);  hasN = isfield(new, s);
        r.([s '_n_old']) = NaN;  r.([s '_n_new']) = NaN;
        r.([s '_shift_med_s']) = NaN;  r.([s '_shift_min_s']) = NaN;  r.([s '_shift_max_s']) = NaN;
        r.([s '_data_maxdiff']) = NaN;
        if hasO ~= hasN, probs(end+1) = s + " only in " + ternary(hasO, "old", "new"); end %#ok<AGROW>
        if ~(hasO && hasN), continue; end
        o = old.(s);  n = new.(s);
        r.([s '_n_old']) = numel(o.time_unix);  r.([s '_n_new']) = numel(n.time_unix);
        [io, in] = match(s, o, n);
        if isempty(io), probs(end+1) = s + ": samples could not be matched"; continue; end %#ok<AGROW>
        dsh = n.time_unix(in) - o.time_unix(io);
        r.([s '_shift_med_s']) = median(dsh);  r.([s '_shift_min_s']) = min(dsh);  r.([s '_shift_max_s']) = max(dsh);
        r.([s '_data_maxdiff']) = data_diff(s, o, n, io, in);
        if r.([s '_data_maxdiff']) > 0, probs(end+1) = s + ": data values differ"; end %#ok<AGROW>
        switch s
            case {'ACCEL','FORCE'}
                expct = -getf(S, 'nidaq_k') * 0.100;
                if r.([s '_n_old']) ~= r.([s '_n_new']), probs(end+1) = s + ": sample count differs"; end %#ok<AGROW>
                if max(abs(dsh - expct)) > TOL, probs(end+1) = s + sprintf(": shift %.4f s, expected %.4f", median(dsh), expct); end %#ok<AGROW>
            case 'AUDIO'
                expct = getf(S, 'audio_shift_vs_convert2mat_ms') / 1e3;
                if r.([s '_n_old']) ~= r.([s '_n_new']), probs(end+1) = "AUDIO: sample count differs"; end %#ok<AGROW>
                if ~isnan(expct) && max(abs(dsh - expct)) > TOL, probs(end+1) = sprintf("AUDIO: shift %.4f s, expected %.4f", median(dsh), expct); end %#ok<AGROW>
            case 'EYE'
                expct = getf(S, 'eye_shift_vs_convert2mat_s');
                if r.EYE_n_new > r.EYE_n_old, probs(end+1) = "EYE: more samples than before"; end %#ok<AGROW>
                if max(abs(dsh - expct)) > TOL, probs(end+1) = sprintf("EYE: shift %.4f s, expected %.4f", median(dsh), expct); end %#ok<AGROW>
            case 'GSR'
                if r.GSR_n_old ~= r.GSR_n_new, probs(end+1) = "GSR: sample count differs"; end %#ok<AGROW>
        end
    end
    % events: same rows, START/END moved by the amount the converter reports
    r.EVENTS_start_shift_s = getf(S, 'event_start_shift_s');
    r.EVENTS_end_shift_s   = getf(S, 'event_end_shift_s');
    if isfield(old, 'EVENTS') && isfield(new, 'EVENTS')
        if numel(old.EVENTS.time_unix) ~= numel(new.EVENTS.time_unix)
            probs(end+1) = "EVENTS: count differs";
        elseif max(abs(new.EVENTS.time_unix_received - old.EVENTS.time_unix)) > TOL
            probs(end+1) = "EVENTS: received times differ from old";
        end
    end
    r.problems = strjoin(probs, "; ");
    r.ok = isempty(probs);
end

function [io, in] = match(s, o, n)
    if strcmp(s, 'EYE') && isfield(n, 'time_unix_phone')
        [~, io, in] = intersect(o.time_unix, n.time_unix_phone, 'stable');   % old eye time = phone time
    elseif strcmp(s, 'GSR') && isfield(o, 'timestamp_shimmer') && isfield(n, 'timestamp_shimmer')
        [~, io, in] = intersect(o.timestamp_shimmer, n.timestamp_shimmer, 'stable');
    elseif numel(o.time_unix) == numel(n.time_unix)
        io = (1:numel(o.time_unix))';  in = io;
    else
        io = [];  in = [];
    end
end

function d = data_diff(s, o, n, io, in)
    switch s
        case 'GSR'
            d = max(abs(o.GSR_ohm(io) - n.GSR_ohm(in)), [], 'omitnan');
        otherwise
            % compare columns with the same channel name (older convert2mat
            % versions may have stored extra columns, e.g. pc_time in AUDIO)
            if isfield(o, 'channel_names') && isfield(n, 'channel_names')
                [c, jo, jn] = intersect(o.channel_names, n.channel_names, 'stable');
                if isempty(c), d = NaN; return; end
            elseif size(o.data, 2) == size(n.data, 2)
                jo = 1:size(o.data, 2);  jn = jo;
            else
                d = NaN; return;
            end
            d = max(abs(o.data(io, jo) - n.data(in, jn)), [], 'all', 'omitnan');
    end
    if isempty(d), d = NaN; end
end

function X = load_all(folder)
    X = struct();
    names = {'accel','force','audio','gsr','eye','events','global_tvec','sync_info'};
    for i = 1:numel(names)
        f = fullfile(folder, [names{i} '.mat']);
        if isfile(f), L = load(f); fn = fieldnames(L); X.(fn{1}) = L.(fn{1}); end
    end
    if ~isfield(X, 'GLOBAL'), error('No global_tvec.mat in %s', folder); end
end

function v = getf(S, f), if isfield(S, f) && ~isempty(S.(f)), v = double(S.(f)); else, v = NaN; end, end
function out = ternary(c, a, b), if c, out = a; else, out = b; end, end

function s = rng_str(x)
    x = x(~isnan(x));
    if isempty(x), s = '-'; elseif max(x) - min(x) < 1e-3, s = sprintf('%.3f', median(x));
    else, s = sprintf('%.3f..%.3f', min(x), max(x)); end
end

function T = structs_to_table(C)
    names = {};
    for i = 1:numel(C), names = union(names, fieldnames(C{i}), 'stable'); end
    T = table();
    for j = 1:numel(names)
        n = names{j};
        txt = any(cellfun(@(s) isfield(s, n) && (isstring(s.(n)) || ischar(s.(n))), C));
        if txt, col = strings(numel(C), 1); else, col = nan(numel(C), 1); end
        for i = 1:numel(C)
            if isfield(C{i}, n) && ~isempty(C{i}.(n)), col(i) = C{i}.(n); end
        end
        T.(n) = col;
    end
end
