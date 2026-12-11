#!/usr/bin/env python3
"""
synced.py  -  atlas of the SYNCHRONISED data only, with a statistics section (what was tested, on how many subjects, how, why).
Writes Analysis_synced/VIRTUES_synced_atlas.pptx.  Needs python-pptx and Pillow, and uses the theme of ~/Downloads/VIRTUES_analysis_atlas.pptx.

WHERE THE NUMBERS COME FROM (read at build time, so rebuilding after a rerun updates the tables):
  claude_wood_csv/*.csv, claude_wood_csv/extra_tests/*.csv, claude_wood_learning/*.csv, claude_wood_csv/clean_stats/*.csv.
  Tests B, C, D, I are shown ONLY from clean_stats (claude_wood_stats_clean: with our exclusions); never from the earlier, uncleaned runs.
TYPED BY HAND (do NOT update by themselves): the sentences of "reading" text, the design / method descriptions, the collision cluster numbers.
Optional parts appear when their files exist: fig4 (claude_wood_learning_blocks), fig5 (claude_wood_scl_by_phase), clean_stats (claude_wood_stats_clean).
"""
import tempfile
import csv, glob, math, os, re
from PIL import Image
from pptx import Presentation
from pptx.util import Emu, Pt
from pptx.dml.color import RGBColor

HOME = os.path.expanduser("~")
R = HOME + "/Desktop/Virtues_Data/Analysis_synced"
CS, LE = R + "/claude_wood_csv", R + "/claude_wood_learning"
FIG = {}
for d, _, files in os.walk(R + "/Claude_outputs"):
    for f in files:
        if f.endswith(".png"):
            FIG.setdefault(f, os.path.join(d, f))

prs = Presentation(HOME + "/Downloads/VIRTUES_analysis_atlas.pptx")        # theme and layouts only
for sid in list(prs.slides._sldIdLst):
    prs.part.drop_rel(sid.rId)
    prs.slides._sldIdLst.remove(sid)
LAY = {l.name: l for l in prs.slide_layouts}
X0, CW, BOTTOM = 548640, 11064240, 6600000


# ------------------------------------------------------------------ helpers
def rows(path):
    if not os.path.isfile(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f))


def num(x):
    try:
        v = float(x)
        return None if math.isnan(v) else v
    except (TypeError, ValueError):
        return None


def g3(x):
    v = num(x)
    if v is None:
        return "–"
    return "%.0f" % v if abs(v) >= 100 else "%.3g" % v


def pv(x):
    v = num(x)
    if v is None:
        return "–"
    return "<.001" if v < 0.001 else ("%.3f" % v).lstrip("0")


def new_slide(section, title):
    s = prs.slides.add_slide(LAY["CONTENT"])
    for ph in s.placeholders:
        if ph.placeholder_format.idx == 100:
            ph.text = section
        elif ph.placeholder_format.idx == 101:
            ph.text = title
    return s


def text(s, y, items, size=13, h=None):
    """items: string or (bold lead, rest). Returns the y below the box (estimated)."""
    lines = 0
    for it in items:
        t = it if isinstance(it, str) else it[0] + " " + it[1]
        lines += 1 + int(len(t) * size / 1650)
    h = h or int(lines * size * 12700 * 1.45) + 80000
    tf = s.shapes.add_textbox(Emu(X0), Emu(y), Emu(CW), Emu(h)).text_frame
    tf.word_wrap = True
    for i, it in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.space_after = Pt(3)
        lead, rest = ("", it) if isinstance(it, str) else it
        if lead:
            r = p.add_run()
            r.text, r.font.bold, r.font.size = lead + " ", True, Pt(size)
        r = p.add_run()
        r.text, r.font.size = rest, Pt(size)
    return y + h


def table(s, y, data, widths=None, size=11, rowh=250000):
    nr, nc = len(data), len(data[0])
    t = s.shapes.add_table(nr, nc, Emu(X0), Emu(y), Emu(CW), Emu(rowh * nr)).table
    if widths:
        tot = float(sum(widths))
        for c, w in enumerate(widths):
            t.columns[c].width = Emu(int(CW * w / tot))
    for i, row in enumerate(data):
        for j, v in enumerate(row):
            cell = t.cell(i, j)
            cell.text = str(v)
            cell.margin_top = cell.margin_bottom = Emu(20000)
            for p in cell.text_frame.paragraphs:
                for r in p.runs:
                    r.font.size, r.font.bold = Pt(size), i == 0
    return y + rowh * nr + 80000


def table_pages(section, title, intro, data, widths=None, per=16, size=11):
    head, body = data[0], data[1:]
    pages = max(1, (len(body) + per - 1) // per)
    for k in range(pages):
        s = new_slide(section, title + (" (%d/%d)" % (k + 1, pages) if pages > 1 else ""))
        y = text(s, 1300000, intro, 12) if intro and k == 0 else 1350000
        table(s, y, [head] + body[k * per:(k + 1) * per], widths, size)


def pictures(s, names, y, cols):
    paths = [n if n.startswith("/") else FIG.get(n, n) for n in names]
    nr = (len(paths) + cols - 1) // cols
    w, h = CW // cols, (BOTTOM - y) // nr
    for i, p in enumerate(paths):
        if not os.path.isfile(p):
            continue
        iw, ih = Image.open(p).size
        k = min((w - 60000) / iw, (h - 40000) / ih)
        in_row = min(cols, len(paths) - (i // cols) * cols)
        x = X0 + (cols - in_row) * w // 2 + (i % cols) * w + int((w - iw * k) / 2)
        s.shapes.add_picture(p, Emu(x), Emu(y + (i // cols) * h + int((h - ih * k) / 2)), Emu(int(iw * k)), Emu(int(ih * k)))


# ------------------------------------------------------------------ data
S = {}
for r in rows(CS + "/metric_summary_numbers.csv"):
    S[(r["metric"], "HF" if r["HF"] in ("1", "1.0") else "NHF", r["cell"])] = r

CL = CS + "/clean_stats/"
L1 = {}
for fam in ("baseline", "peg"):
    for block_name in ("within_N", "within_H", "between_at_pre", "between_at_post", "between_on_delta"):
        for r in rows(CL + "%s__%s.csv" % (fam, block_name)):
            L1[("base" if fam == "baseline" else "peg", block_name, r["outcome"])] = dict(
                n1=g3(r["n1"]), n2=g3(r["n2"]), diff=r["mean_diff"], p=r["p"], pw=r["p_wilcoxon"], fdr=r["p_fdr"])
TT = rows(CL + "robust__transfer.csv")
TRANSFER = {(r["task"], r["outcome"]): r["p_robust"] for r in TT}
PENDING = "Not shown: run claude_wood_stats_clean (applies our exclusions), then rebuild. The earlier run of these tests did not apply them and is not used."

# ------------------------------------------------------------------ 0. front
s = prs.slides.add_slide(LAY["TITLE_DARK"])
for ph in s.placeholders:
    if ph.placeholder_format.idx == 100:
        ph.text = "VIRTUES atlas: synchronised data"
    elif ph.placeholder_format.idx == 101:
        ph.text = "Design, results per metric, collisions, and every statistical test that was run"

s = new_slide("0 Read me first", "Bottom line")
text(s, 1400000, [
    ("Learning happened.", "Both groups got much faster; on the elastic task they also collided less and used less vibration and force."),
    ("Peg transfer:", "faster after training, but collisions per trial did not go down."),
    ("Haptic feedback:", "no effect on the before/after change in any of 24 mixed models (smallest p = .17). With about 23 per group only large effects would be found."),
    ("What drives the measures:", "behaviour follows the task level; skin and pupil signals differ mostly between people."),
    ("Plateau:", "not shown. Between repetitions of the same shape orientation, time was still falling in all five levels (p ≤ .02)."),
    ("Single collisions (training):", "followed by more saccades and a skin response (SCR), alike in HF and NHF; no group difference."),
    ("Status of the evidence:", "exploratory. Many tests were run; uncorrected p values are marked as such."),
], 16)

s = new_slide("0 Design", "Who did what, in which order")
y = text(s, 1350000, ["47 participants, two groups: HF (haptic feedback, subject code ends in H) and NHF (ends in N)."], 14)
y = table(s, y, [["Order", "Phase", "Task", "HF feedback", "NHF feedback"],
                 ["1", "Baseline1", "elastic bands, first shape of levels 1–5", "off", "off"],
                 ["2", "Test1", "peg transfer", "off", "off"],
                 ["3", "Training", "elastic bands, levels 1–5, 10 repetitions each", "ON", "off"],
                 ["4", "Baseline2", "same shapes as Baseline1", "off", "off"],
                 ["5", "Test2", "peg transfer", "off", "off"],
                 ["6", "Test3", "peg transfer, fixed 180 s", "off", "ON"]], [1, 2, 5, 2, 2], 13, 320000)
text(s, y + 100000, [
    "Levels and shapes were presented in the same order to everybody.",
    "Baseline1 feedback state is taken from the design (no feedback before training); you confirmed Baseline2 and Test2.",
    "Resting state (3 min) before and after training, used as reference for skin and pupil.",
], 13)

ex = [HOME + "/Desktop/Examples/Level%dRep%d.png" % (l, r) for l, r in ((4, 3), (4, 10), (4, 5), (3, 1), (5, 1), (5, 7))]
s = new_slide("0 Design", "Shapes change orientation across repetitions")
y = text(s, 1300000, ["Top: level 4 repetition 3, repetition 10 (identical to 3) and 5 (same pentagon, tip up). Bottom: level 3 square; level 5 repetitions 1 and 7 (two orientations).",
                      "Every level mixes orientations, so a curve over repetitions 1–10 mixes practice with a new orientation or position."], 12)
pictures(s, ex, y, 3)

table_pages("0 Data", "Measures and how they are computed", [], [
    ["Measure", "Definition", "Sensor"],
    ["Completion time", "trial start to END; Test1/2 start = first spacebar press (4 trials start at first GSR sample)", "events"],
    ["Collisions", "peaks of 80–1000 Hz, 20 ms RMS above 0.015, at least 0.5 s apart; tests shown per minute in phase plots", "audio mixer"],
    ["TSSV (log)", "sum of squared acceleration × sample time, left + right tool", "NIDAQ accelerometer"],
    ["TSSF (log)", "sum of squared force magnitude × sample time", "force sensor"],
    ["SCL", "tonic skin conductance (cvxEDA), first 5 s left out; group figures and SCL by phase use it minus the resting state", "Shimmer GSR"],
    ["SCR frequency / amplitude", "phasic responses per minute / mean size, referred to rest (bc)", "Shimmer GSR"],
    ["Pupil (norm.)", "(trial mean − resting reference) / resting reference", "eye tracker"],
    ["Fixation and saccade measures", "velocity threshold on the raw samples, no interpolation; rates per minute of valid time", "eye tracker"],
    ["Gaze entropy", "entropy of gaze position on a fixed 100 px grid", "eye tracker"],
], [2, 7, 2], size=12)

table_pages("0 Data", "Exclusions", [], [
    ["What", "Excluded", "Reason"],
    ["TSSV (accelerometer)", "s02N, s05N, s09N, s10H, s11N, s12H, s23H, s44N + single trials", "noisy NIDAQ signal"],
    ["TSSF (force)", "s02N, s05N, s03H, s04H", "bad force signal"],
    ["Collision counts", "s16N (in every analysis)", "detection artefact"],
    ["Eye measures", "s12H, s15H", "poor eye recording"],
    ["Skin conductance", "single trials (listed in claude_apply_exclusions.m)", "failed tonic/phasic split, dead or flat channel"],
    ["All", "s00H, s01H", "not part of the sample"],
], [3, 6, 3], size=12)

# ------------------------------------------------------------------ 1. main results
s = new_slide("1 Main results", "Before and after training")
y = text(s, 1350000, ["Group means. Elastic task = Baseline1 to Baseline2; peg transfer = Test1 to Test2, per trial."], 13)
table(s, y, [["Measure", "NHF before → after", "HF before → after"],
             ["Elastic: time (s)", "62 → 29", "63 → 27"],
             ["Elastic: collisions per trial", "5.7 → 3.1", "5.6 → 2.9"],
             ["Peg transfer: time (s)", "103 → 72", "99 → 63"],
             ["Peg transfer: collisions per trial", "7.0 → 7.8", "6.4 → 6.7"]], [4, 3, 3], 14, 360000)

for title, bullets, fig in (
        ("Learning curves over 10 repetitions",
         ["Level 5: fast early drop, then slower. Jumps in level 1 (rep 6) and level 3 (rep 7) come with a new shape or orientation."], "fig1_learning_curves.png"),
        ("Learning within the same orientation",
         ["A line joins only repetitions with the same orientation. Time falls in all five levels; collisions in levels 4 and 5; no HF/NHF difference in the slopes."], "fig4_learning_within_orientation.png"),
        ("What explains each measure?",
         ["Share of variance in training trials. Repetition under 2 % everywhere. 'Level' also contains time in the session."], "fig2_what_explains_each_metric.png"),
        ("Haptic vs no haptic",
         ["Standardised difference HF − NHF with 95 % interval. A range around 0 does not prove there is no effect."], "fig3_haptic_vs_nohaptic.png"),
        ("SCL across the session, same subjects",
         ["HF had feedback only in Training: a gap in Baseline2 or Test2 would be a carry-over, not a direct effect."], "fig5_scl_by_phase.png")):
    if os.path.isfile(LE + "/" + fig):
        s = new_slide("1 Main results", title)
        pictures(s, [LE + "/" + fig], text(s, 1300000, bullets, 13), 1)

fz = {(r["metric"], r["contrast"]): r for r in rows(LE + "/haptic_vs_nohaptic.csv")}
P5 = [r for r in rows(LE + "/scl_by_phase.csv") if "rest_NHF" in r]
if P5:
    s = new_slide("1 Main results", "SCL: does the group gap follow the feedback?")
    fb = {"Baseline1": "off / off", "Test1": "off / off", "Training": "off / ON", "Baseline2": "off / off", "Test2": "off / off", "Test3": "ON / off"}
    y = table(s, 1350000, [["Phase", "Feedback NHF / HF", "NHF (µS)", "HF (µS)", "HF − NHF", "p"]] +
              [[r["phase"], fb.get(r["phase"], ""), g3(r["rest_NHF"]), g3(r["rest_HF"]), g3(r["HF_minus_NHF"]), pv(r["p"])] for r in P5], [2, 2.4, 1.5, 1.5, 1.5, 1], 13, 320000)
    text(s, y + 100000, ["SCL minus each subject's own resting state; the same subjects in all six phases; rank-sum, uncorrected.",
                         "Groups practically identical at Baseline1 and Test1; HF about 0.8–1.1 µS higher from Training on, also without feedback (a possible carry-over).",
                         "Not significant in any phase (smallest p = .29), and the Test3 swap changed nothing: NHF +1.64, HF +1.60 µS from Training (p = .51)."], 13)

# ------------------------------------------------------------------ 2. per measure
METRICS = [
    ("duration_s", "Completion time", "Halves on the elastic task and drops on peg transfer in both groups. Test3 is a fixed 180 s."),
    ("n_collisions", "Collisions", "Fewer per trial on the elastic task. Test values are per minute: they rise partly because trials got shorter."),
    ("tssv", "TSSV", "Less vibration on the elastic task; follows the level in training; no consistent change Test1 to Test2."),
    ("tssf", "TSSF", "Less force on the elastic task; mostly determined by the level."),
    ("scl_mean", "SCL", "Rises over the session in both groups (drift with time)."),
    ("scr_freq", "SCR frequency", "Fewer responses at Baseline2 (clearer in NHF); more in Test3; no level trend."),
    ("scr_mean_amp_bc", "SCR amplitude", "No clear training change; larger in Test3."),
    ("pupil_mean_norm", "Pupil", "Smaller after training in almost everyone; also drops between the two rest periods, so likely time on task."),
    ("gaze_entropy_fixed", "Gaze entropy", "Follows the level (gaze spreads more for larger shapes); little training change."),
    ("fixation_rate", "Fixation rate", "HF higher than NHF already at Test1, before any feedback (p = .011): a difference between the groups, not an effect of feedback."),
    ("fixation_mean_dur", "Fixation duration", "Small and inconsistent changes."),
    ("saccade_count", "Saccade count", "Follows trial length."),
    ("saccade_rate", "Saccade rate", "No consistent training change; highest at level 4."),
]
CELLS = [("B1", "Baseline1"), ("B2", "Baseline2"), ("T1", "Test1"), ("T2", "Test2"), ("T3", "Test3")] + [("L%d" % i, "Level %d" % i) for i in range(1, 6)]
for m, name, reading in METRICS:
    sec = "2 Results per measure"
    s = new_slide(sec, name + ": numbers")
    y = text(s, 1250000, [reading], 13)
    data = [["Phase", "NHF mean ± SD (n)", "HF mean ± SD (n)"]]
    for c, lab in CELLS:
        row = [lab]
        for g in ("NHF", "HF"):
            r = S.get((m, g, c))
            row.append("%s ± %s (%s)" % (g3(r["mean"]), g3(r["sd"]), g3(r["n"])) if r else "–")
        data.append(row)
    y = table(s, y, data, [2, 4, 4], 10, 215000)
    data = [["Change", "NHF: up / down (n), p", "HF: up / down (n), p"]]
    for c in ("B2-B1", "T2-T1", "T3-T2", "L5-L1"):
        row = [c]
        for g in ("NHF", "HF"):
            r = S.get((m, g, c))
            row.append("%s / %s (%s), p %s" % (g3(r["n_up"]), g3(r["n_down"]), g3(r["n"]), pv(r["p_signrank"])) if r else "–")
        data.append(row)
    table(s, y, data, [2, 4, 4], 10, 215000)
    note = "Subject means; signed-rank within group, uncorrected." + (" log units." if m in ("tssv", "tssf") else "")
    if m in ("n_collisions", "tssv", "tssf"):
        note += " Test phases per minute; baselines and levels per trial."
    text(s, 6450000, [note], 10, h=300000)

    s = new_slide(sec, name + ": baselines and tests")
    pictures(s, ["%s_baseline.png" % m, "%s_test.png" % m], 1350000, 2)
    s = new_slide(sec, name + ": training levels 1–5")
    pictures(s, ["%s_training_L%d.png" % (m, i) for i in range(1, 6)], 1300000, 3)
    s = new_slide(sec, name + ": per subject")
    y = text(s, 1250000, ["P1 level means, P2 last 3 minus first 3 repetitions, P3 tests, P4 Baseline2 minus Baseline1. Dots = subjects."], 11)
    pictures(s, ["%s_%s.png" % (m, p) for p in ("P1_level_mean", "P2_level_delta_last3_first3", "P3_test_pre_post", "P4_baseline_delta")], y, 2)

for title, names, note, cols in (
        ("TSSV: every subject in six phases", ["tssv_all_subjects_6phases.png", "tssv_change_consistency.png"], "Right: how many subjects go up or down for each change.", 2),
        ("SCL and SCR inside the trial (level 4)", ["overview_L4.png"], "Dashed = SCL, solid = SCR; thin = subject, bold = mean; grey = first 5 s (left out).", 1)):
    s = new_slide("2 Results per measure", title)
    pictures(s, names, text(s, 1300000, [note], 12), cols)

# ------------------------------------------------------------------ 3. collisions
CTL = R + "/claude_wood_control/"
CC = rows(CTL + "fixed_control.csv")
PEND_CTL = "Run claude_wood_collision_control (control = 7 s before the start of the same trial), then rebuild."
s = new_slide("3 Around collisions", "Collisions vs the 7 s before the task")
y = text(s, 1250000, ["Control: the 7 s before the start event of the same trial (example image on screen, countdown audio in the last 5 s). Baseline and training trials; tests use random quiet moments (next slide). Counts are on each panel.",
                      ] if CC else [PEND_CTL], 12)
pictures(s, [CTL + "fixed_control_training.png"] if CC else [], y, 1) if CC else None
if CC:
    # one slide per test: the three rows of the tests figure are cut apart so that they can be read
    full = Image.open(CTL + "fixed_control_tests.png")
    W, H = full.size
    top = int(H * 0.045)
    for q, name in enumerate(("Test1", "Test2", "Test3")):
        part = os.path.join(tempfile.gettempdir(), "claude_wood_%s.png" % name)
        full.crop((0, top + q * (H - top) // 3, W, top + (q + 1) * (H - top) // 3)).save(part)
        s = new_slide("3 Around collisions", name + ": collisions vs random quiet moments")
        pictures(s, [part], text(s, 1250000, ["Solid = collisions, dotted = one random moment without collisions per collision, same trial. Blue = NHF, purple = HF.",
                                              "Do not compare sizes with the training figure: the control is different."], 12), 1)
# baseline / training and per-level figures with the new control (written by the latest version of claude_wood_collision_control)
for tag, name in (("saccade", "Saccade rate"), ("pupil", "Pupil"), ("scl", "SCL"), ("scr", "SCR")):
    for kind, title in (("phases", "Baseline1, Training, Baseline2"), ("levels", "training levels")):
        f = CTL + "fixed_control_%s_%s.png" % (kind, tag)
        if os.path.isfile(f):
            s = new_slide("3 Around collisions", name + ": " + title)
            pictures(s, [f], text(s, 1300000, ["Solid = collisions, dotted = 7 s before the start of the same trials. Blue = NHF, purple = HF. " + ("Tests: statistics section, E." if kind == "phases" else "Description only, no tests per level.")], 12), 1)

BT = rows(CTL + "by_type.csv")
if BT:
    s = new_slide("3 Around collisions", "Response by kind of collision (training)")
    pictures(s, [CTL + "by_type_timecourse.png"], text(s, 1250000, ["Change from the reference window; HF and NHF pooled. The four kinds are described on the 'Four kinds of collision' slide."], 12), 1)
    s = new_slide("3 Around collisions", "Response by kind: one dot per subject")
    pictures(s, [CTL + "by_type_subjects.png"], text(s, 1250000, ["Collision minus control, per subject and kind (at least 2 collisions)."], 12), 1)
    table_pages("3 Around collisions", "Response by kind: tests", ["Each kind against 0, signed-rank; FDR over the 16 tests. SCL: the control drifts, do not read it as a response."],
                [["Signal", "Kind", "Subjects", "Collisions", "Median", "p", "p (FDR)"]] +
                [[r["signal"], r["kind"], r["n_subjects"], r["n_collisions"], g3(r["median_response"]), pv(r["p_vs_0"]), pv(r["p_fdr"])] for r in BT],
                [2, 2.4, 1, 1.2, 1.2, 0.8, 0.9], per=8, size=11)
    s = new_slide("3 Around collisions", "Response by kind: what it shows")
    text(s, 1300000, [
        ("SCR:", "mainly after strong collisions. Strong is larger than weak (p = .006, 38 subjects) and than high frequency (p = .005, 36)."),
        ("Saccade rate:", "a jump after strong, weak and high-frequency collisions, largest after strong. The difference is borderline (strong vs weak p = .044, vs high frequency p = .061)."),
        ("Pupil:", "no response detected for any kind; the bump in the curves is largest for strong collisions."),
        ("Slow kind:", "few collisions and not yet checked on video."),
        ("Caution:", "the strong-versus-other comparisons were added after seeing the results, uncorrected. 'Strong' has the highest peak g, so this may be an effect of strength more than of a distinct kind."),
    ], 14)

s = new_slide("3 Around collisions", "Four kinds of collision (accelerometer)")
y = text(s, 1250000, ["8460 collisions; 19 trials left out (accelerometer exclusions), 173 without NIDAQ signal. PCA then k-means, k = 4 (silhouette 0.38: moderate structure)."], 12)
y = table(s, y, [["Cluster", "Share", "Peak (g)", "Peak frequency", "Rise / half-decay"],
                 ["1 strong, long decay", "31 %", "0.55", "135 Hz", "5.7 / 15.3 ms"], ["2 weak", "40 %", "0.27", "138 Hz", "8.3 / 9.3 ms"],
                 ["3 slow", "9 %", "0.35", "6 Hz", "34 / 10 ms"], ["4 high frequency", "20 %", "0.40", "182 Hz", "5.7 / 8.2 ms"]], [3, 1, 1, 2, 2], 11)
pictures(s, [CS + "/extra_tests/S_pca_clusters.png", CS + "/extra_tests/S_mean_spectra.png"], y, 2)

# ------------------------------------------------------------------ 4. statistics
SEC = "4 Statistics"
table_pages(SEC, "Overview: what was tested", [], [
    ["Question", "Method", "Subjects", "Correction", "Script"],
    ["A. Did a measure change between two phases, per group?", "Wilcoxon signed-rank on subject means", "up to 23–24 per group", "none", "claude_metric_summary_numbers"],
    ["B. Same, plus HF vs NHF at pre, post and on the change", "paired t / Welch t, with Wilcoxon", "16–24 per group", "FDR per comparison type", "claude_wood_stats_clean"],
    ["C. Does haptic feedback change the before/after difference?", "mixed models", "see table", "see slide", "claude_wood_stats_clean"],
    ["D. Does it change training (level, repetition)?", "mixed models", "see table", "FDR", "claude_wood_stats_clean"],
    ["E. Is there a response to a single collision?", "collision − control, signed-rank", "7–23 per group", "none", "claude_wood_collision_control"],
    ["F. Group differences in that response, Test3 swap, pupil, SCL slope, speed", "rank-sum, mixed model, Spearman", "12–23 per group", "none", "claude_wood_extra_tests"],
    ["G. Plateau, variance shares, HF vs NHF overview", "slopes, sums of squares, Cohen's d", "47", "none", "claude_wood_learning_story"],
    ["H. Do collisions differ physically?", "spectral features, PCA, k-means, rank-sum", "accelerometer subjects", "none", "claude_wood_collision_spectra"],
    ["I. Collision responses in Test3", "permutation, mixed models, Bayes factors", "see table", "FDR", "claude_wood_stats_clean"],
], [5, 3.2, 2, 1.6, 3], size=11)

s = new_slide(SEC, "How to read the tests")
text(s, 1350000, [
    ("Unit:", "the participant. Trials are averaged per participant first, except in the mixed models, which keep trials and add a random effect per participant."),
    ("Why signed-rank / rank-sum:", "small groups and skewed measures; no assumption of a normal distribution."),
    ("Paired vs independent:", "before/after uses the same people (paired); HF vs NHF compares different people (independent)."),
    ("Why compare the change between groups:", "it removes differences that existed before training. 'Significant in one group but not the other' is not a group difference."),
    ("FDR:", "Benjamini–Hochberg correction for testing many measures at once. Where it says 'none', expect about 1 in 20 tests below .05 by chance."),
    ("Not significant:", "means not detected. With 23 per group, 80 % power needs a difference of about 0.8 standard deviations."),
    ("Same data everywhere:", "all tests use the exclusions of the Exclusions slide and the same feature choices as the figures (skin without the first 5 s, gaze without interpolation)."),
], 13)

OUT_NAMES = ["duration_s", "n_collisions", "tssv_log", "tssf_log", "scl_mean_bc", "scr_freq", "scr_mean_amp_bc", "pupil_mean_norm",
             "gaze_entropy", "saccade_rate", "fixation_rate", "fixation_mean_dur"]
if not L1:
    text(new_slide(SEC, "B. Before/after and group comparisons"), 1350000, [PENDING], 14)
for fam, title in (("base", "B. Elastic task"), ("peg", "B. Peg transfer")) if L1 else ():
    for blocks, sub, intro, heads in (
            (("within_N", "within_H"), "within group", "Paired test of after minus before. Difference = mean change.", ("NHF", "HF")),
            (("between_at_pre", "between_at_post"), "HF vs NHF, each phase", "Welch t-test. Difference = HF − NHF.", ("Before", "After")),
            (("between_on_delta",), "HF vs NHF on change", "Welch t-test on (after − before). Difference = HF − NHF. This is the haptic question.", ("Change",))):
        head = ["Measure"]
        for h in heads:
            head += ["%s: n" % h, "diff", "p", "p FDR", "p Wilcoxon"]
        data = [head]
        for o in OUT_NAMES:
            row = [o]
            for b in blocks:
                r = L1.get((fam, b, o))
                if r:
                    n = r["n1"] if b.startswith("within") else "%s/%s" % (r["n1"], r["n2"])
                    row += [n, g3(r["diff"]), pv(r["p"]), pv(r["fdr"]), pv(r["pw"])]
                else:
                    row += ["–"] * 5
            data.append(row)
        extra = " n = NHF/HF." if not blocks[0].startswith("within") else ""
        table_pages(SEC, "%s: %s" % (title, sub), [("Baseline1 → Baseline2. " if fam == "base" else "Test1 → Test2. ") + intro + extra], data, [2.6] + [1] * (len(head) - 1), size=10)

s = new_slide(SEC, "C. Mixed models for the before/after change")
y = text(s, 1250000, [
    ("Why:", "uses all trials and tests the group × phase interaction: does HF change differently from NHF?"),
    ("Elastic:", "measure ~ phase × haptic + level + (1 + phase | subject).   Peg: measure ~ phase × haptic + (1 | subject). Collisions: Poisson."),
    ("Values:", "p of phase × haptic from the 'robust' version (own change per subject, Satterthwaite degrees of freedom), uncorrected."),
], 12)
data = [["Measure", "Elastic task p", "Peg transfer p"]]
for o in dict.fromkeys(k[1] for k in TRANSFER):
    data.append([o, pv(TRANSFER.get(("elastic", o))), pv(TRANSFER.get(("peg", o)))])
if TRANSFER:
    table(s, y, data, [4, 2, 2], 10, 215000)
else:
    text(s, y, [PENDING], 14)

TR = rows(CL + "robust__training.csv")
s = new_slide(SEC, "D. Mixed models for the training phase")
text(s, 1350000, [
    ("Why:", "does the group change how measures develop over levels and repetitions?"),
    ("Model:", "measure ~ haptic × level + haptic × repetition + (1 + repetition | subject) + (1 | subject:level). Collisions: Poisson."),
    ("Results:", "haptic terms on the next slides." if TR else PENDING),
], 14)
if TR:
    s = new_slide(SEC, "D. Training models: what stands out")
    text(s, 1350000, [
        "4 of 60 haptic terms below .05: SCL at levels 4 and 5, SCR frequency at levels 3 and 5 (HF higher). None survives correction (smallest FDR .082).",
        "Three-way term (haptic × level × repetition) for SCR amplitude: p = .008, and .005 without s41H.",
        "Caution: this outcome was chosen for the three-way test because an earlier analysis found it significant, so treat it as exploratory.",
    ], 14)
    table_pages(SEC, "D. Training models: haptic terms", ["p and FDR of the robust model."],
                [["Measure", "Term", "Observations", "Estimate", "p", "p FDR"]] +
                [[r["outcome"], r["term"], r["n_obs"], g3(r["beta_robust"]), pv(r["p_robust"]), pv(r["p_fdr_robust"])] for r in TR],
                [3, 3, 2, 2, 1, 1], per=18, size=10)

if CC:
    data = [["Signal", "Phase", "Group", "Subjects", "Trials", "Collisions", "Before", "p", "After", "p"]]
    for r in CC:
        if not r["condition"].startswith("Test"):
            data.append([r["signal"], r["condition"], r["group"], r["n_subjects"], r["n_trials"], r["n_collisions"], g3(r["median_before"]), pv(r["p_before"]), g3(r["median_after"]), pv(r["p_after"])])
    table_pages(SEC, "E. Response to a single collision", [
        "Baseline1, Training, Baseline2. Control = 7 s before the start of the same trial. Per subject: collision − control; signed-rank; uncorrected.",
        "'Before' = change just before the collision minus the same change in the control window; about 0 if the control is fair."], data, [2, 1.3, 1, 1, 1, 1, 1.4, 0.8, 1.4, 0.8], per=8, size=11)
    data = [["Signal", "Test", "Group", "Subjects", "Trials", "Collisions", "Before", "p", "After", "p"]]
    for r in CC:
        if r["condition"].startswith("Test"):
            data.append([r["signal"], r["condition"], r["group"], r["n_subjects"], r["n_trials"], r["n_collisions"], g3(r["median_before"]), pv(r["p_before"]), g3(r["median_after"]), pv(r["p_after"])])
    table_pages(SEC, "E. Response to a single collision, tests", [
        "Control = random quiet moments of the same trial. Per subject: collision − control; signed-rank; uncorrected."], data, [2, 1, 1, 1, 1, 1, 1.4, 0.8, 1.4, 0.8], per=8, size=11)
    s = new_slide(SEC, "E. What the collision results mean")
    text(s, 1300000, [
        "SCR (training): a clear peak about 3 s after the collision in both groups. The control was rising, so it does not create this peak. p = .048 NHF, .018 HF.",
        "Saccade rate (training): a visible jump at the collision in both groups (p = .009 NHF, .001 HF). Part of the measured size comes from the control falling slightly.",
        "SCL (training, NHF p = .019): NOT a response. The collision curve is flat; the difference exists because SCL was falling in the 7 s before the task.",
        "Pupil: nothing detected. A small bump is visible about 1 s after the collision, but the control pupil was also rising just before the start.",
        "After correction for the 48 'after' tests only saccade rate in HF training remains (q = .049). Within the 8 training tests: saccade rate (both), SCL NHF, SCR HF.",
        "Tests: nothing survives correction; few collisions (SCL/SCR: 7–14 subjects, 20–54 collisions per group).",
        "HF vs NHF: no difference after correction (one uncorrected p = .023, pupil in Baseline2).",
        "Limit: the pre-task window is not rest (example image, countdown). Collision and control curves sit at different levels; only their changes are compared."], 14)
else:
    text(new_slide(SEC, "E. Response to a single collision"), 1350000, [PEND_CTL], 14)

E = CS + "/extra_tests/"
table_pages(SEC, "F1. Group difference in collision response",
            ["Training. Why: 'significant in one group only' is not a difference. Rank-sum of (collision − control), HF vs NHF."],
            [["Signal", "n NHF", "median NHF", "n HF", "median HF", "p"]] +
            [[r["signal"], r["n_NHF"], g3(r["median_NHF"]), r["n_HF"], g3(r["median_HF"]), pv(r["p_NHF_vs_HF"])]
             for r in rows(CTL + "fixed_control_group.csv") if r["condition"] == "Training"])
table_pages(SEC, "F2. Test3 swap of the feedback",
            ["Why: in Test3 the feedback is swapped, so a response caused by feedback should move in opposite directions. Change = Test3 − Training; rank-sum NHF vs HF. (Random quiet moments as control in both phases, from the earlier analysis.)"],
            [["Signal", "n NHF", "change NHF", "n HF", "change HF", "p"]] +
            [[r["signal"], r["n_NHF"], g3(r["median_change_NHF"]), r["n_HF"], g3(r["median_change_HF"]), pv(r["p_ranksum_change_NHF_vs_HF"])] for r in rows(E + "B_swap_test_group_difference_of_change.csv")])
s = new_slide(SEC, "F3. Pupil drop, SCL slope, speed and collisions")
text(s, 1350000, [
    ("Pupil: learning or time?", "Raw pupil, rest 2 − rest 1: −0.13 mm NHF (n = 22, p = .0045), −0.17 mm HF (n = 20, p = .002). Not related to how much faster people got (rho = 0.08, p = .61, n = 41). Fits time on task."),
    ("SCL slope over levels:", "0.22 µS per level NHF (n = 23), 0.34 HF (n = 21); HF vs NHF p = .30."),
    ("Speed vs accuracy:", "within each person, slower trials had MORE collisions (median rho 0.44 NHF, 0.52 HF; no one negative), so no sign that speed was bought with collisions."),
    ("Method:", "signed-rank, rank-sum and Spearman correlation per subject; uncorrected."),
], 14)

V = rows(LE + "/variance_shares.csv")
if V:
    keys = [k for k in V[0] if k not in ("metric", "kind")]
    table_pages(SEC, "G1. Share of variance (%)",
                ["Training trials. Why: to compare how much task, practice, group and the person matter. Sums of squares added in the order of the columns."],
                [["Measure"] + keys] + [[r["metric"]] + ["%.1f" % float(r[k]) for k in keys] for r in V], per=14)
table_pages(SEC, "G2. HF vs NHF overview (all comparisons)",
            ["Cohen's d (HF − NHF) with 95 % interval; rank-sum p, uncorrected."],
            [["Measure", "Comparison", "n NHF", "n HF", "d", "95 % interval", "p"]] +
            [[r["metric"], r["contrast"], r["n_NHF"], r["n_HF"], g3(r["d_HF_minus_NHF"]), "%s to %s" % (g3(r["CI95_low"]), g3(r["CI95_high"])), pv(r["p_ranksum"])] for r in fz.values()],
            [3, 3, 1, 1, 1, 2, 1], per=18, size=10)
table_pages(SEC, "G3. Plateau slopes, groups pooled",
            ["Why: a plateau = improving early and flat late. % per repetition; 'flat' = an improvement of 2 % or more is excluded. All levels mix orientations: see G4."],
            [["Measure", "Level", "Slope reps 1–10", "State", "Slope reps 6–10", "State"]] +
            [[r["metric"], r["level"], g3(r["slope_1_to_10"]), r["state_1_to_10"], g3(r["slope_6_to_10"]), r["state_6_to_10"]] for r in rows(LE + "/plateau_summary.csv") if r["group"] == "all"],
            per=10, size=10)
table_pages(SEC, "B. Training levels", ["Each subject: one mean per level. Why: does difficulty change the measure, and differently by group?"], [
    ["Comparison", "Test", "Result"],
    ["Do the levels differ? (groups pooled)", "Friedman", "10 of 12 measures, FDR < .05"],
    ["HF vs NHF at each level", "Welch t, 60 tests", "4 below .05 (fixation rate, levels 1–4); none after correction over all tests"],
    ["HF vs NHF on the change from level 1", "Welch t, 48 tests", "1 below .05 (SCR frequency, level 5); none after correction"],
], [4, 2.5, 6], size=12)
B = rows(LE + "/orientation_slopes.csv")
if B:
    table_pages(SEC, "G4. Learning within one orientation",
                ["One slope per subject and level, with a separate starting value for each orientation; % per repetition; signed-rank against 0. p uncorrected; 8 of 20 slopes pass FDR, including time in all five levels."],
                [["Measure", "Level", "n", "Slope", "95 % interval", "p vs 0", "p HF vs NHF"]] +
                [[r["metric"], r["level"], r["n"], g3(r["slope_pct_per_rep"]), "%s to %s" % (g3(r["CI95_low"]), g3(r["CI95_high"])), pv(r["p_vs_0"]), pv(r["p_NHF_vs_HF"])] for r in B],
                per=10, size=11)
    table_pages(SEC, "G4. Identical shape, same pegs", ["Level 4: second showing minus first (log units for TSSV, TSSF)."],
                [["Measure", "Reps", "n", "Mean change", "Lower / higher", "p vs 0", "p HF vs NHF"]] +
                [[r["metric"], "%s → %s" % (r["first_rep"], r["second_rep"]), r["n"], g3(r["mean_change"]), "%s / %s" % (r["n_lower"], r["n_higher"]), pv(r["p_vs_0"]), pv(r["p_NHF_vs_HF"])]
                 for r in rows(LE + "/orientation_identical.csv")], per=10, size=11)

s = new_slide(SEC, "H and I. Collision physics; Test3 collision analysis")
text(s, 1350000, [
    ("H, why:", "are there different kinds of collision, and do the groups hit differently? 13 features per collision from the accelerometer."),
    ("H, result:", "no HF/NHF difference in any feature, in Training or in the Test3 change (smallest p = .08, rise time). Cluster shares similar in both groups."),
    ("I, why:", "in Test3: are collisions followed by skin, pupil and gaze responses above chance, and does that differ by group? Plan written before the results (claude_test3_collision_plan.md)."),
    ("I, status:", "table on the next slide." if os.path.isfile(CL + "test3__results_primary.csv") else PENDING),
    ("I, result:", "in Test3, collisions are followed by more saccades and wider gaze spread (FDR ≤ .002); pupil p = .023 (not after correction); no skin response above chance; no group difference."),
    ("I, caution:", "group and feedback condition are fully confounded in Test3."),
], 14)

I = rows(CL + "test3__results_primary.csv")
if I:
    table_pages(SEC, "I. Test3 collision responses", ["Primary tests are FDR corrected."],
                [["Q", "Test", "n", "Estimate", "p", "p FDR"]] +
                [[r["question"], r["test"], r["n"], g3(r["estimate"]), pv(r["p"]), pv(r["p_fdr"])] for r in I],
                [1.2, 7, 0.8, 1.2, 0.8, 0.8], per=16, size=10)

# ------------------------------------------------------------------ 5. open
s = new_slide("5 Open points", "Not done, and limits")
text(s, 1350000, [
    ("Not run (files missing):", "SURG-TLX, closing survey, demographics / mediation, exploratory angles; Claude_test3_analysis stopped at the closing survey."),
    ("Not run on purpose:", "claude_wood_test_feedback_hypothesis (same contrast and data as F2)."),
    ("No untrained control group:", "improvement cannot be fully separated from getting used to the system."),
    ("Repetition order:", "orientation and position are the same for everybody, so they are mixed with practice."),
    ("Test3:", "later in the session, fixed duration, and feedback condition = group."),
], 14)

out = R + "/VIRTUES_synced_atlas.pptx"
prs.save(out)
print("saved", out, len(prs.slides), "slides;", "layer-1 rows:", len(L1), "transfer p:", len(TRANSFER), "clean training rows:", len(TR))
