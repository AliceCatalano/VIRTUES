#!/usr/bin/env python3
"""
claude_wood_final_deck_figures.py   (new file, nothing old is edited; it only DRAWS figures from results that already exist)

WHAT IT MAKES  (all in ~/Desktop/Virtues_Data/Analysis_synced/claude_wood_final/, all with the colours of slide 4 of the final deck)
  fig_collision_phases.png   saccade rate, pupil, SCR around collisions, one column per elastic phase:
                             before training (Baseline1) | during training (Training) | after training (Baseline2)
                             NHF blue, HF purple; SOLID = around collisions, DOTTED = the matching control (7 s before the trial start).
  fig_pupil_rest.png         raw pupil at the first and the second 3-minute rest, one thin line per person, bold line = group MEDIAN
                             (the text of the slide quotes medians: -0.13 mm NHF, -0.17 mm HF); from C_pupil_drop_vs_improvement.csv

WHERE THE NUMBERS COME FROM
  fig_collision_phases : fixed_control_traces.mat, written by claude_wood_collision_control.m. It holds, for every collision, the trace around
      the collision (Tc) and around its control (Tk), on the time axis tau, plus the list "rows" (subject, HF, phase, level, ... one line per trace).
  I redo exactly the grouping of the MATLAB script: per subject the mean over his/her collisions of that phase (a subject needs at least MINEV = 2),
  then the mean (and standard error, shaded) over subjects of the group.
  ONE THING IS DIFFERENT FROM THE MATLAB FIGURES: every curve is shown as the CHANGE FROM ITS OWN REFERENCE WINDOW (the same windows the statistics use:
  saccade and pupil seconds -4..-2, SCR seconds -2..-1), so that curves of different phases start from zero and their jumps can be compared.
  The collision curve and the control curve are each referred to their own window, so only the shape (the rise after time zero) is compared.
  SCL is NOT drawn: it is a slow signal, the apparent "response" in it came from the control drifting.

RUN:  python3 claude_wood_final_deck_figures.py
"""
import os, csv
import numpy as np
import scipy.io as sio
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.expanduser("~/Desktop/Virtues_Data/Analysis_synced")
OUT = os.path.join(ROOT, "claude_wood_final")
os.makedirs(OUT, exist_ok=True)

# colours of slide 4 (NHF blue, HF purple; light = before training, solid = after)
NHF, HF = "#2a63be", "#8e3fa0"
NHF_LIGHT, HF_LIGHT = "#a9c1ea", "#d9bfe2"
INK, GRID = "#14213d", "#e4e4ea"
plt.rcParams.update({"font.size": 12, "axes.edgecolor": "#9a9aa8", "axes.labelcolor": INK, "xtick.color": INK, "ytick.color": INK,
                     "axes.spines.top": False, "axes.spines.right": False, "font.family": "DejaVu Sans"})

# ---------------------------------------------------------------- 1. collisions: before / during / after training
M = sio.loadmat(os.path.join(ROOT, "claude_wood_control", "fixed_control_traces.mat"), squeeze_me=True)
vn = [str(v) for v in M["vn"]]
MINEV = int(M["MINEV"])
tags, names, taus, refs, rows, Tc, Tk = (M[k] for k in ("tag", "name", "tau", "ref", "rows", "Tc", "Tk"))
use = [0, 1, 3]                                        # saccade, pupil, SCR (index 2 = SCL, not drawn)
units = {0: "saccade rate", 1: "pupil (mm)", 3: "SCR (uS)"}      # all drawn as change from the reference window
phases = ["Baseline1", "Training", "Baseline2"]
heads = ["Before training (Baseline1)", "During training (Training)", "After training (Baseline2)"]
fig, axs = plt.subplots(3, 3, figsize=(14, 8.0), sharex="row", sharey="row")
for r, k in enumerate(use):
    X = np.array(rows[k], dtype=object)
    subj = X[:, vn.index("subject")].astype(str)
    hf = X[:, vn.index("HF")].astype(float)
    ph = X[:, vn.index("phase")].astype(str)
    tau = np.asarray(taus[k], float)
    lo, hi = np.asarray(refs[k], float)
    inref = (tau >= lo) & (tau <= hi)
    A_all, B_all = np.asarray(Tc[k], float), np.asarray(Tk[k], float)
    for c, p in enumerate(phases):
        ax = axs[r, c]
        txt = []
        for g, (col, lab) in enumerate([(NHF, "NHF"), (HF, "HF")]):
            sel = (ph == p) & (hf == g)
            SA, SB = [], []
            for s in np.unique(subj[sel]):
                m = sel & (subj == s)
                if m.sum() < MINEV:
                    continue
                a = np.nanmean(A_all[m], axis=0)
                b = np.nanmean(B_all[m], axis=0)
                SA.append(a - np.nanmean(a[inref]))        # each curve minus its own reference window
                SB.append(b - np.nanmean(b[inref]))
            SA, SB = np.array(SA), np.array(SB)
            if len(SA) == 0:
                continue
            mean = np.nanmean(SA, axis=0)
            se = np.nanstd(SA, axis=0, ddof=1) / np.sqrt(np.sum(np.isfinite(SA), axis=0))
            ax.fill_between(tau, mean - se, mean + se, color=col, alpha=0.15, lw=0)
            ax.plot(tau, mean, "-", color=col, lw=2.4)
            ax.plot(tau, np.nanmean(SB, axis=0), ":", color=col, lw=2.0)
            txt.append("%s: %d people, %d collisions" % (lab, len(SA), sum(((subj == s) & sel).sum() for s in np.unique(subj[sel]) if ((subj == s) & sel).sum() >= MINEV)))
        ax.axvline(0, color="#555555", lw=0.8)
        ax.axhline(0, color=GRID, lw=0.8, zorder=0)
        ax.set_title("\n".join(([heads[c]] if r == 0 else []) + txt), fontsize=10.5 if r else 11.5, color=INK, loc="left")
        if c == 0:
            ax.set_ylabel(units[k])
        if r == 2:
            ax.set_xlabel("time from collision (s)")
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig_collision_phases.png"), dpi=170, facecolor="white")
plt.close(fig)

# ---------------------------------------------------------------- 2. pupil at the first and the second rest
R = list(csv.DictReader(open(os.path.join(ROOT, "claude_wood_csv", "extra_tests", "C_pupil_drop_vs_improvement.csv"))))
fig, axs = plt.subplots(1, 2, figsize=(11.46, 5.0), sharey=True)
for g, (col, light, lab) in enumerate([(NHF, NHF_LIGHT, "NHF"), (HF, HF_LIGHT, "HF")]):
    ax = axs[g]
    pts = np.array([[float(x["pupil_rest1_mm"]), float(x["pupil_rest2_mm"])] for x in R if int(float(x["HF"])) == g])
    pts = pts[np.all(np.isfinite(pts), axis=1)]
    for a, b in pts:
        ax.plot([1, 2], [a, b], "-", color=light, lw=1.2)
    ax.plot([1, 2], np.median(pts, axis=0), "-o", color=col, lw=3.2, ms=7, mfc=col, mec="white")
    ax.set_xlim(0.6, 2.4)
    ax.set_xticks([1, 2])
    ax.set_xticklabels(["Rest 1\n(before the session)", "Rest 2\n(after the session)"])
    ax.set_title("%s (n=%d), bold = median" % (lab, len(pts)), fontweight="bold", color=INK)
    ax.grid(axis="y", color=GRID, lw=0.8)
    ax.set_axisbelow(True)
    if g == 0:
        ax.set_ylabel("raw pupil diameter (mm)")
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig_pupil_rest.png"), dpi=200, facecolor="white")
plt.close(fig)
print("written to", OUT)
