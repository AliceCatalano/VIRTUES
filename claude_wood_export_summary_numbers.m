function claude_wood_export_summary_numbers
% claude_wood_export_summary_numbers  -  copies the result TABLES of the rerun into plain .csv files (READ-ONLY on the .mat files).
%
% WHY: the rerun log is cut short because CollisionAnalysis_Auto.m calls "diary off", so the numbers printed by
%      claude_metric_summary_numbers / claude_collision_response / claude_tssv_all_phases are not in it, and Python cannot read
%      MATLAB tables from a .mat file. The numbers are in the .mat files; this script writes them as .csv.
% OUTPUT (all in ~/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/):
%   metric_summary_numbers.csv     mean / sd / n / up / down / p per metric, group, phase  (S)
%   collision_response_table.csv    collision vs control results per signal, phase, group     (Tab)
%   tssv_change_consistency.csv    TSSV change per phase contrast                            (any table inside the file)
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_csv');  if ~isfolder(out), mkdir(out); end
src = {fullfile(root, 'Claude_outputs', 'metric_summary_numbers.mat'), ...
       fullfile(root, 'Claude_outputs', 'collision_response', 'collision_response_table.mat'), ...
       fullfile(root, 'Claude_outputs', 'tssv_phases', 'tssv_change_consistency.mat')};
for i = 1:numel(src)
    if ~isfile(src{i}), fprintf('missing: %s\n', src{i}); continue, end
    L = load(src{i});  fn = fieldnames(L);  [~, base] = fileparts(src{i});
    for k = 1:numel(fn)
        if istable(L.(fn{k}))
            f = fullfile(out, [base '.csv']);
            if k > 1, f = fullfile(out, [base '_' fn{k} '.csv']); end
            writetable(L.(fn{k}), f);  fprintf('%s  (%d rows)\n', f, height(L.(fn{k})));
        end
    end
end
% trial durations that the rerun used (perf_features), to check the Test1/Test2 windows
pf = fullfile(root, 'perf_features.mat');
if isfile(pf)
    L = load(pf);  fn = fieldnames(L);
    for k = 1:numel(fn)
        if istable(L.(fn{k})), writetable(L.(fn{k}), fullfile(out, ['perf_features_' fn{k} '.csv'])); fprintf('perf_features_%s.csv\n', fn{k}); end
    end
end
end
