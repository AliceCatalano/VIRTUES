#!/usr/bin/env python3
"""
claude_wood_stats_figures.py   (new file; only DRAWS results that already exist, no old file is edited, nothing is re-tested)

Four figures for the "missing tests" slides of the final deck. Everything comes from csv files written by our MATLAB scripts:
  fig_stat_haptic.png      HF vs NHF, 11 measures x 5 contrasts (54 comparisons): Cohen's d (HF - NHF) with its 95 % CI, straight from
                           claude_wood_learning/haptic_vs_nohaptic.csv. Stars = p of the test chosen by the normality check (claude_wood_choose_tests.py: Welch t-test if both groups are normal, rank-sum if not), NOT
                           corrected. Purple = HF higher, blue = NHF higher.
  fig_stat_levels.png      HF vs NHF at each of the 5 levels, 12 outcomes (60 tests): from clean_stats/levels__between_group_per_level.csv
                           (rank-sum of the subject means, column p_wilcoxon, BH within outcome: normality was not assessed per level). The csv has t and n
                           but not d, so d = t * sqrt(1/n1 + 1/n2) (a descriptive effect size) and its CI is the
                           usual large-sample one: d +- 1.96 * sqrt(1/n1 + 1/n2 + d^2 / (2 (n1 + n2))). Filled = FDR (within outcome) < .05.
  fig_stat_orientation.png learning between repetitions of the SAME orientation: slope in % per repetition with 95 % CI per level, 4 measures,
                           from claude_wood_learning/orientation_slopes.csv (signed-rank vs 0). Filled = p < .05, not corrected.
  fig_stat_kinds.png       collision response (after minus control) by KIND of collision, Training: median over subjects, n subjects above
                           each bar, stars = FDR over the 16 tests of claude_wood_control/by_type.csv. SCL is left out (slow signal).
OUTPUT: Analysis_synced/claude_wood_final/.   RUN: python3 claude_wood_stats_figures.py
"""
import os, csv
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = os.path.expanduser("~/Desktop/Virtues_Data/Analysis_synced")
OUT = os.path.join(ROOT, "claude_wood_final")
NHF, HF, INK, GRID = "#2a63be", "#8e3fa0", "#14213d", "#e4e4ea"
plt.rcParams.update({"font.size": 11, "axes.edgecolor": "#9a9aa8", "axes.spines.top": False, "axes.spines.right": False,
                     "axes.labelcolor": INK, "xtick.color": INK, "ytick.color": INK, "font.family": "DejaVu Sans"})
rd = lambda f: list(csv.DictReader(open(f)))
fl = float

def star(p):
    return "***" if p < .001 else "**" if p < .01 else "*" if p < .05 else ""

# ------------------------------------------------------------------ 1. HF vs NHF, all measures and phases
H = rd(os.path.join(ROOT, "claude_wood_learning", "haptic_vs_nohaptic.csv"))
# test chosen by the normality check (claude_wood_choose_tests.py): Welch t-test if both groups are normal, rank-sum otherwise
TCB = {(r["measure"], r["contrast"]): r for r in rd(os.path.join(OUT, "test_choice.csv")) if r["family"].startswith("B")}
CMAP = {"Baseline1 (before)": "Baseline1", "Baseline2 - Baseline1": "Baseline2 - Baseline1"}
def bh(p):
    p = np.asarray(p, float); n = len(p); o = np.argsort(p); q = np.empty(n); r = p[o] * n / (np.arange(n) + 1)
    q[o] = np.minimum.accumulate(r[::-1])[::-1]; return np.minimum(q, 1)
metrics = list(dict.fromkeys(r["metric"] for r in H))
contrasts = list(dict.fromkeys(r["contrast"] for r in H))
ctitle = {"Baseline1": "Baseline1", "Training mean": "Training", "Baseline2 - Baseline1": "Baseline2 - Baseline1", "Test2 - Test1": "Test2 - Test1", "Test3": "Test3"}
fig, axs = plt.subplots(1, len(contrasts), figsize=(14, 4.5), sharey=True, sharex=True)
for ax, c in zip(axs, contrasts):
    for i, m in enumerate(metrics):
        r = [x for x in H if x["metric"] == m and x["contrast"] == c]
        if not r: continue
        r = r[0]; d, lo, hi = fl(r["d_HF_minus_NHF"]), fl(r["CI95_low"]), fl(r["CI95_high"])
        p = fl(TCB[(m, CMAP.get(c, c))]["p"])
        col = HF if d > 0 else NHF
        ax.plot([lo, hi], [i, i], "-", color=col, lw=2, alpha=0.6)
        ax.plot(d, i, "o", color=col, ms=8 if p < .05 else 6, mfc=col if p < .05 else "white", mew=1.6)
        if p < .05: ax.text(hi + 0.06, i, "*", color=col, fontsize=16, va="center", fontweight="bold")
    ax.axvline(0, color="#555555", lw=0.9); ax.grid(axis="x", color=GRID, lw=0.8); ax.set_axisbelow(True)
    ax.set_title(ctitle.get(c, c), fontsize=11, color=INK, fontweight="bold")
    ax.set_xlabel("Cohen's d (HF − NHF)")
axs[0].set_yticks(range(len(metrics))); axs[0].set_yticklabels(metrics); axs[0].invert_yaxis(); axs[0].set_xlim(-1.3, 1.7)
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig_stat_haptic.png"), dpi=150, facecolor="white"); plt.close(fig)

# ------------------------------------------------------------------ 2. HF vs NHF per level
L = rd(os.path.join(ROOT, "claude_wood_csv", "clean_stats", "levels__between_group_per_level.csv"))
names = {"duration_s": "Completion time", "n_collisions": "Collisions per trial", "tssv_log": "log TSSV", "tssf_log": "log TSSF", "scl_mean_bc": "SCL (minus rest)",
         "scr_freq": "SCR frequency", "scr_mean_amp_bc": "SCR amplitude", "pupil_mean_norm": "Pupil", "saccade_rate": "Saccade rate",
         "fixation_rate": "Fixation rate", "fixation_mean_dur": "Fixation duration", "gaze_entropy": "Gaze entropy"}
outs = list(dict.fromkeys(r["outcome"] for r in L))
# normality was not assessed per level: the rank-sum p (column p_wilcoxon) is used, corrected within outcome over the 5 levels (BH)
for o in outs:
    rr = [x for x in L if x["outcome"] == o]; q = bh([fl(x["p_wilcoxon"]) for x in rr])
    for x, qq in zip(rr, q): x["p_rank_fdr"] = qq
fig, axs = plt.subplots(1, 5, figsize=(14, 4.5), sharey=True, sharex=True)
for lv, ax in enumerate(axs, 1):
    for i, o in enumerate(outs):
        r = [x for x in L if x["outcome"] == o and int(x["level"]) == lv][0]
        n1, n2, t = fl(r["n1"]), fl(r["n2"]), fl(r["t"])
        s = np.sqrt(1 / n1 + 1 / n2); d = t * s; se = np.sqrt(s ** 2 + d ** 2 / (2 * (n1 + n2)))
        pf = r["p_rank_fdr"]; col = HF if d > 0 else NHF
        ax.plot([d - 1.96 * se, d + 1.96 * se], [i, i], "-", color=col, lw=2, alpha=0.6)
        ax.plot(d, i, "o", color=col, ms=8 if pf < .05 else 6, mfc=col if pf < .05 else "white", mew=1.6)
        if pf < .05: ax.text(d + 1.96 * se + 0.06, i, "*", color=col, fontsize=16, va="center", fontweight="bold")
    ax.axvline(0, color="#555555", lw=0.9); ax.grid(axis="x", color=GRID, lw=0.8); ax.set_axisbelow(True)
    ax.set_title("Level %d" % lv, fontsize=11, fontweight="bold", color=INK); ax.set_xlabel("Cohen's d (HF − NHF)")
axs[0].set_yticks(range(len(outs))); axs[0].set_yticklabels([names[o] for o in outs]); axs[0].invert_yaxis(); axs[0].set_xlim(-1.6, 1.9)
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig_stat_levels.png"), dpi=150, facecolor="white"); plt.close(fig)

# ------------------------------------------------------------------ 3. learning inside an orientation
O = rd(os.path.join(ROOT, "claude_wood_learning", "orientation_slopes.csv"))
mets = list(dict.fromkeys(r["metric"] for r in O))
fig, axs = plt.subplots(1, 4, figsize=(14, 3.7), sharex=True)
for ax, m in zip(axs, mets):
    for lv in range(1, 6):
        r = [x for x in O if x["metric"] == m and int(x["level"]) == lv][0]
        s, lo, hi, p, n = fl(r["slope_pct_per_rep"]), fl(r["CI95_low"]), fl(r["CI95_high"]), fl(r["p_vs_0"]), int(r["n"])
        ax.plot([lv, lv], [lo, hi], "-", color=INK, lw=2, alpha=0.55)
        ax.plot(lv, s, "o", color=INK, ms=8 if p < .05 else 6, mfc=INK if p < .05 else "white", mew=1.6)
        if p < .05: ax.text(lv + 0.12, hi, star(p), color=INK, fontsize=14, fontweight="bold", va="bottom")
        ax.annotate("n=%d" % n, xy=(lv, 0.02), xycoords=("data", "axes fraction"), ha="center", va="bottom", fontsize=7.5, color="#666677")
    ax.axhline(0, color="#555555", lw=0.9); ax.grid(axis="y", color=GRID, lw=0.8); ax.set_axisbelow(True)
    ax.set_title(m, fontsize=11, fontweight="bold", color=INK); ax.set_xticks(range(1, 6)); ax.set_xlabel("level")
    ax.set_xlim(0.5, 5.7)
axs[0].set_ylabel("change per repetition (%)")
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig_stat_orientation.png"), dpi=150, facecolor="white"); plt.close(fig)

# ------------------------------------------------------------------ 4. response by kind of collision
B = rd(os.path.join(ROOT, "claude_wood_control", "by_type.csv"))
sig = [("Saccade rate", "saccade rate (after − control)"), ("Pupil", "pupil (mm)"), ("SCR", "SCR (uS)")]
kinds = ["strong", "weak", "slow", "high freq"]
fig, axs = plt.subplots(1, 3, figsize=(12.6, 3.6))
for ax, (sname, ylab) in zip(axs, sig):
    rows = [r for r in B if r["signal"].startswith(sname.split()[0])]
    top = max(fl(r["median_response"]) for r in rows); bot = min(0, min(fl(r["median_response"]) for r in rows))
    span = top - bot
    for i, r in enumerate(rows):
        v, p = fl(r["median_response"]), fl(r["p_fdr"])
        ax.bar(i, v, 0.62, color=INK if p < .05 else "#b9bccb")
        ax.text(i, (v if v >= 0 else 0) + 0.04 * span, star(p) or "n.s.", ha="center", va="bottom", fontsize=13 if p < .05 else 9, fontweight="bold", color=INK)
        ax.text(i, bot - 0.06 * span, "n=%s\n%s coll." % (r["n_subjects"], r["n_collisions"]), ha="center", va="top", fontsize=7.5, color="#666677")
    ax.axhline(0, color="#555555", lw=0.9)
    ax.set_xticks(range(4)); ax.set_xticklabels(kinds, fontsize=10)
    ax.tick_params(axis="x", pad=26, length=0)
    ax.set_ylim(bot - 0.05 * span, top + 0.3 * span)
    ax.set_title(sname, fontsize=12, fontweight="bold", color=INK, loc="left"); ax.set_ylabel(ylab)
fig.tight_layout()
fig.savefig(os.path.join(OUT, "fig_stat_kinds.png"), dpi=150, facecolor="white"); plt.close(fig)
print("written to", OUT)
