%% claude_metric_plots_run.m
% Runs claude_metric_plots for a list of metrics. Reads saved feature tables only; writes ONLY to
% <output_root>/Claude_outputs/metric_plots/<metric>/  (4 PNGs per metric: P1..P4).
% Edit the list below to add or remove metrics. Columns: file, column, y-axis label, transform ('' or 'log').
clear; clc; close all; cfg = config(); r = cfg.output_root;
out = fullfile(r,'Claude_outputs','metric_plots');
eyefeat = '/home/acatalano/Desktop/Virtues_Data/Analysis/Claude_outputs/eye';
list = {
 %  'perf_features.mat',                  'duration_s',         'Completion time (s)',     '';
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
cache = containers.Map();
for i = 1:size(list,1)
    f = list{i,1}; col = list{i,2};
    if ~isKey(cache,f)
        p = fullfile(r,f); if contains(f,'nointerp'), p = fullfile(eyefeat,f); end; if ~isfile(p), warning('missing %s, skipping',f); continue; end
        L = load(p,'T'); cache(f) = L.T;
    end
    T = cache(f);
    if ~ismember(col,T.Properties.VariableNames), warning('%s has no column %s, skipping',f,col); continue; end
    if strcmp(list{i,4},'log'), tf = @(x) log(x + 0./(x>0)); else, tf = []; end   % non-positive values -> NaN before log
    T = claude_apply_exclusions(T,f,col); M = claude_metric_matrices(T,col,tf,5,10,3);
    claude_metric_plots(M,list{i,3},fullfile(out,col),col);
    ok = reshape(any(any(isfinite(M.TR),1),2),1,[]) | reshape(any(any(isfinite(M.BL),1),2),1,[]) | any(isfinite(M.TE),1);   % subject has any valid value
    fprintf('%s: %d NHF, %d HF subjects with valid data (of %d in table)\n',col,sum(ok&~M.grp(:)'),sum(ok&M.grp(:)'),numel(M.grp));
end