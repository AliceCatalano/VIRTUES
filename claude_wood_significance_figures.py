#!/usr/bin/env python3
"""
claude_wood_significance_figures.py   (new file; only DRAWS, reads results that already exist, no old file is edited)

WHAT: figures of the final deck WITH SIGNIFICANCE BRACKETS. A square bracket joins the two things that were compared, the stars sit on it:
        ***  p < .001      **  p < .01      *  p < .05      n.s.  p >= .05
      A bracket is drawn only for a comparison that was really tested (listed below); nothing else was tested for these figures.
WHICH P-VALUES (the ones of the tables in Analysis_synced/claude_wood_csv, i.e. our cleaned data and exclusions)
  slide 4  bars before vs after training  : paired t-test if the differences are normal, signed-rank (marked †) if not, chosen in
                                             claude_wood_choose_tests.py from the layer-1 tables (baseline__within_*.csv, peg__within_*.csv), p_fdr
                                             (corrected for the 12 measures of each table). Elastic: Baseline1 vs Baseline2, peg: Test1 vs Test2.
  slide 10 pupil in the three tests       : peg__within_*.csv pupil_mean_norm, p_fdr, Test1 vs Test2 (the table has no Test3 comparison)
  slide 10 pupil at the two rests         : signed-rank rest2 - rest1 of claude_wood_extra_tests (p NOT corrected; .0045 NHF, .002 HF)
  slide 10 SCR per minute in baselines    : baseline__within_*.csv scr_freq, p_fdr, Baseline1 vs Baseline2 (whole baseline, mean over levels)
  slide 9  SCL minus rest                 : baseline__within_*.csv and peg__within_*.csv scl_mean_bc, p_fdr
  slides 11, 11b collisions               : fixed_control.csv, p_after = change after the collision minus the same change in its control, signed-rank
                                             vs 0 per group, NOT corrected; bracket = the time window used for that signal
                                             (saccade 0.5-2.5 s, pupil 1-3 s, SCR 1-5 s, peak value)
FIGURES KEPT AS THEY WERE (no bracket): slides 5 and 7 (learning curves: slopes, not pairwise), 12 (kinds), 13 (Test3 swap).

OUTPUT: Analysis_synced/claude_wood_final/sig_*.png. claude_wood_final_deck.py puts them in the deck.
RUN:  python3 claude_wood_significance_figures.py
"""
import os, csv, collections
import numpy as np
import scipy.io as sio
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.expanduser("~/Desktop/Virtues_Data/Analysis_synced")
OUT = os.path.join(ROOT, "claude_wood_final")
CS = os.path.join(ROOT, "claude_wood_csv", "clean_stats")
os.makedirs(OUT, exist_ok=True)
NHF, HF = "#2a63be", "#8e3fa0"
NHF_L, HF_L = "#a9c1ea", "#d9bfe2"
INK, GRID = "#14213d", "#e4e4ea"

def stars(p):
    return "***" if p < .001 else "**" if p < .01 else "*" if p < .05 else "n.s."

def table(name, key="outcome"):
    return {r[key]: r for r in csv.DictReader(open(os.path.join(CS, name + ".csv")))}

def pfdr(tab, outcome):
    return float(tab[outcome]["p_fdr"])

# test choice made after the normality check (claude_wood_choose_tests.py): paired t-test if the differences are normal, signed-rank if not
TC = {(r["measure"], r["contrast"], r["group"]): r for r in csv.DictReader(open(os.path.join(OUT, "test_choice.csv"))) if r["family"].startswith("A")}
LABEL = {"duration_s": "Completion time", "n_collisions": "Collisions per trial"}

def bracket(ax, x1, x2, y, label, color=INK, h=None, fs=15, lw=1.6):
    """square bracket from x1 to x2 at height y, legs of height h pointing down, label above"""
    h = h if h is not None else 0.02 * (ax.get_ylim()[1] - ax.get_ylim()[0])
    ax.plot([x1, x1, x2, x2], [y - h, y, y, y - h], color=color, lw=lw, clip_on=False)
    ax.text((x1 + x2) / 2, y, label, ha="center", va="bottom" if label.startswith("*") is False else "bottom", color=color,
            fontsize=fs if label != "n.s." else fs - 3, fontweight="bold", clip_on=False)

# ----------------------------------------------------------------------------- slide 4: bars before / after
R = list(csv.DictReader(open(os.path.join(ROOT, "claude_wood_csv", "perf_features_T.csv"))))
def subj_mean(phase, met, g):
    d = collections.defaultdict(list)
    for r in R:
        if r["phase"] == phase and r["group"] == g and r[met] != "NaN" and not (met == "n_collisions" and r["subject"] == "subject_s16N"):
            d[r["subject"]].append(float(r[met]))
    return np.mean([np.mean(v) for v in d.values()])

panels = [("Elastic: time (s)", "duration_s", "Baseline1", "Baseline2", "baseline", "%.1f"),
          ("Elastic: collisions / trial", "n_collisions", "Baseline1", "Baseline2", "baseline", "%.1f"),
          ("Peg transfer: time (s)", "duration_s", "Test1", "Test2", "peg", "%.1f"),
          ("Peg: collisions / trial", "n_collisions", "Test1", "Test2", "peg", "%.1f")]
fig, axs = plt.subplots(2, 2, figsize=(9.54, 5.4))
for ax, (ttl, met, p1, p2, fam, fmt) in zip(axs.ravel(), panels):
    top = 0
    for gi, (g, cl, cs, lab) in enumerate([("N", NHF_L, NHF, "NHF"), ("H", HF_L, HF, "HF")]):
        a, b = subj_mean(p1, met, g), subj_mean(p2, met, g)
        x0 = gi * 2.6
        ax.bar(x0, a, 0.9, color=cl); ax.bar(x0 + 1.0, b, 0.9, color=cs)
        for xx, v in ((x0, a), (x0 + 1.0, b)):
            ax.text(xx, v + 0.01 * max(a, b) * 3, fmt % v, ha="center", va="bottom", fontsize=11, color=INK)
        ax.text(x0 + 0.5, -0.10 * max(a, b) * 1.0, lab, ha="center", va="top", fontsize=13, fontweight="bold", color=cs)
        top = max(top, a, b)
    ymax = top * 1.62
    ax.set_ylim(0, ymax); ax.set_xlim(-0.8, 4.6)
    for gi, g in enumerate(("N", "H")):
        tc = TC[(LABEL[met], "%s -> %s" % (p1, p2), "NHF" if g == "N" else "HF")]
        p = float(tc["p_fdr"])
        x0 = gi * 2.6
        ya = top * 1.22
        bracket(ax, x0, x0 + 1.0, ya, stars(p) + ("†" if tc["test"] == "signed-rank" else ""), color=INK, h=top * 0.04, fs=14)
    ax.set_title(ttl, loc="left", fontsize=13, fontweight="bold", color=INK)
    ax.set_xticks([]); ax.spines[["top", "right", "left"]].set_visible(False); ax.set_yticks([])
fig.tight_layout(rect=(0, 0.03, 1, 1))
fig.savefig(os.path.join(OUT, "sig_bars_before_after.png"), dpi=200, facecolor="white")
plt.close(fig)

# ----------------------------------------------------------------------------- slide 10: pupil at the two rests (redrawn, with brackets)
C = list(csv.DictReader(open(os.path.join(ROOT, "claude_wood_csv", "extra_tests", "C_pupil_drop_vs_improvement.csv"))))
rest_p = {0: 0.0045, 1: 0.00194}                       # signed-rank rest2 - rest1, from extra_tests_report.txt (NOT corrected)
fig, axs = plt.subplots(1, 2, figsize=(11.46, 5.0), sharey=True)
plt.rcParams.update({"font.size": 12})
for g, (col, light, lab) in enumerate([(NHF, NHF_L, "NHF"), (HF, HF_L, "HF")]):
    ax = axs[g]
    pts = np.array([[float(x["pupil_rest1_mm"]), float(x["pupil_rest2_mm"])] for x in C if int(float(x["HF"])) == g])
    pts = pts[np.all(np.isfinite(pts), axis=1)]
    for a, b in pts:
        ax.plot([1, 2], [a, b], "-", color=light, lw=1.2)
    ax.plot([1, 2], np.median(pts, axis=0), "-o", color=col, lw=3.2, ms=7, mfc=col, mec="white")
    ax.set_xlim(0.6, 2.4); ax.set_ylim(2.5, 7.0)
    ax.set_xticks([1, 2]); ax.set_xticklabels(["Rest 1\n(before the session)", "Rest 2\n(after the session)"])
    ax.set_title("%s (n=%d), bold = median" % (lab, len(pts)), fontweight="bold", color=INK)
    ax.grid(axis="y", color=GRID, lw=0.8); ax.set_axisbelow(True)
    ax.spines[["top", "right"]].set_visible(False)
    bracket(ax, 1, 2, 6.6, stars(rest_p[g]), fs=18, h=0.1)
    if g == 0:
        ax.set_ylabel("raw pupil diameter (mm)")
fig.text(0.5, 0.005, "Signed-rank test rest 2 vs rest 1, not corrected for multiple tests", ha="center", fontsize=9, color="#555566")
fig.tight_layout(rect=(0, 0.03, 1, 1))
fig.savefig(os.path.join(OUT, "sig_pupil_rest.png"), dpi=200, facecolor="white")
plt.close(fig)

# ----------------------------------------------------------------------------- slides 11 and 11b: collisions, bracket on the analysed window
M = sio.loadmat(os.path.join(ROOT, "claude_wood_control", "fixed_control_traces.mat"), squeeze_me=True)
vn = [str(v) for v in M["vn"]]
MINEV = int(M["MINEV"])
taus, refs, rows, Tc, Tk = M["tau"], M["ref"], M["rows"], M["Tc"], M["Tk"]
FC = list(csv.DictReader(open(os.path.join(ROOT, "claude_wood_control", "fixed_control.csv"))))
def p_after(signal, phase, grp):
    for r in FC:
        if r["signal"] == signal and r["condition"] == phase and r["group"] == grp:
            return float(r["p_after"])
use = [(0, "Saccade rate", "saccade rate", (0.5, 2.5)), (1, "Pupil", "pupil (mm)", (1.0, 3.0)), (3, "SCR", "SCR (uS)", (1.0, 5.0))]

def curves(k, phase):
    X = np.array(rows[k], dtype=object)
    subj = X[:, vn.index("subject")].astype(str); hf = X[:, vn.index("HF")].astype(float); ph = X[:, vn.index("phase")].astype(str)
    tau = np.asarray(taus[k], float); lo, hi = np.asarray(refs[k], float); inref = (tau >= lo) & (tau <= hi)
    res = {}
    for g in (0, 1):
        sel = (ph == phase) & (hf == g); SA, SB = [], []
        for s in np.unique(subj[sel]):
            m = sel & (subj == s)
            if m.sum() < MINEV: continue
            a = np.nanmean(np.asarray(Tc[k], float)[m], axis=0); b = np.nanmean(np.asarray(Tk[k], float)[m], axis=0)
            SA.append(a - np.nanmean(a[inref])); SB.append(b - np.nanmean(b[inref]))
        res[g] = (np.array(SA), np.array(SB))
    return tau, res

def draw(ax, k, signal, phase, win, ylab=None, title=None):
    tau, res = curves(k, phase)
    top = -1e9
    for g, col in ((0, NHF), (1, HF)):
        SA, SB = res[g]
        if len(SA) == 0: continue
        mean = np.nanmean(SA, axis=0); se = np.nanstd(SA, axis=0, ddof=1) / np.sqrt(np.sum(np.isfinite(SA), axis=0))
        ax.fill_between(tau, mean - se, mean + se, color=col, alpha=0.15, lw=0)
        ax.plot(tau, mean, "-", color=col, lw=2.4)
        ax.plot(tau, np.nanmean(SB, axis=0), ":", color=col, lw=2.0)
        top = max(top, np.nanmax(mean + se))
    ax.axvline(0, color="#555555", lw=0.8); ax.axhline(0, color=GRID, lw=0.8, zorder=0)
    lo, hi = ax.get_ylim(); span = hi - lo
    ax.set_ylim(lo, hi + 0.30 * span); span = ax.get_ylim()[1] - lo
    y0 = top + 0.06 * span
    for i, (g, col, gl) in enumerate(((0, NHF, "NHF"), (1, HF, "HF"))):
        p = p_after(signal, phase, gl)
        bracket(ax, win[0], win[1], y0 + i * 0.13 * span, stars(p), color=col, h=0.03 * span, fs=13)
    if ylab: ax.set_ylabel(ylab)
    if title: ax.set_title(title, fontsize=11, color=INK, loc="left")
    ax.spines[["top", "right"]].set_visible(False)
    ax.set_xlabel("time from collision (s)")

# slide 11: training, three panels in a row
fig, axs = plt.subplots(1, 3, figsize=(12.6, 4.1))
for ax, (k, signal, ylab, win) in zip(axs, use):
    draw(ax, k, signal, "Training", win, ylab, signal)
fig.tight_layout(rect=(0, 0.04, 1, 1))
fig.savefig(os.path.join(OUT, "sig_collision_training.png"), dpi=170, facecolor="white")
plt.close(fig)

# slide 11b: before / during / after training
phases = [("Baseline1", "Before training (Baseline1)"), ("Training", "During training (Training)"), ("Baseline2", "After training (Baseline2)")]
fig, axs = plt.subplots(3, 3, figsize=(14, 8.2), sharey="row")
for r, (k, signal, ylab, win) in enumerate(use):
    for c, (ph, head) in enumerate(phases):
        draw(axs[r, c], k, signal, ph, win, ylab if c == 0 else None, head if r == 0 else None)
        if r < 2: axs[r, c].set_xlabel("")
fig.tight_layout(rect=(0, 0.03, 1, 1))
fig.savefig(os.path.join(OUT, "sig_collision_phases.png"), dpi=150, facecolor="white")
plt.close(fig)
print("written to", OUT)
