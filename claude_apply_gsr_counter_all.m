%% claude_apply_gsr_counter_all.m
% Main study: GSR timed by the Shimmer counter instead of the Bluetooth arrival time, then everything that uses skin
% conductance is rebuilt. Backup of the old feature tables: _to_delete_2026-11-17/backup_2026-11-27_before_gsr_counter/
cfg = config();
claude_resync_subject(cfg, {'gsr'});                 % gsr.mat of every subject (arrival time kept in GSR.time_unix_pc)
claude_gsr_gap_check;                                % should now report 0 trials failing on the arrival time
gsr_extract_features_v2(cfg);                        % core: gsr_preprocessed.mat per trial, eda_features_v2.mat
claude_regenerate_all({'claude_eda_features_after5s', 'claude_phase_plots_run', 'claude_metric_plots_run', ...
                       'claude_scr_rep_lines', 'claude_scl_scr_timecourse', 'claude_metric_summary_numbers'});
claude_eye_generate_all(false, {'claude_collision_events', 'claude_collision_locked', 'claude_collision_response'});
