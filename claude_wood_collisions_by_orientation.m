% claude_wood_collisions_by_orientation  -  collisions per trial and the ORIENTATION of the shape, all five levels   (standalone script, new file)
%
% RUN:  cd ~/VIRTUES;  claude_wood_collisions_by_orientation
% WHY:  in Training the repetitions of one level show the shape in different orientations (same order for everybody). The learning curve of the
%       collisions therefore mixes practice with orientation. This figure shows the collisions of every repetition with the ORIENTATION marked, and
%       the mean collisions of each orientation, so that one can see whether some orientations are simply harder.
% ORIENTATION GROUPS: the same as claude_wood_learning_blocks.m, read from the stereo images in acat_ws/src/hi_decklink_ros2/Examples (third reading):
%   L1 line       : horizontal 1 2 3 | vertical 4 5 | diagonal \ 6 8 9 | diagonal / 7 10
%   L2 triangle   : tip up 1 6 8 | tip down 2 5 9 | tip right 3 10 | tip left 4 7
%   L3 four sides : square 1-6 | large diamond 7 8                                          (9, 10 = parallelograms, left out)
%   L4 pentagon   : tip right 1 4 | tip left 2 3 10 | tip up 5 6 | tip down 7 8             (9 = skewed pentagon, left out)
%   L5 crossed    : flat edges top and bottom 1-6 | flat edges left and right 7-10
% DATA: perf_features.mat, n_collisions, with the usual exclusions (claude_apply_exclusions: s16N has no collision counts). Training trials only.
%       A value is the collision count of one trial; a subject's value for one repetition is the mean of his/her trials of that cell.
% WHAT
%   TOP ROW    one panel per level: mean collisions per trial at each repetition 1..10, blue = NHF, purple = HF (the colours of slide 4 of the
%              final deck). A line joins only repetitions of the SAME orientation; one marker shape per orientation.
%   BOTTOM ROW mean collisions per trial in each orientation (mean over the repetitions of that orientation, then over subjects), bars +- standard
%              error over subjects, NHF and HF side by side.
%   STATISTIC  per level, Friedman test across the orientations of that level, on the subjects who have a value in every orientation, both groups
%              pooled (the two groups are not compared here). Written to the csv and printed.
% LIMITS: orientation is not randomised: every subject sees the same order, so an orientation is also "a particular moment of the training" and a
%         particular position on the board. A difference between orientations can therefore also be practice or position. Not corrected for 5 tests.
% WRITES  Analysis_synced/claude_wood_final/collisions_by_orientation.png, collisions_by_orientation.csv

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_final');  if ~isfolder(out), mkdir(out); end
groups = {{[1 2 3], [4 5], [6 8 9], [7 10]}
          {[1 6 8], [2 5 9], [3 10], [4 7]}
          {[1 2 3 4 5 6], [7 8]}
          {[1 4], [2 3 10], [5 6], [7 8]}
          {1:6, 7:10}};
labels = {{'horizontal', 'vertical', 'diagonal \', 'diagonal /'}
          {'tip up', 'tip down', 'tip right', 'tip left'}
          {'square', 'large diamond'}
          {'tip right', 'tip left', 'tip up', 'tip down'}
          {'flat top+bottom', 'flat left+right'}};
shapes = {'Line', 'Triangle', 'Four sides', 'Pentagon', 'Crossed shape'};
marks  = {'o', 's', '^', 'd'};
col_g  = [42 99 190; 142 63 160] / 255;                 % NHF, HF: the colours of slide 4

L = load(fullfile(root, 'perf_features.mat'), 'T');
T = claude_apply_exclusions(L.T, 'perf_features.mat', 'n_collisions');
M = claude_metric_matrices(T, 'n_collisions', [], 5, 10, 3);          % M.TR(level, repetition, subject), M.grp = true for HF
nS = numel(M.grp);
fprintf('Subjects: %d (NHF %d, HF %d); training collisions per trial, all trials of the usable subjects\n', nS, sum(~M.grp), sum(M.grp));

fig = figure('Position', [50 50 1800 850], 'Color', 'w');
rows = {};
for l = 1:5
    G = groups{l};   ng = numel(G);
    % ---- top: per repetition, line only inside an orientation
    subplot(2, 5, l);  hold on
    hh = gobjects(1, ng);
    for k = 1:ng
        r = G{k}(:);
        for g = 0:1
            Y = reshape(M.TR(l, r, M.grp == g), numel(r), []);
            h = plot(r + (g - 0.5) * 0.15, mean(Y, 2, 'omitnan'), ['-' marks{k}], 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'MarkerSize', 6, 'LineWidth', 1.4);
            if g == 0, hh(k) = plot(NaN, NaN, ['-' marks{k}], 'Color', [0.35 0.35 0.35], 'MarkerFaceColor', [0.35 0.35 0.35]); end  %#ok<NASGU>
        end
    end
    xlim([0.5 10.5]);  xlabel('repetition');  title(sprintf('Level %d: %s', l, shapes{l}));  set(gca, 'XTick', 1:10);
    if l == 1, ylabel('collisions per trial'); end
    legend(hh, labels{l}, 'Location', 'northeast', 'FontSize', 8);
    % ---- bottom: mean per orientation
    V = nan(nS, ng);
    for k = 1:ng, V(:, k) = reshape(mean(M.TR(l, G{k}, :), 2, 'omitnan'), nS, 1); end
    subplot(2, 5, 5 + l);  hold on
    for g = 0:1
        X = V(M.grp == g, :);
        m = mean(X, 1, 'omitnan');   se = std(X, 0, 1, 'omitnan') ./ sqrt(sum(isfinite(X), 1));
        xb = (1:ng) + (g - 0.5) * 0.36;
        bar(xb, m, 0.34, 'FaceColor', col_g(g + 1, :), 'EdgeColor', 'none');
        errorbar(xb, m, se, 'k.', 'LineWidth', 1, 'CapSize', 4);
    end
    set(gca, 'XTick', 1:ng, 'XTickLabel', labels{l});  xlim([0.4 ng + 0.6]);
    if l == 1, ylabel('collisions per trial (mean of subjects)'); end
    complete = all(isfinite(V), 2);
    p = NaN;   if ng > 2 && sum(complete) > 3, p = friedman(V(complete, :), 1, 'off'); end
    if ng == 2 && sum(complete) > 3, p = signrank(V(complete, 1), V(complete, 2)); end      % two orientations: Friedman = sign test; signed-rank used instead
    for k = 1:ng
        rows(end+1, :) = {l, shapes{l}, labels{l}{k}, mat2str(G{k}), sum(isfinite(V(:, k))), mean(V(~M.grp, k), 'omitnan'), mean(V(M.grp, k), 'omitnan'), mean(V(:, k), 'omitnan'), sum(complete), p}; %#ok<SAGROW>
    end
    title(sprintf('%d subjects with all orientations, p = %.3g', sum(complete), p), 'FontSize', 9);
end
sgtitle('Collisions per trial in Training. Top: per repetition (a line joins only repetitions with the same orientation). Bottom: mean per orientation. Blue = NHF, purple = HF.');
S = cell2table(rows, 'VariableNames', {'level', 'shape', 'orientation', 'repetitions', 'n_subjects', 'mean_NHF', 'mean_HF', 'mean_all', 'n_complete', 'p_across_orientations'});
writetable(S, fullfile(out, 'collisions_by_orientation.csv'));
disp(S);
exportgraphics(fig, fullfile(out, 'collisions_by_orientation.png'), 'Resolution', 150);
fprintf('Files in %s\n', out);
