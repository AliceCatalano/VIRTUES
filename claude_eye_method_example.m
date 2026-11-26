%% claude_eye_method_example.m
% One real trial, 12 s, to show how saccades, fixations and the cleaned pupil are obtained from the raw eye recording.
% Same code as the features (claude_eye_trial_features, eye_preprocess_v2). Writes Claude_outputs/eye/method_example.png
cfg = config();
d   = fullfile(cfg.data_root, 'subject_s20N', 'level_L4', 'rep_05');
[a, b] = safe_trial_window(fullfile(d, 'events.mat'));
E = load(fullfile(d, 'eye.mat'), 'EYE');
[~, ~, tr] = claude_eye_trial_features(E.EYE, a, b);
P = load(fullfile(d, 'eye_preprocessed_v2.mat'), 'eye_out');  P = P.eye_out;      % cleaned pupil as saved by the core pipeline
t0 = a + 10;  w = [t0, t0 + 12];                                         % 12 s from 10 s into the trial
in = tr.t >= w(1) & tr.t <= w(2);  rel = @(t) t - t0;

fig = figure('Color', 'w', 'Position', [40 40 1500 1050], 'Visible', 'off');
CS = [217 150 43]/255;  CF = [22 128 111]/255;  CN = [64 96 179]/255;
ax1 = subplot(4, 1, 1);  hold on
plot(rel(tr.t(in)), tr.x(in), '-', 'Color', CN);  plot(rel(tr.t(in)), tr.y(in), '-', 'Color', [.5 .5 .5]);
ylabel('Gaze (px)');  legend({'x', 'y'}, 'Box', 'off', 'Location', 'northeast');  title('1. Raw gaze position from the Neon (scene-camera pixels), blinks marked by the device');
shade(ax1, tr.t(in & tr.blink), [.85 .85 .85], rel);
ax2 = subplot(4, 1, 2);  hold on
plot(rel(tr.t(in)), tr.speed_deg_s(in), '-', 'Color', [.2 .2 .2]);
yline(tr.thr_deg_s, '--', sprintf('threshold %.0f deg/s', tr.thr_deg_s), 'Color', CS, 'LineWidth', 1.5);
ylabel('Gaze speed (deg/s)');  set(ax2, 'YScale', 'log');  ylim([1 2000]);
title('2. Speed from real samples 10 ms before and after each sample (never across a blink or a >20 ms gap); threshold = 6 x median noise, floor 30 deg/s');
ax3 = subplot(4, 1, 3);  hold on
k = tr.sac_on >= w(1) & tr.sac_on <= w(2);   f = tr.fix_on >= w(1) - 2 & tr.fix_on <= w(2);
for i = find(f)', patch(rel([tr.fix_on(i) tr.fix_off(i) tr.fix_off(i) tr.fix_on(i)]), [0 0 1 1], CF, 'FaceAlpha', .35, 'EdgeColor', 'none'); end
for i = find(k)', patch(rel([tr.sac_on(i) tr.sac_off(i) tr.sac_off(i) tr.sac_on(i)]), [1.1 1.1 2.1 2.1], CS, 'EdgeColor', CS); end
set(ax3, 'YTick', [0.5 1.6], 'YTickLabel', {'fixations', 'saccades'});  ylim([-0.1 2.2]);
title(sprintf('3. Saccade = speed above threshold for >= 15 ms (%d here);  fixation = defined, non-saccade stretch >= 100 ms (%d here)', sum(k), sum(f)));
ax4 = subplot(4, 1, 4);  hold on
pr = mean(E.EYE.data(:, ismember(E.EYE.channel_names, {'pupil_diameter_left', 'pupil_diameter_right'})), 2, 'omitnan');
tt = E.EYE.time_rel(:);  q = tt >= w(1) & tt <= w(2);
plot(rel(tt(q)), pr(q), '.', 'Color', [.7 .7 .7], 'MarkerSize', 4);
q2 = P.time >= w(1) & P.time <= w(2);  plot(rel(P.time(q2)), P.pupil(q2), '.', 'Color', CN, 'MarkerSize', 6);
kept = 100 * mean(isfinite(P.pupil));   % share of the trial's samples that survive the cleaning
ylabel('Pupil (mm)');  legend({'raw (mean of both eyes)', 'cleaned'}, 'Box', 'off', 'Location', 'northeast');
title(sprintf('4. Pupil: blinks, values outside 2-8 mm, changes > 3 mm/s and points > 3 MAD from the 2 s running median removed (%.0f%% of samples kept in this trial)', kept));
xlabel('Time (s, 10 s after trial start)');
for ax = [ax1 ax2 ax3 ax4], set(ax, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10); xlim(ax, [0 12]); end
linkaxes([ax1 ax2 ax3 ax4], 'x');
annotation(fig, 'textbox', [0 .965 1 .03], 'String', 'How the eye metrics are computed: s20N, training L4, repetition 5 (no duplicated rows)', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14);
exportgraphics(fig, fullfile(cfg.output_root, 'Claude_outputs', 'eye', 'method_example.png'), 'Resolution', 200);  close(fig);

function shade(ax, tb, c, rel)
yl = ylim(ax);
for i = 1:numel(tb), plot(ax, rel([tb(i) tb(i)]), yl, '-', 'Color', [c 0.5]); end
end
