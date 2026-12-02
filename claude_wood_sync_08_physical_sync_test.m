%% claude_wood_sync_08_physical_sync_test.m
% =========================================================================
% Analysis of the PHYSICAL synchronisation test (subject_synch, 30-11-2026)
%
% WHAT WAS DONE IN THE LAB (per Test folder)
%   Block A  left tool pokes the spacebar      -> NIDAQ/audio tap + spacebar event
%   Block B  right tool knocks the Shimmer over -> NIDAQ/audio tap + Shimmer accel step
%   Block C  keyboard spacebar struck against
%            the Neon frame (hands off masters) -> spacebar event + eye-stream
%                                                 artefact (+ Neon IMU spike)
%   Test1 has no eye.csv (Neon sender did not find the phone), Test2 has it.
%
% WHAT IT MEASURES (all in seconds, PC clock)
%   A: NIDAQ tap onset - spacebar time    (and audio tap onset - spacebar time)
%      The spacebar time is PC time.time() at the key press (event_node.py,
%      arrives at the recorder within 0.2 ms). The physical chain
%      "tool touches key -> key actuates -> Bluetooth -> PC" makes the
%      spacebar LATER than the tap by a roughly constant few-tens of ms.
%      So: expected value = small NEGATIVE constant if NIDAQ is right.
%      A value of about +100*k ms more than that = the DAQ backlog (script 06).
%   B: Shimmer step time - NIDAQ tap onset
%      The Shimmer samples at 10 Hz, so the first sample that shows the
%      tilt comes 0..100 ms after the tap (+ a bit while the box starts to
%      tip). Done with BOTH GSR time axes:
%        pc_time (what convert2mat.m uses) and hardware clock mapped to PC.
%   C: eye artefact time - spacebar time
%      Done with the phone time as convert2mat.m uses it (expect ~ -37 s)
%      and with the per-trial correction (phone time + 1st percentile of
%      recording_time - phone time), which is what we want to validate.
%      If NEON_IMU_CSV is given, the same is done with the Neon IMU.
%   Because blocks A and C both go through the SAME keyboard chain,
%   (C) - (A) compares eye directly with NIDAQ; the keyboard delay cancels.
%
% HOW THE TAPS ARE FOUND
%   NIDAQ/audio: band-pass 80-1000 Hz envelope (as scripts 03/06). Near each
%   event the largest burst is taken; its ONSET is where it first rises above
%   20 % of its peak (above the local baseline). Left tool = ai9..ai11,
%   right tool = ai12..ai14 (channel map from convert2mat.m).
%   Spacebar events are assigned to block A when a clear LEFT-tool burst is
%   found near them, otherwise to block C. The assignment is printed: check it.
%   Shimmer: steps in the 3-axis accelerometer after a quiet period.
%   Eye: largest gaze-velocity peak within +-0.5 s of the event.
%
% FIGURES: one per block with all events overlaid, aligned to the event.
%   Tight vertical stacking of the detected onsets = a reliable measurement.
% =========================================================================
clear; clc; close all;

TEST_FOLDERS = {'/home/acatalano/VIRTUES/recordings/subject_synch/Test1', ...
                '/home/acatalano/VIRTUES/recordings/subject_synch/Test2'};
% Neon Companion recording: either the NATIVE folder copied from the phone
% (contains 'imu ps1.raw' + 'imu.dtype') or an imu.csv from a Pupil Cloud
% export. '' = skip. The phone recording 2026-11-30-13-05-32 covers Test2
% only (started 13:05:32 phone clock, i.e. ~13:04:55 PC clock).
NEON_IMU_CSV = '/home/acatalano/VIRTUES/recordings/subject_synch/2026-11-30-13-05-32';

FS          = 3000;
BAND_HZ     = [80 1000];
TAP_K_MAD   = 15;         % a burst must exceed baseline + 15*MAD to count as a tap
SHIM_STEP   = 60;         % Shimmer counts: change between samples that counts as a step (~4 deg)
SHIM_QUIET  = 25;         % ... and the 5 samples before must change less than this

dA_ref = NaN;   % median NIDAQ onset - spacebar from block A (any test), used for eye vs NIDAQ
for ti = 1:numel(TEST_FOLDERS)
    F = TEST_FOLDERS{ti};
    fprintf('\n%s\n%s\n%s\n', repmat('=',1,78), F, repmat('=',1,78));

    %% load -----------------------------------------------------------------
    acc_ch = {'ai9','ai10','ai11','ai12','ai13','ai14'};
    A = read_cols(fullfile(F, 'accel.csv'), [{'pc_time'}, acc_ch]);
    hdr = read_header(fullfile(F, 'audio.csv'));  aud_ch = cellstr(hdr(startsWith(hdr, 'ch')));
    U = read_cols(fullfile(F, 'audio.csv'), [{'pc_time','recording_time'}, aud_ch]);
    [ev_lbl, ev_t] = read_events(fullfile(F, 'events.csv'));
    sp = ev_t(contains(ev_lbl, 'spacebar'));

    t_acc   = A.pc_time;                                   % = convert2mat.m
    d_u     = U.recording_time - U.pc_time;
    t_aud_m = U.pc_time + pct(d_u, 1);                     % min-latency axis
    t_aud_c = U.pc_time + median(d_u);                     % = convert2mat.m
    envL = band_envelope(A{:, acc_ch(1:3)}, FS, BAND_HZ, 0.002);
    envR = band_envelope(A{:, acc_ch(4:6)}, FS, BAND_HZ, 0.002);
    envU = band_envelope(U{:, aud_ch},      FS, BAND_HZ, 0.002);

    %% NIDAQ backlog check (as script 06) -----------------------------------
    lag = nidaq_audio_lag(t_acc, envL + envR, t_aud_m, envU, FS);
    fprintf('NIDAQ - audio lag (whole test): %+.1f ms  -> k = %d batches of backlog (7 ms = normal)\n', ...
        lag*1e3, round((lag*1e3 - 7)/100));

    %% BLOCK A: spacebar pokes -----------------------------------------------
    onA = nan(size(sp));  onU = nan(size(sp));
    for k = 1:numel(sp)
        onA(k) = find_onset(t_acc, envL, sp(k), [-0.5 1.2], TAP_K_MAD);
        if ~isnan(onA(k))
            onU(k) = find_onset(t_aud_m, envU, onA(k), [-0.4 0.4], TAP_K_MAD);
        end
    end
    isA = ~isnan(onA);
    fprintf('\nBLOCK A (left tool -> spacebar): %d of %d spacebar events have a left-tool tap\n', sum(isA), numel(sp));
    fprintf('  event times (s from first event), A = tap found:\n  ');
    fprintf('%s ', compose("%.1f", sp - sp(1)) + where(isA, "A", "C"));  fprintf('\n');
    if any(isA)
        dA  = onA(isA) - sp(isA);
        dA_ref = median(dA);
        dUm = onU(isA) - sp(isA);
        dUc = dUm + (median(d_u) - pct(d_u, 1));
        print_stats('  NIDAQ onset - spacebar          ', dA);
        print_stats('  audio onset - spacebar (min-lat)', dUm);
        print_stats('  audio onset - spacebar (c2m)    ', dUc);
        fprintf('  (negative few tens of ms = key travel + Bluetooth: expected if the stream is right)\n');
    end

    %% BLOCK B: Shimmer knock-overs -------------------------------------------
    G = read_gsr(fullfile(F, 'gsr.csv'));
    if ~isempty(G)
        da = [0; vecnorm(diff(G.acc), 2, 2)];
        quiet = movmax([0; da(1:end-1)], [5 0]) < SHIM_QUIET;
        steps = find(da > SHIM_STEP & quiet);
        dB_hw = [];  dB_pc = [];  tB = [];
        for k = steps'
            % tap shortly before the step; window reaches +0.8 s in case the
            % NIDAQ is stamped k*100 ms late in this test (see lag above)
            on = find_onset(t_acc, envR, G.t_hw(k-1), [-0.6 0.8], TAP_K_MAD);
            if isnan(on), continue; end
            dB_hw(end+1) = G.t_hw(k) - on; %#ok<SAGROW>
            dB_pc(end+1) = G.pc(k)   - on; %#ok<SAGROW>
            tB(end+1) = on; %#ok<SAGROW>
        end
        fprintf('\nBLOCK B (right tool -> Shimmer): %d accel steps, %d with a right-tool tap just before\n', numel(steps), numel(dB_hw));
        if ~isempty(dB_hw)
            print_stats('  Shimmer step - NIDAQ tap (hw clock)', dB_hw);
            print_stats('  Shimmer step - NIDAQ tap (pc_time) ', dB_pc);
            fprintf('  Expected if aligned: between 0 and ~0.1-0.2 s (10 Hz sampling + box starting to tip).\n');
            fprintf('  Offset bounds from hw clock: Shimmer is between %+.0f and %+.0f ms vs NIDAQ\n', ...
                (max(dB_hw) - 0.1)*1e3, min(dB_hw)*1e3);
        end
    end

    %% BLOCK C: keyboard against the Neon frame --------------------------------
    spC = sp(~isA);
    fprintf('\nBLOCK C (keyboard -> Neon frame): %d spacebar events without a tool tap\n', numel(spC));
    E = [];
    if isfile(fullfile(F, 'eye.csv'))
        E = read_cols(fullfile(F, 'eye.csv'), {'timestamp_unix_seconds','recording_time','x','y'});
    end
    if isempty(E) || height(E) < 100
        fprintf('  no eye.csv -> eye part skipped for this test\n');
    elseif ~isempty(spC)
        s = E.timestamp_unix_seconds;  d_e = E.recording_time - s;  off = pct(d_e, 1);
        v = [0; hypot(diff(E.x), diff(E.y)) ./ max(diff(s), 1e-3)];          % px/s
        te = s + off;
        dC = nan(size(spC));  prom = nan(size(spC));
        for k = 1:numel(spC)
            m = te > spC(k) - 0.5 & te < spC(k) + 0.5;
            if sum(m) < 5, continue; end
            vv = v(m);  tt = te(m);  [pk, j] = max(vv);
            dC(k) = tt(j) - spC(k);  prom(k) = pk / median(vv);
        end
        fprintf('  phone clock offset used (p1 of recording_time - phone time): %+.3f s\n', off);
        fprintf('  eye rate %.0f Hz (sample spacing limits precision to ~%.0f ms)\n', 1/median(diff(s)), 1e3*median(diff(s)));
        print_stats('  eye artefact - spacebar (corrected)', dC);
        fprintf('  peak prominence (x median velocity) per event: %s\n', mat2str(round(prom', 1)));
        fprintf('  !! In the 30-11 test prominences were ~5 (= ordinary saccades) and the spread\n');
        fprintf('     +-0.45 s: the gaze stream does NOT show the strikes. Use the IMU result below.\n');
        print_stats('  eye artefact - spacebar (convert2mat)', dC - off);
        figure('Name', ['claude_wood 08 C eye: ' F], 'Color', 'w'); hold on;
        for k = 1:numel(spC)
            m = te > spC(k) - 1 & te < spC(k) + 1;
            plot(te(m) - spC(k), v(m), 'Color', [0 0 0 0.3]);
        end
        xline(0, 'r'); xline(median(dC, 'omitnan'), 'b--', 'median peak');
        xlabel('time from spacebar (s), corrected eye time'); ylabel('gaze speed (px/s)'); grid on;
        title('Block C: eye stream around each keyboard strike (corrected time)');
    end

    %% Neon IMU (optional) ---------------------------------------------------
    if ~isempty(NEON_IMU_CSV) && exist(NEON_IMU_CSV, 'file') && ~isempty(spC)
        [ti_ph, acc_g] = read_neon_imu(NEON_IMU_CSV);     % phone clock (s), accel (g)
        amag  = vecnorm(acc_g, 2, 2);
        jerk  = [0; abs(diff(amag))];
        % IMU strikes: ONE time per burst = first sample with jerk > 0.5 g
        % after at least 0.2 s without. (First version took every local
        % peak -> ringing and neighbouring strikes 0.8 s apart were matched,
        % which gave a wrong +192 ms. Strikes reach 3-5 g, noise ~0.03 g.)
        hi = find(jerk > 0.5);
        hi = hi([true; diff(ti_ph(hi)) > 0.2]);
        pk_t = ti_ph(hi);
        % offset phone->PC WITHOUT using the eye stream: the most common
        % difference between IMU spikes and block-C spacebar times (+-60 s),
        % refined by the median of the pairs close to that mode
        diffs = pk_t(:)' - spC(:);   diffs = diffs(abs(diffs) < 60);
        if isempty(diffs) || ti_ph(end) < spC(1) - 120 || ti_ph(1) > spC(end) + 120
            fprintf('  IMU: recording does not overlap this test -> skipped\n');
        else
            edges = -60:0.02:60;  [~, b] = max(histcounts(diffs, edges));
            coarse = edges(b) + 0.01;
            near = diffs(abs(diffs - coarse) < 0.03);           % one IMU sample ~10 ms
            fprintf('  IMU: phone clock - PC clock at the strikes = %+.3f s (median of %d matched spikes, IQR %.0f ms)\n', ...
                median(near), numel(near), 1e3*(pct(near,75) - pct(near,25)));
            if exist('off', 'var')
                fprintf('  compare with eye-stream estimate -(p1 offset) = %+.3f s  -> difference %+.0f ms\n', -off, 1e3*(median(near) + off));
                % Both IMU (block C) and NIDAQ (block A) are measured against the
                % spacebar time, so the keyboard delay is the same in both:
                %   corrected eye  vs spacebar = median(near) + off   (>0: eye late)
                %   NIDAQ          vs spacebar = dA_ref
                eye_vs_sp = median(near) + off;
                fprintf('  corrected eye is %+.0f ms vs spacebar; NIDAQ is %+.0f ms vs spacebar (block A)\n', eye_vs_sp*1e3, dA_ref*1e3);
                fprintf('  => corrected eye vs NIDAQ: %+.0f ms (keyboard delay cancels; + = eye later)\n', (eye_vs_sp - dA_ref)*1e3);
            end
        end
    end

    %% figure: block A / B overlays -------------------------------------------
    figure('Name', ['claude_wood 08 A/B: ' F], 'Color', 'w', 'Position', [50 50 1100 600]);
    subplot(2,1,1); hold on;
    for k = find(isA)'
        m = t_acc > sp(k) - 0.6 & t_acc < sp(k) + 0.6;
        plot(t_acc(m) - sp(k), envL(m) / max(envL(m)), 'Color', [0 0 0 0.3]);
    end
    xline(0, 'r', 'spacebar'); grid on; xlabel('time from spacebar (s)'); ylabel('NIDAQ left envelope');
    title('Block A: NIDAQ left tool around each spacebar event');
    if exist('tB', 'var') && ~isempty(tB)
        subplot(2,1,2); hold on;
        histogram(dB_hw*1e3, 0:20:400); histogram(dB_pc*1e3, 0:20:400);
        legend('hw clock', 'pc\_time'); grid on; xlabel('Shimmer step - NIDAQ tap (ms)');
        title('Block B: Shimmer vs NIDAQ');
    end
end

%% ------------------------------------------------------------------------
function s = where(c, a, b), s = repmat(string(b), size(c)); s(c) = a; end

function print_stats(name, d)
    d = d(~isnan(d));
    if isempty(d), fprintf('%s : no valid pairs\n', name); return; end
    fprintf('%s : median %+7.1f ms, IQR %5.1f ms, range %+7.1f .. %+7.1f ms (n=%d)\n', name, ...
        median(d)*1e3, (pct(d,75)-pct(d,25))*1e3, min(d)*1e3, max(d)*1e3, numel(d));
end

function t_on = find_onset(t, env, tc, win, k_mad)
% onset of the largest burst in [tc+win(1), tc+win(2)], or NaN if no clear burst
    t_on = NaN;
    m = t >= tc + win(1) & t <= tc + win(2);
    if sum(m) < 100, return; end
    tt = t(m);  ee = env(m);
    [pk, ip] = max(ee);
    b = tt < tt(ip) - 0.15;
    if sum(b) < 50, return; end
    base = median(ee(b));  sd = 1.4826 * median(abs(ee(b) - base));
    if pk < base + k_mad * max(sd, eps), return; end
    j = find(ee(1:ip) < base + 0.2*(pk - base), 1, 'last');
    if isempty(j), return; end
    t_on = tt(j+1);
end

function lag = nidaq_audio_lag(ta, ea, tu, eu, fs)
    [ta, i] = unique(ta);  ea = ea(i);  [tu, i] = unique(tu);  eu = eu(i);
    tg = (max(ta(1), tu(1)) : 1/fs : min(ta(end), tu(end)))';
    x = interp1(ta, ea, tg, 'linear', 0);  y = interp1(tu, eu, tg, 'linear', 0);
    [c, l] = xcorr(x - mean(x), y - mean(y), round(1.5*fs), 'coeff');
    [~, j] = max(c);  lag = l(j) / fs;
end

function [t, acc] = read_neon_imu(p)
% Neon IMU, phone clock.
% NATIVE folder: 'imu ps1.raw' is a plain binary table of 48-byte records
% as described in 'imu.dtype': int64 timestamp_ns, then 10 float32
% (gyro xyz, accel xyz [g], quaternion wxyz). Checked: the first int64 of
% the file equals the first value of 'imu ps1.time'.
% CSV (Pupil Cloud export): columns 'timestamp [ns]' and 'acceleration * [g]'.
    if isfolder(p)
        fid = fopen(fullfile(p, 'imu ps1.raw'), 'r', 'ieee-le');
        t_ns = fread(fid, Inf, 'int64=>int64', 40);        % skip the 40 float bytes
        frewind(fid);  fseek(fid, 8, 'bof');
        f = fread(fid, Inf, '10*float32=>double', 8);      % skip the next timestamp
        fclose(fid);
        f = reshape(f, 10, []).';
        n = min(numel(t_ns), size(f, 1));
        t = double(t_ns(1:n)) / 1e9;  acc = f(1:n, 4:6);
    else
        I = readtable(p, 'VariableNamingRule', 'preserve');
        vn = I.Properties.VariableNames;
        t = double(I.(vn{find(contains(vn, 'timestamp', 'IgnoreCase', true), 1)})) / 1e9;
        acc = I{:, contains(vn, 'acceleration', 'IgnoreCase', true)};
    end
end

function G = read_gsr(file)
% Shimmer accel ("[x, y, z]") + time axes. First 5 rows dropped (start-up).
    G = [];
    if ~isfile(file), return; end
    T = readtable(file, 'Delimiter', ',', 'TextType', 'string');
    T(1:5, :) = [];
    acc = nan(height(T), 3);
    for i = 1:height(T)
        v = sscanf(erase(T.accel(i), ["[","]"]), '%f,');
        if numel(v) == 3, acc(i,:) = v'; end
    end
    hw = (double(T.timestamp) - double(T.timestamp(1))) / 32768;
    pc = T.pc_time;
    % hardware clock mapped to PC time through the lower envelope (as in
    % claude_wood_sync_analyze_trial.m): pc = a + b*hw + latency, latency >= 0
    x = pc - hw;  idx = floor(hw / 10) + 1;
    xm = accumarray(idx, x, [], @min, NaN);  hm = accumarray(idx, hw, [], @mean, NaN);
    ok = ~isnan(xm);  p = polyfit(hm(ok), xm(ok), 1);
    G.acc = acc;  G.pc = pc;  G.t_hw = hw + polyval(p, hw);
end

function [lbl, t] = read_events(file)
    T = readtable(file, 'Delimiter', ',', 'TextType', 'string');
    lbl = strings(height(T), 1);  t = nan(height(T), 1);
    for i = 1:height(T)
        tok = regexp(char(T.data(i)), '^(.*?)[ _]?(\d{9,10}\.\d+)\s*$', 'tokens', 'once');
        if ~isempty(tok), lbl(i) = string(tok{1});  t(i) = str2double(tok{2}); end
    end
end

function env = band_envelope(X, fs, band, smooth_s)
    X = double(X);  X(isnan(X)) = 0;
    [b, a] = butter(4, band / (fs/2), 'bandpass');
    env = zeros(size(X,1), 1);
    for c = 1:size(X,2)
        xc = filtfilt(b, a, X(:,c) - median(X(:,c)));
        sc = 1.4826 * median(abs(xc - median(xc)));
        if sc > 0, env = env + abs(xc) / sc; end
    end
    env = movmean(env, max(1, round(smooth_s * fs)));
end

function T = read_cols(file, wanted)
    o = detectImportOptions(file, 'Delimiter', ',');
    present = intersect(wanted, o.VariableNames, 'stable');
    o.SelectedVariableNames = present;
    for k = 1:numel(present), o = setvartype(o, present{k}, 'double'); end
    T = readtable(file, o);
end

function h = read_header(file)
    fid = fopen(file, 'r'); line = fgetl(fid); fclose(fid);
    h = string(strsplit(strtrim(line), ','));
end

function v = pct(x, p)
    x = sort(x(~isnan(x)));
    if isempty(x), v = NaN; return; end
    v = x(min(numel(x), max(1, round(p/100*numel(x)))));
end
