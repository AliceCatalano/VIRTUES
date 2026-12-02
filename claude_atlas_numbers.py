"""claude_atlas_numbers.py - comment text for claude_atlas_deck.py, taken from the 2026-11-26 run:
metric_summary_numbers.mat (claude_metric_summary_numbers.m) and scatter_numbers.mat (claude_scatter_numbers.m).
Scatter r: Spearman across subjects, groups pooled; panels Baseline1, Baseline2, L1-L5, Test1, Test2."""

SCATTER_R = {
    'duration_s':         ('r = 1 by construction.', 'Across subjects r = −0.48 to +0.12: slower people do not collide more per minute.'),
    'n_collisions':       ('r(duration) = −0.06 to 0.57.', 'r(collisions per minute) = 0.68–0.92.'),
    'tssv':               ('Across subjects r(duration) = −0.03 to 0.31: weak.', 'r(collisions per minute) = 0.52–0.93: strong in every panel.'),
    'tssf':               ('r(duration) = −0.08 to 0.39.', 'r(collisions per minute) = 0.18–0.58: moderate.'),
    'scl_mean':           ('r(duration) = −0.28 to 0.12.', 'r(collisions per minute) = −0.24 to 0.05: none.'),
    'scr_freq':           ('r(duration) = −0.28 to 0.10.', 'r(collisions per minute) = −0.33 to 0.14: none.'),
    'scr_mean_amp_bc':    ('r(duration) = −0.14 to 0.15.', 'r(collisions per minute) = −0.35 to 0.12: none.'),
    'pupil_mean_norm':    ('r(duration) = −0.28 to 0.08.', 'r(collisions per minute) = −0.16 to 0.23: none.'),
    'gaze_entropy_fixed': ('r(duration) = −0.17 to 0.35.', 'r(collisions per minute) = −0.20 to 0.13: none.'),
    'fixation_rate':      ('r(duration) = −0.38 to −0.01: slower people fixate less often.', 'r(collisions per minute) = 0.07–0.18.'),
    'fixation_mean_dur':  ('r(duration) = −0.02 to 0.39: slower people fixate longer.', 'r(collisions per minute) = −0.19 to −0.06.'),
    'saccade_count':      ('r(duration) = 0.38–0.71: a total, grows with time.', 'r(collisions per minute) = −0.28 to 0.29.'),
    'saccade_rate':       ('r(duration) = −0.38 to 0.15: slower people make fewer saccades per minute.', 'r(collisions per minute) = 0.04–0.25.'),
}

SC_TEXT = {
    'tssv': dict(sc='Across subjects TSSV follows collisions per minute (r = 0.52–0.93), much more than trial duration (r ≤ 0.31). '
                    'Within a subject, from level to level, TSSV and duration rise together (next slides): harder levels are longer and have more contact.'),
    'tssf': dict(sc='Across subjects TSSF follows collisions per minute moderately (r = 0.18–0.58) and duration weakly (r ≤ 0.39).'),
    'n_collisions': dict(sc='Collisions per trial follow collisions per minute (r = 0.68–0.92) far more than duration (r ≤ 0.57): people differ in how often they hit, not only in how long they take.'),
    'scl_mean': dict(
        bt=['**Baselines:** 3.6 → 4.8 µS (NHF, 17 of 22 higher, p = .002) and 4.1 → 6.5 µS (HF, 18 of 22, p < .001)',
            '**Tests:** Test1 → Test2 higher (NHF +1.4 µS, 13 of 20, p = .03; HF +2.1 µS, 18 of 22, p = .001); Test3 higher again (NHF 17 of 22, p = .005; HF 17 of 21, p = .016)',
            '**Groups:** HF higher in absolute µS, but the spread between people is large (SD 2–5 µS) and the group × phase model term is not significant (p = .19)'],
        tr=['Rises slowly over training: L1 3.7 → L5 4.4 µS (NHF, 15 of 24, p = .04) and 4.5 → 6.2 µS (HF, 17 of 22, p = .001)',
            'Does not follow the level (L4 is not higher): a drift over the session rather than a difficulty effect'],
        P='P1: rises from L1 to L5, more in HF. P2: no within-level change. P3: higher in Test2 and Test3. P4: higher in Baseline2 at every level.',
        sc='No relation with duration (r = −0.28 to 0.12) or collision rate (r = −0.24 to 0.05).'),
    'scr_freq': dict(
        bt=['**Baselines:** 9.2 → 6.2 per min (NHF, 18 of 22 fewer, p = .001) and 9.0 → 7.6 (HF, 13 of 22, p = .14)',
            '**Tests:** Test1 → Test2 fewer in NHF (13 of 20, p = .06), unchanged in HF; Test3 up in both (NHF 17 of 22, p = .002; HF 15 of 21, p = .012)',
            '**Groups:** NHF drop more after training; the group × phase term is not significant in the corrected model (p = .15)'],
        tr=['About 6–8 responses per minute at every level, no trend across repetitions', 'Not driven by the level'],
        P='P1: flat across levels. P2: no within-level change. P3: up in Test3. P4: lower in Baseline2 in NHF, mixed in HF.',
        sc='No relation with duration (r = −0.28 to 0.10) or collision rate (r = −0.33 to 0.14).'),
    'scr_mean_amp_bc': dict(
        bt=['**All phases:** responses are about 6–8% of the resting SCL; no consistent change Baseline1 → Baseline2 or Test1 → Test2',
            '**Test3:** larger than Test2 in NHF (14 of 17, p = .002), less clearly in HF (14 of 20, p = .09)',
            '**Groups:** no difference'],
        tr=['Flat across levels and repetitions; a few HF subjects with very large responses in L3–L4'],
        P='P1–P4: no consistent change; spread larger in HF.',
        sc='No relation with duration or collision rate (r = −0.35 to 0.15).'),
}
