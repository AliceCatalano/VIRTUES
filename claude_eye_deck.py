"""claude_eye_deck.py - builds VIRTUES_eye_analyses.pptx from the figures made by claude_eye_generate_all.m.

Style: the theme and layouts of ~/Downloads/VIRTUES_supervisor_meeting.pptx. Every analysis: why -> how it is calculated ->
the plots -> what they show. Numbers in the comments come from the logs / result tables of the 2026-11-26 run
(after the eye clock fix). Run with a python that has python-pptx and Pillow.
"""
import os
from pptx.util import Inches, Pt
from pptx.enum.dml import MSO_THEME_COLOR as TC
from claude_deck_helpers import (open_template, title_slide, content_slide, card, text, bullets, card_with_text,
                                 image_fit, caption, X0, XW, Y0)

TEMPLATE = os.path.expanduser('~/Downloads/VIRTUES_supervisor_meeting.pptx')
C = os.path.expanduser('~/Desktop/Virtues_Data/Analysis/Claude_outputs')
OUT = os.path.join(C, 'VIRTUES_eye_analyses.pptx')
F = lambda *p: os.path.join(C, *p)

prs = open_template(TEMPLATE)
SHORT = {'pupil_mean_norm': 'Pupil', 'gaze_entropy_fixed': 'Gaze entropy', 'fixation_rate': 'Fixation rate', 'fixation_mean_dur': 'Fixation duration', 'saccade_count': 'Saccade count', 'saccade_rate': 'Saccade rate'}
PCOM = {'pupil_mean_norm': 'P1: lower from L1 to L3–L5 in both groups. P2: no change within a level. P3: Test2 below Test1 in every subject, Test3 partly back up. P4: Baseline2 below Baseline1 at every level.', 'gaze_entropy_fixed': 'P1: follows the level (L4 highest), groups equal. P2: no change within a level. P3: no change between tests. P4: no baseline change.', 'fixation_rate': 'P1: HF higher at every level, L4 highest. P2, P3, P4: no consistent change; spread larger in HF.', 'fixation_mean_dur': 'P1: about 1 s, one NHF subject with very long fixations in L3. P2, P3, P4: no consistent change.', 'saccade_count': 'P1: follows trial length. P3: Test3 counts are high only because Test3 lasts 180 s. P4: largest drop at L4–L5, where trials got much shorter.', 'saccade_rate': 'P1: L4 highest, HF slightly higher. P2, P3, P4: no consistent change.'}

METRICS = [  # column, label, comment for baseline/test, comment for training, comment for P-plots
    ('pupil_mean_norm', 'Pupil, normalised to rest',
     ['**Baselines:** smaller after training in both groups: NHF 0.21 → 0.11 (17 of 21 lower), HF 0.22 → 0.15 (18 of 20)',
      '**Tests:** Test1 → Test2 lower in every subject (NHF 22/22, HF 19/19); Test3 partly back up in both groups (NHF 18/22, HF 15/19 higher)',
      '**Groups:** no difference at any phase; the Test3 rise happens with feedback on (NHF) and off (HF)'],
     ['Falls from L1 to L5 in both groups (NHF 0.20 → 0.15, 16 of 22 lower; HF 0.20 → 0.16, 17 of 20)',
      'No group difference at any level'],
     'Value = (trial mean − resting mean) / resting mean. 0.2 = pupil 20% larger than at rest.'),
    ('gaze_entropy_fixed', 'Gaze entropy, fixed grid (bits)',
     ['**Baselines:** ≈ 2.7 bits in both groups, no change after training (NHF 13 up / 10 down, HF 11 / 10)',
      '**Tests:** ≈ 3.7 bits (the peg board covers more of the view); no change Test1 → Test2 → Test3',
      '**Groups:** equal everywhere'],
     ['Follows the level, not the repetition: L1 2.45, L4 3.05 (highest), L5 2.50 bits, same in both groups',
      'No learning trend within a level'],
     'Higher = gaze spread over more of the scene.'),
    ('fixation_rate', 'Fixations per minute',
     ['**Baselines:** NHF 66 → 72, HF 73 → 82 per min; not consistent (NHF 13 up / 10 down)',
      '**Tests:** 49–52 (NHF) and 59–64 (HF) per min, no change between tests',
      '**Groups:** HF about 7–15 per min higher in every phase, but no test or model shows a group effect'],
     ['Peaks at L4 in both groups (NHF 77, HF 92 per min), lowest at L1',
      'Flat across repetitions within a level'],
     'Fixations per minute of valid (non-blink, defined-velocity) time.'),
    ('fixation_mean_dur', 'Mean fixation duration (s)',
     ['**Baselines:** about 1.0 s (NHF) and 0.9 s (HF), slightly shorter after training, not consistent',
      '**Tests:** 1.2 s (NHF) and 1.0 s (HF), no change',
      '**Groups:** HF slightly shorter, mirror image of the higher fixation rate; not significant'],
     ['Shortest at L4 (NHF 0.87 s, HF 0.68 s); a few very long values (one NHF subject in L3) pull the mean up'],
     'Mean of all fixations ≥ 100 ms in the trial; skewed, the models use its log.'),
    ('saccade_count', 'Saccade count per trial',
     ['**Baselines:** halves after training (NHF 72 → 36, 22 of 23 lower; HF 76 → 37, 21 of 21) because the trials got shorter',
      '**Test3:** 167 (NHF) and 185 (HF): fixed 180 s, so not comparable with Test1/2',
      '**Use the rate** (next metric) for any comparison'],
     ['Follows trial length: L1 24, L4 67–69, L5 45–46 saccades per trial'],
     'A total: it grows with trial duration (see the duration scatter).'),
    ('saccade_rate', 'Saccades per minute',
     ['**Baselines:** NHF 71 → 78, HF 78 → 87 per min; not consistent (13 up / 10 down, 14 / 7)',
      '**Tests:** 55–64 per min, no change Test1 → Test2 → Test3 in either group',
      '**Groups:** HF 6–12 per min higher, not significant in any test'],
     ['Highest at L4 (NHF 83, HF 95 per min), same shape in both groups',
      'No change across repetitions'],
     'Saccades per minute of valid time.'),
]

# ---------------------------------------------------------------- 1. title + overview
title_slide(prs, 'VIRTUES: eye-tracking analyses after the clock fix',
            'Why each analysis was made, how every eye metric is calculated, and what the regenerated figures show',
            notes='All eye figures were regenerated on 2026-11-26 after the eye timestamps were moved onto the PC clock.')

s = content_slide(prs, 'Overview', 'What changed and what this deck contains')
card_with_text(s, X0, Y0, 5.9, None, 'Why everything was regenerated', [
    'The eye tracker (Neon) timestamps come from the phone clock, which was never synced to the PC',
    'The eye data were 0.02–2.16 s early (median 0.87 s) relative to collisions and trial windows, a different amount per subject',
    'Fixed in eye.mat with the PC arrival time (recording_time), then every eye feature, figure and model was rebuilt',
    '**Biggest change:** the "saccade rise before the collision" was an artefact of this shift. Saccades rise AFTER the collision'], size=14)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Contents', [
    '**1 Timing:** the clock fix and how it was checked',
    '**2 Methods:** how pupil, saccades, fixations and gaze entropy are computed from the raw recording',
    '**3 Across the experiment:** every eye metric per phase, per subject, against duration and collision rate',
    '**4 Around collisions:** eye response to collisions vs control moments',
    '**5 Test3:** feedback swapped (NHF on, HF off)',
    '**6 Statistics:** mixed models, effect sizes, exploratory',
    '**7 Data quality:** duplicated samples, pupil cleaning'], size=14)

# ---------------------------------------------------------------- 2. timing
s = content_slide(prs, '1 Timing', 'The eye clock was up to 2.2 s off')
card_with_text(s, X0, Y0, 4.3, 5.2, 'Why, and how it was fixed', [
    '**Problem:** timestamp_unix_seconds is the Neon phone clock; all other streams use the PC clock',
    '**Fix:** per trial, offset = smallest (recording_time − phone time) in the first second; added to every eye sample (claude_eye_clock_fix.m, also in convert2mat.m)',
    '**Sign:** the phone was behind, so uncorrected eye events looked EARLIER than they happened',
    '**Size:** 3182 eye files, offset 0.02–2.16 s, median 0.87 s',
    '**Check:** an independent estimate (last GSR sample − last eye sample) agrees: median −0.04 s, 90% of files within 0.09 s'], size=12)
image_fit(s, F('sync_check', 'eye_gsr_clock_offset.png'), X0 + 4.5, Y0, 7.6, 4.4)
caption(s, X0 + 4.5, Y0 + 4.5, 7.6, 'After the fix: last eye and last GSR sample, minus last accelerometer sample, median per subject. '
        'Both ≈ 0.55–0.6 s (the accelerometer stops first) and within ≈ 40 ms of each other; the subject-specific spread is gone. s02N and s05N sit near 0 s (not checked).')

# ---------------------------------------------------------------- 3. methods
s = content_slide(prs, '2 Methods', 'From the raw recording to eye metrics')
image_fit(s, F('eye', 'method_example.png'), X0, Y0 - 0.1, 8.0, 5.45)
card_with_text(s, X0 + 8.2, Y0, 3.9, 5.2, 'Device vs computed', [
    '**Given by the device:** gaze x/y (pixels), pupil diameter per eye (mm), blink flag, time stamps',
    '**Computed by us:** gaze speed, saccades, fixations, entropy, cleaned pupil',
    'The device also reports saccade/fixation events, but those flags are "sticky" (they keep the last event type until the next one), so they are not used',
    'Panels 2–3 run on the native samples, no interpolation'], size=12)

s = content_slide(prs, '2 Methods', 'The saccade and fixation detector')
card_with_text(s, X0, Y0, 3.9, None, '1. Gaze speed', [
    'For each sample: the last real samples 10 ms before and 10 ms after',
    'speed = distance / time between them (no interpolation, no smoothing filter)',
    'Undefined if a blink, a non-finite value or a gap > 20 ms falls inside that span',
    'pixels → degrees with 15.5 px/deg (1600 × 1200 px over ≈ 103 × 77 deg; an assumption, used only for the floor)'], size=13)
card_with_text(s, X0 + 4.1, Y0, 3.9, None, '2. Saccade', [
    'Threshold per trial and axis: 6 × median-based noise (Engbert & Kliegl 2003), elliptical in x/y, never below 30 deg/s',
    'Saccade = speed above the threshold for ≥ 15 ms',
    'Two pieces < 20 ms apart are merged, but never across a blink',
    'Saccade rate = saccades per minute of valid time (sum of sample intervals ≤ 20 ms with defined speed)'], size=13)
card_with_text(s, X0 + 8.2, Y0, 3.9, None, '3. Fixation and entropy', [
    'Fixation = a stretch of defined, non-saccade samples lasting ≥ 100 ms (a blink ends it)',
    'Fixation rate per minute of valid time; mean duration = mean of those stretches',
    'Gaze entropy: share of time in each cell of a fixed 100 px grid (16 × 12) over the scene camera, Shannon entropy in bits',
    'Code: claude_eye_trial_features.m → eye_features_nointerp.mat'], size=13)

s = content_slide(prs, '2 Methods', 'Pupil, normalisation and trial selection')
card_with_text(s, X0, Y0, 3.9, None, 'Pupil (core, eye_preprocess_v2)', [
    'Mean of left and right diameter; blink samples removed',
    'Removed: values outside 2–8 mm, changes faster than 3 mm/s, points > 3 MAD from the 2 s running median',
    'Trial value = mean of the remaining samples',
    '**Normalised:** (trial mean − rest mean) / rest mean; rest = 5–15 s of resting block R1'], size=13)
card_with_text(s, X0 + 4.1, Y0, 3.9, None, 'Trials and subjects', [
    'Trial window = last spacebar press to TRIAL_END (Test3: last 180 s)',
    'Trial dropped if a gap > 0.2 s, < 70% valid samples or > 40% blinks (eye_quality_report)',
    's12H and s15H left out of every eye figure (s15H ≈ 60 Hz with ≈ 30% coverage)',
    'Every figure states the number of subjects (and collisions)'], size=13)
card_with_text(s, X0 + 8.2, Y0, 3.9, None, 'Two detectors exist', [
    '**Core (eye_preprocess_v2):** sample-to-sample speed, threshold median + 5 MAD. Breaks on duplicated rows (threshold → 0)',
    '**Corrected (this deck):** the detector on the previous slide',
    'Mixed models in section 6 report both side by side ("original" vs "corrected")',
    'Gaze entropy in the core table uses a per-trial min/max grid; the fixed grid is used here'], size=13)

# ---------------------------------------------------------------- 4. across the experiment
s = content_slide(prs, '3 Across the experiment', 'How the phase plots are built')
card_with_text(s, X0, Y0, 5.9, None, 'Why', [
    'See every subject, not just a mean: is a group average carried by one person?',
    'Compare phases without pooling: Baseline1 / Test1 are before training, Baseline2 / Test2 / Test3 after',
    'Test3 swaps the feedback: NHF get it, HF do not. No feedback in baselines and Test1/2'], size=14)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'How', [
    'One value per trial (previous section); NHF left, HF right, same y axis',
    'Thin line = one subject, bold = mean of subjects',
    'Baselines: levels 1–5 of Baseline1, then of Baseline2. Training: one figure per level, repetitions 1–10. Tests: Test1, Test2, Test3',
    'Group numbers in the comments: subject means, "x of n lower" = subjects whose own value went down',
    'Code: claude_phase_plots_run.m (eye metrics via claude_eye_metric_list.m)'], size=14)

for col, lab, cbt, ctr, unit in METRICS:
    d = F('phase_plots', col)
    s = content_slide(prs, '3 Across the experiment', f'{SHORT[col]}: baselines and tests')
    image_fit(s, os.path.join(d, f'{col}_baseline.png'), X0, Y0, 6.0, 2.65)
    image_fit(s, os.path.join(d, f'{col}_test.png'), X0 + 6.1, Y0, 6.0, 2.65)
    card(s, X0, Y0 + 2.85, XW, 2.45)
    text(s, X0 + 0.2, Y0 + 2.95, XW - 0.4, 0.3, unit, size=12, color=TC.TEXT_2)
    bullets(s, X0 + 0.2, Y0 + 3.35, XW - 0.4, 1.9, cbt, size=13)

    s = content_slide(prs, '3 Across the experiment', f'{SHORT[col]}: training levels 1–5')
    w, h = 3.95, 1.75
    for k in range(5):
        x = X0 + (k % 3) * (w + 0.12); y = Y0 + (k // 3) * (h + 0.15)
        image_fit(s, os.path.join(d, f'{col}_training_L{k + 1}.png'), x, y, w, h)
    card_with_text(s, X0 + 2 * (w + 0.12), Y0 + h + 0.15, w, None, 'What it shows', ctr, size=12)

s = content_slide(prs, '3 Across the experiment', 'Per-subject summaries (P1–P4)')
card_with_text(s, X0, Y0, XW, None, 'One dot per subject, mean ± SD across subjects', [
    '**P1:** subject mean per training level (all 10 repetitions)',
    '**P2:** last 3 minus first 3 repetitions of each level: is there learning within a level?',
    '**P3:** Test1, Test2, Test3 per subject, and Test2 − Test1 by group. The title note "Test3 totals not comparable" only matters for counts; rates and pupil are comparable',
    '**P4:** Baseline2 − Baseline1 per level: change after training',
    'Why: shows whether a change is shared by most subjects or carried by a few. Code: claude_metric_plots_run.m'], size=15)

for col, lab, cbt, ctr, unit in METRICS:
    d = F('metric_plots', col)
    s = content_slide(prs, '3 Across the experiment', f'{SHORT[col]}: per-subject summaries')
    names = ['P1_level_mean', 'P2_level_delta_last3_first3', 'P3_test_pre_post', 'P4_baseline_delta']
    for k, nm in enumerate(names):
        image_fit(s, os.path.join(d, f'{col}_{nm}.png'), X0 + (k % 2) * 6.1, Y0 + (k // 2) * 2.5, 6.0, 2.42)
    caption(s, X0, Y0 + 5.0, XW, f'{lab}. ' + PCOM[col])

s = content_slide(prs, '3 Across the experiment', 'Trial length and collision rate')
card_with_text(s, X0, Y0, 5.9, None, 'Duration scatter', [
    '**Why:** a total (e.g. saccade count) grows with trial length; a rate should not',
    '**How:** metric (y) against trial duration (x), one dot per subject, fit line per group; rows pre / training / post, columns L1–L5 and the tests',
    '**Shows:** saccade count rises with duration everywhere (so use rates); saccade rate, fixation rate, entropy and pupil show no consistent slope',
    'Test3 lasts 180 s for everyone: the dots form a vertical line'], size=13)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Collision scatter', [
    '**Why:** do eye measures follow how often the tool hits something?',
    '**How:** same grid, x = collisions per minute (folder per_min; per_trial has collisions per trial)',
    '**Shows:** no consistent relation for any eye metric; slopes change sign between levels and groups (example: saccade rate)',
    'Contrast: log TSSV rises almost linearly with collisions per minute'], size=13)

for kind, folder, suffix in [('duration', 'duration_scatter', 'vs_duration'), ('collisions / min', os.path.join('collision_scatter', 'per_min'), 'vs_per_min')]:
    for col, lab, *_ in METRICS:
        s = content_slide(prs, '3 Across the experiment', f'{SHORT[col]} vs {kind}')
        image_fit(s, F(folder, f'{col}_{suffix}.png'), X0, Y0 - 0.05, XW, 5.35)

# ---------------------------------------------------------------- 5. around collisions
s = content_slide(prs, '4 Around collisions', 'Reaction or anticipation?')
card_with_text(s, X0, Y0, 5.9, None, 'Why', [
    'Earlier figures showed saccade rate rising just BEFORE collisions (anticipation?)',
    'That result was made with the eye clock up to 2.2 s early (median 0.87 s), which moves a reaction after the collision to before it',
    'Repeated with the corrected clock, against control moments from the same trials'], size=14)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'How (claude_collision_response.m)', [
    '**Isolated collisions:** no other collision 4 s before / 3 s after (saccades), ±4 s (pupil)',
    '**Control:** one random moment of the same trial per collision, same rules',
    '**Rise before** = mean(−1…0 s) − mean(−4…−2 s)',
    '**Rise after** = mean(0.5…2.5 s saccades, 1…3 s pupil) − mean(−4…−2 s)',
    'Per subject (≥ 2 collisions): collision minus control. Signed-rank test across subjects, NOT corrected for the 176 tests',
    'Saccades counted in 0.5 s bins; real samples only'], size=13)

s = content_slide(prs, '4 Around collisions', 'Saccades peak just AFTER the collision')
image_fit(s, F('collision_response', 'saccade_training_levels.png'), X0, Y0, XW, 3.15)
card(s, X0, Y0 + 3.3, XW, 2.0)
bullets(s, X0 + 0.2, Y0 + 3.45, XW - 0.4, 1.8, [
    '**Before:** flat, like the controls. Training, rise before vs control: NHF −0.03 per s (p = .30, 23 subjects, 1712 collisions), HF +0.03 (p = .93, 21 subjects, 1395)',
    '**After:** rate goes from ≈ 1.1 to ≈ 1.7–2.0 per s within 1 s, back by 2 s; every level, both groups. Rise after vs control: NHF +0.10 per s (17 of 23 up, p = .02), HF +0.09 (12 of 21, p = .45)',
    'The old "rise before" was the post-collision response, shifted earlier by the eye clock'], size=13)

s = content_slide(prs, '4 Around collisions', 'Saccade rate by phase, and per subject')
image_fit(s, F('collision_response', 'saccade_phases.png'), X0, Y0, XW, 2.6)
image_fit(s, F('collision_response', 'saccade_rise_before.png'), X0, Y0 + 2.7, 6.0, 2.55)
image_fit(s, F('collision_response', 'saccade_rise_after.png'), X0 + 6.1, Y0 + 2.7, 6.0, 2.55)
caption(s, X0, Y0 + 5.3, XW, 'Peak after the collision in Baseline1, Baseline2 and training; the tests have few isolated collisions (57–135) and stay noisy. '
        'Dots = subjects, collision minus control; bars = medians.')

s = content_slide(prs, '4 Around collisions', 'Pupil: small dilation 1–2 s after')
image_fit(s, F('collision_response', 'pupil_training_levels.png'), X0, Y0, XW, 3.15)
card(s, X0, Y0 + 3.3, XW, 2.0)
bullets(s, X0 + 0.2, Y0 + 3.45, XW - 0.4, 1.8, [
    '**Size:** a few hundredths of a mm (pupil ≈ 4.5 mm), peak about 1–1.5 s after the collision, most visible in L3–L4',
    '**Training, rise after vs control:** NHF +0.055 mm (20 of 23 up, p = .0002), HF +0.048 mm (13 of 21, p = .19). NHF also slightly higher in the last second before (+0.03 mm, p = .002)',
    'Uncorrected p values, small effect, and the pupil cleaning keeps few samples (section 7): treat as a lead'], size=13)

s = content_slide(prs, '4 Around collisions', 'Pupil by phase, and per subject')
image_fit(s, F('collision_response', 'pupil_phases.png'), X0, Y0, XW, 2.6)
image_fit(s, F('collision_response', 'pupil_rise_before.png'), X0, Y0 + 2.7, 6.0, 2.55)
image_fit(s, F('collision_response', 'pupil_rise_after.png'), X0 + 6.1, Y0 + 2.7, 6.0, 2.55)
caption(s, X0, Y0 + 5.3, XW, 'No collision-specific pupil change in the baselines or tests; groups overlap everywhere.')

s = content_slide(prs, '4 Around collisions', 'Collision-locked raw signals')
card_with_text(s, X0, Y0, 5.9, None, 'Why', [
    'Look at the raw signals around each collision before any statistic',
    'All four signals together: SCL, SCR, pupil, saccade rate',
    'One figure per phase and level (no pooling of Baseline1 and 2, or of the tests)'], size=14)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'How (claude_collision_locked.m)', [
    'Isolated collisions: no other collision within 6 s; −2 to +6 s window',
    'Raw values, 0.5 s bins of the real samples, no baseline subtraction, no interpolation',
    'Thin = subject (≥ 2 collisions), bold = mean of subjects, dashed = all collisions pooled',
    'Titles: subjects, collisions, % of bins with data',
    'SCL/SCR only for collisions > 5 s after trial start and trials with a working skin-conductance channel'], size=13)

groups = [('Baseline1', [f'Baseline1_L{k}' for k in range(1, 6)]), ('Baseline2', [f'Baseline2_L{k}' for k in range(1, 6)]),
          ('Training', [f'Training_L{k}' for k in range(1, 6)]), ('Tests', ['Test1', 'Test2', 'Test3'])]
notes_cl = {'Baseline1': 'Saccade peak right after the collision is already present before training.',
            'Baseline2': 'Few isolated collisions after training (1–15 per subject); many panels are thin.',
            'Training': 'Saccade peak 0–1 s after the collision at every level; pupil and SCL flat on this raw scale; SCR rises 2–4 s after.',
            'Tests': 'Few collisions per subject; Test3 lasts 180 s for everyone, with feedback swapped.'}
for g, conds in groups:
    for i in range(0, len(conds), 3):
        part = conds[i:i + 3]
        s = content_slide(prs, '4 Around collisions', f'Collision-locked signals: {part[0].replace("_", " ")}' + (f' to {part[-1].split("_")[-1]}' if len(part) > 1 else ''))
        for k, c in enumerate(part):
            image_fit(s, F('collision_locked', f'CL_{c}.png'), X0 + k * 4.07, Y0 - 0.05, 3.95, 4.95)
        caption(s, X0, Y0 + 4.95, XW, notes_cl[g] + ' Rows: SCL, SCR, pupil, saccade rate; NHF left, HF right.')

s = content_slide(prs, '4 Around collisions', 'Isolated collisions per subject')
image_fit(s, F('collision_locked', 'CL_event_counts.png'), X0, Y0, 8.0, 5.3)
card_with_text(s, X0 + 8.2, Y0, 3.9, 5.3, 'Why it matters', [
    'Every subject counts once in the statistics, so a subject with 22 collisions does not dominate',
    'Training L4: up to 22 per subject; baselines 0–10; Baseline2 often 1',
    'Subjects with < 2 in a condition get no trace there',
    's16N excluded (collision counts are an artefact)'], size=13)

# ---------------------------------------------------------------- 6. Test3
s = content_slide(prs, '5 Test3', 'Feedback swapped, fixed 180 s')
card_with_text(s, X0, Y0, 5.9, None, 'Why and how', [
    'NHF get feedback for the first time, HF lose it: "newly on" vs "newly off". Group and condition are fully confounded',
    '**Trial level (Claude_test3_analysis):** saccade and fixation rate, NHF on vs HF off, adjusted for Test2',
    '**Collision level (claude_test3_collision_02–05):** responses vs shifted-time chance, overlap-corrected time courses (FIR), injection checks'], size=13)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Results', [
    '**Fixation rate:** NHF 50.8 vs HF 61.6 per min (g = 0.60, p = .056), but adjusted for Test2 p = .44: the gap already existed',
    '**Saccade rate:** 54.3 vs 58.9 per min, p = .34',
    '**Above chance after collisions (40 subjects):** saccade-rate change +0.38 per s (p_FDR = .001), gaze dispersion +10 px (p_FDR = .007), pupil +0.02 mm (p = .015, p_FDR = .08)',
    '**Group difference** in any collision response: none (all p ≥ .17)'], size=13)

s = content_slide(prs, '5 Test3', 'Test3 collision responses, overlap-corrected')
image_fit(s, F('test3_collision', 'figures', 'test3_fir_time_courses.png'), X0, Y0, 7.4, 3.4)
image_fit(s, F('test3_collision', 'figures', 'test3_eda_pupil_coupling.png'), X0, Y0 + 3.45, 6.2, 1.95)
card_with_text(s, X0 + 7.6, Y0, 4.5, 5.3, 'What it shows', [
    'FIR separates overlapping responses when collisions come close together',
    'Pupil rises about 1–3 s after the collision in both groups; confidence bands overlap',
    'Skin conductance: small rise 2–4 s in NHF (feedback on), none in HF',
    'Pupil and skin-conductance responses of the same collision are not coupled beyond chance (r observed − shifted ≈ 0, 36 subjects)'], size=12)

# ---------------------------------------------------------------- 7. statistics
s = content_slide(prs, '6 Statistics', 'Mixed models: group effects on the eyes')
card_with_text(s, X0, Y0, 4.0, 5.3, 'How', [
    'Training: metric ~ group × level + group × repetition, random repetition slope per subject and subject:level offset; Satterthwaite df',
    'Transfer: Baseline1→2 and Test1→2, group × phase',
    '"Original" = core detector, "corrected" = new detector (Claude_run_eye_lmms, Claude_robust_lmms)',
    'p_FDR across the level terms'], size=12)
rows = [('Measure', 'Original detector', 'Corrected detector'),
        ('Saccade rate', 'no group term p < .10', 'none (p_FDR = .95)'),
        ('Fixation rate', 'group × L3 p = .004, × L4 p = .045', 'none (p_FDR = .95)'),
        ('Fixation duration (log)', 'none', 'none'),
        ('Gaze entropy', 'group × repetition p = .03 (per-trial grid)', 'none (fixed grid, p = .50)'),
        ('Pupil (normalised)', 'none (robust p ≥ .23)', 'same measure'),
        ('Transfer, all eye metrics', 'elastic: entropy p = .07, fixation dur. p = .08', 'none (p ≥ .22)')]
tb = s.shapes.add_table(len(rows), 3, Inches(X0 + 4.2), Inches(Y0), Inches(7.9), Inches(3.6)).table
for r, row in enumerate(rows):
    for c, v in enumerate(row):
        cell = tb.cell(r, c); cell.text = v
        for p in cell.text_frame.paragraphs:
            for run in p.runs:
                run.font.size = Pt(12); run.font.bold = (r == 0)
                run.font.color.theme_color = TC.BACKGROUND_1 if r == 0 else TC.TEXT_1
        cell.fill.solid(); cell.fill.fore_color.theme_color = TC.TEXT_1 if r == 0 else TC.BACKGROUND_2
tb.columns[0].width = Inches(2.2); tb.columns[1].width = Inches(3.0); tb.columns[2].width = Inches(2.7)
text(s, X0 + 4.2, Y0 + 3.9, 7.9, 1.3,
     'Every eye group effect that the original detector produced disappears with the corrected one. '
     'No eye metric differs between groups in learning (levels, repetitions) or transfer.', size=14, bold=True, color=TC.ACCENT_2)

s = content_slide(prs, '6 Statistics', 'Effect sizes and exploratory links')
card_with_text(s, X0, Y0, 5.9, None, 'Effect sizes, HF − NHF', [
    'Claude_effects_demographics_mediation.m',
    'All eye changes (elastic, peg transfer, learning rate, L4−L1, L5−L1): |g| ≤ 0.48, all p > .09, except entropy',
    '**Gaze entropy, per-trial grid:** elastic change g = −0.64 (p = .035); with the fixed grid g = −0.14 (p = .63): an artefact of the per-trial grid',
    'Demographic covariates move no eye estimate by more than 0.06 SE',
    'Mediation (pupil, entropy, fixation rate → duration / collisions): no indirect effect (all CIs include 0)'], size=13)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Exploratory links', [
    'Claude_exploratory_angles.m',
    '**Pupil tracks workload:** repeated-measures correlation with SURG-TLX across levels r = −0.24 (44 subjects, p_FDR = .009): levels rated harder have a SMALLER normalised pupil',
    'Gaze entropy (r = 0.16) and fixation rate (r = 0.16) with SURG-TLX: p_FDR = .11',
    'These are within-subject across levels, so level difficulty, luminance and trial length are mixed in',
    'Exploratory: chosen after seeing the main results'], size=13)

# ---------------------------------------------------------------- 8. quality
s = content_slide(prs, '7 Data quality', 'Duplicated eye samples and the two detectors')
image_fit(s, F('eye', 'dup_impact', 'new_vs_old_trials.png'), X0, Y0, 6.3, 5.3)
card_with_text(s, X0 + 6.5, Y0, 5.6, 5.3, 'What it shows', [
    '**10 of 47 subjects** have recordings where every gaze row appears twice, ≈ 0.1 ms apart (510 of 2806 trials): s02N, s05N, s06H, s07N, s08H, s13H, s14N, s15H, s34N, s35H',
    'This breaks the core detector (half the speeds are 0, threshold → 0). The new detector handles it',
    'Interpolated (old corrected) vs no-interpolation (new): same values (Spearman 0.93–0.99); subject means change 4–17%',
    'Group comparisons unchanged with or without the 10 affected subjects'], size=13)

s = content_slide(prs, '7 Data quality', 'Pupil cleaning keeps few samples')
image_fit(s, F('eye', 'method_example.png'), X0, Y0, 7.6, 5.3)
card_with_text(s, X0 + 7.8, Y0, 4.3, 5.3, 'Open issue', [
    'In this clean trial only 17% of the pupil samples survive the cleaning (panel 4)',
    'The 3 mm/s speed limit is below the sample-to-sample noise at ≈ 200 Hz, so most samples are removed',
    'Trial means are probably still fine (removal looks random), but short windows around collisions have few samples',
    'Not changed: core code. A smoothed speed or a per-subject limit would keep more data'], size=13)

# ---------------------------------------------------------------- 9. summary
s = content_slide(prs, 'Summary', 'What the eye data say after the clock fix')
card_with_text(s, X0, Y0, 5.9, None, 'Findings', [
    'Saccade rate rises right AFTER a collision (0–1 s), in every phase with enough collisions and in both groups; there is no anticipatory rise',
    'Pupil is smaller after training (baselines and tests, nearly every subject) and partly recovers in Test3 in both groups',
    'Gaze entropy, fixation and saccade rate follow the level (highest at L4), not learning',
    'No eye metric differs between groups once the detector is corrected'], size=14)
card_with_text(s, X0 + 6.2, Y0, 5.9, None, 'Open points', [
    'Trial start/end markers arrive 0.75–2.2 s late (trial windows end too late): not fixed yet',
    'Pupil cleaning keeps ≈ 17–24% of samples',
    'Core LMM / paper-figure scripts still need non-eye results that are no longer in Analysis/',
    'All p values in section 4 uncorrected (176 tests)'], size=14)

prs.save(OUT)
print('saved', OUT, len(prs.slides), 'slides')
