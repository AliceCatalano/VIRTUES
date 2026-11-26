function claude_metric_plots(M, label, outdir, tag)
% Four descriptive plots (no statistics) for one metric. Subject is the unit; colour = group.
%   M      struct from claude_metric_matrices (TR, BL, TE, grp)
%   label  y-axis text, e.g. 'Completion time (s)'
%   outdir folder for PNGs (empty = just leave the figures open)
%   tag    file-name prefix, e.g. 'duration_s'
% Every "mean +- SD" is the mean and SD ACROSS SUBJECTS of the subject-level values shown as dots, within group.
%
%   P1  per level: subject mean over the 10 training reps
%   P2  per level: subject delta = mean(last 3 reps) - mean(first 3 reps)
%   P3  Test1, Test2 (and Test3 if M has 3 tests) per subject (left), delta Test2 - Test1 by group (right)
%   P4  per elastic-baseline level: subject delta = Baseline2 - Baseline1
    if nargin < 3, outdir = ''; end
    if nargin < 4 || isempty(tag), tag = 'metric'; end
    lab = strrep(label, '_', '\_');
    CN = [64 96 179]/255; CH = [139 82 168]/255; DN = CN*.55; DH = CH*.55;   % light = dots, dark = mean+-SD
    col = {CN, CH}; dark = {DN, DH}; names = {'NHF','HF'};
    grp = logical(M.grp(:)); nS = numel(grp); [nL, nR, ~] = size(M.TR);
    jit = (mod((1:nS)' * 0.6180339887, 1) - .5) * .14;          % fixed, deterministic jitter per subject
    nG = [sum(~grp) sum(grp)]; gl = arrayfun(@(g) sprintf('%s (n=%d)', names{g}, nG(g)), 1:2, 'UniformOutput', false);
    lv = arrayfun(@(k) sprintf('L%d', k), 1:nL, 'UniformOutput', false);

    % ---- subject-level quantities ----
    meanTR  = reshape(nmean(M.TR, 2), nL, nS);                                             % P1
    deltaTR = reshape(nmean(M.TR(:, nR-2:nR, :), 2) - nmean(M.TR(:, 1:3, :), 2), nL, nS);  % P2
    deltaBL = reshape(M.BL(:, 2, :) - M.BL(:, 1, :), nL, nS);                              % P4
    deltaTE = M.TE(2, :) - M.TE(1, :);                                                     % P3 right

    % ---- P1 ----
    f = newfig([60 60 920 500]); ax = gca; hold(ax, 'on');
    h = panel(ax, meanTR, grp, jit, col, dark, false); style(ax, 1:nL, lv, 'Level (training)', ['Mean over repetitions: ' lab]);
    legend(h, gl, 'Location', 'best', 'Box', 'off'); title('Training: subject mean per level, mean \pm SD across subjects');
    save_fig(f, outdir, [tag '_P1_level_mean']);

    % ---- P2 ----
    f = newfig([60 60 920 500]); ax = gca; hold(ax, 'on');
    zero_line(ax, [.4 nL+.6]); h = panel(ax, deltaTR, grp, jit, col, dark, false);
    style(ax, 1:nL, lv, 'Level (training)', ['\Delta ' lab '  (last 3 - first 3 reps)']);
    legend(h, gl, 'Location', 'best', 'Box', 'off'); title('Training: change within level, mean \pm SD across subjects');
    save_fig(f, outdir, [tag '_P2_level_delta_last3_first3']);

    % ---- P3 ----
    f = newfig([60 60 1040 500]);
    ax = subplot(1, 5, 1:3); hold(ax, 'on'); h = panel(ax, M.TE, grp, jit, col, dark, false);
    nT = size(M.TE, 1); tl = {'Test1 (pre)', 'Test2 (post)', 'Test3'};
    style(ax, 1:nT, tl(1:nT), '', lab); legend(h, gl, 'Location', 'best', 'Box', 'off');
    if nT == 3, title('Peg transfer test (Test3: fixed 180 s, totals not comparable)'); else, title('Peg transfer test'); end
    ax = subplot(1, 5, 4:5); hold(ax, 'on'); xlim(ax, [.4 2.6]); zero_line(ax, [.4 2.6]);
    for g = 1:2
        cloud(ax, g, deltaTE(grp == (g == 2)), jit(grp == (g == 2)) * 1.6, col{g}, dark{g});
    end
    style(ax, 1:2, names, '', ['\Delta ' lab '  (Test2 - Test1)']); title('Change by group');
    save_fig(f, outdir, [tag '_P3_test_pre_post']);

    % ---- P4 ----
    f = newfig([60 60 920 500]); ax = gca; hold(ax, 'on');
    zero_line(ax, [.4 nL+.6]); h = panel(ax, deltaBL, grp, jit, col, dark, false);
    style(ax, 1:nL, lv, 'Level (elastic baseline)', ['\Delta ' lab '  (Baseline2 - Baseline1)']);
    legend(h, gl, 'Location', 'best', 'Box', 'off'); title('Elastic baseline: change per level, mean \pm SD across subjects');
    save_fig(f, outdir, [tag '_P4_baseline_delta']);
end

% ======================================================================
function h = panel(ax, Y, grp, jit, col, dark, connect)
% Y: nX x nS. For every x position and group: one dot per subject + mean +- SD, groups side by side.
    nX = size(Y, 1); dodge = .19; h = zeros(1, 2);
    for g = 1:2
        idx = find(grp == (g == 2)); off = (g - 1.5) * 2 * dodge;
        if connect                                    % thin line joining each subject's values across x
            for s = idx'
                plot(ax, (1:nX) + off + jit(s), Y(:, s), '-', 'Color', col{g} + (1 - col{g}) * .6, 'LineWidth', .8, 'HandleVisibility', 'off');
            end
        end
        for k = 1:nX
            cloud(ax, k + off, Y(k, idx), jit(idx), col{g}, dark{g});
        end
        h(g) = plot(ax, NaN, NaN, 'o', 'MarkerFaceColor', col{g}, 'MarkerEdgeColor', 'w', 'MarkerSize', 8);
    end
end

function cloud(ax, x0, v, j, c, d)
% dots (light) around x0, then mean +- SD (dark) at x0
    v = v(:); j = j(:); ok = isfinite(v); v = v(ok); j = j(ok);
    if isempty(v), return; end
    plot(ax, x0 + j, v, 'o', 'MarkerFaceColor', c, 'MarkerEdgeColor', 'w', 'MarkerSize', 7, 'LineStyle', 'none', 'HandleVisibility', 'off');
    m = mean(v); if numel(v) > 1, s = std(v); else, s = 0; end
    plot(ax, [x0 x0], m + [-s s], '-', 'Color', d, 'LineWidth', 2.4, 'HandleVisibility', 'off');
    plot(ax, x0 + [-.06 .06], (m + s) * [1 1], '-', 'Color', d, 'LineWidth', 2.4, 'HandleVisibility', 'off');
    plot(ax, x0 + [-.06 .06], (m - s) * [1 1], '-', 'Color', d, 'LineWidth', 2.4, 'HandleVisibility', 'off');
    plot(ax, x0, m, 'o', 'MarkerFaceColor', d, 'MarkerEdgeColor', 'w', 'MarkerSize', 10, 'LineWidth', 1, 'HandleVisibility', 'off');
end

function zero_line(ax, xl)
    plot(ax, xl, [0 0], '-', 'Color', [.78 .78 .78], 'LineWidth', 1.2, 'HandleVisibility', 'off');
end

function style(ax, xt, xtl, xlab, ylab)
    set(ax, 'XTick', xt, 'XTickLabel', xtl, 'TickDir', 'out', 'Box', 'off', 'FontSize', 11);
    xlim(ax, [min(xt) - .6, max(xt) + .6]); xlabel(ax, xlab); ylabel(ax, ylab); grid(ax, 'on'); set(ax, 'XGrid', 'off');
end

function f = newfig(pos)
    f = figure('Position', pos, 'Color', 'w');
end

function save_fig(f, outdir, name)
    if isempty(outdir), return; end
    if ~exist(outdir, 'dir'), mkdir(outdir); end
    print(f, fullfile(outdir, [name '.png']), '-dpng', '-r200'); %close(f);
end

function m = nmean(x, dim)
    ok = isfinite(x); x(~ok) = 0; n = sum(ok, dim); m = sum(x, dim) ./ n; m(n == 0) = NaN;
end