% claude_wood_check_collision_intensity_all  -  can the feedback actuator leak into the audio collision detector?  (read-only, new file)
%
% WHY: claude_wood_extra_tests.m (test E) looked only at collisions that passed the ISOLATION rule of the saccade analysis. If the actuator
%      leaked into the detector, the false detections would come in bursts while it vibrates, and isolation removes bursts. Also 0 % of events
%      below 0.03 g in every phase looks like a detection floor. So here: ALL detected collisions of every trial, no isolation.
%
% WHAT IT DOES, per subject and trial (Training, Test1, Test2, Test3)
%   - reads collision_results.mat (collision_rel = time of each detected collision, peak_accel_g = its intensity, as in the rerun)
%   - keeps the collisions inside the trial window of the rerun: the window end comes from safe_trial_window (END event); the window START is
%     END - duration_s, using the duration the rerun stored in perf_features.mat (so Test1/Test2 use the corrected first-press windows,
%     which the repo version of safe_trial_window would not give; ASSUMPTION: perf_features duration_s = t_end - t_start of the rerun).
%   - per trial: n, median g, 10th percentile g, minimum g, fraction below 0.05 / 0.1 / 0.2 g, and BURSTS = fraction of collisions that have
%     another collision within 1 s (before or after).
%   Then per group and phase: mean over subjects of these numbers (each subject counts once), and the test that matters:
%   Test3 - mean(Test1, Test2) per subject, NHF (feedback ON in Test3) vs HF (OFF in Test3), rank-sum test of the difference between groups.
%   If the actuator leaked, NHF should show MORE bursts and MORE low-intensity detections in Test3 than HF.
%
% g is NOT used for trials/subjects on the accelerometer exclusion list (accel_exclusion_lists.mat); bursts are.
%
% Also prints the smallest g of ANY detected collision (a floor at the detector threshold would show up as a hard lower limit).
% OUTPUT: ~/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/extra_tests/E2_*.csv and E2_report.txt

root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_csv', 'extra_tests');  if ~isfolder(out), mkdir(out); end
rep  = fopen(fullfile(out, 'E2_report.txt'), 'w');
P = @(varargin) say(rep, varargin{:});
cfg = config();  cfg.data_root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
L = load(fullfile(root, 'perf_features.mat'), 'T');  PF = L.T;
% Accelerometer (NIDAQ) exclusions of your pipeline (accel_exclusion_list.m): subjects whose NIDAQ signal is noise, and single acquisitions.
% They drop out of every g statistic below (g comes from the NIDAQ). They stay in the time-based burst numbers, because those use the audio only.
X = load(fullfile(root, 'accel_exclusion_lists.mat'), 'tssv_subj_excl', 'tssv_acq_excl');

rows = {};   allg = [];
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    if strcmp(subj, 'subject_s16N'), continue, end                       % collision counts are an artifact (as in every script)
    trials = claude_trial_list(cfg, subj);
    for tr = 1:numel(trials)
        ph = trials(tr).phase;
        if ~ismember(ph, {'Training', 'Test1', 'Test2', 'Test3'}), continue, end
        d = trials(tr).dir;
        if ~isfile(fullfile(d, 'collision_results.mat')) || ~isfile(fullfile(d, 'events.mat')), continue, end
        if strcmp(ph, 'Training'), pphase = sprintf('level_L%d', trials(tr).level); acq = sprintf('rep_%02d', trials(tr).rep);
        else, pphase = ph; acq = 'main'; end
        i = strcmp(string(PF.subject), subj) & strcmp(string(PF.phase), pphase) & strcmp(string(PF.acquisition), acq);
        if sum(i) ~= 1 || ~isfinite(PF.duration_s(i)), continue, end
        [~, b] = safe_trial_window(fullfile(d, 'events.mat'));   if isnan(b), continue, end
        a = b - PF.duration_s(i);
        C = load(fullfile(d, 'collision_results.mat'));
        t = C.results.collision_rel(:);   g = C.results.peak_accel_g(:);
        if numel(g) ~= numel(t), continue, end
        [t, o] = sort(t);   g = g(o);                                    % time order, intensity follows
        in = t >= a & t <= b;   t = t(in);   g = g(in);
        % NIDAQ ends early in some trials: compute_intensity (CollisionAnalysis_Auto) then takes the NEAREST NIDAQ sample, so every collision after
        % the NIDAQ end gets the SAME g (its last window). Such repeated identical values are flagged "stale" and left out of the g statistics
        % (ASSUMPTION: two real collisions never have exactly the same g; the bursts/time statistics use all collisions).
        [~, ~, ic] = unique(g);   cnt = accumarray(ic(:), 1);   stale = cnt(ic) > 1 & isfinite(g);
        n_all = numel(t);   gall = g;   g = g(~stale & isfinite(g));
        t_all = t;   gap = [inf; diff(t_all)];   n = n_all;
        if n > 0, nb = mean(gap <= 1 | [gap(2:end); inf] <= 1); else, nb = NaN; end
        excl = ismember(subj, X.tssv_subj_excl) || any(strcmp(X.tssv_acq_excl(:, 1), subj) & strcmp(X.tssv_acq_excl(:, 2), pphase) & strcmp(X.tssv_acq_excl(:, 3), acq));
        if excl, g = []; end                                          % noisy NIDAQ: no intensity from this trial
        allg = [allg; g(:)]; %#ok<AGROW>
        if isempty(g), g = NaN; end
        rows(end+1, :) = {subj, endsWith(subj, 'H'), ph, n, mean(stale), median(g), prctile(g, 10), min(g), mean(g < 0.05), mean(g < 0.1), mean(g < 0.2), nb}; %#ok<AGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'subject', 'HF', 'phase', 'n', 'frac_stale_g', 'median_g', 'p10_g', 'min_g', 'frac_below_0p05g', 'frac_below_0p1g', 'frac_below_0p2g', 'frac_in_burst_1s'});
writetable(T, fullfile(out, 'E2_all_collisions_per_trial.csv'));
P('claude_wood_check_collision_intensity_all  %s\n', datestr(now));
P('All detected collisions (no isolation): %d collisions in %d trials. Smallest g of any collision: %.4f, 1st percentile %.4f\n', numel(allg), height(T), min(allg), prctile(allg, 1));

% per subject and phase (Test trials: one per phase; Training: mean over the trials), then group means
vars = {'frac_stale_g', 'median_g', 'p10_g', 'frac_below_0p1g', 'frac_in_burst_1s'};      % frac_stale_g = share of collisions after the NIDAQ end
S = table();   subs = unique(T.subject);   phs = {'Training', 'Test1', 'Test2', 'Test3'};
R = nan(numel(subs), 4, numel(vars));   hf = false(numel(subs), 1);
for i = 1:numel(subs)
    hf(i) = endsWith(subs{i}, 'H');
    for p = 1:4, m = strcmp(T.subject, subs{i}) & strcmp(T.phase, phs{p}); for v = 1:numel(vars), R(i, p, v) = mean(T.(vars{v})(m), 'omitnan'); end, end
end
for v = 1:numel(vars)
    P('\n%s  (mean over subjects)\n', vars{v});
    for g = 0:1, P('  %-3s ', ternary(g, 'HF', 'NHF')); for p = 1:4, P(' %s %.3f ', phs{p}, mean(R(hf == g, p, v), 'omitnan')); end, P('\n'); end
    % does Test3 change differently in the group that has feedback ON in Test3 (NHF)?
    ch = R(:, 4, v) - mean(R(:, 2:3, v), 2, 'omitnan');
    a = ch(~hf & isfinite(ch));  b = ch(hf & isfinite(ch));
    P('  Test3 - mean(Test1,Test2): NHF median %+.3f (n=%d) | HF median %+.3f (n=%d) | ranksum NHF vs HF p = %.3g\n', median(a), numel(a), median(b), numel(b), ranksum(a, b));
end
P('\nLEAK would look like: NHF burst fraction and low-intensity fraction UP in Test3 more than in HF (the p above small, NHF change > HF change).\n');
P('Files in %s\n', out);
fclose(rep);   % report file written; (a script keeps its variables, so close it explicitly)

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end

function say(fid, fmt, varargin)
s = sprintf(fmt, varargin{:});  fprintf('%s', s);  fprintf(fid, '%s', s);
end
