#!/usr/bin/env python3
"""
claude_wood_collision_types_rachael.py   (read-only, new file; nothing old is edited)
=========================================================================
GOAL: say, for every collision of the Rachael session, which of the 4 collision TYPES (clusters of claude_wood_collision_spectra.m) it belongs to,
      and tell which trial (task) contains all 4 types, so that a video with the types marked can be made.

HOW
 1. MODEL. Read S_collision_spectra.csv (47 subjects, written by claude_wood_collision_spectra.m, NIDAQ accelerometer). The same 13 features, z-scored
    (std with ddof=1 like MATLAB zscore), PCA (first 5 components, the space the MATLAB k-means used), cluster centres = mean PCA score of the collisions
    that MATLAB put in each cluster. A new collision gets the NEAREST centre. (k-means with converged centres is exactly "nearest centre", so this
    reproduces MATLAB; the script checks it on the 47-subject data and prints the agreement, expected ~100 %.)
 2. RACHAEL. For every trial of the video (OFFSET_TRIALS of claude_wood_video_sync.py) it imports that script, loads the trial exactly as the video code
    does (load_trial) and uses ITS collision detector (mixer channels, repeated in Python: counts can differ by +-1 per trial from the MATLAB pipeline).
    Collision times are NOT changed; the features are computed on the NIDAQ accelerometer, like the MATLAB script:
    window -0.05..+0.25 s around the detection, per axis mean removed and x V2G (1/0.4); the louder side (left ai9-11 / right ai12-14);
    Welch spectrum (50 ms Hamming, 50 % overlap), band shares, centroid, peak frequency, snr, envelope rise / half decay.
    DIFFERENCES to MATLAB (small): the moving-average high-pass uses 'nearest' edges instead of MATLAB's shrinking window; scipy welch vs pwelch
    are the same estimator. The script prints the median of each feature of Rachael next to the 47-subject Training median: a big mismatch would mean
    the feature code is not equivalent and the cluster names should not be trusted.
 3. OUTPUT (OUT_DIR/claude_wood_collision_types/): rachael_collision_types.csv (every collision: trial, time from START, side, cluster, features),
    rachael_trials_by_types.csv (per trial: n per cluster, number of types present), and a printed ranking: trials with all 4 types first.

TYPE NAMES used for the video (from the MATLAB report; the descriptions are mine and only describe the cluster centres):
    1 = "STRONG, long decay"  (0.55 g, half-decay 15 ms)      2 = "WEAK" (0.27 g)
    3 = "SLOW (6 Hz, rise 34 ms)" (not a sharp impact)         4 = "HIGH-FREQ" (peak 182 Hz, centroid 397 Hz)
 If you re-run the MATLAB script the numbering of the clusters can change: then update CLUSTER_NAMES below by reading S_report.txt.

RUN:  python3 claude_wood_collision_types_rachael.py
"""
import os
import sys

import numpy as np
from scipy import signal
from scipy.ndimage import uniform_filter1d

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import claude_wood_video_sync as V      # the video code: loader + detector (nothing is rendered)

HOME = os.path.expanduser("~")
CSV47 = os.path.join(HOME, "Desktop", "Virtues_Data", "Analysis_synced", "claude_wood_csv", "extra_tests", "S_collision_spectra.csv")
OUT = os.path.join(V.OUT_DIR, "claude_wood_collision_types")
CLUSTER_NAMES = {1: "STRONG, long decay", 2: "WEAK", 3: "SLOW (6 Hz)", 4: "HIGH-FREQ"}
FEATS = ["peak_g", "peak_freq_Hz", "centroid_Hz", "f5_25", "f25_50", "f50_100", "f100_250", "f250_500", "f500_1000",
         "level_db", "snr_db", "rise_ms", "half_decay_ms"]
BANDS = [(5, 25), (25, 50), (50, 100), (100, 250), (250, 500), (500, 1000)]
PRE, POST, NOISE, FMAX, V2G, NPC = 0.05, 0.25, (-0.5, -0.2), 1000.0, 1 / 0.4, 5


def read_csv(path):
    with open(path) as f:
        head = f.readline().strip().split(",")
        rows = [ln.rstrip("\n").split(",") for ln in f]
    col = {h: i for i, h in enumerate(head)}
    return head, rows, col


def fnum(s):
    try:
        return float(s)
    except ValueError:
        return np.nan


# ------------------------------------------------------------------ 1. model from the 47 subjects
head, rows, col = read_csv(CSV47)
F = np.array([[fnum(r[col[f]]) for f in FEATS] for r in rows])
cl = np.array([fnum(r[col["cluster"]]) for r in rows])
ph = np.array([r[col["phase"]] for r in rows])
ok = np.all(np.isfinite(F), axis=1) & np.isfinite(cl)
mu, sd = F[ok].mean(0), F[ok].std(0, ddof=1)
Z = (F[ok] - mu) / sd
U, S, Vt = np.linalg.svd(Z, full_matrices=False)
W = Vt[:NPC].T                                         # PCA coefficients (sign is irrelevant for distances)
scores = Z @ W
ids = sorted(set(cl[ok].astype(int)))
centres = np.array([scores[cl[ok] == k].mean(0) for k in ids])


def assign(Fm):
    z = (Fm - mu) / sd
    d = ((z @ W)[:, None, :] - centres[None]) ** 2
    return np.array(ids)[d.sum(2).argmin(1)]


agree = np.mean(assign(F[ok]) == cl[ok])
print("MODEL: %d collisions of the 47 subjects, %d clusters; nearest-centre agreement with MATLAB k-means: %.1f %%" % (ok.sum(), len(ids), 100 * agree))
train_med = {f: np.median(F[ok & (ph == "Training"), i]) for i, f in enumerate(FEATS)}


# ------------------------------------------------------------------ 2. features of a collision on the NIDAQ accelerometer
def collision_features(T, c):
    A = T["acc"]
    fs, ta, X, names = A["fs"], A["t"], A["x"], A["names"]
    li = [names.index(n) for n in V.NIDAQ_LEFT if n in names]
    ri = [names.index(n) for n in V.NIDAQ_RIGHT if n in names]
    j = np.where((ta >= c["t"] - PRE) & (ta <= c["t"] + POST))[0]
    if len(j) < 0.8 * (PRE + POST) * fs or len(li) < 3 or len(ri) < 3:
        return None
    w = X[j][:, li + ri] * V2G
    w = w - w.mean(0)
    hp = w - uniform_filter1d(w, max(3, int(round(fs / 5))), axis=0, mode="nearest")
    cols = slice(3, 6) if (hp[:, 3:6] ** 2).sum() > (hp[:, 0:3] ** 2).sum() else slice(0, 3)
    wv, hv = w[:, cols], hp[:, cols]
    nw = min(len(wv), int(round(0.05 * fs)))
    f, p = signal.welch(wv, fs, window=signal.windows.hamming(nw, sym=True), noverlap=nw // 2, nfft=2 ** int(np.ceil(np.log2(4 * nw))), axis=0)
    p = p.sum(1)
    k = (f >= 5) & (f <= min(FMAX, fs / 2))
    f, p = f[k], p[k]
    tot = p.sum()
    fr = [p[(f >= a) & (f < b)].sum() / tot for a, b in BANDS]
    jn = np.where((ta >= c["t"] + NOISE[0]) & (ta <= c["t"] + NOISE[1]))[0]
    snr = np.nan
    if len(jn) > 0.5 * (NOISE[1] - NOISE[0]) * fs:
        wn = X[jn][:, li + ri][:, cols] * V2G
        wn = wn - wn.mean(0)
        snr = 10 * np.log10(np.mean((wv ** 2).sum(1)) / np.mean((wn ** 2).sum(1)))
    env = uniform_filter1d(np.sqrt((hv ** 2).sum(1)), max(1, int(round(0.005 * fs))), mode="nearest")
    ipk = int(env.argmax())
    pk = env[ipk]
    i10 = np.where(env[:ipk + 1] >= 0.1 * pk)[0]
    i90 = np.where(env[:ipk + 1] >= 0.9 * pk)[0]
    idc = np.where(env[ipk:] <= 0.5 * pk)[0]
    rise = 1000 * (i90[0] - i10[0]) / fs
    dec = 1000 * idc[0] / fs if len(idc) else np.nan
    return [pk, f[p.argmax()], (f * p).sum() / tot] + fr + [10 * np.log10(tot), snr, rise, dec]


# ------------------------------------------------------------------ 3. Rachael
os.makedirs(OUT, exist_ok=True)
allrows, trial_rows = [], []
for rel in V.OFFSET_TRIALS:
    try:
        T = V.load_trial(rel)
    except Exception as e:                                   # missing trial in the session
        print("  [skip] %s: %s" % (rel, e))
        continue
    if "acc" not in T:
        print("  [skip] %s: no accelerometer" % rel)
        continue
    feats, kept = [], []
    for c in T["coll"]:
        v = collision_features(T, c)
        if v is not None and np.all(np.isfinite(v)):
            feats.append(v)
            kept.append(c)
    n_lost = len(T["coll"]) - len(kept)
    if kept:
        lab = assign(np.array(feats))
    else:
        lab = np.array([], dtype=int)
    for c, v, k in zip(kept, feats, lab):
        allrows.append([rel, "%.3f" % (c["t"] - T["start"]), c["side"], int(k)] + ["%.5g" % x for x in v])
    cnt = [int((lab == k).sum()) for k in ids]
    trial_rows.append([rel, len(T["coll"]), n_lost] + cnt + [int(sum(1 for x in cnt if x > 0))])

with open(os.path.join(OUT, "rachael_collision_types.csv"), "w") as f:
    f.write(",".join(["trial", "t_from_start_s", "side", "cluster"] + FEATS) + "\n")
    f.write("\n".join(",".join(map(str, r)) for r in allrows) + "\n")
with open(os.path.join(OUT, "rachael_trials_by_types.csv"), "w") as f:
    f.write(",".join(["trial", "n_detected", "n_without_features"] + ["n_type%d" % k for k in ids] + ["n_types_present"]) + "\n")
    f.write("\n".join(",".join(map(str, r)) for r in trial_rows) + "\n")

print("\nCHECK of the feature code: median of every feature, Rachael vs the 47 subjects (Training). Large differences = feature code not equivalent.")
Fr = np.array([[fnum(x) for x in r[4:]] for r in allrows])
for i, name in enumerate(FEATS):
    print("  %-14s Rachael %9.3g   47 subjects %9.3g" % (name, np.nanmedian(Fr[:, i]), train_med[name]))

print("\nTYPES: " + ", ".join("%d = %s" % (k, CLUSTER_NAMES.get(k, "?")) for k in ids))
print("\nTRIALS RANKED (all types present first, then by number of collisions):")
print("  %-22s %6s %6s  " % ("trial", "n_det", "lost") + " ".join("type%d" % k for k in ids) + "  n_types")
for r in sorted(trial_rows, key=lambda r: (-r[-1], -r[1])):
    print("  %-22s %6d %6d  " % (r[0], r[1], r[2]) + " ".join("%5d" % x for x in r[3:-1]) + "  %d" % r[-1])
full = [r[0] for r in trial_rows if r[-1] == len(ids)]
print("\nTRIALS WITH ALL %d TYPES: %s" % (len(ids), ", ".join(full) if full else "none"))
if not full:
    print("None has all of them. Types present over the WHOLE session: " + ", ".join("%d=%d" % (k, sum(r[3 + i] for r in trial_rows)) for i, k in enumerate(ids)))
print("\nFiles in %s" % OUT)
