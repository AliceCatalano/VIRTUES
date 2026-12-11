% claude_wood_test_feedback_hypothesis  -  confirmatory test of ONE pre-stated hypothesis (read-only, new file, nothing old is edited).
%
% HYPOTHESIS (fixed here, BEFORE looking at this test's result):
%   The response to a collision depends on whether the vibration feedback is ON:
%     feedback ON  -> larger SKIN response (SCL, SCR);   feedback OFF -> larger EYE response (saccade rate, pupil).
%   Feedback state: Training: HF = ON, NHF = OFF.   Test3: HF = OFF, NHF = ON   (the swap).   [ASSUMPTION: as you described; Test1/Test2 are not used]
%
% MODEL (per signal; D = collision minus control, per subject and phase, the same D as claude_wood_extra_tests.m, in z units)
%   z ~ HF + test3 + feedback + (1|subject)        feedback = 1 if ON, 0 if OFF; the coefficient "feedback" is the effect we test.
%   Because feedback is the group x phase interaction, group and phase main effects are in the model, so the test cannot be caused by
%   "HF subjects respond more" or "Test3 is different from Training" alone.
%   z = D divided by the SD of D over all subjects and both phases of that signal (puts effects in SD units; a free choice of mine).
%
% PRE-STATED DECISION RULES (my proposal, change them BEFORE running if you disagree)
%   PRIMARY tests (2): saccade rate (EYE, predicted feedback coefficient < 0) and SCR (SKIN, predicted > 0), one-sided, Holm-corrected for 2.
%       Why these two: the fast reactions to a single collision; SCL is a slow level and HF SCL was already higher before collisions;
%       pupil is slower and noisier. This choice is mine, it can be changed.
%   SECONDARY (2): pupil (< 0) and SCL (> 0), one-sided, reported uncorrected.
%   The hypothesis counts as SUPPORTED only if BOTH primary tests are significant (Holm-adjusted p < .05) in the predicted direction.
%   If neither is, the 95% CI tells how large an effect is still compatible with the data (reported as "smallest effect we could have
%   detected" = 2.8 x standard error, ~80% power, two-sided .05).
%   A cross-check without a model: change (Test3 - Training) per subject, NHF vs HF, rank-sum test; the prediction is the same sign pattern.
%
% OUTPUT: ~/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/extra_tests/G_feedback_hypothesis.csv and G_feedback_hypothesis_report.txt
% NEEDS: the collision_response_<signal>.mat files of the rerun (same as claude_wood_extra_tests.m).

root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_csv', 'extra_tests');  if ~isfolder(out), mkdir(out); end
rep  = fopen(fullfile(out, 'G_feedback_hypothesis_report.txt'), 'w');
P = @(varargin) say(rep, varargin{:});
tag = {'saccade', 'pupil', 'scl', 'scr'};   nm = {'saccade rate', 'pupil', 'SCL', 'SCR'};
family = {'EYE', 'EYE', 'SKIN', 'SKIN'};    pred = [-1 -1 +1 +1];          % predicted sign of the feedback coefficient
primary = [true false false true];
P('claude_wood_test_feedback_hypothesis  %s\n', datestr(now));

rows = {};
for k = 1:4
    L = load(fullfile(root, 'Claude_outputs', 'collision_response', sprintf('collision_response_%s.mat', tag{k})), 'X');  X = L.X;
    [s1, h1, D1] = subject_D(X, {'Training'});   [s3, h3, D3] = subject_D(X, {'Test3'});
    sd = std([D1; D3], 'omitnan');
    T = table(string([s1; s3]), [h1; h3], [zeros(numel(s1), 1); ones(numel(s3), 1)], [D1; D3] / sd, 'VariableNames', {'subject', 'HF', 'test3', 'z'});
    T.feedback = double((T.HF == 1 & T.test3 == 0) | (T.HF == 0 & T.test3 == 1));        % 1 = vibration feedback ON
    T.subject = categorical(T.subject);
    est = nan; se = nan; p2 = nan; df = nan;
    try
        m = fitlme(T, 'z ~ HF + test3 + feedback + (1|subject)');
        c = m.Coefficients;  i = strcmp(c.Name, 'feedback');   est = c.Estimate(i);  se = c.SE(i);  p2 = c.pValue(i);  df = c.DF(i);
    catch err, P('LME failed for %s: %s\n', nm{k}, err.message); end
    if est * pred(k) > 0, p1 = p2 / 2; else, p1 = 1 - p2 / 2; end                          % one-sided p in the predicted direction
    % model-free cross-check: change per subject, NHF vs HF
    [~, i1, i3] = intersect(s1, s3);   ch = D3(i3) - D1(i1);   hh = h1(i1);
    pr = nan;  if sum(hh == 0) >= 3 && sum(hh == 1) >= 3, pr = ranksum(ch(hh == 0), ch(hh == 1)); end
    rows(end+1, :) = {nm{k}, family{k}, primary(k), pred(k), numel(unique(T.subject(T.test3 == 0))), numel(unique(T.subject(T.test3 == 1))), ...
        est, se, est - 1.96 * se, est + 1.96 * se, 2.8 * se, p2, p1, NaN, median(ch(hh == 0)), median(ch(hh == 1)), pr}; %#ok<AGROW>
end
G = cell2table(rows, 'VariableNames', {'signal', 'family', 'primary', 'predicted_sign', 'n_subjects_training', 'n_subjects_test3', 'feedback_effect_SD', 'SE', ...
    'CI95_low', 'CI95_high', 'smallest_detectable_effect_SD', 'p_two_sided', 'p_one_sided_predicted_direction', 'p_holm_primary', ...
    'median_change_NHF', 'median_change_HF', 'p_ranksum_change_crosscheck'});
% Holm over the two primary tests (one-sided p)
ip = find(G.primary);  [ps, o] = sort(G.p_one_sided_predicted_direction(ip));   adj = min(1, cummax(ps .* (numel(ps):-1:1)'));
G.p_holm_primary(ip(o)) = adj;
writetable(G, fullfile(out, 'G_feedback_hypothesis.csv'));
P('\n%s\n', evalc('disp(G)'));

P('\nREADING (feedback_effect_SD > 0 = more response with feedback ON):\n');
for i = 1:height(G)
    ok = isfinite(G.feedback_effect_SD(i)) && sign(G.feedback_effect_SD(i)) == G.predicted_sign(i);
    P('  %-12s %-5s %s: effect %+.2f SD (95%% CI %+.2f to %+.2f), one-sided p = %.3g%s; direction %s the prediction\n', G.signal{i}, G.family{i}, ...
        ternary(G.primary(i), 'PRIMARY  ', 'secondary'), G.feedback_effect_SD(i), G.CI95_low(i), G.CI95_high(i), G.p_one_sided_predicted_direction(i), ...
        ternary(G.primary(i), sprintf(', Holm p = %.3g', G.p_holm_primary(i)), ''), ternary(ok, 'matches', 'is OPPOSITE to'));
end
supported = all(G.p_holm_primary(G.primary) < .05) && all(sign(G.feedback_effect_SD(G.primary)) == G.predicted_sign(G.primary));
P('\nVERDICT by the pre-stated rule: %s\n', ternary(supported, 'SUPPORTED (both primary tests significant in the predicted direction)', 'NOT supported'));
P('If not supported: effects larger than "smallest_detectable_effect_SD" would very probably have been seen; smaller ones cannot be excluded with these n.\n');
P('Done. Files in %s\n', out);
fclose(rep);   % report file written; (a script keeps its variables, so close it explicitly)

%% ------------------------------------------------------------------------------------------------------------------------------
function [subj, hf, D] = subject_D(X, phases)
% One row per subject: mean(rise_post) of collisions minus mean(rise_post) of controls in these phases (needs >= 2 of each).
in = ismember(X.phase, phases);   subs = unique(X.subject(in));
subj = {};  hf = [];  D = [];
for s = 1:numel(subs)
    m = in & strcmp(X.subject, subs{s});   rc = m & X.is_control == 0;   rk = m & X.is_control == 1;
    if sum(rc) < 2 || sum(rk) < 2, continue, end
    subj{end+1, 1} = subs{s};  hf(end+1, 1) = X.HF(find(m, 1));                                           %#ok<AGROW>
    D(end+1, 1)    = mean(X.rise_post(rc), 'omitnan') - mean(X.rise_post(rk), 'omitnan');                   %#ok<AGROW>
end
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end

function say(fid, fmt, varargin)
s = sprintf(fmt, varargin{:});  fprintf('%s', s);  fprintf(fid, '%s', s);
end
