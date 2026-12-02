%% claude_tssv_dt_demo.m
% TSSV of ONE trial computed exactly as in Perf_extract_force_vibration_features.m (lines 168-199),
% shown with and without the final "* dt". Read-only: nothing is saved except the figure.
%   with dt    : sum(a^2) * dt  = integral of a^2 over time   -> m^2/s^3, does not depend on the sampling rate
%   without dt : sum(a^2)       = sum over samples             -> m^2/s^4, grows with the number of samples per second
% Change the three lines below to pick another trial.

SUBJ = 'subject_s14N';  PHASE = 'level_L4';  ACQ = 'rep_05';

cfg = config();
d   = fullfile(cfg.data_root, SUBJ, PHASE, ACQ);
[t_start, t_end] = safe_trial_window(fullfile(d, 'events.mat'));
L   = load(fullfile(d, 'accel.mat'), 'ACCEL');
t   = L.ACCEL.time_rel(:);  fs = L.ACCEL.fs_nominal;  dt = 1 / fs;

% same steps as the core
bias_mask = t >= (t_start - 1.0) & t < t_start;
raw_ms2   = (L.ACCEL.data - mean(L.ACCEL.data(bias_mask, :), 1, 'omitnan')) * cfg.accel_sensitivity_ms2_per_V;
in        = t >= t_start & t <= t_end;
[b, a]    = butter(4, [80 1000] / (fs/2), 'bandpass');
seg       = filtfilt(b, a, double(raw_ms2(in, 1:6)));
AL = sqrt(sum(seg(:, 1:3).^2, 2));   AR = sqrt(sum(seg(:, 4:6).^2, 2));     % per-side magnitude
thr = cfg.tssv_noise_threshold_ms2;  AL(AL < thr) = 0;  AR(AR < thr) = 0;   % noise floor

sq          = AL.^2 + AR.^2;                    % m^2/s^4, one value per sample
tssv_no_dt  = sum(sq);                          % without dt
tssv_dt     = sum(sq) * dt;                     % with dt  (= the value in force_vibration_features.mat)

fprintf('%s %s %s: %.1f s, %d samples at %d Hz, dt = %.6f s\n', SUBJ, PHASE, ACQ, t_end - t_start, sum(in), fs, dt);
fprintf('TSSV without dt : %12.2f  m^2/s^4  (sum over samples)\n', tssv_no_dt);
fprintf('TSSV with dt    : %12.4f  m^2/s^3  (sum x dt = integral over time)\n', tssv_dt);
fprintf('ratio           : %12.0f  = fs: the two differ only by the constant 1/fs\n', tssv_no_dt / tssv_dt);
F = load(fullfile(cfg.output_root, 'force_vibration_features.mat'), 'T');  T = F.T;
k = strcmp(T.subject, SUBJ) & strcmp(T.phase, PHASE) & strcmp(T.acquisition, ACQ);
if any(k), fprintf('value in force_vibration_features.mat: %.4f\n', T.tssv(k)); end

% figure: the signal, and the running sum with and without dt
tt  = t(in) - t_start;
fig = figure('Color', 'w', 'Position', [60 60 1100 750]);
subplot(3, 1, 1);  plot(tt, AL, tt, AR);  ylabel('|a| after noise floor (m/s^2)');  legend({'left', 'right'}, 'Box', 'off');
title(sprintf('%s %s %s: per-side vibration magnitude', strrep(SUBJ, '_', ' '), PHASE, ACQ), 'Interpreter', 'none');
subplot(3, 1, 2);  plot(tt, cumsum(sq), 'k');  ylabel('m^2/s^4');
title(sprintf('Running sum WITHOUT dt: ends at %.0f', tssv_no_dt));
subplot(3, 1, 3);  plot(tt, cumsum(sq) * dt, 'Color', [22 128 111]/255);  ylabel('m^2/s^3');  xlabel('Time in trial (s)');
title(sprintf('Running sum WITH dt (= TSSV): ends at %.3f. Same curve, y axis divided by fs = %d', tssv_dt, fs));
