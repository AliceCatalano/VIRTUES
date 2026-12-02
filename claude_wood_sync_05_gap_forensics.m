%% claude_wood_sync_05_gap_forensics.m
% =========================================================================
% What are the ~2 s holes in the NIDAQ and audio data?  (ONE trial)
%
% THE PROBLEM
%   In the first scan almost every trial had a jump of ~1-4 s in BOTH the
%   NIDAQ and the audio timestamps, of nearly the same length in the same
%   trial. There are two possible explanations, and they need OPPOSITE
%   corrections:
%
%   (A) DATA LOST in the recorder. unified_recorder_node.py subscribes to
%       /accel_data and /audio_data with a queue of 3000 messages = 1 s of
%       data at 3000 msg/s. If the recorder freezes for longer than 1 s
%       (CPU busy, Python, launching processes...), the oldest messages are
%       thrown away. Timestamps of what survives are CORRECT.
%       -> correction: none for time; the hole must be treated as missing.
%       Evidence: arrival times of ALL streams (also eye, GSR) pause at the
%       same moment; NIDAQ batches with fewer than 300 rows; the NIDAQ-vs-
%       audio lag is the SAME before and after the hole.
%
%   (B) TIMESTAMP JUMP in the NIDAQ node. accelerometer_node.py stamps each
%       batch with time.time() when the read RETURNS. If the read loop is
%       late once, the unread samples pile up in the DAQ buffer and every
%       later batch is stamped "now" although it was sampled earlier.
%       No data lost, but everything after the jump is stamped too LATE.
%       -> correction: rebuild NIDAQ time from the sample count (3000 Hz).
%       Evidence: all batches complete (300 rows); NIDAQ-vs-audio lag
%       CHANGES by the size of the jump across the hole.
%
%   Script 03 found NIDAQ 199 ms late vs audio in s20N/Test3 with a 203 ms
%   NIDAQ jump: that looks like (B) for that one jump. This script checks
%   every hole of a trial.
%
% WHAT IT SHOWS
%   Printed: every gap > GAP_S in NIDAQ and audio, with time relative to
%            START, length, whether batches around it are complete, and the
%            NIDAQ-audio lag BEFORE and AFTER it -> verdict (A) or (B).
%   Fig 1:   arrival delay (recording_time - source time) of all streams vs
%            time, gaps shaded. A recorder freeze = all streams spike together.
%   Fig 2:   NIDAQ-audio lag in short windows vs time, gaps shaded.
%
% Assumes audio timestamps are continuous across the NIDAQ gap (they come
% from the sound card ADC clock, so a recorder freeze does not shift them).
% If audio has a gap at the same moment, the lag "after" is still valid as
% long as audio timestamps themselves are correct (case A for audio).
% =========================================================================
clear; clc; close all;

TRIAL_FOLDER = '/home/acatalano/VIRTUES/recordings/subject_s20N/Test3';

FS        = 3000;
GAP_S     = 0.05;       % steps longer than this are listed as gaps
BAND_HZ   = [80 1000];
WIN_S     = 4;          % short windows so the lag can be located in time
STEP_S    = 1;
MAX_LAG_S = 0.6;
MIN_CORR  = 0.3;

%% load ----------------------------------------------------------------------
fprintf('Loading %s ...\n', TRIAL_FOLDER);
acc_ch = {'ai9','ai10','ai11','ai12','ai13','ai14'};
A = read_cols(fullfile(TRIAL_FOLDER, 'accel.csv'), [{'pc_time','recording_time'}, acc_ch]);
hdr = read_header(fullfile(TRIAL_FOLDER, 'audio.csv'));
aud_ch = cellstr(hdr(startsWith(hdr, 'ch')));
U = read_cols(fullfile(TRIAL_FOLDER, 'audio.csv'), [{'pc_time','recording_time'}, aud_ch]);
E = []; G = [];
if isfile(fullfile(TRIAL_FOLDER, 'eye.csv'))
    E = read_cols(fullfile(TRIAL_FOLDER, 'eye.csv'), {'timestamp_unix_seconds','recording_time'});
end
if isfile(fullfile(TRIAL_FOLDER, 'gsr.csv'))
    G = read_cols(fullfile(TRIAL_FOLDER, 'gsr.csv'), {'pc_time','recording_time'});
    G(1:min(5,height(G)), :) = [];                       % Shimmer start-up rows
end
R = claude_wood_sync_analyze_trial(TRIAL_FOLDER);         % for events / offsets
t_ref = R.t_start_event;  if isnan(t_ref), t_ref = A.pc_time(1); end

% time axes in PC time
t_acc = A.pc_time;
d_aud = U.recording_time - U.pc_time;  t_aud = U.pc_time + pct(d_aud, 1);

%% list the gaps --------------------------------------------------------------
acc_gaps = find_gaps(t_acc, GAP_S);
aud_gaps = find_gaps(t_aud, GAP_S);

% batch boundaries of NIDAQ (inside a batch the step is exactly 1/3000)
dev = diff(t_acc) - 1/FS;  bnd_idx = find(abs(dev) > 1e-6);   % row i = last row of a batch

%% sliding lag NIDAQ vs audio ---------------------------------------------------
env_acc = band_envelope(A{:, acc_ch}, FS, BAND_HZ, 0.005);
env_aud = band_envelope(U{:, aud_ch}, FS, BAND_HZ, 0.005);
[ta, ia] = unique(t_acc);  [tu, iu] = unique(t_aud);
tg = (max(ta(1), tu(1)) : 1/FS : min(ta(end), tu(end)))';
% interp1 across a gap would draw a straight line; set gap regions to 0
x = interp1(ta, env_acc(ia), tg, 'linear', 0);  x = blank_gaps(x, tg, t_acc, acc_gaps);
y = interp1(tu, env_aud(iu), tg, 'linear', 0);  y = blank_gaps(y, tg, t_aud, aud_gaps);
[tw, lag, pk] = sliding_lag(x, y, tg, FS, WIN_S, STEP_S, MAX_LAG_S);
good = pk >= MIN_CORR;
tw_abs = tw + tg(1);   % window centres in unix time (tw is relative to tg(1))

%% report --------------------------------------------------------------------
fprintf('\nNIDAQ gaps > %.0f ms: %d   |   audio gaps > %.0f ms: %d\n', GAP_S*1e3, numel(acc_gaps), GAP_S*1e3, numel(aud_gaps));
fprintf('\n%-6s %9s %9s %10s %18s %10s %10s  %s\n', 'stream', 't-START', 'length', 'samples', 'batches 300 rows?', 'lag before', 'lag after', 'verdict');
for k = 1:numel(acc_gaps)
    i = acc_gaps(k);  g0 = t_acc(i);  len = t_acc(i+1) - t_acc(i);
    % batches just before and after the gap: rows between boundaries
    b_before = bnd_idx(bnd_idx < i);  b_after = bnd_idx(bnd_idx > i);
    complete = 'n/a';
    if numel(b_before) >= 1 && numel(b_after) >= 1
        n_before = i - b_before(end);               % rows of the batch ending at the gap
        n_after  = b_after(1) - i;                  % rows of the batch starting after it
        if n_before == 300 && n_after == 300, complete = 'yes';
        else, complete = sprintf('no (%d,%d)', n_before, n_after); end
    end
    % only windows that lie completely before / completely after the gap
    lb = median(lag(good & tw_abs + WIN_S/2 < g0), 'omitnan');
    la = median(lag(good & tw_abs - WIN_S/2 > g0 + len), 'omitnan');
    v = verdict_ab(lb, la, len);
    fprintf('%-6s %+9.2f %8.3fs %10d %18s %+9.1fms %+9.1fms  %s\n', 'NIDAQ', g0 - t_ref, len, round(len*FS), complete, lb*1e3, la*1e3, v);
end
for k = 1:numel(aud_gaps)
    i = aud_gaps(k);  g0 = t_aud(i);  len = t_aud(i+1) - t_aud(i);
    lb = median(lag(good & tw_abs + WIN_S/2 < g0), 'omitnan');
    la = median(lag(good & tw_abs - WIN_S/2 > g0 + len), 'omitnan');
    fprintf('%-6s %+9.2f %8.3fs %10d %18s %+9.1fms %+9.1fms\n', 'audio', g0 - t_ref, len, round(len*FS), '-', lb*1e3, la*1e3);
end
fprintf('\nlag > 0 = NIDAQ stamped later than audio.  (A) = data lost, timestamps fine.\n');
fprintf('(B) = no data lost, NIDAQ timestamps after the gap are too late by the lag change.\n');
if any(good)
    fprintf('Overall: lag at start of trial %+.1f ms, at end %+.1f ms\n', ...
        median(lag(find(good, 5, 'first')))*1e3, median(lag(find(good, 5, 'last')))*1e3);
end

%% figures -----------------------------------------------------------------
figure('Name', 'claude_wood 05: arrival delays', 'Color', 'w', 'Position', [50 450 1300 450]); hold on;
plot(t_acc(1:30:end) - t_ref, (A.recording_time(1:30:end) - t_acc(1:30:end)), '.', 'MarkerSize', 3);
plot(t_aud(1:30:end) - t_ref, (U.recording_time(1:30:end) - t_aud(1:30:end)), '.', 'MarkerSize', 3);
leg = {'NIDAQ', 'audio'};
if ~isempty(E)
    d_e = E.recording_time - E.timestamp_unix_seconds;  te = E.timestamp_unix_seconds + pct(d_e, 1);
    plot(te - t_ref, d_e - pct(d_e, 1), '.', 'MarkerSize', 3);  leg{end+1} = 'eye';
end
if ~isempty(G)
    plot(G.pc_time - t_ref, G.recording_time - G.pc_time, 'o', 'MarkerSize', 3);  leg{end+1} = 'GSR';
end
shade_gaps(t_acc, acc_gaps, t_ref, [1 .8 .8]);  shade_gaps(t_aud, aud_gaps, t_ref, [.8 .8 1]);
xline(0, 'k-', 'START');  if ~isnan(R.t_end_event), xline(R.t_end_event - t_ref, 'k-', 'END'); end
grid on; legend(leg, 'Location', 'best'); xlabel('time relative to START (s)'); ylabel('arrival delay (s)');
title({'How late each sample ARRIVED at the recorder (offset removed)', ...
       'all streams spiking together = recorder/PC froze; red = NIDAQ gaps, blue = audio gaps'});

figure('Name', 'claude_wood 05: lag vs time', 'Color', 'w', 'Position', [50 50 1300 350]); hold on;
plot(tw(good) + tg(1) - t_ref, lag(good)*1e3, 'o-');
plot(tw(~good) + tg(1) - t_ref, lag(~good)*1e3, 'x', 'Color', [.6 .6 .6]);
shade_gaps(t_acc, acc_gaps, t_ref, [1 .8 .8]);
grid on; xlabel('time relative to START (s)'); ylabel('lag (ms)');
title('NIDAQ vs audio lag in 4 s windows (+ = NIDAQ later). A step at a gap = timestamp jump (B)');

%% ------------------------------------------------------------------------
function v = verdict_ab(lb, la, len)
    if isnan(lb) || isnan(la), v = 'undecided (no reliable lag on one side)'; return; end
    change = la - lb;
    if abs(change) < 0.2 * len,          v = 'A: data lost, timestamps OK';
    elseif abs(change - len) < 0.2*len,  v = 'B: no loss, NIDAQ late afterwards';
    else,                                v = sprintf('mixed (lag change %.0f ms)', change*1e3);
    end
end

function g = find_gaps(t, gap_s)
    g = find(diff(t) > gap_s);
end

function z = blank_gaps(z, tg, t, gaps)
    for k = 1:numel(gaps)
        z(tg > t(gaps(k)) & tg < t(gaps(k)+1)) = 0;
    end
end

function shade_gaps(t, gaps, t_ref, col)
    yl = ylim;
    for k = 1:numel(gaps)
        patch([t(gaps(k)) t(gaps(k)+1) t(gaps(k)+1) t(gaps(k))] - t_ref, [yl(1) yl(1) yl(2) yl(2)], col, ...
            'EdgeColor', 'none', 'FaceAlpha', 0.5, 'HandleVisibility', 'off');
    end
    ylim(yl);
end

function [tw, lag, pk] = sliding_lag(x, y, tg, fs, win_s, step_s, maxlag_s)
    wlen = round(win_s*fs);  wstep = round(step_s*fs);  maxlag = round(maxlag_s*fs);
    st = 1 : wstep : numel(tg) - wlen + 1;
    tw = nan(numel(st),1); lag = tw; pk = tw;
    for k = 1:numel(st)
        idx = st(k) : st(k) + wlen - 1;
        xs = x(idx) - mean(x(idx));  ys = y(idx) - mean(y(idx));
        tw(k) = mean(tg(idx)) - tg(1);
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
    x = sort(x(~isnan(x)));  k = min(numel(x), max(1, round(p/100*numel(x))));  v = x(k);
end
