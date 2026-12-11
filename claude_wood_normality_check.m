% claude_wood_normality_check  -  are the data behind our t-tests and mixed models normal enough?   (standalone script, new file; nothing is re-tested for the story)
%
% RUN:  cd ~/VIRTUES;  claude_wood_normality_check          (needs claude_wood_stats_clean done once: it writes the cleaned tables used here)
% WHY:  until now normality was never checked. The layer-1 tables give a t-test p and a Wilcoxon p, the mixed models assume normal residuals.
%       This script tells, for the numbers that really enter the tests, how many are clearly not normal and where the t-test and the rank test
%       would lead to different conclusions (p on different sides of .05). It does NOT change any earlier result.
% DATA: the cleaned tables of claude_wood_stats_clean (Analysis_synced/claude_wood_clean): performance, skin (eda_features_v2), eye (eye_features_v2),
%       force (force_vibration_features_clean), with all agreed exclusions. One value per person and phase, built exactly as in
%       claude_wood_scl_by_phase.m / claude_wood_learning_blocks.m (claude_metric_matrices): Baseline1, Test1, Training (mean of all trials),
%       Baseline2, Test2, Test3. TSSV and TSSF are log-transformed as in the learning scripts.
% PART A. paired changes within a group (Baseline1 -> Baseline2, Test1 -> Test2): normality of the DIFFERENCES (what the paired t-test assumes),
%         p of the paired t-test and of the signed-rank test.
% PART B. HF vs NHF (Baseline1, Training mean, change Baseline1 -> Baseline2, change Test1 -> Test2, Test3): normality of the values of EACH group
%         (the worse of the two is reported); p of the Welch t-test and of the rank-sum test.
% PART C. mixed model of Training for each measure: y ~ haptic*level + haptic*repetition + (1+repetition | subject) (the structure of
%         Claude_robust_lmms.m, fitted here only to look at the residuals): Q-Q plot of the standardized residuals, skewness, excess kurtosis.
% HOW NORMALITY IS JUDGED (MATLAB has no Shapiro-Wilk, so):
%         Lilliefors test (lillietest; its p is only tabulated between .001 and .5; needs 4 or more values) AND skewness. A set of numbers is called
%         "clearly not normal" if Lilliefors p < .05 or |skewness| > 1. With 20 people any test has little power: a pass does not prove normality,
%         and with the ~2000 residuals of part C a test rejects almost always, so there the Q-Q plot and the skewness / kurtosis are the evidence.
% WRITES  Analysis_synced/claude_wood_final/normality_by_test.csv (every number set), normality_residuals.csv, normality_qq_residuals.png
% LIMITS: the tests in the collision slides (signed-rank), kinds (signed-rank, Friedman), orientation (signed-rank) and Test3 (mostly signed-rank /
%         mixed models) are not checked here: the rank tests do not need normality, and the Test3 mixed models are not refitted.

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
clean = fullfile(root, 'claude_wood_clean');
out  = fullfile(root, 'claude_wood_final');  if ~isfolder(out), mkdir(out); end

P = load(fullfile(clean, 'perf_features.mat'), 'T');                 P = P.T;
E = load(fullfile(clean, 'eda_features_v2.mat'), 'T');               E = E.T;
Y = load(fullfile(clean, 'eye_features_v2.mat'), 'T');               Y = Y.T;
Fz = load(fullfile(clean, 'force_vibration_features_clean.mat'), 'T'); Fz = Fz.T;
logf = @(x) log(x + 0 ./ (x > 0));                                    % non-positive -> NaN
%        label                 table  column              transform
meas = { 'Completion time',     P,  'duration_s',          [];
         'Collisions per trial', P, 'n_collisions',        [];
         'log TSSV',            Fz, 'tssv',                logf;
         'log TSSF',            Fz, 'tssf',                logf;
         'SCL (minus rest)',    E,  'scl_mean_bc',         [];
         'SCR frequency',       E,  'scr_freq',            [];
         'SCR amplitude',       E,  'scr_mean_amp_bc',     [];
         'Pupil',               Y,  'pupil_mean_norm',     [];
         'Saccade rate',        Y,  'saccade_rate',        [];
         'Fixation rate',       Y,  'fixation_rate',       [];
         'Fixation duration',   Y,  'fixation_mean_dur',   [];
         'Gaze entropy',        Y,  'gaze_entropy',        [] };
nM = size(meas, 1);
names = {'Baseline1', 'Test1', 'Training', 'Baseline2', 'Test2', 'Test3'};

rows = {};          % family, measure, contrast, group, n, skewness, lilliefors p, not normal?, p parametric, p rank, disagree?
MM = cell(nM, 1);   % matrices for part C
for i = 1:nM
    tf = meas{i, 4};   if isempty(tf), tf = @(x) x; end
    M = claude_metric_matrices(meas{i, 2}, meas{i, 3}, tf, 5, 10, 3);
    MM{i} = M;   nS = numel(M.grp);   hf = M.grp;
    V = [reshape(mean(M.BL(:, 1, :), 1, 'omitnan'), nS, 1), M.TE(1, :)', reshape(mean(mean(M.TR, 2, 'omitnan'), 1, 'omitnan'), nS, 1), ...
         reshape(mean(M.BL(:, 2, :), 1, 'omitnan'), nS, 1), M.TE(2, :)', M.TE(3, :)'];
    % ---- part A: paired changes within a group
    for pr = {[1 4], [2 5]}
        d = V(:, pr{1}(2)) - V(:, pr{1}(1));
        for g = 0:1
            x = d(hf == g & isfinite(d));
            [sk, pl, bad] = local_norm(x);
            pt = NaN;  pw = NaN;
            if numel(x) >= 4, [~, pt] = ttest(x);  pw = signrank(x); end
            rows(end+1, :) = {'A paired change', meas{i, 1}, sprintf('%s -> %s', names{pr{1}(1)}, names{pr{1}(2)}), ternary(g, 'HF', 'NHF'), numel(x), sk, pl, bad, pt, pw, (pt < .05) ~= (pw < .05)}; %#ok<SAGROW>
        end
    end
    % ---- part B: HF vs NHF
    cont = {'Baseline1', V(:, 1); 'Training mean', V(:, 3); 'Baseline2 - Baseline1', V(:, 4) - V(:, 1); 'Test2 - Test1', V(:, 5) - V(:, 2); 'Test3', V(:, 6)};
    for c = 1:size(cont, 1)
        v = cont{c, 2};   a = v(~hf & isfinite(v));   b = v(hf & isfinite(v));
        [ska, pla, bada] = local_norm(a);   [skb, plb, badb] = local_norm(b);
        pt = NaN;  pw = NaN;
        if numel(a) >= 3 && numel(b) >= 3, [~, pt] = ttest2(a, b, 'Vartype', 'unequal');  pw = ranksum(a, b); end
        sks = [ska skb];   [~, wk] = max(abs(sks));
        rows(end+1, :) = {'B HF vs NHF', meas{i, 1}, cont{c, 1}, sprintf('NHF n=%d / HF n=%d', numel(a), numel(b)), numel(a) + numel(b), sks(wk), min(pla, plb), bada || badb, pt, pw, (pt < .05) ~= (pw < .05)}; %#ok<SAGROW>
    end
end
R = cell2table(rows, 'VariableNames', {'family', 'measure', 'contrast', 'group', 'n', 'skewness', 'lilliefors_p', 'clearly_not_normal', 'p_parametric', 'p_rank', 'disagree_at_05'});
writetable(R, fullfile(out, 'normality_by_test.csv'));

fprintf('\n=== PARTS A and B: values behind the t-tests ===\n');
for fam = {'A paired change', 'B HF vs NHF'}
    s = strcmp(R.family, fam{1});   n = sum(s);
    fprintf('%s: %d number sets; clearly not normal %d (%.0f %%); |skewness| > 1: %d; t-test and rank test on different sides of .05: %d\n', ...
        fam{1}, n, sum(R.clearly_not_normal(s)), 100 * mean(R.clearly_not_normal(s)), sum(abs(R.skewness(s)) > 1), sum(R.disagree_at_05(s)));
end
fprintf('\nTests where the parametric and the rank p are on different sides of .05 (look at these first):\n');
D = R(R.disagree_at_05, {'family', 'measure', 'contrast', 'group', 'n', 'skewness', 'p_parametric', 'p_rank'});
disp(D);
fprintf('Measures with the most non-normal number sets (of %d each):\n', sum(strcmp(R.measure, meas{1, 1})));
cnt = zeros(nM, 1);   for i = 1:nM, cnt(i) = sum(R.clearly_not_normal(strcmp(R.measure, meas{i, 1}))); end
disp(table(meas(:, 1), cnt, 'VariableNames', {'measure', 'not_normal_sets'}));

% ---- part C: residuals of the training mixed model
fprintf('\n=== PART C: residuals of the training mixed model (one per measure) ===\n');
fig = figure('Position', [50 50 1500 1000], 'Color', 'w');
res = {};
for i = 1:nM
    M = MM{i};   [L, Rp, Sb] = ndgrid(1:size(M.TR, 1), 1:size(M.TR, 2), 1:size(M.TR, 3));
    y = M.TR(:);   ok = isfinite(y);
    D = table(y(ok), double(M.grp(Sb(ok))), categorical(L(ok)), Rp(ok) - 5.5, categorical(Sb(ok)), 'VariableNames', {'y', 'haptic', 'level', 'rep', 'subject'});
    D.y = (D.y - mean(D.y)) / std(D.y);                           % the scale does not matter for the residual shape
    try
        m = fitlme(D, 'y ~ haptic*level + haptic*rep + (1+rep|subject)', 'FitMethod', 'REML');   how = 'random slope';
    catch
        m = fitlme(D, 'y ~ haptic*level + haptic*rep + (1|subject)', 'FitMethod', 'REML');       how = 'random intercept only (slope model failed)';
    end
    r = residuals(m);   r = (r - mean(r)) / std(r);
    sk = skewness(r);   ku = kurtosis(r) - 3;
    [~, pl] = lillietest(r);
    res(end+1, :) = {meas{i, 1}, numel(r), numel(unique(D.subject)), sk, ku, pl, how}; %#ok<SAGROW>
    subplot(3, 4, i);  hold on
    q = sort(r);   th = norminv(((1:numel(q)) - 0.5) / numel(q));
    plot(th, q, '.', 'Color', [42 99 190] / 255, 'MarkerSize', 4);   plot([-4 4], [-4 4], 'k-');
    xlim([-4 4]);  ylim([-6 6]);  title(sprintf('%s\nskew %.1f, excess kurtosis %.1f', meas{i, 1}, sk, ku), 'FontSize', 9);
    if mod(i, 4) == 1, ylabel('residual quantile'); end
    if i > 8, xlabel('normal quantile'); end
end
sgtitle('Q-Q plot of the standardized residuals of the training mixed model (dots on the line = normal)');
exportgraphics(fig, fullfile(out, 'normality_qq_residuals.png'), 'Resolution', 150);
Rr = cell2table(res, 'VariableNames', {'measure', 'n_obs', 'n_subjects', 'skewness', 'excess_kurtosis', 'lilliefors_p', 'model'});
writetable(Rr, fullfile(out, 'normality_residuals.csv'));
disp(Rr);
fprintf('Rule of thumb: |skewness| < 1 and |excess kurtosis| < 2 and dots close to the line = acceptable for a mixed model with this many observations.\n');
fprintf('Files in %s\n', out);

%% ----------------------------------------------------------------------------------------------------------------
function [sk, pl, bad] = local_norm(x)
% skewness, Lilliefors p and the verdict "clearly not normal" for one set of numbers
x = x(isfinite(x));   sk = NaN;   pl = NaN;   bad = false;
if numel(x) < 4, return, end
sk = skewness(x);
try, [~, pl] = lillietest(x); catch, pl = NaN; end
bad = (isfinite(pl) && pl < .05) || abs(sk) > 1;
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end
