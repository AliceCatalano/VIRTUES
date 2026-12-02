function claude_phase_plots(M, label, outdir, tag, test_label)
% One figure per phase set, NHF (left) and HF (right) with the SAME y axis.
%   training : one figure per level, x = 10 repetitions
%   baseline : one figure, x = Baseline1 L1-L5 (1-5), then Baseline2 L1-L5 (6-10)
%   test     : one figure, x = Test1, Test2, Test3
% Thin transparent line = one subject, bold line = group mean.
if nargin < 5, test_label = label; end           % y label for the Test figure (it can differ, e.g. per minute)
if ~isfolder(outdir), mkdir(outdir); end
nL = size(M.TR, 1);

% Training: one y range shared by all levels
yl = yrange(M.TR);
for l = 1:nL
    Y = reshape(M.TR(l, :, :), size(M.TR, 2), []);                     % 10 reps x subjects
    draw(Y, {1:10}, 1:10, arrayfun(@num2str, 1:10, 'UniformOutput', false), 'Repetition', ...
         M.grp, label, sprintf('Training, Level %d', l), yl, fullfile(outdir, sprintf('%s_training_L%d.png', tag, l)));
end

% Baseline: Baseline1 (levels 1-5) then Baseline2 (levels 1-5)
B  = [reshape(M.BL(:, 1, :), size(M.BL, 1), []); reshape(M.BL(:, 2, :), size(M.BL, 1), [])];   % reshape keeps the shape with one subject
lv = arrayfun(@(k) sprintf('L%d', k), 1:nL, 'UniformOutput', false);
draw(B, {1:nL, nL+1:2*nL}, 1:2*nL, [lv lv], 'Baseline 1 (levels 1-5)   |   Baseline 2 (levels 1-5)', ...
     M.grp, label, 'Elastic baselines', yrange(B), fullfile(outdir, sprintf('%s_baseline.png', tag)));

% Test: Test1, Test2, Test3
nT = size(M.TE, 1);
draw(M.TE, {1:nT}, 1:nT, arrayfun(@(k) sprintf('Test%d', k), 1:nT, 'UniformOutput', false), '', ...
     M.grp, test_label, 'Peg transfer', yrange(M.TE), fullfile(outdir, sprintf('%s_test.png', tag)));
end

function draw(Y, segs, xt, xtl, xlab, grp, label, ttl, yl, file)
% Y: positions x subjects. segs: groups of positions joined by a line (no line between segments).
if ~any(isfinite(Y(:))), return, end
CN = [64 96 179]/255;  CH = [139 82 168]/255;
col  = {CN, CH};  dark = {CN*.55, CH*.55};  names = {'NHF', 'HF'};
fig = figure('Color', 'w', 'Position', [60 60 1100 480], 'Visible', 'off');
for g = 1:2
    ax  = subplot(1, 2, g);  hold(ax, 'on');
    idx = find(grp(:) == (g == 2))';
    for k = 1:numel(segs)
        for s = idx                                                       % subjects: thin, transparent
            plot(ax, segs{k}, Y(segs{k}, s), '-', 'Color', [col{g} 0.3], 'LineWidth', 0.8);
        end
        mu = arrayfun(@(i) mean(Y(i, idx), 'omitnan'), segs{k});          % group mean: bold
        plot(ax, segs{k}, mu, '-o', 'Color', dark{g}, 'LineWidth', 3, 'MarkerFaceColor', dark{g}, 'MarkerEdgeColor', 'w', 'MarkerSize', 7);
    end
    if numel(segs) > 1, plot(ax, (segs{1}(end) + segs{2}(1))/2 * [1 1], yl, '--', 'Color', [.7 .7 .7]); end
    n = sum(any(isfinite(Y(:, idx)), 1));
    title(ax, sprintf('%s (n=%d)', names{g}, n));
    set(ax, 'XTick', xt, 'XTickLabel', xtl, 'TickDir', 'out', 'Box', 'off', 'FontSize', 11);
    xlim(ax, [min(xt) - 0.5, max(xt) + 0.5]);  ylim(ax, yl);
    xlabel(ax, xlab);  ylabel(ax, label);  grid(ax, 'on');  set(ax, 'XGrid', 'off');
end
annotation(fig, 'textbox', [0 .94 1 .06], 'String', ttl, 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
print(fig, file, '-dpng', '-r200');  %close(fig);
end

function yl = yrange(X)
v = X(isfinite(X));
if isempty(v), yl = [0 1]; return, end
pad = 0.05 * (max(v) - min(v));  if pad == 0, pad = 1; end
yl = [min(v) - pad, max(v) + pad];
end
