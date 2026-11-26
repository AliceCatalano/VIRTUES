%% claude_collision_events.m
% Isolated collisions (no other collision within 6 s) taken from the CORE results (collision_results.mat).
% Nothing is detected or recomputed. One row per event: subject, phase, level, rep, time, intensity (peak_accel_g).
% Prints how many events each phase/level has, per group, and how much one subject can dominate.
% Saves <output_root>/Claude_outputs/collision_locked/collision_events.mat

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'collision_locked');
if ~isfolder(out), mkdir(out); end

ISO     = 6;                       % s without another collision, before and after
EDGE_0  = 2;                       % event at least 2 s after the window start
EDGE_1  = 6;                       % and at least 6 s before its end
skip    = {'subject_s16N'};        % collision counts are an artifact (exclude_s16n_collisions.m)

%% 1. Events
rows = {};
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    if ismember(subj, skip), continue, end
    trials = claude_trial_list(cfg, subj);
    for k = 1:numel(trials)
        d = trials(k).dir;
        if ~isfile(fullfile(d, 'collision_results.mat')) || ~isfile(fullfile(d, 'events.mat')), continue, end
        [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
        if isnan(a) || isnan(b), continue, end

        C = load(fullfile(d, 'collision_results.mat'));
        t = C.results.collision_rel(:);
        g = C.results.peak_accel_g(:);
        if numel(g) ~= numel(t), g = nan(size(t)); end

        inside = t >= a & t <= b;   t = t(inside);   g = g(inside);
        [t, o] = sort(t);           g = g(o);

        gap_before = [inf; diff(t)];
        gap_after  = [diff(t); inf];
        isolated   = gap_before > ISO & gap_after > ISO & t >= a + EDGE_0 & t <= b - EDGE_1;

        for e = find(isolated)'
            rows(end+1, :) = {subj, endsWith(subj, 'H'), trials(k).phase, trials(k).level, trials(k).rep, d, t(e), g(e), numel(t)}; %#ok<AGROW>
        end
    end
    fprintf('%s done\n', subj);
end
EV = cell2table(rows, 'VariableNames', {'subject', 'HF', 'phase', 'level', 'rep', 'folder', 't', 'intensity_g', 'n_coll_in_trial'});

%% 2. Conditions: phase (and level) that get their own plot
conds = {};
for ph = {'Baseline1', 'Baseline2', 'Training'}
    for lv = 1:5, conds(end+1, :) = {sprintf('%s_L%d', ph{1}, lv), ph{1}, lv}; end
end
conds(end+1, :) = {'Test1', 'Test1', NaN};
conds(end+1, :) = {'Test2', 'Test2', NaN};
conds(end+1, :) = {'Test3', 'Test3', NaN};
save(fullfile(out, 'collision_events.mat'), 'EV', 'conds');

%% 3. How many events, and who contributes?
S = {};
for c = 1:size(conds, 1)
    in = strcmp(EV.phase, conds{c, 2});
    if ~isnan(conds{c, 3}), in = in & EV.level == conds{c, 3}; end
    for g = 0:1
        sel = in & EV.HF == g;
        subs_here = unique(EV.subject(sel));
        n_per = cellfun(@(x) sum(sel & strcmp(EV.subject, x)), subs_here);
        if isempty(n_per), n_per = 0; end
        S(end+1, :) = {conds{c, 1}, ternary_group(g), numel(subs_here), sum(sel), median(n_per), min(n_per), max(n_per), ...
                       max(n_per) / max(sum(n_per), 1), mean(EV.intensity_g(sel), 'omitnan'), std(EV.intensity_g(sel), 'omitnan')}; %#ok<AGROW>
    end
end
Sum = cell2table(S, 'VariableNames', {'condition', 'group', 'n_subjects', 'n_events', 'median_per_subject', 'min_per_subject', ...
                                       'max_per_subject', 'share_of_top_subject', 'mean_intensity_g', 'sd_intensity_g'});
disp(Sum)
save(fullfile(out, 'collision_events.mat'), 'EV', 'conds', 'Sum');

function g = ternary_group(h)
if h, g = 'HF'; else, g = 'NHF'; end
end
