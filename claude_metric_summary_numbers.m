%% claude_metric_summary_numbers.m
% Group numbers behind the phase plots for EVERY metric (same tables, exclusions, transforms and per-minute test values as
% claude_phase_plots_run.m), for the slide comments.
% Subject means first (each subject counts once), then mean and SD across subjects; n = subjects with data.
% Changes (Baseline2-Baseline1, Test2-Test1, Test3-Test2, L5-L1) only over subjects with both values, with how many went up / down,
% and a signed-rank p across subjects (uncorrected). log metrics: values and changes are in natural-log units.
% Writes <output_root>/Claude_outputs/metric_summary_numbers.mat
cfg = config();  r = cfg.output_root;  eye_dir = fullfile(r, 'Claude_outputs', 'eye');
list = [{'perf_features.mat', 'duration_s', '', ''; 'perf_features.mat', 'n_collisions', '', '';
         'force_vibration_features_clean.mat', 'tssv', '', 'log'; 'force_vibration_features_clean.mat', 'tssf', '', 'log';
         'eda_features_after5s.mat', 'scl_mean', '', ''; 'eda_features_after5s.mat', 'scr_freq', '', ''; 'eda_features_after5s.mat', 'scr_mean_amp_bc', '', ''};
        claude_eye_metric_list()];
per_min = {'n_collisions', 'tssv', 'tssf'};
P = load(fullfile(r, 'perf_features.mat'), 'T');  Mp = claude_metric_matrices(P.T, 'duration_s', [], 5, 10, 3);
rows = {};
for i = 1:size(list, 1)
    f = list{i, 1};  col = list{i, 2};
    p = fullfile(r, f);  if contains(f, 'nointerp'), p = fullfile(eye_dir, f); end
    L = load(p, 'T');  T = claude_apply_exclusions(L.T, f, col);
    if strcmp(list{i, 4}, 'log'), tf = @(x) log(x + 0./(x > 0)); else, tf = []; end
    M = claude_metric_matrices(T, col, tf, 5, 10, 3);
    if ismember(col, per_min)                                       % tests as per minute, like the phase plots
        [ok, loc] = ismember(M.subjects, Mp.subjects);  mins = nan(3, numel(M.subjects));  mins(:, ok) = Mp.TE(1:3, loc(ok)) / 60;
        if strcmp(list{i, 4}, 'log'), M.TE = M.TE - log(mins); else, M.TE = M.TE ./ mins; end
    end
    for g = 0:1
        q = M.grp == g;  v = struct();
        v.B1 = squeeze(mean(M.BL(:, 1, q), 1, 'omitnan'));  v.B2 = squeeze(mean(M.BL(:, 2, q), 1, 'omitnan'));
        for l = 1:5, v.(sprintf('L%d', l)) = squeeze(mean(M.TR(l, :, q), 2, 'omitnan')); end
        v.T1 = M.TE(1, q)';  v.T2 = M.TE(2, q)';  v.T3 = M.TE(3, q)';
        for k = fieldnames(v)'
            x = v.(k{1});  rows(end+1, :) = {col, g, k{1}, sum(isfinite(x)), mean(x, 'omitnan'), std(x, 'omitnan'), NaN, NaN, NaN}; %#ok<AGROW>
        end
        for d = {'B2','B1'; 'T2','T1'; 'T3','T2'; 'L5','L1'}'
            x = v.(d{1}) - v.(d{2});  x = x(isfinite(x));  pv = NaN;  if numel(x) >= 5, pv = signrank(x); end
            rows(end+1, :) = {col, g, [d{1} '-' d{2}], numel(x), mean(x), std(x), sum(x > 0), sum(x < 0), pv}; %#ok<AGROW>
        end
    end
end
S = cell2table(rows, 'VariableNames', {'metric', 'HF', 'cell', 'n', 'mean', 'sd', 'n_up', 'n_down', 'p_signrank'});
save(fullfile(r, 'Claude_outputs', 'metric_summary_numbers.mat'), 'S');
for i = 1:height(S)
    fprintf('%-20s %s %-6s n=%2d mean=%9.4g sd=%8.3g up=%3g down=%3g p=%.3g\n', S.metric{i}, char('N' + (S.HF(i) == 1) * ('H' - 'N')), S.cell{i}, S.n(i), S.mean(i), S.sd(i), S.n_up(i), S.n_down(i), S.p_signrank(i));
end
