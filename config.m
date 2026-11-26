function cfg = config()
    cfg.data_root   = fullfile(expanduser('~'), 'Desktop', 'Virtues_Data');
    cfg.output_root = fullfile(expanduser('~'), 'Desktop/Virtues_Data', 'Analysis');
    raw_list = {'s02N','s05N','s07N','s09N','s11N','s14N','s16N','s18N','s20N','s22N','s24N','s27N','s28N','s30N','s32N','s34N','s36N','s37N','s39N','s42N','s43N','s44N','s46N','s48N',... 
       's03H','s04H','s06H','s08H','s10H','s12H','s13H','s15H','s17H','s19H','s21H', 's23H','s25H','s26H','s29H','s31H','s33H','s35H','s38H','s40H','s41H', 's45H','s47H'};  %{}
    cfg.force_cal_path = fullfile(expanduser('~'), 'Desktop', 'Virtues_Data', 'FT29125.cal');
    cfg.all_subjects = cellfun(@(s) ['subject_' s], raw_list, 'UniformOutput', false);
    cfg.subjects_H = cfg.all_subjects(cellfun(@(s) s(end) == 'H', cfg.all_subjects));
    cfg.subjects_N = cfg.all_subjects(cellfun(@(s) s(end) == 'N', cfg.all_subjects));
    cfg.fs_target        = 10;
    cfg.scr_min_amp      = 0.01;
    cfg.scr_min_dist     = 10;
    % SCR noise-floor threshold: noise_floor = median(|phasic|) + scr_sensitivity * MAD(phasic)
    % Lower = more sensitive (catches smaller SCRs, more false positives).
    % Higher = stricter. 2.5 is a reasonable starting point; tune against
    % a few subjects' plots in gsr_collision_overview.m before trusting detection counts at scale.
    cfg.scr_sensitivity  = 2.5;
    cfg.max_gap_s        = 0.5;
    cfg.baseline_phases  = {'Baseline1','Baseline2'};
    cfg.test_phases      = {'Test1','Test2','Test3'};
    cfg.training_levels  = {'level_L1','level_L2','level_L3','level_L4','level_L5'};
    cfg.level_names      = {'Level1','Level2','Level3','Level4','Level5'};
    cfg.n_training_reps  = 10;
    cfg.resting_duration = 180;
    cfg.amplitude_features = {'scl_mean','scl_range','scl_slope','scr_mean_amp','scr_max_amp', 'scr_auc','gsr_mean','gsr_std','gsr_rms'};
    % Eye-tracking (Neon). See eye_preprocess.m for what these control and why they need dataset-wide tuning via eye_check_sampling_jitter.m
    % before trusting saccade counts at scale (same caveat as cfg.scr_sensitivity above).
    cfg.eye_max_gap_s     = 0.2;   % dropout-gap exclusion threshold, s
    cfg.eye_saccade_k_mad = 5;     % velocity threshold = median + k*MAD
    cfg.nidaq_fs = 3000;   % Hz, force + accelerometer sampling rate
    cfg.force_noise_k_mad = 0.21;
    cfg.force_noise_rms_threshold_N = 0.05; 
    cfg.tssv_noise_threshold_ms2 = 0.0714;  % 3-sigma from ADXL356 noise density = 80e-6 g/sqrt(Hz) * 9.81 * sqrt(920 Hz bandwidth) * 3
    cfg.accel_sensitivity_ms2_per_V = 24.525;   % 9.80665 / 0.4 V/g (datasheet typical sensitivity)
    cfg.accel_max_pct_missing = 5.0;  % exclude accel trial if >5% samples missing in window
    cfg.force_max_pct_missing = 5.0;
end
function p = expanduser(p)
if strncmp(p,'~',1)
        home = getenv('HOME');
if isempty(home), home = getenv('USERPROFILE'); end
        p = [home, p(2:end)];
end
end