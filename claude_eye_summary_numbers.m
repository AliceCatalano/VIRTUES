%% claude_eye_summary_numbers.m
% Group numbers behind the eye phase plots, for the slide comments. Same tables, exclusions and matrices as the plots.
% Subject means first (each subject counts once), then mean and SD across subjects; n = subjects with data.
% Paired change (Baseline2 - Baseline1, Test2 - Test1, Test3 - Test2) only over subjects with both values; sign test count.
% Writes <output_root>/Claude_outputs/eye/eye_summary_numbers.mat and prints the table.
cfg = config();  r = cfg.output_root;  eye_dir = fullfile(r, 'Claude_outputs', 'eye');
list = claude_eye_metric_list();
rows = {};
for i = 1:size(list, 1)
    f = list{i, 1};  col = list{i, 2};
    p = fullfile(r, f);  if contains(f, 'nointerp'), p = fullfile(eye_dir, f); end
    L = load(p, 'T');  T = claude_apply_exclusions(L.T, f, col);
    M = claude_metric_matrices(T, col, [], 5, 10, 3);
    for g = 0:1
        q = M.grp == g;
        v = struct();
        v.B1 = squeeze(mean(M.BL(:, 1, q), 1, 'omitnan'));
        v.B2 = squeeze(mean(M.BL(:, 2, q), 1, 'omitnan'));
        for l = 1:5
            v.(sprintf('L%d', l))     = squeeze(mean(M.TR(l, :, q), 2, 'omitnan'));
            v.(sprintf('L%d_r1', l))  = squeeze(M.TR(l, 1, q));
            v.(sprintf('L%d_r10', l)) = squeeze(M.TR(l, 10, q));
        end
        v.T1 = M.TE(1, q)';  v.T2 = M.TE(2, q)';  v.T3 = M.TE(3, q)';
        fn = fieldnames(v);
        for k = 1:numel(fn)
            x = v.(fn{k});
            rows(end+1, :) = {col, g, fn{k}, sum(isfinite(x)), mean(x, 'omitnan'), std(x, 'omitnan'), NaN, NaN}; %#ok<AGROW>
        end
        for d = {'B2','B1'; 'T2','T1'; 'T3','T2'; 'L5','L1'}'
            x = v.(d{1}) - v.(d{2});
            rows(end+1, :) = {col, g, [d{1} '-' d{2}], sum(isfinite(x)), mean(x, 'omitnan'), std(x, 'omitnan'), sum(x > 0), sum(x < 0)}; %#ok<AGROW>
        end
    end
end
S = cell2table(rows, 'VariableNames', {'metric', 'HF', 'cell', 'n', 'mean', 'sd', 'n_up', 'n_down'});
save(fullfile(eye_dir, 'eye_summary_numbers.mat'), 'S');
format short g;  disp(S);
