%% claude_wood_sync_06_nidaq_audio_lag_all.m
% =========================================================================
% NIDAQ vs AUDIO lag for EVERY trial (the batch version of script 03).
%
% WHY
%   In s20N/Test3 the NIDAQ was ~206 ms LATE versus audio, constant from
%   start to end of the trial. Both streams can only be stamped late, never
%   early (a sample cannot be stamped before it exists), so a positive lag
%   means the NIDAQ timestamps are at least that late.
%   Most likely cause (hypothesis, to be confirmed by the spacebar taps in
%   the physical test): accelerometer_node.py starts the DAQ, and if the
%   first read happens ~0.2 s later, 600 samples wait in the DAQ buffer.
%   The node then reads 300 samples every 100 ms, so that backlog never
%   drains: every batch is stamped ~0.2 s after it was sampled.
%   That depends on start-up timing, so it can differ PER TRIAL.
%   -> this script measures it per trial; it becomes the NIDAQ correction.
%
% METHOD (same as script 03)
%   NIDAQ time = pc_time.  Audio time = pc_time + 1st percentile of
%   (recording_time - pc_time). Band-pass 80-1000 Hz, rectify, sum all
%   channels, cross-correlate in 20 s windows every 10 s.
%   lag > 0 = NIDAQ stamped later than audio.
%
% OUTPUT  <OUT_DIR>/claude_wood_sync_nidaq_audio_lag.csv, one row per trial:
%   lag_med_ms      median lag over reliable windows  <- the main number
%   lag_iqr_ms      spread over the trial (small = one constant shift)
%   lag_first_ms / lag_last_ms   start vs end of the trial
%   lag_range_ms    max-min over reliable windows (large = a jump mid-trial,
%                   then look at that trial with script 05)
%   n_good / n_win  windows with peak correlation >= MIN_CORR
%   NaN lag = no shared vibration (e.g. no collisions) -> cannot be measured
%
% RUNTIME: reads all 6+6 signal columns -> slower than script 02.
% Resumable like script 02. Use ONLY_PHASES to start with e.g. the Tests.
% =========================================================================
clear; clc; close all;

RECORDINGS_ROOT = '/run/user/1002/gvfs/smb-share:server=shark,share=acatalano';
SUBJECTS        = {'subject_s03H','subject_s04H','subject_s06H','subject_s07N','subject_s08H','subject_s09N','subject_s10H','subject_s11N','subject_s12H'};
ONLY_PHASES     = {};          % {} = all, e.g. {'Test1','Test2','Test3'}
OUT_DIR         = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis', 'claude_wood_sync');
RESUME          = true;

FS = 3000;  BAND_HZ = [80 1000];  WIN_S = 20;  STEP_S = 10;  MAX_LAG_S = 1.5;  MIN_CORR = 0.3;

if ~exist(OUT_DIR, 'dir'), mkdir(OUT_DIR); end
ckpt = fullfile(OUT_DIR, 'claude_wood_sync_lag_checkpoint.mat');
out_csv = fullfile(OUT_DIR, 'claude_wood_sync_nidaq_audio_lag.csv');

%% find trials with both accel.csv and audio.csv ------------------------------
if isempty(SUBJECTS)
    d = dir(fullfile(RECORDINGS_ROOT, 'subject_*'));  SUBJECTS = {d([d.isdir]).name};
end
folders = {};
for i = 1:numel(SUBJECTS)
    folders = [folders, find_trials(fullfile(RECORDINGS_ROOT, SUBJECTS{i}))]; %#ok<AGROW>
end
if ~isempty(ONLY_PHASES)
    keep = cellfun(@(f) any(contains(f, strcat(filesep, ONLY_PHASES))), folders);
    folders = folders(keep);
end
fprintf('%d trials with accel.csv + audio.csv\n', numel(folders));

rows = {};  done = {};
if RESUME && isfile(ckpt), load(ckpt, 'rows', 'done'); fprintf('Resuming: %d done\n', numel(done)); end

%% loop --------------------------------------------------------------------
for i = 1:numel(folders)
    f = folders{i};
    if ismember(f, done), continue; end
    rel = strsplit(strrep(f, [RECORDINGS_ROOT filesep], ''), filesep);
    fprintf('[%d/%d] %s ... ', i, numel(folders), strjoin(rel, '/'));  tic;
    r = struct('subject', string(rel{1}), 'trial', string(strjoin(rel(2:end), '/')), ...
        'lag_med_ms', NaN, 'lag_iqr_ms', NaN, 'lag_first_ms', NaN, 'lag_last_ms', NaN, ...
        'lag_range_ms', NaN, 'n_good', 0, 'n_win', 0, 'overlap_s', NaN, 't_start', NaN, 'error', "");
    try
        acc_ch = {'ai9','ai10','ai11','ai12','ai13','ai14'};
        A = read_cols(fullfile(f, 'accel.csv'), [{'pc_time'}, acc_ch]);
        hdr = read_header(fullfile(f, 'audio.csv'));
        aud_ch = cellstr(hdr(startsWith(hdr, 'ch')));
        U = read_cols(fullfile(f, 'audio.csv'), [{'pc_time','recording_time'}, aud_ch]);
        t_aud = U.pc_time + pct(U.recording_time - U.pc_time, 1);
        [ta, ia] = unique(A.pc_time);  [tu, iu] = unique(t_aud);
        ea = band_envelope(A{ia, acc_ch}, FS, BAND_HZ, 0.005);
        eu = band_envelope(U{iu, aud_ch}, FS, BAND_HZ, 0.005);
        t0 = max(ta(1), tu(1));  t1 = min(ta(end), tu(end));
        r.overlap_s = t1 - t0;  r.t_start = t0;
        if r.overlap_s >= WIN_S
            tg = (t0 : 1/FS : t1)';
            x = interp1(ta, ea, tg, 'linear', 0);  y = interp1(tu, eu, tg, 'linear', 0);
            [lag, pk] = sliding_lag(x, y, FS, WIN_S, STEP_S, MAX_LAG_S);
            g = pk >= MIN_CORR;  lg = lag(g);
            r.n_win = numel(lag);  r.n_good = sum(g);
            if ~isempty(lg)
                r.lag_med_ms   = median(lg) * 1e3;
                r.lag_iqr_ms   = (pct(lg, 75) - pct(lg, 25)) * 1e3;
                r.lag_first_ms = median(lg(1:min(3, end))) * 1e3;
                r.lag_last_ms  = median(lg(max(1, end-2):end)) * 1e3;
                r.lag_range_ms = (max(lg) - min(lg)) * 1e3;
            end
        end
        fprintf('lag %+.1f ms (%d/%d windows) ', r.lag_med_ms, r.n_good, r.n_win);
    catch ME
        r.error = string(ME.message);  fprintf('ERROR %s ', ME.message);
    end
    rows{end+1} = r;  done{end+1} = f; %#ok<SAGROW>
    save(ckpt, 'rows', 'done');
    fprintf('%.0f s\n', toc);
end

%% table + summary --------------------------------------------------------
T = struct2table([rows{:}]);
T = sortrows(T, 't_start');
T.date = string(datetime(T.t_start, 'ConvertFrom', 'posixtime', 'TimeZone', 'local', 'Format', 'yyyy-MM-dd HH:mm'));
writetable(T, out_csv);
fprintf('\nSaved %s\n', out_csv);

ok = ~isnan(T.lag_med_ms);
fprintf('\nMeasurable trials: %d / %d\n', sum(ok), height(T));
fprintf('lag (ms) p5 / p25 / median / p75 / p95 : %.0f / %.0f / %.0f / %.0f / %.0f\n', ...
    pct(T.lag_med_ms(ok),5), pct(T.lag_med_ms(ok),25), pct(T.lag_med_ms(ok),50), pct(T.lag_med_ms(ok),75), pct(T.lag_med_ms(ok),95));
fprintf('trials with a jump inside the trial (range > 50 ms): %d  -> check with script 05\n', sum(T.lag_range_ms > 50));
fprintf('\n%-18s %6s %10s %10s %10s\n', 'subject', 'n', 'min ms', 'median ms', 'max ms');
s = unique(T.subject, 'stable');
for i = 1:numel(s)
    m = T.subject == s(i) & ok;
    if any(m)
        fprintf('%-18s %6d %10.0f %10.0f %10.0f\n', s(i), sum(m), min(T.lag_med_ms(m)), median(T.lag_med_ms(m)), max(T.lag_med_ms(m)));
    end
end

fig = figure('Color', 'w', 'Position', [50 50 1200 450]);
plot(datetime(T.t_start(ok), 'ConvertFrom', 'posixtime', 'TimeZone', 'local'), T.lag_med_ms(ok), 'o', 'MarkerSize', 3);
grid on; ylabel('NIDAQ - audio lag (ms)');
title('Per-trial NIDAQ lag vs audio (+ = NIDAQ stamped later). Constant = one fixed correction; scattered = per-trial correction');
exportgraphics(fig, fullfile(OUT_DIR, 'claude_wood_sync_nidaq_audio_lag.png'));

%% ------------------------------------------------------------------------
function out = find_trials(folder)
    out = {};
    if isfile(fullfile(folder, 'accel.csv')) && isfile(fullfile(folder, 'audio.csv')), out{end+1} = folder; end
    d = dir(folder);  d = d([d.isdir] & ~ismember({d.name}, {'.','..','videos'}));
    for i = 1:numel(d), out = [out, find_trials(fullfile(folder, d(i).name))]; end %#ok<AGROW>
end

function [lag, pk] = sliding_lag(x, y, fs, win_s, step_s, maxlag_s)
    wlen = round(win_s*fs);  wstep = round(step_s*fs);  maxlag = round(maxlag_s*fs);
    st = 1 : wstep : numel(x) - wlen + 1;
    lag = nan(numel(st),1);  pk = nan(numel(st),1);
    for k = 1:numel(st)
        idx = st(k) : st(k) + wlen - 1;
        xs = x(idx) - mean(x(idx));  ys = y(idx) - mean(y(idx));
        if std(xs) == 0 || std(ys) == 0, continue; end
        [c, lags] = xcorr(xs, ys, maxlag, 'coeff');
        [pk(k), j] = max(c);  lag(k) = lags(j) / fs;
    end
end

function env = band_envelope(X, fs, band, smooth_s)
    X = double(X);  X(isnan(X)) = 0;
    [b, a] = butter(4, band / (fs/2), 'bandpass');
    env = zeros(size(X,1), 1);
    for c = 1:size(X,2)
        xc = filtfilt(b, a, X(:,c) - median(X(:,c)));
        sc = 1.4826 * median(abs(xc - median(xc)));
        if sc > 0, env = env + abs(xc) / sc; end
    end
    env = movmean(env, max(1, round(smooth_s * fs)));
end

function T = read_cols(file, wanted)
    o = detectImportOptions(file, 'Delimiter', ',');
    present = intersect(wanted, o.VariableNames, 'stable');
    o.SelectedVariableNames = present;
    for k = 1:numel(present), o = setvartype(o, present{k}, 'double'); end
    T = readtable(file, o);
end

function h = read_header(file)
    fid = fopen(file, 'r'); line = fgetl(fid); fclose(fid);
    h = string(strsplit(strtrim(line), ','));
end

function v = pct(x, p)
    x = sort(x(~isnan(x)));
    if isempty(x), v = NaN; return; end
    k = min(numel(x), max(1, round(p/100*numel(x))));  v = x(k);
end
