% claude_wood_scl_raw_by_phase  -  skin conductance level (SCL) of the six phases WITHOUT any normalisation   (standalone script, new file)
%
% RUN:  cd ~/VIRTUES;  claude_wood_scl_raw_by_phase
% WHY:  the figure of claude_wood_scl_by_phase.m shows SCL MINUS each subject's own resting state. Here the values are the plain SCL in uS
%       (scl_mean of eda_features_after5s: first 5 s of each trial left out, usual bad-trial exclusions). Nothing is subtracted, neither the
%       resting state nor Baseline1.
% PHASES AND SUBJECTS: exactly as claude_wood_scl_by_phase.m: Baseline1, Test1, Training, Baseline2, Test2, Test3; baselines and Training = mean of
%       their trials; only subjects with a value in ALL six phases, so that every point is the same people.
% WHAT: mean +- standard error per phase for NHF (blue) and HF (purple), the colours of slide 4 of the final deck; HF vs NHF per phase with a
%       rank-sum test (uncorrected). Printed and written to csv.
% LIMITS: without the subtraction, the differences between people at the start remain in the plot (people differ a lot in their absolute SCL).
% WRITES  Analysis_synced/claude_wood_final/scl_raw_by_phase.png, scl_raw_by_phase.csv

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_final');  if ~isfolder(out), mkdir(out); end
L = load(fullfile(root, 'eda_features_after5s.mat'), 'T');   T = claude_apply_exclusions(L.T, 'eda_features_after5s.mat', 'scl_mean');
M = claude_metric_matrices(T, 'scl_mean', [], 5, 10, 3);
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
S = cell2table(rows, 'VariableNames', {'phase', 'SCL_NHF', 'SCL_HF', 'HF_minus_NHF', 'p_rank_sum'});
disp(S);   writetable(S, fullfile(out, 'scl_raw_by_phase.csv'));
col_g = [42 99 190; 142 63 160] / 255;
fig = figure('Position', [50 50 900 530], 'Color', 'w');   hold on
for g = 0:1
    X = V(hf == g, :);
    errorbar((1:6) + (g - 0.5) * 0.12, mean(X, 1), std(X, 0, 1) / sqrt(size(X, 1)), '-o', 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'LineWidth', 1.8);
end
set(gca, 'XTick', 1:6, 'XTickLabel', names, 'Box', 'off');  xlim([0.6 6.4]);  ylabel('Skin conductance level, SCL (uS)');
legend({'NHF', 'HF'}, 'Location', 'northwest');
exportgraphics(fig, fullfile(out, 'scl_raw_by_phase.png'), 'Resolution', 150);
fprintf('Files in %s\n', out);
