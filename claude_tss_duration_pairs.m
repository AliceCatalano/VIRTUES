%% claude_tss_duration_pairs.m
% TSSV / TSSF against trial duration, two points per subject joined by a line.
%   Rep by rep:     one figure per level; panels = repetition k -> k+1 (and 1 -> 10)
%   Level by level: one figure; panels = level k -> k+1 (and L1 -> L5), each point = subject mean over the 10 repetitions
% Hollow marker = earlier point, filled = later. Thin = subject, bold arrow = group mean (mean x, mean y of the subjects shown).
% NHF top, HF bottom (rep by rep: two rows each); every panel of a figure shares the same axes. y on a log axis (values are not changed).
% Data: force_vibration_features_clean.mat (exclusions already applied) and perf_features.mat (duration_s). Training only.
% Writes to <output_root>/Claude_outputs/tss_duration_pairs/

cfg = config();  r = cfg.output_root;
out = fullfile(r, 'Claude_outputs', 'tss_duration_pairs');  if ~isfolder(out), mkdir(out); end
P = load(fullfile(r, 'perf_features.mat'), 'T');                   D = claude_metric_matrices(P.T, 'duration_s', [], 5, 10, 3);
F = load(fullfile(r, 'force_vibration_features_clean.mat'), 'T');
col = {[64 96 179]/255, [139 82 168]/255};  gname = {'NHF', 'HF'};

for metric = {'tssv', 'tssf'}
    m = metric{1};
    M = claude_metric_matrices(F.T, m, [], 5, 10, 3);
    [ok, loc] = ismember(M.subjects, D.subjects);                    % same subject order for duration and metric
    dur = nan(size(M.TR));  dur(:, :, ok) = D.TR(:, :, loc(ok));
    y = M.TR;  y(y <= 0) = NaN;                                       % log axis: non-positive values cannot be shown

    % ---- rep by rep: one figure per level
    for lv = 1:5
        pairs = [(1:9)' (2:10)'; 1 10];
        X1 = squeeze(dur(lv, pairs(:, 1), :));  X2 = squeeze(dur(lv, pairs(:, 2), :));      % pairs x subjects
        Y1 = squeeze(y(lv, pairs(:, 1), :));    Y2 = squeeze(y(lv, pairs(:, 2), :));
        labels = arrayfun(@(k) sprintf('rep %d \\rightarrow %d', pairs(k, 1), pairs(k, 2)), 1:size(pairs, 1), 'UniformOutput', false);
        draw(X1, X2, Y1, Y2, M.grp, labels, sprintf('%s, training level %d: repetition to repetition', upper(m), lv), ...
             upper(m), col, gname, fullfile(out, sprintf('%s_L%d_rep_by_rep.png', m, lv)));
    end

    % ---- level by level: subject means over the 10 repetitions
    dl = squeeze(mean(dur, 2, 'omitnan'));  yl = squeeze(mean(y, 2, 'omitnan'));   % level x subject
    pairs = [(1:4)' (2:5)'; 1 5];
    labels = arrayfun(@(k) sprintf('L%d \\rightarrow L%d', pairs(k, 1), pairs(k, 2)), 1:size(pairs, 1), 'UniformOutput', false);
    draw(dl(pairs(:, 1), :), dl(pairs(:, 2), :), yl(pairs(:, 1), :), yl(pairs(:, 2), :), M.grp, labels, ...
         sprintf('%s: level to level (subject mean of the 10 repetitions)', upper(m)), upper(m), col, gname, ...
         fullfile(out, sprintf('%s_level_by_level.png', m)));
end
fprintf('Done. Figures in %s\n', out);

%% ---- local function ----
function draw(X1, X2, Y1, Y2, grp, labels, ttl, ylab, col, gname, file)
% X1, X2, Y1, Y2: panels x subjects. Rows of the figure: NHF, HF.
nP  = size(X1, 1);
nC  = min(nP, 5);  nR = ceil(nP / nC);                              % panels per row, rows per group
fig = figure('Color', 'w', 'Position', [20 20 340 * nC 380 * 2 * nR], 'Visible', 'off');
t   = tiledlayout(fig, 2 * nR, nC, 'TileSpacing', 'compact', 'Padding', 'compact');
ax  = gobjects(2, nP);
for g = 1:2
    q = grp(:)' == (g == 2);
    for p = 1:nP
        ax(g, p) = nexttile(t, (g - 1) * nR * nC + p);  hold(ax(g, p), 'on');
        ok = q & all(isfinite([X1(p, :); X2(p, :); Y1(p, :); Y2(p, :)]), 1);      % subject has both points
        for s = find(ok)
            plot(ax(g, p), [X1(p, s) X2(p, s)], [Y1(p, s) Y2(p, s)], '-', 'Color', [col{g} 0.35], 'LineWidth', 0.8);
        end
        plot(ax(g, p), X1(p, ok), Y1(p, ok), 'o', 'MarkerEdgeColor', col{g}, 'MarkerFaceColor', 'w', 'MarkerSize', 4);
        plot(ax(g, p), X2(p, ok), Y2(p, ok), 'o', 'MarkerEdgeColor', 'w', 'MarkerFaceColor', col{g}, 'MarkerSize', 4);
        if any(ok)                                                   % group mean as an arrow from earlier to later point
            mx = [mean(X1(p, ok)) mean(X2(p, ok))];  my = [mean(Y1(p, ok)) mean(Y2(p, ok))];
            plot(ax(g, p), mx, my, '-', 'Color', col{g} * 0.55, 'LineWidth', 2.5);
            plot(ax(g, p), mx(2), my(2), 'o', 'MarkerFaceColor', col{g} * 0.55, 'MarkerEdgeColor', 'w', 'MarkerSize', 8);
            plot(ax(g, p), mx(1), my(1), 'o', 'MarkerFaceColor', 'w', 'MarkerEdgeColor', col{g} * 0.55, 'MarkerSize', 8, 'LineWidth', 1.5);
        end
        title(ax(g, p), sprintf('%s, %s (n = %d)', gname{g}, labels{p}, sum(ok)), 'FontSize', 9, 'FontWeight', 'normal');
        set(ax(g, p), 'YScale', 'log', 'TickDir', 'out', 'Box', 'off', 'FontSize', 8);  grid(ax(g, p), 'on');
        if g == 2 && p > nP - nC, xlabel(ax(g, p), 'Trial duration (s)'); end
        if mod(p - 1, nC) == 0, ylabel(ax(g, p), sprintf('%s (log axis)', ylab)); end
    end
end
linkaxes(ax(:), 'xy');
title(t, ttl, 'FontSize', 12);
subtitle(t, 'Hollow = earlier, filled = later; thin line = one subject, bold = group mean', 'FontSize', 9);
exportgraphics(fig, file, 'Resolution', 170);  close(fig);
end
