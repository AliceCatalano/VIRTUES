% claude_wood_extra_tests  -  extra tests on the SYNCHRONISED rerun (read-only: nothing old is edited, nothing of the rerun is overwritten).
%
% RUN AFTER:  claude_wood_rerun_synced (figures step)  -> it creates the files this script reads.
% OUTPUT:     ~/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/extra_tests/   (one .csv per test + extra_tests_report.txt)
%
% WHAT IT READS (all produced by the rerun; nothing is recomputed from the raw CSVs)
%   Claude_outputs/collision_response/collision_response_<saccade|pupil|scl|scr>.mat : table X, one row per collision / control moment
%        (subject, HF, phase, level, is_control, t, intensity_g, rise_pre, rise_post)
%   perf_features.mat, eda_features_after5s.mat, eye_features_v2.mat : per-trial feature tables (same ones as the phase plots)
%   Virtues_Data_synced/<subject>/resting_state/<sNN>_r1, _r2 (eye.mat, events.mat) : raw pupil of the two resting states (test C only)
%
% DEFINITIONS USED EVERYWHERE (same as claude_collision_response.m, which is NOT changed)
%   D (per subject, phase, signal) = mean(rise_post of collisions) - mean(rise_post of control moments)   ("collision minus control")
%   a subject counts if it has >= 2 collisions AND >= 2 controls in that phase (MINEV = 2, as in the original).
%   Collisions are already the "isolated" ones of the original script, so "isolated collision vs collision-free control" IS this D.
%   z-score (only used inside the family models of test A) = D divided by the standard deviation of D over all subjects of that signal and phase.
%   p-values are uncorrected. Rank tests (signrank / ranksum) are used, not t-tests.
%
% ASSUMPTIONS TO CHECK (I could not verify them without MATLAB)
%   1. Two families, tested separately and never pooled: EYE = saccade rate, pupil;  SKIN = SCL, SCR.
%   2. Test3: HF has feedback OFF and NHF has feedback ON (as you described). Group labels come from the last letter of the subject name.
%   3. Test C uses the two 3-min RESTING STATES (<subject>/resting_state/<sNN>_r1 and _r2; I ASSUME the folder of the second one is
%      called _r2, as eye_rest_baseline.m names the first _r1). Raw pupil, because pupil_mean_norm is already normalised to rest 1.
%      "Improvement" = seconds faster in the elastic Baseline2 than Baseline1 (mean over the 5 levels).
%   4. Test E is a PROXY for the NIDAQ leakage check (collision intensity in g by phase/group). The real check needs the NIDAQ
%      accelerometer; I did not use it. "Hand-written counts" are not in any file I know of, so they are NOT used.

root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_csv', 'extra_tests');  if ~isfolder(out), mkdir(out); end
rep  = fopen(fullfile(out, 'extra_tests_report.txt'), 'w');
P = @(varargin) say(rep, varargin{:});
tag = {'saccade', 'pupil', 'scl', 'scr'};                         % file names
nm  = {'saccade rate', 'pupil', 'SCL', 'SCR'};                    % names used in every output
family = {'EYE', 'EYE', 'SKIN', 'SKIN'};                          % two families, tested separately, never pooled
modality = family;
X = cell(1, 4);
for k = 1:4
    f = fullfile(root, 'Claude_outputs', 'collision_response', sprintf('collision_response_%s.mat', tag{k}));
    L = load(f, 'X');  X{k} = L.X;
end
P('claude_wood_extra_tests  %s\n', datestr(now));

%% A. Training: which signals react to collisions in NHF vs HF?  (each signal on its own; the two families tested separately)
% Families: EYE = saccade rate, pupil.   SKIN = SCL, SCR.   The four signals are NEVER pooled into one index.
P('\n=== A. Training: collision-minus-control, NHF vs HF, per signal and per family ===\n');
Zc = {};   rowsA = {};
for k = 1:4
    [subj, hf, D, ~] = subject_D(X{k}, {'Training'});
    z = D / std(D, 'omitnan');                       % only gives the two signals of a family one scale inside that family's model
    p = nan;  if sum(hf == 0) >= 3 && sum(hf == 1) >= 3, p = ranksum(D(hf == 0), D(hf == 1)); end
    rowsA(end+1, :) = {nm{k}, family{k}, sum(hf == 0), median(D(hf == 0), 'omitnan'), sum(hf == 1), median(D(hf == 1), 'omitnan'), p}; %#ok<AGROW>
    Zc{end+1} = table(string(subj), hf, repmat(string(family{k}), numel(z), 1), repmat(string(nm{k}), numel(z), 1), z, ...
        'VariableNames', {'subject', 'HF', 'family', 'signal', 'z'}); %#ok<AGROW>
end
Z = vertcat(Zc{:});
TA = cell2table(rowsA, 'VariableNames', {'signal', 'family', 'n_NHF', 'median_D_NHF', 'n_HF', 'median_D_HF', 'p_ranksum_NHF_vs_HF'});
writetable(TA, fullfile(out, 'A_group_difference_per_signal.csv'));   P('%s\n', evalc('disp(TA)'));
for fam = {'EYE', 'SKIN'}
    try   % one model per family: z ~ group * signal + (1|subject)
        Zf = Z(Z.family == fam{1}, :);  Zf.subject = categorical(Zf.subject);  Zf.HF = double(Zf.HF);  Zf.signal = categorical(Zf.signal);
        m = fitlme(Zf, 'z ~ HF*signal + (1|subject)');   writetable(dataset2table_safe(m.Coefficients), fullfile(out, ['A_lme_' fam{1} '.csv']));
        P('%s family, LME z ~ HF*signal + (1|subject): row "HF" = group difference of the reference signal (first alphabetically); row "HF:signal_..." = how much the other signal differs.\n%s\n', fam{1}, evalc('disp(m.Coefficients)'));
    catch err, P('LME %s failed (%s)\n', fam{1}, err.message); end
end

%% B. Test3 (feedback swapped): does the pattern swap?
P('\n=== B. Training vs Test3 (HF: feedback ON -> OFF, NHF: OFF -> ON) ===\n');
P('Prediction of the idea: SKIN signals (SCL, SCR) should rise in NHF and fall in HF; EYE signals (saccade rate, pupil) the opposite.\n');
rowsB = {};
for k = 1:4
    [s1, h1, D1, Dp1] = subject_D(X{k}, {'Training'});   [s3, h3, D3, Dp3] = subject_D(X{k}, {'Test3'});
    for g = 0:1
        [~, i1, i3] = intersect(s1(h1 == g), s3(h3 == g));
        a = D1(h1 == g);  b = D3(h3 == g);  a = a(i1);  b = b(i3);
        ap = Dp1(h1 == g);  bp = Dp3(h3 == g);  ap = ap(i1);  bp = bp(i3);
        p = nan;  if numel(a) >= 5, p = signrank(b, a); end
        pt3 = nan;  if numel(b) >= 5, pt3 = signrank(b); end
        rowsB(end+1, :) = {nm{k}, family{k}, ternary(g, 'HF', 'NHF'), numel(a), median(a), median(b), median(b - a), sum(b > a), p, pt3, median(ap), median(bp)}; %#ok<AGROW>
    end
end
TB = cell2table(rowsB, 'VariableNames', {'signal', 'modality', 'group', 'n_both', 'median_D_training', 'median_D_test3', 'median_change', 'n_up', 'p_signrank_change', 'p_test3_vs_0', 'median_Dpre_training', 'median_Dpre_test3'});
writetable(TB, fullfile(out, 'B_training_vs_test3.csv'));   P('%s\n', evalc('disp(TB)'));
rowsB2 = {};   % difference of the change between groups (the real test of "swap")
for k = 1:4
    [s1, h1, D1, ~] = subject_D(X{k}, {'Training'});   [s3, h3, D3, ~] = subject_D(X{k}, {'Test3'});
    [common, i1, i3] = intersect(s1, s3);   ch = D3(i3) - D1(i1);   hh = h1(i1);
    p = nan;  if sum(hh == 0) >= 3 && sum(hh == 1) >= 3, p = ranksum(ch(hh == 0), ch(hh == 1)); end
    rowsB2(end+1, :) = {nm{k}, sum(hh == 0), median(ch(hh == 0)), sum(hh == 1), median(ch(hh == 1)), p}; %#ok<AGROW>
end
TB2 = cell2table(rowsB2, 'VariableNames', {'signal', 'n_NHF', 'median_change_NHF', 'n_HF', 'median_change_HF', 'p_ranksum_change_NHF_vs_HF'});
writetable(TB2, fullfile(out, 'B_swap_test_group_difference_of_change.csv'));
P('Group difference of (Test3 - Training); a swap shows as opposite signs in NHF and HF:\n%s\n', evalc('disp(TB2)'));

%% C. Pupil drop Baseline1 -> Baseline2: learning or time on task?
P('\n=== C. Pupil drop vs improvement ===\n');
try
    cfg = config();  cfg.data_root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
    bad_eye = {'subject_s12H', 'subject_s15H'};
    Pf = load(fullfile(root, 'perf_features.mat'), 'T');   M = claude_metric_matrices(Pf.T, 'duration_s', [], 5, 10, 3);
    dur_gain = squeeze(mean(M.BL(:, 1, :) - M.BL(:, 2, :), 1, 'omitnan'));            % seconds faster in Baseline2 (positive = learned)
    % RESTING STATES: <data_root>/<subject>/resting_state/<sNN>_r1 (before training) and ..._r2 (after), 180 s each, same folder logic and
    % same start/end rule as eye_rest_baseline.m (block = last 180 s before the RESTING_END event). I ASSUME the second one is called _r2.
    % Mean raw pupil (mm, blinks removed) over the whole block minus the first 5 s ("full"), and over 5-15 s ("first10", the window that
    % eye_rest_baseline uses to normalise every pupil value).
    subj = M.subjects;   raw = nan(numel(subj), 2);   raw10 = nan(numel(subj), 2);   n_missing = 0;
    for s = 1:numel(subj)
        if ismember(subj{s}, bad_eye), continue, end
        for b = 1:2
            d = fullfile(cfg.data_root, subj{s}, 'resting_state', sprintf('%s_r%d', strrep(subj{s}, 'subject_', ''), b));
            try
                [~, t_end] = safe_trial_window(fullfile(d, 'events.mat'));   t0 = t_end - 180;
                pr = eye_preprocess(fullfile(d, 'eye.mat'), cfg, t0 + 5, t_end);   v = pr.pupil(isfinite(pr.pupil));   raw(s, b) = mean(v);
                pr = eye_preprocess(fullfile(d, 'eye.mat'), cfg, t0 + 5, t0 + 15);   v = pr.pupil(isfinite(pr.pupil));  raw10(s, b) = mean(v);
            catch
                n_missing = n_missing + 1;
            end
        end
    end
    P('Rest blocks not read (missing folder, no RESTING_END, or no valid pupil): %d of %d\n', n_missing, 2 * numel(subj));
    dp = raw(:, 2) - raw(:, 1);                                                          % raw pupil change B2 - B1 (mm)
    grp = double(M.grp(:));  ok = isfinite(dp) & isfinite(dur_gain);
    TC = table(string(subj(:)), grp, raw(:, 1), raw(:, 2), dp, raw10(:, 2) - raw10(:, 1), dur_gain, 'VariableNames', {'subject', 'HF', 'pupil_rest1_mm', 'pupil_rest2_mm', 'rest2_minus_rest1_full', 'rest2_minus_rest1_first10s', 'seconds_faster_baseline2'});
    writetable(TC, fullfile(out, 'C_pupil_drop_vs_improvement.csv'));
    d10 = raw10(:, 2) - raw10(:, 1);
    for g = 0:2
        sel = isfinite(dp) & (grp == g | g == 2);   sel10 = isfinite(d10) & (grp == g | g == 2);
        if sum(sel) >= 5, P('Raw pupil rest2 - rest1 (full 3 min), %s: median %.3f mm, n=%d, signrank p = %.3g | first 10 s window: median %.3f mm, p = %.3g\n', ternary(g == 2, 'all', ternary(g, 'HF', 'NHF')), median(dp(sel)), sum(sel), signrank(dp(sel)), median(d10(sel10)), signrank(d10(sel10))); end
    end
    for g = [0 1 2]
        sel = ok & (grp == g | g == 2);
        if sum(sel) >= 5, [rho, p] = corr(dp(sel), dur_gain(sel), 'Type', 'Spearman'); P('  Spearman pupil change vs seconds faster, %s: rho = %.2f, p = %.3g (n=%d)\n', ternary(g == 2, 'all', ternary(g, 'HF', 'NHF')), rho, p, sum(sel)); end
    end
    P('  If the drop is time on task, rho should be ~0. A drop that is larger in subjects who improved more points to learning.\n');
catch err, P('Test C failed: %s\n', err.message); end

%% D. Is the larger SCL rise over training in HF real?
P('\n=== D. SCL slope over the 5 training levels ===\n');
try
    L = load(fullfile(root, 'eda_features_after5s.mat'), 'T');   T = claude_apply_exclusions(L.T, 'eda_features_after5s.mat', 'scl_mean');
    M = claude_metric_matrices(T, 'scl_mean', [], 5, 10, 3);
    lv = squeeze(mean(M.TR, 2, 'omitnan'));                                              % 5 x subjects
    slope = nan(size(lv, 2), 1);  for s = 1:size(lv, 2), if sum(isfinite(lv(:, s))) >= 4, q = polyfit((1:5)', lv(:, s), 1); slope(s) = q(1); end, end
    l51 = lv(5, :)' - lv(1, :)';   grp = double(M.grp(:));
    xs = sort(slope(grp == 1 & isfinite(slope)));   xn = sort(slope(grp == 0 & isfinite(slope)));
    P('  NHF: n=%d, slope median %.3f uS/level, mean %.3f, mean without the 2 highest %.3f; L5-L1 median %.2f\n', numel(xn), median(xn), mean(xn), mean(xn(1:end-2)), median(l51(grp == 0 & isfinite(l51))));
    P('  HF : n=%d, slope median %.3f uS/level, mean %.3f, mean without the 2 highest %.3f; L5-L1 median %.2f\n', numel(xs), median(xs), mean(xs), mean(xs(1:end-2)), median(l51(grp == 1 & isfinite(l51))));
    P('  ranksum HF vs NHF slope: p = %.3g;  without the 2 highest of each group: p = %.3g\n', ranksum(slope(grp == 0 & isfinite(slope)), slope(grp == 1 & isfinite(slope))), ranksum(xn(1:end-2), xs(1:end-2)));
    writetable(table(string(M.subjects(:)), grp, slope, l51, 'VariableNames', {'subject', 'HF', 'scl_slope_per_level', 'scl_L5_minus_L1'}), fullfile(out, 'D_scl_slope_per_subject.csv'));
catch err, P('Test D failed: %s\n', err.message); end

%% E. Test3 collisions per minute: is the actuator leaking into the detector? (PROXY)
P('\n=== E. Collision intensity (g) by phase and group (proxy for feedback leakage) ===\n');
P('If vibration leaks into the audio detector, NHF (feedback ON in Test3) would show more LOW-intensity detections in Test3 than in Test1/2.\n');
Xs = X{1};  ev = Xs(Xs.is_control == 0, :);   rowsE = {};
for ph = {'Training', 'Test1', 'Test2', 'Test3'}
    for g = 0:1
        v = ev.intensity_g(strcmp(ev.phase, ph{1}) & ev.HF == g);  v = v(isfinite(v));
        rowsE(end+1, :) = {ph{1}, ternary(g, 'HF', 'NHF'), numel(v), median(v), prctile(v, 25), mean(v < 0.03)}; %#ok<AGROW>
    end
end
TE = cell2table(rowsE, 'VariableNames', {'phase', 'group', 'n_events_(saccade_isolation_rule)', 'median_g', 'p25_g', 'fraction_below_0.03g'});
writetable(TE, fullfile(out, 'E_collision_intensity_by_phase.csv'));   P('%s\n', evalc('disp(TE)'));
P('(Only collisions that passed the isolation rule of the saccade signal are in this table, so counts are lower than the real counts.)\n');

%% F. Speed vs accuracy within a subject
P('\n=== F. Within subject: slower trials = more collisions per minute? ===\n');
try
    Pf = load(fullfile(root, 'perf_features.mat'), 'T');   T = Pf.T;  T = T(~ismember(string(T.subject), "subject_s16N"), :);
    Md = claude_metric_matrices(T, 'duration_s', [], 5, 10, 3);   Mc = claude_metric_matrices(T, 'n_collisions', [], 5, 10, 3);
    nS = size(Md.TR, 3);  rho = nan(nS, 1);
    for s = 1:nS
        r = [];
        for l = 1:5
            d = squeeze(Md.TR(l, :, s))';  c = squeeze(Mc.TR(l, :, s))';  ok = isfinite(d) & isfinite(c) & d > 0;
            if sum(ok) >= 5, r(end+1) = corr(d(ok), 60 * c(ok) ./ d(ok), 'Type', 'Spearman'); end %#ok<AGROW>
        end
        if ~isempty(r), rho(s) = mean(r); end
    end
    grp = double(Md.grp(:));
    for g = 0:1, x = rho(grp == g & isfinite(rho)); P('  %s: n=%d, median rho(duration, collisions/min) = %.2f, %d of %d negative, signrank p = %.3g\n', ternary(g, 'HF', 'NHF'), numel(x), median(x), sum(x < 0), numel(x), signrank(x)); end
    P('  rho < 0: faster trials (short duration) have MORE collisions per minute (speed bought with accuracy).\n');
    P('  Note: collisions/min = n_collisions / duration, so a fixed collision count already gives rho < 0 by construction; the same test on raw n_collisions is below.\n');
    rho2 = nan(nS, 1);
    for s = 1:nS
        r = [];
        for l = 1:5
            d = squeeze(Md.TR(l, :, s))';  c = squeeze(Mc.TR(l, :, s))';  ok = isfinite(d) & isfinite(c);
            if sum(ok) >= 5, r(end+1) = corr(d(ok), c(ok), 'Type', 'Spearman'); end %#ok<AGROW>
        end
        if ~isempty(r), rho2(s) = mean(r); end
    end
    for g = 0:1, x = rho2(grp == g & isfinite(rho2)); P('  %s: median rho(duration, n_collisions) = %.2f, %d of %d negative, signrank p = %.3g  (negative = faster trials have MORE collisions)\n', ternary(g, 'HF', 'NHF'), median(x), sum(x < 0), numel(x), signrank(x)); end
    writetable(table(string(Md.subjects(:)), grp, rho, rho2, 'VariableNames', {'subject', 'HF', 'rho_duration_vs_coll_per_min', 'rho_duration_vs_n_collisions'}), fullfile(out, 'F_speed_accuracy_per_subject.csv'));
catch err, P('Test F failed: %s\n', err.message); end
P('\nDone. Files in %s\n', out);
fclose(rep);   % report file written; (a script keeps its variables, so close it explicitly)

%% ------------------------------------------------------------------------------------------------------------------------------
function [subj, hf, D, Dpre] = subject_D(X, phases)
% One row per subject: mean(rise_post) of collisions minus mean(rise_post) of controls in these phases (needs >= 2 of each).
in = ismember(X.phase, phases);   subs = unique(X.subject(in));
subj = {};  hf = [];  D = [];  Dpre = [];
for s = 1:numel(subs)
    m = in & strcmp(X.subject, subs{s});   rc = m & X.is_control == 0;   rk = m & X.is_control == 1;
    if sum(rc) < 2 || sum(rk) < 2, continue, end
    subj{end+1, 1} = subs{s};  hf(end+1, 1) = X.HF(find(m, 1));                                           %#ok<AGROW>
    D(end+1, 1)    = mean(X.rise_post(rc), 'omitnan') - mean(X.rise_post(rk), 'omitnan');                   %#ok<AGROW>
    Dpre(end+1, 1) = mean(X.rise_pre(rc), 'omitnan')  - mean(X.rise_pre(rk), 'omitnan');                    %#ok<AGROW>
end
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end

function say(fid, fmt, varargin)
s = sprintf(fmt, varargin{:});  fprintf('%s', s);  fprintf(fid, '%s', s);
end

function T = dataset2table_safe(C)
if istable(C), T = C; else, T = dataset2table(C); end
end
