%% claude_collision_response.m
% Response of saccade rate, pupil, SCL (tonic conductance) and SCR (phasic conductance) around isolated collisions,
% collision vs matched control moments. Raw values, no baseline subtraction, no interpolation.
% Data: core outputs only (collision_results.mat, gsr_preprocessed.mat, eye_preprocessed_v2.mat, saccade onsets from claude_eye_trial_features).
%
% "Isolated" is decided per signal, because the signals react at different speeds:
%   a collision counts when no other collision falls in [-isoB, +isoA] s around it, and the whole analysis window fits in the trial.
%   Control: one random moment of the SAME trial per collision, with the same rule.
% Per subject and condition: rise_pre  = mean(win_pre)  - mean(ref)      (before the collision: anticipation)
%                            rise_post = mean(win_post) - mean(ref)      (after the collision: reaction; SCR uses the highest phasic value = peak amplitude)
%   shown as collision minus control. Every subject counts once (>= MINEV collisions and controls).
% Every figure and table states subjects and collisions.   Writes to <output_root>/Claude_outputs/collision_response/

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'collision_response');
if ~isfolder(out), mkdir(out); end

%% Settings (edit here)
tag  = {'saccade', 'pupil', 'scl', 'scr'};
name = {'Saccade rate', 'Pupil', 'Tonic conductance (SCL)', 'Phasic conductance (SCR)'};
unit = {'Saccades per s', 'Pupil (mm)', 'SCL (\muS)', 'SCR (\muS)'};
pre  = [4 4 2 2];    % s shown before the collision
post = [3 4 6 6];    % s shown after
isoB = [4 4 6 6];    % s without another collision before   (eye reacts fast, skin conductance slowly)
isoA = [3 4 6 6];    % s without another collision after
edge = [0 0 5 5];    % s at the start of the trial left out: cvxEDA runs on each trial alone, so SCL/SCR are not reliable there (the whole window must start after it)
ref      = {[-4 -2], [-4 -2], [-2 -1], [-2 -1]};   % reference window, s
win_pre  = {[-1 0],  [-1 0],  [-1 0],  [-1 0]};    % "before the collision" window
win_post = {[0.5 2.5], [1 3], [2 5], [1 5]};       % "reaction" window. SCR: highest phasic value in the window (peak amplitude), others: mean
BIN   = 0.5;        % s. Saccades are counted per bin, a finer bin gives stair-steps (1 saccade = 4 per s at 0.25 s)
MINEV = 2;          % collisions (and controls) a subject needs in a condition
skip    = {'subject_s16N'};                 % collision counts are an artifact
bad_eye = {'subject_s12H', 'subject_s15H'};
rng(1);
nS = numel(tag);

%% 1. Cut every signal around every collision and every control moment
rows = repmat({{}}, 1, nS);   R = cell(1, nS);   tau = cell(1, nS);   edges = cell(1, nS);
for k = 1:nS, edges{k} = -pre(k):BIN:post(k);  tau{k} = edges{k}(1:end-1) + BIN/2;  R{k} = nan(0, numel(tau{k})); end %#ok<SAGROW>

for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    if ismember(subj, skip), continue, end
    trials = claude_trial_list(cfg, subj);
    for tr = 1:numel(trials)
        d = trials(tr).dir;
        if ~isfile(fullfile(d, 'collision_results.mat')) || ~isfile(fullfile(d, 'events.mat')), continue, end
        [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
        if isnan(a) || isnan(b), continue, end
        C = load(fullfile(d, 'collision_results.mat'));
        t = C.results.collision_rel(:);   g = C.results.peak_accel_g(:);
        if numel(g) ~= numel(t), g = nan(size(t)); end
        in = t >= a & t <= b;   t = t(in);   g = g(in);   [t, o] = sort(t);   g = g(o);

        ev = cell(1, nS);   for k = 1:nS, ev{k} = isolated(t, a, b, pre(k), post(k), isoB(k), isoA(k), edge(k)); end
        if all(cellfun(@isempty, ev)), continue, end

        % signals of this trial (a missing file just skips that signal)
        tg = [];  yt = [];  yf = [];  te = [];  yp = [];  ok_eye = [];  sac_t = [];
        if isfile(fullfile(d, 'gsr_preprocessed.mat'))
            G = load(fullfile(d, 'gsr_preprocessed.mat'), 'gsr_out');
            if claude_gsr_trial_ok(G.gsr_out)                          % failed split, dead or flat channel: trial left out
                tg = G.gsr_out.time(:);   yt = G.gsr_out.tonic(:);   yf = G.gsr_out.phasic(:);
            end
        end
        if ~ismember(subj, bad_eye) && isfile(fullfile(d, 'eye_preprocessed_v2.mat'))
            try
                P = load(fullfile(d, 'eye_preprocessed_v2.mat'), 'eye_out');
                E = load(fullfile(d, 'eye.mat'), 'EYE');
                [~, sac_t] = claude_eye_trial_features(E.EYE, a, b);
                te = P.eye_out.time(:);   yp = P.eye_out.pupil(:);   ok_eye = double(~P.eye_out.blink(:));
            catch
                te = [];
            end
        end

        for k = 1:nS
            if (k < 3 && isempty(te)) || (k >= 3 && isempty(tg)), continue, end
            for e = ev{k}'
                times = t(e);   isctl = 0;
                c = control_time(t, a, b, pre(k), post(k), isoB(k), isoA(k), edge(k));
                if ~isnan(c), times(2) = c;  isctl(2) = 1; end
                for m = 1:numel(times)
                    switch k
                        case 1, row = cut_rate(times(m), te, ok_eye, sac_t, edges{1}, BIN);
                        case 2, row = bin_mean(te - times(m), yp, edges{2});
                        case 3, row = bin_mean(tg - times(m), yt, edges{3});
                        case 4, row = bin_mean(tg - times(m), yf, edges{4});
                    end
                    R{k}(end+1, :) = row; %#ok<AGROW>
                    rows{k}(end+1, :) = {subj, endsWith(subj, 'H'), trials(tr).phase, trials(tr).level, isctl(m), times(m), g(e)}; %#ok<AGROW>
                end
            end
        end
    end
    fprintf('%s done\n', subj);
end

%% 2. Conditions: every phase on its own, Training also by level
conds = {'Baseline1', {'Baseline1'}, NaN;      % before training
         'Baseline2', {'Baseline2'}, NaN;      % after training
         'Training',  {'Training'},  NaN;
         'Test1',     {'Test1'},     NaN;      % before training
         'Test2',     {'Test2'},     NaN;      % after training
         'Test3',     {'Test3'},     NaN;
         'Training L1', {'Training'}, 1;  'Training L2', {'Training'}, 2;  'Training L3', {'Training'}, 3;
         'Training L4', {'Training'}, 4;  'Training L5', {'Training'}, 5};
CN = [64 96 179]/255;  CH = [139 82 168]/255;  col = {CN, CH};  gname = {'NHF', 'HF'};

T = {};   cover = nan(1, nS);
for k = 1:nS
    X = cell2table(rows{k}, 'VariableNames', {'subject', 'HF', 'phase', 'level', 'is_control', 't', 'intensity_g'});
    w = @(win) mean(R{k}(:, tau{k} > win(1) & tau{k} < win(2)), 2, 'omitnan');
    if k == 4, wpost = @(win) max(R{k}(:, tau{k} > win(1) & tau{k} < win(2)), [], 2);   % SCR: peak amplitude after the collision
    else,      wpost = w; end
    X.rise_pre  = w(win_pre{k})  - w(ref{k});
    X.rise_post = wpost(win_post{k}) - w(ref{k});
    cover(k) = 100 * mean(isfinite(R{k}), 'all');
    save(fullfile(out, sprintf('collision_response_%s.mat', tag{k})), 'X', 'R', 'tau');
    S = subject_summary(X, R{k}, conds, MINEV);

    %% 3. Figures
    lab = sprintf('%s: no other collision within -%g/+%g s, window -%g/+%g s', name{k}, isoB(k), isoA(k), pre(k), post(k));
    plot_set(S, conds, 1:6,  tau{k}, col, gname, fullfile(out, [tag{k} '_phases.png']),          lab, unit{k});
    plot_set(S, conds, 7:11, tau{k}, col, gname, fullfile(out, [tag{k} '_training_levels.png']), lab, unit{k});
    plot_dots(S, conds, 'Dpre',  col, fullfile(out, [tag{k} '_rise_before.png']), sprintf('%s: rise BEFORE the collision (%g to %g s vs %g to %g s), collision minus control', name{k}, win_pre{k}, ref{k}), unit{k});
    plot_dots(S, conds, 'Dpost', col, fullfile(out, [tag{k} '_rise_after.png']),  sprintf('%s: change AFTER the collision (%g to %g s vs %g to %g s), collision minus control', name{k}, win_post{k}, ref{k}), unit{k});

    %% 4. Table rows
    for c = 1:size(conds, 1)
        for gi = 1:2
            dp = S(c, gi).Dpre;   dq = S(c, gi).Dpost;
            T(end+1, :) = {name{k}, conds{c, 1}, gname{gi}, numel(S(c, gi).nev), sum(S(c, gi).nev), ...
                           median(dp, 'omitnan'), sum(dp > 0), signrank_p(dp), median(dq, 'omitnan'), sum(dq > 0), signrank_p(dq)}; %#ok<AGROW>
        end
    end
end
Tab = cell2table(T, 'VariableNames', {'signal', 'condition', 'group', 'n_subjects', 'n_collisions', 'median_before', 'n_subj_before_pos', 'p_before', 'median_after', 'n_subj_after_pos', 'p_after'});
disp(Tab)
fprintf('Share of time bins with data (collisions and controls together): %s\n', strjoin(cellfun(@(n, c) sprintf('%s %.0f%%', n, c), name, num2cell(cover), 'UniformOutput', false), ', '));
save(fullfile(out, 'collision_response_table.mat'), 'Tab');
fprintf('p-values are signed-rank across subjects, uncorrected for the %d tests. Figures in %s\n', 2 * height(Tab), out);

%% ---- local functions ----
function idx = isolated(t, a, b, pre, post, isoB, isoA, edge)
% Collisions with no other collision in [-isoB, +isoA] and the whole window inside the trial (and after the first `edge` seconds).
gb  = [inf; diff(t)];   ga = [diff(t); inf];
idx = find(gb > isoB & ga > isoA & t >= a + edge + pre & t <= b - post);
end

function c = control_time(t, a, b, pre, post, isoB, isoA, edge)
% Random moment of the same trial with no collision in [-isoB, +isoA].
cand = (a + edge + pre):0.25:(b - post);
if ~isempty(t), cand = cand(arrayfun(@(x) ~any(t > x - isoB & t < x + isoA), cand)); end
if isempty(cand), c = NaN; else, c = cand(randi(numel(cand))); end
end

function row = cut_rate(t0, te, ok_eye, sac_t, edges, BIN)
% Saccade onsets per second per bin. A bin where more than half of the real samples are blinks stays NaN.
bin   = discretize(te - t0, edges);
use   = ~isnan(bin);
valid = accumarray(bin(use), ok_eye(use), [numel(edges) - 1, 1], @mean, NaN)';
row   = histcounts(sac_t - t0, edges) / BIN;
row(valid < 0.5 | isnan(valid)) = NaN;
end

function m = bin_mean(rel, y, edges)
% Mean of the real samples in each bin. A bin without samples stays NaN.
bin = discretize(rel, edges);
ok  = ~isnan(bin) & isfinite(y);
m   = accumarray(bin(ok), y(ok), [numel(edges) - 1, 1], @mean, NaN)';
end

function p = signrank_p(D)
D = D(isfinite(D));
if numel(D) >= 5, p = signrank(D); else, p = NaN; end
end

function S = subject_summary(X, R, conds, MINEV)
% One row per subject (every subject counts once): mean trace of collisions and of controls, rises (collision minus control).
S = struct('Yc', {}, 'Yk', {}, 'Dpre', {}, 'Dpost', {}, 'nev', {});
for c = 1:size(conds, 1)
    in = ismember(X.phase, conds{c, 2});
    if ~isnan(conds{c, 3}), in = in & X.level == conds{c, 3}; end
    for g = 1:2
        sel = in & X.HF == (g == 2);   subs = unique(X.subject(sel));
        Yc = nan(0, size(R, 2));   Yk = Yc;   Dpre = [];   Dpost = [];   nev = [];
        for s = 1:numel(subs)
            rc = sel & strcmp(X.subject, subs{s}) & X.is_control == 0;
            rk = sel & strcmp(X.subject, subs{s}) & X.is_control == 1;
            if sum(rc) < MINEV || sum(rk) < MINEV, continue, end
            Yc(end+1, :) = mean(R(rc, :), 1, 'omitnan');   Yk(end+1, :) = mean(R(rk, :), 1, 'omitnan'); %#ok<AGROW>
            Dpre(end+1)  = mean(X.rise_pre(rc), 'omitnan')  - mean(X.rise_pre(rk), 'omitnan');           %#ok<AGROW>
            Dpost(end+1) = mean(X.rise_post(rc), 'omitnan') - mean(X.rise_post(rk), 'omitnan');         %#ok<AGROW>
            nev(end+1)   = sum(rc);                                                                       %#ok<AGROW>
        end
        S(c, g).Yc = Yc;  S(c, g).Yk = Yk;  S(c, g).Dpre = Dpre;  S(c, g).Dpost = Dpost;  S(c, g).nev = nev;
    end
end
end

function plot_set(S, conds, idx, tau, col, gname, fname, ttl, unit)
% Time course per condition: collisions (solid, mean +- SEM across subjects) and controls (dotted).
n_p = numel(idx);
fig = figure('Color', 'w', 'Position', [40 40 380 * n_p 560], 'Visible', 'off');
axs = gobjects(1, n_p);
for i = 1:n_p
    c = idx(i);   h = gobjects(1, 2);
    axs(i) = axes(fig, 'Position', [0.06 + (i-1) * 0.93 / n_p, 0.14, 0.93 / n_p - 0.045, 0.52]);   hold(axs(i), 'on');
    for g = 1:2
        Yc = S(c, g).Yc;   Yk = S(c, g).Yk;   n = size(Yc, 1);
        if n == 0, continue, end
        mu = mean(Yc, 1, 'omitnan');   se = std(Yc, 0, 1, 'omitnan') / sqrt(n);
        fill(axs(i), [tau fliplr(tau)], [mu - se fliplr(mu + se)], col{g}, 'FaceAlpha', .18, 'EdgeColor', 'none', 'HandleVisibility', 'off');
        plot(axs(i), tau, mean(Yk, 1, 'omitnan'), ':', 'Color', col{g} * .7, 'LineWidth', 1.6, 'HandleVisibility', 'off');
        h(g) = plot(axs(i), tau, mu, '-', 'Color', col{g}, 'LineWidth', 2.4);
    end
    yl = ylim(axs(i));   plot(axs(i), [0 0], yl, '-', 'Color', [.5 .5 .5], 'HandleVisibility', 'off');
    title(axs(i), sprintf('%s\nNHF: %d subjects, %d collisions\nHF: %d subjects, %d collisions', conds{c, 1}, size(S(c, 1).Yc, 1), sum(S(c, 1).nev), size(S(c, 2).Yc, 1), sum(S(c, 2).nev)), 'FontSize', 9);
    set(axs(i), 'TickDir', 'out', 'Box', 'off', 'FontSize', 9);  grid(axs(i), 'on');
    xlabel(axs(i), 'Time from collision (s)');  if i == 1, ylabel(axs(i), unit); end
    if i == 1, legend(axs(i), h(isgraphics(h)), gname(isgraphics(h)), 'Box', 'off', 'Location', 'best'); end
end
linkaxes(axs, 'y');
annotation(fig, 'textbox', [0 .90 1 .08], 'String', ttl, 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 12);
annotation(fig, 'textbox', [0 0 1 .05], 'String', 'Solid = collisions (mean +- SEM across subjects). Dotted = control moments from the same trials.', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
print(fig, fname, '-dpng', '-r200');  close(fig);
end

function plot_dots(S, conds, field, col, fname, ttl, unit)
% One dot per subject: rise at collisions minus rise at control moments. Bar = median. s = subjects, ev = collisions.
fig = figure('Color', 'w', 'Position', [40 40 1400 560], 'Visible', 'off');  hold on
n_c = size(conds, 1);   lab = cell(1, n_c);
for c = 1:n_c
    for g = 1:2
        D = S(c, g).(field);
        x = c + (g - 1.5) * 0.3 + (rand(size(D)) - 0.5) * 0.15;
        plot(x, D, 'o', 'MarkerFaceColor', col{g}, 'MarkerEdgeColor', 'w', 'MarkerSize', 6);
        plot(c + (g - 1.5) * 0.3 + [-.12 .12], median(D, 'omitnan') * [1 1], '-', 'Color', col{g} * .6, 'LineWidth', 3);
    end
    lab{c} = sprintf('%s\nNHF %d s / %d ev\nHF %d s / %d ev', conds{c, 1}, numel(S(c, 1).nev), sum(S(c, 1).nev), numel(S(c, 2).nev), sum(S(c, 2).nev));
end
plot([0 n_c + 1], [0 0], '-', 'Color', [.5 .5 .5]);
set(gca, 'XTick', 1:n_c, 'XTickLabel', {}, 'TickDir', 'out', 'Box', 'off', 'FontSize', 8, 'Position', [0.06 0.22 0.92 0.62]);
xlim([0.4 n_c + 0.6]);   ylabel(unit);   grid on
yl = ylim;                                                          % labels drawn as text: a multi-line tick label gets split into separate ticks
for c = 1:n_c, text(c, yl(1) - 0.03 * diff(yl), lab{c}, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'FontSize', 8, 'Clipping', 'off'); end
title(ttl, 'FontSize', 11);
print(fig, fname, '-dpng', '-r200');  close(fig);
end
