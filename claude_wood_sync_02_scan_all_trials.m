%% claude_wood_sync_02_scan_all_trials.m
% =========================================================================
% Runs claude_wood_sync_analyze_trial.m on EVERY trial folder of every
% subject and writes one summary table + overview figures.
%
% OUTPUT (nothing is written inside the recordings folder):
%   <OUT_DIR>/claude_wood_sync_all_trials.csv   one row per trial folder
%   <OUT_DIR>/claude_wood_sync_checkpoint.mat   lets you stop and resume
%   <OUT_DIR>/claude_wood_sync_*.png            overview figures
%   Column meanings: see the header of claude_wood_sync_analyze_trial.m
%
% RUNTIME
%   Only the time columns are read, but the accel/audio CSVs are 100+ MB
%   each, so the whole dataset takes hours. The script saves after every
%   trial; just run it again to continue where it stopped.
%   To try it quickly, put one or two subjects in SUBJECTS first.
%
% WHAT A "TRIAL FOLDER" IS
%   Any folder under recordings/subject_*/ that contains at least one of
%   accel.csv, audio.csv, gsr.csv, eye.csv, events.csv. Anything below a
%   'videos' folder is skipped (that is handled by script 04).
% =========================================================================
clear; clc; close all;

RECORDINGS_ROOT ='/run/user/1002/gvfs/smb-share:server=shark,share=acatalano';
SUBJECTS        = {};      % {} = all subject_* folders, or e.g. {'subject_s20N','subject_Rachael'}
OUT_DIR         = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis', 'claude_wood_sync');
RESUME          = false;    % false = start from scratch

if ~exist(OUT_DIR, 'dir'), mkdir(OUT_DIR); end
ckpt_file = fullfile(OUT_DIR, 'claude_wood_sync_checkpoint.mat');
csv_file  = fullfile(OUT_DIR, 'claude_wood_sync_all_trials.csv');

%% 1) find trial folders ----------------------------------------------------
if isempty(SUBJECTS)
    d = dir(fullfile(RECORDINGS_ROOT, 'subject_*'));
    SUBJECTS = {d([d.isdir]).name};
end
folders = {};
for i = 1:numel(SUBJECTS)
    folders = [folders, find_trial_folders(fullfile(RECORDINGS_ROOT, SUBJECTS{i}))]; %#ok<AGROW>
end
fprintf('%d trial folders in %d subjects\n', numel(folders), numel(SUBJECTS));

%% 2) analyse (resumable) ---------------------------------------------------
results = {};  done = {};
if RESUME && isfile(ckpt_file)
    load(ckpt_file, 'results', 'done');
    fprintf('Resuming: %d folders already done\n', numel(done));
end
for i = 1:numel(folders)
    f = folders{i};
    if ismember(f, done), continue; end
    fprintf('[%d/%d] %s ... ', i, numel(folders), strrep(f, RECORDINGS_ROOT, ''));
    tic;
    try
        R = claude_wood_sync_analyze_trial(f);
        R.error = "";
    catch ME
        R = struct('folder', string(f), 'error', string(ME.message));
        fprintf('ERROR: %s ', ME.message);
    end
    rel = strsplit(strrep(f, [RECORDINGS_ROOT filesep], ''), filesep);
    R.subject = string(rel{1});
    R.trial   = string(strjoin(rel(2:end), '/'));
    results{end+1} = R;  done{end+1} = f; %#ok<SAGROW>
    save(ckpt_file, 'results', 'done');
    fprintf('%.1f s\n', toc);
end

%% 3) table ----------------------------------------------------------------
T = structs_to_table(results);
T = sortrows(T, 't_first_any');
T.date = string(datetime(T.t_first_any, 'ConvertFrom', 'posixtime', 'TimeZone', 'local', 'Format', 'yyyy-MM-dd HH:mm'));
first = {'subject','trial','date','error'};  
T = T(:, [first, setdiff(T.Properties.VariableNames, first, 'stable')]);
writetable(T, csv_file);
fprintf('\nSaved %s (%d rows)\n', csv_file, height(T));

%% 4) printed summary per subject -------------------------------------------
fprintf('\n%-18s %6s | %-27s | %-21s | %-15s | %-13s | %-9s\n', 'subject', 'trials', ...
    'eye misplacement s (min..max)', 'START event delay s', 'audio bias ms', 'accel lost', 'gsr p99ms');
subs = unique(T.subject, 'stable');
for i = 1:numel(subs)
    m = T.subject == subs(i);
    fprintf('%-18s %6d | %+8.3f .. %+8.3f        | %6.2f .. %6.2f      | %5.1f .. %5.1f  | %5d (max)   | %6.0f\n', ...
        subs(i), sum(m), min(T.eye_misplacement_s(m)), max(T.eye_misplacement_s(m)), ...
        min(T.events_start_delay_s(m)), max(T.events_start_delay_s(m)), ...
        min(T.audio_c2m_bias_ms(m)), max(T.audio_c2m_bias_ms(m)), ...
        max(T.accel_est_lost_samples(m)), max(T.gsr_pc_jitter_p99_ms(m)));
end
fprintf('\nTrials with problems (counts):\n');
fprintf('  |eye misplacement| > 50 ms      : %d / %d\n', sum(abs(T.eye_misplacement_s) > 0.05), sum(~isnan(T.eye_misplacement_s)));
fprintf('  START event delay > 50 ms       : %d / %d\n', sum(T.events_start_delay_s > 0.05), sum(~isnan(T.events_start_delay_s)));
fprintf('  END event missing               : %d / %d\n', sum(isnan(T.t_end_event) & T.events_n > 0), sum(T.events_n > 0));
fprintf('  NIDAQ lost samples > 0          : %d / %d\n', sum(T.accel_est_lost_samples > 0), sum(~isnan(T.accel_n)));
fprintf('  NIDAQ backward time steps > 0   : %d / %d\n', sum(T.accel_n_backward > 0), sum(~isnan(T.accel_n)));
fprintf('  audio lost samples > 0          : %d / %d\n', sum(T.audio_est_lost_samples > 0), sum(~isnan(T.audio_n)));
fprintf('  GSR dropped packets > 0         : %d / %d\n', sum(T.gsr_n_dropped > 0), sum(~isnan(T.gsr_n)));
fprintf('  errors while reading            : %d\n', sum(T.error ~= ""));

% Where do the big gaps happen? (relative to the START event, seconds)
% If accel, audio and the eye arrival-delay peak sit at the SAME moment,
% one thing froze everything (recorder / PC), not the individual sensors.
if ismember('accel_max_step_rel_start_s', T.Properties.VariableNames)
    q = @(x) prctile(x(~isnan(x)), [10 50 90]);
    fprintf('\nLocation of the largest gap relative to START (p10 / median / p90, s):\n');
    fprintf('  NIDAQ largest step     : %7.2f %7.2f %7.2f\n', q(T.accel_max_step_rel_start_s));
    fprintf('  audio largest step     : %7.2f %7.2f %7.2f\n', q(T.audio_max_step_rel_start_s));
    fprintf('  eye largest arrival lag: %7.2f %7.2f %7.2f\n', q(T.eye_max_lat_rel_start_s));
    same = abs(T.accel_max_step_rel_start_s - T.audio_max_step_rel_start_s) < 1 & ...
           abs(T.accel_max_step_rel_start_s - T.eye_max_lat_rel_start_s) < 3;
    fprintf('  trials where all three coincide (within 1-3 s): %d / %d\n', sum(same), sum(~isnan(T.accel_max_step_rel_start_s)));
    fprintf('  NIDAQ trials with incomplete batches (= rows dropped by recorder): %d / %d\n', ...
        sum(T.accel_n_incomplete_batches > 0), sum(~isnan(T.accel_n)));
end

%% 5) figures --------------------------------------------------------------
dt = datetime(T.t_first_any, 'ConvertFrom', 'posixtime', 'TimeZone', 'local');

fig = figure('Color', 'w', 'Position', [50 50 1200 900]);
subplot(4,1,1);
plot(dt, T.eye_misplacement_s, 'o', 'MarkerSize', 3); grid on; yline(0, 'k');
ylabel('s'); title('EYE: how far convert2mat.m shifts eye data (+ = later than real). Each dot = one trial');
subplot(4,1,2);
plot(dt, T.events_start_delay_s, 'o', dt, T.events_end_delay_s, 'x', 'MarkerSize', 3); grid on;
legend('START', 'END', 'Location', 'best'); ylabel('s');
title('EVENTS: recording\_time minus time inside the event (= how late convert2mat.m puts them)');
subplot(4,1,3);
plot(dt, T.audio_c2m_bias_ms, 'o', 'MarkerSize', 3); grid on; ylabel('ms');
title('AUDIO: minimum extra delay added by the median correction in convert2mat.m');
subplot(4,1,4);
plot(dt, T.accel_est_lost_samples, 'o', dt, T.audio_est_lost_samples, 'x', 'MarkerSize', 3); grid on;
legend('NIDAQ', 'audio', 'Location', 'best'); ylabel('samples');
title('Estimated lost samples per trial');
exportgraphics(fig, fullfile(OUT_DIR, 'claude_wood_sync_overview.png'));

fig2 = figure('Color', 'w', 'Position', [100 100 1200 500]);
subplot(1,2,1);
plot(dt, T.eye_drift_ppm, 'o', dt, T.gsr_clock_drift_ppm, 'x', 'MarkerSize', 3); grid on;
legend('eye phone vs PC', 'Shimmer vs PC', 'Location', 'best'); ylabel('ppm');
title({'Clock drift inside each trial', '(1 ppm = 3.6 ms per hour)'});
subplot(1,2,2);
plot(dt, T.gsr_pc_jitter_p99_ms, 'o', 'MarkerSize', 3); grid on; ylabel('ms');
title('GSR: p99 of pc\_time error vs Shimmer hardware clock');
exportgraphics(fig2, fullfile(OUT_DIR, 'claude_wood_sync_drift_gsr.png'));
fprintf('\nFigures saved in %s\n', OUT_DIR);

%% ------------------------------------------------------------------------
function out = find_trial_folders(folder)
    out = {};
    names = {'accel.csv','audio.csv','gsr.csv','eye.csv','events.csv'};
    if any(cellfun(@(n) isfile(fullfile(folder, n)), names))
        out{end+1} = folder;
    end
    d = dir(folder);
    d = d([d.isdir] & ~ismember({d.name}, {'.','..','videos'}));
    for i = 1:numel(d)
        out = [out, find_trial_folders(fullfile(folder, d(i).name))]; %#ok<AGROW>
    end
end

function T = structs_to_table(C)
% Structs may have different fields (e.g. a row with an error). Build the
% union of all fields; missing numbers -> NaN, missing text -> "".
    names = {};
    for i = 1:numel(C), names = union(names, fieldnames(C{i}), 'stable'); end
    T = table();
    for j = 1:numel(names)
        n = names{j};
        is_text = any(cellfun(@(s) isfield(s, n) && (isstring(s.(n)) || ischar(s.(n))), C));
        if is_text
            col = strings(numel(C), 1);
            for i = 1:numel(C), if isfield(C{i}, n), col(i) = string(C{i}.(n)); end, end
        else
            col = nan(numel(C), 1);
            for i = 1:numel(C), if isfield(C{i}, n) && ~isempty(C{i}.(n)), col(i) = double(C{i}.(n)); end, end
        end
        T.(n) = col;
    end
end
