%% claude_collision_locked.m
% Signals around isolated collisions, RAW values (no baseline subtraction), one figure per phase / level.
% Everything comes from the core outputs, nothing is reprocessed or interpolated:
%   SCL     gsr_preprocessed.mat      (tonic, uS)     slow skin-conductance level
%   SCR     gsr_preprocessed.mat      (phasic, uS)    fast skin-conductance responses (their size = SCR amplitude)
%   Pupil   eye_preprocessed_v2.mat   (pupil, mm; blinks are NaN)
%   Saccades per s: onset times from claude_eye_trial_features (native samples, no interpolation)
% Samples are only grouped into BIN-wide time bins around the collision (mean of the real samples; empty bin = gap).
% Needs claude_collision_events.m first.
% Writes to <output_root>/Claude_outputs/collision_locked/

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'collision_locked');
L   = load(fullfile(out, 'collision_events.mat'));   EV = L.EV;   conds = L.conds;

BIN      = 0.5;                          % s. Saccades are counted per bin, so a finer bin gives a stair-step trace (1 saccade = 4 per s at 0.25 s)
edges    = -2:BIN:6;
tau      = edges(1:end-1) + BIN/2;       % bin centres, s from the collision
nB       = numel(tau);
SC_EDGE  = 5;                            % s at the start of the trial where SCL/SCR are not used (cvxEDA runs on each trial alone: SCR starts at 0)
MINEV    = 2;                            % a subject needs this many events in a condition to get a trace
bad_eye  = {'subject_s12H', 'subject_s15H'};   % eye data unusable (see claude_apply_exclusions.m)

%% 1. Cut the signals around every event
nE  = height(EV);
TON = nan(nE, nB);   PHA = TON;   PUP = TON;   SAC = TON;
folders = unique(EV.folder);
for f = 1:numel(folders)
    d    = folders{f};
    rows = find(strcmp(EV.folder, d))';
    subj = EV.subject{rows(1)};
    a0   = safe_trial_window(fullfile(d, 'events.mat'));          % trial start

    % core skin conductance: tonic (SCL) and phasic (SCR)
    tg = [];  yt = [];  yf = [];
    if isfile(fullfile(d, 'gsr_preprocessed.mat'))
        G  = load(fullfile(d, 'gsr_preprocessed.mat'), 'gsr_out');
        if claude_gsr_trial_ok(G.gsr_out)                              % failed split, dead or flat channel: trial left out
            tg = G.gsr_out.time(:);   yt = G.gsr_out.tonic(:);   yf = G.gsr_out.phasic(:);
        end
    end

    % core pupil + blink flag, saccade onsets
    te = [];  yp = [];  ok_eye = [];  sac_t = [];
    if isfile(fullfile(d, 'eye_preprocessed_v2.mat')) && ~ismember(subj, bad_eye)
        P  = load(fullfile(d, 'eye_preprocessed_v2.mat'), 'eye_out');
        te = P.eye_out.time(:);   yp = P.eye_out.pupil(:);   ok_eye = double(~P.eye_out.blink(:));
        try
            [a, b]    = safe_trial_window(fullfile(d, 'events.mat'));
            E         = load(fullfile(d, 'eye.mat'), 'EYE');
            [~, sac_t] = claude_eye_trial_features(E.EYE, a, b);
        catch
            te = [];
        end
    end

    for e = rows
        t0 = EV.t(e);
        if ~isempty(tg) && (t0 + edges(1) - a0) >= SC_EDGE            % the whole -2 s ... +6 s window must start after the edge zone
            TON(e, :) = bin_mean(tg - t0, yt, edges);
            PHA(e, :) = bin_mean(tg - t0, yf, edges);
        end
        if ~isempty(te)
            PUP(e, :) = bin_mean(te - t0, yp, edges);
            valid     = bin_mean(te - t0, ok_eye, edges);              % share of non-blink samples in the bin
            rate      = histcounts(sac_t - t0, edges) / BIN;
            rate(valid < 0.5 | isnan(valid)) = NaN;
            SAC(e, :) = rate;
        end
    end
    if mod(f, 200) == 0, fprintf('%d/%d trials\n', f, numel(folders)); end
end
save(fullfile(out, 'collision_locked_traces.mat'), 'EV', 'TON', 'PHA', 'PUP', 'SAC', 'tau', 'conds');

%% 2. One figure per condition: NHF | HF, rows = signals
CN = [64 96 179]/255;  CH = [139 82 168]/255;  col = {CN, CH};  gname = {'NHF', 'HF'};
sig    = {TON, PHA, PUP, SAC};
ylab   = {'Tonic conductance, SCL (\muS)', 'Phasic conductance, SCR (\muS)', 'Pupil (mm)', 'Saccades per s'};
signames = {'SCL', 'SCR', 'Pupil', 'Saccade rate'};

for c = 1:size(conds, 1)
    in = strcmp(EV.phase, conds{c, 2});
    if ~isnan(conds{c, 3}), in = in & EV.level == conds{c, 3}; end
    fig = figure('Color', 'w', 'Position', [40 40 1100 1100], 'Visible', 'off');
    for sg = 1:4
        for g = 1:2
            ax = subplot(4, 2, (sg-1)*2 + g);  hold(ax, 'on');
            sel  = in & EV.HF == (g == 2);
            subs = unique(EV.subject(sel));
            keep = false(size(subs));   Y = nan(numel(subs), nB);
            for s = 1:numel(subs)
                r = sel & strcmp(EV.subject, subs{s});
                if sum(r) >= MINEV, keep(s) = true;  Y(s, :) = mean(sig{sg}(r, :), 1, 'omitnan'); end
            end
            Y = Y(keep, :);   ev_used = sel & ismember(EV.subject, subs(keep));
            if ~any(keep)                                   % nobody reaches MINEV events here
                title(ax, sprintf('%s, %s: no subject with >= %d events', signames{sg}, gname{g}, MINEV));
                set(ax, 'Box', 'off');  continue
            end
            plot(ax, tau, Y', '-', 'Color', [col{g} 0.3], 'LineWidth', 0.8);                          % one subject
            h1 = plot(ax, tau, mean(sig{sg}(ev_used, :), 1, 'omitnan'), '--', 'Color', [.3 .3 .3], 'LineWidth', 1.6);   % every event counts equally
            h2 = plot(ax, tau, mean(Y, 1, 'omitnan'), '-', 'Color', col{g}*.6, 'LineWidth', 3);            % every subject counts equally
            plot(ax, [0 0], ylim(ax), '-', 'Color', [.5 .5 .5]);
            title(ax, sprintf('%s, %s: %d subjects, %d events, %d%% of bins have data', signames{sg}, gname{g}, sum(keep), sum(ev_used), round(100 * mean(isfinite(sig{sg}(ev_used, :)), 'all'))));
            set(ax, 'TickDir', 'out', 'Box', 'off', 'FontSize', 10);  grid(ax, 'on');  xlim(ax, [-2 6]);
            if sg == 4, xlabel(ax, 'Time from collision (s)'); end      % bottom row only: otherwise it runs into the next row's title
            ylabel(ax, ylab{sg});
            if sg == 1 && g == 1, legend(ax, [h2 h1], {'mean of subjects', 'all events pooled'}, 'Box', 'off', 'Location', 'best'); end
        end
    end
    for ax = findall(fig, 'Type', 'axes')'                  % leave room at the top for the figure title
        p = get(ax, 'Position');  set(ax, 'Position', [p(1), p(2) * 0.9, p(3), p(4) * 0.88]);
    end
    annotation(fig, 'textbox', [0 .94 1 .05], 'String', strrep(conds{c, 1}, '_', ' '), 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14);
    annotation(fig, 'textbox', [0 0 1 .03], 'String', 'Isolated collisions, raw values. Thin = subject, bold = mean of subjects, dashed = all events pooled', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
    print(fig, fullfile(out, sprintf('CL_%s.png', conds{c, 1})), '-dpng', '-r200');  close(fig);
end

%% 3. Who contributes how many events: subjects x condition
subs = unique(EV.subject);
hf   = cellfun(@(x) endsWith(x, 'H'), subs);
[~, o] = sort(hf);   subs = subs(o);   hf = hf(o);          % NHF first, then HF
N = zeros(numel(subs), size(conds, 1));
for c = 1:size(conds, 1)
    in = strcmp(EV.phase, conds{c, 2});
    if ~isnan(conds{c, 3}), in = in & EV.level == conds{c, 3}; end
    for s = 1:numel(subs), N(s, c) = sum(in & strcmp(EV.subject, subs{s})); end
end
fig = figure('Color', 'w', 'Position', [40 40 1300 900], 'Visible', 'off');
imagesc(N);  colorbar;  hold on
for s = 1:size(N, 1), for c = 1:size(N, 2), text(c, s, num2str(N(s, c)), 'HorizontalAlignment', 'center', 'FontSize', 7); end, end
plot([0.5 size(N, 2)+0.5], (sum(~hf) + 0.5) * [1 1], 'w-', 'LineWidth', 2);                  % NHF above, HF below
set(gca, 'XTick', 1:size(conds, 1), 'XTickLabel', strrep(conds(:, 1), '_', ' '), 'XTickLabelRotation', 60, 'YTick', 1:numel(subs), 'YTickLabel', strrep(subs, 'subject_', ''), 'FontSize', 8);
title('Isolated collisions per subject and condition (NHF above the white line, HF below)');
print(fig, fullfile(out, 'CL_event_counts.png'), '-dpng', '-r200');  close(fig);

%% 4. Collision intensity (peak_accel_g) per condition
fig = figure('Color', 'w', 'Position', [40 40 1300 500], 'Visible', 'off');  hold on
for c = 1:size(conds, 1)
    in = strcmp(EV.phase, conds{c, 2});
    if ~isnan(conds{c, 3}), in = in & EV.level == conds{c, 3}; end
    for g = 1:2
        for s = 1:numel(subs)
            r = in & strcmp(EV.subject, subs{s});
            if hf(s) == (g == 2) && any(r)
                x = c + (g - 1.5) * 0.3 + (mod(s * 0.618, 1) - 0.5) * 0.15;
                plot(x, mean(EV.intensity_g(r), 'omitnan'), 'o', 'MarkerFaceColor', col{g}, 'MarkerEdgeColor', 'w', 'MarkerSize', 6);
            end
        end
    end
end
set(gca, 'XTick', 1:size(conds, 1), 'XTickLabel', strrep(conds(:, 1), '_', ' '), 'XTickLabelRotation', 60, 'TickDir', 'out', 'Box', 'off');
ylabel('Mean peak acceleration of isolated collisions (g), one dot per subject');  grid on
print(fig, fullfile(out, 'CL_intensity.png'), '-dpng', '-r200');  close(fig);
fprintf('Done. Figures in %s\n', out);

%% ---- local function ----
function m = bin_mean(rel, y, edges)
% Mean of the real samples that fall in each time bin. A bin without samples stays NaN.
bin = discretize(rel, edges);
ok  = ~isnan(bin) & isfinite(y);
m   = accumarray(bin(ok), y(ok), [numel(edges) - 1, 1], @mean, NaN)';
end
