function list = claude_eye_metric_list()
% Eye metrics used by the claude_*_run plot scripts when CLAUDE_ONLY_EYE=1 (set by claude_eye_generate_all.m).
% file, column, y label, transform
list = {
 'eye_features_v2.mat',       'pupil_mean_norm',    'Pupil (normalised to rest)', '';
 'eye_features_nointerp.mat', 'gaze_entropy_fixed', 'Gaze entropy (bits)',        '';
 'eye_features_nointerp.mat', 'fixation_rate',      'Fixations per min',          '';
 'eye_features_nointerp.mat', 'fixation_mean_dur',  'Fixation mean duration (s)', '';
 'eye_features_nointerp.mat', 'saccade_count',      'Saccade count',              '';
 'eye_features_nointerp.mat', 'saccade_rate',       'Saccades per min',           '';
};
end
