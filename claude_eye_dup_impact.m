%% claude_eye_dup_impact.m
% Do the subjects with doubled eye rows change when we switch from the interpolated
% detector (eye_features_claude.mat) to the no-interpolation one (eye_features_nointerp.mat)?
% Needs: claude_eye_extract_features_nointerp.m and claude_eye_duplicate_scan.m run first.
% Read-only. Writes tables + figure to Claude_outputs/eye/dup_impact/

cfg = config();
eye_dir = fullfile(cfg.output_root, 'Claude_outputs', 'eye');
out_dir = fullfile(eye_dir, 'dup_impact');
if ~isfolder(out_dir), mkdir(out_dir); end

metrics   = {'saccade_rate', 'fixation_rate', 'fixation_mean_dur', 'gaze_entropy_fixed'};
min_pct   = 1;       % a recording counts as doubled above this % of doubled rows

%% 1. Load
New  = load(fullfile(eye_dir, 'eye_features_nointerp.mat')); New = New.T;
Old  = load(fullfile(eye_dir, 'eye_features_claude.mat'));   Old = Old.T;
Scan = load(fullfile(eye_dir, 'eye_duplicate_scan.mat')); Scan = Scan.T;

%% 2. Mark the doubled trials (match scan folders to subject|phase|acquisition)
scan_key = strings(height(Scan), 1);
for i = 1:height(Scan)
    p     = strsplit(Scan.folder{i}, '/');          % e.g. {'', 'level_L1', 'rep_01'}
    phase = regexprep(p{2}, '_R$', '');
    if numel(p) >= 3, acq = regexprep(p{3}, '_R$', ''); else, acq = 'main'; end
    scan_key(i) = string(Scan.subject{i}) + "|" + phase + "|" + acq;
end
doubled_keys = scan_key(Scan.pct_doubled > min_pct);

key = @(T) string(T.subject) + "|" + string(T.phase) + "|" + string(T.acquisition);
New.key = key(New);   Old.key = key(Old);
New.doubled = ismember(New.key, doubled_keys);
[found, where] = ismember(New.key, Old.key);

affected = unique(string(New.subject(New.doubled)));
fprintf('Trials: %d, doubled: %d, affected subjects: %d\n', height(New), sum(New.doubled), numel(affected));

%% 3. Per trial: new vs old, doubled vs clean trials
R = table();
for m = 1:numel(metrics)
    new_v = New.(metrics{m});
    old_v = nan(height(New), 1);
    old_v(found) = Old.(metrics{m})(where(found));
    for d = [false true]
        k = New.doubled == d & isfinite(new_v) & isfinite(old_v);
        row = table(string(metrics{m}), d, sum(k), ...
            median(new_v(k) - old_v(k)), median(new_v(k) ./ old_v(k)), corr(new_v(k), old_v(k), 'Type', 'Spearman'), ...
            'VariableNames', {'metric','doubled_trials','n','median_diff','median_ratio','spearman'});
        R = [R; row]; %#ok<AGROW>
    end
end
disp(R);

%% 4. Per subject: mean over trials, new vs old
subs = unique(string(New.subject));
S = table(subs, ismember(subs, affected), 'VariableNames', {'subject', 'affected'});
S.haptic = arrayfun(@(s) New.haptic(find(string(New.subject) == s, 1)), subs);
for m = 1:numel(metrics)
    new_v = New.(metrics{m});
    old_v = nan(height(New), 1);
    old_v(found) = Old.(metrics{m})(where(found));
    for s = 1:numel(subs)
        k = string(New.subject) == subs(s);
        S.([metrics{m} '_new'])(s) = mean(new_v(k), 'omitnan');
        S.([metrics{m} '_old'])(s) = mean(old_v(k), 'omitnan');
    end
    S.([metrics{m} '_pct']) = 100 * (S.([metrics{m} '_new']) - S.([metrics{m} '_old'])) ./ S.([metrics{m} '_old']);
end

fprintf('\nMean |%% change| new vs old, per subject:\n');
for m = 1:numel(metrics)
    pc = abs(S.([metrics{m} '_pct']));
    fprintf('  %-20s affected %6.1f%%   clean %6.1f%%\n', metrics{m}, mean(pc(S.affected), 'omitnan'), mean(pc(~S.affected), 'omitnan'));
end

%% 5. Group effect: HF - NHF, from subject means
G = table();
for m = 1:numel(metrics)
    for version = {'old', 'new', 'new_without_affected'}
        v = version{1};
        if strcmp(v, 'old'), x = S.([metrics{m} '_old']); use = true(height(S), 1);
        else,                x = S.([metrics{m} '_new']); use = true(height(S), 1);
        end
        if strcmp(v, 'new_without_affected'), use = ~S.affected; end
        hf = x(use & S.haptic);  nhf = x(use & ~S.haptic);
        [~, p] = ttest2(hf, nhf, 'Vartype', 'unequal');
        row = table(string(metrics{m}), string(v), sum(~isnan(nhf)), sum(~isnan(hf)), mean(nhf, 'omitnan'), mean(hf, 'omitnan'), ...
            mean(hf, 'omitnan') - mean(nhf, 'omitnan'), p, ...
            'VariableNames', {'metric','version','n_NHF','n_HF','mean_NHF','mean_HF','HF_minus_NHF','p_welch'});
        G = [G; row]; %#ok<AGROW>
    end
end
disp(G);
save(fullfile(out_dir, 'dup_impact_tables.mat'), 'R', 'S', 'G');

%% 6. Figure: per-trial new vs old (red = doubled trials)
fig = figure('Color', 'w', 'Position', [60 60 1100 900], 'Visible', 'off');
for m = 1:numel(metrics)
    subplot(2, 2, m); hold on
    new_v = New.(metrics{m});
    old_v = nan(height(New), 1);
    old_v(found) = Old.(metrics{m})(where(found));
    plot(old_v(~New.doubled), new_v(~New.doubled), '.', 'Color', [.6 .6 .6]);
    plot(old_v(New.doubled),  new_v(New.doubled),  '.', 'Color', [.85 .1 .1]);
    lim = [min([old_v; new_v]) max([old_v; new_v])];
    plot(lim, lim, 'k-');
    xlabel('interpolated (old)'); ylabel('no interpolation (new)'); title(strrep(metrics{m}, '_', ' '));
    if m == 1, legend({'clean trials', 'doubled trials'}, 'Location', 'best', 'Box', 'off'); end
end
print(fig, fullfile(out_dir, 'new_vs_old_trials.png'), '-dpng', '-r150'); close(fig);
fprintf('\nSaved to %s\n', out_dir);
