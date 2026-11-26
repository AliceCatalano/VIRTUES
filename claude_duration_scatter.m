function claude_duration_scatter(M, D, label, outdir, tag, xlab, suffix)
% Metric vs trial duration, one dot per subject (display only).
%   M  struct from claude_metric_matrices for the metric
%   D  struct from claude_metric_matrices for the x variable (duration_s by default; subjects are matched by name)
%   xlab, suffix  optional x-axis label and file-name suffix (defaults: 'Duration (s)', 'vs_duration')
% One figure: rows = pre (Baseline1 | Test1), Training (subject mean over reps), post (Baseline2 | Test2);
% columns = L1..L5 and Test (Test1 top, Test3 middle, Test2 bottom; Test3 needs nT = 3 in claude_metric_matrices). Colour = group. Line = per-group least-squares fit, same colour (display only, no statistics).
    if nargin < 4, outdir = ''; end
    if nargin < 5 || isempty(tag), tag = 'metric'; end
    if nargin < 6 || isempty(xlab), xlab = 'Duration (s)'; end
    if nargin < 7 || isempty(suffix), suffix = 'vs_duration'; end
    lab = strrep(label, '_', '\_');
    CN = [64 96 179]/255; CH = [139 82 168]/255; col = {CN, CH}; dark = {CN*.55, CH*.55}; names = {'NHF','HF'};
    [~, ia] = ismember(M.subjects, D.subjects); ok = ia > 0;         % align duration to the metric's subjects
    nS = numel(M.subjects); [nL, ~, ~] = size(M.TR);
    grp = logical(M.grp(:));
    al = @(A) alignS(A, ia, ok, nS);                                  % reorder last dim to metric subjects
    mTR = reshape(nmean(M.TR, 2), nL, nS);  dTR = al(reshape(nmean(D.TR, 2), nL, numel(D.subjects)));
    mB1 = reshape(M.BL(:,1,:), nL, nS);     dB1 = al(reshape(D.BL(:,1,:), nL, numel(D.subjects)));
    mB2 = reshape(M.BL(:,2,:), nL, nS);     dB2 = al(reshape(D.BL(:,2,:), nL, numel(D.subjects)));
    mT = M.TE;                               dT = al(D.TE);
    X = {[dB1; dT(1,:)], dTR, [dB2; dT(2,:)]}; Y = {[mB1; mT(1,:)], mTR, [mB2; mT(2,:)]};   % each (nL+1) x nS
    rows = {'Pre (Baseline1 / Test1)', 'Training (mean of reps)', 'Post (Baseline2 / Test2)'};
    testnames = {'Test1 (pre)', 'Test3 (fixed 180 s)', 'Test2 (post)'};
    cols = [arrayfun(@(k) sprintf('L%d', k), 1:nL, 'UniformOutput', false) {'Test'}];
    f = figure('Position', [40 40 1650 850], 'Color', 'w');
    for r = 1:3
        for c = 1:nL+1
            ax = subplot(3, nL+1, (r-1)*(nL+1) + c); hold(ax, 'on');
            if r == 2 && c == nL+1                                          % Training row has no Test column: use the slot for Test3
                if size(mT, 1) < 3, axis(ax, 'off'); continue; end
                x = dT(3, :)'; y = mT(3, :)';
            else
                x = X{r}(c, :)'; y = Y{r}(c, :)';
            end
            h = zeros(1, 2);
            for g = 1:2
                i = (grp == (g == 2)) & isfinite(x) & isfinite(y);
                if ~any(i), h(g) = plot(ax, NaN, NaN, 'o', 'MarkerFaceColor', col{g}, 'LineStyle', 'none'); continue, end   % nobody valid in this panel
                h(g) = plot(ax, x(i), y(i), 'o', 'MarkerFaceColor', col{g}, 'MarkerEdgeColor', 'w', 'MarkerSize', 6, 'LineStyle', 'none');
                if sum(i) >= 3 && max(x(i)) > min(x(i))      % per-group least-squares line, same colour as the group
                    p = polyfit(x(i), y(i), 1); xx = [min(x(i)) max(x(i))];
                    plot(ax, xx, polyval(p, xx), '-', 'Color', col{g}, 'LineWidth', 2, 'HandleVisibility', 'off');
                end
            end
            if r == 1 && c == 1, legend(h, names, 'Location', 'northwest', 'Box', 'off'); end
            set(ax, 'TickDir', 'out', 'Box', 'off', 'FontSize', 9); grid(ax, 'on');
            if r == 1 && c <= nL, title(ax, cols{c}); end
            if c == nL+1, title(ax, testnames{r}); end
            if c == 1, ylabel(ax, {rows{r}, lab}); end
            if r == 3, xlabel(ax, xlab); end
        end
    end
    if ~isempty(outdir)
        if ~exist(outdir, 'dir'), mkdir(outdir); end
        print(f, fullfile(outdir, [tag '_' suffix '.png']), '-dpng', '-r170'); close(f);
    end
end

function B = alignS(A, ia, ok, nS)
% A: k x nSd (duration subjects) -> k x nS in the metric's subject order; unmatched = NaN
    B = nan(size(A, 1), nS); B(:, ok) = A(:, ia(ok));
end

function m = nmean(x, dim)
    ok = isfinite(x); x(~ok) = 0; n = sum(ok, dim); m = sum(x, dim) ./ n; m(n == 0) = NaN;
end