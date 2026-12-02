%% claude_scl_scr_timecourse.m
% SCL (tonic) and SCR (phasic) as a time sequence inside a training trial. Real core values, no baseline subtraction, no interpolation.
% Data: gsr_preprocessed.mat (gsr_out.tonic = SCL, gsr_out.phasic = SCR), collision_results.mat for the collision times.
%
% Part 1, one figure per level: rows = first and last repetition, columns = NHF | HF.
%   thin line = one subject, thick line = mean of subjects (only where at least MINN subjects have data).
%   SCL on the left axis (dashed), SCR on the right axis (solid).
% (The ranking uses eda_features_after5s.mat: SCR without the first 5 s of each trial.)
% Part 2, one figure per level, group and extreme: the subject with the highest and the lowest RANK_BY value
%   in that group and level, repetitions 1-10 side by side, grey vertical lines = collisions.
% Time = seconds since the trial start (safe_trial_window). Samples are only grouped in BIN-wide bins (mean of the real samples).
% Writes to <output_root>/Claude_outputs/scl_scr_timecourse/

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'scl_scr_timecourse');
if ~isfolder(out), mkdir(out); end

REPS    = [1 10];                 % first and last repetition
BIN     = 0.5;                    % s
MINN    = 5;                      % the mean line needs at least this many subjects in a bin
EDGE    = 5;                      % s, shaded: cvxEDA runs on each trial alone, so SCR starts at 0 and needs about 4-5 s to reach its usual level
RANK_BY = 'scr_mean_amp_bc';      % column of eda_features_v2.mat used to pick the highest / lowest subject
CN = [64 96 179]/255;  CH = [139 82 168]/255;  col = {CN, CH};  gname = {'NHF', 'HF'};
subjects = cfg.all_subjects(:);
hf = endsWith(subjects, 'H');

%% Who is the highest / lowest subject? (mean of RANK_BY over the 10 reps of a level, per group)
S = load(fullfile(cfg.output_root, 'eda_features_after5s.mat'), 'T');   T = S.T;       % made by claude_eda_features_after5s.m
T = claude_apply_exclusions(T, 'eda_features_after5s.mat', RANK_BY);
pick = struct('level', {}, 'group', {}, 'kind', {}, 'subject', {}, 'value', {});
for lv = 1:5
    in = strcmp(cellstr(T.phase), sprintf('level_L%d', lv));
    for g = 1:2
        subs = subjects(hf == (g == 2));
        if isempty(subs), continue, end                     % group without subjects (single-subject run)
        v = nan(size(subs));
        for s = 1:numel(subs), v(s) = mean(T.(RANK_BY)(in & strcmp(cellstr(T.subject), subs{s})), 'omitnan'); end
        [vmax, imax] = max(v);   [vmin, imin] = min(v);
        pick(end+1) = struct('level', lv, 'group', g, 'kind', 'highest', 'subject', subs{imax}, 'value', vmax); %#ok<AGROW>
        pick(end+1) = struct('level', lv, 'group', g, 'kind', 'lowest',  'subject', subs{imin}, 'value', vmin); %#ok<AGROW>
        fprintf('L%d %s: highest %s (%.3f), lowest %s (%.3f)\n', lv, gname{g}, subs{imax}, vmax, subs{imin}, vmin);
    end
end

%% Part 1. All subjects, first and last repetition
for lv = 1:5
    fig = figure('Color', 'w', 'Position', [40 40 1400 900], 'Visible', 'off');
    for r = 1:2
        for g = 1:2
            subs = subjects(hf == (g == 2));
            trs = cell(numel(subs), 1);
            for s = 1:numel(subs), trs{s} = load_trial(cfg, subs{s}, lv, REPS(r)); end
            trs = trs(~cellfun(@isempty, trs));
            if isempty(trs), continue, end                   % no subject with this repetition in this group
            Tmax  = ceil(max([cellfun(@(x) x.dur, trs); 1]));
            edges = 0:BIN:Tmax;   x = edges(1:end-1) + BIN/2;
            SCL = nan(numel(trs), numel(x));   SCR = SCL;
            for s = 1:numel(trs)
                SCL(s, :) = bin_mean(trs{s}.t, trs{s}.scl, edges);
                SCR(s, :) = bin_mean(trs{s}.t, trs{s}.scr, edges);
            end
            ax = axes(fig, 'Position', [0.07 + (g-1) * 0.50, 0.55 - (r-1) * 0.45, 0.33, 0.32]);   hold(ax, 'on');
            yyaxis(ax, 'left')
            plot(ax, x, SCL', '--', 'Color', [col{g} 0.25], 'LineWidth', 0.7);
            plot(ax, x, mean_min_n(SCL, MINN), '--', 'Color', col{g} * 0.55, 'LineWidth', 3);
            ylabel(ax, 'SCL, tonic (\muS), dashed ');
            yyaxis(ax, 'right')
            plot(ax, x, SCR', '-', 'Color', [col{g} 0.25], 'LineWidth', 0.7);
            plot(ax, x, mean_min_n(SCR, MINN), '-', 'Color', col{g} * 0.55, 'LineWidth', 3);
            ylabel(ax, 'SCR, phasic (\muS), solid');
            ax.YAxis(1).Color = [0 0 0];   ax.YAxis(2).Color = [0 0 0];
            set(ax, 'TickDir', 'out', 'Box', 'off', 'FontSize', 9);   grid(ax, 'on');   xlim(ax, [0 Tmax]);
            xlabel(ax, 'Time since trial start (s)');
            title(ax, sprintf('%s, rep %d: %d subjects (mean drawn where >= %d subjects)', gname{g}, REPS(r), numel(trs), MINN), 'FontSize', 10);
            shade_edge(ax, EDGE);
        end
    end
    annotation(fig, 'textbox', [0 .95 1 .04], 'String', sprintf('Training level %d: skin conductance during the trial', lv), 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14);
    annotation(fig, 'textbox', [0 0 1 .03], 'String', 'Thin = one subject, thick = mean of subjects. Raw core values, 0.5 s bins of real samples. Grey = first 5 s: SCR starts at 0 by construction (cvxEDA runs on each trial separately).', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
    print(fig, fullfile(out, sprintf('overview_L%d.png', lv)), '-dpng', '-r200');   close(fig);
end

%% Part 2. Highest and lowest subject, repetition by repetition, with the collisions
for p = 1:numel(pick)
    lv = pick(p).level;   g = pick(p).group;
    trs = cell(1, 10);
    for rep = 1:10, trs{rep} = load_trial(cfg, pick(p).subject, lv, rep); end
    ok = ~cellfun(@isempty, trs);
    if ~any(ok), continue, end
    Tmax = ceil(max(cellfun(@(x) x.dur, trs(ok))));
    ylL  = padded_range(cellfun(@(x) x.scl, trs(ok), 'UniformOutput', false));   % one y range per subject, so the reps can be compared
    ylR  = padded_range(cellfun(@(x) x.scr, trs(ok), 'UniformOutput', false));
    fig = figure('Color', 'w', 'Position', [40 40 1800 760], 'Visible', 'off');
    for rep = 1:10
        r = ceil(rep / 5);   c = rep - (r - 1) * 5;
        ax = axes(fig, 'Position', [0.05 + (c-1) * 0.19, 0.52 - (r-1) * 0.42, 0.13, 0.34]);   hold(ax, 'on');
        if ~ok(rep), title(ax, sprintf('rep %d: no data', rep)); axis(ax, 'off'); continue, end
        tr = trs{rep};
        yyaxis(ax, 'left');    plot(ax, tr.t, tr.scl, '--', 'Color', col{g} * 0.55, 'LineWidth', 1.6);   ylim(ax, ylL);
        for k = 1:numel(tr.coll), plot(ax, tr.coll(k) * [1 1], ylL, '-', 'Color', [.6 .6 .6 .7], 'LineWidth', 1); end
        yyaxis(ax, 'right');   plot(ax, tr.t, tr.scr, '-', 'Color', col{g}, 'LineWidth', 1.6);   ylim(ax, ylR);
        ax.YAxis(1).Color = [0 0 0];   ax.YAxis(2).Color = [0 0 0];
        set(ax, 'TickDir', 'out', 'Box', 'off', 'FontSize', 8);   grid(ax, 'on');   xlim(ax, [0 Tmax]);
        title(ax, sprintf('rep %d: %d collisions', rep, numel(tr.coll)), 'FontSize', 9);
        shade_edge(ax, EDGE);
        if c == 1, yyaxis(ax, 'left');  ylabel(ax, 'SCL (\muS), dashed'); end
        if c == 5, yyaxis(ax, 'right'); ylabel(ax, 'SCR (\muS), solid'); end
        if r == 2, xlabel(ax, 'Time since trial start (s)'); end
    end
    annotation(fig, 'textbox', [0 .93 1 .06], 'String', sprintf('%s (%s), training level %d: %s %s of its group (%.3f)', strrep(pick(p).subject, '_', ' '), gname{g}, lv, pick(p).kind, strrep(RANK_BY, '_', ' '), pick(p).value), 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 13);
    annotation(fig, 'textbox', [0 0 1 .03], 'String', 'Grey vertical lines = collisions. Same y range in every repetition of this subject. SCL dashed (left axis), SCR solid (right axis). Grey = first 5 s, SCR starts at 0 by construction.', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
    print(fig, fullfile(out, sprintf('inspect_L%d_%s_%s.png', lv, gname{g}, pick(p).kind)), '-dpng', '-r170');   close(fig);
end
fprintf('Done. Figures in %s\n', out);

%% ---- local functions ----
function tr = load_trial(cfg, subj, lv, rep)
% One training trial from the core outputs: time since the trial start, SCL, SCR, collision times. Empty if the trial has no GSR.
tr = [];
d = fullfile(cfg.data_root, subj, sprintf('level_L%d', lv), sprintf('rep_%02d', rep));
if ~isfolder(d) && isfolder([d '_R']), d = [d '_R']; end
if ~isfile(fullfile(d, 'gsr_preprocessed.mat')) || ~isfile(fullfile(d, 'events.mat')), return, end
[a, b] = safe_trial_window(fullfile(d, 'events.mat'));
if isnan(a) || isnan(b), return, end
G = load(fullfile(d, 'gsr_preprocessed.mat'), 'gsr_out');
tr.t = G.gsr_out.time(:) - a;   tr.scl = G.gsr_out.tonic(:);   tr.scr = G.gsr_out.phasic(:);   tr.dur = b - a;
tr.coll = [];
if isfile(fullfile(d, 'collision_results.mat'))
    C = load(fullfile(d, 'collision_results.mat'));   c = C.results.collision_rel(:);
    tr.coll = c(c >= a & c <= b) - a;
end
[ok, why] = claude_gsr_trial_ok(G.gsr_out);     % failed split, dead or flat channel: neither signal is used
if ~ok
    fprintf('  left out (%s): %s level %d rep %d\n', why, subj, lv, rep);
    tr = [];
end
end

function m = bin_mean(rel, y, edges)
% Mean of the real samples in each bin. A bin without samples stays NaN.
bin = discretize(rel, edges);
ok  = ~isnan(bin) & isfinite(y);
m   = accumarray(bin(ok), y(ok), [numel(edges) - 1, 1], @mean, NaN)';
end

function m = mean_min_n(M, minn)
% Mean across subjects, only where at least minn subjects have a value.
m = mean(M, 1, 'omitnan');
m(sum(isfinite(M), 1) < minn) = NaN;
end

function yl = padded_range(list)
v = cell2mat(cellfun(@(x) x(isfinite(x)), list(:), 'UniformOutput', false));
yl = [min(v) max(v)];   yl = yl + 0.05 * max(diff(yl), eps) * [-1 1];
end

function shade_edge(ax, edge)
% Grey band over the first seconds of the trial (the phasic part is forced to start at 0 there).
yyaxis(ax, 'left');   yl = ylim(ax);
h = patch(ax, [0 edge edge 0], [yl(1) yl(1) yl(2) yl(2)], [0.5 0.5 0.5], 'FaceAlpha', 0.15, 'EdgeColor', 'none');
set(h, 'HandleVisibility', 'off');   ylim(ax, yl);          % (uistack does not work on two-axis plots, so the light band is drawn over the lines)
end
