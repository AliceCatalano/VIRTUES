% claude_wood_force_per_duration  -  TSSF divided by the duration of the trial, across repetitions and phases   (standalone script, new file)
%
% RUN:  cd ~/VIRTUES;  claude_wood_force_per_duration
% WHY:  TSSF (total sum of squared force, from force_vibration_features_clean) grows with the length of the trial. If people get faster, TSSF falls
%       just because the trial is shorter. TSSF / duration removes that: it is the MEAN SQUARED FORCE per second, i.e. the square of the RMS force.
%       So sqrt(TSSF / duration) is the RMS force, and this is what is shown. ASSUMPTION: TSSF is a SUM over the samples of the trial (not a mean).
%       If it were already a mean, this ratio would be wrong: please check how perf_extract_force_vibration_features computes it.
% DATA: force_vibration_features_clean.mat (accelerometer and force exclusions already applied), duration_s from perf_features.mat (same trial:
%       subject, phase, acquisition). Trials without a match are left out and counted.
% WHAT: 1. per phase (Baseline1, Test1, Training, Baseline2, Test2, Test3): mean of the subjects' values, NHF and HF, three rows: duration,
%          TSSF, RMS force. Test3 lasts a fixed 180 s, so its duration is not a performance measure.
%       2. Training only, per repetition 1..10 (mean over the five levels), same three rows.
%       3. Tests (uncorrected, printed and written): RMS force Baseline1 vs Baseline2 and Test1 vs Test2 within each group (signed-rank), HF vs NHF in
%          every phase (rank-sum), and the slope of RMS force over the training repetitions per subject (signed-rank vs 0, NHF vs HF).
% LIMITS: orientation and position change between repetitions (see claude_wood_learning_blocks); levels are averaged without correction.
% WRITES  Analysis_synced/claude_wood_final/force_per_duration.png, force_per_duration_phases.csv, force_per_duration_tests.csv

here = fileparts(mfilename('fullpath'));  addpath(here);
root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_final');  if ~isfolder(out), mkdir(out); end
col_g = [42 99 190; 142 63 160] / 255;                       % NHF, HF: the colours of slide 4 of the final deck

F = load(fullfile(root, 'force_vibration_features_clean.mat'), 'T');   T = F.T;
P = load(fullfile(root, 'perf_features.mat'), 'T');                    P = P.T;
key = @(X) strcat(string(X.subject), '|', string(X.phase), '|', string(X.acquisition));
[found, loc] = ismember(key(T), key(P));
dur = nan(height(T), 1);   dur(found) = P.duration_s(loc(found));
fprintf('Force trials %d, with a duration %d (%d left out)\n', height(T), sum(found), sum(~found));
T.dur  = dur;
T.rms  = sqrt(T.tssf ./ dur);                                % RMS force, see ASSUMPTION
T.tssf = double(T.tssf);

names = {'Baseline1', 'Test1', 'Training', 'Baseline2', 'Test2', 'Test3'};
vars  = {'dur', 'tssf', 'rms'};   lab = {'Duration (s)', 'TSSF', 'RMS force = sqrt(TSSF / duration)'};
nS = [];   hf = [];   V = cell(1, 3);   TRv = cell(1, 3);
for i = 1:3
    M = claude_metric_matrices(T, vars{i}, [], 5, 10, 3);
    nS = numel(M.grp);   hf = M.grp;
    V{i} = [reshape(mean(M.BL(:, 1, :), 1, 'omitnan'), nS, 1), M.TE(1, :)', reshape(mean(mean(M.TR, 2, 'omitnan'), 1, 'omitnan'), nS, 1), ...
            reshape(mean(M.BL(:, 2, :), 1, 'omitnan'), nS, 1), M.TE(2, :)', M.TE(3, :)'];
    TRv{i} = reshape(mean(M.TR, 1, 'omitnan'), 10, nS)';       % subject x repetition (mean over the five levels)
end

fig = figure('Position', [50 50 1700 900], 'Color', 'w');
rows = {};   tests = {};
for i = 1:3
    subplot(3, 2, 2 * i - 1);  hold on                         % phases
    for g = 0:1
        X = V{i}(hf == g, :);
        errorbar((1:6) + (g - 0.5) * 0.12, mean(X, 1, 'omitnan'), std(X, 0, 1, 'omitnan') ./ sqrt(sum(isfinite(X), 1)), '-o', 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'LineWidth', 1.6);
    end
    set(gca, 'XTick', 1:6, 'XTickLabel', names, 'Box', 'off');  xlim([0.6 6.4]);  ylabel(lab{i});
    if i == 1, title('Phases (mean +- SE over subjects; blue NHF, purple HF)');  legend({'NHF', 'HF'}, 'Location', 'best'); end
    subplot(3, 2, 2 * i);  hold on                             % training repetitions
    for g = 0:1
        X = TRv{i}(hf == g, :);
        errorbar((1:10) + (g - 0.5) * 0.12, mean(X, 1, 'omitnan'), std(X, 0, 1, 'omitnan') ./ sqrt(sum(isfinite(X), 1)), '-o', 'Color', col_g(g + 1, :), 'MarkerFaceColor', col_g(g + 1, :), 'LineWidth', 1.6);
    end
    set(gca, 'XTick', 1:10, 'Box', 'off');  xlim([0.5 10.5]);
    if i == 1, title('Training, per repetition (mean over the five levels)'); end
    if i == 3, xlabel('repetition'); end
    for k = 1:6
        rows(end+1, :) = {lab{i}, names{k}, mean(V{i}(~hf, k), 'omitnan'), mean(V{i}(hf, k), 'omitnan'), sum(isfinite(V{i}(~hf, k))), sum(isfinite(V{i}(hf, k)))}; %#ok<SAGROW>
    end
end
exportgraphics(fig, fullfile(out, 'force_per_duration.png'), 'Resolution', 150);
Ph = cell2table(rows, 'VariableNames', {'measure', 'phase', 'mean_NHF', 'mean_HF', 'n_NHF', 'n_HF'});
writetable(Ph, fullfile(out, 'force_per_duration_phases.csv'));   disp(Ph);

% ---- tests on RMS force (i = 3); every p is uncorrected
R = V{3};   sg = @(a, b) signrank(a(isfinite(a) & isfinite(b)), b(isfinite(a) & isfinite(b)));
for g = 0:1
    gn = {'NHF', 'HF'};
    tests(end+1, :) = {sprintf('%s: Baseline1 -> Baseline2', gn{g + 1}), sum(isfinite(R(hf == g, 1)) & isfinite(R(hf == g, 4))), mean(R(hf == g, 4) - R(hf == g, 1), 'omitnan'), sg(R(hf == g, 1), R(hf == g, 4))}; %#ok<SAGROW>
    tests(end+1, :) = {sprintf('%s: Test1 -> Test2', gn{g + 1}),         sum(isfinite(R(hf == g, 2)) & isfinite(R(hf == g, 5))), mean(R(hf == g, 5) - R(hf == g, 2), 'omitnan'), sg(R(hf == g, 2), R(hf == g, 5))}; %#ok<SAGROW>
end
for k = 1:6
    a = R(~hf, k);  b = R(hf, k);  a = a(isfinite(a));  b = b(isfinite(b));
    tests(end+1, :) = {['HF vs NHF, ' names{k}], numel(a) + numel(b), mean(b) - mean(a), ranksum(a, b)}; %#ok<SAGROW>
end
sl = nan(nS, 1);   Y = TRv{3};
for s = 1:nS, ok = isfinite(Y(s, :));  if sum(ok) >= 5, b = polyfit(find(ok), Y(s, ok), 1);  sl(s) = b(1); end, end
for g = 0:1
    v = sl(hf == g & isfinite(sl));
    tests(end+1, :) = {sprintf('%s: slope of RMS force over training repetitions (per repetition)', gn{g + 1}), numel(v), mean(v), signrank(v)}; %#ok<SAGROW>
end
tests(end+1, :) = {'slope NHF vs HF', sum(isfinite(sl)), mean(sl(hf), 'omitnan') - mean(sl(~hf), 'omitnan'), ranksum(sl(~hf & isfinite(sl)), sl(hf & isfinite(sl)))};
Tt = cell2table(tests, 'VariableNames', {'test', 'n', 'estimate', 'p_uncorrected'});
writetable(Tt, fullfile(out, 'force_per_duration_tests.csv'));   disp(Tt);
fprintf('Files in %s\n', out);
