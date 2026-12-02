function claude_drops_timeseries(subj)
% Raw time series of every stream for every trial of one subject, with the data drops shaded.
%   claude_drops_timeseries('subject_Rachael')
% Drop = interval between two consecutive samples longer than GAP of that stream (several missing samples):
%   NI-DAQ accel / force and audio mixer (3 kHz): > 10 ms;  GSR (10 Hz): > 0.25 s;  eye (~200 Hz): > 50 ms.
% Rows: accelerometer |a| left / right (g, bias removed), force |F| (N, ATI calibration), audio mixer (largest |channel|),
%       skin conductance (uS = 1000 / kOhm), pupil (mm, mean of both eyes; blinks left out) and gaze x (px).
% Grey band = trial window (corrected event times). Whole recording shown. No filtering, no interpolation.
% Writes <output_root>/single_subject/<subj>/Claude_outputs/drops/<trial>.png and drops_summary.png / drops.mat

cfg = config();  G = 9.80665;
out = fullfile(cfg.output_root, 'single_subject', subj, 'Claude_outputs', 'drops');  if ~isfolder(out), mkdir(out); end
C   = load_ati_cal(cfg.force_cal_path);
GAP = struct('ACCEL', 0.010, 'FORCE', 0.010, 'AUDIO', 0.010, 'GSR', 0.25, 'EYE', 0.05);
F   = dir(fullfile(cfg.data_root, subj, '**', 'events.mat'));
rows = {};
for i = 1:numel(F)
    d = F(i).folder;  if contains(d, '_incomplete'), continue, end
    rel = strrep(strrep(d, [fullfile(cfg.data_root, subj) filesep], ''), filesep, '_');
    [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
    fig = figure('Color', 'w', 'Position', [20 20 1500 1150], 'Visible', 'off');
    ax = gobjects(0);  drop = struct();
    % --- load what exists
    S = struct();
    for s = {'accel', 'force', 'audio', 'gsr', 'eye'}
        f = fullfile(d, [s{1} '.mat']);  if isfile(f), X = load(f);  S.(upper(s{1})) = X.(upper(s{1})); end
    end
    panels = {};
    if isfield(S, 'ACCEL')
        X = double(S.ACCEL.data(:, 1:6));  X = (X - median(X, 1, 'omitnan')) * cfg.accel_sensitivity_ms2_per_V / G;
        panels(end+1, :) = {'ACCEL', S.ACCEL.time_rel, [sqrt(sum(X(:, 1:3).^2, 2)), sqrt(sum(X(:, 4:6).^2, 2))], 'Accelerometer |a| (g)', {'left', 'right'}};
    end
    if isfield(S, 'FORCE')
        V = double(S.FORCE.data(:, 1:6));  Fc = (C * (V - median(V, 1, 'omitnan'))')';
        panels(end+1, :) = {'FORCE', S.FORCE.time_rel, sqrt(sum(Fc(:, 1:3).^2, 2)), 'Force |F| (N)', {}};
    end
    if isfield(S, 'AUDIO')
        panels(end+1, :) = {'AUDIO', S.AUDIO.time_rel, max(abs(double(S.AUDIO.data) - median(double(S.AUDIO.data), 1, 'omitnan')), [], 2), 'Audio mixer max |ch|', {}};
    end
    if isfield(S, 'GSR')
        panels(end+1, :) = {'GSR', S.GSR.time_rel, 1e3 ./ double(S.GSR.GSR_ohm(:)), 'Skin conductance (\muS)', {}};
    end
    if isfield(S, 'EYE')
        ch = S.EYE.channel_names;  D = S.EYE.data;  bl = D(:, strcmp(ch, 'blink')) == 1;
        p = mean(D(:, ismember(ch, {'pupil_diameter_left', 'pupil_diameter_right'})), 2, 'omitnan');  p(bl) = NaN;
        panels(end+1, :) = {'EYE', S.EYE.time_rel, p, 'Pupil (mm)', {}};
        panels(end+1, :) = {'EYE', S.EYE.time_rel, D(:, strcmp(ch, 'x')), 'Gaze x (px)', {}};
    end
    n = size(panels, 1);
    for k = 1:n
        t = panels{k, 2}(:);  y = panels{k, 3};  [t, o] = sort(t);  y = y(o, :);
        ax(k) = subplot(n, 1, k);  hold on
        if isfinite(a), patch([a b b a], [0 0 1 1] * 1, [.92 .92 .92], 'EdgeColor', 'none', 'Parent', ax(k)); end
        hl = plot(t, y, 'LineWidth', 0.5);
        g  = find(diff(t) > GAP.(panels{k, 1}));                         % drops: gaps between consecutive samples
        yl = [min(y(:), [], 'omitnan'), max(y(:), [], 'omitnan')];  if ~all(isfinite(yl)) || diff(yl) == 0, yl = [0 1]; end
        for j = g', patch([t(j) t(j + 1) t(j + 1) t(j)], yl([1 1 2 2]), [0.85 0.2 0.2], 'FaceAlpha', 0.35, 'EdgeColor', 'none'); end
        if isfinite(a)
            ch_ = get(ax(k), 'Children');  set(ch_(end), 'YData', yl([1 1 2 2]));   % grey band to the data range
            lost_in = sum(arrayfun(@(j) min(t(j + 1), b) - max(t(j), a), g(t(g + 1) > a & t(g) < b)));
            drop.(matlab.lang.makeValidName(panels{k, 4})) = [lost_in, numel(g(t(g + 1) > a & t(g) < b))];
            title(sprintf('%s: %d drops in the trial window, %.2f s missing (whole recording: %d drops)', panels{k, 4}, ...
                  numel(g(t(g + 1) > a & t(g) < b)), lost_in, numel(g)), 'FontSize', 9, 'FontWeight', 'normal');
        end
        ylabel(panels{k, 4}, 'FontSize', 8);  ylim(yl);  set(gca, 'TickDir', 'out', 'Box', 'off', 'FontSize', 8);
        if ~isempty(panels{k, 5}), legend(hl, panels{k, 5}, 'Box', 'off', 'Location', 'northeast'); end
    end
    linkaxes(ax, 'x');  xlabel(ax(end), 'Time from recording start (s); grey = trial window, red = drop');
    sgtitle(sprintf('%s %s: raw streams and data drops', strrep(subj, '_', ' '), strrep(rel, '_', ' ')));
    exportgraphics(fig, fullfile(out, [rel '.png']), 'Resolution', 120);  close(fig);
    rows(end+1, :) = {rel, b - a, drop}; %#ok<AGROW>
    fprintf('%s done\n', rel);
end

% --- summary: seconds missing inside the trial window, per trial and stream
nm = cellfun(@(s) fieldnames(s)', rows(:, 3), 'UniformOutput', false);  names = unique([nm{:}], 'stable');
M = nan(size(rows, 1), numel(names));  N = M;
for r = 1:size(rows, 1)
    for c = 1:numel(names)
        if isfield(rows{r, 3}, names{c}), v = rows{r, 3}.(names{c}); M(r, c) = v(1); N(r, c) = v(2); end
    end
end
Tdrop = struct('trial', {rows(:, 1)}, 'window_s', {cell2mat(rows(:, 2))}, 'stream', {names}, 'missing_s', M, 'n_drops', N);
save(fullfile(out, 'drops.mat'), 'Tdrop');
fig = figure('Color', 'w', 'Position', [40 40 1100 900], 'Visible', 'off');
imagesc(M);  colorbar;  colormap(flipud(hot));  hold on
for r = 1:size(M, 1), for c = 1:size(M, 2), text(c, r, sprintf('%.2f s (%d)', M(r, c), N(r, c)), 'HorizontalAlignment', 'center', 'FontSize', 7, 'Color', [1 1 1] * (M(r, c) > 5)); end, end
set(gca, 'XTick', 1:numel(names), 'XTickLabel', strrep(names, '_', ' '), 'XTickLabelRotation', 30, 'YTick', 1:size(M, 1), 'YTickLabel', strrep(rows(:, 1), '_', ' '), 'FontSize', 8);
title(sprintf('%s: seconds missing inside the trial window (number of drops)', strrep(subj, '_', ' ')));
exportgraphics(fig, fullfile(out, 'drops_summary.png'), 'Resolution', 150);  close(fig);
fprintf('Done. Figures in %s\n', out);
end
