%% claude_phase_plots_run.m
% Phase plots for every metric: training (one per level), baseline, test.  NHF | HF share the y axis.
% Edit the list below to add or remove metrics.
clear; clc; close all;
cfg = config();  r = cfg.output_root;
eye_dir = fullfile(r, 'Claude_outputs', 'eye');
out     = fullfile(r, 'Claude_outputs', 'phase_plots');

% file, column, y label, transform ('' or 'log')
list = {
 % 'perf_features.mat',                  'duration_s',         'Completion time (s)',     '';
 % 'perf_features.mat',                  'n_collisions',       'Collisions per trial',    '';
 'eda_features_after5s.mat',                'scl_mean',           'Tonic SCL',               '';
 'eda_features_after5s.mat',                'scr_freq',           'SCR frequency (/min)',    '';
 'eda_features_after5s.mat',                'scr_mean_amp_bc',    'SCR mean amplitude (bc)', '';
 % 'eye_features_v2.mat',                'pupil_mean_norm',    'Pupil (normalised)',      '';
 % 'eye_features_nointerp.mat',          'gaze_entropy_fixed', 'Gaze entropy (bits)',     '';
 % 'eye_features_nointerp.mat',          'fixation_rate',      'Fixations per min',       '';
 % 'eye_features_nointerp.mat',          'fixation_mean_dur',  'Fixation mean duration',  '';
 % 'eye_features_nointerp.mat',          'saccade_count',      'Saccade count',           '';
 % 'eye_features_nointerp.mat',          'saccade_rate',       'Saccade rate',            '';
 % 'force_vibration_features_clean.mat', 'tssf',               'log TSSF',                'log';
 % 'force_vibration_features_clean.mat', 'tssv',               'log TSSV',                'log';
};
if strcmp(getenv('CLAUDE_ONLY_EYE'), '1'), list = claude_eye_metric_list(); end   % eye-only run from claude_eye_generate_all.m
if strcmp(getenv('CLAUDE_ALL_METRICS'), '1'), list = claude_all_metric_list(); end   % every metric, from claude_regenerate_all.m

% Totals in Test1/2/3 are divided by trial duration (Test3 lasts a fixed 180 s, the others do not)
per_min = {'n_collisions', 'tssv', 'tssf'};
P = load(fullfile(r, 'perf_features.mat'), 'T');  Perf = P.T;

cache = containers.Map();
for i = 1:size(list, 1)
    f = list{i, 1};  col = list{i, 2};
    p = fullfile(r, f);
    if contains(f, 'nointerp'), p = fullfile(eye_dir, f); end
    if ~isfile(p), warning('missing %s, skipping', f); continue, end
    if ~isKey(cache, f), L = load(p, 'T'); cache(f) = L.T; end
    T = cache(f);
    if ~ismember(col, T.Properties.VariableNames), warning('%s has no column %s', f, col); continue, end

    if strcmp(list{i, 4}, 'log'), tf = @(x) log(x + 0./(x>0)); else, tf = @(x) x; end
    T = claude_apply_exclusions(T, f, col);
    M = claude_metric_matrices(T, col, tf, 5, 10, 3);
    test_label = list{i, 3};
    if ismember(col, per_min)
        M = test_per_min(M, Perf, strcmp(list{i, 4}, 'log'));
        test_label = [test_label ' / min'];
    end
    claude_phase_plots(M, list{i, 3}, fullfile(out, col), col, test_label);
    fprintf('%-20s Test3 valid in %2d subjects\n', col, sum(isfinite(M.TE(3, :))));
end


%% ---- local functions ----
function M = test_per_min(M, Perf, is_log)
% Test1/2/3 totals -> per minute, using the trial duration.
Mp = claude_metric_matrices(Perf, 'duration_s', [], 5, 10, 3);
[ok, loc] = ismember(M.subjects, Mp.subjects);
mins = nan(3, numel(M.subjects));
mins(:, ok) = Mp.TE(1:3, loc(ok)) / 60;
if is_log, M.TE(1:3, :) = M.TE(1:3, :) - log(mins);
else,      M.TE(1:3, :) = M.TE(1:3, :) ./ mins;
end
end
