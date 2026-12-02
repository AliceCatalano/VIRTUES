function [R, TS] = claude_wood_sync_analyze_trial(trial_folder, opts)
%CLAUDE_WOOD_SYNC_ANALYZE_TRIAL  Timing / synchronisation metrics for ONE trial folder.
%
%   [R, TS] = claude_wood_sync_analyze_trial(trial_folder)
%   [R, TS] = claude_wood_sync_analyze_trial(trial_folder, opts)
%
%   Reads the RAW CSVs written by the ROS2 unified_recorder_node
%   (accel.csv, audio.csv, gsr.csv, eye.csv, events.csv) and measures, for
%   every stream, how its timestamps relate to the PC clock.
%   It does NOT modify anything and does NOT use the .mat files.
%
%   Used by:  claude_wood_sync_01_inspect_trial.m   (one trial, verbose + plots)
%             claude_wood_sync_02_scan_all_trials.m (all trials, summary table)
%   Full explanation of the reasoning: claude_wood_sync_README.md
%
% -------------------------------------------------------------------------
% THE KEY IDEA (read this first)
% -------------------------------------------------------------------------
% Every row of every CSV has TWO times:
%
%   source time  s  = the stamp written by the sensor node (column differs
%                     per stream, see table below)
%   arrival time a  = 'recording_time' = the recorder node's PC wall clock
%                     (get_clock().now()) when the message ARRIVED
%                     (see ~/acat_ws/src/multi_recording/multi_recording/
%                      unified_recorder_node.py, function _append)
%
%   d = a - s = (PC clock - source clock)  +  transport latency
%                \_______ offset ______/      \___ always >= 0 ___/
%
% Because latency can never be negative, the SMALLEST values of d (we use
% the 1st percentile, robust to a single outlier) are the best estimate of
% the clock offset. The median of d is "offset + typical latency".
%
%   stream  source column            source clock (from the ROS2 code)
%   ------  -----------------------  -------------------------------------------
%   accel   pc_time                  PC time.time() taken right after reading a
%                                    300-sample DAQ batch, back-dated at 3000 Hz
%   audio   pc_time                  PortAudio inputBufferAdcTime + unix offset.
%                                    On Linux this is seconds-since-boot based,
%                                    so it is NOT unix time (huge offset).
%   gsr     pc_time  (+ timestamp)   PC time.time() when the Bluetooth packet
%                                    was parsed; 'timestamp' = Shimmer hardware
%                                    tick counter (32768 Hz crystal)
%   eye     timestamp_unix_seconds   clock of the Neon COMPANION PHONE
%   events  number inside 'data'     PC time.time() when the event was created
%                                    (orchestrator / spacebar node)
%
% -------------------------------------------------------------------------
% OUTPUT
% -------------------------------------------------------------------------
%   R  : flat struct of scalar metrics (one table row in the scan script).
%        Every field name is prefixed by the stream. All "_ms" fields are
%        milliseconds, all "_s" fields are seconds. NaN = not available.
%   TS : time series for plotting (only filled if opts.keep_timeseries).
%
%   The most important fields:
%   eye_misplacement_s     how far convert2mat.m puts eye data away from its
%                          true PC time.  + = eye appears LATER than reality,
%                          - = eye appears EARLIER.  (= -eye_offset_p1_s)
%   events_<label>_delay_s how late convert2mat.m (which uses recording_time)
%                          places each event compared with when it was sent.
%   audio_c2m_bias_ms      LOWER BOUND of how late convert2mat.m places audio
%                          (it uses the median of d instead of the minimum).
%   accel_est_lost_samples samples missing from the NIDAQ stream (estimated
%                          from total time span vs. sample count at 3000 Hz).
%   gsr_pc_jitter_p99_ms   error of using GSR pc_time (Bluetooth arrival)
%                          instead of the Shimmer hardware clock.
%
% -------------------------------------------------------------------------
% ASSUMPTIONS (please check them - see README section "Assumptions")
% -------------------------------------------------------------------------
%  A1 NIDAQ runs at exactly 3000 Hz (hardware clock; accelerometer_node.py).
%  A2 audio is published at exactly 3000 Hz (audio_recording_node.py).
%  A3 Shimmer timestamp ticks at 32768 Hz.
%  A4 Minimum transport latency is small (a few ms) compared with the
%     effects we look for, so 1st percentile of d ~= clock offset.
%  A5 The recorder's 'recording_time' and time.time() in the sensor nodes
%     are the same PC clock (all nodes run on the same PC).

if nargin < 2, opts = struct(); end
opts = set_default(opts, 'keep_timeseries', false);
opts = set_default(opts, 'fs_accel', 3000);        % A1
opts = set_default(opts, 'fs_audio', 3000);        % A2
opts = set_default(opts, 'shimmer_tick_hz', 32768);% A3
opts = set_default(opts, 'env_win_s', 5);          % window for lower-envelope drift fits
opts = set_default(opts, 'max_plot_points', 200000);
opts = set_default(opts, 'gsr_skip_rows', 5);      % Shimmer start-up rows (unusable)
opts = set_default(opts, 'gap_s', 0.05);           % a time step longer than this counts as a "gap"

R  = struct();
TS = struct();
R.folder = string(trial_folder);

% =========================================================================
% 1) EVENTS  -> trial window (start / end) in true PC time
% =========================================================================
% events.csv: column 'data' like "TRIAL_START 1795622101.6839087" or
% "[Publisher] event_spacebar_1777823331.3995044". The number is the PC
% time.time() when the event was CREATED. 'recording_time' is when the
% recorder RECEIVED it. Orchestrator events are sent with a fresh
% 'ros2 topic pub --once' process (orchestrator.py, send_sync_event), whose
% start-up + DDS discovery adds a delay; convert2mat.m uses recording_time.
R.events_n          = 0;
R.events_list       = "";
R.t_start_event     = NaN;   % unix s, embedded (true) time of first *START* event
R.t_end_event       = NaN;   % unix s, embedded (true) time of last  *END*   event
R.events_start_delay_s = NaN;
R.events_end_delay_s   = NaN;
R.events_spacebar_delay_med_s = NaN;
R.events_n_spacebar = 0;

f = fullfile(trial_folder, 'events.csv');
if isfile(f)
    T = read_cols(f, {'data', 'recording_time'});
    if ~isempty(T) && ismember('data', T.Properties.VariableNames)
        n = height(T);
        lbl = strings(n,1); t_emb = nan(n,1);
        for i = 1:n
            tok = regexp(char(T.data(i)), '^(.*?)[ _]?(\d{9,10}\.\d+)\s*$', 'tokens', 'once');
            if ~isempty(tok)
                lbl(i)   = strtrim(string(tok{1}));
                t_emb(i) = str2double(tok{2});
            else
                lbl(i) = string(T.data(i));
            end
        end
        a     = T.recording_time;
        delay = a - t_emb;                       % >0 : arrival later than creation
        R.events_n = n;
        R.events_list = strjoin(compose("%s(%+.3fs)", lbl, delay), "; ");

        is_start = contains(lbl, "START") & ~isnan(t_emb);
        is_end   = contains(lbl, "END")   & ~isnan(t_emb);
        is_space = contains(lbl, "spacebar");
        if any(is_start)
            k = find(is_start, 1, 'first');
            R.t_start_event = t_emb(k);  R.events_start_delay_s = delay(k);
        end
        if any(is_end)
            k = find(is_end, 1, 'last');
            R.t_end_event = t_emb(k);    R.events_end_delay_s = delay(k);
        end
        R.events_n_spacebar = sum(is_space);
        if any(is_space), R.events_spacebar_delay_med_s = median(delay(is_space), 'omitnan'); end

        TS.events.label = lbl; TS.events.t_emb = t_emb; TS.events.t_arr = a;
    end
end

% =========================================================================
% 2) ACCEL / FORCE (NIDAQ)  - accel.csv, source = pc_time
% =========================================================================
% accelerometer_node.py reads 300 samples, takes time.time() ONCE, and
% back-dates the 300 samples by 1/3000 s each. So inside a batch the step
% is exactly 1/3000 s; at batch boundaries the step shows the jitter of
% the read time. If the DAQ buffer overflowed (error -200279, only a
% warning in the node) samples are lost and the total time span becomes
% longer than (N-1)/3000.
R = add_empty(R, 'accel', {'n','span_s','fs_eff','excess_s','est_lost_samples', ...
    'n_backward','max_step_ms','bnd_dev_p1_ms','bnd_dev_med_ms','bnd_dev_p99_ms', ...
    'resid_range_ms','lat_min_ms','lat_p1_ms','lat_med_ms','lat_p99_ms','lat_max_ms', ...
    'first_t','last_t'});
f = fullfile(trial_folder, 'accel.csv');
if isfile(f)
    T = read_cols(f, {'pc_time', 'recording_time'});
    if ismember('pc_time', T.Properties.VariableNames) && height(T) > 10
        s = T.pc_time;  a = T.recording_time;  fs = opts.fs_accel;  n = numel(s);
        R.accel_n       = n;
        R.accel_span_s  = s(end) - s(1);
        R.accel_fs_eff  = (n-1) / R.accel_span_s;
        R.accel_excess_s = R.accel_span_s - (n-1)/fs;        % >0 : time passed with no samples
        R.accel_est_lost_samples = round(R.accel_excess_s * fs);
        dt = diff(s);
        R.accel_n_backward = sum(dt <= 0);
        R.accel_max_step_ms = max(dt) * 1e3;
        dev = dt - 1/fs;                                       % 0 inside a batch
        bnd = abs(dev) > 1e-6;                                 % batch boundaries
        if any(bnd)
            R.accel_bnd_dev_p1_ms  = pct(dev(bnd), 1)  * 1e3;  % negative = overlap / time went back
            R.accel_bnd_dev_med_ms = median(dev(bnd))  * 1e3;
            R.accel_bnd_dev_p99_ms = pct(dev(bnd), 99) * 1e3;
        end
        % residual vs. an ideal 3000 Hz clock started at the first sample.
        % Flat = perfect. Slow slope = DAQ crystal vs PC clock. Steps = lost samples.
        resid = s - (s(1) + (0:n-1)'/fs);
        R.accel_resid_range_ms = (max(resid) - min(resid)) * 1e3;
        % GAPS: where is the biggest jump and how many are there?
        gi = dt > opts.gap_s;
        R.accel_n_gaps = sum(gi);
        R.accel_gap_total_s = sum(dt(gi));
        [~, j] = max(dt);  R.accel_max_step_t = s(j);         % unix time where it starts
        % BATCH COMPLETENESS: the node always publishes 300 samples per read.
        % Between two batch boundaries there must be exactly 300 rows.
        % Fewer rows = messages were DROPPED (recorder queue overflow) ->
        % real data loss, timestamps of the remaining rows still correct.
        % All batches complete + a time jump = the read loop stalled ->
        % NO data lost, but later timestamps are too LATE (see README sec. 5).
        seg = diff(find(bnd));
        R.accel_n_incomplete_batches = sum(seg ~= 300);
        R.accel_rows_missing_in_batches = sum(max(0, 300 - seg(seg < 300)));
        if ~isempty(a)
            lat = a - s;                                       % same PC clock -> pure latency
            R.accel_lat_min_ms = min(lat)*1e3;   R.accel_lat_p1_ms  = pct(lat,1)*1e3;
            R.accel_lat_med_ms = median(lat)*1e3; R.accel_lat_p99_ms = pct(lat,99)*1e3;
            R.accel_lat_max_ms = max(lat)*1e3;
        end
        R.accel_first_t = s(1);  R.accel_last_t = s(end);     % already PC time
        if opts.keep_timeseries
            k = decim_idx(n, opts.max_plot_points);
            TS.accel.t_pc = s(k); TS.accel.d = a(k) - s(k); TS.accel.resid = resid(k);
            TS.accel.bnd_dev = dev(bnd);
        end
    end
end

% =========================================================================
% 3) AUDIO (mixer)  - audio.csv, source = pc_time (NOT unix time!)
% =========================================================================
% audio_recording_node.py: pc_time = unix_offset + time_info.inputBufferAdcTime.
% The node assumes inputBufferAdcTime starts at 0 when the stream opens;
% with ALSA it is the system monotonic clock (seconds since boot), so
% pc_time is ahead of unix time by roughly the PC uptime at stream open.
% convert2mat.m repairs this with  t = pc_time + MEDIAN(recording_time - pc_time).
% The median includes the typical transport latency, so audio is shifted
% LATE by (median - minimum) of d. We report that as audio_c2m_bias_ms.
R = add_empty(R, 'audio', {'n','span_s','fs_eff','excess_s','est_lost_samples', ...
    'n_backward','n_gaps','max_step_ms','pc_minus_unix_s','offset_p1_s', ...
    'c2m_bias_ms','lat_spread_p99_ms','drift_ppm','first_t','last_t','channels'});
f = fullfile(trial_folder, 'audio.csv');
if isfile(f)
    T = read_cols(f, {'pc_time', 'recording_time'});
    hdr = read_header(f);
    R.audio_channels = strjoin(hdr(startsWith(hdr, 'ch')), ',');
    if all(ismember({'pc_time','recording_time'}, T.Properties.VariableNames)) && height(T) > 10
        s = T.pc_time;  a = T.recording_time;  fs = opts.fs_audio;  n = numel(s);
        d = a - s;
        R.audio_n      = n;
        R.audio_span_s = s(end) - s(1);
        R.audio_fs_eff = (n-1) / R.audio_span_s;
        R.audio_excess_s = R.audio_span_s - (n-1)/fs;
        R.audio_est_lost_samples = round(R.audio_excess_s * fs);
        dt = diff(s);
        R.audio_n_backward = sum(dt <= 0);
        R.audio_n_gaps     = sum(dt > 1.5/fs);
        R.audio_max_step_ms = max(dt) * 1e3;
        gi = dt > opts.gap_s;
        R.audio_n_gaps50 = sum(gi);
        R.audio_gap_total_s = sum(dt(gi));
        [~, j] = max(dt);  R.audio_max_step_t = s(j) + pct(d, 1);   % in PC time
        R.audio_offset_p1_s    = pct(d, 1);               % best estimate of (PC - audio clock)
        R.audio_pc_minus_unix_s = -R.audio_offset_p1_s;   % ~ PC uptime at stream open (hypothesis)
        R.audio_c2m_bias_ms    = (median(d) - pct(d,1)) * 1e3;
        R.audio_lat_spread_p99_ms = (pct(d,99) - pct(d,1)) * 1e3;
        R.audio_drift_ppm      = envelope_drift_ppm(s, d, opts.env_win_s);
        t_true = s + R.audio_offset_p1_s;                  % audio in PC time (min-latency estimate)
        R.audio_first_t = t_true(1);  R.audio_last_t = t_true(end);
        if opts.keep_timeseries
            k = decim_idx(n, opts.max_plot_points);
            TS.audio.t_pc = t_true(k); TS.audio.d = d(k) - R.audio_offset_p1_s;  % latency above minimum
            TS.audio.resid = s(k) - (s(1) + (k-1)/fs);
        end
    end
end

% =========================================================================
% 4) GSR (Shimmer)  - gsr.csv, source = pc_time (PC arrival), plus hw ticks
% =========================================================================
% pc_time is taken when the PC parses the Bluetooth frame, so it contains
% Bluetooth delivery jitter (frames often arrive in bursts). The Shimmer
% 'timestamp' column is the device crystal and is the "true" sampling time.
% Model: pc_time = offset + (1+drift)*hw_time + latency, latency >= 0.
% We fit the line through the lower envelope and call the rest "jitter".
R = add_empty(R, 'gsr', {'n','span_s','fs_hw','n_dropped','n_hw_backward', ...
    'clock_drift_ppm','pc_jitter_med_ms','pc_jitter_p99_ms','pc_jitter_max_ms', ...
    'frac_burst','lat_min_ms','lat_med_ms','first_t','last_t'});
f = fullfile(trial_folder, 'gsr.csv');
if isfile(f)
    T = read_cols(f, {'pc_time', 'recording_time', 'timestamp'});
    % The first rows are written while the Shimmer is still connecting and
    % are unusable (same rule as convert2mat.m, which drops 5 rows).
    T(1:min(opts.gsr_skip_rows, height(T)), :) = [];
    if all(ismember({'pc_time','timestamp'}, T.Properties.VariableNames)) && height(T) > 10
        s = T.pc_time;  hw = T.timestamp;  n = numel(s);
        R.gsr_n = n;  R.gsr_span_s = s(end) - s(1);
        dh = diff(hw);
        nominal = median(dh(dh > 0));
        R.gsr_fs_hw = opts.shimmer_tick_hz / nominal;
        R.gsr_n_hw_backward = sum(dh <= 0);
        big = dh > 1.5*nominal;
        R.gsr_n_dropped = sum(round(dh(big)/nominal) - 1);   % missing packets
        hw_s = (hw - hw(1)) / opts.shimmer_tick_hz;
        x = s - hw_s;                                        % offset + drift*hw_s + latency
        [tc, xmin] = window_min(hw_s, x, max(opts.env_win_s, 10));
        if numel(tc) >= 3
            p = polyfit(tc, xmin, 1);
        else
            p = [0, min(x)];
        end
        R.gsr_clock_drift_ppm = p(1) * 1e6;
        jit = x - polyval(p, hw_s);                         % how late pc_time is vs hw clock
        jit = jit - min(jit);                               % make the minimum 0
        R.gsr_pc_jitter_med_ms = median(jit) * 1e3;
        R.gsr_pc_jitter_p99_ms = pct(jit, 99) * 1e3;
        R.gsr_pc_jitter_max_ms = max(jit) * 1e3;
        R.gsr_frac_burst = mean(diff(s) < 0.2/R.gsr_fs_hw);  % packets arriving almost together
        if ismember('recording_time', T.Properties.VariableNames)
            lat = T.recording_time - s;
            R.gsr_lat_min_ms = min(lat)*1e3;  R.gsr_lat_med_ms = median(lat)*1e3;
        end
        R.gsr_first_t = s(1);  R.gsr_last_t = s(end);
        if opts.keep_timeseries
            TS.gsr.t_pc = s; TS.gsr.jitter = jit; TS.gsr.hw_s = hw_s;
            if ismember('recording_time', T.Properties.VariableNames), TS.gsr.d = T.recording_time - s; end
        end
    end
end

% =========================================================================
% 5) EYE (Neon)  - eye.csv, source = timestamp_unix_seconds (PHONE clock)
% =========================================================================
% udp_sender.py writes gaze_data.timestamp_unix_seconds into BOTH
% 'pc_timestamp' and 'timestamp_unix_seconds' - both are the phone's clock,
% despite the name. convert2mat.m uses this directly, so any offset between
% the phone clock and the PC clock moves the eye data relative to all
% other streams.
R = add_empty(R, 'eye', {'n','span_s','fs_eff','n_gaps','max_gap_s','n_backward', ...
    'offset_p1_s','offset_med_s','lat_spread_p99_ms','misplacement_s','drift_ppm', ...
    'first_t','last_t'});
f = fullfile(trial_folder, 'eye.csv');
if isfile(f)
    T = read_cols(f, {'timestamp_unix_seconds', 'recording_time'});
    if all(ismember({'timestamp_unix_seconds','recording_time'}, T.Properties.VariableNames)) && height(T) > 10
        s = T.timestamp_unix_seconds;  a = T.recording_time;  n = numel(s);
        d = a - s;
        R.eye_n = n;  R.eye_span_s = s(end) - s(1);
        dt = diff(s);
        R.eye_fs_eff = 1 / median(dt(dt > 0));
        R.eye_n_gaps = sum(dt > 3 / R.eye_fs_eff);
        R.eye_max_gap_s = max(dt);
        R.eye_n_backward = sum(dt <= 0);
        R.eye_offset_p1_s  = pct(d, 1);                 % ~ PC clock - phone clock
        R.eye_offset_med_s = median(d);
        R.eye_lat_spread_p99_ms = (pct(d,99) - pct(d,1)) * 1e3;
        R.eye_misplacement_s = -R.eye_offset_p1_s;     % error made by convert2mat.m
        R.eye_drift_ppm = envelope_drift_ppm(s, d, opts.env_win_s);
        % Eye cannot lose samples in the recorder (deep queue), but if the
        % recorder freezes, eye messages ARRIVE late. Where is the worst one?
        [dmax, j] = max(d);
        R.eye_max_extra_lat_s = dmax - R.eye_offset_p1_s;
        R.eye_max_lat_t = s(j) + R.eye_offset_p1_s;
        t_true = s + R.eye_offset_p1_s;
        R.eye_first_t = t_true(1);  R.eye_last_t = t_true(end);
        if opts.keep_timeseries
            TS.eye.t_pc = t_true; TS.eye.d = d; TS.eye.t_phone = s;
        end
    end
end

% =========================================================================
% 6) COVERAGE: does every stream cover the trial window?
% =========================================================================
% All times here are in (estimated) TRUE PC time. Positive start value =
% stream starts AFTER the start event (missing data at the beginning).
% Positive end value = stream ends AFTER the end event (good).
t0 = R.t_start_event;  t1 = R.t_end_event;
for st = {'accel','audio','gsr','eye'}
    R.([st{1} '_start_minus_event_s']) = R.([st{1} '_first_t']) - t0;
    R.([st{1} '_end_minus_event_s'])   = R.([st{1} '_last_t'])  - t1;
end
% Earliest time anything was recorded (used to sort trials chronologically)
% Where (relative to the START event) are the biggest gaps / freezes?
% If accel, audio and eye all have their worst moment at the same time,
% the cause is common (the recorder or the whole PC), not the sensors.
R.accel_max_step_rel_start_s = get_or_nan(R, 'accel_max_step_t') - t0;
R.audio_max_step_rel_start_s = get_or_nan(R, 'audio_max_step_t') - t0;
R.eye_max_lat_rel_start_s    = get_or_nan(R, 'eye_max_lat_t')    - t0;
R.t_first_any = min([R.accel_first_t, R.audio_first_t, R.gsr_first_t, R.eye_first_t, R.t_start_event], [], 'omitnan');
end

% =========================================================================
% helpers
% =========================================================================
function T = read_cols(file, wanted)
% Read only the requested columns (much faster on 100+ MB files).
% Times are forced to double so MATLAB never turns them into datetimes.
    o = detectImportOptions(file, 'Delimiter', ',');
    present = intersect(wanted, o.VariableNames, 'stable');
    if isempty(present), T = table(); return; end
    o.SelectedVariableNames = present;
    for k = 1:numel(present)
        if strcmp(present{k}, 'data')
            o = setvartype(o, present{k}, 'string');
        else
            o = setvartype(o, present{k}, 'double');
        end
    end
    T = readtable(file, o);
end

function h = read_header(file)
    fid = fopen(file, 'r'); line = fgetl(fid); fclose(fid);
    h = string(strsplit(strtrim(line), ','));
end

function v = pct(x, p)
% percentile without the Statistics Toolbox (nearest-rank on sorted data)
    x = sort(x(~isnan(x)));
    if isempty(x), v = NaN; return; end
    k = min(numel(x), max(1, round(p/100 * numel(x))));
    v = x(k);
end

function [tc, dmin] = window_min(t, d, win)
% minimum of d in consecutive windows of length win (seconds) along t
    % (min(t), not t(1): with backward time steps t can go below t(1),
    %  which crashed 4 trials in the first scan)
    ok = ~isnan(t) & ~isnan(d);  t = t(ok);  d = d(ok);
    idx  = floor((t - min(t)) / win) + 1;
    dmin = accumarray(idx, d, [], @min, NaN);
    tc   = accumarray(idx, t, [], @mean, NaN);
    ok = ~isnan(dmin);  tc = tc(ok);  dmin = dmin(ok);
end

function ppm = envelope_drift_ppm(t, d, win)
% slope of the lower envelope of d over time, in parts-per-million.
% 1 ppm = 1 microsecond per second = 3.6 ms per hour.
    [tc, dmin] = window_min(t, d, win);
    if numel(tc) < 3, ppm = NaN; return; end
    p = polyfit(tc - tc(1), dmin, 1);
    ppm = p(1) * 1e6;
end

function k = decim_idx(n, nmax)
    k = (1:max(1, ceil(n/nmax)):n)';
end

function R = add_empty(R, prefix, names)
    for i = 1:numel(names)
        if strcmp(names{i}, 'channels')
            R.([prefix '_' names{i}]) = "";
        else
            R.([prefix '_' names{i}]) = NaN;
        end
    end
end

function v = get_or_nan(R, name)
    if isfield(R, name), v = R.(name); else, v = NaN; end
end

function s = set_default(s, name, val)
    if ~isfield(s, name), s.(name) = val; end
end
