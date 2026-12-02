%% claude_wood_sync_01_inspect_trial.m
% =========================================================================
% Detailed synchronisation check of ONE trial folder (raw ROS2 CSVs).
%
% WHAT IT DOES
%   1. Calls claude_wood_sync_analyze_trial.m on the folder below.
%   2. Prints a plain-language report per stream with a verdict.
%   3. Draws 4 figures:
%        Fig 1  Timeline  - where each stream starts/ends in TRUE PC time,
%                           with events (solid = when sent, dashed = when
%                           received, i.e. where convert2mat.m puts them)
%        Fig 2  arrival - source time (d) per stream. Its lower edge is the
%                           clock offset; a sloped lower edge = clock drift.
%        Fig 3  NIDAQ timestamps vs an ideal 3000 Hz clock
%                           (flat = perfect, steps = lost samples)
%        Fig 4  GSR: how late pc_time is vs the Shimmer hardware clock
%
% WHAT IT DOES NOT DO
%   - It never writes to the recordings folder and never changes old code.
%   - It does not prove alignment with a physical signal; that is what
%     claude_wood_sync_03_accel_vs_audio_xcorr.m is for.
%
% HOW TO RUN
%   Set TRIAL_FOLDER below, then run this script (F5).
%   Good first choices: a Test trial (has spacebar events) of an old
%   subject, and a trial of subject_Rachael (Nov 2026).
%
% See claude_wood_sync_README.md for the reasoning and assumptions.
% =========================================================================
clear; clc; close all;

TRIAL_FOLDER = '/home/acatalano/VIRTUES/recordings/subject_s20N/Test3';
% TRIAL_FOLDER = '/home/acatalano/VIRTUES/recordings/subject_Rachael/Test1';

% Tolerances used ONLY for the verdict text (change them if you disagree).
TOL.eye_s        = 0.050;  % eye vs PC offset that we still call "synchronised"
TOL.event_s      = 0.050;  % event arrival delay we still call acceptable
TOL.audio_ms     = 5;      % audio placement bias acceptable for collision timing
TOL.accel_lost   = 0;      % lost NIDAQ samples allowed
TOL.gsr_p99_ms   = 150;    % GSR timing jitter (10 Hz signal -> 100 ms period)

fprintf('Analysing %s\n(reading CSVs, large files take a while...)\n\n', TRIAL_FOLDER);
opts.keep_timeseries = true;
[R, TS] = claude_wood_sync_analyze_trial(TRIAL_FOLDER, opts);

if ~isnan(R.t_first_any)
    fprintf('Recorded on: %s\n', string(datetime(R.t_first_any, 'ConvertFrom', 'posixtime', 'TimeZone', 'local')));
end

%% ------------------------------------------------------------------------
%  REPORT
%  ------------------------------------------------------------------------
line_ = repmat('-', 1, 75);

fprintf('\n%s\nEVENTS (events.csv)\n%s\n', line_, line_);
if R.events_n == 0
    fprintf('  no events.csv -> trial window unknown, coverage cannot be checked\n');
else
    fprintf('  %d events: %s\n', R.events_n, R.events_list);
    fprintf('  (number in brackets = recording_time - time written inside the event)\n');
    fprintf('  START event delay : %+.3f s\n', R.events_start_delay_s);
    fprintf('  END   event delay : %+.3f s\n', R.events_end_delay_s);
    if R.events_n_spacebar > 0
        fprintf('  spacebar delay    : %+.4f s (median of %d)\n', R.events_spacebar_delay_med_s, R.events_n_spacebar);
    end
    worst = max(abs([R.events_start_delay_s, R.events_end_delay_s]), [], 'omitnan');
    verdict(worst <= TOL.event_s, ...
        sprintf('convert2mat.m (uses recording_time) places START/END events up to %.3f s LATE', worst));
    if isnan(R.t_end_event), fprintf('  WARNING: no END event in this file.\n'); end
end

fprintf('\n%s\nNIDAQ accel/force (accel.csv, time = pc_time)\n%s\n', line_, line_);
if isnan(R.accel_n)
    fprintf('  no accel.csv\n');
else
    fprintf('  samples %d over %.3f s  -> effective rate %.3f Hz (nominal 3000)\n', R.accel_n, R.accel_span_s, R.accel_fs_eff);
    fprintf('  time span minus (N-1)/3000 = %+.4f s  -> ~%d samples missing\n', R.accel_excess_s, R.accel_est_lost_samples);
    fprintf('  backward/zero time steps   : %d\n', R.accel_n_backward);
    fprintf('  largest time step          : %.2f ms (nominal 0.333 ms)\n', R.accel_max_step_ms);
    fprintf('  batch-boundary deviation   : p1 %+.2f / median %+.2f / p99 %+.2f ms\n', R.accel_bnd_dev_p1_ms, R.accel_bnd_dev_med_ms, R.accel_bnd_dev_p99_ms);
    fprintf('     (0 = perfect; this is the jitter of time.time() at each 100 ms read)\n');
    fprintf('  residual vs ideal clock    : range %.2f ms over the trial\n', R.accel_resid_range_ms);
    fprintf('  recorder latency           : min %.1f / median %.1f / p99 %.1f ms\n', R.accel_lat_min_ms, R.accel_lat_med_ms, R.accel_lat_p99_ms);
    if R.accel_lat_min_ms < 0
        fprintf('  !! negative latency: recording_time < pc_time -> PC clock was stepped during the recording?\n');
    end
    verdict(R.accel_est_lost_samples <= TOL.accel_lost && R.accel_n_backward == 0, ...
        'NIDAQ timestamps are continuous (no lost samples, monotonic)');
end

fprintf('\n%s\nAUDIO mixer (audio.csv, time = pc_time + correction)\n%s\n', line_, line_);
if isnan(R.audio_n)
    fprintf('  no audio.csv\n');
else
    fprintf('  channels: %s\n', R.audio_channels);
    fprintf('  samples %d over %.3f s  -> effective rate %.3f Hz (nominal 3000)\n', R.audio_n, R.audio_span_s, R.audio_fs_eff);
    fprintf('  ~%d samples missing, %d gaps, %d backward steps, largest step %.2f ms\n', ...
        R.audio_est_lost_samples, R.audio_n_gaps, R.audio_n_backward, R.audio_max_step_ms);
    fprintf('  audio pc_time is AHEAD of unix time by %.1f s (= %.2f h)\n', R.audio_pc_minus_unix_s, R.audio_pc_minus_unix_s/3600);
    fprintf('     -> consistent with "seconds since PC boot"; not a real unix time\n');
    fprintf('  convert2mat.m corrects with the MEDIAN offset; that puts audio\n');
    fprintf('  at least %.2f ms LATER than the minimum-latency estimate\n', R.audio_c2m_bias_ms);
    fprintf('  latency spread (p99-p1)    : %.1f ms\n', R.audio_lat_spread_p99_ms);
    fprintf('  drift audio clock vs PC    : %.1f ppm\n', R.audio_drift_ppm);
    verdict(R.audio_c2m_bias_ms <= TOL.audio_ms && R.audio_n_backward == 0 && R.audio_est_lost_samples <= 0, ...
        'audio placement within tolerance (verify physically with script 03)');
end

fprintf('\n%s\nGSR Shimmer (gsr.csv, time = pc_time = Bluetooth arrival)\n%s\n', line_, line_);
if isnan(R.gsr_n)
    fprintf('  no gsr.csv\n');
else
    fprintf('  samples %d over %.1f s, hardware rate %.4f Hz\n', R.gsr_n, R.gsr_span_s, R.gsr_fs_hw);
    fprintf('  dropped packets (hw timestamp gaps): %d,  hw backward steps: %d\n', R.gsr_n_dropped, R.gsr_n_hw_backward);
    fprintf('  Shimmer clock vs PC clock drift    : %.1f ppm\n', R.gsr_clock_drift_ppm);
    fprintf('  pc_time lateness vs hw clock       : median %.1f / p99 %.1f / max %.1f ms\n', ...
        R.gsr_pc_jitter_med_ms, R.gsr_pc_jitter_p99_ms, R.gsr_pc_jitter_max_ms);
    fprintf('  fraction of packets arriving in bursts: %.1f %%\n', 100*R.gsr_frac_burst);
    verdict(R.gsr_pc_jitter_p99_ms <= TOL.gsr_p99_ms && R.gsr_n_dropped == 0, ...
        'GSR timing error from Bluetooth jitter is within tolerance');
end

fprintf('\n%s\nEYE Neon (eye.csv, time = timestamp_unix_seconds = PHONE clock)\n%s\n', line_, line_);
if isnan(R.eye_n)
    fprintf('  no eye.csv\n');
else
    fprintf('  samples %d over %.1f s, rate %.1f Hz, %d gaps (max %.3f s), %d backward\n', ...
        R.eye_n, R.eye_span_s, R.eye_fs_eff, R.eye_n_gaps, R.eye_max_gap_s, R.eye_n_backward);
    fprintf('  recording_time - phone_time : p1 %+.3f s, median %+.3f s\n', R.eye_offset_p1_s, R.eye_offset_med_s);
    fprintf('  latency spread (p99-p1)     : %.1f ms\n', R.eye_lat_spread_p99_ms);
    fprintf('  drift phone vs PC clock     : %.1f ppm\n', R.eye_drift_ppm);
    if R.eye_misplacement_s > 0, w = 'LATER'; else, w = 'EARLIER'; end
    fprintf('  => convert2mat.m puts eye data %.3f s %s than it really happened\n', abs(R.eye_misplacement_s), w);
    verdict(abs(R.eye_misplacement_s) <= TOL.eye_s, 'eye stream aligned with the PC streams');
end

fprintf('\n%s\nCOVERAGE of the trial window (true PC time; + start = starts late)\n%s\n', line_, line_);
for st = {'accel','audio','gsr','eye'}
    fprintf('  %-6s start-START %+8.3f s    end-END %+8.3f s\n', st{1}, ...
        R.([st{1} '_start_minus_event_s']), R.([st{1} '_end_minus_event_s']));
end

%% ------------------------------------------------------------------------
%  FIGURES
%  ------------------------------------------------------------------------
t_ref = R.t_start_event;
if isnan(t_ref), t_ref = R.t_first_any; end
streams = {'accel','audio','gsr','eye'};
cols    = lines(4);

% Fig 1 - timeline ---------------------------------------------------------
figure('Name', 'claude_wood 1: timeline', 'Color', 'w', 'Position', [50 500 1100 350]); hold on;
for i = 1:4
    t_a = R.([streams{i} '_first_t']);  t_b = R.([streams{i} '_last_t']);
    if ~isnan(t_a)
        plot([t_a t_b] - t_ref, [i i], '-', 'LineWidth', 10, 'Color', cols(i,:));
    end
end
if isfield(TS, 'events')
    for k = 1:numel(TS.events.label)
        if ~isnan(TS.events.t_emb(k))
            xline(TS.events.t_emb(k) - t_ref, '-',  TS.events.label(k), 'Color', [0 .5 0], 'Interpreter', 'none');
        end
        xline(TS.events.t_arr(k) - t_ref, '--', 'Color', [.8 0 0]);
    end
end
set(gca, 'YTick', 1:4, 'YTickLabel', streams); ylim([0.3 4.7]); grid on;
xlabel('time relative to START event (s), true PC time');
title({'Coverage of each stream', 'green solid = event sent (true), red dashed = event received (used by convert2mat.m)'});

% Fig 2 - arrival minus source --------------------------------------------
figure('Name', 'claude_wood 2: arrival - source', 'Color', 'w', 'Position', [50 50 1100 800]);
for i = 1:4
    subplot(4,1,i);
    if isfield(TS, streams{i}) && isfield(TS.(streams{i}), 'd')
        plot(TS.(streams{i}).t_pc - t_ref, TS.(streams{i}).d * 1e3, '.', 'MarkerSize', 2, 'Color', cols(i,:));
        ylabel('ms'); grid on;
    end
    switch streams{i}
        case 'audio', title('audio: latency ABOVE the minimum (offset removed); median of this = convert2mat bias');
        case 'eye',   title('eye: recording\_time - phone time.  Lower edge = clock offset PC-phone');
        otherwise,    title([streams{i} ': recording\_time - pc\_time (= transport latency, same clock)']);
    end
end
xlabel('time relative to START event (s)');

% Fig 3 - NIDAQ residual ----------------------------------------------------
if isfield(TS, 'accel')
    figure('Name', 'claude_wood 3: NIDAQ clock', 'Color', 'w', 'Position', [1200 500 700 600]);
    subplot(2,1,1);
    plot(TS.accel.t_pc - t_ref, TS.accel.resid * 1e3, 'k.', 'MarkerSize', 2); grid on;
    ylabel('ms'); xlabel('time (s)');
    title({'pc\_time minus ideal 3000 Hz clock', 'flat = perfect, slope = clock drift, step up = lost samples'});
    subplot(2,1,2);
    histogram(TS.accel.bnd_dev * 1e3, 100); grid on;
    xlabel('deviation from 1/3000 s at batch boundaries (ms)'); ylabel('count');
    title('timing jitter of each 300-sample batch');
end

% Fig 4 - GSR jitter --------------------------------------------------------
if isfield(TS, 'gsr')
    figure('Name', 'claude_wood 4: GSR clock', 'Color', 'w', 'Position', [1200 50 700 400]);
    plot(TS.gsr.t_pc - t_ref, TS.gsr.jitter * 1e3, '.-'); grid on;
    xlabel('time (s)'); ylabel('ms');
    title({'GSR pc\_time minus Shimmer hardware clock (drift removed)', 'this is the timing error of using pc\_time'});
end

%% ------------------------------------------------------------------------
function verdict(ok, txt)
    if ok
        fprintf('  [OK]      %s\n', txt);
    else
        fprintf('  [PROBLEM] NOT OK: %s\n', txt);
    end
end
