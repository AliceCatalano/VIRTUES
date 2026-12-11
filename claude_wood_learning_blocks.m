% claude_wood_learning_blocks  -  learning between repetitions that show the SAME shape orientation, all five levels   (standalone script, new file)
%
% RUN:  cd ~/VIRTUES;  claude_wood_learning_blocks
% WHY:  repetitions of a level show different orientations (same order for everybody), so a curve over repetitions 1..10 mixes practice with a
%       new orientation.
% ORIENTATION GROUPS, third version: read again from the stereo images of the ROS workspace (acat_ws/src/hi_decklink_ros2/Examples, LevelXRepY_left/right.png;
% left and right eye show the same shape) and NOT from ~/Desktop/Examples. "Tip" / "left" / "right" are as seen in the picture. PLEASE CHECK THEM:
%   L1 line       : horizontal 1 2 3 | vertical 4 5 | diagonal \ 6 8 9 | diagonal / 7 10
%   L2 triangle   : tip up 1 6 8 | tip down 2 5 9 | tip right 3 10 | tip left 4 7           (6, 8 and 3, 10 and 4, 7 are right-angled, same tip direction)
%   L3 four sides : square 1 2 3 4 5 6 | large diamond 7 8                                  (9 = parallelogram \, 10 = parallelogram /: left out)
%   L4 pentagon   : tip right 1 4 | tip left 2 3 10 | tip up 5 6 | tip down 7 8             (9 = skewed pentagon, apex up but not symmetric: left out)
%   L5 crossed    : flat edges top and bottom 1-6 | flat edges left and right 7-10
% WHAT
%  A. per subject and level, one straight-line fit:  value = (own starting value of each orientation group) + slope x repetition number.
%     The slope is therefore learning BETWEEN repetitions of the same orientation only. In % per repetition (time, collisions: of the
%     subject's mean; TSSV, TSSF: slope of the log values x 100). Mean, 95 % CI, signed-rank against 0; NHF vs HF rank-sum.
%  B. level 4 only: the two shapes shown twice on exactly the same pegs (rep 3 -> 10, rep 4 -> 9): second minus first showing, per subject.
% LIMITS: the position on the board differs between repetitions of a group (except in B). "Later" also means more time in the session.
%         Nothing is corrected for multiple tests.
% WRITES Analysis_synced/claude_wood_learning/orientation_slopes.csv, orientation_identical.csv, fig4_learning_within_orientation.png

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_learning');  if ~isfolder(out), mkdir(out); end
groups = {{[1 2 3], [4 5], [6 8 9], [7 10]}
          {[1 6 8], [2 5 9], [3 10], [4 7]}
          {[1 2 3 4 5 6], [7 8]}
          {[1 4], [2 3 10], [5 6], [7 8]}
          {1:6, 7:10}};
metrics = {'perf_features.mat', 'duration_s', 'Completion time', '';  'perf_features.mat', 'n_collisions', 'Collisions per trial', ''
           'force_vibration_features_clean.mat', 'tssv', 'log TSSV', 'log';  'force_vibration_features_clean.mat', 'tssf', 'log TSSF', 'log'};
col_g = [55 138 221; 212 83 126] / 255;
marks = {'o', 's', '^', 'd'};                    % one marker per orientation group
rows = {};   rows_id = {};
fig = figure('Position', [50 50 1700 1100], 'Color', 'w');
for i = 1:4
    L = load(fullfile(root, metrics{i, 1}), 'T');   T = claude_apply_exclusions(L.T, metrics{i, 1}, metrics{i, 2});
    islog = strcmp(metrics{i, 4}, 'log');
    if islog, tf = @(x) log(x + 0 ./ (x > 0)); else, tf = []; end
    M = claude_metric_matrices(T, metrics{i, 2}, tf, 5, 10, 3);
    nS = numel(M.grp);
    for l = 1:5
        G = groups{l};   ng = numel(G);
        subplot(4, 5, (i - 1) * 5 + l);  hold on
        for k = 1:ng                              % a line joins only repetitions of the same orientation
            r = G{k}(:);
            for g = 0:1
                Y = reshape(M.TR(l, r, M.grp == g), numel(r), []);
                plot(r + (g - 0.5) * 0.15, mean(Y, 2, 'omitnan'), ['-' marks{k}], 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'MarkerSize', 5, 'LineWidth', 1);
            end
        end
        xlim([0.5 10.5]);  xlabel('repetition');
        if i == 1, title(sprintf('Level %d', l)); end
        if l == 1, ylabel(metrics{i, 3}); end
        % A. one common slope with a separate starting value per orientation
        reps = [G{:}]';   D = zeros(numel(reps), ng);   c = 0;
        for k = 1:ng, D(c + (1:numel(G{k})), k) = 1;  c = c + numel(G{k}); end
        sl = nan(nS, 1);
        for s = 1:nS
            y = reshape(M.TR(l, reps, s), [], 1);   ok = isfinite(y);
            X = [D(ok, :), reps(ok)];   X = X(:, any(X, 1));          % drop an orientation without any value
            if sum(ok) < size(X, 2) + 2 || rank(X) < size(X, 2), continue, end
            b = X \ y(ok);
            if islog, scale = 100; else, scale = 100 / mean(y(ok)); end
            if isfinite(scale), sl(s) = scale * b(end); end
        end
        v = sl(isfinite(sl));   n = numel(v);   h = tinv(0.975, n - 1) * std(v) / sqrt(n);
        rows(end+1, :) = {metrics{i, 3}, l, n, mean(v), mean(v) - h, mean(v) + h, signrank(v), ...
            mean(sl(~M.grp), 'omitnan'), mean(sl(M.grp), 'omitnan'), ranksum(sl(~M.grp & isfinite(sl)), sl(M.grp & isfinite(sl)))}; %#ok<SAGROW>
    end
    % B. identical shape on identical pegs (level 4)
    for pr = zeros(0, 2)'   % (switched off: with the third reading of the images no pair of level-4 repetitions is verified to be the SAME shape on the SAME pegs)
        d = reshape(M.TR(4, pr(2), :) - M.TR(4, pr(1), :), [], 1);
        v = d(isfinite(d));
        rows_id(end+1, :) = {metrics{i, 3}, pr(1), pr(2), numel(v), mean(v), sum(v < 0), sum(v > 0), signrank(v), ...
            ranksum(d(~M.grp & isfinite(d)), d(M.grp & isfinite(d)))}; %#ok<SAGROW>
    end
end
S = cell2table(rows, 'VariableNames', {'metric', 'level', 'n', 'slope_pct_per_rep', 'CI95_low', 'CI95_high', 'p_vs_0', 'slope_NHF', 'slope_HF', 'p_NHF_vs_HF'});
if isempty(rows_id), rows_id = cell(0, 9); end
I = cell2table(rows_id, 'VariableNames', {'metric', 'first_rep', 'second_rep', 'n', 'mean_change', 'n_lower', 'n_higher', 'p_vs_0', 'p_NHF_vs_HF'});
writetable(S, fullfile(out, 'orientation_slopes.csv'));
writetable(I, fullfile(out, 'orientation_identical.csv'));
disp(S);   fprintf('Identical shape on the same pegs, level 4 (second minus first showing; log units for TSSV and TSSF)\n');   disp(I);
exportgraphics(fig, fullfile(out, 'fig4_learning_within_orientation.png'), 'Resolution', 150);
fprintf('Blue = NHF, pink = HF; one marker shape per orientation.  Files in %s\n', out);
