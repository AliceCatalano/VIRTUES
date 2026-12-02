%% claude_wood_sync_03_accel_vs_audio_xcorr.m
% =========================================================================
% PHYSICAL check of NIDAQ vs AUDIO-mixer alignment for ONE trial.
%
% WHY
%   Scripts 01/02 only compare clocks. Here we use the signals themselves:
%   a collision/tap shakes the instruments, and it shows up both in the
%   NIDAQ accelerometer channels (ai9..ai14) and in the mixer channels
%   (ch11..ch18). If the two time axes are right, the bursts line up.
%   The lag that maximises the cross-correlation IS the real misalignment.
%
% HOW
%   1. Build time axes exactly like convert2mat.m does:
%        NIDAQ : pc_time
%        audio : pc_time + MEDIAN(recording_time - pc_time)   ("c2m")
%      and an alternative audio axis using the 1st percentile instead of
%      the median ("min-latency"), see claude_wood_sync_README.md.
%   2. For each stream: band-pass every channel (BAND_HZ), take |x|,
%      normalise each channel by its robust std, SUM all channels, smooth.
%      -> one "vibration envelope" per stream. Summing all channels means
%      we do NOT need to know which mixer channel is which axis/side.
%   3. Put both envelopes on the same time grid and cross-correlate in
%      sliding windows (WIN_S long, every STEP_S).
%   4. Report the lag per window, the median lag and the trend (drift).
%
% SIGN CONVENTION
%   lag > 0  : the same physical event is stamped LATER in NIDAQ than in audio
%   lag < 0  : the event is stamped LATER in audio than in NIDAQ
%   Using the c2m audio axis: lag ~ 0 means convert2mat.m output is aligned.
%
% ASSUMPTION (check it in Fig 2!): the mixer channels carry the same
%   mechanical events as the NIDAQ accelerometers. If peak correlations are
%   low (< MIN_CORR) the lag estimates are not trustworthy -> pick a trial
%   with more collisions (Test trials) or change BAND_HZ.
%
% Needs the Signal Processing Toolbox (butter, filtfilt, xcorr).
% =========================================================================
clear; clc; close all;

TRIAL_FOLDER = '/home/acatalano/VIRTUES/recordings/subject_s20N/Test3';

BAND_HZ      = [80 1000];   % same band as Accel_NidaqAudio_plot.m
FS           = 3000;        % both streams are nominally 3000 Hz
ENV_SMOOTH_S = 0.005;       % envelope smoothing (5 ms)
WIN_S        = 20;          % cross-correlation window
STEP_S       = 10;          % window step
MAX_LAG_S    = 1.0;         % search range for the lag
MIN_CORR     = 0.3;         % windows below this peak correlation are ignored

%% 1) load ------------------------------------------------------------------
fprintf('Loading %s ...\n', TRIAL_FOLDER);
acc_ch = {'ai9','ai10','ai11','ai12','ai13','ai14'};
A = read_cols(fullfile(TRIAL_FOLDER, 'accel.csv'), [{'pc_time'}, acc_ch]);
hdr = read_header(fullfile(TRIAL_FOLDER, 'audio.csv'));
aud_ch = cellstr(hdr(startsWith(hdr, 'ch')));
U = read_cols(fullfile(TRIAL_FOLDER, 'audio.csv'), [{'pc_time','recording_time'}, aud_ch]);
fprintf('  NIDAQ %d samples, channels %s\n', height(A), strjoin(acc_ch, ','));
fprintf('  audio %d samples, channels %s\n', height(U), strjoin(aud_ch, ','));

%% 2) time axes -------------------------------------------------------------
t_acc = A.pc_time;
d     = U.recording_time - U.pc_time;
off_med = median(d);            % what convert2mat.m uses
off_p1  = pct(d, 1);            % minimum-latency estimate
t_aud_c2m = U.pc_time + off_med;
t_aud_min = U.pc_time + off_p1;
fprintf('  audio offset: median %.4f s, p1 %.4f s  (difference %.2f ms)\n', off_med, off_p1, (off_med-off_p1)*1e3);

%% 3) vibration envelopes ---------------------------------------------------
env_acc = band_envelope(A{:, acc_ch}, FS, BAND_HZ, ENV_SMOOTH_S);
env_aud = band_envelope(U{:, aud_ch}, FS, BAND_HZ, ENV_SMOOTH_S);

% common grid (NIDAQ timeline at 3000 Hz)
[t_acc_u, ia] = unique(t_acc);   env_acc_u = env_acc(ia);   % unique() also sorts
[t_c2m_u, ic] = unique(t_aud_c2m); env_aud_u = env_aud(ic);
t0 = max(t_acc_u(1), t_c2m_u(1));  t1 = min(t_acc_u(end), t_c2m_u(end));
if t1 - t0 < WIN_S, error('Streams overlap only %.1f s - too short.', t1 - t0); end
tg = (t0 : 1/FS : t1)';
x = interp1(t_acc_u, env_acc_u, tg, 'linear', 0);
y = interp1(t_c2m_u, env_aud_u, tg, 'linear', 0);

%% 4) sliding cross-correlation --------------------------------------------
maxlag = round(MAX_LAG_S * FS);
wlen = round(WIN_S * FS);  wstep = round(STEP_S * FS);
starts = 1 : wstep : numel(tg) - wlen + 1;
lag_s = nan(numel(starts),1); pk = nan(numel(starts),1); tw = nan(numel(starts),1);
for k = 1:numel(starts)
    idx = starts(k) : starts(k) + wlen - 1;
    xs = x(idx) - mean(x(idx));  ys = y(idx) - mean(y(idx));
    if std(xs) == 0 || std(ys) == 0, continue; end
    [c, lags] = xcorr(xs, ys, maxlag, 'coeff');
    [pk(k), j] = max(c);
    lag_s(k) = sub_sample_peak(c, j) + lags(j);   % in samples
    lag_s(k) = lag_s(k) / FS;
    tw(k) = mean(tg(idx)) - tg(1);
end
good = pk >= MIN_CORR;

%% 5) report ---------------------------------------------------------------
fprintf('\n%d windows, %d with peak correlation >= %.2f\n', numel(starts), sum(good), MIN_CORR);
if any(good)
    med_lag = median(lag_s(good));
    fprintf('\nUsing convert2mat.m time axes:\n');
    fprintf('  median lag NIDAQ vs audio : %+.2f ms   (IQR %.2f ms)\n', med_lag*1e3, iqr_(lag_s(good))*1e3);
    fprintf('  -> lag > 0: events appear %.2f ms LATER in NIDAQ than in audio\n', med_lag*1e3);
    fprintf('Using the min-latency audio axis instead (shift %.2f ms):\n', (off_med-off_p1)*1e3);
    fprintf('  median lag                : %+.2f ms\n', (med_lag - (off_med-off_p1))*1e3);
    if sum(good) >= 3
        p = polyfit(tw(good), lag_s(good), 1);
        fprintf('  lag trend over the trial  : %+.3f ms per minute (drift)\n', p(1)*60e3);
    end
    fprintf('\nInterpretation: |lag| of a few ms = aligned at sample level for collision work.\n');
    fprintf('Tens or hundreds of ms = the streams are NOT aligned the way convert2mat.m builds them.\n');
else
    fprintf('No window passed the correlation threshold: the signals do not share enough events,\n');
    fprintf('so this trial cannot verify alignment. Try a trial with collisions.\n');
end

%% 6) figures --------------------------------------------------------------
figure('Name', 'claude_wood 03: lag', 'Color', 'w', 'Position', [50 400 1000 500]);
subplot(2,1,1);
plot(tw(good), lag_s(good)*1e3, 'o-', tw(~good), lag_s(~good)*1e3, 'x', 'Color', [.6 .6 .6]); grid on;
ylabel('lag (ms)'); legend('reliable', 'low correlation', 'Location', 'best');
title('NIDAQ vs audio lag per window (convert2mat.m time axes); + = later in NIDAQ');
subplot(2,1,2);
plot(tw, pk, 'o-'); yline(MIN_CORR, 'r--'); grid on; ylim([0 1]);
xlabel('time in trial (s)'); ylabel('peak corr');

% zoom on the strongest NIDAQ burst
[~, imax] = max(x);
zi = max(1, imax - round(0.3*FS)) : min(numel(tg), imax + round(0.3*FS));
figure('Name', 'claude_wood 03: strongest event', 'Color', 'w', 'Position', [50 50 1000 350]);
plot((tg(zi)-tg(imax))*1e3, x(zi)/max(x(zi)), 'k', 'LineWidth', 1.2); hold on;
plot((tg(zi)-tg(imax))*1e3, y(zi)/max(y(zi)), 'r');
if any(good)
    y_shift = interp1(tg, y, tg - median(lag_s(good)), 'linear', 0);
    plot((tg(zi)-tg(imax))*1e3, y_shift(zi)/max(y_shift(zi)), 'b--');
    legend('NIDAQ', 'audio (convert2mat axis)', 'audio shifted by median lag');
else
    legend('NIDAQ', 'audio (convert2mat axis)');
end
grid on; xlabel('ms around the strongest NIDAQ vibration'); ylabel('normalised envelope');
title('Same physical event in both streams: do the peaks coincide?');

%% ------------------------------------------------------------------------
function env = band_envelope(X, fs, band, smooth_s)
% band-pass each column, rectify, normalise by robust std, sum, smooth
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

function off = sub_sample_peak(c, j)
% parabolic interpolation around the peak -> fraction of a sample
    off = 0;
    if j > 1 && j < numel(c)
        den = c(j-1) - 2*c(j) + c(j+1);
        if den ~= 0, off = 0.5 * (c(j-1) - c(j+1)) / den; end
    end
end

function T = read_cols(file, wanted)
    o = detectImportOptions(file, 'Delimiter', ',');
    present = intersect(wanted, o.VariableNames, 'stable');
    missing = setdiff(wanted, present);
    if ~isempty(missing), error('%s is missing columns: %s', file, strjoin(missing, ',')); end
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

function v = iqr_(x)
    v = pct(x, 75) - pct(x, 25);
end
