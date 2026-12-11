% claude_wood_scl_by_phase  -  do the groups separate in SCL when the haptic feedback starts and merge when it is swapped?   (standalone script, new file)
%
% RUN:  cd ~/VIRTUES;  claude_wood_scl_by_phase
% WHY:  the SCL panels of the collision-response figure contain DIFFERENT subjects in every phase (only those with isolated collisions:
%       7 to 23 per group). Here every phase uses the SAME subjects, whole-trial SCL.
% VALUE: scl_mean_bc of eda_features_after5s = trial SCL minus the subject's OWN RESTING-STATE reference (first resting state, seconds 5-15),
%       usual exclusions. (First version subtracted Baseline1, a task, which was wrong.)
% PHASE ORDER: Baseline1, Test1, Training, Baseline2, Test2, Test3.
% FEEDBACK: HF only in Training; NHF only in Test3.
% WHAT: per subject one value per phase (baselines and training = mean of their trials). HF vs NHF per phase (rank-sum).
%       Change from Training to Test3 (and Test2 to Test3) per subject, NHF vs HF: if feedback raises SCL, NHF (switched on) should rise clearly
%       more than HF (switched off).
% LIMITS: Test3 is also later in the session and longer than the other trials; SCL tends to drift upward with time in both groups.
% WRITES Analysis_synced/claude_wood_learning/scl_by_phase.csv and fig5_scl_by_phase.png

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_learning');  if ~isfolder(out), mkdir(out); end
L = load(fullfile(root, 'eda_features_after5s.mat'), 'T');   T = claude_apply_exclusions(L.T, 'eda_features_after5s.mat', 'scl_mean_bc');
M = claude_metric_matrices(T, 'scl_mean_bc', [], 5, 10, 3);
nS = numel(M.grp);
names = {'Baseline1', 'Test1', 'Training', 'Baseline2', 'Test2', 'Test3'};
V = [reshape(mean(M.BL(:, 1, :), 1, 'omitnan'), nS, 1), M.TE(1, :)', reshape(mean(mean(M.TR, 2, 'omitnan'), 1, 'omitnan'), nS, 1), ...
     reshape(mean(M.BL(:, 2, :), 1, 'omitnan'), nS, 1), M.TE(2, :)', M.TE(3, :)'];
keep = all(isfinite(V), 2);   V = V(keep, :);   hf = M.grp(keep);
fprintf('Subjects with all six phases: NHF %d, HF %d\n\n', sum(~hf), sum(hf));
rows = {};
for k = 1:6
    rows(end+1, :) = {names{k}, mean(V(~hf, k)), mean(V(hf, k)), mean(V(hf, k)) - mean(V(~hf, k)), ranksum(V(~hf, k), V(hf, k))}; %#ok<SAGROW>
end
S = cell2table(rows, 'VariableNames', {'phase', 'rest_NHF', 'rest_HF', 'HF_minus_NHF', 'p'});
disp(S);   writetable(S, fullfile(out, 'scl_by_phase.csv'));
fprintf('TEST OF THE IDEA (positive = SCL rose)\n');
for from = [3 5]
    ch = V(:, 6) - V(:, from);
    fprintf('  %s -> Test3:  NHF (feedback switched on) %+.2f uS,  HF (switched off) %+.2f uS,  rank-sum p = %.3g\n', ...
        names{from}, mean(ch(~hf)), mean(ch(hf)), ranksum(ch(~hf), ch(hf)));
end
col_g = [55 138 221; 212 83 126] / 255;
fig = figure('Position', [50 50 900 500], 'Color', 'w');   hold on
for g = 0:1
    X = V(hf == g, :);
    errorbar((1:6) + (g - 0.5) * 0.12, mean(X, 1), std(X, 0, 1) / sqrt(size(X, 1)), '-o', 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'LineWidth', 1.5);
end
yline(0, 'k:', 'HandleVisibility', 'off');
set(gca, 'XTick', 1:6, 'XTickLabel', names);  xlim([0.6 6.4]);  ylabel('SCL minus own resting state (uS)');
legend({'NHF', 'HF'}, 'Location', 'northwest');
exportgraphics(fig, fullfile(out, 'fig5_scl_by_phase.png'), 'Resolution', 150);
fprintf('Files in %s\n', out);
