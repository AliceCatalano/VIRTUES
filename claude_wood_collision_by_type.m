% claude_wood_collision_by_type  -  are the collision responses carried by one KIND of collision, or by all of them?   (standalone script, new file)
%
% RUN:  cd ~/VIRTUES;  claude_wood_collision_control;  claude_wood_collision_by_type
%       (the first one must be run once more: it now saves fixed_control_traces.mat. The second one takes seconds.)
%
% INPUT  Analysis_synced/claude_wood_control/fixed_control_traces.mat   every collision with its trace, its control trace and (collision - control)
%        Analysis_synced/claude_wood_csv/extra_tests/S_collision_spectra.csv   the kind (cluster) of every collision (claude_wood_collision_spectra)
% THE FOUR KINDS (medians from S_report.txt; a cluster is a description of the accelerometer signal, not proof of a different physical event)
%        1 strong, long decay   0.55 g, 135 Hz, half-decay 15 ms      2 weak             0.27 g, 138 Hz
%        3 slow                 peak at 6 Hz, rise 34 ms (possibly not a real impact: still to be checked on video)
%        4 high frequency       0.40 g, 182 Hz
% MATCH  same subject, phase, level, repetition and collision time (within 10 ms). Collisions without a kind (accelerometer exclusions, no
%        NIDAQ signal) are left out; the number is printed.
% PHASE  Training only (control = 7 s before the start). Baselines have no kinds (not clustered); the tests have too few collisions to split in four.
% GROUPS HF and NHF are pooled, because splitting by group and by kind leaves very few collisions per subject.
% VALUE  as in claude_wood_collision_control: (after - reference) at the collision minus the same at its control. Per subject and kind the mean,
%        subjects with >= 2 collisions of that kind.
% TESTS  each kind against 0 (signed-rank).  Do the kinds differ? Friedman test on the subjects who have all four kinds (paired comparison).
%        p_fdr = Benjamini-Hochberg over the 16 tests against 0.
%        Added after seeing the first results (so: exploratory): strong collisions against weak and against high frequency, paired within
%        subject (signed-rank), written to by_type_strong_vs_others.csv.
% FIGURES  by_type_timecourse.png  change from the reference window around the collision, one line per kind; grey dashed = controls
%          by_type_subjects.png    one dot per subject and kind (collision - control), black bar = median
% WRITES Analysis_synced/claude_wood_control/by_type.csv, by_type_difference.csv and the two figures.

root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_control');
f = fullfile(out, 'fixed_control_traces.mat');
assert(isfile(f), 'Run claude_wood_collision_control first: %s is missing', f);
L = load(f);
S = readtable(fullfile(root, 'claude_wood_csv', 'extra_tests', 'S_collision_spectra.csv'));
S = S(strcmp(S.phase, 'Training') & isfinite(S.cluster), :);
kname = {'strong, long decay', 'weak', 'slow', 'high frequency'};
col   = [216 90 48; 120 120 120; 29 158 117; 83 74 183] / 255;
key  = @(subj, lv, rp) strcat(string(subj), "|", string(lv), "|", string(rp));
Skey = key(S.subject, S.level, S.rep);

res = {};   dif = {};   pw = {};
f1 = figure('Position', [50 50 1700 450], 'Color', 'w');
f2 = figure('Position', [50 550 1700 450], 'Color', 'w');
for k = 1:4
    X = cell2table(L.rows{k}, 'VariableNames', L.vn);
    in = strcmp(X.phase, 'Training');
    X = X(in, :);   Yc = L.Tc{k}(in, :);   Yk = L.Tk{k}(in, :);   tau = L.tau{k};
    Xkey = key(X.subject, X.level, X.rep);
    kind = nan(height(X), 1);
    for i = 1:height(X)
        j = find(Skey == Xkey(i) & abs(S.t_collision - X.t_collision(i)) < 0.01, 1);
        if ~isempty(j), kind(i) = S.cluster(j); end
    end
    fprintf('%s: %d training collisions, %d without a kind\n', L.name{k}, height(X), sum(isnan(kind)));
    inref = tau > L.ref{k}(1) & tau < L.ref{k}(2);
    Zc = Yc - mean(Yc(:, inref), 2, 'omitnan');   Zk = Yk - mean(Yk(:, inref), 2, 'omitnan');   % change from the reference window

    subs = unique(X.subject);   V = nan(numel(subs), 4);
    figure(f1);  subplot(1, 4, k);  hold on
    h = gobjects(1, 4);   leg = cell(1, 4);
    for c = 1:4
        A = nan(0, numel(tau));   nev = 0;
        for s = 1:numel(subs)
            r = kind == c & strcmp(X.subject, subs{s});
            if sum(r) < L.MINEV, continue, end
            V(s, c) = mean(X.post(r), 'omitnan');
            A(end+1, :) = mean(Zc(r, :), 1, 'omitnan'); %#ok<SAGROW>
            nev = nev + sum(r);
        end
        h(c) = plot(tau, mean(A, 1, 'omitnan'), '-', 'Color', col(c, :), 'LineWidth', 2);
        leg{c} = sprintf('%s (%d subj, %d coll)', kname{c}, size(A, 1), nev);
        v = V(isfinite(V(:, c)), c);
        p = NaN;   if numel(v) >= 5, p = signrank(v); end
        res(end+1, :) = {L.name{k}, c, kname{c}, numel(v), nev, median(v), sum(v > 0), p}; %#ok<SAGROW>
    end
    B = nan(0, numel(tau));                                       % controls of all collisions with a kind
    for s = 1:numel(subs)
        r = isfinite(kind) & strcmp(X.subject, subs{s});
        if sum(r) >= L.MINEV, B(end+1, :) = mean(Zk(r, :), 1, 'omitnan'); end %#ok<SAGROW>
    end
    hk = plot(tau, mean(B, 1, 'omitnan'), '--', 'Color', [.6 .6 .6], 'LineWidth', 1.5);
    xline(0, 'k');  title(L.name{k});  xlabel('Time from collision (s)');
    if k == 1, ylabel('change from the reference window'); end
    legend([h hk], [leg {'controls'}], 'Location', 'southoutside', 'FontSize', 7, 'Box', 'off');

    figure(f2);  subplot(1, 4, k);  hold on
    for c = 1:4
        v = V(isfinite(V(:, c)), c);
        plot(c + 0.25 * (rand(size(v)) - 0.5), v, 'o', 'MarkerFaceColor', col(c, :), 'MarkerEdgeColor', 'w', 'MarkerSize', 5);
        plot(c + [-.25 .25], median(v) * [1 1], 'k', 'LineWidth', 2.5);
    end
    yline(0, ':');  xlim([0.5 4.5]);  set(gca, 'XTick', 1:4, 'XTickLabel', kname, 'FontSize', 8);  title([L.name{k} ': collision - control']);

    for c = [2 4]                                                 % strong against another kind, same subjects
        d = V(:, 1) - V(:, c);   d = d(isfinite(d));
        pw(end+1, :) = {L.name{k}, kname{c}, numel(d), median(d), sum(d > 0), signrank(d)}; %#ok<SAGROW>
    end

    full = V(all(isfinite(V), 2), :);                             % subjects with all four kinds
    p = NaN;   if size(full, 1) >= 5, p = friedman(full, 1, 'off'); end
    dif(end+1, :) = {L.name{k}, size(full, 1), median(full(:, 1)), median(full(:, 2)), median(full(:, 3)), median(full(:, 4)), p}; %#ok<SAGROW>
end
R = cell2table(res, 'VariableNames', {'signal', 'cluster', 'kind', 'n_subjects', 'n_collisions', 'median_response', 'n_subj_positive', 'p_vs_0'});
% Benjamini-Hochberg over all tests against 0
[ps, o] = sort(R.p_vs_0);   m = sum(isfinite(ps));
q = ps(1:m) .* m ./ (1:m)';   q = min(1, flipud(cummin(flipud(q))));
R.p_fdr = nan(height(R), 1);   R.p_fdr(o(1:m)) = q;
D = cell2table(dif, 'VariableNames', {'signal', 'n_subjects_all_kinds', 'median_strong', 'median_weak', 'median_slow', 'median_high_freq', 'p_friedman'});
writetable(R, fullfile(out, 'by_type.csv'));
writetable(D, fullfile(out, 'by_type_difference.csv'));
disp(R);   fprintf('Do the kinds differ? (subjects with all four kinds)\n');   disp(D);
W = cell2table(pw, 'VariableNames', {'signal', 'strong_minus', 'n_subjects', 'median_difference', 'n_subj_strong_higher', 'p_signrank'});
writetable(W, fullfile(out, 'by_type_strong_vs_others.csv'));   disp(W);
figure(f1);  sgtitle('Training, HF and NHF pooled. Response around each kind of collision.');
exportgraphics(f1, fullfile(out, 'by_type_timecourse.png'), 'Resolution', 150);
figure(f2);  sgtitle('Training, HF and NHF pooled. One dot per subject.');
exportgraphics(f2, fullfile(out, 'by_type_subjects.png'), 'Resolution', 150);
fprintf('Files in %s\n', out);
