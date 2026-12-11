% claude_wood_learning_story  -  learning curves, plateau, and "what explains each metric?"   (standalone script, new file, nothing old is edited)
%
% RUN:  cd ~/VIRTUES;  claude_wood_learning_story
% READS  the feature tables of the synchronised rerun (Analysis_synced), with the same exclusions as the atlas (claude_apply_exclusions,
%        claude_metric_matrices; TSSV/TSSF already have the accelerometer exclusions in force_vibration_features_clean.mat).
% WRITES Analysis_synced/claude_wood_learning/  (3 figures, 4 csv, report.txt)
%
% SCL is scl_mean_bc: trial SCL minus the subject's own resting-state reference (as pupil is also referred to rest).
%
% PART 1  LEARNING CURVES (figure 1): the four behaviour metrics (completion time, collisions per trial, log TSSV, log TSSF), repetition 1..10,
%         one panel per level, NHF and HF, mean +- SEM.
%
% PART 2  PLATEAU (group), same four metrics: for each subject and level, the slope from repetition k to 10 in % per repetition.
%         Time and collisions: % of that subject's own mean at that level. TSSV and TSSF: slope of the log values x 100 (already a % change).
%         Mean slope over subjects with 95 % CI, for each start k = 1..7:
%             "flat"            the CI excludes an improvement of FLAT_PCT (2 %) per repetition or more
%             "still improving" the whole CI is below 0
%             "worse"           the whole CI is above 0 (values going UP)
%             "cannot tell"     none of these (too noisy)
%         The summary table shows the slope and state for all repetitions (1-10) and for the second half (6-10).
%         A plateau would be: improving over 1-10 and flat over 6-10.
%         (A "plateau repetition" column of the first version was removed: it needed a 4-repetition window that is too noisy, so it was always empty.)
%         ASSUMPTION / MY CHOICE: 2 % per repetition as "practically no more improvement". Change FLAT_PCT to see how much it matters.
%         CAUTION: level L3 has a jump at repetition 7 (check what changed there before reading L3).
%
% PART 3  PLATEAU (single subjects: completion time, TSSV, TSSF; not collisions, which are small whole numbers): first repetition from which
%         the running median of 3 stays within 10 % of the subject's final value (median of repetitions 8-10). Ten noisy points make this rule
%         weak, so the same rule is also applied to the same values in RANDOM ORDER (500 shuffles). If real and shuffled repetition numbers
%         are alike, a single subject's "plateau repetition" is noise and should not be reported.
%
% PART 4  WHAT EXPLAINS EACH METRIC (figure 2), training trials only: share of the total variance (sum of squares) taken by, added in this order,
%         level, repetition, group (HF/NHF), group x level and group x repetition, subject (individual differences inside a group), rest.
%         The order matters little here because the design is almost complete (every subject has 50 training trials).
%         CAUTION: if the levels were done one after the other, "level" is task difficulty AND time in the session together.
%
% PART 5  HAPTIC vs NO HAPTIC (figure 3): standardised difference HF - NHF (Cohen's d) with 95 % CI, one value per subject, for: Baseline1
%         (before training), training mean, change Baseline2-Baseline1, change Test2-Test1, Test3. Counts are per trial.
%         A CI around 0 does NOT prove there is no effect: with about 23 per group only |d| of about 0.8 or more is detected reliably.
%         Nothing is corrected for multiple tests (55 comparisons: about 3 are expected below .05 by chance).

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_learning');  if ~isfolder(out), mkdir(out); end
FLAT_PCT = 2;   N_SHUFFLE = 500;   rng(1);
col_g = [55 138 221; 212 83 126] / 255;      % NHF, HF (colours of the old figures)

% ---- the metrics: file, column, name, transform, kind
metrics = {
 'perf_features.mat',                  'duration_s',         'Completion time',         '',    'behaviour'
 'perf_features.mat',                  'n_collisions',       'Collisions per trial',    '',    'behaviour'
 'force_vibration_features_clean.mat', 'tssv',               'log TSSV',                'log', 'behaviour'
 'force_vibration_features_clean.mat', 'tssf',               'log TSSF',                'log', 'behaviour'
 'eda_features_after5s.mat',           'scl_mean_bc',        'SCL (minus rest)',        '',    'skin'
 'eda_features_after5s.mat',           'scr_freq',           'SCR frequency',           '',    'skin'
 'eda_features_after5s.mat',           'scr_mean_amp_bc',    'SCR amplitude',           '',    'skin'
 'eye_features_v2.mat',                'pupil_mean_norm',    'Pupil',                   '',    'eye'
 'eye_features_nointerp.mat',          'saccade_rate',       'Saccade rate',            '',    'eye'
 'eye_features_nointerp.mat',          'fixation_rate',      'Fixation rate',           '',    'eye'
 'eye_features_nointerp.mat',          'gaze_entropy_fixed', 'Gaze entropy',            '',    'eye'};
nm = size(metrics, 1);
MM = cell(nm, 1);
for i = 1:nm
    f = metrics{i, 1};   c = metrics{i, 2};
    p = fullfile(root, f);   if contains(f, 'nointerp'), p = fullfile(root, 'Claude_outputs', 'eye', f); end
    L = load(p, 'T');   T = claude_apply_exclusions(L.T, f, c);
    if strcmp(metrics{i, 4}, 'log'), tf = @(x) log(x + 0 ./ (x > 0)); else, tf = []; end
    MM{i} = claude_metric_matrices(T, c, tf, 5, 10, 3);
end
rep = fopen(fullfile(out, 'report.txt'), 'w');
say = @(varargin) tee(rep, varargin{:});
say('claude_wood_learning_story  %s\n', datestr(now));

%% PART 1: learning curves
fig = figure('Position', [50 50 1700 1100], 'Color', 'w');
for i = 1:4
    M = MM{i};
    for l = 1:5
        subplot(4, 5, (i - 1) * 5 + l);  hold on
        for g = 0:1
            Y = reshape(M.TR(l, :, M.grp == g), 10, []);
            n = sum(isfinite(Y), 2);
            errorbar((1:10)' + (g - 0.5) * 0.15, mean(Y, 2, 'omitnan'), std(Y, 0, 2, 'omitnan') ./ sqrt(n), '-o', 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'MarkerSize', 4);
        end
        title(sprintf('Level %d', l));  xlim([0.5 10.5]);  xlabel('repetition');
        if l == 1, ylabel(metrics{i, 3}); end
        if i == 1 && l == 5, legend({'NHF', 'HF'}, 'Location', 'northeast'); end
    end
end
exportgraphics(fig, fullfile(out, 'fig1_learning_curves.png'), 'Resolution', 150);

%% PART 2: plateau, group level
rows = {};   prow = {};
groups = {'all', 'NHF', 'HF'};
for i = 1:4
    M = MM{i};   islog = strcmp(metrics{i, 4}, 'log');
    for l = 1:5
        for gi = 1:3
            if gi == 1, q = true(size(M.grp)); else, q = M.grp == (gi - 2); end
            Y = reshape(M.TR(l, :, q), 10, []);                      % 10 x subjects
            state = cell(1, 7);   msl = nan(1, 7);
            for k = 1:7
                sl = nan(1, size(Y, 2));
                for s = 1:size(Y, 2)
                    y = Y(k:10, s);   x = (k:10)';   ok = isfinite(y);
                    if islog, scale = 100; else, scale = 100 / mean(Y(:, s), 'omitnan'); end
                    if sum(ok) >= 3 && isfinite(scale), b = polyfit(x(ok), y(ok), 1);  sl(s) = scale * b(1); end
                end
                sl = sl(isfinite(sl));   n = numel(sl);
                h = tinv(0.975, n - 1) * std(sl) / sqrt(n);   lo = mean(sl) - h;   hi = mean(sl) + h;   msl(k) = mean(sl);
                if lo > 0, state{k} = 'worse';
                elseif lo > -FLAT_PCT, state{k} = 'flat';
                elseif hi < 0, state{k} = 'still improving';
                else, state{k} = 'cannot tell';
                end
                rows(end+1, :) = {metrics{i, 3}, l, groups{gi}, k, n, msl(k), lo, hi, state{k}}; %#ok<SAGROW>
            end
            prow(end+1, :) = {metrics{i, 3}, l, groups{gi}, msl(1), state{1}, msl(6), state{6}}; %#ok<SAGROW>
        end
    end
end
S = cell2table(rows, 'VariableNames', {'metric', 'level', 'group', 'from_rep', 'n', 'slope_pct_per_rep', 'CI95_low', 'CI95_high', 'state'});
writetable(S, fullfile(out, 'plateau_slopes.csv'));
P = cell2table(prow, 'VariableNames', {'metric', 'level', 'group', 'slope_1_to_10', 'state_1_to_10', 'slope_6_to_10', 'state_6_to_10'});
writetable(P, fullfile(out, 'plateau_summary.csv'));
say('\nPLATEAU, group level (slopes in %% per repetition; flat = improvement of %g %% per repetition or more is excluded)\n%s\n', FLAT_PCT, evalc('disp(P)'));

%% PART 3: plateau, single subjects (completion time, TSSV, TSSF)
rows = {};
say('\nPLATEAU, single subjects: median "plateau repetition", real order vs shuffled order\n');
for i = [1 3 4]
    M = MM{i};   islog = strcmp(metrics{i, 4}, 'log');
    for l = 1:5
        obs = nan(numel(M.grp), 1);   nul = nan(numel(M.grp), 1);
        for s = 1:numel(M.grp)
            y = reshape(M.TR(l, :, s), 1, []);
            if sum(isfinite(y)) < 10, continue, end
            if islog, y = exp(y); end                                  % back to the measured values for the 10 % rule
            obs(s) = plateau_rep(y);
            v = nan(N_SHUFFLE, 1);   for r = 1:N_SHUFFLE, v(r) = plateau_rep(y(randperm(10))); end
            nul(s) = mean(v);
            rows(end+1, :) = {metrics{i, 3}, M.subjects{s}, double(M.grp(s)), l, obs(s), nul(s)}; %#ok<SAGROW>
        end
        ok = isfinite(obs);
        say('  %-16s L%d (n=%d): real %g (NHF %g, HF %g), shuffled %.1f | real vs shuffled p = %.3g | NHF vs HF p = %.3g\n', metrics{i, 3}, l, sum(ok), ...
            median(obs(ok)), median(obs(ok & ~M.grp)), median(obs(ok & M.grp)), mean(nul(ok)), signrank(obs(ok) - nul(ok)), ranksum(obs(ok & ~M.grp), obs(ok & M.grp)));
    end
end
writetable(cell2table(rows, 'VariableNames', {'metric', 'subject', 'HF', 'level', 'plateau_rep', 'plateau_rep_shuffled'}), fullfile(out, 'plateau_per_subject.csv'));

%% PART 4: what explains each metric (training trials)
parts = {'level', 'repetition', 'group HF/NHF', 'group x level/rep', 'subject', 'rest'};
V = nan(nm, 6);
for i = 1:nm
    M = MM{i};
    [l, r, s] = ndgrid(1:5, 1:10, 1:numel(M.grp));
    y = M.TR(:);   ok = isfinite(y);   y = y(ok);   l = l(ok);   r = r(ok);   s = s(ok);
    g = double(M.grp(s));   g = g(:);
    DL = dummyvar(l);   DL = DL(:, 2:end);
    DR = dummyvar(r);   DR = DR(:, 2:end);
    [~, ~, si] = unique(s);   DS = dummyvar(si);
    steps = {DL, DR, g, [DL .* g, DR .* g], DS};
    X = ones(numel(y), 1);
    sst = sum((y - mean(y)).^2);   prev = sst;
    for k = 1:5
        X = [X, steps{k}]; %#ok<AGROW>
        res = y - X * (pinv(X) * y);
        V(i, k) = 100 * max(0, prev - sum(res.^2)) / sst;
        prev = sum(res.^2);
    end
    V(i, 6) = 100 * prev / sst;
end
Tv = array2table(V, 'VariableNames', matlab.lang.makeValidName(parts));
Tv = [table(metrics(:, 3), metrics(:, 5), 'VariableNames', {'metric', 'kind'}), Tv];
writetable(Tv, fullfile(out, 'variance_shares.csv'));
say('\nSHARE OF VARIANCE in the training trials (%%)\n%s\n', evalc('disp(Tv)'));
fig = figure('Position', [50 50 1200 600], 'Color', 'w');
h = barh(V, 'stacked');
cols = [0.20 0.45 0.70; 0.45 0.70 0.85; 0.85 0.20 0.45; 0.95 0.60 0.70; 0.55 0.55 0.55; 0.90 0.90 0.90];
for k = 1:6, h(k).FaceColor = cols(k, :); end
set(gca, 'YTick', 1:nm, 'YTickLabel', metrics(:, 3), 'YDir', 'reverse');  xlim([0 100]);  xlabel('% of variance (training trials)');
yline(4.5, 'k');  yline(7.5, 'k');
legend(parts, 'Location', 'eastoutside');  title('What explains each metric?   (behaviour / skin / eye)');
exportgraphics(fig, fullfile(out, 'fig2_what_explains_each_metric.png'), 'Resolution', 150);

%% PART 5: haptic vs no haptic
cname = {'Baseline1 (before)', 'Training mean', 'Baseline2 - Baseline1', 'Test2 - Test1', 'Test3'};
D = nan(nm, 5);  LO = D;  HI = D;   rows = {};
for i = 1:nm
    M = MM{i};
    b1 = squeeze(mean(M.BL(:, 1, :), 1, 'omitnan'));
    b2 = squeeze(mean(M.BL(:, 2, :), 1, 'omitnan'));
    tr = squeeze(mean(mean(M.TR, 2, 'omitnan'), 1, 'omitnan'));
    % change B2-B1 level by level, then averaged, so a missing level cannot shift the mean
    db = squeeze(mean(M.BL(:, 2, :) - M.BL(:, 1, :), 1, 'omitnan'));
    t3 = M.TE(3, :)';   if strcmp(metrics{i, 2}, 'duration_s'), t3(:) = NaN; end      % Test3 has a fixed duration
    vals = {b1(:), tr(:), db(:), (M.TE(2, :) - M.TE(1, :))', t3};
    for k = 1:5
        x = vals{k};   a = x(M.grp & isfinite(x));   b = x(~M.grp & isfinite(x));
        na = numel(a);  nb = numel(b);
        if na < 3 || nb < 3, continue, end
        sp = sqrt(((na - 1) * var(a) + (nb - 1) * var(b)) / (na + nb - 2));
        d = (mean(a) - mean(b)) / sp;
        se = sqrt((na + nb) / (na * nb) + d^2 / (2 * (na + nb)));
        D(i, k) = d;  LO(i, k) = d - 1.96 * se;  HI(i, k) = d + 1.96 * se;
        rows(end+1, :) = {metrics{i, 3}, cname{k}, nb, na, mean(b), mean(a), d, LO(i, k), HI(i, k), ranksum(a, b)}; %#ok<SAGROW>
    end
end
G = cell2table(rows, 'VariableNames', {'metric', 'contrast', 'n_NHF', 'n_HF', 'mean_NHF', 'mean_HF', 'd_HF_minus_NHF', 'CI95_low', 'CI95_high', 'p_ranksum'});
writetable(G, fullfile(out, 'haptic_vs_nohaptic.csv'));
say('\nHF vs NHF: comparisons with p < .05 (uncorrected, %d comparisons made)\n%s\n', height(G), evalc('disp(G(G.p_ranksum < .05, :))'));
fig = figure('Position', [50 50 1700 550], 'Color', 'w');
for k = 1:5
    subplot(1, 5, k);  hold on
    xline(0, 'k');
    for i = 1:nm
        plot([LO(i, k) HI(i, k)], [i i], '-', 'Color', [0.3 0.3 0.3], 'LineWidth', 1.5);
        plot(D(i, k), i, 'ko', 'MarkerFaceColor', 'k');
    end
    set(gca, 'YDir', 'reverse', 'YTick', 1:nm, 'YTickLabel', {});  ylim([0.5 nm + 0.5]);  xlim([-1.5 1.5]);
    if k == 1, set(gca, 'YTickLabel', metrics(:, 3)); end
    yline(4.5, ':');  yline(7.5, ':');
    title(cname{k});  xlabel('d  (right: HF higher)');
end
exportgraphics(fig, fullfile(out, 'fig3_haptic_vs_nohaptic.png'), 'Resolution', 150);
say('\nFiles in %s\n', out);
fclose(rep);

%% ----------------------------------------------------------------------------------------------------------------
function tee(fid, varargin)
% print to the screen and to the report file
fprintf(1, varargin{:});  fprintf(fid, varargin{:});
end

function k = plateau_rep(y)
% first repetition from which the running median of 3 stays within 10 % of the final value (median of reps 8-10)
final = median(y(8:10));
m = movmedian(y, 3);
inside = abs(m - final) <= 0.10 * final;
k = find(~inside, 1, 'last') + 1;
if isempty(k), k = 1; end
k = min(k, 10);
end
