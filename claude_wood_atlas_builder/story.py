#!/usr/bin/env python3
"""
story.py  -  short, synced-data-only slide deck: "learning happened; no consistent haptic effect; physiology follows the person".
Needs python-pptx and Pillow.  Reads only figures already made in Analysis_synced; writes Analysis_synced/VIRTUES_synced_story.pptx.
The numbers in the slide text are TYPED IN from the MATLAB outputs of 7-8 Dec 2026 (claude_wood_learning_story, Claude_run_layer1,
Claude_robust_lmms, claude_collision_response, claude_wood_collision_spectra). They do not update by themselves after a rerun.
"""
import os
from PIL import Image
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor

R = os.path.expanduser("~/Desktop/Virtues_Data/Analysis_synced")
LEARN, OUT = R + "/claude_wood_learning", R + "/VIRTUES_synced_story.pptx"
P = Presentation()
P.slide_width, P.slide_height = Inches(13.333), Inches(7.5)
GREY = RGBColor(0x55, 0x55, 0x55)


def text(s, x, y, w, h, lines, size, color=None, bold=False):
    tf = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h)).text_frame
    tf.word_wrap = True
    for i, line in enumerate(lines):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.text, p.font.size, p.font.bold, p.space_after = line, Pt(size), bold, Pt(6)
        if color is not None:
            p.font.color.rgb = color


def picture(s, path, x, y, w, h):
    if not os.path.isfile(path):
        text(s, x, y, w, 0.5, ["figure missing: " + path], 12, GREY)
        return
    iw, ih = Image.open(path).size
    k = min(w / iw, h / ih)
    s.shapes.add_picture(path, Inches(x + (w - iw * k) / 2), Inches(y + (h - ih * k) / 2), Inches(iw * k), Inches(ih * k))


def slide(title, bullets=(), pics=(), table=None, cols=0):
    s = P.slides.add_slide(P.slide_layouts[6])
    text(s, 0.4, 0.2, 12.5, 0.8, [title], 26, bold=True)
    top = 1.05
    if bullets:
        h = 0.42 * len(bullets) + 0.15
        text(s, 0.4, top, 12.5, h, list(bullets), 15, GREY)
        top += h
    if table:
        rows, cols = len(table), len(table[0])
        t = s.shapes.add_table(rows, cols, Inches(0.4), Inches(top + 0.1), Inches(12.5), Inches(0.4 * rows)).table
        for i, row in enumerate(table):
            for j, v in enumerate(row):
                t.cell(i, j).text = v
                t.cell(i, j).text_frame.paragraphs[0].font.size = Pt(14)
    if pics:
        nc = cols or len(pics)                      # cols = pictures per row (0 = all in one row)
        nr = (len(pics) + nc - 1) // nc
        w, h = 12.7 / nc, (7.35 - top) / nr
        for i, p in enumerate(pics):
            n_row = min(nc, len(pics) - (i // nc) * nc)  # centre a last row that is not full
            picture(s, p, 0.3 + (nc - n_row) * w / 2 + (i % nc) * w, top + (i // nc) * h, w - 0.1, h - 0.05)


def phase(metric, which):
    return "%s/Claude_outputs/phase_plots/%s/%s_%s.png" % (R, metric, metric, which)


slide("VIRTUES: what happened during training (synchronised data)",
      ["Participants got much faster, and on the elastic task also made fewer collisions and applied less vibration and force.",
       "No consistent difference between haptic (HF) and no-haptic (NHF) feedback.",
       "Behaviour depends mostly on the task level; skin and pupil signals depend mostly on the person.",
       "No learning plateau: within the same shape orientation, time was still falling."])
slide("Before and after training",
      ["Elastic task: Baseline1 to Baseline2. Peg transfer: Test1 to Test2."],
      table=[["Mean value", "NHF before > after", "HF before > after"],
             ["Elastic task, time (s)", "62 > 29", "63 > 27"],
             ["Elastic task, collisions per trial", "5.7 > 3.1", "5.6 > 2.9"],
             ["Peg transfer, time (s)", "103 > 72", "99 > 63"],
             ["Peg transfer, collisions per trial", "7.0 > 7.8", "6.4 > 6.7"]])
slide("Elastic task: before and after",
      ["Time, collisions and TSSV improved in both groups (signed-rank, p up to .001, s16N excluded)."],
      [phase(m, "baseline") for m in ("duration_s", "n_collisions", "tssv")], cols=2)
slide("Peg transfer: faster, not cleaner",
      ["Time improved; collisions per trial did not go down.",
       "These plots show collisions and TSSV PER MINUTE, which can rise just because trials got shorter. Test3 lasts a fixed 3 min."],
      [phase(m, "test") for m in ("duration_s", "n_collisions", "tssv")], cols=2)
slide("Learning curves over 10 repetitions",
      ["Level 5: fast early drop, then slower. Levels 2 and 4: still falling late. No common plateau repetition.",
       "Every level mixes shape orientations; jumps such as level 1 rep 6 and level 3 rep 7 come with a new one."],
      [LEARN + "/fig1_learning_curves.png"])
if os.path.isfile(LEARN + "/fig4_learning_within_orientation.png"):
    slide("Learning within the same orientation",
          ["Time falls in all five levels, collisions in levels 4 and 5. Same pentagon on the same pegs, shown again: about 5-6 s faster."],
          [LEARN + "/fig4_learning_within_orientation.png"])
slide("What explains each metric?",
      ["Repetition explains under 2 % everywhere. Person-to-person differences dominate skin and pupil.",
       "If levels were done in a fixed order, 'level' also contains time in the session."],
      [LEARN + "/fig2_what_explains_each_metric.png"])
slide("Haptic vs no haptic",
      ["2 of 54 comparisons below p = .05 (both fixation rate), about 3 expected by chance.",
       "About 23 per group: only large effects (d near 0.8) would be found reliably. 'Not detected' is not 'absent'."],
      [LEARN + "/fig3_haptic_vs_nohaptic.png"])
slide("Mixed models: no haptic effect on the before/after change",
      ["Group x before/after term, 12 measures on each of the two tasks: smallest p = .17.",
       "During training, 4 of 60 haptic terms are below .05 (SCL and SCR frequency, higher in HF); none survives correction."])
if os.path.isfile(R + "/claude_wood_control/fixed_control_training.png"):
    slide("Response to single collisions (training)",
          ["Compared with the 7 s before the start of the same trial. After a collision: more saccades and a skin response (SCR), alike in HF and NHF.",
           "The SCL difference comes from the control drifting down, not from the collision. Pupil: nothing detected."],
          [R + "/claude_wood_control/fixed_control_training.png"])
if os.path.isfile(LEARN + "/fig5_scl_by_phase.png"):
    slide("SCL across the session, same subjects",
          ["SCL minus own resting state. HF feedback only in Training, NHF only in Test3.",
           "Groups identical before training, HF about 1 uS higher afterwards (not significant); the swap in Test3 changed nothing."],
          [LEARN + "/fig5_scl_by_phase.png"])
slide("Kinds of collision (accelerometer on the tool)",
      ["Four clusters: strong with long decay 31 %, weak 40 %, slow 9 %, high-frequency 20 %.",
       "Shares are similar in both groups. The slow cluster still needs checking against the video."],
      [R + "/claude_wood_csv/extra_tests/" + n for n in ("S_pca_clusters.png", "S_mean_spectra.png")])
slide("Limits and open points",
      ["No untrained control group: improvement cannot be fully separated from familiarity with the system.",
       "Shape orientation and position change with the repetition in the same order for everybody, so they are mixed with practice.",
       "Not yet rerun (files missing): SURG-TLX, closing survey, demographics.",
       "Group and feedback condition are the same thing in Test3."])
P.save(OUT)
print("saved", OUT, len(P.slides), "slides")
