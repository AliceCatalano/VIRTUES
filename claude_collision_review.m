%% claude_collision_review.m
% One figure per trial showing every detected collision, to check against the video.
%   Panel 1: the detection signal exactly as in CollisionAnalysis_Auto.m (audio-mixer accelerometers, band-pass 80-1000 Hz per
%            channel, largest |value| across channels, 20 ms RMS envelope), the 0.015 threshold and the collisions (numbered).
%   Panel 2: NI-DAQ accelerometers, magnitude of the band-passed x,y,z per instrument (left / right), in g.
%   Panel 3: spectrogram of the louder instrument (NI-DAQ, 3 kHz).
% Times: seconds from the trial start (corrected event times) and wall-clock time (Europe/Berlin) for the video.
% Uses collision_results.mat of each trial. Writes <output_root>/Claude_outputs/collision_review/<phase>_<trial>.png and
% collisions_for_video.mat (one row per collision).

cfg  = config();
out  = fullfile(cfg.output_root, 'Claude_outputs', 'collision_review');  if ~isfolder(out), mkdir(out); end
G    = 9.80665;  TZ = 'Europe/Berlin';
rows = {};
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    F = dir(fullfile(cfg.data_root, subj, '**', 'collision_results.mat'));
    for i = 1:numel(F)
        d = F(i).folder;  if contains(d, '_incomplete'), continue, end
        rel = strrep(strrep(d, [fullfile(cfg.data_root, subj) filesep], ''), filesep, '_');
        [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
        C = load(fullfile(d, 'collision_results.mat'));  tc = C.results.collision_rel(:);  t0u = C.results.t0_unix;
        pkg = C.results.peak_accel_g(:);  if numel(pkg) ~= numel(tc), pkg = nan(size(tc)); end

        % detection signal (same code as CollisionAnalysis_Auto.m)
        U  = load(fullfile(d, 'audio.mat'), 'AUDIO');  U = U.AUDIO;
        ci = find(ismember(U.channel_names, {'ch11','ch12','ch13','ch14','ch16','ch17'}));
        if numel(ci) < numel(find(ismember(U.channel_names, {'ch12','ch13','ch14','ch16','ch17','ch18'}))), ci = find(ismember(U.channel_names, {'ch12','ch13','ch14','ch16','ch17','ch18'})); end
        ta = U.time_rel(:);  fa = U.fs_estimated;  w = ta >= a - 1 & ta <= b + 1;
        bp = zeros(sum(w), 1);
        for c = ci(:)', x = double(U.data(w, c));  x = x - mean(x, 'omitnan');  bp = max(bp, abs(bandpass(x, [80 1000], fa))); end
        env = sqrt(movmean(bp.^2, max(3, round(fa * 0.02))));  ta = ta(w);

        % NI-DAQ
        A  = load(fullfile(d, 'accel.mat'), 'ACCEL');  A = A.ACCEL;  tn = A.time_rel(:);  fs = A.fs_nominal;
        wn = tn >= a - 1 & tn <= b + 1;  X = double(A.data(wn, 1:6));  X = (X - median(X, 1, 'omitnan')) * cfg.accel_sensitivity_ms2_per_V / G;
        [bb, aa] = butter(4, [80 1000] / (fs/2), 'bandpass');  X = filtfilt(bb, aa, X);
        mL = sqrt(sum(X(:, 1:3).^2, 2));  mR = sqrt(sum(X(:, 4:6).^2, 2));  tn = tn(wn);

        fig = figure('Color', 'w', 'Position', [30 30 1500 950], 'Visible', 'off');
        ax1 = subplot(3, 1, 1);  hold on
        plot(ta - a, env, 'k');  yline(0.015, 'r--', 'threshold 0.015');
        for k = 1:numel(tc)
            xline(tc(k) - a, '-', 'Color', [217 150 43]/255, 'LineWidth', 1.2);
            text(tc(k) - a, max(env) * 1.02, sprintf('%d', k), 'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'Color', [217 150 43]/255);
        end
        ylabel('Detection signal (a.u.)');  title(sprintf('%s %s: %d collisions in %.1f s', strrep(subj, '_', ' '), strrep(rel, '_', ' '), numel(tc), b - a));
        ax2 = subplot(3, 1, 2);  hold on
        plot(tn - a, mL, 'Color', [64 96 179]/255);  plot(tn - a, mR, 'Color', [139 82 168]/255);
        for k = 1:numel(tc), xline(tc(k) - a, '-', 'Color', [217 150 43]/255, 'HandleVisibility', 'off'); end
        ylabel('NI-DAQ |a| 80-1000 Hz (g)');  legend({'left instrument', 'right instrument'}, 'Box', 'off', 'Location', 'northeast');
        ax3 = subplot(3, 1, 3);
        if max(mR) > max(mL), xs = X(:, 4:6); side = 'right'; else, xs = X(:, 1:3); side = 'left'; end
        [S, f, ts] = spectrogram(sum(xs, 2), hamming(256), 192, 512, fs);
        imagesc(ts + tn(1) - a, f, 10 * log10(abs(S).^2 + eps));  axis xy;  ylim([0 1500]);  colormap(ax3, parula);
        ylabel('Frequency (Hz)');  title(sprintf('Spectrogram, %s instrument (x+y+z)', side));
        for ax = [ax1 ax2 ax3], xlim(ax, [-1, b - a + 1]); set(ax, 'TickDir', 'out', 'Box', 'off'); xline(ax, [0, b - a], ':', 'Color', [.5 .5 .5], 'HandleVisibility', 'off'); end
        xlabel(ax3, 'Time from trial start (s)');  linkaxes([ax1 ax2 ax3], 'x');
        clk = datetime(t0u + tc, 'ConvertFrom', 'posixtime', 'TimeZone', TZ);
        lst = arrayfun(@(k) sprintf('%d: %.2f s  %s  %.2f g', k, tc(k) - a, char(clk(k), 'HH:mm:ss.SSS'), pkg(k)), 1:numel(tc), 'UniformOutput', false);
        st  = datetime(t0u + a, 'ConvertFrom', 'posixtime', 'TimeZone', TZ);
        annotation(fig, 'textbox', [0.01 0.0 0.98 0.04], 'String', sprintf('Trial start %s. Collisions (n: time in trial, clock time, peak g): %s', ...
            char(st, 'HH:mm:ss.SSS'), strjoin(lst, ' | ')), 'EdgeColor', 'none', 'FontSize', 8, 'Interpreter', 'none');
        exportgraphics(fig, fullfile(out, [rel '.png']), 'Resolution', 130);  close(fig);
        for k = 1:numel(tc)
            rows(end+1, :) = {subj, rel, k, tc(k) - a, t0u + tc(k), char(clk(k), 'yyyy-MM-dd HH:mm:ss.SSS'), pkg(k)}; %#ok<AGROW>
        end
        fprintf('%s %s: %d collisions\n', subj, rel, numel(tc));
    end
end
V = cell2table(rows, 'VariableNames', {'subject', 'trial', 'n', 't_in_trial_s', 'unix_time', 'clock_time', 'peak_g'});
save(fullfile(out, 'collisions_for_video.mat'), 'V');
fprintf('%d collisions in %d trials. Figures and collisions_for_video.mat in %s\n', height(V), numel(unique(V.trial)), out);
