%% claude_eye_extract_features_nointerp.m
% Saccade / fixation / entropy features from the eye data with NO modification of the recording:
%   - no interpolation,  no resampling, no removal of the duplicated samples, no value changes;
%   - every sample keeps its own timestamp (EYE.time_rel, the same clock as events.mat that all other modalities use);
%   - rows are only re-ordered by time (x, y, blink and the device channels move together), nothing is shifted.
% Replaces the 200 Hz grid + interp1 of Claude_eye_extract_features_v2.m. Same trial selection, thresholds and outputs.
%
% Method (native samples only)
%   Velocity at sample i = (gaze(jp) - gaze(jm)) / (t(jp) - t(jm)), where jm / jp are the last REAL samples at or before
%   t_i - H and t_i + H (H = 10 ms; about the span of the 5-point Engbert & Kliegl filter). Velocity is left undefined
%   (never filled in) if sample i, or any sample between jm and jp, is a blink / non-finite, or if there is a gap between
%   consecutive samples longer than MAXGAP (20 ms) inside that span.
%   Thresholds: median-based noise per axis, lambda = 6, elliptical, floor 30 deg/s (ASSUMPTION 15.5 px/deg, floor only).
%   Saccades: >= 15 ms; fragments are merged only if the samples between them have defined velocity (never across a blink).
%   Fixations: runs of defined-velocity, non-saccade samples lasting >= 100 ms (a blink therefore ends a fixation).
%   Rates per minute of valid time = sum of sample intervals (<= MAXGAP) at samples with defined velocity.
%   Entropy: fixed 100 px grid, each non-blink sample weighted by its own time interval (duplicates cannot double count).
% Synchronisation diagnostics saved per trial: first_gap_s (first eye sample after window start), last_gap_s (window end
%   minus last sample), n_unsorted (timestamps out of order before sorting), max_dt_s, cover_frac (valid time / window).
% Writes ONLY to <output_root>/Claude_outputs/eye/eye_features_nointerp.mat.

clear; clc; cfg = config();
out_dir = fullfile(cfg.output_root, 'Claude_outputs', 'eye'); 
if ~exist(out_dir, 'dir'),  mkdir(out_dir); end
L = load(fullfile(cfg.output_root, 'eye_features_v2.mat'), 'T'); 
V2 = L.T;
keep = isfinite(V2.valid_duration_s) & V2.valid_duration_s > 0; 
V2 = V2(keep, :); 
n = height(V2);
vars = {'saccade_count', 'saccade_rate', 'saccade_peak_deg_s',  'fixation_count', 'fixation_rate', 'fixation_mean_dur',  ...
        'gaze_entropy_fixed', 'valid_s', 'dup_frac', 'raw_hz', 'device_saccade_rate', 'device_fixation_rate', 'thr_deg_s',  ...
        'first_gap_s', 'last_gap_s', 'n_unsorted', 'max_dt_s', 'cover_frac'};
A = nan(n, numel(vars)); fails = 0;
for i = 1:n
    s = V2.subject{i}; 
    ph = V2.phase{i}; 
    acq = V2.acquisition{i};
    if strcmp(V2.phase_type{i}, 'test')
        d = fullfile(cfg.data_root, s, ph);
    else
        d = fullfile(cfg.data_root,s,ph,acq); 
        if ~isfolder(d) && isfolder([d '_R'])
            d = [d '_R']; 
        end
    end
    try
        [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
        E = load(fullfile(d, 'eye.mat'), 'EYE'); A(i, :) = claude_eye_trial_features(E.EYE, a, b);
    catch,  fails = fails + 1; end
    if mod(i, 500)==0,  fprintf('%d/%d\n', i, n); end
end
fprintf('failed trials: %d\n', fails);
idv = {'subject', 'group', 'haptic', 'phase_type', 'phase', 'acquisition', 'level', 'repetition'};
T = [V2(:, idv),  array2table(A, 'VariableNames', vars)];
save(fullfile(out_dir, 'eye_features_nointerp.mat'), 'T'); 
fprintf('Saved %d trials. Trials with unsorted timestamps: %d. Median first/last gap (s): %.3f / %.3f\n',   n,  ...
    sum(T.n_unsorted>0),  median(T.first_gap_s, 'omitnan'),  median(T.last_gap_s, 'omitnan'));
