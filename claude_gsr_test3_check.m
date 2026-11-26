%% claude_gsr_test3_check.m
% Why do some subjects have no Test3 skin-conductance row? Runs the core gsr_preprocess on each Test3 file and prints the reason.
% gap_at_s = seconds after the window start where the largest gap begins (the window is the trial, so it is inside the trial).
% Writes nothing. gsr_preprocess stops a trial when it has < 20 samples in the window or a recording gap > cfg.max_gap_s.

cfg = config();
fprintf('%-14s %-9s %-9s %-9s %-9s %-10s %s\n', 'subject', 'n_window', 'win_s', 'n_gaps', 'max_gap_s', 'gap_at_s', 'result');
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    d = fullfile(cfg.data_root, subj, 'Test3');
    if ~isfile(fullfile(d, 'gsr.mat')), fprintf('%-14s %-10s\n', subj, 'MISSING'); continue, end
    [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
    G = load(fullfile(d, 'gsr.mat'), 'GSR');
    t = G.GSR.time_rel(:);   raw = G.GSR.GSR_ohm(:);
    t = t(isfinite(raw) & raw > 0);   t = t(t >= a & t <= b);
    [gap, i] = max(diff(t));   if isempty(gap), gap = NaN;  i = 1; end
    n_gaps = sum(diff(t) > cfg.max_gap_s);                % gaps above the core limit, inside the trial window
    gap_at = t(i) - a;                                    % where the largest gap starts, seconds after the window start
    try
        gsr_preprocess(fullfile(d, 'gsr.mat'), cfg, a, b);   res = 'ok';
    catch ME
        res = ME.message;
    end
    if ~strcmp(res, 'ok'), fprintf('%-14s %-9d %-9.0f %-9d %-9.2f %-10.1f %s\n', subj, numel(t), b - a, n_gaps, gap, gap_at, res); end
end
fprintf('(only subjects that fail are listed)\n');
