%% claude_scatter_numbers.m
% How strongly each metric follows trial duration and collisions per minute, across subjects (the duration / collision scatter plots).
% Per panel (Baseline1/2 mean over levels, training level means, Test1/2): Spearman r across subjects, both groups pooled.
% Uses the same tables, exclusions and transforms as the plots. Writes Claude_outputs/scatter_numbers.mat
cfg = config();  r = cfg.output_root;  eye_dir = fullfile(r, 'Claude_outputs', 'eye');
list = claude_all_metric_list();
P = load(fullfile(r, 'perf_features.mat'), 'T');  P = P.T;
Pc = P;  Pc.coll_per_min = P.n_collisions ./ (P.duration_s / 60);  Pc = claude_apply_exclusions(Pc, 'perf_features.mat', 'coll_per_min');
D = claude_metric_matrices(P, 'duration_s', [], 5, 10, 3);  C = claude_metric_matrices(Pc, 'coll_per_min', [], 5, 10, 3);
panels = {'B1', 'B2', 'L1', 'L2', 'L3', 'L4', 'L5', 'T1', 'T2'};
rows = {};
for i = 1:size(list, 1)
    f = list{i, 1};  col = list{i, 2};
    p = fullfile(r, f);  if contains(f, 'nointerp'), p = fullfile(eye_dir, f); end
    L = load(p, 'T');  T = claude_apply_exclusions(L.T, f, col);
    if strcmp(list{i, 4}, 'log'), tf = @(x) log(x + 0./(x > 0)); else, tf = []; end
    M = claude_metric_matrices(T, col, tf, 5, 10, 3);
    [ok, loc] = ismember(M.subjects, D.subjects);
    for k = 1:numel(panels)
        y = pick(M, panels{k});  xd = nan(size(y));  xc = xd;
        xd(ok) = pick(D, panels{k}, loc(ok));  xc(ok) = pick(C, panels{k}, loc(ok));
        q = isfinite(y) & isfinite(xd);  rd = NaN;  if sum(q) > 5, rd = corr(y(q), xd(q), 'type', 'Spearman'); end
        q = isfinite(y) & isfinite(xc);  rc = NaN;  if sum(q) > 5, rc = corr(y(q), xc(q), 'type', 'Spearman'); end
        rows(end+1, :) = {col, panels{k}, sum(q), rd, rc}; %#ok<AGROW>
    end
end
S = cell2table(rows, 'VariableNames', {'metric', 'panel', 'n', 'r_duration', 'r_coll_per_min'});
save(fullfile(r, 'Claude_outputs', 'scatter_numbers.mat'), 'S');
for m = unique(S.metric, 'stable')'
    q = strcmp(S.metric, m{1});
    fprintf('%-20s r(duration) %s | r(coll/min) %s\n', m{1}, sprintf('%5.2f', S.r_duration(q)), sprintf('%5.2f', S.r_coll_per_min(q)));
end

function y = pick(M, pn, idx)
if nargin < 3, idx = 1:numel(M.subjects); end
switch pn(1)
    case 'B', y = squeeze(mean(M.BL(:, str2double(pn(2)), idx), 1, 'omitnan'));
    case 'L', y = squeeze(mean(M.TR(str2double(pn(2)), :, idx), 2, 'omitnan'));
    case 'T', y = M.TE(str2double(pn(2)), idx)';
end
y = y(:);
end
