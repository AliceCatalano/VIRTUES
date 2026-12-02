%% claude_wood_convert2mat_synced.m
% =========================================================================
% SYNCHRONISED version of convert2mat.m  (convert2mat.m is NOT modified)
%
% Reads the raw CSVs in recordings/ and writes .mat files with the SAME
% names, structs and fields as convert2mat.m (accel.mat, force.mat,
% gsr.mat, eye.mat, audio.mat, events.mat, global_tvec.mat), but with the
% time axes corrected, into a SEPARATE folder (OUT_ROOT) that mirrors the
% same folder structure. Old and new files can then be compared 1:1
% (claude_wood_sync_09_compare_old_new.m).
%
% Every correction is explained in claude_wood_sync_README.md (section 6)
% and the evidence is in scripts claude_wood_sync_01..08.
%
% WHAT CHANGES COMPARED TO convert2mat.m
% -------------------------------------------------------------------------
% Reference clock = PC clock, aligned to the NIDAQ (the NIDAQ is the
% reference because the physical test showed it is the most precise).
%
% EVENTS  time = the number written INSIDE the event text (PC time.time()
%         when the event was created). convert2mat.m used recording_time,
%         which is 0.7-3.7 s late for START/END events (ros2 topic pub).
%         Events without a number keep recording_time (flagged).
%
% NIDAQ   time = pc_time - k*0.100 s. k = number of 300-sample batches that
%         were stuck in the DAQ buffer since start-up, measured per trial by
%         claude_wood_sync_06 (NIDAQ-audio lag = 7 ms + k*100 ms).
%         k = 0 in 83% of trials. If the lag of a trial could not be
%         measured or is not on the 7+100k grid, k = 0 is used and the
%         trial is FLAGGED (nidaq_k_verified = false). Trials where k
%         changes inside the trial are flagged (nidaq_k_jump = true).
%
% AUDIO   time = pc_time + p1(recording_time - pc_time) + r, where r is
%         the residual NIDAQ-audio lag of that trial (~7 ms; 7 ms if not
%         measured). Result: audio aligned to the NIDAQ within ~1 ms.
%         (convert2mat.m used the median offset: 7.7 ms later; it happened
%         to be close for k = 0, but wrong by k*100 ms in the k>0 trials.)
%
% EYE     time = phone time + p1(recording_time - phone time) - EYE_TO_NIDAQ_S.
%         The phone clock offset is measured per trial (it is 0.02-2.2 s,
%         +36.5 s for Rachael). The physical test (script 08) showed the
%         corrected eye is +6 ms vs NIDAQ -> EYE_TO_NIDAQ_S = 0.006.
%         Duplicate rows (same timestamp) are removed, rows are sorted.
%         Missing samples (~20%, Neon 'simple' API) CANNOT be recovered;
%         their fraction is reported (eye_fraction_present).
%
% GSR     first 5 rows dropped (as before). time = Shimmer HARDWARE clock
%         mapped onto the PC clock (line through the lower envelope of
%         pc_time - hw_time). This removes Bluetooth arrival jitter (up to
%         seconds in 116 trials). If the hardware counter is broken (goes
%         backwards, absurd drift), pc_time is used and the trial is flagged.
%
% FORCE   same time axis as NIDAQ (same device).
%
% t0_unix SAME DEFINITION as convert2mat.m: the earliest corrected
%         timestamp of all streams of the trial. Note that the old t0 could
%         be set by uncorrected eye/event times, so old and new time_rel
%         differ by (old t0 - new t0) for every stream; compare time_unix.
%
% NEW per-trial file sync_info.mat (struct SYNC) + one table for all trials
% <OUT_ROOT>/claude_wood_sync_corrections.csv with: every correction value
% and flags, data missing inside START..END per stream, eye fraction present.
%
% Each sensor struct also gets:
%   .time_correction   text describing what was applied
%   .sync_flags        cellstr of warnings for this stream (empty = fine)
%
% REDO FOLDERS (X and X_R in recordings/)
% -------------------------------------------------------------------------
% In recordings/ both the first attempt X and the redo X_R exist. On the
% share they were curated by hand: one became X, the other X_X (skipped by
% skip_folder.m). The rule that reproduces EVERY curated case in the old
% data (checked against 75 pairs on 30-11-2026):
%     use the redo X_R, UNLESS the redo is incomplete and the original is
%     complete (complete = all 5 files accel/audio/gsr/eye/events.csv)
% The chosen one is written to output folder X, the other to X_X (or
% X_R_X if a raw X_X already exists). SYNC.source_rel_path tells which raw
% folder was used, SYNC.redo_note why. No X_R folders are written.
% Output X_R folders left by an earlier run of this script are removed
% (CLEAN_STALE), because some analysis scripts prefer X_R when it exists.
% =========================================================================
clear; clc;

RECORDINGS_ROOT = '/run/user/1002/gvfs/smb-share:server=shark,share=acatalano';
OUT_ROOT        = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
SUBJECTS        = {'subject_s02N','subject_s03H','subject_s04H','subject_s05N','subject_s06H','subject_s07N','subject_s08H','subject_s09N','subject_s10H','subject_s11N','subject_s12H','subject_s13H','subject_s14N'};         % {} = all subject_* folders, or e.g. {'subject_s20N'}
% Subjects never converted: s00H and s01H are pilot subjects (not in config.m's
% 47, never converted by convert2mat.m). 'subject_s01H (2)' is a duplicate
% copy of s01H. To convert s01H later, remove 'subject_s01H' from this list:
% the curated copy is 'subject_s01H' (it has Baseline1/Level4_X; the
% duplicate still has the uncurated Level4_R).
EXCLUDE_SUBJECTS = {'subject_s00H', 'subject_s01H', 'subject_s01H (2)'};
% Noisy / unusable NIDAQ subjects = YOUR whole-subject exclusion lists, copied from
% accel_exclusion_list.m (accelerometers: tssv_subj_excl, force: tssf_subj_excl).
% They are still converted (events, audio, GSR, eye are fine), but their trials
% get a flag in ACCEL / FORCE and SYNC.accel_usable / force_usable = false.
% This is only a note in the files: it changes no data, and your analysis
% scripts keep using accel_exclusion_list.m. Update these two lists if that file changes.
ACCEL_EXCLUDED  = {'subject_s02N','subject_s05N','subject_s09N','subject_s10H','subject_s11N', ...
                   'subject_s12H','subject_s23H','subject_s44N'};
FORCE_EXCLUDED  = {'subject_s02N','subject_s05N','subject_s03H','subject_s04H'};
LAG_CSV         = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis', ...
                           'claude_wood_sync', 'claude_wood_sync_nidaq_audio_lag.csv');   % from script 06
OVERWRITE       = false;       % false = skip trials that already have sync_info.mat (resume)
CLEAN_STALE     = true;        % remove output folders this script no longer produces (old X_R)

FS_NIDAQ        = 3000;
FS_GSR          = 10;
EYE_TO_NIDAQ_S  = 0.006;       % from the physical test 30-11-2026 (script 08)
LAG_NORMAL_MS   = 7;           % normal NIDAQ-audio lag (script 06, 1935 trials)
LAG_GRID_TOL_MS = 10;          % lag must be within this of 7+100k to trust k
GAP_S           = 0.05;        % gaps longer than this are counted

%% lag table from script 06 ---------------------------------------------------
LAG = table();
if isfile(LAG_CSV)
    LAG = readtable(LAG_CSV, 'TextType', 'string');
    fprintf('Loaded NIDAQ-audio lags for %d trials\n', height(LAG));
else
    warning('LAG_CSV not found: NIDAQ k will be 0 and unverified for ALL trials. Run script 06 first.');
end

%% trial folders -------------------------------------------------------------
if isempty(SUBJECTS)
    d = dir(fullfile(RECORDINGS_ROOT, 'subject_*'));  SUBJECTS = {d([d.isdir]).name};
end
SUBJECTS = setdiff(SUBJECTS, EXCLUDE_SUBJECTS, 'stable');
folders = {};
for i = 1:numel(SUBJECTS)
    folders = [folders, find_trials(fullfile(RECORDINGS_ROOT, SUBJECTS{i}))]; %#ok<AGROW>
end
fprintf('%d trial folders\n', numel(folders));
if ~exist(OUT_ROOT, 'dir'), mkdir(OUT_ROOT); end

%% which raw folder goes to which output folder (redo rule) -------------------
plan = build_plan(folders, RECORDINGS_ROOT);
fprintf('%d output trials, %d redo pairs resolved\n', numel(plan), sum([plan.is_redo_pair]) / 2);
for p = plan([plan.is_redo_pair] & [plan.chosen])
    fprintf('  %-40s <- %-42s (%s)\n', p.out_rel, p.src_rel, p.redo_note);
end

%% remove output folders that this plan no longer produces (old X_R) ----------
if CLEAN_STALE
    known = {'accel.mat','force.mat','audio.mat','gsr.mat','eye.mat','events.mat','global_tvec.mat','sync_info.mat'};
    % Only look inside the subjects processed in THIS run, so that running the
    % script on a few subjects (or from another RECORDINGS_ROOT) never touches
    % the outputs of the other subjects.
    f = [];
    for i = 1:numel(SUBJECTS)
        f = [f; dir(fullfile(OUT_ROOT, SUBJECTS{i}, '**', 'sync_info.mat'))]; %#ok<AGROW>
    end
    for j = 1:numel(f)
        out_rel = strrep(f(j).folder, [OUT_ROOT filesep], '');
        if ismember(out_rel, {plan.out_rel}), continue; end
        c = dir(f(j).folder);  c = {c(~[c.isdir]).name};
        if all(ismember(c, known))                         % only files written by this script
            rmdir(f(j).folder, 's');
            fprintf('  removed stale output folder %s\n', out_rel);
        else
            fprintf('  NOT removed (contains other files): %s\n', out_rel);
        end
    end
end

rows = {};
for i = 1:numel(plan)
    p = plan(i);
    dst = fullfile(OUT_ROOT, p.out_rel);
    si = fullfile(dst, 'sync_info.mat');
    if ~OVERWRITE && isfile(si)
        S = load(si);
        same_src = (isfield(S.SYNC, 'source_rel_path') && S.SYNC.source_rel_path == string(p.src_rel)) || ...
                   (~isfield(S.SYNC, 'source_rel_path') && strcmp(p.src_rel, p.out_rel));
        if same_src, rows{end+1} = S.SYNC; continue; end %#ok<SAGROW>
    end
    if ~exist(dst, 'dir'), mkdir(dst); end
    % remove files from an earlier run, so a stream that the (new) source
    % does not have cannot survive from another recording
    for kn = {'accel.mat','force.mat','audio.mat','gsr.mat','eye.mat','events.mat','global_tvec.mat','sync_info.mat'}
        if isfile(fullfile(dst, kn{1})), delete(fullfile(dst, kn{1})); end
    end
    fprintf('[%d/%d] %s', i, numel(plan), p.out_rel);
    if ~strcmp(p.src_rel, p.out_rel), fprintf('  <- %s', p.src_rel); end
    fprintf('\n');
    try
        SYNC = process_trial(p.src, dst, p.out_rel, p.src_rel, LAG, FS_NIDAQ, FS_GSR, EYE_TO_NIDAQ_S, LAG_NORMAL_MS, LAG_GRID_TOL_MS, GAP_S);
        SYNC.redo_note = string(p.redo_note);
        sub = strtok(p.out_rel, filesep);
        SYNC.accel_usable = ~ismember(sub, ACCEL_EXCLUDED);
        SYNC.force_usable = ~ismember(sub, FORCE_EXCLUDED);
        SYNC.nidaq_usable = SYNC.accel_usable && SYNC.force_usable;
        for nm = {'accel', 'force'}
            if strcmp(nm{1}, 'accel'), usable = SYNC.accel_usable; else, usable = SYNC.force_usable; end
            if usable, continue; end
            fn = fullfile(dst, [nm{1} '.mat']);
            if isfile(fn)
                L = load(fn);  v = fieldnames(L);  X = L.(v{1});
                X.sync_flags{end+1} = 'subject is in your exclusion list (accel_exclusion_list.m): noisy / unusable';
                X.usable = false;
                S2.(v{1}) = X;  save(fn, '-struct', 'S2');  clear S2
            end
        end
        save(fullfile(dst, 'sync_info.mat'), 'SYNC');
    catch ME
        fprintf('  ERROR: %s\n', ME.message);
        SYNC = struct('rel_path', string(p.out_rel), 'source_rel_path', string(p.src_rel), 'error', string(ME.message));
    end
    rows{end+1} = SYNC; %#ok<SAGROW>
end

T = structs_to_table(rows);          % trials of THIS run (for the summary below)

% The CSV is rebuilt from the sync_info.mat of EVERY converted trial in
% OUT_ROOT, so that running only a few subjects does not drop the others
% from the table.
fa = dir(fullfile(OUT_ROOT, 'subject_*', '**', 'sync_info.mat'));
all_rows = cell(1, numel(fa));
for j = 1:numel(fa)
    S = load(fullfile(fa(j).folder, fa(j).name));  all_rows{j} = S.SYNC;
end
T_all = structs_to_table(all_rows);
writetable(T_all, fullfile(OUT_ROOT, 'claude_wood_sync_corrections.csv'));
fprintf('\nDone. %d trials in this run, %d in the table: %s\n', height(T), height(T_all), ...
        fullfile(OUT_ROOT, 'claude_wood_sync_corrections.csv'));
if ismember('nidaq_k', T.Properties.VariableNames)
    fprintf('  NIDAQ k>0 corrected        : %d\n', sum(T.nidaq_k > 0));
    fprintf('  NIDAQ k unverified         : %d\n', sum(T.nidaq_k_verified == 0));
    fprintf('  NIDAQ k changes in trial   : %d\n', sum(T.nidaq_k_jump == 1));
    fprintf('  GSR hw clock unusable      : %d\n', sum(T.gsr_hw_ok == 0));
    fprintf('  errors                     : %d\n', sum(T.error ~= ""));
end

%% ========================================================================
function SYNC = process_trial(src, dst, rel, src_rel, LAG, FS_NIDAQ, FS_GSR, EYE_TO_NIDAQ_S, LAG_NORMAL_MS, TOL_MS, GAP_S)
% rel = output folder (curated name), src_rel = raw folder actually read.
% The lag table of script 06 is keyed by the RAW folder, so k is looked up
% with src_rel.
    parts = strsplit(rel, filesep);
    sparts = strsplit(src_rel, filesep);
    SYNC = struct();
    SYNC.rel_path = string(rel);
    SYNC.source_rel_path = string(src_rel);
    SYNC.subject  = string(parts{1});
    SYNC.trial    = string(strjoin(parts(2:end), '/'));
    SYNC.error    = "";
    all_t = [];                          % corrected times of all streams, for t0

    %% ---- EVENTS -------------------------------------------------------
    EVENTS = [];  t_start = NaN;  t_end = NaN;
    f = fullfile(src, 'events.csv');
    if isfile(f)
        ev = readtable(f, 'Delimiter', ',', 'TextType', 'string');
        n = height(ev);  t_emb = nan(n,1);  lbl = strings(n,1);
        if ismember('data', ev.Properties.VariableNames)
            for k = 1:n
                tok = regexp(char(ev.data(k)), '^(.*?)[ _]?(\d{9,10}\.\d+)\s*$', 'tokens', 'once');
                if ~isempty(tok), lbl(k) = string(strtrim(tok{1})); t_emb(k) = str2double(tok{2});
                else, lbl(k) = ev.data(k); end
            end
        end
        no_num = isnan(t_emb);
        t_ev = t_emb;  t_ev(no_num) = ev.recording_time(no_num);
        is_s = contains(lbl, "START") & ~no_num;  is_e = contains(lbl, "END") & ~no_num;
        if any(is_s), t_start = t_ev(find(is_s, 1, 'first')); end
        if any(is_e), t_end   = t_ev(find(is_e, 1, 'last'));  end
        EVENTS.time_unix          = t_ev;
        EVENTS.time_unix_received = ev.recording_time;          % what convert2mat.m used
        EVENTS.label              = lbl;
        if ismember('data', ev.Properties.VariableNames), EVENTS.data = cellstr(ev.data); end
        EVENTS.source_file = f;
        EVENTS.time_correction = 'time written inside the event text (creation time), not recording_time';
        EVENTS.sync_flags = {};
        if any(no_num), EVENTS.sync_flags{end+1} = sprintf('%d events without embedded time: recording_time used', sum(no_num)); end
        all_t = [all_t; t_ev];
        SYNC.events_n = n;
        SYNC.event_start_shift_s = t_start - get_first(ev.recording_time(is_s));
        SYNC.event_end_shift_s   = t_end   - get_last(ev.recording_time(is_e));
    end
    SYNC.t_start = t_start;  SYNC.t_end = t_end;

    %% ---- NIDAQ k from script 06 --------------------------------------------
    [k, k_ok, k_jump, resid_ms] = lookup_k(LAG, string(sparts{1}), string(strjoin(sparts(2:end), '/')), LAG_NORMAL_MS, TOL_MS);
    SYNC.nidaq_k = k;  SYNC.nidaq_k_verified = k_ok;  SYNC.nidaq_k_jump = k_jump;
    SYNC.audio_resid_lag_ms = resid_ms;

    %% ---- NIDAQ (accel + force) --------------------------------------------
    f = fullfile(src, 'accel.csv');
    if isfile(f)
        nidaq = readtable(f);
        [t_raw, t_src] = nidaq_time(nidaq, FS_NIDAQ);        % same reconstruction as convert2mat.m
        flags = {};
        if strcmp(t_src, 'pc_time')
            t_n = t_raw - k * 0.100;
            if ~k_ok,  flags{end+1} = 'NIDAQ backlog k not verified (lag not measurable / off grid): k=0 used'; end
            if k_jump, flags{end+1} = 'NIDAQ backlog changes inside this trial: single k applied'; end
            corr_txt = sprintf('pc_time - %d x 0.100 s (DAQ backlog k=%d)', k, k);
        else
            % Older recordings (e.g. s02N, s05N): accel.csv has no pc_time, only the
            % recorder arrival time. The backlog model (k x 100 ms) is about pc_time,
            % so it is NOT applied here. Same timing as convert2mat.m, flagged.
            t_n = t_raw;
            flags{end+1} = 'accel.csv has no pc_time: recording_time (arrival) used, NOT corrected';
            corr_txt = 'recording_time (arrival at recorder), no correction';
        end
        all_t = [all_t; t_n(1); t_n(end)];

        ch_accel = {'ai9','ai10','ai11','ai12','ai13','ai14'};
        ACCEL.data = get_cols(nidaq, ch_accel);
        ACCEL.time_unix = t_n;  ACCEL.channel_names = ch_accel;  ACCEL.fs_nominal = FS_NIDAQ;
        ACCEL.units = 'V';  ACCEL.source_file = f;
        ACCEL.time_correction = corr_txt;  ACCEL.sync_flags = flags;

        force_pairs = {'ai7','ai15'; 'ai16','ai24'; 'ai17','ai25'; 'ai18','ai26'; 'ai19','ai27'; 'ai20','ai28'};
        FORCE.data = get_cols(nidaq, force_pairs(:,1)) - get_cols(nidaq, force_pairs(:,2));
        FORCE.time_unix = t_n;  FORCE.channel_names = {'F1','F2','F3','F4','F5','F6'};
        FORCE.force_pairs = force_pairs;  FORCE.fs_nominal = FS_NIDAQ;  FORCE.units = 'V';
        FORCE.source_file = f;  FORCE.time_correction = corr_txt;  FORCE.sync_flags = flags;
        [SYNC.nidaq_lost_inside_s, SYNC.nidaq_gaps_inside] = missing_inside(t_n, t_start, t_end, GAP_S);
    else
        ACCEL = [];  FORCE = [];
    end

    %% ---- AUDIO --------------------------------------------------------------
    f = fullfile(src, 'audio.csv');
    AUDIO = [];
    if isfile(f)
        audio = readtable(f);
        av = audio.Properties.VariableNames;
        skip = {'recording_time','timestamp','sample_index','samplerate','pc_time'};
        keep = av(~ismember(av, skip) & varfun(@isnumeric, audio, 'OutputFormat', 'uniform'));
        AUDIO.data = audio{:, keep};  AUDIO.channel_names = keep;
        if ismember('pc_time', av)
            d = audio.recording_time - audio.pc_time;
            off = pct(d, 1);
            t_a = audio.pc_time + off + resid_ms/1000;
            AUDIO.time_correction = sprintf('pc_time + p1(recording_time-pc_time) [%.4f s] + residual NIDAQ lag %.1f ms', off, resid_ms);
            SYNC.audio_shift_vs_convert2mat_ms = (off + resid_ms/1000 - median(d)) * 1e3;
            dt = diff(audio.pc_time);  AUDIO.fs_estimated = 1 / median(dt(dt > 0 & dt < 1));
        else
            t_a = audio.recording_time;
            AUDIO.time_correction = 'no pc_time: recording_time used (NOT corrected)';
            AUDIO.fs_estimated = 1 / median(diff(t_a));
        end
        AUDIO.time_unix = t_a;  AUDIO.fs_nominal = 3000;  AUDIO.source_file = f;
        AUDIO.sync_flags = {};
        if ~k_ok, AUDIO.sync_flags{end+1} = 'residual NIDAQ-audio lag not measured: 7 ms assumed'; end
        all_t = [all_t; t_a(1); t_a(end)];
        [SYNC.audio_lost_inside_s, SYNC.audio_gaps_inside] = missing_inside(t_a, t_start, t_end, GAP_S);
    end

    %% ---- GSR -----------------------------------------------------------------
    f = fullfile(src, 'gsr.csv');
    GSR = [];
    if isfile(f)
        gsr = readtable(f);
        if height(gsr) > 5, gsr(1:5,:) = []; end            % Shimmer start-up rows (as convert2mat.m)
        [t_g, hw_ok, info] = gsr_time(gsr);
        GSR.time_unix = t_g;  GSR.GSR_ohm = gsr.GSR_ohm;
        if ismember('accel', gsr.Properties.VariableNames), GSR.accel_raw = parse_shimmer_accel(gsr.accel); end
        if ismember('packettype', gsr.Properties.VariableNames), GSR.packettype = gsr.packettype; end
        if ismember('timestamp', gsr.Properties.VariableNames), GSR.timestamp_shimmer = gsr.timestamp; end
        GSR.fs_estimated = 1 / median(diff(t_g));  GSR.fs_nominal = FS_GSR;
        GSR.units = 'Ohm';  GSR.source_file = f;
        GSR.time_correction = info;  GSR.sync_flags = {};
        if ~hw_ok, GSR.sync_flags{end+1} = 'Shimmer hardware clock unusable: pc_time (Bluetooth arrival) used'; end
        SYNC.gsr_hw_ok = hw_ok;
        SYNC.gsr_shift_max_abs_ms = max(abs(t_g - gsr.pc_time)) * 1e3;
        all_t = [all_t; t_g(1); t_g(end)];
    end

    %% ---- EYE -----------------------------------------------------------------
    f = fullfile(src, 'eye.csv');
    EYE = [];
    if isfile(f)
        eye = readtable(f);
        if height(eye) >= 10 && ismember('timestamp_unix_seconds', eye.Properties.VariableNames)
            [~, iu] = unique(eye.timestamp_unix_seconds);    % sorted, exact duplicates removed
            n_dup = height(eye) - numel(iu);
            eye = eye(iu, :);
            % Near-duplicates: in some subjects (e.g. s06H, s13H) every sample
            % arrives twice, with identical gaze/pupil values but timestamps
            % ~0.1 ms apart (two copies of the stream). A row is dropped when
            % it is < 2 ms after the previous row (samples are 5 ms apart at
            % 200 Hz) AND its gaze and pupil values are identical to it.
            cmp = intersect({'x','y','pupil_diameter_left','pupil_diameter_right'}, eye.Properties.VariableNames);
            if ~isempty(cmp)
                V = eye{:, cmp};
                same = all(V(2:end,:) == V(1:end-1,:) | (isnan(V(2:end,:)) & isnan(V(1:end-1,:))), 2);
                near = diff(eye.timestamp_unix_seconds) < 0.002;
                drop = [false; same & near];
                n_dup = n_dup + sum(drop);
                eye = eye(~drop, :);
            end
            s = eye.timestamp_unix_seconds;
            off = pct(eye.recording_time - s, 1);
            t_e = s + off - EYE_TO_NIDAQ_S;
            EYE.time_unix = t_e;  EYE.time_unix_phone = s;
            ev_vars = eye.Properties.VariableNames;
            skip = {'timestamp_unix_seconds'};
            keep = ev_vars(~ismember(ev_vars, skip) & varfun(@isnumeric, eye, 'OutputFormat', 'uniform'));
            EYE.data = eye{:, keep};  EYE.channel_names = keep;       % same columns as convert2mat.m
            EYE.fs_nominal = 200;  EYE.source_file = f;
            EYE.time_correction = sprintf('phone time + p1(recording_time - phone time) [%+.4f s] - %.3f s (eye->NIDAQ, physical test)', off, EYE_TO_NIDAQ_S);
            EYE.sync_flags = {};
            if n_dup > 0, EYE.sync_flags{end+1} = sprintf('%d duplicate rows removed', n_dup); end
            if height(eye) < 200, EYE.sync_flags{end+1} = 'fewer than 200 samples: clock offset estimate less reliable'; end
            span = s(end) - s(1);
            SYNC.eye_offset_s = off;  SYNC.eye_shift_vs_convert2mat_s = off - EYE_TO_NIDAQ_S;
            SYNC.eye_duplicates_removed = n_dup;
            SYNC.eye_fraction_present = numel(s) / max(1, span * 200);
            all_t = [all_t; t_e(1); t_e(end)];
            [SYNC.eye_lost_inside_s, SYNC.eye_gaps_inside] = missing_inside(t_e, t_start, t_end, 0.1);
        end
    end

    %% ---- t0 and time_rel (same definition as convert2mat.m) ----------------
    t0 = min(all_t);
    SYNC.t0_unix = t0;
    GLOBAL.t0_unix = t0;  GLOBAL.t_trial_start = t_start - t0;  GLOBAL.t_trial_end = t_end - t0;
    GLOBAL.source_folder = src;  GLOBAL.synced = true;
    if ~isempty(EVENTS)
        EVENTS.time_rel = EVENTS.time_unix - t0;  EVENTS.t0_unix = t0;
        EVENTS.t_trial_start = GLOBAL.t_trial_start;  EVENTS.t_trial_end = GLOBAL.t_trial_end;
        GLOBAL.events_time_unix = EVENTS.time_unix;  GLOBAL.events_time_rel = EVENTS.time_rel;
        save(fullfile(dst, 'events.mat'), 'EVENTS');
    end
    save(fullfile(dst, 'global_tvec.mat'), 'GLOBAL');
    if ~isempty(ACCEL)
        ACCEL.time_rel = ACCEL.time_unix - t0;  ACCEL.t0_unix = t0;  save(fullfile(dst, 'accel.mat'), 'ACCEL');
        FORCE.time_rel = FORCE.time_unix - t0;  FORCE.t0_unix = t0;  save(fullfile(dst, 'force.mat'), 'FORCE');
    end
    if ~isempty(AUDIO), AUDIO.time_rel = AUDIO.time_unix - t0; AUDIO.t0_unix = t0; save(fullfile(dst, 'audio.mat'), 'AUDIO'); end
    if ~isempty(GSR),   GSR.time_rel   = GSR.time_unix   - t0; GSR.t0_unix   = t0; save(fullfile(dst, 'gsr.mat'), 'GSR'); end
    if ~isempty(EYE),   EYE.time_rel   = EYE.time_unix   - t0; EYE.t0_unix   = t0; save(fullfile(dst, 'eye.mat'), 'EYE'); end
    save(fullfile(dst, 'sync_info.mat'), 'SYNC');
end

%% ========================================================================
function [k, ok, jump, resid] = lookup_k(LAG, sub, tri, normal_ms, tol_ms)
% k = whole 100-ms batches of NIDAQ backlog, from script 06's lag table
    k = 0;  ok = false;  jump = false;  resid = normal_ms;
    if isempty(LAG), return; end
    m = LAG.subject == sub & LAG.trial == tri;
    if ~any(m), return; end
    L = LAG.lag_med_ms(find(m, 1));
    if isnan(L), return; end
    kk = round((L - normal_ms) / 100);
    r  = L - 100 * kk;
    if kk >= 0 && abs(r - normal_ms) <= tol_ms
        k = kk;  ok = true;  resid = r;
    end
    jump = LAG.lag_range_ms(find(m, 1)) > 50;
end

function [t, src] = nidaq_time(nidaq, fs)
% identical to the reconstruction in convert2mat.m; src = which column was used
    vars = nidaq.Properties.VariableNames;
    if ismember('pc_time', vars), raw = nidaq.pc_time;  src = 'pc_time';
    elseif ismember('recording_time', vars), raw = nidaq.recording_time;  src = 'recording_time';
    else, error('accel.csv has neither pc_time nor recording_time.');
    end
    n = numel(raw);  anchors = [1; find(diff(raw) ~= 0) + 1];
    if numel(anchors) == n, t = raw; return; end
    t = zeros(n, 1);
    for a = 1:numel(anchors)
        i0 = anchors(a);
        if a < numel(anchors)
            i1 = anchors(a+1) - 1;  m = i1 - i0 + 1;
            t(i0:i1) = raw(i0) + (0:m-1)' * (raw(anchors(a+1)) - raw(i0)) / m;
        else
            m = n - i0 + 1;  t(i0:n) = raw(i0) + (0:m-1)' / fs;
        end
    end
end

function [t, ok, info] = gsr_time(gsr)
% Shimmer hardware clock -> PC clock via the lower envelope of (pc - hw).
    ok = false;  t = gsr.pc_time;  info = 'pc_time (Bluetooth arrival) - hardware clock not available';
    if ~ismember('timestamp', gsr.Properties.VariableNames) || height(gsr) < 30, return; end
    hw = double(gsr.timestamp);
    dh = diff(hw);
    if any(dh <= 0), info = 'pc_time used: Shimmer counter not increasing'; return; end
    hw_s = (hw - hw(1)) / 32768;
    x = gsr.pc_time - hw_s;
    idx = floor(hw_s / 10) + 1;
    xm = accumarray(idx, x, [], @min, NaN);  hm = accumarray(idx, hw_s, [], @mean, NaN);
    good = ~isnan(xm);
    if sum(good) >= 2, p = polyfit(hm(good), xm(good), 1); else, p = [0, min(x)]; end
    if abs(p(1)) > 500e-6                                        % > 500 ppm = not a crystal
        info = sprintf('pc_time used: implausible Shimmer drift %.0f ppm', p(1)*1e6); return;
    end
    t = hw_s + polyval(p, hw_s);
    ok = true;
    info = sprintf('Shimmer hardware clock mapped to PC (drift %.1f ppm), first 5 rows dropped', p(1)*1e6);
end

function [lost, n_in] = missing_inside(t, t0, t1, gap_s)
% seconds of data missing inside [t0, t1]: gaps + late start + early end
    lost = NaN;  n_in = NaN;
    if isnan(t0) || isnan(t1) || isempty(t), return; end
    t = sort(t);
    gi = find(diff(t) > gap_s);
    ov = max(0, min(t(gi+1), t1) - max(t(gi), t0));
    lost = sum(ov) + max(0, min(t(1), t1) - t0) + max(0, t1 - max(t(end), t0));
    n_in = sum(ov > 0);
end

function X = get_cols(T, names)
    X = nan(height(T), numel(names));
    for c = 1:numel(names)
        if ismember(names{c}, T.Properties.VariableNames), X(:,c) = T.(names{c}); end
    end
end

function accel_mat = parse_shimmer_accel(col)
    n = numel(col);  accel_mat = NaN(n, 3);
    for i = 1:n
        v = sscanf(erase(string(col(i)), ["[","]"]), '%f,');
        if numel(v) == 3, accel_mat(i,:) = v'; end
    end
end

function v = get_first(x), if isempty(x), v = NaN; else, v = x(1); end, end
function v = get_last(x),  if isempty(x), v = NaN; else, v = x(end); end, end

function v = pct(x, p)
    x = sort(x(~isnan(x)));
    if isempty(x), v = NaN; return; end
    v = x(min(numel(x), max(1, round(p/100*numel(x)))));
end

function plan = build_plan(folders, root)
% Map raw folders to output folders, resolving redo pairs X / X_R:
%   use X_R unless X_R is incomplete and X is complete; the other -> X_X
    rels = cellfun(@(f) strrep(f, [root filesep], ''), folders, 'UniformOutput', false);
    plan = struct('src', {}, 'src_rel', {}, 'out_rel', {}, 'redo_note', {}, 'is_redo_pair', {}, 'chosen', {});
    for i = 1:numel(rels)
        r = rels{i};
        if endsWith(r, '_R') && ismember(r(1:end-2), rels), continue; end   % handled with its base
        if ~ismember([r '_R'], rels)
            plan(end+1) = mk(folders{i}, r, r, '', false, true); %#ok<AGROW>
            continue;
        end
        b = folders{i};  s = fullfile(root, [r '_R']);
        cb = is_complete(b);  cs = is_complete(s);
        if cb && ~cs
            chosen = b; other = s; note = 'original used: redo incomplete';
        elseif cb && cs
            chosen = s; other = b; note = 'redo used: both complete';
        elseif cs
            chosen = s; other = b; note = 'redo used: original incomplete';
        else
            chosen = s; other = b; note = 'redo used: both incomplete';
        end
        other_out = [r '_X'];
        if ismember(other_out, rels), other_out = [r '_R_X']; end
        plan(end+1) = mk(chosen, strrep(chosen, [root filesep], ''), r, note, true, true); %#ok<AGROW>
        plan(end+1) = mk(other, strrep(other, [root filesep], ''), other_out, ['not used (' note ')'], true, false); %#ok<AGROW>
    end
end

function p = mk(src, src_rel, out_rel, note, pair, chosen)
    p = struct('src', src, 'src_rel', src_rel, 'out_rel', out_rel, 'redo_note', note, ...
               'is_redo_pair', pair, 'chosen', chosen);
end

function tf = is_complete(folder)
    tf = all(cellfun(@(n) isfile(fullfile(folder, n)), {'accel.csv','audio.csv','gsr.csv','eye.csv','events.csv'}));
end

function out = find_trials(folder)
    out = {};
    names = {'accel.csv','audio.csv','gsr.csv','eye.csv','events.csv'};
    if any(cellfun(@(n) isfile(fullfile(folder, n)), names)), out{end+1} = folder; end
    d = dir(folder);  d = d([d.isdir] & ~ismember({d.name}, {'.','..','videos'}));
    for i = 1:numel(d), out = [out, find_trials(fullfile(folder, d(i).name))]; end %#ok<AGROW>
end

function T = structs_to_table(C)
    names = {};
    for i = 1:numel(C), names = union(names, fieldnames(C{i}), 'stable'); end
    T = table();
    for j = 1:numel(names)
        n = names{j};
        txt = any(cellfun(@(s) isfield(s, n) && (isstring(s.(n)) || ischar(s.(n))), C));
        if txt, col = strings(numel(C), 1); else, col = nan(numel(C), 1); end
        for i = 1:numel(C)
            if isfield(C{i}, n) && ~isempty(C{i}.(n)), col(i) = C{i}.(n); end
        end
        T.(n) = col;
    end
end
