function R = claude_eye_clock_fix(cfg, csv_root, do_write, method)
% Puts every eye.mat on the PC clock that all other streams use.
%
% Problem: eye timestamps (timestamp_unix_seconds) come from the Neon phone clock, which is never synced with the PC.
% Its offset is constant within a session (SD ~5 ms) but differs per subject (0.1-2.1 s).
%
% Two ways to measure the offset, both computed for every trial and compared in the report:
% 'recording_time': offset = min( recording_time - timestamp ) over the first second.
%   recording_time is when the PC received the sample; the minimum is the sample with the least transport delay.
%   eye.mat already keeps the recording_time column inside EYE.data (convert2mat stores every numeric column),
%   so this needs no CSV.
% 'end' (end of recording): all streams stop when the recorder stops, so
%   offset = last GSR sample (PC clock) - last eye sample. Independent of recording_time; less exact (stop jitter,
%   Bluetooth delay of the GSR) and impossible in trials without gsr.mat.
% method (default 'recording_time'): which of the two is WRITTEN into eye.mat.
%
% csv_root (optional, '' to skip): folder with the raw CSVs (same subfolders as cfg.data_root). If given, each
%   eye.csv is compared with eye.mat to prove that the stored columns are the raw ones.
% do_write (default false): false = only measure and report; true = write the corrected time into eye.mat.
%   The phone time is kept in EYE.time_unix_phone, the offset in EYE.clock_offset_s. A file already fixed is
%   recognised (EYE.clock_fixed) and never shifted twice.
%
% R: one row per eye.mat. Also saved to <output_root>/Claude_outputs/sync_check/eye_clock_offsets.mat

if nargin < 2, csv_root = ''; end
if nargin < 3, do_write = false; end
if nargin < 4, method = 'recording_time'; end
assert(ismember(method, {'recording_time', 'end'}), 'method must be ''recording_time'' or ''end''');
out = fullfile(cfg.output_root, 'Claude_outputs', 'sync_check');
if ~isfolder(out), mkdir(out); end

F = dir(fullfile(cfg.data_root, 'subject_*', '**', 'eye.mat'));
rows = {};
for i = 1:numel(F)
    d    = F(i).folder;
    subj = regexp(d, 'subject_[^/\\]+', 'match', 'once');
    if ~ismember(subj, cfg.all_subjects), continue, end
    rel  = strrep(d, [cfg.data_root filesep], '');
    if ~startsWith(rel, 'subject_'), rel = strrep(d, cfg.data_root, ''); end

    L = load(fullfile(d, 'eye.mat'), 'EYE');   EYE = L.EYE;
    already = isfield(EYE, 'clock_fixed');
    if already, t_phone = EYE.time_unix_phone(:); else, t_phone = EYE.time_unix(:); end

    off1 = NaN;  sd = NaN;  note = '';
    c = find(strcmp(EYE.channel_names, 'recording_time'), 1);
    if isempty(c)
        note = 'no recording_time column';
    else
        rec = EYE.data(:, c);
        dly = rec - t_phone;
        first = rec <= min(rec) + 1;
        off1 = min(dly(first));
        sd   = std(dly - off1, 'omitnan');                 % should be small if the offset is constant within the trial
    end

    % end of recording (GSR, PC clock)
    off2 = NaN;
    if isfile(fullfile(d, 'gsr.mat'))
        G = load(fullfile(d, 'gsr.mat'), 'GSR');
        off2 = max(G.GSR.time_unix) - max(t_phone);
    end
    if strcmp(method, 'end'), off = off2; else, off = off1; end

    % raw CSV check
    csv_ok = NaN;
    if ~isempty(csv_root)
        f = fullfile(csv_root, rel, 'eye.csv');
        if isfile(f)
            E = readtable(f);
            csv_ok = height(E) == numel(t_phone) && max(abs(E.timestamp_unix_seconds - t_phone)) < 1e-6;
            if ~isempty(c), csv_ok = csv_ok && max(abs(E.recording_time - EYE.data(:, c))) < 1e-6; end
        else
            note = [note ' no eye.csv'];
        end
    end

    % write
    written = false;
    if do_write && ~already && isfinite(off)
        EYE.time_unix_phone = t_phone;
        EYE.clock_offset_s  = off;
        EYE.time_unix       = t_phone + off;
        EYE.time_rel        = EYE.time_unix - EYE.t0_unix;
        EYE.clock_fixed     = sprintf('claude_eye_clock_fix %s, method ''%s''', datestr(now, 'yyyy-mm-dd'), method);
        save(fullfile(d, 'eye.mat'), 'EYE');
        written = true;
    end
    rows(end+1, :) = {subj, rel, off1, off2, sd, csv_ok, already, written, strtrim(note)}; %#ok<AGROW>
    if mod(numel(rows), 200) == 0, fprintf('%d eye files\n', numel(rows)); end
end
R = cell2table(rows, 'VariableNames', {'subject', 'folder', 'offset_s', 'offset_end_s', 'sd_within_s', 'csv_matches', 'was_fixed_before', 'written', 'note'});
save(fullfile(out, 'eye_clock_offsets.mat'), 'R');

%% report
fprintf('\n=== Eye clock offset: %d eye files ===\n', height(R));
fprintf('Method written: ''%s''\n', method);
fprintf('recording_time offset: %d files, median %.2f s, range %.2f to %.2f s; within-trial SD median %.1f ms\n', ...
    sum(isfinite(R.offset_s)), median(R.offset_s, 'omitnan'), min(R.offset_s), max(R.offset_s), 1000 * median(R.sd_within_s, 'omitnan'));
fprintf('end-of-recording offset: %d files, median %.2f s, range %.2f to %.2f s\n', ...
    sum(isfinite(R.offset_end_s)), median(R.offset_end_s, 'omitnan'), min(R.offset_end_s), max(R.offset_end_s));
both = isfinite(R.offset_s) & isfinite(R.offset_end_s);
fprintf('Agreement (end minus recording_time), %d files: median %.3f s, 90%% of files within %.3f s\n', ...
    sum(both), median(R.offset_end_s(both) - R.offset_s(both)), prctile(abs(R.offset_end_s(both) - R.offset_s(both)), 90));
if ~isempty(csv_root), fprintf('Raw CSV identical to eye.mat in %d of %d files\n', sum(R.csv_matches == 1), sum(isfinite(R.csv_matches))); end
fprintf('Written now: %d, already fixed before: %d\n', sum(R.written), sum(R.was_fixed_before));
subs = unique(R.subject);
fprintf('\nPer subject: median offset recording_time (SD across trials) | median offset end of recording, s\n');
for s = 1:numel(subs)
    q = strcmp(R.subject, subs{s});
    fprintf('  %-14s %6.2f (%.3f) | %6.2f\n', subs{s}, median(R.offset_s(q), 'omitnan'), std(R.offset_s(q), 'omitnan'), median(R.offset_end_s(q), 'omitnan'));
end
end
