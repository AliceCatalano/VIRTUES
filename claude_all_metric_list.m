function list = claude_all_metric_list()
% Every metric, used by the claude_*_run plot scripts when CLAUDE_ALL_METRICS=1 (set by claude_regenerate_all.m).
% file, column, y label, transform
list = [{
 'perf_features.mat',                  'duration_s',      'Completion time (s)',     '';
 'perf_features.mat',                  'n_collisions',    'Collisions per trial',    '';
 'force_vibration_features_clean.mat', 'tssv',            'log TSSV',                'log';
 'force_vibration_features_clean.mat', 'tssf',            'log TSSF',                'log';
 'eda_features_after5s.mat',           'scl_mean',        'Tonic SCL (uS)',          '';
 'eda_features_after5s.mat',           'scr_freq',        'SCR frequency (/min)',    '';
 'eda_features_after5s.mat',           'scr_mean_amp_bc', 'SCR mean amplitude (bc)', ''};
 claude_eye_metric_list()];
end
