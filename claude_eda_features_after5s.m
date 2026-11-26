%% claude_eda_features_after5s.m
% Skin-conductance features WITHOUT the first TRIM seconds of every trial.
% Why: gsr_preprocess.m runs cvxEDA on each trial alone, so the phasic part (SCR) is forced to start at 0 and needs about 4-5 s
% to reach its usual level, while the tonic part (SCL) is a little too high there. Part of the start is an edge artefact.
% Nothing is reprocessed: the SCL/SCR traces come from gsr_preprocessed.mat, and the features are the core definitions
% (gsr_extract_features_v2.m) applied to the trace from TRIM s on. Same rows as eda_features_v2.mat.
%   replaced: scl_mean, scl_range, scl_slope, scr_freq, scr_mean_amp, scr_max_amp, scr_auc, scl_mean_bc, scl_mean_pctchg, scr_mean_amp_bc
%   kept:     everything else (gsr_mean/std/rms use the measured conductance and need no decomposition)
%   removed:  the collision_scr_* columns (they would need their own start rule; claude_collision_response.m handles that)
% Resting-state reference: not recomputed, it is read back from the core table (scr_mean_amp / scr_mean_amp_bc, scl_mean - scl_mean_bc).
% A trial that claude_gsr_trial_ok.m rejects (tonic below 0 = failed split, dead channel, flat channel) gets NaN in all replaced columns.
% Writes <output_root>/eda_features_after5s.mat (variable T).

clear; clc; cfg = config();
TRIM = 5;                                   % s
S = load(fullfile(cfg.output_root, 'eda_features_v2.mat'), 'T');   T = S.T;
vars = {'scl_mean', 'scl_range', 'scl_slope', 'scr_freq', 'scr_mean_amp', 'scr_max_amp', 'scr_auc', 'scl_mean_bc', 'scl_mean_pctchg', 'scr_mean_amp_bc'};
new  = nan(height(T), numel(vars));   n_scr = nan(height(T), 1);   trim_s = nan(height(T), 1);

% resting reference of each subject, read back from the core table (the same number for every row of a subject)
subs = unique(T.subject);   rest_tonic = nan(height(T), 1);   amp_denom = nan(height(T), 1);
for i = 1:numel(subs)
    m = strcmp(T.subject, subs{i});
    rest_tonic(m) = median(T.scl_mean(m) - T.scl_mean_bc(m), 'omitnan');
    amp_denom(m)  = median(T.scr_mean_amp(m) ./ T.scr_mean_amp_bc(m), 'omitnan');
end

n_bad = struct('why', {}, 'n', {});   n_short = 0;   reasons = {};
for i = 1:height(T)
    if strcmp(T.phase_type{i}, 'test'), d = fullfile(cfg.data_root, T.subject{i}, T.phase{i});
    else
        d = fullfile(cfg.data_root, T.subject{i}, T.phase{i}, T.acquisition{i});
        if ~isfolder(d) && isfolder([d '_R']), d = [d '_R']; end
    end
    f = fullfile(d, 'gsr_preprocessed.mat');
    if ~isfile(f), continue, end
    G = load(f, 'gsr_out');   G = G.gsr_out;
    [ok, why] = claude_gsr_trial_ok(G);
    if ~ok, reasons{end+1} = why; continue, end                           % failed split, dead or flat channel
    keep = (G.time - G.time(1)) >= TRIM;
    if sum(keep) < 100, n_short = n_short + 1; continue, end              % less than 10 s left
    t = G.time(keep);   ph = G.phasic(keep);   tn = G.tonic(keep);
    [pk, ~] = findpeaks(ph, 'MinPeakHeight', cfg.scr_min_amp, 'MinPeakProminence', cfg.scr_min_amp, 'MinPeakDistance', cfg.scr_min_dist);   % as in the core
    dur = t(end) - t(1);
    scl_mean = mean(tn);   p = polyfit(t, tn, 1);
    scr_amp  = mean(pk);   if isempty(pk), scr_amp = NaN; end
    scr_max  = max(pk);    if isempty(pk), scr_max = NaN; end
    new(i, :) = [scl_mean, max(tn) - min(tn), p(1), numel(pk) / (dur / 60), scr_amp, scr_max, trapz(t, max(ph, 0)), ...
                 scl_mean - rest_tonic(i), 100 * (scl_mean - rest_tonic(i)) / rest_tonic(i), scr_amp / amp_denom(i)];
    n_scr(i) = numel(pk);   trim_s(i) = TRIM;
end
for k = 1:numel(vars), T.(vars{k}) = new(:, k); end
T.n_scr = n_scr;   T.trim_s = trim_s;
T = removevars(T, {'collision_scr_amp_mean', 'collision_response_rate', 'collision_scr_amp_mean_bc'});
save(fullfile(cfg.output_root, 'eda_features_after5s.mat'), 'T');
fprintf('%d trials, %d with less than 10 s after the trim (NaN). Saved eda_features_after5s.mat\n', height(T), n_short);
[u, ~, k] = unique(reasons);   for j = 1:numel(u), fprintf('  left out (NaN): %d trials, %s\n', sum(k == j), u{j}); end
