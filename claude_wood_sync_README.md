# claude_wood_sync — are the VIRTUES data streams synchronised?

New, read-only scripts. They do not change any existing code or data.
They read the raw CSVs in `recordings/` (not the `.mat` files), because only
the CSVs still contain both timestamps of every sample.

| File | What it does | Run time |
|---|---|---|
| `claude_wood_sync_analyze_trial.m` | Function: all timing metrics for one trial folder (used by 01 and 02) | – |
| `claude_wood_sync_01_inspect_trial.m` | One trial: printed report with verdicts + 4 figures | ~1 min |
| `claude_wood_sync_02_scan_all_trials.m` | All trials: one CSV table + overview figures; can be stopped and resumed | hours (set `SUBJECTS` to try 1–2 first) |
| `claude_wood_sync_03_accel_vs_audio_xcorr.m` | Physical check: NIDAQ vs mixer lag from the vibration signals themselves | ~1–2 min |
| `claude_wood_sync_04_video_bag.py` | Endoscope video bags: fps, dropped frames, overlap with the trial | ~1 min per big bag |

Suggested order: 01 on `subject_s20N/Test3` → 01 on `subject_Rachael/Test1` → 03 on the same two → 02 on everything → 04 on `subject_Racheal/videos`.

```bash
python3 claude_wood_sync_04_video_bag.py recordings/subject_Racheal/videos
```

---

## 1. How the timestamps are created (from the ROS2 code in `~/acat_ws/src/multi_recording`)

The recorder (`unified_recorder_node.py`) subscribes to every topic. For every
message it stores `recording_time = self.get_clock().now()`, which is the **PC clock when
the message arrived**. Every sensor node also writes its own time into the
message. So each CSV row has two times:

```
d = recording_time - source_time = (PC clock - source clock) + transport latency
                                     \_____ clock offset ____/   \__ always >= 0 __/
```

Latency can never be negative, so **the smallest values of d are the clock offset**.
The scripts use the 1st percentile (robust to a single bad row). The spread
above that is latency/jitter. If the lower edge of `d` slopes over time, one
clock is drifting relative to the other (reported in ppm; 1 ppm = 3.6 ms/hour).

| Stream | Source column | What that clock really is (node file) | What `convert2mat.m` uses |
|---|---|---|---|
| NIDAQ accel + force | `pc_time` | PC `time.time()` right after each 300-sample read, back-dated by 1/3000 s per sample (`accelerometer_node.py`) | `pc_time` |
| Audio mixer | `pc_time` | `unix_offset + inputBufferAdcTime`. The node assumes ADC time starts at 0, but on Linux it is seconds since boot, so `pc_time` is ahead of unix time by roughly the PC uptime (`audio_recording_node.py`) | `pc_time + median(recording_time - pc_time)` |
| GSR Shimmer | `pc_time` (+ `timestamp`) | PC `time.time()` when the Bluetooth frame was parsed. `timestamp` = Shimmer crystal ticks at 32768 Hz (`shimmer_node.py`) | `pc_time` (first 5 rows dropped) |
| Eye Neon | `timestamp_unix_seconds` (= `pc_timestamp`, same value) | **clock of the Neon companion phone** (`udp_sender.py`) | `timestamp_unix_seconds` |
| Events | the number inside `data` | PC `time.time()` when the event was created. Orchestrator events are sent by starting a new `ros2 topic pub --once` process, which takes about 1 s (`orchestrator.py`, `send_sync_event`) | `recording_time` (arrival) |
| Video | `header.stamp` / bag timestamp | DeckLink driver `now()` / rosbag receive time | not converted |

"Synchronised" here means that after `convert2mat.m`, the same real-world
instant has the same `time_rel` in every stream.

## 2. What each check means

**Eye (most important).** `eye_misplacement_s = -(1st percentile of d)` is how
far convert2mat puts eye data from where it really happened (+ = too late).
Any offset between phone and PC clock goes straight into the eye data.
*Preliminary look (first row of the first eye.csv per subject only, which includes
latency):* the offset goes −0.02 → −3.1 s across s13H…s48N, jumping back near 0
at s16N, s31H and s39N. That pattern looks like a clock that drifts and is
re-synced from time to time. In the Nov 2026 recordings (Racheal/Rachael)
it is **+36.5 s**. Script 02 measures it properly for every trial.

**Events.** Delay = `recording_time - embedded time`. A value of about 1–2 s for
START/END events means convert2mat puts trial start/end that much too late.
Spacebar events come from a running node and should be about 0. Missing END
events are reported.

**NIDAQ.** The hardware clock is exactly 3000 Hz, so `pc_time` minus an ideal
3000 Hz clock should be flat. Steps mean lost samples (DAQ overflow −200279
is only logged as a warning). Batch-boundary deviation = jitter of `time.time()`
at each read. Backward steps mean overlapping time stamps.

**Audio.** Same lost-sample checks. `audio_c2m_bias_ms = median(d) - p1(d)` is a
lower bound on how late convert2mat puts audio, because it corrects with the
median, which includes the typical transport latency. Script 03 checks this
physically.

**GSR.** `pc_time` is fitted against the Shimmer hardware clock. The remainder is
Bluetooth delivery jitter, which is the timing error of using `pc_time`.
Packets missing from the hardware counter are counted as dropped.

**Coverage.** Each stream's first and last sample (in corrected PC time) vs the
START/END events: does every stream actually cover the trial?

**Script 03.** Band-pass 80–1000 Hz → rectify → sum all channels → envelope, then
sliding cross-correlation. This gives the real NIDAQ–audio lag and any drift,
independent of any timestamp.

**Script 04.** Frame rate, dropped frames, stamp-to-bag latency, and whether the
video covers the trial's events and NIDAQ data.

## 3. Assumptions — please check these

| # | Assumption | How to check / what breaks if wrong |
|---|---|---|
| A1 | NIDAQ runs at exactly 3000 Hz | `SAMPLE_RATE` in `accelerometer_node.py`. If different, lost-sample counts are wrong |
| A2 | Audio is published at exactly 3000 Hz, mixer native rate is a multiple that gives integer blocks (48 kHz → 32 samples/block) | If native rate is 44.1 kHz, `resample_poly` per 512-block gives non-integer lengths and timestamps would drift; script 01 shows it as lost/extra samples |
| A3 | Shimmer counter = 32768 Hz | `gsr_fs_hw` should come out ≈ 10.0 Hz (32768/3277 = 9.9997) |
| A4 | Minimum transport latency is a few ms, so p1(d) ≈ clock offset | For eye over Wi-Fi the minimum might be 5–20 ms. That is negligible compared with seconds, but it sets the resolution of the eye check |
| A5 | All ROS nodes and the recorder run on the same PC, so they share one clock | If the PC clock is stepped (NTP) during a trial, script 01 shows negative latency |
| A6 | Audio `pc_time` is uptime-based | Script 01 prints "ahead of unix by X h". X should be a plausible uptime and the same within one PC boot |
| A7 | The mixer channels pick up the same mechanical events as the NIDAQ accelerometers | Script 03 Fig 2. If correlations stay low, script 03 cannot judge the trial |
| A8 | `header.stamp` is the first field of the Image CDR (bytes 4–11) | Script 04 would print absurd dates if wrong |
| V2 | Camera node runs on the same PC as the bag recorder | Script 04 flags negative latency |

Not covered: eye and GSR have no shared physical signal with the other streams.
For them only the clock evidence above is available. A real check would need a
shared physical event, e.g. a tap on the instrument while looking at a flash.

## 5. After the first full scan (2480 trials)

- The README's "preliminary look" used one row per subject. The scripts use the 1st percentile of all
  rows. For s20N/Test3 the full-trial value (0.359 s) and the first-row value (0.344 s) agree.
- GSR now drops the first 5 rows (Shimmer still connecting), like `convert2mat.m`. Before this, they
  produced the absurd GSR maxima (67 s jitter, 272k "dropped" packets).
- 4 trials crashed in `window_min` because of backward time steps. Fixed.
- **Almost every trial has a 1–4 s hole of nearly the same length in NIDAQ and in audio.**
  Two explanations need opposite corrections: (A) the recorder dropped messages (queue = 1 s at
  3000 msg/s) and the timestamps are fine, or (B) the NIDAQ read loop stalled, nothing was lost, but
  later timestamps are too late. `claude_wood_sync_05_gap_forensics.m` decides this for one trial.
  The scan now also records where each gap is and whether NIDAQ batches are complete.
- Events: the START delay ranges from 0.7 to 3.7 s and changes from event to event, so it cannot be
  corrected with a constant. The time written inside the event is exact and should be used instead.

## 6. Corrections in `claude_wood_convert2mat_synced.m` (and the evidence)

Output goes to `~/Desktop/Virtues_Data_synced/`. It has the same structs, fields and folder layout as
`convert2mat.m`, plus `sync_info.mat` per trial and `claude_wood_sync_corrections.csv`.
Compare old and new with `claude_wood_sync_09_compare_old_new.m`.

| Stream | Correction | Evidence |
|---|---|---|
| Events | time written inside the event text | scan: recording_time 0.7–3.7 s late, varies per event |
| NIDAQ/force | `pc_time − k·0.1 s`, k per trial | 06: lag = 7 + 100·k ms (98% within ±3 ms); 17% of trials k > 0 |
| Audio | `pc_time + p1 offset + residual lag (~7 ms)` | 06; test: NIDAQ–audio 8 ms |
| Eye | phone time + p1 offset − 6 ms; duplicates removed | test: IMU (phone) +37.013 s vs stream estimate +36.982 s; same samples as phone recording (0 px, <0.7 ms) |
| GSR | Shimmer hardware clock mapped to PC | scan: Bluetooth jitter up to seconds in 116 trials |

Not correctable, so only reported: eye samples dropped by the Neon `simple` API (`deque(maxlen=1)`,
median 81% kept); NIDAQ/audio stopping early in long trials; recorder holes (mostly after END).

## 4. Things noticed while reading (not fixed, for you to judge)

- `recordings/subject_Racheal/Baseline1/Level1`: TRIAL_START at 16:55:01, but accel data only
  starts 16:57:26 and covers about 4 s. There is no TRIAL_END, and the video bag in
  `videos/Baseline1/Level1` ends at 16:53:41, before that trial started.
- The video bag `video_bag_20261125_163754`: 13620 frames in 946 s ≈ 14.4 fps, while the
  resting-state bags are about 25 fps, which suggests dropped frames (driver queue depth 1).
- Mixer channel names changed: old subjects `ch12,13,14,16,17,18`, Nov 2026 `ch11,12,13,14,16,17`.
  `Accel_NidaqAudio_plot.m` maps `zR = ch17` (same as `yR`).
