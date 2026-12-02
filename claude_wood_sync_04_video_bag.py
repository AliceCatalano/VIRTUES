#!/usr/bin/env python3
"""
claude_wood_sync_04_video_bag.py
================================
Timing check of the endoscope VIDEO rosbags and their overlap with the CSV
data of the matching trial.

WHY PYTHON AND NOT MATLAB
    A video bag is one SQLite file that can be 80+ GB. Each row of the
    'messages' table is one sensor_msgs/Image. We only need the first 12
    bytes of every image (the header timestamp), and Python's sqlite3
    'blobopen' can read those 12 bytes without loading the 6 MB frame.

WHAT IS MEASURED (per bag)
    bag time    = column messages.timestamp = when 'ros2 bag record'
                  RECEIVED the frame (PC clock)
    stamp time  = header.stamp inside the Image = set by the DeckLink camera
                  driver with this->now() when it got the frame
                  (~/acat_ws/src/hi_decklink_ros2/src/decklink_camera_driver.cpp:135)

    -> frame rate from header stamps, gaps (= dropped frames),
       latency = bag time - stamp time (should be small and positive if
       both are the same PC clock; large/negative would mean two clocks),
       and how the video time range overlaps the trial's events/CSV data.

HOW TO RUN (read-only; nothing is written next to the data)
    python3 claude_wood_sync_04_video_bag.py <path>
      <path> = one bag folder (contains metadata.yaml and *.db3), or any
               parent folder, e.g. recordings/subject_Racheal/videos
               (all bags below it are checked).
    Optional:
      --trial <folder>   trial folder with the CSVs to compare against.
                         If omitted, it is guessed from the path:
                         subject_X/videos/Baseline1/Level1/video_bag_*
                         -> subject_X/Baseline1/Level1
      --csv-out <file>   also write per-frame times (frame, bag_t, stamp_t)

ASSUMPTIONS
    V1 The Image message is serialised as little/big endian CDR, so bytes
       4..11 are header.stamp.sec (int32) and header.stamp.nanosec (uint32).
       This is how ROS2 stores sensor_msgs/Image (the header is the first field).
    V2 The camera node runs on the SAME PC as the recorder, so stamp and bag
       time use one clock. The script checks this: latency must be >= 0.
"""
import argparse
import csv
import os
import re
import sqlite3
import statistics
import struct
import sys
from datetime import datetime


def find_bag_dirs(path):
    """All folders below path (or path itself) that contain metadata.yaml + .db3."""
    out = []
    for root, dirs, files in os.walk(path):
        if "metadata.yaml" in files and any(f.endswith(".db3") for f in files):
            out.append(root)
    return sorted(out)


def read_frame_times(db_path):
    """Return list of (bag_time_s, stamp_time_s) for every message, in bag order."""
    # immutable=1 -> SQLite never writes anything (no lock / journal files)
    con = sqlite3.connect(f"file:{db_path}?mode=ro&immutable=1", uri=True)
    rows = con.execute("SELECT id, timestamp FROM messages ORDER BY timestamp").fetchall()
    out = []
    for msg_id, bag_ns in rows:
        with con.blobopen("messages", "data", msg_id, readonly=True) as blob:
            head = blob.read(12)
        # CDR encapsulation: byte 1 == 0x01 -> little endian, 0x00 -> big endian
        endian = "<" if head[1] == 1 else ">"
        sec, nsec = struct.unpack(endian + "iI", head[4:12])
        out.append((bag_ns / 1e9, sec + nsec / 1e9))
    con.close()
    return out


def csv_first_last(csv_file, time_col):
    """First and last value of a column in a (possibly huge) CSV, reading only 2 lines."""
    with open(csv_file, "rb") as f:
        header = f.readline().decode().strip().split(",")
        first = f.readline().decode().strip().split(",")
        f.seek(0, os.SEEK_END)
        size = f.tell()
        f.seek(max(0, size - 65536))
        last = f.read().decode(errors="ignore").strip().splitlines()[-1].split(",")
    if time_col not in header:
        return None
    k = header.index(time_col)
    # the 'accel' column of gsr.csv contains commas inside quotes; we only use
    # accel.csv / events.csv here, which have no quoted fields
    return float(first[k]), float(last[k])


def read_events(trial):
    f = os.path.join(trial, "events.csv")
    ev = []
    if not os.path.isfile(f):
        return ev
    with open(f) as fh:
        for row in csv.DictReader(fh):
            m = re.match(r"^(.*?)[ _]?(\d{9,10}\.\d+)\s*$", row["data"])
            if m:
                ev.append((m.group(1).strip(), float(m.group(2))))
    return ev


def guess_trial(bag_dir):
    """subject_X/videos/<rel>/video_bag_* -> subject_X/<rel>"""
    parts = os.path.normpath(bag_dir).split(os.sep)
    if "videos" not in parts:
        return None
    i = parts.index("videos")
    trial = os.sep.join(parts[:i] + parts[i + 1:-1])
    return trial if os.path.isdir(trial) else None


def fmt(t):
    return datetime.fromtimestamp(t).strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]


def pct(x, p):
    x = sorted(x)
    return x[min(len(x) - 1, max(0, round(p / 100 * len(x)) - 1))]


def analyse(bag_dir, trial, csv_out):
    print("=" * 78)
    print(f"BAG   {bag_dir}")
    dbs = sorted(f for f in os.listdir(bag_dir) if f.endswith(".db3"))
    frames = []
    for db in dbs:
        frames += read_frame_times(os.path.join(bag_dir, db))
    if len(frames) < 2:
        print(f"  {len(frames)} frames -> empty bag, nothing to check")
        return
    bag_t = [b for b, s in frames]
    stamp = [s for b, s in frames]
    n = len(frames)
    dur = stamp[-1] - stamp[0]
    dts = [b - a for a, b in zip(stamp, stamp[1:])]
    dt_med = statistics.median(dts)
    gaps = [d for d in dts if d > 1.5 * dt_med]
    missing = sum(round(d / dt_med) - 1 for d in gaps)
    backward = sum(1 for d in dts if d <= 0)
    lat = [b - s for b, s in frames]

    print(f"  frames {n}, stamps {fmt(stamp[0])} -> {fmt(stamp[-1])}  ({dur:.2f} s)")
    print(f"  mean rate {(n - 1) / dur:.2f} fps, median-interval rate {1 / dt_med:.2f} fps")
    print(f"  interval p1/median/p99/max : {pct(dts,1)*1e3:.1f} / {dt_med*1e3:.1f} / "
          f"{pct(dts,99)*1e3:.1f} / {max(dts)*1e3:.1f} ms")
    print(f"  gaps > 1.5x median: {len(gaps)}  -> ~{missing} frames missing "
          f"({100 * missing / (n + missing):.1f} %), backward stamps: {backward}")
    print(f"  latency bag-stamp min/median/p99/max : {min(lat)*1e3:.1f} / "
          f"{statistics.median(lat)*1e3:.1f} / {pct(lat,99)*1e3:.1f} / {max(lat)*1e3:.1f} ms")
    if min(lat) < 0:
        print("  !! negative latency: camera stamp and bag clock are NOT the same clock (assumption V2 broken)")
    if (n - 1) / dur < 0.9 / dt_med:
        print("  !! mean rate clearly below the nominal rate -> frames are being dropped (queue depth 1 in the driver)")

    if trial:
        print(f"TRIAL {trial}")
        ev = read_events(trial)
        for lbl, t in ev:
            inside = stamp[0] <= t <= stamp[-1]
            print(f"  event {lbl:<28s} {fmt(t)}  video {'COVERS' if inside else 'does NOT cover'} it"
                  f"  (event - video start = {t - stamp[0]:+.2f} s)")
        acc = os.path.join(trial, "accel.csv")
        if os.path.isfile(acc):
            fl = csv_first_last(acc, "pc_time")
            if fl:
                a0, a1 = fl
                ov = min(a1, stamp[-1]) - max(a0, stamp[0])
                print(f"  NIDAQ data  {fmt(a0)} -> {fmt(a1)}")
                print(f"  video start - NIDAQ start = {stamp[0] - a0:+.2f} s, "
                      f"video end - NIDAQ end = {stamp[-1] - a1:+.2f} s, overlap = {max(0, ov):.2f} s")
                if ov <= 0:
                    print("  !! video and sensor data do NOT overlap in time")
    else:
        print("TRIAL (no matching trial folder found; use --trial)")

    if csv_out:
        new = not os.path.isfile(csv_out)
        with open(csv_out, "a", newline="") as fh:
            w = csv.writer(fh)
            if new:
                w.writerow(["bag", "frame", "bag_time_s", "stamp_time_s"])
            for i, (b, s) in enumerate(frames):
                w.writerow([bag_dir, i, f"{b:.9f}", f"{s:.9f}"])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("path")
    ap.add_argument("--trial", default=None)
    ap.add_argument("--csv-out", default=None)
    args = ap.parse_args()
    if sys.version_info < (3, 11):
        sys.exit("Python >= 3.11 needed (sqlite3 blobopen)")
    bags = find_bag_dirs(args.path)
    if not bags:
        sys.exit(f"no bag folders (metadata.yaml + .db3) under {args.path}")
    for b in bags:
        analyse(b, args.trial or guess_trial(b), args.csv_out)


if __name__ == "__main__":
    main()
