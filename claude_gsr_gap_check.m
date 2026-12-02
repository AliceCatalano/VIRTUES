%% claude_gsr_gap_check.m
% Read-only. For every subject and trial: is a GSR "gap" a real data loss or a late Bluetooth delivery?
%   pc gap      = longest interval between PC arrival times (pc_time, what gsr_preprocess uses) inside the trial window
%   counter gap = longest interval of the Shimmer's own 32 kHz counter (when the sample was taken)
% A trial fails gsr_preprocess when the pc gap > cfg.max_gap_s (0.5 s). If its counter gap is ~0.1 s, nothing was lost.
% Writes <output_root>/Claude_outputs/sync_check/gsr_gap_check.mat
cfg = config();  rows = {};
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    trials = claude_trial_list(cfg, subj);
    for k = 1:numel(trials)
        tr = trials(k);
        f = fullfile(tr.dir, 'gsr.mat');  e = fullfile(tr.dir, 'events.mat');
        if ~isfile(f) || ~isfile(e), continue, end
        [a, b] = safe_trial_window(e);  if isnan(a), continue, end
        L = load(f, 'GSR');  G = L.GSR;
        if ~isfield(G, 'timestamp_shimmer') || numel(G.timestamp_shimmer) ~= numel(G.time_rel), continue, end
        tp = G.time_rel(:);  if isfield(G, 'time_unix_pc'), tp = G.time_unix_pc(:) - G.t0_unix; end
        c  = double(G.timestamp_shimmer(:));  c = c + 2^24 * cumsum([0; diff(c) < 0]);  tc = c / 32768;
        w  = tp >= a & tp <= b;  if sum(w) < 3, continue, end
        rows(end+1, :) = {subj, tr.phase, tr.level, tr.rep, max(diff(tp(w))), max(diff(tc(w)))}; %#ok<AGROW>
    end
    fprintf('%s done\n', subj);
end
T = cell2table(rows, 'VariableNames', {'subject', 'phase', 'level', 'rep', 'pc_gap_s', 'counter_gap_s'});
save(fullfile(cfg.output_root, 'Claude_outputs', 'sync_check', 'gsr_gap_check.mat'), 'T');
fail_pc = T.pc_gap_s > cfg.max_gap_s;  fail_c = T.counter_gap_s > cfg.max_gap_s;
fprintf('\n%d trials with GSR. Fail the %.1f s rule on PC arrival time: %d. On the Shimmer counter: %d (real data loss).\n', height(T), cfg.max_gap_s, sum(fail_pc), sum(fail_c));
fprintf('Largest counter gap among the trials failing on pc time: %.2f s\n', max(T.counter_gap_s(fail_pc)));
for ph = unique(T.phase)'
    q = strcmp(T.phase, ph{1});  fprintf('  %-10s %4d trials: %3d fail on pc time, %3d on the counter\n', ph{1}, sum(q), sum(fail_pc & q), sum(fail_c & q));
end
