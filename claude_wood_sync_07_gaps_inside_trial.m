%% claude_wood_sync_07_gaps_inside_trial.m
% =========================================================================
% Is any NIDAQ / audio data missing INSIDE the trial window (START..END)?
%
% WHY
%   The scan (script 02) showed that the largest gap of almost every trial
%   starts ~1-3 s AFTER the END event (the recorder freezing while saving),
%   which does not matter. But it only stored the LARGEST gap per trial.
%   This script lists EVERY gap and every missing piece at the start/end
%   of the window, and tells which ones fall inside START..END.
%
% WHAT COUNTS AS "MISSING INSIDE THE TRIAL"
%   - every time step > GAP_S whose interval overlaps START..END
%     (only the overlapping part is counted)
%   - "head": stream starts after START   -> START .. first sample
%   - "tail": stream ends before END      -> last sample .. END
%   START/END = times written INSIDE the event text (true PC time), not
%   recording_time.  Audio time = pc_time + 1st percentile of
%   (recording_time - pc_time), as in the other scripts.
%   NIDAQ time = pc_time (possibly ~0.2 s late, see script 06; that shifts
%   gaps by 0.2 s at most and does not change the totals).
%
% OUTPUT  (in OUT_DIR, nothing written in recordings/)
%   claude_wood_sync_gaps_per_trial.csv   one row per trial: lost seconds
%                                         inside the window per stream
%   claude_wood_sync_gaps_list.csv        one row per gap with position
% Resumable. Only time columns are read.
% =========================================================================
clear; clc;

RECORDINGS_ROOT = '/home/acatalano/VIRTUES/recordings';
SUBJECTS        = {};
OUT_DIR         = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis', 'claude_wood_sync');
RESUME          = true;
GAP_S           = 0.05;

ckpt = fullfile(OUT_DIR, 'claude_wood_sync_gaps_checkpoint.mat');
if isempty(SUBJECTS)
    d = dir(fullfile(RECORDINGS_ROOT, 'subject_*'));  SUBJECTS = {d([d.isdir]).name};
end
folders = {};
for i = 1:numel(SUBJECTS), folders = [folders, find_trials(fullfile(RECORDINGS_ROOT, SUBJECTS{i}))]; end %#ok<AGROW>
fprintf('%d trials with events.csv\n', numel(folders));

per = {};  gl = {};  done = {};
if RESUME && isfile(ckpt), load(ckpt, 'per', 'gl', 'done'); fprintf('Resuming: %d done\n', numel(done)); end

for i = 1:numel(folders)
    f = folders{i};
    if ismember(f, done), continue; end
    rel = strsplit(strrep(f, [RECORDINGS_ROOT filesep], ''), filesep);
    sub = string(rel{1});  tri = string(strjoin(rel(2:end), '/'));
    fprintf('[%d/%d] %s/%s ... ', i, numel(folders), sub, tri);
    r = struct('subject', sub, 'trial', tri, 't_start', NaN, 't_end', NaN, 'error', "");
    try
        [t0, t1] = read_window(fullfile(f, 'events.csv'));
        r.t_start = t0;  r.t_end = t1;
        for st = {'accel', 'audio'}
            s = st{1};
            r.([s '_lost_inside_s']) = NaN;  r.([s '_n_gaps_inside']) = NaN;
            r.([s '_head_missing_s']) = NaN; r.([s '_tail_missing_s']) = NaN;
            file = fullfile(f, [s '.csv']);
            if ~isfile(file) || isnan(t0) || isnan(t1), continue; end
            if strcmp(s, 'accel')
                T = read_cols(file, {'pc_time'});  t = T.pc_time;
            else
                T = read_cols(file, {'pc_time', 'recording_time'});
                t = T.pc_time + pct(T.recording_time - T.pc_time, 1);
            end
            t = sort(t);
            gi = find(diff(t) > GAP_S);
            a = t(gi);  b = t(gi+1);                       % gap = (a, b)
            ov = max(0, min(b, t1) - max(a, t0));          % part inside START..END
            head = max(0, min(t(1), t1) - t0);
            tail = max(0, t1 - max(t(end), t0));
            r.([s '_n_gaps_inside'])  = sum(ov > 0);
            r.([s '_head_missing_s']) = head;
            r.([s '_tail_missing_s']) = tail;
            r.([s '_lost_inside_s'])  = sum(ov) + head + tail;
            for k = 1:numel(gi)
                gl{end+1} = struct('subject', sub, 'trial', tri, 'stream', string(s), ...
                    'gap_start_rel_START_s', a(k) - t0, 'gap_start_rel_END_s', a(k) - t1, ...
                    'length_s', b(k) - a(k), 'inside_s', ov(k)); %#ok<SAGROW>
            end
        end
        fprintf('NIDAQ lost inside %.2f s, audio %.2f s\n', r.accel_lost_inside_s, r.audio_lost_inside_s);
    catch ME
        r.error = string(ME.message);  fprintf('ERROR %s\n', ME.message);
    end
    per{end+1} = r;  done{end+1} = f; %#ok<SAGROW>
    save(ckpt, 'per', 'gl', 'done');
end

%% tables + summary -----------------------------------------------------------
P = struct2table_union(per);
writetable(P, fullfile(OUT_DIR, 'claude_wood_sync_gaps_per_trial.csv'));
if ~isempty(gl), writetable(struct2table([gl{:}]), fullfile(OUT_DIR, 'claude_wood_sync_gaps_list.csv')); end

for s = {'accel', 'audio'}
    v = P.([s{1} '_lost_inside_s']);  ok = ~isnan(v);
    fprintf('\n%s: trials with data missing inside START..END: %d / %d\n', upper(s{1}), sum(v(ok) > 0), sum(ok));
    fprintf('   of which > 0.5 s: %d, > 5 s: %d\n', sum(v(ok) > 0.5), sum(v(ok) > 5));
    fprintf('   from gaps: %d trials, from late start: %d, from early end: %d\n', ...
        sum(P.([s{1} '_n_gaps_inside']) > 0), sum(P.([s{1} '_head_missing_s']) > 0), sum(P.([s{1} '_tail_missing_s']) > 0));
    [~, ix] = sort(v, 'descend', 'MissingPlacement', 'last');
    fprintf('   worst trials:\n');
    for k = ix(1:min(10, sum(v(ok) > 0)))'
        fprintf('     %-16s %-24s %6.2f s  (gaps %d, head %.2f, tail %.2f)\n', P.subject(k), P.trial(k), v(k), ...
            P.([s{1} '_n_gaps_inside'])(k), P.([s{1} '_head_missing_s'])(k), P.([s{1} '_tail_missing_s'])(k));
    end
end

%% ------------------------------------------------------------------------
function [t0, t1] = read_window(file)
% first *START* and last *END* event, using the time written in the text
    t0 = NaN;  t1 = NaN;
    T = readtable(file, 'Delimiter', ',', 'TextType', 'string');
    if ~ismember('data', T.Properties.VariableNames), return; end
    for i = 1:height(T)
        tok = regexp(char(T.data(i)), '^(.*?)[ _]?(\d{9,10}\.\d+)\s*$', 'tokens', 'once');
        if isempty(tok), continue; end
        t = str2double(tok{2});
        if contains(tok{1}, 'START') && isnan(t0), t0 = t; end
        if contains(tok{1}, 'END'), t1 = t; end
    end
end

function out = find_trials(folder)
    out = {};
    if isfile(fullfile(folder, 'events.csv')), out{end+1} = folder; end
    d = dir(folder);  d = d([d.isdir] & ~ismember({d.name}, {'.','..','videos'}));
    for i = 1:numel(d), out = [out, find_trials(fullfile(folder, d(i).name))]; end %#ok<AGROW>
end

function T = read_cols(file, wanted)
    o = detectImportOptions(file, 'Delimiter', ',');
    present = intersect(wanted, o.VariableNames, 'stable');
    o.SelectedVariableNames = present;
    for k = 1:numel(present), o = setvartype(o, present{k}, 'double'); end
    T = readtable(file, o);
end

function v = pct(x, p)
    x = sort(x(~isnan(x)));
    if isempty(x), v = NaN; return; end
    v = x(min(numel(x), max(1, round(p/100*numel(x)))));
end

function T = struct2table_union(C)
% rows can miss fields (error rows) -> fill numbers with NaN, text with ""
    names = {};
    for i = 1:numel(C), names = union(names, fieldnames(C{i}), 'stable'); end
    T = table();
    for j = 1:numel(names)
        n = names{j};
        txt = any(cellfun(@(s) isfield(s, n) && isstring(s.(n)), C));
        if txt, col = strings(numel(C), 1); else, col = nan(numel(C), 1); end
        for i = 1:numel(C)
            if isfield(C{i}, n), col(i) = C{i}.(n); end
        end
        T.(n) = col;
    end
end
