"""claude_atlas_deck.py - VIRTUES analysis atlas: every metric (why, how it is calculated in the code, what the figures say),
the cross-metric patterns, and a map of all old plots. Builds Claude_outputs/VIRTUES_analysis_atlas.pptx.

Style: theme and layouts of ~/Downloads/VIRTUES_supervisor_meeting.pptx (see claude_deck_helpers.py).
Numbers: Claude_outputs/metric_summary_numbers.mat (claude_metric_summary_numbers.m), scatter_numbers.mat
(claude_scatter_numbers.m) and the result tables named on each slide, all from the 2026-11-26 run.
"""
import os
from pptx.util import Inches, Pt
from pptx.enum.dml import MSO_THEME_COLOR as TC
from claude_deck_helpers import (est_height, open_template, title_slide, content_slide, card, text, bullets, card_with_text,
                                 image_fit, caption, code_box, path_list, X0, XW, Y0)

TEMPLATE = os.path.expanduser('~/Downloads/VIRTUES_supervisor_meeting.pptx')
A = os.path.expanduser('~/Desktop/Virtues_Data/Analysis')
C = os.path.join(A, 'Claude_outputs')
QA = os.path.join(C, 'atlas_contact_sheets')                                           # contact sheets of the old figure folders
OUT = os.path.join(C, 'VIRTUES_analysis_atlas.pptx')
F = lambda *p: os.path.join(C, *p)
prs = open_template(TEMPLATE)

# ====================================================================== metric content
# key: column; short; family; why; how (bullets); code (ref, text); units/exclusions; bt (baselines+tests comments);
# tr (training comments); P (P1-P4 caption); sc (scatter comment); extra (list of (title, [images], caption))
M = {}
M['duration_s'] = dict(
    short='Completion time', fam='Performance',
    why=['Main performance outcome: does training make people faster, and does feedback change speed?',
         'Also the denominator of every rate (per minute) and the hidden driver of every total (TSSV, TSSF, counts)'],
    how=['Trial window from events.mat: last spacebar press before TRIAL_END → TRIAL_END (safe_trial_window.m)',
         'Test3: fixed window, the last 180 s before TRIAL_END',
         'duration_s = t_end − t_start (perf_extract_features.m)',
         'Caveat: TRIAL_END arrives 0.75–2.2 s late (ROS CLI publish), so every duration is ≈ 1 s too long, with jitter'],
    code=('perf_extract_features.m:78 · safe_trial_window.m',
          "[t_start, t_end] = safe_trial_window(ev_path);\nduration_s = t_end - t_start;\n\n% safe_trial_window: t_end = last 'END' label,\n% t_start = last spacebar before t_end;\n% Test3: t_start = max(t_end - 180, first spacebar)"),
    units='seconds · 24 NHF, 23 HF subjects · perf_features.mat',
    bt=['**Baselines:** 62 → 29 s (NHF) and 63 → 27 s (HF): every subject faster after training (23/23 and 23/23, p < .001)',
        '**Tests:** 102 → 72 s (NHF, 23 of 24 faster) and 92 → 65 s (HF, 20 of 23); Test3 = 180 s by design',
        '**Groups:** the same improvement in both (≈ 35 s in the baselines, ≈ 29 s in the tests)'],
    tr=['Levels differ in length: L1 21–23 s, L2 34–38, L3 33–34, L4 46–50 (longest), L5 40–42 s',
        'Flat across repetitions in L1–L4; L5 shortens after rep 1',
        'L3 rep 7–8 jump in both groups (same in TSSV, saccade count): something in those trials, not the people'],
    P='P1: L4 longest in both groups. P2: no within-level learning except L5. P3: Test2 faster than Test1 in almost everyone. P4: Baseline2 faster at every level, most at L4–L5.',
    sc='Duration against itself: a straight line (no information). The collision scatter shows longer trials have more collisions per trial but not more per minute.')
M['n_collisions'] = dict(
    short='Collisions', fam='Performance',
    why=['Precision / safety: how often the instruments hit something',
         'The haptic feedback signals contact, so HF might learn to collide less'],
    how=['Accelerometer signals recorded by the audio mixer, band-pass 80–1000 Hz, per-side sum of the three axes',
         'A collision = a peak above 0.015 (fixed for all subjects), at least 0.5 s after the previous one, inside the trial window (CollisionAnalysis_Auto.m)',
         'n_collisions = number of detected collisions per trial (perf_extract_features.m)',
         'Tests: per minute (Test3 lasts 180 s); s16N excluded (detection artefact)'],
    code=('CollisionAnalysis_Auto.m:27-30, 206, 215 · perf_extract_features.m:87',
          "AUDIO_BP_LOW = 80;  AUDIO_BP_HIGH = 1000;   % Hz\nPEAK_MIN_DIST_SEC = 0.5;\nthresh = 0.015;\n[~, locs] = findpeaks(env_trial, t_trial, ...\n   'MinPeakDistance', PEAK_MIN_DIST_SEC, 'MinPeakHeight', thresh);\n\nn_coll = numel(C.results.collision_rel);"),
    units='collisions per trial (tests: per minute) · 23 + 23 subjects',
    bt=['**Baselines:** 5.6 → 3.1 (NHF, 18 of 22 fewer) and 5.6 → 2.9 per trial (HF, 22 of 23)',
        '**Tests, per minute:** 4.0 → 6.6 (NHF, 18 of 23 more, p = .001) and 4.5 → 6.3 (HF, 16 of 22, p = .046); Test3 9.3 and 7.3 per min',
        'Fewer collisions per trial after training, but MORE per minute in the tests: people work faster and touch more often per unit time',
        '**Groups:** same values and same changes'],
    tr=['Follows trial length and difficulty: L1 1.5, L2 3.3–3.5, L3 3.2, L4 5.4–5.9 (most), L5 4.5–4.8 per trial',
        'No reduction across repetitions in either group'],
    P='P1: L4 highest. P2: no within-level change. P3: per-minute rate rises Test1 → Test2 → Test3. P4: fewer per trial in Baseline2 at every level.',
    sc='')
M['tssv'] = dict(
    short='TSSV', fam='Vibration and force',
    why=['How much contact energy the instruments produce: a continuous measure of hitting and scraping, beyond counting collisions',
         'Feedback is about contact, so HF could produce less vibration'],
    how=['Accelerometers on the patient-side instruments (left: channels 1–3, right: 4–6), 3 kHz, volts → m/s²',
         'Bias = mean of the second before the trial; band-pass 80–1000 Hz',
         'Per side: vector magnitude of x, y, z; samples below 0.0714 m/s² (3σ of the sensor noise) set to 0',
         'TSSV = (Σ|a_left|² + Σ|a_right|²) · dt, in m²/s³. Plots use log(TSSV); tests per minute',
         'Gates: too many missing samples or a noise pattern → NaN; accel_exclusion_list removes 7 subjects'],
    code=('Perf_extract_force_vibration_features.m:186-199 · config.m:33',
          "seg_ms2 = pf_bandpass(seg_ms2, 80, 1000, fs);\nAmag_left  = sqrt(sum(seg_ms2(:,1:3).^2, 2));\nAmag_right = sqrt(sum(seg_ms2(:,4:6).^2, 2));\nAmag_left( Amag_left  < thr_L) = 0;\nAmag_right(Amag_right < thr_R) = 0;\ntssv = (sum(Amag_left.^2) + sum(Amag_right.^2)) * dt;\n\ncfg.tssv_noise_threshold_ms2 = 0.0714;"),
    units='log m²/s³ · 18–20 subjects per group (7 removed by the accelerometer exclusion list)',
    bt=['**Baselines:** 0.40 → −0.41 (NHF) and 0.37 → −0.43 log units (HF): ≈ 2.3× less vibration, 16 of 17 and 18 of 19 lower',
        '**Tests, per minute:** Test1 → Test2 not consistent (NHF 11 up / 7 down, HF 10 / 8); Test2 → Test3 up in both (NHF 15 of 19, HF 16 of 19, p ≤ .007)',
        '**Groups:** identical in every phase'],
    tr=['Follows the level: L1 −1.1 / −1.3, L4 0.49 / 0.41 (highest), L5 0.25 / 0.11 log units',
        'No reduction across repetitions; L3 rep 7–8 bump in both groups'],
    P='P1: L4 highest, L1 lowest. P2: no consistent within-level learning (about half up, half down). P3: per-minute rise to Test3. P4: lower in Baseline2 at every level.',
    sc='',
    extra=[('TSSV per subject over the whole experiment', ['tssv_phases/tssv_all_subjects_6phases.png', 'tssv_phases/tssv_change_consistency.png'],
            'Left: every subject in the 6 phases. Right: how many subjects go up or down for each change; dashed = mean without the most influential subject. '
            'One figure per subject in tssv_phases/subjects/ (claude_tssv_all_phases.m).'),
           ('TSSV vs duration: rep 1 vs rep 10 of each level', ['tss_duration_pairs/tssv_level_by_level.png'],
            'Hollow = rep 1, filled = rep 10. Only L5 shows learning: shorter (NHF −21 s, HF −8 s) and less vibration (NHF −0.81 log, 17 of 19 lower, p = .001; HF −0.41, 16 of 19, p = .009). '
            'L1 rep 10 higher than rep 1 (+0.6 log, p ≈ .05); L2–L4 no consistent change. Consecutive reps: tssv_L*_rep_by_rep.png (claude_tss_duration_pairs.m).')])
M['tssf'] = dict(
    short='TSSF', fam='Vibration and force',
    why=['How much force is applied to the task board over the trial (ATI 6-axis force/torque sensor, calibration FT29125)',
         'Complements TSSV: vibration measures impacts, force measures pressing'],
    how=['Raw voltages × ATI calibration matrix → forces, bias = mean before the trial',
         'Magnitude of Fx, Fy, Fz; noise floor = median + 0.21 × MAD of the pre-trial force; samples below it set to 0',
         'TSSF = Σ|F|² / fs, in N²·s. Plots use log(TSSF); tests per minute',
         'Gates: missing samples or noisy force → NaN'],
    code=('Perf_extract_force_vibration_features.m:120-132 · config.m:31',
          "F_cal = (C_force * (raw_V_f(trial_mask_f,:) - bias_f)')';\nFmag  = sqrt(sum(F_cal(:,1:3).^2, 2));\nnf    = median(Fmag_base) + cfg.force_noise_k_mad * mad(Fmag_base, 1);\nFmag(Fmag < nf) = 0;\ntssf  = sum(Fmag.^2) / fs_f;      % N^2 s\n\ncfg.force_noise_k_mad = 0.21;"),
    units='log N²·s · 21–22 subjects per group',
    bt=['**Baselines:** 5.92 → 5.02 (NHF) and 6.04 → 4.98 log units (HF): ≈ 2.5–2.9× lower, 16 of 20 and 17 of 21',
        '**Tests, per minute:** Test1 → Test2 no change; Test2 → Test3 up in HF (18 of 21, p = .002), less clearly in NHF (14 of 22, p = .12)',
        '**Groups:** identical'],
    tr=['Follows the level: L1 3.6 / 3.2, L4 6.8 / 6.7 (highest) log units',
        'No change across repetitions'],
    P='P1: L1 much lower than the other levels. P2: no learning within a level. P3: per-minute rise to Test3. P4: lower in Baseline2 at every level.',
    sc='',
    extra=[('TSSF vs duration: rep 1 vs rep 10 of each level', ['tss_duration_pairs/tssf_level_by_level.png'],
            'Hollow = rep 1, filled = rep 10. L5: trials much shorter (NHF −20 s, HF −8 s) but force only slightly lower (n.s.). HF L3 higher at rep 10 (+0.6 log, 17 of 21, p = .006). '
            'Other levels: no consistent change. Consecutive reps: tssf_L*_rep_by_rep.png.')])
M['scl_mean'] = dict(
    short='SCL', fam='Skin conductance',
    why=['Tonic skin conductance level: slow arousal / stress level during a trial',
         'Does feedback change how stressful the training is?'],
    how=['Shimmer GSR at 10 Hz, timed by the Shimmer\'s own counter (Bluetooth delivers late and in bursts), kΩ → µS; resampled to 10 Hz (nearest), 3 Hz low-pass',
         'cvxEDA on each trial separately → tonic (SCL) + phasic (SCR) (gsr_preprocess.m)',
         'SCL = mean tonic AFTER the first 5 s (the split is unreliable at the start of each cut) (claude_eda_features_after5s.m)',
         'Trials left out: failed split (tonic < 0), dead channel (mean < 0.05 µS), flat channel (range < 0.01 µS) (claude_gsr_trial_ok.m)'],
    code=('gsr_preprocess.m:46-67 · claude_eda_features_after5s.m:38-41',
          "gsr_us = interp1(t, gsr_us_raw, t_uniform, 'nearest');\n[b, a] = butter(4, 3/(fs/2), 'low');\ngsr_us_filt = filtfilt(b, a, gsr_us);\n[r, p, tonic, l, d, e, obj] = cvxEDA(y, delta);\n\n[ok, why] = claude_gsr_trial_ok(G);\nkeep = (G.time - G.time(1)) >= TRIM;   % TRIM = 5 s\nscl_mean = mean(G.tonic(keep));"),
    units='µS (raw, not baseline-corrected) · 23–24 subjects per group; Test3 21–24 (GSR timed by the Shimmer counter since 27 Nov)',
    bt=[], tr=[], P='', sc='',
    extra=[('SCL and SCR inside the trial: first and last repetition', ['scl_scr_timecourse/overview_L4.png'],
            'Example L4. Dashed = SCL (left axis), solid = SCR (right axis); thin = subject, bold = mean; grey = first 5 s. '
            'overview_L1..L5 and inspect_L*_<group>_<highest|lowest> (single subjects, rep by rep, collision times) in scl_scr_timecourse/ (claude_scl_scr_timecourse.m).')])
M['scr_freq'] = dict(
    short='SCR frequency', fam='Skin conductance',
    why=['How often the subject has a phasic arousal response (per minute)'],
    how=['Peaks in the phasic signal: height ≥ 0.01 µS, prominence ≥ 0.01 µS, ≥ 1 s apart (findpeaks)',
         'Divided by the trial minutes, after the first 5 s'],
    code=('gsr_extract_features_v2.m:62-64 (same definition in claude_eda_features_after5s.m)',
          "[pk_vals,~] = findpeaks(phasic, 'MinPeakHeight', cfg.scr_min_amp, ...\n   'MinPeakProminence', cfg.scr_min_amp, 'MinPeakDistance', cfg.scr_min_dist);\nscr_freq = n_scr / (duration_s/60);\n\ncfg.scr_min_amp = 0.01;   % uS\ncfg.scr_min_dist = 10;    % samples = 1 s"),
    units='responses per minute · 23–24 subjects per group',
    bt=[], tr=[], P='', sc='')
M['scr_mean_amp_bc'] = dict(
    short='SCR amplitude', fam='Skin conductance',
    why=['How large the phasic responses are'],
    how=['Mean height of the detected SCR peaks',
         '"bc": divided by the resting tonic level (R1, 5–15 s of the resting block), so the value is a fraction of the resting SCL'],
    code=('gsr_extract_features_v2.m:13, 65, 82',
          "phasic_norm_denom = rest_ref.tonic_mean;\nscr_mean_amp    = mean(pk_vals);\nscr_mean_amp_bc = scr_mean_amp / phasic_norm_denom;"),
    units='fraction of resting SCL · 11–22 subjects per group (needs ≥ 1 peak and a resting reference)',
    bt=[], tr=[], P='', sc='',
    extra=[('SCR amplitude, repetition by repetition', ['scr_rep_lines/scr_mean_amp_bc_L4_rep_lines.png'],
            'Example L4; same y range for all levels (scr_rep_lines/, claude_scr_rep_lines.m).')])

EYE_HOW = {
    'pupil_mean_norm': (['Pupil changes with effort and arousal, but also with light and fatigue', 'Normalised to rest to remove between-person size differences'],
                        ['Mean of left and right diameter; blinks, values outside 2–8 mm, changes > 3 mm/s and points > 3 MAD from the 2 s running median removed (eye_preprocess_v2.m)',
                         'Trial mean of what is left; normalised: (trial − rest) / rest, rest = 5–15 s of resting block R1',
                         'Caveat: the cleaning keeps only ≈ 17–24% of the samples (the 3 mm/s rule is below the sample noise)'],
                        ('eye_preprocess_v2.m:37-50 · eye_extract_features_v2.m:64-68',
                         "pupil = mean([pdl,pdr],2,'omitnan'); pupil(blink)=NaN;\npupil(pupil<2 | pupil>8) = NaN;\npupil([0; abs(diff(pupil)./dt)] > 3) = NaN;\npupil(abs(pupil-movmedian(pupil,2 s)) > 3*movmad) = NaN;\n\npupil_mean_norm = (pupil_mean - bref) / bref;")),
    'gaze_entropy_fixed': (['How widely the gaze is spread over the scene (visual search)'],
                           ['Share of (non-blink) time in each cell of a fixed 100 px grid (16 × 12) of the scene camera',
                            'Shannon entropy in bits; each sample weighted by its own time interval (claude_eye_trial_features.m)'],
                           ('claude_eye_trial_features.m:45-46',
                            "bx = discretize(x(good), 0:100:1600);\nby = discretize(y(good), 0:100:1200);\nP = accumarray([bx by], wdt, [16 12]);\nP = P(:)/sum(P(:)); P = P(P>0);\nent = -sum(P.*log2(P));")),
    'fixation_rate': (['How often the eyes stop on something: visual sampling'],
                      ['Fixation = stretch of defined, non-saccade samples ≥ 100 ms (a blink ends it)',
                       'Rate per minute of valid time'],
                      ('claude_eye_trial_features.m:42-43',
                       "[fs, fe] = local_runs(def & ~sac);\nfd = tnext(fe) - t(fs);  fd = fd(fd >= 0.100);\nvalid_s = sum(min(dt,0.02)(def));\nfixation_rate = numel(fd) / (valid_s/60);")),
    'fixation_mean_dur': (['How long each look lasts'],
                          ['Mean duration of the fixations of the trial (≥ 100 ms each)', 'Skewed: models use its log'],
                          ('claude_eye_trial_features.m:42',
                           "fd = tnext(fe) - t(fs);  fd = fd(fd >= 0.100);\nfixation_mean_dur = mean(fd);")),
    'saccade_count': (['Number of gaze jumps per trial'],
                      ['Gaze speed from real samples 10 ms before / after each sample (never across a blink or a > 20 ms gap)',
                       'Threshold 6 × median-based noise per axis (Engbert & Kliegl), elliptical, ≥ 30 deg/s; saccade = above it for ≥ 15 ms',
                       'A total: grows with trial length'],
                      ('claude_eye_trial_features.m:7, 29, 38',
                       "PX_PER_DEG = 15.5; FLOOR_DEG = 30; LAMBDA = 6; H = 0.010;\nabove(def) = (vx/rx).^2 + (vy/ry).^2 > 1;  % rx = max(6*sx, 30 deg/s)\nkS = durs >= 0.015;              % saccade >= 15 ms\nsaccade_count = numel(st);")),
    'saccade_rate': (['Saccades per minute: visual scanning activity, independent of trial length'],
                     ['Saccade count / minutes of valid time (sum of sample intervals ≤ 20 ms with defined speed)'],
                     ('claude_eye_trial_features.m:43, 49',
                      "wdt = min(dt, 0.020); valid_s = sum(wdt(def));\nmins = valid_s/60;\nsaccade_rate = numel(st)/mins;")),
}
EYE_TXT = {
    'pupil_mean_norm': ('Pupil (normalised)', 'ratio to rest · 22 NHF, 20 HF',
        ['**Baselines:** 0.21 → 0.11 (NHF, 17 of 21 lower) and 0.22 → 0.15 (HF, 18 of 20)',
         '**Tests:** Test1 → Test2 lower in every subject (22/22, 19/19); Test3 partly back up in both groups (18/22, 15/19)',
         '**Groups:** no difference; the Test3 rise happens with feedback on (NHF) and off (HF)'],
        ['Falls from L1 to L5 in both groups (0.20 → 0.15 / 0.16)', 'No group difference'],
        'P1: lower from L1 to L3–L5. P2: no within-level change. P3: Test2 below Test1 in everyone. P4: Baseline2 below Baseline1 at every level.'),
    'gaze_entropy_fixed': ('Gaze entropy', 'bits · 24 NHF, 21 HF',
        ['**Baselines:** ≈ 2.7 bits, no change after training', '**Tests:** ≈ 3.7 bits (the peg board covers more of the view), no change', '**Groups:** equal'],
        ['Follows the level: L1 2.45, L4 3.05 (highest), L5 2.50 bits', 'No learning within a level'],
        'P1: L4 highest. P2–P4: no consistent change.'),
    'fixation_rate': ('Fixation rate', 'per minute · 24 NHF, 21 HF',
        ['**Baselines:** NHF 66 → 72, HF 73 → 82 per min, not consistent', '**Tests:** 49–52 (NHF), 59–64 (HF), no change',
         '**Groups:** HF 7–15 per min higher everywhere, never significant'],
        ['Peaks at L4 (NHF 77, HF 92 per min)', 'Flat across repetitions'], 'P1: HF higher at every level. P2–P4: no consistent change.'),
    'fixation_mean_dur': ('Fixation duration', 's · 24 NHF, 21 HF',
        ['**Baselines:** ≈ 1.0 s (NHF), 0.9 s (HF), slightly shorter after training, not consistent', '**Tests:** 1.2 / 1.0 s, no change', '**Groups:** HF slightly shorter, not significant'],
        ['Shortest at L4 (0.87 / 0.68 s); one NHF subject with very long fixations in L3'], 'P1–P4: no consistent change.'),
    'saccade_count': ('Saccade count', 'per trial · 24 NHF, 21 HF',
        ['**Baselines:** 72 → 36 (NHF, 22 of 23) and 76 → 37 (HF, 21 of 21): because trials got shorter',
         '**Test3:** 167 / 185: fixed 180 s, not comparable', 'Use the rate for comparisons'],
        ['Follows trial length: L1 24, L4 67–69, L5 45–46'], 'P1: follows trial length. P3: Test3 high only because it lasts 180 s. P4: drop largest at L4–L5.'),
    'saccade_rate': ('Saccade rate', 'per minute · 24 NHF, 21 HF',
        ['**Baselines:** 71 → 78 (NHF), 78 → 87 (HF) per min, not consistent', '**Tests:** 55–64 per min, no change', '**Groups:** HF 6–12 higher, not significant'],
        ['Highest at L4 (83 / 95 per min)', 'No change across repetitions'], 'P1: L4 highest. P2–P4: no consistent change.'),
}
for col, (why, how, code) in EYE_HOW.items():
    short, units, bt, tr, P = EYE_TXT[col]
    M[col] = dict(short=short, fam='Eye', why=why, how=how, code=code, units=units, bt=bt, tr=tr, P=P,
                  sc='No consistent relation with duration or collision rate' if col != 'saccade_count' else 'Rises with duration in every panel (a total).')

FAMILIES = [('Performance', ['duration_s', 'n_collisions']), ('Vibration and force', ['tssv', 'tssf']),
            ('Skin conductance', ['scl_mean', 'scr_freq', 'scr_mean_amp_bc']),
            ('Eye', ['pupil_mean_norm', 'gaze_entropy_fixed', 'fixation_rate', 'fixation_mean_dur', 'saccade_count', 'saccade_rate'])]

# filled from metric_summary_numbers / scatter_numbers by fill_numbers.py output (see bottom of file)
from claude_atlas_numbers import SC_TEXT, SCATTER_R
for k, v in SC_TEXT.items():
    M[k].update(v)


# ====================================================================== slide makers
def metric_slides(col, n):
    m = M[col]; kick = f'{n} {m["fam"]}'; d = F('phase_plots', col)
    # 1. why / how / code
    s = content_slide(prs, kick, f'{m["short"]}: why and how it is calculated')
    hw = 0.75 + est_height(m['why'], 5.5, 13)
    card_with_text(s, X0, Y0, 5.9, hw, 'Why', m['why'], size=13)
    card_with_text(s, X0, Y0 + hw + 0.15, 5.9, 5.25 - hw - 0.15, 'How', m['how'], size=12)
    code_box(s, X0 + 6.2, Y0, 5.9, 3.9, m['code'][1], m['code'][0], size=10)
    card_with_text(s, X0 + 6.2, Y0 + 4.05, 5.9, 1.2, 'Units, subjects, data', m['units'], size=12)
    # 2. baselines + tests
    s = content_slide(prs, kick, f'{m["short"]}: baselines and tests')
    image_fit(s, os.path.join(d, f'{col}_baseline.png'), X0, Y0, 6.0, 2.65)
    image_fit(s, os.path.join(d, f'{col}_test.png'), X0 + 6.1, Y0, 6.0, 2.65)
    card(s, X0, Y0 + 2.85, XW, 2.45)
    bullets(s, X0 + 0.2, Y0 + 3.0, XW - 0.4, 2.2, m['bt'], size=13)
    caption(s, X0, Y0 + 5.35, XW, f'phase_plots/{col}/{col}_baseline.png, {col}_test.png · claude_phase_plots_run.m')
    # 3. training
    s = content_slide(prs, kick, f'{m["short"]}: training levels 1–5')
    w, h = 3.95, 1.75
    for k in range(5):
        image_fit(s, os.path.join(d, f'{col}_training_L{k + 1}.png'), X0 + (k % 3) * (w + 0.12), Y0 + (k // 3) * (h + 0.15), w, h)
    card_with_text(s, X0 + 2 * (w + 0.12), Y0 + h + 0.15, w, None, 'What it shows', m['tr'], size=12)
    caption(s, X0, Y0 + 2 * h + 0.4, 8.0, f'phase_plots/{col}/{col}_training_L1..L5.png')
    # 4. P1-P4
    s = content_slide(prs, kick, f'{m["short"]}: per-subject summaries')
    for k, nm in enumerate(['P1_level_mean', 'P2_level_delta_last3_first3', 'P3_test_pre_post', 'P4_baseline_delta']):
        image_fit(s, F('metric_plots', col, f'{col}_{nm}.png'), X0 + (k % 2) * 6.1, Y0 + (k // 2) * 2.5, 6.0, 2.42)
    caption(s, X0, Y0 + 5.0, XW, m['P'] + f'  · metric_plots/{col}/ · claude_metric_plots_run.m')
    # 5. scatters: directories + comments
    s = content_slide(prs, kick, f'{m["short"]} vs duration and collisions')
    rd, rc = SCATTER_R.get(col, ('', ''))
    path_list(s, X0, Y0, XW, 2.3, 'Figures (open them full size while presenting)', [
        (f'duration_scatter/{col}_vs_duration.png', f'metric vs trial duration, rows pre / training / post, columns L1–L5 and tests. {rd}'),
        (f'collision_scatter/per_min/{col}_vs_per_min.png', f'metric vs collisions per minute, same grid. {rc}'),
        (f'collision_scatter/per_trial/{col}_vs_per_trial.png', 'metric vs collisions per trial, same grid'),
        ('code', 'claude_duration_scatter_run.m, claude_collision_scatter_run.m (one dot per subject, fit line per group)')], size=12)
    card_with_text(s, X0, Y0 + 2.5, XW, None, 'What it says', [m['sc']], size=13)
    for title, imgs, cap in m.get('extra', []):
        s = content_slide(prs, kick, title)
        if len(imgs) == 1:
            image_fit(s, F(imgs[0]), X0, Y0, XW, 4.75)
        else:
            for k, im in enumerate(imgs):
                image_fit(s, F(im), X0 + k * 6.1, Y0, 6.0, 4.75)
        caption(s, X0, Y0 + 4.85, XW, cap)


# ====================================================================== 0. intro
title_slide(prs, 'VIRTUES: analysis atlas', 'Every metric: why, how it is calculated in the code, what the figures say, how the patterns connect, and what the old plots are',
            notes='Built 2026-11-26, updated 2026-11-27 (GSR timed by the Shimmer counter).')

s = content_slide(prs, 'How to use this deck', 'Three ways in')
card_with_text(s, X0, Y0, 3.9, None, 'Look up one metric', [
    'Sections 1–4: one block per metric', 'Why → How (with the code) → baselines and tests → training → per subject → scatters',
    'Every slide names the folder and the script, so the full-size figure can be opened while presenting'], size=13)
card_with_text(s, X0 + 4.1, Y0, 3.9, None, 'Follow a question', [
    'Section 5: around collisions (all signals)', 'Section 6: Test3 (feedback swapped)', 'Section 7: statistics',
    'Section 8: patterns across metrics and how they connect'], size=13)
card_with_text(s, X0 + 8.2, Y0, 3.9, None, 'Find an old plot', [
    'Section 9: every older figure folder, what it shows, which script made it, and whether it is still valid',
    'Folders: Claude_outputs/ (current), Analysis/figures (core), _to_delete_2026-11-17/ (old)'], size=13)

s = content_slide(prs, 'Study design', 'Phases, groups and feedback')
rows = [('Phase', 'Task', 'Feedback', 'When'),
        ('Baseline1', 'Elastic task, levels 1–5', 'none', 'before training'),
        ('Test1', 'Peg transfer', 'none', 'before training'),
        ('Training L1–L5', '10 repetitions per level', 'HF only', ''),
        ('Baseline2', 'Elastic task, levels 1–5', 'none', 'after training'),
        ('Test2', 'Peg transfer', 'none', 'after training'),
        ('Test3', 'Peg transfer, fixed 180 s', 'swapped: NHF on, HF off', 'after training')]
tb = s.shapes.add_table(len(rows), 4, Inches(X0), Inches(Y0), Inches(8.0), Inches(3.4)).table
for r, row in enumerate(rows):
    for c, v in enumerate(row):
        cell = tb.cell(r, c); cell.text = v
        for p in cell.text_frame.paragraphs:
            for run in p.runs:
                run.font.size = Pt(13); run.font.bold = (r == 0)
                run.font.color.theme_color = TC.BACKGROUND_1 if r == 0 else TC.TEXT_1
        cell.fill.solid(); cell.fill.fore_color.theme_color = TC.TEXT_1 if r == 0 else TC.BACKGROUND_2
card_with_text(s, X0 + 8.3, Y0, 3.8, None, 'Rules used everywhere', [
    '47 subjects: 24 NHF, 23 HF (n per metric on each slide)', 'Baseline1/Test1 and Baseline2/Test2/Test3 never pooled',
    'Every subject counts once in group numbers', 'NHF blue, HF purple; NHF | HF panels share the y axis'], size=12)

s = content_slide(prs, 'Pipeline', 'From the recording to a figure')
steps = [('1 Recording', 'ROS 2 multi_recording: NI-DAQ accelerometers and force (3 kHz), audio mixer (6 accelerometer channels), Shimmer GSR (10 Hz), Neon eye tracker, events'),
         ('2 Conversion', 'convert2mat.m: one .mat per stream per trial (time_rel on the PC clock; eye clock fixed 26 Nov; GSR on the Shimmer counter 27 Nov)'),
         ('3 Core features', 'perf_extract_features, Perf_extract_force_vibration_features, gsr_preprocess + gsr_extract_features_v2, eye_preprocess_v2 + eye_extract_features_v2, CollisionAnalysis_Auto'),
         ('4 Corrected features', 'claude_eda_features_after5s (skin conductance), claude_eye_extract_features_nointerp (gaze), exclusions in claude_apply_exclusions / claude_gsr_trial_ok'),
         ('5 Figures', 'claude_*_run.m plot scripts → Claude_outputs/<figure type>/<metric>/ ; regenerate with claude_regenerate_all.m and claude_eye_generate_all.m')]
for i, (h, t) in enumerate(steps):
    card_with_text(s, X0, Y0 + i * 1.07, XW, 0.95, h, t, size=12)

s = content_slide(prs, 'Figure types', 'The same six figure types for every metric')
path_list(s, X0, Y0, XW, 3.6, 'Folder (in Claude_outputs/) → what it answers', [
    ('phase_plots/<metric>/', 'every subject in each phase (baseline levels, training reps per level, tests); NHF | HF; thin = subject, bold = mean'),
    ('metric_plots/<metric>/ P1–P4', 'one dot per subject: P1 level means, P2 learning within a level, P3 tests, P4 baseline change'),
    ('duration_scatter/', 'does the metric just follow trial length?'),
    ('collision_scatter/per_min, per_trial/', 'does the metric follow how often the tools collide?'),
    ('collision_locked/, collision_response/', 'what happens in the seconds around a collision (section 5)'),
    ('tss_duration_pairs/, tssv_phases/, scl_scr_timecourse/, *_rep_lines/', 'metric-specific views (extra slides in each block)'),
    ('Numbers in the comments', 'metric_summary_numbers.mat (claude_metric_summary_numbers.m): subject means, "x of n" = subjects whose own value went up or down, signed-rank p across subjects, uncorrected')], size=12)

# ====================================================================== 1-4. metrics
for i, (fam, cols) in enumerate(FAMILIES, start=1):
    title_slide(prs, f'{i} {fam}', ', '.join(M[c]['short'] for c in cols))
    if fam == 'Skin conductance':
        s = content_slide(prs, f'{i} {fam}', 'Data quality before reading any SCL / SCR figure')
        card_with_text(s, X0, Y0, 5.9, None, 'Trials left out (claude_gsr_trial_ok.m)', [
            'Failed tonic/phasic split (tonic below 0): 21 trials (s41H, s02N, s10H)',
            'Dead channel (mean < 0.05 µS): 83 trials (mostly s10H from L2, s02N from L3, s41H from L3)',
            'Flat channel (range < 0.01 µS): 40 trials (s34N, s08H, s27N, s23H)',
            'Less than 10 s left after the 5 s trim: 111 trials',
            '**Fixed 27 Nov:** the "recording gaps" that removed 192 trials (incl. 13 subjects\' Test3) were late Bluetooth deliveries, not lost samples. GSR is now timed by the Shimmer counter: all recovered'], size=13)
        card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Start-of-trial edge', [
            'cvxEDA runs on each trial alone: the phasic part starts at 0 and reaches its normal level after ≈ 5 s',
            'So all SCL / SCR features drop the first 5 s, and collision windows must start after it',
            'Still open: s34N has almost no signal all session (31 "low" trials kept)'], size=13)
    if fam == 'Eye':
        s = content_slide(prs, f'{i} {fam}', 'Eye timing fix and how the eye metrics are made')
        image_fit(s, F('eye', 'method_example.png'), X0, Y0 - 0.1, 7.6, 5.4)
        card_with_text(s, X0 + 7.8, Y0, 4.3, None, 'Read first', [
            '**Clock:** eye timestamps came from the phone, 0.02–2.16 s behind the PC; fixed 2026-11-26 (claude_eye_clock_fix.m). All eye figures are after the fix',
            '**One trial step by step:** raw gaze → speed and threshold → saccades and fixations → cleaned pupil',
            '**Detector:** claude_eye_trial_features.m (native samples, no interpolation); the core detector breaks on duplicated rows (10 subjects)',
            's12H and s15H excluded from all eye figures'], size=12)
    for col in cols:
        metric_slides(col, i)

# ====================================================================== 5. collisions
title_slide(prs, '5 Around collisions', 'What every signal does in the seconds before and after a collision')
s = content_slide(prs, '5 Around collisions', 'Method')
card_with_text(s, X0, Y0, 5.9, None, 'Collision-locked raw signals', [
    'claude_collision_locked.m',
    'Isolated collisions (no other within 6 s), window −2 to +6 s, one figure per phase / level',
    'Rows: SCL, SCR, pupil, saccade rate; raw values in 0.5 s bins of the real samples, no interpolation',
    'Thin = subject (≥ 2 collisions), bold = mean of subjects, dashed = all collisions pooled'], size=13)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Collision vs control', [
    'claude_collision_response.m',
    'Isolation per signal: saccades −4/+3 s, pupil ±4 s, SCL / SCR ±6 s (slower)',
    'Control: a random moment of the same trial, same rules',
    'Rise = window − reference (−4…−2 s; SCL/SCR −2…−1 s). After-windows: saccades 0.5–2.5 s, pupil 1–3 s, SCL 2–5 s, SCR peak in 1–5 s',
    'Per subject collision minus control; signed-rank p, uncorrected for 176 tests'], size=13)
for tag, nm, msg in [('saccade', 'Saccade rate', 'Peak 0–1 s AFTER the collision in baselines and training, both groups; nothing before (training NHF −0.03/s, p = .30; HF +0.03/s, p = .93). After: NHF +0.10/s (17 of 23, p = .02), HF +0.09/s (p = .45).'),
                     ('pupil', 'Pupil', 'Small dilation 1–2 s after (a few hundredths of a mm). Training NHF +0.055 mm (20 of 23, p = .0002); HF not consistent (13 of 21).'),
                     ('scl', 'SCL', 'Tonic level barely moves on a 6 s scale. HF training: +0.015 µS after (18 of 22, p = .006); NHF none.'),
                     ('scr', 'SCR', 'Phasic response 2–4 s after the collision. Training peak vs control: NHF +0.026 µS (18 of 23, p = .001), HF +0.014 µS (15 of 22, p = .03).')]:
    s = content_slide(prs, '5 Around collisions', f'{nm}: collision vs control')
    image_fit(s, F('collision_response', f'{tag}_training_levels.png'), X0, Y0, XW, 2.55)
    image_fit(s, F('collision_response', f'{tag}_rise_before.png'), X0, Y0 + 2.6, 6.0, 2.2)
    image_fit(s, F('collision_response', f'{tag}_rise_after.png'), X0 + 6.1, Y0 + 2.6, 6.0, 2.2)
    caption(s, X0, Y0 + 4.85, XW, msg + f'  · collision_response/{tag}_*.png (also {tag}_phases.png)')
s = content_slide(prs, '5 Around collisions', 'Collision-locked raw signals: example and folder')
image_fit(s, F('collision_locked', 'CL_Training_L4.png'), X0, Y0 - 0.05, 5.4, 5.4)
path_list(s, X0 + 5.6, Y0, 6.5, 3.6, 'collision_locked/', [
    ('CL_Baseline1_L1..L5, CL_Baseline2_L1..L5', 'baselines: saccade peak after the collision already before training; Baseline2 has few isolated collisions'),
    ('CL_Training_L1..L5', 'saccade peak 0–1 s after at every level; SCR rises 2–4 s after; SCL and pupil flat on this raw scale'),
    ('CL_Test1, CL_Test2, CL_Test3', 'few collisions per subject, noisy'),
    ('CL_event_counts.png', 'isolated collisions per subject and condition (training L4 up to 22)'),
    ('CL_intensity.png', 'mean peak acceleration of the isolated collisions, per subject')], size=12)

# ====================================================================== 6. Test3
title_slide(prs, '6 Test3', 'Feedback swapped: NHF on, HF off, fixed 180 s')
s = content_slide(prs, '6 Test3', 'What changes from Test2 to Test3, by metric')
rows = [('Metric', 'NHF (feedback on)', 'HF (feedback off)'),
        ('Collisions per min', '6.6 → 9.3', '6.3 → 7.3'),
        ('log TSSV per min', '+0.53 (15 of 19 up, p = .007)', '+0.58 (16 of 19, p = .002)'),
        ('log TSSF per min', '+0.44 (14 of 22, p = .12)', '+0.93 (18 of 21, p = .002)'),
        ('SCL (µS)', '+0.8 (17 of 22, p = .005)', '+0.6 (17 of 21, p = .016)'),
        ('SCR per min', '+2.4 (17 of 22, p = .002)', '+1.8 (15 of 21, p = .012)'),
        ('Pupil (norm.)', '+0.03 (18 of 22 up)', '+0.04 (15 of 19 up)'),
        ('Saccade / fixation rate', 'no change', 'no change')]
tb = s.shapes.add_table(len(rows), 3, Inches(X0), Inches(Y0), Inches(7.6), Inches(3.9)).table
for r, row in enumerate(rows):
    for c, v in enumerate(row):
        cell = tb.cell(r, c); cell.text = v
        for p in cell.text_frame.paragraphs:
            for run in p.runs:
                run.font.size = Pt(12); run.font.bold = (r == 0)
                run.font.color.theme_color = TC.BACKGROUND_1 if r == 0 else TC.TEXT_1
        cell.fill.solid(); cell.fill.fore_color.theme_color = TC.TEXT_1 if r == 0 else TC.BACKGROUND_2
card_with_text(s, X0 + 7.8, Y0, 4.3, None, 'Reading', [
    'Almost everything goes UP in Test3, in both groups and in the same direction',
    'So the change is Test3 itself (last test, fixed 180 s, fatigue, time on task), not the feedback',
    'Group differences in Test3 (Claude_test3_analysis): fixation rate 51 vs 62/min, but already present in Test2 (adjusted p = .44)',
    'Collision level: saccades react above chance (p_FDR = .001), no group difference'], size=12)
s = content_slide(prs, '6 Test3', 'Collision responses in Test3 (overlap-corrected)')
image_fit(s, F('test3_collision', 'figures', 'test3_fir_time_courses.png'), X0, Y0, 7.4, 3.4)
image_fit(s, F('test3_collision', 'figures', 'test3_eda_pupil_coupling.png'), X0, Y0 + 3.45, 6.2, 1.95)
card_with_text(s, X0 + 7.6, Y0, 4.5, None, 'What it shows', [
    'FIR separates responses of collisions close together (claude_test3_collision_02–05.m)',
    'Pupil rises 1–3 s after in both groups; skin conductance small rise 2–4 s in NHF only; bands overlap',
    'Pupil and skin conductance of the same collision are not coupled beyond chance (36 subjects)'], size=12)

# ====================================================================== 7. statistics
title_slide(prs, '7 Statistics', 'Models with subjects as the unit; what survives')
s = content_slide(prs, '7 Statistics', 'Group effects in the corrected models')
rows = [('Outcome', 'Transfer elastic (B1→B2) p', 'Transfer peg (T1→T2) p'),
        ('Completion time', '.68', '.80'), ('Collisions', '.37', '.90'), ('log TSSV', '.90', '.91'), ('log TSSF', '.55', '.38'),
        ('SCL', '.19 (original .00006)', '.34'), ('SCR frequency', '.15 (original .003)', '.13'), ('SCR amplitude (bc)', '.53', '.20'),
        ('Pupil (norm.)', '.90', '.70'), ('Gaze entropy (core grid)', '.07 (original .02)', '.53'), ('Fixation rate (core)', '.17 (original .02)', '.37'),
        ('Fixation duration (core)', '.08 (original .007)', '.67')]
tb = s.shapes.add_table(len(rows), 3, Inches(X0), Inches(Y0), Inches(7.6), Inches(4.6)).table
for r, row in enumerate(rows):
    for c, v in enumerate(row):
        cell = tb.cell(r, c); cell.text = v
        for p in cell.text_frame.paragraphs:
            for run in p.runs:
                run.font.size = Pt(11); run.font.bold = (r == 0)
                run.font.color.theme_color = TC.BACKGROUND_1 if r == 0 else TC.TEXT_1
        cell.fill.solid(); cell.fill.fore_color.theme_color = TC.TEXT_1 if r == 0 else TC.BACKGROUND_2
card_with_text(s, X0 + 7.8, Y0, 4.3, None, 'How to read', [
    'Group × phase term of the transfer models (Claude_robust_lmms.m): random phase slope per subject, Satterthwaite df',
    '"original" = the same model without the random slope (the old analysis); its small p values came from counting trials as independent',
    'Training models (group × level, group × repetition): no group term survives FDR for any outcome',
    'Corrected eye detector: all group terms p_FDR ≥ .95 (Claude_run_eye_lmms.m)'], size=12)
s = content_slide(prs, '7 Statistics', 'Other results tables (no figures)')
path_list(s, X0, Y0, XW, 3.6, 'Claude_outputs/ result files and what they say', [
    ('effects/effects_results.mat', 'HF − NHF effect sizes with 90/95% CIs and Bayes factors; all eye |g| ≤ 0.48; entropy g = −0.64 only with the per-trial grid (artefact)'),
    ('robust_lmm/robust_lmm_results.mat', 'training and transfer models, original vs corrected random effects (table on the previous slide)'),
    ('eye/eye_lmm_claude.mat', 'gaze models with the original and the corrected detector side by side'),
    ('layer1/*.mat', 'simple pre/post and between-group tests per outcome (Claude_run_layer1.m)'),
    ('exploratory/exploratory_results.mat', 'pupil tracks SURG-TLX workload across levels (r = −0.24, p_FDR = .009): harder levels, smaller pupil'),
    ('surg_tlx/tlx_by_level.png', 'workload rises with level in both groups, no group difference (Claude_Surg_tlx.m)'),
    ('test3/, test3_collision/', 'Test3 trial-level and collision-level results (section 6)')], size=12)

# ====================================================================== 8. patterns
title_slide(prs, '8 Patterns and connections', 'What the metrics say together')
s = content_slide(prs, '8 Patterns', 'Four drivers behind the figures')
card_with_text(s, X0, Y0, 5.9, 2.5, '1 Trial length', [
    'Totals drop when trials get shorter: training halves the duration (−35 s), and TSSV, TSSF, collisions and saccade count fall with it',
    'Per minute they do not fall: collisions per minute even rise in the tests. Across people, TSSV follows how often they collide (r up to 0.93), not how long they take'], size=12)
card_with_text(s, X0 + 6.2, Y0, 5.9, 2.5, '2 Level difficulty', [
    'L4 is the longest level and has the most collisions, TSSV, TSSF',
    'Eye measures track the level too: gaze entropy, fixation and saccade rate are highest at L4',
    'Skin conductance does not follow the level'], size=12)
card_with_text(s, X0, Y0 + 2.7, 5.9, 2.55, '3 Time on task', [
    'SCL rises over the session (Baseline1 → training → Baseline2 → Test3) in both groups',
    'Pupil falls over the session and partly recovers in Test3',
    'Opposite directions: not one "arousal" story; sensor drift, fatigue and lighting are possible'], size=12)
card_with_text(s, X0 + 6.2, Y0 + 2.7, 5.9, 2.55, '4 Collisions as events', [
    'A collision is followed by a saccade burst (0–1 s), an SCR (2–4 s) and a small pupil dilation (1–2 s)',
    'No anticipation before the collision (the earlier "rise before" was the eye clock)',
    'Same in both groups'], size=12)
s = content_slide(prs, '8 Patterns', 'Connections between the metrics')
rows = [('Pattern', 'Seen in', 'Interpretation'),
        ('Faster after training, everyone', 'duration (−35 s), collisions/trial, TSSV, TSSF, saccade count', 'learning + shorter trials; totals inherit the duration drop'),
        ('More contact per minute when faster', 'collisions/min, TSSV/min Test1 → Test2 → Test3', 'speed–contact trade-off'),
        ('Difficulty shapes gaze', 'entropy, fixation and saccade rate peak at L4', 'visual demand of the task'),
        ('Session drift', 'SCL up, pupil down, SCR frequency down (B1 → B2)', 'habituation / fatigue / sensor drift, not group'),
        ('Collision reaction', 'saccades 0–1 s, SCR 2–4 s, pupil 1–2 s', 'orienting response to contact, both groups'),
        ('Test3 rise in both groups', 'TSSV, TSSF, collisions, SCL, SCR, pupil', 'property of Test3, not of the feedback swap'),
        ('No group effect survives', 'all metrics, corrected models', 'feedback did not change measured behaviour or physiology')]
tb = s.shapes.add_table(len(rows), 3, Inches(X0), Inches(Y0), Inches(XW), Inches(4.8)).table
for r, row in enumerate(rows):
    for c, v in enumerate(row):
        cell = tb.cell(r, c); cell.text = v
        for p in cell.text_frame.paragraphs:
            for run in p.runs:
                run.font.size = Pt(12); run.font.bold = (r == 0)
                run.font.color.theme_color = TC.BACKGROUND_1 if r == 0 else TC.TEXT_1
        cell.fill.solid(); cell.fill.fore_color.theme_color = TC.TEXT_1 if r == 0 else TC.BACKGROUND_2
tb.columns[0].width = Inches(3.4); tb.columns[1].width = Inches(4.6); tb.columns[2].width = Inches(4.1)
s = content_slide(prs, '8 Patterns', 'Open points and questions for discussion')
card_with_text(s, X0, Y0, 5.9, None, 'Data issues still open', [
    'Main study, still on the received times: event markers (0.7–2.2 s late), NI-DAQ vs audio (whole 0.1 s blocks in some trials), audio epoch (≈ 9 ms). Fixed for subject_Rachael; the audio part needs the raw CSVs',
    'Pupil cleaning keeps ≈ 17–24% of samples', 's34N skin conductance almost flat all session',
    'Accelerometer channel mapping for s02–s12 (recorded before the 14 Apr fix?)',
    'Core paper / LMM scripts need non-eye results missing from Analysis/'], size=13)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Questions', [
    'Per-minute or per-trial metrics for the main claims?', 'Is the SCL rise drift or arousal (check resting R2 vs R1)?',
    'Should Test3 be analysed against Test2 only (feedback newly on / off)?',
    'Is the post-collision saccade burst an orienting response worth a paper section?'], size=13)

# ====================================================================== 9. old plots
title_slide(prs, '9 Old plots', 'What each older figure folder is, which script made it, and whether it is still valid')
OLD = [
    ('VIRTUES/figures/ (Jun–Oct, saved by hand)', 'repo_figures_1.jpg',
     ['Fig 3/4/6/7/9/10/15 paper-style figures (TSSV/TSSF by level, SCR frequency, EDA transfer, gaze entropy, fixation reversal, TSSF–SCL coupling), levelEffect, trainingTrends_byrep',
      'Setup images (da Vinci, instruments, peg board, logo, QR code)',
      'No script found: exported manually from MATLAB figures and Inkscape',
      '**Status:** the group effects they show (e.g. "TSSF–SCL coupling stronger in HF", "fixation reversal") come from the old event-level analysis and did not survive correction; keep only the setup images']),
    ('Virtues_Data/*.png (Aug–Sep)', 'data_root_1.jpg',
     ['thresh_* and winning_threshold_*: choice of the collision-detection threshold (adaptive thresholds per phase / subject, bias of a fixed threshold, collisions per subject)',
      'Script: FindFixedThreshold.m', '**Status:** historical; the detection now uses a fixed 0.015 on the audio-mixer signal (CollisionAnalysis_Auto.m)']),
    ('GSR_Analysis/figures/ (Sep–Oct, quarantined)', 'gsr_top_1.jpg',
     ['C1–C4 coupling, desc_D1–D8 descriptives (Plot_summary.m), h1_/h2_/h3_ hypothesis figures (Gsr_group_comparison, Eye_hypotheses, Unified_intensity_bins), eye_H1–H4, layer1_*, learning_curves*, level_divergence*, lmm_*',
      'Plus TSSV/TSSF quality control (tssv_*qc*, threshold sensitivity, handedness) and before/after-cleaning pairs (plot_unified_training_trends.m)',
      '**Status:** made with trial-level statistics and the old eye detector, before the corrections; superseded by sections 1–7']),
    ('GSR_Analysis/figures/<subfolders>', 'gsr_sub_1.jpg',
     ['before_after (cleaning), diagnosis + trial_inspection + signal_diagnostic (debugging extreme TSSV/TSSF trials), hand_asymmetry (tssv_left_right_analysis.m), paper (Plot_paper_figures.m), sensor_quality (NI-DAQ vs audio mixer), supervisor_tss (plot_tss_vf_present.m)',
      '**Status:** diagnostics remain useful as documentation; paper figures superseded']),
    ('GSR_Analysis/Claude_outputs/ (Nov 5–9)', 'gsr_claude_1.jpg',
     ['before_after F01–F07: the correction story for the supervisor meeting (why people, not observations; duplicated gaze samples; s16N artefact)',
      'figures/fig*: corrected copies of the paper figures (Claude_Plot_paper_figures.m); pooled_questions (hand use)',
      '**Status:** valid for the 6 Nov meeting; eye parts predate the clock fix']),
    ('Analysis/figures/ (core scripts, 26 Nov)', 'core_today_1.jpg',
     ['A1–A5 cross-modality (Cross_modality_edaEye_analyses.m), eye_H1/H2 (Eye_hypotheses.m), learning_curves*, transfer_*, *_paired_before_after and *_trend_before_after (plot_unified_training_trends.m)',
      'Use the CORE eye detector: eye_H2_saccade_rate shows up to 3500 saccades/min (the duplicated-row failure)',
      '**Status:** core view, after the clock fix; prefer the Claude_outputs versions for eye metrics']),
]
for title, sheet, items in OLD:
    s = content_slide(prs, '9 Old plots', title)
    image_fit(s, os.path.join(QA, sheet), X0, Y0, 7.0, 5.3)
    card_with_text(s, X0 + 7.2, Y0, 4.9, None, 'What these are', items, size=12)
s = content_slide(prs, '9 Old plots', 'Old versions of the current figures')
path_list(s, X0, Y0, XW, 2.6, 'Virtues_Data/_to_delete_2026-11-17/old_plots_2026-11-18/', [
    ('Analysis/Claude_outputs/phase_plots, metric_plots, *_scatter, tssv_*, scr_rep_lines', 'the same figure types as now, made from the feature tables before the 17 Nov data reorganisation: replaced by sections 1–4'),
    ('Analysis/Claude_outputs/collision_locked, collision_saccade', 'collision figures with the eye clock still wrong (the "saccade rise before collisions"): replaced by section 5'),
    ('collision_response_eda/', 'collision response with total conductance ("EDA") before the SCL / SCR split'),
    ('Status', 'safe to delete once you have checked the current versions; nothing reads them')], size=13)

prs.save(OUT)
print('saved', OUT, len(prs.slides), 'slides')
