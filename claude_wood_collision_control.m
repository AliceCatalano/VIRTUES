% claude_wood_collision_control  -  collision responses. Control: 7 s before the start (Baseline1, Training, Baseline2); random quiet moments (tests)
%                                   (standalone script, new file, nothing old is edited, nothing is written into the data folders)
%
% RUN:  cd ~/VIRTUES;  claude_wood_collision_control        (it decomposes the skin signal again for every trial: allow some minutes)
%
% CONTROL A - Baseline1, Training, Baseline2 (elastic task): the 7 s before the task start event of the same trial
%   Why 7 and not 5: the "just before" and "after" windows of a collision span up to 7 s, so the same windows fit in the control unchanged.
%   valid    : eye  - at least 7 s of recording before the start
%              skin - at least 10 s before the start (7 s of control + 3 s so that the start effect of cvxEDA is over)
%              A trial without this has no control for that signal and its collisions are not used.
%   WHAT HAPPENS IN IT: the example image is on the screen and the countdown audio plays during the last 5 s. It is NOT silent rest.
% CONTROL B - Test1, Test2, Test3 (peg transfer, almost no recording before the start): the earlier method of claude_collision_response.m
%   one random moment of the SAME trial per collision with no collision in the same isolation window, drawn with the seed used in
%   claude_wood_rerun_synced (the same collision always gets the same moment). Saved preprocessed files; skin not in the first 5 s of the trial.
%   Test1 / Test2 start = first spacebar press + the 4 exceptions (temporary copy of safe_trial_window).
% The two controls differ: compare NHF with HF within a phase; do NOT compare the size of a response between the elastic task and the tests.
% PAIRING: every collision is compared with the control of ITS OWN trial (same subject, level, repetition). Nothing is mixed between trials.
%   A trial with 3 collisions uses its one control 3 times. Every pair is listed in fixed_control_pairs.csv.
% VALUE: (after - reference) at the collision  minus  the same (after - reference) at its control. Changes are compared, not levels.
%   control A time zero = 3 s before the start (saccade, pupil) or 5 s before (SCL, SCR), so reference and after window end before the start.
% COLLISIONS USED: no other collision within -4/+3 s (saccade), -4/+4 s (pupil), -6/+6 s (SCL, SCR); whole window inside the trial.
%   Elastic task: the "skin: not in the first 5 s of the trial" rule is dropped, because cvxEDA now starts before the task. Tests: it stays.
% PREPROCESSING (elastic task only): the saved skin and eye files begin at the start event, so both are processed again from before it, with TEMPORARY COPIES of
%   gsr_preprocess.m and eye_preprocess_v2.m in which only the save line is removed. Collision and control come from the same processed trace.
% AVERAGING: per subject, the mean over their collisions; each subject counts once. >= 2 collisions per subject and phase.
%   Signed-rank against 0; HF vs NHF rank-sum; nothing corrected for multiple tests. Figure: solid = collisions, dotted = their controls.
% Exclusions: s16N; eye of s12H, s15H; skin trials rejected by claude_gsr_trial_ok (on the saved trace and on the new one).
% WRITES Analysis_synced/claude_wood_control/fixed_control.csv, fixed_control_group.csv, fixed_control_pairs.csv, fixed_control_training.png,
%        fixed_control_tests.png, fixed_control_phases_<signal>.png, fixed_control_levels_<signal>.png, fixed_control_traces.mat

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_control');  if ~isfolder(out), mkdir(out); end

% ---- temporary copies of the two preprocessing functions, renamed, with the save line removed
tmp = tempname;  mkdir(tmp);
nosave(tmp, here, 'gsr_preprocess',    'claude_tmp_gsr_nosave', 'save(out_file, ''gsr_out'')');
nosave(tmp, here, 'eye_preprocess_v2', 'claude_tmp_eye_nosave', 'save(fullfile(fileparts(eye_mat_path),''eye_preprocessed_v2.mat''),''eye_out'');');
% ---- temporary copy of safe_trial_window with the Test1/Test2 rule (the same as claude_wood_rerun_synced)
txt = fileread(fullfile(here, 'safe_trial_window.m'));
pat = 't_start = t_col(find(kb_before_end,1,''last''));';
pat2 = '% Test3: fixed 180 s before the end event';
assert(contains(txt, pat) && contains(txt, pat2), 'safe_trial_window.m has changed');
new = ['if contains(ev_path, ''Test1'') || contains(ev_path, ''Test2'')' newline ...
       '            t_start = t_col(find(kb_before_end,1,''first''));' newline ...
       '        else' newline ...
       '            t_start = t_col(find(kb_before_end,1,''last''));' newline ...
       '        end'];
txt = strrep(txt, pat, new);
exc = ['if (contains(ev_path, ''subject_s02N'') && contains(ev_path, ''Test1'')) || (contains(ev_path, ''subject_s25H'') && contains(ev_path, ''Test2'')) || ...' newline ...
       '       (contains(ev_path, ''subject_s03H'') && contains(ev_path, ''Test1'')) || (contains(ev_path, ''subject_s22N'') && contains(ev_path, ''Test2''))' newline ...
       '        G = load(fullfile(fileparts(ev_path), ''gsr.mat''), ''GSR'');' newline ...
       '        t_start = G.GSR.time_rel(6);' newline ...
       '    end' newline '    '];
txt = strrep(txt, pat2, [exc pat2]);
fid = fopen(fullfile(tmp, 'safe_trial_window.m'), 'w');  fwrite(fid, txt);  fclose(fid);
old = cd(tmp);   addpath(tmp, '-begin');          % the current folder wins over the path, so work from tmp
cfg = config();   cfg.data_root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');

% ---- settings of claude_collision_response.m (except edge, see top)
tag  = {'saccade', 'pupil', 'scl', 'scr'};
name = {'Saccade rate', 'Pupil', 'SCL', 'SCR'};
pre  = [4 4 2 2];   post = [3 4 6 6];   isoB = [4 4 6 6];   isoA = [3 4 6 6];   edge = [0 0 0 0];
ref      = {[-4 -2], [-4 -2], [-2 -1], [-2 -1]};
win_pre  = {[-1 0],  [-1 0],  [-1 0],  [-1 0]};
win_post = {[0.5 2.5], [1 3], [2 5], [1 5]};
BIN = 0.5;   MINEV = 2;
BASE = 7;   SETTLE = 3;          % control: BASE s before the start; skin needs SETTLE s of recording before that
ctl0 = [3 3 5 5];                % control time zero, s BEFORE the start (saccade, pupil, SCL, SCR)
skip = {'subject_s16N'};   bad_eye = {'subject_s12H', 'subject_s15H'};
for k = 1:4, edges{k} = -pre(k):BIN:post(k);  tau{k} = edges{k}(1:end-1) + BIN/2; end %#ok<SAGROW>

% one row per collision: (change at the collision) - (change at the control window of its trial)
rows = repmat({{}}, 1, 4);
Tc = repmat({[]}, 1, 4);  Tk = Tc;      % traces: collision, control
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    if ismember(subj, skip), continue, end
    trials = claude_trial_list(cfg, subj);
    for tr = 1:numel(trials)
        is_test = startsWith(trials(tr).phase, 'Test');     % tests: control B (random quiet moments)
        d = trials(tr).dir;
        if ~isfile(fullfile(d, 'collision_results.mat')) || ~isfile(fullfile(d, 'events.mat')), continue, end
        [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
        if isnan(a) || isnan(b), continue, end
        C = load(fullfile(d, 'collision_results.mat'));
        t = sort(C.results.collision_rel(:));   t = t(t >= a & t <= b);
        if isempty(t), continue, end
        tg = [];  yt = [];  yf = [];  te = [];  yp = [];  ok_eye = [];  sac_t = [];
        if is_test        % saved preprocessed files, as in claude_collision_response.m
            if isfile(fullfile(d, 'gsr_preprocessed.mat'))
                S0 = load(fullfile(d, 'gsr_preprocessed.mat'), 'gsr_out');
                if claude_gsr_trial_ok(S0.gsr_out), tg = S0.gsr_out.time(:);  yt = S0.gsr_out.tonic(:);  yf = S0.gsr_out.phasic(:); end
            end
            if ~ismember(subj, bad_eye) && isfile(fullfile(d, 'eye_preprocessed_v2.mat'))
                try
                    P = load(fullfile(d, 'eye_preprocessed_v2.mat'), 'eye_out');   E = load(fullfile(d, 'eye.mat'), 'EYE');
                    [~, sac_t] = claude_eye_trial_features(E.EYE, a, b);
                    te = P.eye_out.time(:);   yp = P.eye_out.pupil(:);   ok_eye = double(~P.eye_out.blink(:));
                catch
                    te = [];
                end
            end
        end
        % elastic task, skin: from the first recorded sample to the end of the trial
        if ~is_test && isfile(fullfile(d, 'gsr_preprocessed.mat')) && isfile(fullfile(d, 'gsr.mat'))
            S0 = load(fullfile(d, 'gsr_preprocessed.mat'), 'gsr_out');
            R  = load(fullfile(d, 'gsr.mat'), 'GSR');
            if claude_gsr_trial_ok(S0.gsr_out) && min(R.GSR.time_rel) <= a - BASE - SETTLE
                try
                    G = claude_tmp_gsr_nosave(fullfile(d, 'gsr.mat'), cfg, -inf, b);
                    if claude_gsr_trial_ok(G), tg = G.time(:);  yt = G.tonic(:);  yf = G.phasic(:); end
                catch ME
                    fprintf('  skin not used, %s: %s\n', d, ME.message);
                end
            end
        end
        % elastic task, eye: from BASE s before the start to the end of the trial
        if ~is_test && ~ismember(subj, bad_eye) && isfile(fullfile(d, 'eye.mat'))
            E = load(fullfile(d, 'eye.mat'), 'EYE');
            if min(E.EYE.time_rel) <= a - BASE
                try
                    P = claude_tmp_eye_nosave(fullfile(d, 'eye.mat'), cfg, a - BASE, b);
                    [~, sac_t] = claude_eye_trial_features(E.EYE, a - BASE, b);
                    te = P.time(:);   yp = P.pupil(:);   ok_eye = double(~P.blink(:));
                catch ME
                    fprintf('  eye not used, %s: %s\n', d, ME.message);
                    te = [];
                end
            end
        end
        for k = 1:4
            if (k < 3 && isempty(te)) || (k >= 3 && isempty(tg)), continue, end
            gb = [inf; diff(t)];   ga = [diff(t); inf];
            first = edge(k);   if is_test && k >= 3, first = 5; end      % tests, skin: not in the first 5 s (saved trace starts at the start)
            ev = find(gb > isoB(k) & ga > isoA(k) & t >= a + first + pre(k) & t <= b - post(k));
            if isempty(ev), continue, end
            switch k
                case 1, cut = @(t0) cut_rate(t0, te, ok_eye, sac_t, edges{1}, BIN);
                case 2, cut = @(t0) bin_mean(te - t0, yp, edges{2});
                case 3, cut = @(t0) bin_mean(tg - t0, yt, edges{3});
                case 4, cut = @(t0) bin_mean(tg - t0, yf, edges{4});
            end
            if ~is_test                                                     % control A: one per trial
                t_ctl = a - ctl0(k);
                Yk = cut(t_ctl);
                Yk(tau{k} > ctl0(k) | tau{k} < -(BASE - ctl0(k))) = NaN;      % nothing outside the 7 s before the start
                [kpre, kpost] = changes(Yk, tau{k}, ref{k}, win_pre{k}, win_post{k}, k == 4);
                if ~isfinite(kpost), continue, end                              % control not measurable (e.g. blinks)
            end
            for e = ev'
                if is_test                                                  % control B: one random quiet moment per collision
                    t_ctl = quiet_moment(t, a, b, pre(k), post(k), isoB(k), isoA(k), first, t(e));
                    if isnan(t_ctl), continue, end
                    Yk = cut(t_ctl);
                    [kpre, kpost] = changes(Yk, tau{k}, ref{k}, win_pre{k}, win_post{k}, k == 4);
                    if ~isfinite(kpost), continue, end
                end
                Yc = cut(t(e));
                [cpre, cpost] = changes(Yc, tau{k}, ref{k}, win_pre{k}, win_post{k}, k == 4);
                if ~isfinite(cpost), continue, end
                rows{k}(end+1, :) = {subj, endsWith(subj, 'H'), trials(tr).phase, trials(tr).level, d, cpre - kpre, cpost - kpost, t(e) - a, t_ctl - a, trials(tr).rep, t(e)};
                Tc{k}(end+1, :) = Yc;   Tk{k}(end+1, :) = Yk;
            end
        end
    end
    fprintf('%s done\n', subj);
end
cd(old);   rmpath(tmp);   rmdir(tmp, 's');

% ---- statistics
conds = {'Baseline1', 'Test1', 'Training', 'Baseline2', 'Test2', 'Test3'};
res = {};   grp = {};   pairs = {};
vn = {'subject', 'HF', 'phase', 'level', 'trial_folder', 'pre', 'post', 'collision_s', 'control_s', 'rep', 't_collision'};
% everything per collision, for later plots (claude_wood_collision_by_type)
save(fullfile(out, 'fixed_control_traces.mat'), 'rows', 'vn', 'Tc', 'Tk', 'tau', 'ref', 'name', 'tag', 'MINEV');
for k = 1:4
    X = cell2table(rows{k}, 'VariableNames', vn);
    P = X(:, {'subject', 'HF', 'phase', 'level', 'trial_folder', 'collision_s', 'control_s'});
    P.signal = repmat(name(k), height(P), 1);
    pairs{k} = P; %#ok<SAGROW>
    for c = 1:numel(conds)
        D = cell(1, 2);
        for g = 0:1
            sel = strcmp(X.phase, conds{c}) & X.HF == g;   subs = unique(X.subject(sel));
            dp = [];  dq = [];  nev = [];  ntr = 0;
            for i = 1:numel(subs)
                r = sel & strcmp(X.subject, subs{i});
                if sum(r) < MINEV, continue, end
                dp(end+1) = mean(X.pre(r), 'omitnan');   dq(end+1) = mean(X.post(r), 'omitnan'); %#ok<SAGROW>
                nev(end+1) = sum(r);   ntr = ntr + numel(unique(X.trial_folder(r))); %#ok<SAGROW>
            end
            D{g + 1} = dq(isfinite(dq));
            gn = {'NHF', 'HF'};
            res(end+1, :) = {name{k}, conds{c}, gn{g + 1}, numel(nev), ntr, sum(nev), median(nev), median(dp, 'omitnan'), srp(dp), median(dq, 'omitnan'), srp(dq)}; %#ok<SAGROW>
        end
        p = NaN;   if numel(D{1}) >= 3 && numel(D{2}) >= 3, p = ranksum(D{1}, D{2}); end
        grp(end+1, :) = {name{k}, conds{c}, numel(D{1}), median(D{1}), numel(D{2}), median(D{2}), p}; %#ok<SAGROW>
    end
end
R = cell2table(res, 'VariableNames', {'signal', 'condition', 'group', 'n_subjects', 'n_trials', 'n_collisions', 'collisions_per_subject_median', 'median_before', 'p_before', 'median_after', 'p_after'});
G = cell2table(grp, 'VariableNames', {'signal', 'condition', 'n_NHF', 'median_NHF', 'n_HF', 'median_HF', 'p_NHF_vs_HF'});
kind = repmat({'7 s before start'}, height(R), 1);   kind(startsWith(R.condition, 'Test')) = {'random quiet moments'};
R.control = kind;
writetable(R, fullfile(out, 'fixed_control.csv'));
writetable(G, fullfile(out, 'fixed_control_group.csv'));
writetable(vertcat(pairs{:}), fullfile(out, 'fixed_control_pairs.csv'));
disp(R);   disp(G);

% ---- figures: training, and the three tests; counts of what is plotted are written on every panel
col = [64 96 179; 139 82 168] / 255;
sets  = {{'Training'}, {'Test1', 'Test2', 'Test3'}};
files = {'fixed_control_training.png', 'fixed_control_tests.png'};
ttls  = {'Training. Solid = collisions, dotted = 7 s before the start of the same trials. Blue = NHF, purple = HF.', ...
         'Tests. Solid = collisions, dotted = random quiet moments of the same trials. Blue = NHF, purple = HF.'};
for f = 1:2
    ph = sets{f};   nr = numel(ph);
    fig = figure('Position', [50 50 1600 150 + 320 * nr], 'Color', 'w');
    for q = 1:nr
        for k = 1:4
            X = cell2table(rows{k}, 'VariableNames', vn);
            subplot(nr, 4, (q - 1) * 4 + k);  hold on
            txt = {[name{k} ', ' ph{q}]};
            for g = 0:1
                sel = strcmp(X.phase, ph{q}) & X.HF == g;   subs = unique(X.subject(sel));
                A = nan(0, numel(tau{k}));  B = A;  nev = 0;  ntr = 0;
                for i = 1:numel(subs)
                    r = sel & strcmp(X.subject, subs{i});
                    if sum(r) < MINEV, continue, end
                    A(end+1, :) = mean(Tc{k}(r, :), 1, 'omitnan');   B(end+1, :) = mean(Tk{k}(r, :), 1, 'omitnan'); %#ok<SAGROW>
                    nev = nev + sum(r);   ntr = ntr + numel(unique(X.trial_folder(r)));
                end
                gn = {'NHF', 'HF'};
                txt{end+1} = sprintf('%s: %d subjects, %d collisions, %d trials', gn{g + 1}, size(A, 1), nev, ntr); %#ok<SAGROW>
                if isempty(A), continue, end
                plot(tau{k}, mean(A, 1, 'omitnan'), '-', 'Color', col(g + 1, :), 'LineWidth', 2);
                plot(tau{k}, mean(B, 1, 'omitnan'), ':', 'Color', col(g + 1, :), 'LineWidth', 2);
            end
            xline(0, 'k');  title(txt, 'FontSize', 9);
            if q == nr, xlabel('Time from collision / control time zero (s)'); end
        end
    end
    sgtitle(ttls{f});
    exportgraphics(fig, fullfile(out, files{f}), 'Resolution', 150);
end
% ---- one figure per signal: the three elastic phases, and the five training levels (description only)
panels = {'phases', {'Baseline1', 'Training', 'Baseline2'}, [NaN NaN NaN], {'Baseline1', 'Training', 'Baseline2'}
          'levels', repmat({'Training'}, 1, 5),             1:5,           {'Level 1', 'Level 2', 'Level 3', 'Level 4', 'Level 5'}};
for k = 1:4
    X = cell2table(rows{k}, 'VariableNames', vn);
    for f = 1:size(panels, 1)
        n = numel(panels{f, 2});   ax = gobjects(1, n);
        fig = figure('Position', [50 50 360 * n 430], 'Color', 'w');
        for q = 1:n
            ax(q) = subplot(1, n, q);  hold on
            txt = {panels{f, 4}{q}};
            for g = 0:1
                sel = strcmp(X.phase, panels{f, 2}{q}) & X.HF == g;
                if ~isnan(panels{f, 3}(q)), sel = sel & X.level == panels{f, 3}(q); end
                subs = unique(X.subject(sel));   A = nan(0, numel(tau{k}));   B = A;   nev = 0;
                for i = 1:numel(subs)
                    r = sel & strcmp(X.subject, subs{i});
                    if sum(r) < MINEV, continue, end
                    A(end+1, :) = mean(Tc{k}(r, :), 1, 'omitnan');   B(end+1, :) = mean(Tk{k}(r, :), 1, 'omitnan'); %#ok<SAGROW>
                    nev = nev + sum(r);
                end
                gn = {'NHF', 'HF'};
                txt{end+1} = sprintf('%s: %d subjects, %d collisions', gn{g + 1}, size(A, 1), nev); %#ok<SAGROW>
                if isempty(A), continue, end
                plot(tau{k}, mean(A, 1, 'omitnan'), '-', 'Color', col(g + 1, :), 'LineWidth', 2);
                plot(tau{k}, mean(B, 1, 'omitnan'), ':', 'Color', col(g + 1, :), 'LineWidth', 2);
            end
            xline(0, 'k');  title(txt, 'FontSize', 9);  xlabel('Time from collision (s)');
        end
        linkaxes(ax, 'y');
        sgtitle([name{k} '. Solid = collisions, dotted = 7 s before the start. Blue = NHF, purple = HF.']);
        exportgraphics(fig, fullfile(out, sprintf('fixed_control_%s_%s.png', panels{f, 1}, tag{k})), 'Resolution', 150);
    end
end
fprintf('Files in %s\n', out);

%% ----------------------------------------------------------------------------------------------------------------
function nosave(tmp, here, name, newname, saveline)
% copy of a core function under another name, with its save line removed, so that no data file is overwritten
txt = fileread(fullfile(here, [name '.m']));
assert(contains(txt, saveline), '%s.m has changed: save line not found', name);
txt = strrep(txt, saveline, '');
assert(isempty(regexp(txt, '\n\s*save\s*\(', 'once')), '%s.m still saves something', name);
txt = strrep(txt, ['= ' name '('], ['= ' newname '(']);
fid = fopen(fullfile(tmp, [newname '.m']), 'w');  fwrite(fid, txt);  fclose(fid);
end

function c = quiet_moment(t, a, b, pre, post, isoB, isoA, edge, tc)
% control_time of claude_collision_response.m with the per-collision seed of claude_wood_rerun_synced
cand = (a + edge + pre):0.25:(b - post);
if ~isempty(t), cand = cand(arrayfun(@(x) ~any(t > x - isoB & t < x + isoA), cand)); end
if isempty(cand), c = NaN; return, end
rs = RandStream('mt19937ar', 'Seed', mod(round(1000 * (tc + 7 * a)), 2^31 - 1));
c = cand(randi(rs, numel(cand)));
end

function [dpre, dpost] = changes(Y, tau, ref, wpre, wpost, use_peak)
% change before and after the moment, relative to the reference window; one value per row of Y
w = @(win) mean(Y(:, tau > win(1) & tau < win(2)), 2, 'omitnan');
dpre = w(wpre) - w(ref);
if use_peak, dpost = max(Y(:, tau > wpost(1) & tau < wpost(2)), [], 2) - w(ref);     % SCR: peak amplitude
else,        dpost = w(wpost) - w(ref);
end
end

function row = cut_rate(t0, te, ok_eye, sac_t, edges, BIN)
% saccade onsets per second per bin; a bin with more than half blinks stays NaN
bin = discretize(te - t0, edges);   use = ~isnan(bin);
valid = accumarray(bin(use), ok_eye(use), [numel(edges) - 1, 1], @mean, NaN)';
row = histcounts(sac_t - t0, edges) / BIN;
row(valid < 0.5 | isnan(valid)) = NaN;
end

function m = bin_mean(rel, y, edges)
bin = discretize(rel, edges);   ok = ~isnan(bin) & isfinite(y);
m = accumarray(bin(ok), y(ok), [numel(edges) - 1, 1], @mean, NaN)';
end

function p = srp(x)
x = x(isfinite(x));
if numel(x) >= 5, p = signrank(x); else, p = NaN; end
end
