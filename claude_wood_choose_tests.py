#!/usr/bin/env python3
"""
claude_wood_choose_tests.py   (new file; no test is re-run, it only CHOOSES between p-values that claude_wood_normality_check.m already computed)

RULE (decided after the normality check, applied to every number set of claude_wood_normality_check.m, parts A and B):
    the numbers are "clearly not normal"  (Lilliefors p < .05 or |skewness| > 1)   ->  RANK test   (signed-rank for paired changes, rank-sum for HF vs NHF)
    otherwise                                                                      ->  PARAMETRIC  (paired t-test, Welch t-test)
  The verdict "clearly_not_normal" and both p-values are in Analysis_synced/claude_wood_final/normality_by_test.csv.
  Paired changes (part A) get the Benjamini-Hochberg correction over the 12 measures of their table (Baseline1 -> Baseline2 or Test1 -> Test2,
  separately for NHF and HF), as claude_wood_stats_clean did, but with the CHOSEN p. HF vs NHF (part B) stays uncorrected, as in the figure.
NOT COVERED by the check, so NOT chosen here: HF vs NHF per level, HF vs NHF at Baseline2 / Test2 values, level differences, mixed models
  (see the slides: per-level comparisons use the rank-sum p because their normality was not assessed).
OUTPUT: Analysis_synced/claude_wood_final/test_choice.csv  (family, measure, contrast, group, n, normal?, test used, p used, p_fdr used,
        and the p of the other test) and a printed list of what changed against the t-test-only version.
RUN: python3 claude_wood_choose_tests.py
"""
import os, csv
import numpy as np

OUT = os.path.expanduser("~/Desktop/Virtues_Data/Analysis_synced/claude_wood_final")
rows = list(csv.DictReader(open(os.path.join(OUT, "normality_by_test.csv"))))

def bh(p):
    p = np.asarray(p, float); n = len(p); o = np.argsort(p); q = np.empty(n)
    ranked = p[o] * n / (np.arange(n) + 1)
    q[o] = np.minimum.accumulate(ranked[::-1])[::-1]
    return np.minimum(q, 1)

# PAIRED CHANGES use the p-values of the layer-1 tables (claude_wood_csv/clean_stats/baseline__within_*.csv, peg__within_*.csv: column p = paired t-test,
# p_wilcoxon = signed-rank) so that they stay identical to every other table of the project; the normality VERDICT comes from the check. (The check builds
# its per-person values a little differently from the layer-1 code, which pools the acquisitions of a phase in its own way, so its own p-values can differ
# a little: e.g. HF saccade rate Baseline1 -> 2 gives .036 in layer 1 and .092 in the check. The verdicts are what we take from it.)
CS = os.path.expanduser("~/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/clean_stats")
LAB = {"duration_s": "Completion time", "n_collisions": "Collisions per trial", "tssv_log": "log TSSV", "tssf_log": "log TSSF", "scl_mean_bc": "SCL (minus rest)",
       "scr_freq": "SCR frequency", "scr_mean_amp_bc": "SCR amplitude", "pupil_mean_norm": "Pupil", "saccade_rate": "Saccade rate",
       "fixation_rate": "Fixation rate", "fixation_mean_dur": "Fixation duration", "gaze_entropy": "Gaze entropy"}
L1 = {}
for fam, tab in (("Baseline1 -> Baseline2", "baseline"), ("Test1 -> Test2", "peg")):
    for g, gl in (("N", "NHF"), ("H", "HF")):
        for r in csv.DictReader(open(os.path.join(CS, "%s__within_%s.csv" % (tab, g)))):
            L1[(LAB[r["outcome"]], fam, gl)] = (float(r["p"]), float(r["p_wilcoxon"]))
res = []
for r in rows:
    nn = int(float(r["clearly_not_normal"])) == 1
    pt, pr = float(r["p_parametric"]), float(r["p_rank"])
    paired = r["family"].startswith("A")
    if paired:
        pt, pr = L1[(r["measure"], r["contrast"], r["group"])]
    test = ("signed-rank" if paired else "rank-sum") if nn else ("paired t-test" if paired else "Welch t-test")
    res.append(dict(family=r["family"], measure=r["measure"], contrast=r["contrast"], group=r["group"], n=r["n"],
                    skewness=r["skewness"], normal="no" if nn else "yes", test=test, p=pr if nn else pt,
                    p_t=pt, p_rank=pr, p_fdr=np.nan))
# correction over the 12 measures of each paired table
for contrast in sorted(set(x["contrast"] for x in res if x["family"].startswith("A"))):
    for g in ("NHF", "HF"):
        idx = [i for i, x in enumerate(res) if x["family"].startswith("A") and x["contrast"] == contrast and x["group"] == g]
        q = bh([res[i]["p"] for i in idx])
        q_t = bh([res[i]["p_t"] for i in idx])
        for i, a, b in zip(idx, q, q_t):
            res[i]["p_fdr"] = a; res[i]["p_fdr_t_only"] = b
with open(os.path.join(OUT, "test_choice.csv"), "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=list(res[0].keys()) + ["p_fdr_t_only"]); w.writeheader()
    for x in res: x.setdefault("p_fdr_t_only", np.nan); w.writerow(x)

print("Number sets: %d; rank test chosen for %d, parametric for %d" % (len(res), sum(x["normal"] == "no" for x in res), sum(x["normal"] == "yes" for x in res)))
print("\nPaired changes whose verdict (p < .05 after FDR) differs from the t-test-only version:")
for x in res:
    if x["family"].startswith("A") and ((x["p_fdr"] < .05) != (x["p_fdr_t_only"] < .05)):
        print("  %-20s %-24s %-4s %-13s p=%.3g FDR=%.3g   (t-test only: p=%.3g FDR=%.3g)" % (x["measure"], x["contrast"], x["group"], x["test"], x["p"], x["p_fdr"], x["p_t"], x["p_fdr_t_only"]))
print("\nHF vs NHF whose verdict (p < .05) differs from the Welch t-test:")
for x in res:
    if x["family"].startswith("B") and ((x["p"] < .05) != (x["p_t"] < .05)):
        print("  %-20s %-22s %-13s p=%.3g   (t-test: %.3g)" % (x["measure"], x["contrast"], x["test"], x["p"], x["p_t"]))
print("\nWritten:", os.path.join(OUT, "test_choice.csv"))
