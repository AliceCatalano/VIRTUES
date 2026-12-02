#!/usr/bin/env python3
"""
claude_wood_video_sync.py
=========================================================================
Cut the external camera video of the Rachael session into one clip per
repetition (and one file per level), and show the NIDAQ accelerometers and
the audio-mixer contact mics running next to the video:

    +----------------+---------------------------+----------------+
    | LEFT tool      |                           | RIGHT tool     |
    |  NIDAQ ai9  x  |                           |  NIDAQ ai12 x  |
    |  NIDAQ ai10 y  |       camera video        |  NIDAQ ai13 y  |
    |  NIDAQ ai11 z  |                           |  NIDAQ ai14 z  |
    |  mixer ch11-13 |                           |  mixer ch14-17 |
    +----------------+---------------------------+----------------+
    The white vertical line in the middle of each side panel is "now"
    (the instant of the video frame); the panels scroll right-to-left and
    show WINDOW_S seconds (half in the past, half in the future).
    Green / red vertical lines = TRIAL_START / TRIAL_END.

Read-only: it reads the video and the corrected .mat files written by
claude_wood_convert2mat_synced.m (~/Desktop/Virtues_Data_synced), and only
writes into OUT_DIR.

-------------------------------------------------------------------------
STEP 1  python3 claude_wood_video_sync.py offset
-------------------------------------------------------------------------
The video file name only gives the start time to the second, on an unknown
clock (camera / phone). The exact offset is measured from the data:

  * The camera microphone hears the tool impacts. The mixer contact mics
    record the same impacts. Both are turned into an "onset" signal on a
    10 ms grid: band-pass -> |x| -> mean per 10 ms -> log -> positive
    derivative (i.e. "how suddenly did it get louder").
  * For every trial, the mixer onset signal is cross-correlated with the
    video onset signal for all lags within +-SEARCH_S of the file-name time.
    The (normalised) correlations of all trials are summed: the true lag is
    the one where the clicks of ALL trials line up at once, so a single
    ambiguous trial cannot fool it.
  * Each trial is then refined within +-REFINE_S of that lag, and a straight
    line lag(t) = a + b*t is fitted through the trials. b is the drift of
    the camera clock vs the PC clock (camera clocks are often off by
    10-100 ppm, i.e. up to 0.2 s over 35 min).
  * Result: OUT_DIR/claude_wood_video_sync_offset.json  and a check figure
    OUT_DIR/claude_wood_video_sync_offset.png. LOOK AT THE FIGURE: the top
    plot must have one clear peak, the per-trial lags must lie on a line,
    and in the bottom plot the clicks of both signals must coincide.

    time on the PC clock of a video instant = VIDEO_T0 + t_video + lag(t_video)

-------------------------------------------------------------------------
STEP 2  python3 claude_wood_video_sync.py render
        python3 claude_wood_video_sync.py render --trials level_L3/rep_01 level_L3/rep_02
-------------------------------------------------------------------------
One mp4 per repetition (START - PAD_S .. END + PAD_S, with the camera sound),
then the repetitions of each level are joined into one mp4 per level.

ASSUMPTIONS (please check)
  V1  The file name is the local (Europe/Berlin) time of the first frame.
      It is only used as the centre of the search, so an error of up to
      SEARCH_S seconds does not matter.
  V2  Video is constant 30 fps (ffprobe: 63170 frames / 2105.7 s = 30.0),
      and the sound inside the mp4 is aligned with the picture (phones and
      cameras normally keep this within a few tens of ms). The sync is
      measured on the SOUND, so the picture inherits any sound-picture
      offset of the camera.
  V3  Channel mapping as in Accel_NidaqAudio_plot.m: NIDAQ ai9/10/11 = left
      tool x/y/z, ai12/13/14 = right tool x/y/z. Mixer for the Nov 2026
      session (channels ch11,12,13,14,16,17), confirmed by the user:
      ch11/12/13 = left tool, ch14/16/17 = right tool. (Older subjects use
      ch12/13/14 = left, ch16/17/18 = right.) All mixer channels are used
      for the sync, so the mapping does not affect the offset.
  V4  Precision: ~1 video frame (33 ms) for the picture; the sync itself
      is ~10 ms (envelope grid) if the check figure shows sharp peaks.

Needs: python3 with numpy, scipy, matplotlib, opencv (cv2); ffmpeg/ffprobe.
=========================================================================
"""
import argparse
import json
import os
import subprocess
import sys
from datetime import datetime
from zoneinfo import ZoneInfo

import numpy as np
import scipy.io as sio
from scipy import signal

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import cv2  # noqa: E402

# ---------------------------------------------------------------- settings
HOME = os.path.expanduser("~")
VIDEO = os.path.join(HOME, "Downloads", "2026-11-25_17-08-24.mp4")
VIDEO_NAME_TZ = "Europe/Berlin"                       # V1
SUBJECT_ROOT = os.path.join(HOME, "Desktop", "Virtues_Data_synced", "subject_Rachael")
OUT_DIR = os.path.join(HOME, "Desktop", "Virtues_Data", "Analysis", "claude_wood_video")

# trials used for the OFFSET (all trials inside the video help)
OFFSET_TRIALS = (["Baseline1/Level%d" % i for i in range(1, 6)]
                 + ["level_L1/rep_%02d" % i for i in range(1, 6)]
                 + ["level_L3/rep_%02d" % i for i in range(1, 11)]
                 + ["level_L4/rep_%02d" % i for i in range(1, 11)])
# trials RENDERED by default
RENDER_TRIALS = (["level_L1/rep_%02d" % i for i in range(1, 6)]
                 + ["level_L3/rep_%02d" % i for i in range(1, 11)]
                 + ["level_L4/rep_%02d" % i for i in range(1, 11)])

SEARCH_S = 120.0      # search the lag within +- this around the file-name time
REFINE_S = 0.5        # per-trial refinement window around the global lag
GRID_S = 0.010        # onset-signal grid (10 ms)
MANUAL_LAG_S = None   # set a number (s) to skip the measured lag and force this one

NIDAQ_LEFT = ["ai9", "ai10", "ai11"]                  # V3
NIDAQ_RIGHT = ["ai12", "ai13", "ai14"]
MIXER_LEFT = ["ch11", "ch12", "ch13"]                 # V3: confirmed by the user for the Nov 2026 session
MIXER_RIGHT = ["ch14", "ch16", "ch17"]
ACC_BAND = (10.0, 1000.0)    # Hz, band-pass for display (removes gravity / drift)
MIX_BAND = (80.0, 1400.0)    # Hz, band-pass for display of the mixer
SYNC_BAND_MIX = (200.0, 1400.0)
SYNC_BAND_VID = (300.0, 3500.0)

PAD_S = 2.0           # seconds of video before START and after END
WINDOW_S = 4.0        # seconds shown in each side panel
PANEL_W = 520         # px width of each side panel
CRF = 20              # x264 quality (lower = better, bigger)

AXIS_COLORS = ["#ff6b6b", "#6bdc6b", "#6bb5ff"]      # x, y, z
BG = "#111111"


# ================================================================ helpers
def video_t0_nominal():
    name = os.path.splitext(os.path.basename(VIDEO))[0]
    dt = datetime.strptime(name, "%Y-%m-%d_%H-%M-%S").replace(tzinfo=ZoneInfo(VIDEO_NAME_TZ))
    return dt.timestamp()


def probe_video():
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0",
                          "-show_entries", "stream=width,height,r_frame_rate",
                          "-show_entries", "format=duration", "-of", "json", VIDEO],
                         capture_output=True, text=True, check=True).stdout
    j = json.loads(out)
    s = j["streams"][0]
    num, den = s["r_frame_rate"].split("/")
    return int(s["width"]), int(s["height"]), float(num) / float(den), float(j["format"]["duration"])


def load_struct(path, var):
    S = sio.loadmat(path, squeeze_me=True, struct_as_record=False)[var]
    return S


def load_trial(rel):
    """Corrected data of one trial (all times = unix seconds on the PC clock)."""
    d = os.path.join(SUBJECT_ROOT, rel)
    G = load_struct(os.path.join(d, "global_tvec.mat"), "GLOBAL")
    T = {"rel": rel,
         "start": float(G.t0_unix + G.t_trial_start),
         "end": float(G.t0_unix + G.t_trial_end)}
    for fn, var, key in [("accel.mat", "ACCEL", "acc"), ("audio.mat", "AUDIO", "mix")]:
        p = os.path.join(d, fn)
        if os.path.isfile(p):
            S = load_struct(p, var)
            names = [str(n) for n in np.atleast_1d(S.channel_names)]
            X = np.asarray(S.data, dtype=float)
            if X.ndim == 1:
                X = X[:, None]
            T[key] = {"t": np.asarray(S.time_unix, dtype=float).ravel(), "x": X, "names": names,
                      "fs": float(getattr(S, "fs_nominal", 3000))}
    if np.isnan(T["end"]):
        T["end"] = T["acc"]["t"][-1] if "acc" in T else T["start"] + 10
    return T


def bandpass(x, fs, band):
    x = np.nan_to_num(np.asarray(x, dtype=float))
    hi = min(band[1], 0.45 * fs)
    sos = signal.butter(4, [band[0], hi], btype="bandpass", fs=fs, output="sos")
    return signal.sosfiltfilt(sos, x, axis=0)


def onset_on_grid(t, x_abs, g0, n):
    """mean |x| in GRID_S bins starting at g0 -> log -> positive derivative -> z-score.
    Bins without samples are NaN in the envelope and 0 in the onset signal."""
    idx = np.floor((t - g0) / GRID_S).astype(np.int64)
    ok = (idx >= 0) & (idx < n)
    s = np.bincount(idx[ok], weights=x_abs[ok], minlength=n)
    c = np.bincount(idx[ok], minlength=n)
    env = np.full(n, np.nan)
    env[c > 0] = s[c > 0] / c[c > 0]
    lg = np.log(env + 1e-12)
    on = np.diff(lg, prepend=np.nan)
    on[~np.isfinite(on)] = 0.0
    on = np.maximum(on, 0.0)
    valid = c > 0
    if valid.sum() > 10:
        m, sd = on[valid].mean(), on[valid].std() + 1e-12
        on[valid] = (on[valid] - m) / sd
    on[~valid] = 0.0
    return on, valid


def video_audio_onset(duration):
    fs = 8000
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", VIDEO, "-vn", "-ac", "1", "-ar", str(fs),
                          "-f", "s16le", "-"], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, dtype=np.int16).astype(float)
    a = bandpass(a, fs, SYNC_BAND_VID)
    t = np.arange(a.size) / fs
    n = int(np.ceil(duration / GRID_S)) + 1
    on, _ = onset_on_grid(t, np.abs(a), 0.0, n)
    return on


def mixer_onset(T):
    m = T["mix"]
    x = np.abs(bandpass(m["x"], m["fs"], SYNC_BAND_MIX)).sum(axis=1)
    g0 = max(m["t"][0], T["start"] - 1.0)
    g1 = min(m["t"][-1], T["end"] + 1.0)
    n = int((g1 - g0) / GRID_S)
    if n < 100:
        return g0, None, None
    on, valid = onset_on_grid(m["t"], x, g0, n)
    return g0, on, valid


def xcorr_trial(v_on, g0, m_on, t0_nom, lags):
    """c[q] = sum_k m[k] * v[video index of mixer bin k for lag lags[q]].
    lag L means: PC time = VIDEO_T0_nominal + t_video + L."""
    n = m_on.size
    # video index of mixer bin 0 for each lag
    i0 = np.round((g0 - t0_nom - lags) / GRID_S).astype(np.int64)
    lo, hi = i0.min(), i0.max() + n
    seg = np.zeros(hi - lo)
    a, b = max(lo, 0), min(hi, v_on.size)
    if b > a:
        seg[a - lo:b - lo] = v_on[a:b]
    full = signal.correlate(seg, m_on, mode="valid")       # full[j] = sum_k seg[j+k] m[k]
    return full[i0 - lo]


def zs(c):
    return (c - np.median(c)) / (c.std() + 1e-12)


def parabolic(c, i):
    if 0 < i < c.size - 1:
        den = c[i - 1] - 2 * c[i] + c[i + 1]
        if den != 0:
            return 0.5 * (c[i - 1] - c[i + 1]) / den
    return 0.0


# ================================================================ STEP 1
def cmd_offset(_args):
    os.makedirs(OUT_DIR, exist_ok=True)
    t0_nom = video_t0_nominal()
    W, H, fps, dur = probe_video()
    print("video: %dx%d  %.3f fps  %.1f s   nominal start %s (unix %.0f)"
          % (W, H, fps, dur, datetime.fromtimestamp(t0_nom, ZoneInfo(VIDEO_NAME_TZ)), t0_nom))
    print("extracting the camera sound ...")
    v_on = video_audio_onset(dur)

    lags = np.arange(-SEARCH_S, SEARCH_S + GRID_S / 2, GRID_S)
    trials, C = [], []
    for rel in OFFSET_TRIALS:
        try:
            T = load_trial(rel)
        except FileNotFoundError:
            print("  %-22s missing, skipped" % rel)
            continue
        if "mix" not in T:
            print("  %-22s no mixer audio, skipped" % rel)
            continue
        tv = T["start"] - t0_nom
        if tv < -SEARCH_S or tv > dur + SEARCH_S:
            print("  %-22s outside the video, skipped" % rel)
            continue
        g0, m_on, _ = mixer_onset(T)
        if m_on is None:
            print("  %-22s mixer does not cover the trial, skipped" % rel)
            continue
        c = zs(xcorr_trial(v_on, g0, m_on, t0_nom, lags))
        trials.append({"rel": rel, "g0": g0, "m_on": m_on, "start": T["start"], "end": T["end"]})
        C.append(c)
    if not trials:
        sys.exit("No usable trials.")
    C = np.array(C)
    total = C.sum(axis=0)
    ig = int(np.argmax(total))
    lag_global = lags[ig] + parabolic(total, ig) * GRID_S
    tz = zs(total)
    print("\nGLOBAL lag = %+.3f s  (peak %.1f sd above the rest; the 2nd best peak outside +-1 s: %.1f sd)"
          % (lag_global, tz[ig], np.max(tz[np.abs(lags - lags[ig]) > 1.0])))

    # per-trial refinement
    rows = []
    for k, tr in enumerate(trials):
        c = C[k]
        m = np.abs(lags - lag_global) <= REFINE_S
        i = np.flatnonzero(m)[np.argmax(c[m])]
        L = lags[i] + parabolic(c, i) * GRID_S
        rows.append({"rel": tr["rel"], "t_video": tr["start"] - t0_nom - lag_global,
                     "lag": float(L), "quality": float(c[i])})
    q = np.array([r["quality"] for r in rows])
    x = np.array([r["t_video"] for r in rows])
    y = np.array([r["lag"] for r in rows])
    good = q >= 5.0
    a, b = lag_global, 0.0
    if good.sum() >= 4 and np.ptp(x[good]) > 300:
        for _ in range(2):
            b, a = np.polyfit(x[good], y[good], 1)
            res = y - (a + b * x)
            g2 = good & (np.abs(res) < 0.05)
            if g2.sum() < 4:
                break
            good = g2
    elif good.sum() >= 1:
        a = float(np.median(y[good]))
    for r in rows:
        r["used_in_fit"] = bool(good[rows.index(r)])
        r["residual_ms"] = 1e3 * (r["lag"] - (a + b * r["t_video"]))
    if MANUAL_LAG_S is not None:
        a, b = float(MANUAL_LAG_S), 0.0
        print("MANUAL_LAG_S is set: using lag %+.3f s, drift 0" % a)

    print("\n%-22s %10s %9s %8s %s" % ("trial", "t_video s", "lag s", "quality", "resid ms"))
    for r in rows:
        print("%-22s %10.1f %+9.3f %8.1f %+8.1f %s" % (r["rel"], r["t_video"], r["lag"], r["quality"],
              r["residual_ms"], "" if r["used_in_fit"] else "  (not used)"))
    print("\nFIT: lag(t_video) = %+.4f s %+.2f ppm * t   (%d of %d trials used)"
          % (a, b * 1e6, int(good.sum()), len(rows)))
    if good.sum() < 3:
        print("WARNING: fewer than 3 trials with a clear peak. Check the figure; set MANUAL_LAG_S if needed.")

    out = {"video": VIDEO, "video_t0_nominal_unix": t0_nom, "fps": fps,
           "lag_intercept_s": float(a), "lag_slope": float(b), "lag_global_s": float(lag_global),
           "trials": rows,
           "meaning": "PC unix time of video instant t = video_t0_nominal_unix + t + lag_intercept_s + lag_slope*t"}
    jp = os.path.join(OUT_DIR, "claude_wood_video_sync_offset.json")
    with open(jp, "w") as f:
        json.dump(out, f, indent=1)
    print("saved", jp)

    # ---- check figure
    fig, ax = plt.subplots(3, 1, figsize=(12, 10))
    ax[0].plot(lags, tz, lw=0.7)
    ax[0].axvline(lag_global, color="r", ls=":")
    ax[0].set_xlabel("lag (s) relative to the file-name time")
    ax[0].set_ylabel("summed xcorr (sd)")
    ax[0].set_title("1) all trials together: ONE clear peak expected")
    ax[1].scatter(x[good], y[good], c="k", s=15, label="used")
    ax[1].scatter(x[~good], y[~good], c="r", s=15, label="not used (weak / outlier)")
    xx = np.array([0, dur])
    ax[1].plot(xx, a + b * xx, "b-", lw=0.8, label="fit")
    ax[1].set_xlabel("video time (s)")
    ax[1].set_ylabel("per-trial lag (s)")
    ax[1].legend(fontsize=8)
    ax[1].set_title("2) per-trial lag: points on a line (slope = camera clock drift)")
    k = int(np.argmax(q))
    tr = trials[k]
    L = a + b * rows[k]["t_video"]
    tg = tr["g0"] + np.arange(tr["m_on"].size) * GRID_S
    iv = np.round((tg - t0_nom - L) / GRID_S).astype(int)
    ok = (iv >= 0) & (iv < v_on.size)
    ax[2].plot(tg[ok] - tr["start"], tr["m_on"][ok], lw=0.7, label="mixer contact mics (onset)")
    ax[2].plot(tg[ok] - tr["start"], -v_on[iv[ok]], lw=0.7, label="camera microphone (onset, flipped)")
    ax[2].set_xlabel("s from TRIAL_START of %s" % tr["rel"])
    ax[2].legend(fontsize=8)
    ax[2].set_title("3) best trial after alignment: the spikes must coincide (mirror image)")
    fig.tight_layout()
    pp = os.path.join(OUT_DIR, "claude_wood_video_sync_offset.png")
    fig.savefig(pp, dpi=110)
    print("saved", pp)


# ================================================================ STEP 2
def to_bgr(fig):
    fig.canvas.draw()
    rgba = np.asarray(fig.canvas.buffer_rgba())
    return cv2.cvtColor(rgba, cv2.COLOR_RGBA2BGR)


def with_gaps(t, y, max_dt=0.01):
    """insert NaN at holes so that the plot does not draw a straight line across them"""
    br = np.flatnonzero(np.diff(t) > max_dt)
    if br.size == 0:
        return t, y
    return np.insert(t, br + 1, np.nan), np.insert(y, br + 1, np.nan, axis=0)


def make_strip(T, side, t_a, t_b, H, pxps):
    """One long image of the side panel from t_a to t_b (unix s)."""
    nid = NIDAQ_LEFT if side == "L" else NIDAQ_RIGHT
    mix = MIXER_LEFT if side == "L" else MIXER_RIGHT
    w = int(round((t_b - t_a) * pxps))
    fig = plt.figure(figsize=(w / 100, H / 100), dpi=100, facecolor=BG)
    nrow = 4
    labels = []
    for r in range(nrow):
        ax = fig.add_axes([0, 1 - (r + 1) / nrow, 1, 1 / nrow])
        ax.set_facecolor(BG)
        ax.set_xlim(t_a, t_b)
        ax.axis("off")
        ax.axhline(0, color="#444444", lw=0.5)
        for tv, col in [(T["start"], "#33dd55"), (T["end"], "#ff4444")]:
            ax.axvline(tv, color=col, lw=1.2)
        if r < 3:
            labels.append("NIDAQ %s (%s)" % (nid[r], "xyz"[r]))
            if "acc" in T and nid[r] in T["acc"]["names"]:
                A = T["acc"]
                j = A["names"].index(nid[r])
                m = (A["t"] > t_a - 1) & (A["t"] < t_b + 1)
                if m.sum() < 100:
                    continue
                y = bandpass(A["x"][m, j], A["fs"], ACC_BAND)
                lim = 1.1 * np.percentile(np.abs(y), 99.9) + 1e-9
                tt, yy = with_gaps(A["t"][m], y)
                ax.plot(tt, yy, color=AXIS_COLORS[r], lw=0.6)
                ax.set_ylim(-lim, lim)
        else:
            labels.append("mixer " + ",".join(mix))
            if "mix" in T:
                M = T["mix"]
                cols = [M["names"].index(c) for c in mix if c in M["names"]]
                m = (M["t"] > t_a - 1) & (M["t"] < t_b + 1)
                if cols and m.sum() > 100:
                    Y = bandpass(M["x"][m][:, cols], M["fs"], MIX_BAND)
                    lim = 1.1 * np.percentile(np.abs(Y), 99.9) + 1e-9
                    tt, YY = with_gaps(M["t"][m], Y)
                    for c in range(YY.shape[1]):
                        ax.plot(tt, YY[:, c], color=AXIS_COLORS[c % 3], lw=0.5, alpha=0.8)
                    ax.set_ylim(-lim, lim)
    img = to_bgr(fig)
    plt.close(fig)
    if img.shape[:2] != (H, w):                       # matplotlib can round by 1 px
        img = cv2.resize(img, (w, H), interpolation=cv2.INTER_AREA)
    return img, labels


def crop(strip, t_a, pxps, t_now, W):
    cx = int(round((t_now - t_a) * pxps)) - W // 2
    H = strip.shape[0]
    out = np.full((H, W, 3), 17, dtype=np.uint8)
    a, b = max(cx, 0), min(cx + W, strip.shape[1])
    if b > a:
        out[:, a - cx:b - cx] = strip[:, a:b]
    return out


def draw_panel_text(p, labels, title):
    H = p.shape[0]
    rh = H // len(labels)
    for r, lab in enumerate(labels):
        cv2.putText(p, lab, (6, r * rh + 16), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (230, 230, 230), 1, cv2.LINE_AA)
        cv2.line(p, (0, r * rh), (p.shape[1], r * rh), (60, 60, 60), 1)
    cv2.putText(p, title, (6, H - 8), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)
    cv2.putText(p, "-%.1fs" % (WINDOW_S / 2), (6, H - 26), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (150, 150, 150), 1)
    cv2.putText(p, "+%.1fs" % (WINDOW_S / 2), (p.shape[1] - 50, H - 26), cv2.FONT_HERSHEY_SIMPLEX, 0.4,
                (150, 150, 150), 1)
    x = p.shape[1] // 2
    p[:, x:x + 2] = 255


def render_trial(rel, S, W, H, fps):
    T = load_trial(rel)
    t0n, a, b = S["video_t0_nominal_unix"], S["lag_intercept_s"], S["lag_slope"]
    # video time of the clip start (unix -> video: t_v = (unix - t0n - a) / (1 + b))
    u0 = T["start"] - PAD_S
    u1 = T["end"] + PAD_S
    tv0 = (u0 - t0n - a) / (1 + b)
    tv0 = max(0.0, round(tv0 * fps) / fps)            # snap to a frame
    tv1 = (u1 - t0n - a) / (1 + b)
    n_frames = int(round((tv1 - tv0) * fps))
    if n_frames <= 0:
        print("  %s: not inside the video, skipped" % rel)
        return None
    pxps = PANEL_W / WINDOW_S
    s_a = u0 - WINDOW_S
    s_b = u1 + WINDOW_S
    stripL, labL = make_strip(T, "L", s_a, s_b, H, pxps)
    stripR, labR = make_strip(T, "R", s_a, s_b, H, pxps)

    out_dir = os.path.join(OUT_DIR, "clips")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, rel.replace("/", "_") + ".mp4")
    OW = W + 2 * PANEL_W
    OW += OW % 2
    dec = subprocess.Popen(["ffmpeg", "-v", "error", "-ss", "%.4f" % tv0, "-i", VIDEO,
                            "-frames:v", str(n_frames), "-f", "rawvideo", "-pix_fmt", "bgr24", "-"],
                           stdout=subprocess.PIPE)
    enc = subprocess.Popen(["ffmpeg", "-v", "error", "-y",
                            "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", "%dx%d" % (OW, H), "-r", str(fps), "-i", "-",
                            "-ss", "%.4f" % tv0, "-t", "%.4f" % (n_frames / fps), "-i", VIDEO,
                            "-map", "0:v", "-map", "1:a:0?", "-c:v", "libx264", "-crf", str(CRF),
                            "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", out],
                           stdin=subprocess.PIPE)
    fb = W * H * 3
    frame_out = np.zeros((H, OW, 3), dtype=np.uint8)
    for k in range(n_frames):
        buf = dec.stdout.read(fb)
        if len(buf) < fb:
            break
        img = np.frombuffer(buf, dtype=np.uint8).reshape(H, W, 3).copy()
        tv = tv0 + k / fps
        u = t0n + tv + a + b * tv                     # PC time of this frame
        pL = crop(stripL, s_a, pxps, u, PANEL_W)
        pR = crop(stripR, s_a, pxps, u, PANEL_W)
        draw_panel_text(pL, labL, "LEFT tool")
        draw_panel_text(pR, labR, "RIGHT tool")
        rs = u - T["start"]
        inside = T["start"] <= u <= T["end"]
        cv2.putText(img, "%s   t = %+.2f s from START" % (rel, rs), (8, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.6,
                    (255, 255, 255), 2, cv2.LINE_AA)
        if inside:
            cv2.circle(img, (W - 18, 18), 8, (0, 0, 255), -1)
        frame_out[:, :PANEL_W] = pL
        frame_out[:, PANEL_W:PANEL_W + W] = img
        frame_out[:, PANEL_W + W:PANEL_W + W + PANEL_W] = pR
        enc.stdin.write(frame_out.tobytes())
    enc.stdin.close()
    enc.wait()
    dec.stdout.close()
    dec.wait()
    print("  %-22s %4d frames -> %s" % (rel, n_frames, out))
    return out


def cmd_render(args):
    jp = os.path.join(OUT_DIR, "claude_wood_video_sync_offset.json")
    if not os.path.isfile(jp):
        sys.exit("Run   python3 %s offset   first." % sys.argv[0])
    with open(jp) as f:
        S = json.load(f)
    if MANUAL_LAG_S is not None:
        S["lag_intercept_s"], S["lag_slope"] = float(MANUAL_LAG_S), 0.0
    W, H, fps, _ = probe_video()
    trials = args.trials or RENDER_TRIALS
    print("lag(t) = %+.4f s %+.2f ppm*t ; rendering %d trials" % (S["lag_intercept_s"], S["lag_slope"] * 1e6, len(trials)))
    made = {}
    for rel in trials:
        if not os.path.isdir(os.path.join(SUBJECT_ROOT, rel)):
            print("  %s: no converted data, skipped" % rel)
            continue
        o = render_trial(rel, S, W, H, fps)
        if o:
            made.setdefault(rel.split("/")[0], []).append(o)
    # one file per level (clips joined without re-encoding)
    for level, files in made.items():
        if len(files) < 2:
            continue
        lst = os.path.join(OUT_DIR, "clips", level + "_list.txt")
        with open(lst, "w") as f:
            for p in files:
                f.write("file '%s'\n" % p)
        out = os.path.join(OUT_DIR, level + ".mp4")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", out],
                       check=True)
        print("level file:", out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = ap.add_subparsers(dest="cmd", required=True)
    sp.add_parser("offset", help="measure the video-PC time offset")
    r = sp.add_parser("render", help="make the clips")
    r.add_argument("--trials", nargs="*", help="e.g. level_L3/rep_01 level_L3/rep_02 (default: all L1, L3, L4)")
    args = ap.parse_args()
    {"offset": cmd_offset, "render": cmd_render}[args.cmd](args)


if __name__ == "__main__":
    main()
