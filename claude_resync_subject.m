function R = claude_resync_subject(cfg, parts)
% Puts every stream of the subject(s) in cfg.all_subjects on the true PC time, from the raw CSVs. Run after convert2mat.
%  1. Events: each marker ("TRIAL_START 1795623844.17", "[Publisher] event_spacebar_1795623244.74") carries the exact time
%     it was sent; recording_time is when the recorder received it, 0.7-2.2 s later (ros2 topic pub start-up).
%     time_unix := the embedded time. The received time is kept in EVENTS.time_unix_received.
%  2. Audio: pc_time has a wrong epoch (machine uptime). convert2mat adds median(recording_time - pc_time), which includes
%     the transport delay. The delay is >= 0, so the true epoch is the LOWER envelope: min(recording_time - pc_time).
%     The median-based time is kept in AUDIO.time_unix_median.
%  3. GSR: timed by the Shimmer's own counter instead of the Bluetooth arrival time (see the GSR block below).
%     Eye: already moved to the PC clock by convert2mat (EYE.clock_fixed); only checked here.
%  4. Report per trial: event delays, audio shift, eye offset, and gaps of every stream inside the trial window.
% parts: which corrections to apply, default {'events','audio','gsr'} (e.g. {'gsr'} for subjects whose raw CSVs are not here).
% Folders ending in _incomplete are skipped. Writes <output_root>/sync_report.mat

if nargin < 2, parts = {'events', 'audio', 'gsr'}; end
rows = {};
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    F = dir(fullfile(cfg.data_root, subj, '**', 'events.mat'));
    for i = 1:numel(F)
        d = F(i).folder;  rel = strrep(d, [fullfile(cfg.data_root, subj) filesep], '');
        if contains(d, '_incomplete') || ~isfile(fullfile(d, 'events.mat')), continue, end

        % 1. events
        L = load(fullfile(d, 'events.mat'), 'EVENTS');  E = L.EVENTS;
        if ~isfield(E, 'time_unix_received'), E.time_unix_received = E.time_unix; end
        lab = E.data;  sent = nan(numel(lab), 1);
        for k = 1:numel(lab)
            tok = regexp(lab{k}, '(\d{10}\.\d+)', 'tokens', 'once');
            if ~isempty(tok), sent(k) = str2double(tok{1}); end
        end
        tu = E.time_unix_received(:);  tu(isfinite(sent)) = sent(isfinite(sent));
        delay = E.time_unix_received(:) - tu;
        dS = delay(contains(lab, 'START') & ~contains(lab, 'RESTING'));  dE = delay(contains(lab, 'END') & ~contains(lab, 'RESTING'));
        if ismember('events', parts)
            E.time_unix = tu;  E.time_rel = tu - E.t0_unix;
            EVENTS = E;  save(fullfile(d, 'events.mat'), 'EVENTS');
        end

        % 2. audio
        shift_ms = NaN;
        if ismember('audio', parts) && isfile(fullfile(d, 'audio.csv')) && isfile(fullfile(d, 'audio.mat'))
            o = detectImportOptions(fullfile(d, 'audio.csv'));  o.SelectedVariableNames = {'pc_time', 'recording_time'};
            A = readtable(fullfile(d, 'audio.csv'), o);
            L = load(fullfile(d, 'audio.mat'), 'AUDIO');  AUDIO = L.AUDIO;
            if height(A) == numel(AUDIO.time_unix)
                if ~isfield(AUDIO, 'time_unix_median'), AUDIO.time_unix_median = AUDIO.time_unix; end
                epoch = min(A.recording_time - A.pc_time);
                AUDIO.time_unix = A.pc_time + epoch;  AUDIO.time_rel = AUDIO.time_unix - E.t0_unix;   % same t0 for every stream of the trial
                AUDIO.epoch_rule = 'min(recording_time - pc_time), claude_resync_subject';
                shift_ms = 1000 * median(AUDIO.time_unix_median - AUDIO.time_unix);
                save(fullfile(d, 'audio.mat'), 'AUDIO');
            else
                warning('%s: audio.csv rows (%d) differ from audio.mat (%d), audio not changed', rel, height(A), numel(AUDIO.time_unix));
            end
        end

        % 3. GSR: time from the Shimmer's own counter (24-bit, 32768 Hz). pc_time is when Bluetooth delivered the sample:
        %    delivery stalls 0.3-1.7 s and then bursts, which looks like a gap although no sample is lost.
        %    t = counter time + offset, offset = min(pc_time - counter time) (the sample delivered fastest). pc_time kept in GSR.time_unix_pc.
        gsr_moved = NaN;
        if ismember('gsr', parts) && isfile(fullfile(d, 'gsr.mat'))
            L = load(fullfile(d, 'gsr.mat'), 'GSR');  GSR = L.GSR;
            if isfield(GSR, 'timestamp_shimmer') && numel(GSR.timestamp_shimmer) == numel(GSR.time_unix)
                if ~isfield(GSR, 'time_unix_pc'), GSR.time_unix_pc = GSR.time_unix(:); end
                c   = double(GSR.timestamp_shimmer(:));
                c   = c + 2^24 * cumsum([0; diff(c) < 0]);          % undo the counter wrap
                tc  = c / 32768;
                GSR.time_unix = tc + min(GSR.time_unix_pc - tc);
                GSR.time_rel  = GSR.time_unix - E.t0_unix;
                GSR.time_rule = 'Shimmer counter + min(pc_time - counter), claude_resync_subject';
                gsr_moved = max(abs(GSR.time_unix - GSR.time_unix_pc));
                save(fullfile(d, 'gsr.mat'), 'GSR');
            end
        end

        % 3-4. eye check and gaps inside the trial window
        [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
        eye_off = NaN;  gaps = nan(1, 4);  cover = nan(1, 4);
        S = {'accel.mat', 'ACCEL'; 'audio.mat', 'AUDIO'; 'gsr.mat', 'GSR'; 'eye.mat', 'EYE'};
        for q = 1:4
            f = fullfile(d, S{q, 1});  if ~isfile(f) || isnan(a), continue, end
            X = load(f, S{q, 2});  X = X.(S{q, 2});  t = sort(X.time_rel(:));  t = t(t >= a & t <= b);
            if numel(t) < 2, continue, end
            gaps(q)  = max(diff([a; t; b]));                                   % longest stretch without a sample
            cover(q) = (t(end) - t(1)) / (b - a);
            if q == 4 && isfield(X, 'clock_offset_s'), eye_off = X.clock_offset_s; end
        end
        rows(end+1, :) = {subj, rel, b - a, mean(dS), mean(dE), shift_ms, eye_off, gsr_moved, gaps(1), gaps(2), gaps(3), gaps(4)}; %#ok<AGROW>
    end
end
R = cell2table(rows, 'VariableNames', {'subject', 'trial', 'window_s', 'start_delay_s', 'end_delay_s', 'audio_shift_ms', ...
    'eye_offset_s', 'gsr_max_move_s', 'gap_accel_s', 'gap_audio_s', 'gap_gsr_s', 'gap_eye_s'});
save(fullfile(cfg.output_root, 'sync_report.mat'), 'R');
disp(R);
fprintf('Event markers were received %.2f s (start) and %.2f s (end) late on average; now on the sent time.\n', mean(R.start_delay_s, 'omitnan'), mean(R.end_delay_s, 'omitnan'));
fprintf('Audio moved %.1f ms earlier (median). Eye offset %.2f s (fixed in convert2mat).\n', median(R.audio_shift_ms, 'omitnan'), median(R.eye_offset_s, 'omitnan'));
end
