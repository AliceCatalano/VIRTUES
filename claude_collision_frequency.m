%% claude_collision_frequency.m
% Frequency characterisation of every detected collision, to tell collision types apart (band snap, tool-to-tool,
% tool-to-board, fast movement).
% Signal: NI-DAQ accelerometers (3 kHz, both instruments), bias removed, in g, high-pass 10 Hz (keeps movement energy).
% Window per collision: the NI-DAQ peak is searched within +-0.15 s of the detected time; segment = peak -50 ms ... +250 ms.
% Features per collision (louder instrument unless stated):
%   peak_g, centroid_hz (power-weighted mean frequency), peak_hz, band shares of power (10-50, 50-150, 150-400, 400-800,
%   800-1450 Hz), decay_ms (peak to < 10% of peak envelope), lr_balance (power of the quieter / louder instrument: near 1 = both
%   instruments shake, as in tool-to-tool), axis_share (largest axis share of power).
% Reference groups by phase: PHASE_GROUPS below (for subject_Rachael Test2/Test3 = playing / strong band snaps).
% Optional video labels: <out>/collision_labels.mat with a table L (trial, n, label) as in collisions_for_video.mat; when present
% the figures are coloured by label instead of phase group.
% Writes <output_root>/Claude_outputs/collision_frequency/ (collision_frequency.mat, figures).

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'collision_frequency');  if ~isfolder(out), mkdir(out); end
PHASE_GROUPS = {'Test2', 'play: band snaps'; 'Test3', 'play: band snaps'; 'Baseline1', 'task: baseline'; 'Test1', 'task: peg test'; 'level_L', 'task: training'};
G = 9.80665;  PRE = 0.05;  POST = 0.25;  SEARCH = 0.15;  BANDS = [10 50; 50 150; 150 400; 400 800; 800 1450];
rows = {};  PSD = [];  WAVE = {};
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    Fs = dir(fullfile(cfg.data_root, subj, '**', 'collision_results.mat'));
    for i = 1:numel(Fs)
        d = Fs(i).folder;  if contains(d, '_incomplete'), continue, end
        rel = strrep(strrep(d, [fullfile(cfg.data_root, subj) filesep], ''), filesep, '_');
        grp = PHASE_GROUPS{find(cellfun(@(p) startsWith(rel, p), PHASE_GROUPS(:, 1)), 1), 2};
        [a, ~] = safe_trial_window(fullfile(d, 'events.mat'));
        C = load(fullfile(d, 'collision_results.mat'));  tc = C.results.collision_rel(:);
        if isempty(tc), continue, end
        A = load(fullfile(d, 'accel.mat'), 'ACCEL');  A = A.ACCEL;  t = A.time_rel(:);  fs = A.fs_nominal;
        bias = mean(A.data(t >= a - 1 & t < a, 1:6), 1, 'omitnan');  if any(~isfinite(bias)), bias = median(A.data(:, 1:6), 1, 'omitnan'); end
        X = (double(A.data(:, 1:6)) - bias) * cfg.accel_sensitivity_ms2_per_V / G;
        [bb, aa] = butter(4, 10 / (fs/2), 'high');  X = filtfilt(bb, aa, X);
        mag = [sqrt(sum(X(:, 1:3).^2, 2)), sqrt(sum(X(:, 4:6).^2, 2))];
        for k = 1:numel(tc)
            w = find(t >= tc(k) - SEARCH & t <= tc(k) + SEARCH);  if numel(w) < 10, continue, end
            [pk, j] = max(max(mag(w, :), [], 2));  t_pk = t(w(j));
            seg = find(t >= t_pk - PRE & t <= t_pk + POST);  if numel(seg) < 0.8 * (PRE + POST) * fs, continue, end
            pw = [sum(sum(X(seg, 1:3).^2)), sum(sum(X(seg, 4:6).^2))];      % power of the left and right instrument
            [~, side] = max(pw);  xs = X(seg, (side - 1) * 3 + (1:3));
            [P, f] = pwelch(xs, hamming(256), 128, 512, fs);  P = sum(P, 2);  q = f >= 10 & f <= 1450;
            cen = sum(f(q) .* P(q)) / sum(P(q));  [~, ip] = max(P(q));  fq = f(q);
            share = arrayfun(@(r) sum(P(f >= BANDS(r, 1) & f < BANDS(r, 2))) / sum(P(q)), 1:size(BANDS, 1));
            en = movmax(mag(seg, side), round(0.005 * fs));  jp = find(t(seg) >= t_pk, 1);
            dec = find(en(jp:end) < 0.1 * en(jp), 1);  if isempty(dec), dec = numel(en) - jp; end
            ax = sum(xs.^2, 1);
            rows(end+1, :) = {subj, rel, k, grp, tc(k) - a, pk, cen, fq(ip), share, 1000 * dec / fs, min(pw) / max(pw), max(ax) / sum(ax), side}; %#ok<AGROW>
            PSD(end+1, :) = (P(q) / sum(P(q)))'; %#ok<AGROW>
            WAVE{end+1} = mag(seg, :); %#ok<AGROW>
        end
    end
end
T = cell2table(rows, 'VariableNames', {'subject', 'trial', 'n', 'group', 't_in_trial_s', 'peak_g', 'centroid_hz', 'peak_hz', 'band_share', 'decay_ms', 'lr_balance', 'axis_share', 'side'});
fq = f(f >= 10 & f <= 1450);
lab_file = fullfile(out, 'collision_labels.mat');
T.label = T.group;
if isfile(lab_file)
    L = load(lab_file, 'L');  [ok, loc] = ismember(strcat(T.trial, '#', string(T.n)), strcat(L.L.trial, '#', string(L.L.n)));
    T.label(ok) = cellstr(L.L.label(loc(ok)));  fprintf('Video labels found for %d of %d collisions\n', sum(ok), height(T));
end
save(fullfile(out, 'collision_frequency.mat'), 'T', 'PSD', 'fq', 'WAVE', 'BANDS');

% ---- figures
labs = unique(T.label, 'stable');  cmap = lines(numel(labs));
fig = figure('Color', 'w', 'Position', [40 40 1500 900], 'Visible', 'off');
subplot(2, 2, 1);  hold on
for g = 1:numel(labs)
    q = strcmp(T.label, labs{g});
    plot(fq, 10 * log10(mean(PSD(q, :), 1)), 'Color', cmap(g, :), 'LineWidth', 2);
end
xlabel('Frequency (Hz)');  ylabel('Relative power (dB)');  legend(strcat(labs, " (n=", string(cellfun(@(l) sum(strcmp(T.label, l)), labs)), ")"), 'Box', 'off');
title('Mean spectrum per group (each collision normalised to total power 1)');  grid on
subplot(2, 2, 2);  hold on
for g = 1:numel(labs)
    q = strcmp(T.label, labs{g});
    scatter(T.centroid_hz(q), T.lr_balance(q), 15 + 25 * min(T.peak_g(q), 5), cmap(g, :), 'filled', 'MarkerFaceAlpha', 0.6);
end
xlabel('Spectral centroid (Hz)');  ylabel('Left/right balance (1 = both instruments equally)');  title('Each collision (dot size = peak g)');  grid on
subplot(2, 2, 3);  hold on
B = T.band_share;                               % one row of band shares per collision
for g = 1:numel(labs)
    q = strcmp(T.label, labs{g});  plot(1:size(BANDS, 1), mean(B(q, :), 1), '-o', 'Color', cmap(g, :), 'LineWidth', 2, 'MarkerFaceColor', cmap(g, :));
end
set(gca, 'XTick', 1:size(BANDS, 1), 'XTickLabel', arrayfun(@(r) sprintf('%d-%d', BANDS(r, 1), BANDS(r, 2)), 1:size(BANDS, 1), 'UniformOutput', false));
xlabel('Band (Hz)');  ylabel('Share of power');  title('Where the energy sits');  grid on
subplot(2, 2, 4);  hold on
for g = 1:numel(labs)
    q = strcmp(T.label, labs{g});  scatter(T.peak_g(q), T.decay_ms(q), 25, cmap(g, :), 'filled', 'MarkerFaceAlpha', 0.6);
end
set(gca, 'XScale', 'log');  xlabel('Peak (g, log)');  ylabel('Decay to 10% (ms)');  title('Strength vs ring-down');  grid on
annotation(fig, 'textbox', [0 .965 1 .03], 'String', sprintf('Collision frequency characterisation: %d collisions, NI-DAQ 3 kHz, window -50 / +250 ms around the peak', height(T)), ...
    'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 13);
exportgraphics(fig, fullfile(out, 'frequency_overview.png'), 'Resolution', 150);  close(fig);

% gallery: the 4 strongest collisions of each group, waveform + spectrum
fig = figure('Color', 'w', 'Position', [40 40 1500 300 * numel(labs)], 'Visible', 'off');
for g = 1:numel(labs)
    q = find(strcmp(T.label, labs{g}));  [~, o] = sort(T.peak_g(q), 'descend');  q = q(o(1:min(4, end)));
    for k = 1:numel(q)
        subplot(numel(labs), 8, (g - 1) * 8 + 2 * k - 1);  w = WAVE{q(k)};  tt = (0:size(w, 1) - 1) / 3000 * 1000 - PRE * 1000;
        plot(tt, w(:, 1), 'Color', [64 96 179]/255);  hold on;  plot(tt, w(:, 2), 'Color', [139 82 168]/255);
        title(sprintf('%s #%d, %.1f g', strrep(T.trial{q(k)}, '_', ' '), T.n(q(k)), T.peak_g(q(k))), 'FontSize', 7);  xlabel('ms');  if k == 1, ylabel(labs{g}); end
        subplot(numel(labs), 8, (g - 1) * 8 + 2 * k);  plot(fq, 10 * log10(PSD(q(k), :)), 'k');  xlim([0 1450]);  title(sprintf('centroid %.0f Hz', T.centroid_hz(q(k))), 'FontSize', 7);
    end
end
exportgraphics(fig, fullfile(out, 'frequency_gallery.png'), 'Resolution', 130);  close(fig);
fprintf('%d collisions characterised. Figures and collision_frequency.mat in %s\n', height(T), out);
for g = 1:numel(labs)
    q = strcmp(T.label, labs{g});
    fprintf('  %-18s n=%3d  peak %.2f g  centroid %4.0f Hz  L/R balance %.2f  decay %3.0f ms\n', labs{g}, sum(q), median(T.peak_g(q)), median(T.centroid_hz(q)), median(T.lr_balance(q)), median(T.decay_ms(q)));
end
