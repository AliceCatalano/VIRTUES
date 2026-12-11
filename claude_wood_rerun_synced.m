function claude_wood_rerun_synced(steps, subjects)
% claude_wood_rerun_synced  -  run the analysis pipeline on the NEW synchronised files, next to (not over) the old results.
%
%   claude_wood_rerun_synced                       % steps 'collisions', 'features', 'figures'
%   claude_wood_rerun_synced({'features'})         % only some steps
%   claude_wood_rerun_synced({'stats'})            % the stats / models part (see below)
%   claude_wood_rerun_synced({'test3collision'})   % only the 5 Test3 collision steps (01 was missing from 'stats' before 8 Dec 2026)
%   claude_wood_rerun_synced({'collisions','features'}, {'subject_s20N','subject_s21H'})   % TRY IT on a few subjects first
%
% WHAT IT DOES NOT TOUCH
%   No existing script is edited. The real config.m is not changed. Instead a TEMPORARY config.m (a copy of the
%   real one with two lines added) is placed in a temporary folder that is also the current folder, so every script
%   that calls config() reads and writes only here:
%       cfg.data_root   = ~/Desktop/Virtues_Data_synced           (new .mat files from claude_wood_convert2mat_synced)
%       cfg.output_root = ~/Desktop/Virtues_Data/Analysis_synced  (all tables, figures, results of this run)
%   The old Virtues_Data/ and its Analysis/ are never written. (Same technique as claude_single_subject_pipeline.m.)
%   One exception, as in every run of this pipeline: scripts that write a result next to a trial's .mat files
%   (collision_results.mat, gsr_preprocessed.mat, ...) write them into the trial folders of Virtues_Data_synced.
%
% WHAT IT SKIPS ON PURPOSE (the new files already have these corrections, from the raw CSVs, for every subject)
%   convert2mat, claude_resync_subject (events / audio epoch / GSR counter), claude_eye_clock_fix,
%   claude_align_nidaq_to_audio. Running them again on the new files would shift the times a second time.
%
% STEPS (order as in the atlas, slide 4 and claude_single_subject_pipeline.m)
%   'collisions'  CollisionAnalysis_Auto                       -> collision_results.mat in every trial folder
%   'features'    perf_extract_features, Perf_extract_force_vibration_features, accel_exclusion_list,
%                 gsr_extract_features_v2, eye quality + eye_extract_features_v2,
%                 claude_eda_features_after5s, claude_eye_extract_features_nointerp
%   'figures'     collision events / locked / response, phase plots, metric plots, duration and collision scatters,
%                 TSSV / SCR rep lines, SCL-SCR time courses, TSS duration pairs, summary numbers
%                 (the steps of claude_regenerate_all.m plus the collision ones of claude_eye_generate_all.m)
%   'stats'       the models and tests of claude_eye_generate_all.m (Claude_run_eye_lmms, Claude_robust_lmms,
%                 Test3 analysis, ...). NOT in the default: they also need input files that only exist on the other
%                 machine (demographics, SURG-TLX answers). A step whose input is missing fails with a clear error,
%                 is listed in the summary, and the rest goes on.
%
% A step that fails is reported, the rest goes on. Log: <output_root>/rerun_synced_log_<date>.txt

if nargin < 1 || isempty(steps), steps = {'collisions', 'features', 'figures'}; end
if nargin < 2, subjects = {}; end                 % {} = all subjects of config.m (47)
DATA_ROOT = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
OUT_ROOT  = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
if ~isfolder(OUT_ROOT), mkdir(OUT_ROOT); end
assert(isfolder(DATA_ROOT), 'No synchronised data in %s', DATA_ROOT);

repo = fileparts(mfilename('fullpath'));
tmp  = tempname;  mkdir(tmp);  c0 = onCleanup(@() cleanup(tmp));
diary(fullfile(OUT_ROOT, sprintf('rerun_synced_log_%s.txt', datestr(now, 'yyyy-mm-dd_HHMM'))));  c1 = onCleanup(@() diary('off'));
t_start = now;

% ATI force calibration: next to the scripts (repo) if it is there, else in the synced data folder
cal_file = fullfile(repo, 'FT29125.cal');
if ~isfile(cal_file), cal_file = fullfile(DATA_ROOT, 'FT29125.cal'); end

% ---- temporary config.m: the real one + two override lines at the end of config()
txt = fileread(fullfile(repo, 'config.m'));
k   = regexp(txt, '\nend\s*\nfunction', 'once');
assert(~isempty(k), 'could not find the end of config() in config.m');
over = sprintf(['    %% --- claude_wood_rerun_synced: new synchronised data, separate output folder ---\n' ...
                '    cfg.data_root   = ''%s'';\n    cfg.output_root = ''%s'';\n' ...
                '    cfg.force_cal_path = ''%s'';   %% ATI calibration: FT29125.cal from the repo folder (or the synced folder)\n'], ...
                DATA_ROOT, OUT_ROOT, cal_file);
if ~isempty(subjects)
    over = [over sprintf(['    cfg.all_subjects = %s;\n    cfg.subjects_H = cfg.all_subjects(cellfun(@(s) s(end) == ''H'', cfg.all_subjects));\n' ...
                          '    cfg.subjects_N = cfg.all_subjects(cellfun(@(s) s(end) == ''N'', cfg.all_subjects));\n'], ...
                          ['{' strjoin(cellfun(@(s) ['''' s ''''], subjects, 'UniformOutput', false), ', ') '}'])];
end
write(tmp, 'config.m', [txt(1:k) over txt(k + 1:end)]);

% ---- temporary copy of eye_quality_report (saves eye_quality.mat, no csv), as in claude_single_subject_pipeline.m
txt = strrep(fileread(fullfile(repo, 'eye_quality_report.m')), '%save(fullfile(cfg.output_root,''eye_quality.mat''),''T_qual'');', ...
             'save(fullfile(cfg.output_root,''eye_quality.mat''),''T_qual''); return');
write(tmp, 'claude_tmp_eye_quality_report.m', regexprep(txt, '\n\s*writetable\([^\n]*', ''));

% ---- scripts with the data folder written INTO them (BASE_FOLDER = '~/Desktop/Virtues_Data', eyefeat = '.../Analysis/...')
% ignore config.m. Copies of them are made in tmp with the paths redirected, so they read the synchronised files and write
% into Analysis_synced. Rules: 'Virtues_Data/Analysis' -> 'Virtues_Data/Analysis_synced'; any other 'Virtues_Data' -> 'Virtues_Data_synced'.
skip = {'config.m', 'convert2mat.m'};
redirected = {};
for folder = {repo, fullfile(repo, 'ClaudeStats')}
    Fm = dir(fullfile(folder{1}, '*.m'));
    for i = 1:numel(Fm)
        if ismember(Fm(i).name, skip) || startsWith(Fm(i).name, 'claude_wood'), continue, end
        t = fileread(fullfile(Fm(i).folder, Fm(i).name));
        if ~contains(t, 'Virtues_Data'), continue, end
        t = regexprep(t, 'Virtues_Data/Analysis(?!_synced)', 'Virtues_Data/Analysis_synced');
        t = regexprep(t, 'Virtues_Data(?!_synced|/Analysis_synced)', 'Virtues_Data_synced');
        write(tmp, Fm(i).name, t);  redirected{end+1} = Fm(i).name; %#ok<AGROW>
    end
end
fprintf('Paths redirected to the synchronised folders in %d scripts:\n', numel(redirected));  fprintf('   %s\n', redirected{:});

% ---- Test1 / Test2 window rule (the repo's safe_trial_window.m is NOT edited; a changed copy is used only inside this run)
% Spacebar presses in Test1/Test2 mean different things (Alice, 2 Dec): the FIRST one (a few s after TRIAL_START) is the real start
% (Shimmer connected); later ones are the direction change of the peg transfer (first subjects) or mistakes (s30N).
% The repo version takes the LAST press before END, which cuts those trials to the second half (Test1 NHF 84 s instead of 103 s,
% the atlas had 102 s). In the copy, Test1/Test2 take the FIRST press; everything else (Test3, baselines, levels) is unchanged.
% FOUR trials where the first press is NOT the start (checked against the first GSR sample = moment the Shimmer connected):
%   s02N Test1, s25H Test2: no press at all;  s03H Test1 (single press 76 s after TRIAL_START), s22N Test2 (single press 27.7 s after):
%   that press is the direction change. For these four the start is the 6th GSR sample (the first 5 rows are unusable) of the same trial.
txt = fileread(fullfile(repo, 'safe_trial_window.m'));
pat = 't_start = t_col(find(kb_before_end,1,''last''));';
pat2 = '% Test3: fixed 180 s before the end event';
assert(contains(txt, pat) && contains(txt, pat2), 'safe_trial_window.m has changed: cannot apply the Test1/Test2 first-press rule');
new = ['if contains(ev_path, ''Test1'') || contains(ev_path, ''Test2'')' newline ...
       '            t_start = t_col(find(kb_before_end,1,''first''));   % claude_wood: first press = real start' newline ...
       '        else' newline ...
       '            t_start = t_col(find(kb_before_end,1,''last''));' newline ...
       '        end'];
txt = strrep(txt, pat, new);
% the four exceptions (placed before the Test3 rule, so it also covers the trials without any press)
exc = ['% claude_wood: hard-coded exceptions, start = first usable GSR sample of the same trial' newline ...
       '    if (contains(ev_path, ''subject_s02N'') && contains(ev_path, ''Test1'')) || (contains(ev_path, ''subject_s25H'') && contains(ev_path, ''Test2'')) || ...' newline ...
       '       (contains(ev_path, ''subject_s03H'') && contains(ev_path, ''Test1'')) || (contains(ev_path, ''subject_s22N'') && contains(ev_path, ''Test2''))' newline ...
       '        G = load(fullfile(fileparts(ev_path), ''gsr.mat''), ''GSR'');' newline ...
       '        t_start = G.GSR.time_rel(6);' newline ...
       '    end' newline '    '];
txt = strrep(txt, pat2, [exc pat2]);
write(tmp, 'safe_trial_window.m', txt);
fprintf('safe_trial_window: Test1/Test2 start = FIRST spacebar press, 4 hard-coded exceptions use the first GSR sample (temporary copy; repo file untouched)\n');

% ---- claude_collision_response: control moments that do not depend on the order of the data
% The script draws ONE random control moment per collision from a single stream (rng(1)). Anything that changes upstream (e.g. the
% Test1/Test2 windows, a subject added or removed) shifts the stream, so every later control changes and the p-values move
% (SCR NHF: p = .04 in the first rerun, .15 in the second, same collisions). In the temporary copy the draw is seeded by the
% collision itself (its time and the trial start), so the same collision always gets the same control. Repo file untouched.
fcr = fullfile(tmp, 'claude_collision_response.m');
if isfile(fcr), txt = fileread(fcr); else, txt = fileread(fullfile(repo, 'claude_collision_response.m')); end
p1 = 'c = control_time(t, a, b, pre(k), post(k), isoB(k), isoA(k), edge(k));';
p2 = 'function c = control_time(t, a, b, pre, post, isoB, isoA, edge)';
p3 = 'c = cand(randi(numel(cand)));';
assert(contains(txt, p1) && contains(txt, p2) && contains(txt, p3), 'claude_collision_response.m has changed: cannot make the control moments fixed');
txt = strrep(txt, p1, 'c = control_time(t, a, b, pre(k), post(k), isoB(k), isoA(k), edge(k), t(e));');
txt = strrep(txt, p2, 'function c = control_time(t, a, b, pre, post, isoB, isoA, edge, tc)');
txt = strrep(txt, p3, ['rs = RandStream(''mt19937ar'', ''Seed'', mod(round(1000 * (tc + 7 * a)), 2^31 - 1));   % claude_wood: fixed draw per collision' newline ...
                       '    c = cand(randi(rs, numel(cand)));']);
write(tmp, 'claude_collision_response.m', txt);
fprintf('claude_collision_response: control moment seeded by the collision itself (temporary copy; repo file untouched)\n');

addpath(repo, fullfile(repo, 'ClaudeStats'));  addpath(tmp, '-begin');
old = cd(tmp);  c2 = onCleanup(@() cd(old));      % files in the current folder win over the path, so work from tmp
clear config
cfg = config();
assert(strcmp(cfg.data_root, DATA_ROOT) && strcmp(cfg.output_root, OUT_ROOT), 'temporary config not active');
if ~isfolder(fullfile(OUT_ROOT, 'Claude_outputs')), mkdir(fullfile(OUT_ROOT, 'Claude_outputs')); end
fprintf('data_root   = %s\noutput_root = %s\nsubjects    = %d\n', cfg.data_root, cfg.output_root, numel(cfg.all_subjects));
if ~isfile(cfg.force_cal_path), fprintf(2, 'WARNING: %s not found: the force steps (Perf_extract_force_vibration_features, ...) will fail until you copy FT29125.cal there.\n', cfg.force_cal_path); end
miss = cfg.all_subjects(~cellfun(@(s) isfolder(fullfile(DATA_ROOT, s)), cfg.all_subjects));
if ~isempty(miss), fprintf(2, 'WARNING: no synchronised folder for: %s\n', strjoin(miss, ', ')); end

S = {};
if ismember('collisions', steps), S = [S; {'CollisionAnalysis_Auto'}]; end
if ismember('features', steps)
    S = [S; {'perf_extract_features'; 'Perf_extract_force_vibration_features'; 'accel_exclusion_list'; 'gsr_extract_features_v2'; ...
             'claude_tmp_eye_quality_report'; 'eye_extract_features_v2'; 'claude_eda_features_after5s'; 'claude_eye_extract_features_nointerp'}];
end
if ismember('figures', steps)
    S = [S; {'claude_collision_events'; 'claude_collision_locked'; 'claude_collision_response'; ...
             'ALL:claude_phase_plots_run'; 'ALL:claude_metric_plots_run'; 'ALL:claude_duration_scatter_run'; 'ALL:claude_collision_scatter_run'; ...
             'claude_tssv_all_phases'; 'claude_tssv_rep_lines'; 'claude_scr_rep_lines'; 'claude_scl_scr_timecourse'; ...
             'claude_tss_duration_pairs'; 'claude_metric_summary_numbers'}];
end
if ismember('stats', steps)
    S = [S; {'Claude_eye_extract_features_v2'; 'claude_eye_duplicate_scan'; 'claude_eye_dup_impact'; 'Claude_test3_analysis'; ...
             'claude_test3_collision_01_detect'; 'claude_test3_collision_02_extract'; 'claude_test3_collision_03_stats'; 'claude_test3_collision_04_controls'; ...
             'claude_test3_collision_05_injection'; 'Claude_run_eye_lmms'; 'Claude_run_layer1'; 'Claude_robust_lmms'; ...
             'Claude_Surg_tlx'; 'Claude_effects_demographics_mediation'; 'Claude_exploratory_angles'}];
end
if ismember('test3collision', steps)      % only the Test3 collision chain (01 makes detection.mat, which 02-05 read)
    S = [S; {'claude_test3_collision_01_detect'; 'claude_test3_collision_02_extract'; 'claude_test3_collision_03_stats'; ...
             'claude_test3_collision_04_controls'; 'claude_test3_collision_05_injection'}];
end

done = {};  failed = {};
for i = 1:numel(S)
    name = S{i};  all_m = startsWith(name, 'ALL:');  name = erase(name, 'ALL:');
    fprintf('\n##### [%d/%d] %s   (%s) #####\n', i, numel(S), name, datestr(now, 'HH:MM:SS'));
    if all_m, setenv('CLAUDE_ALL_METRICS', '1'); end
    try
        run_alone(name, cfg, tmp);  done{end+1} = name; %#ok<AGROW>
    catch ME
        where = '';  if ~isempty(ME.stack), where = sprintf(' (%s line %d)', ME.stack(1).name, ME.stack(1).line); end
        fprintf(2, 'FAILED %s: %s%s\n', name, ME.message, where);  failed(end+1, :) = {name, [ME.message where]}; %#ok<AGROW>
    end
    setenv('CLAUDE_ALL_METRICS', '');  close all force
end

% no-csv rule of this project: the .csv files written into Claude_outputs by THIS run are removed (results stay as .mat)
F = dir(fullfile(OUT_ROOT, 'Claude_outputs', '**', '*.csv'));  F = F([F.datenum] >= t_start);
for i = 1:numel(F), delete(fullfile(F(i).folder, F(i).name)); end
fprintf('\nDeleted %d .csv files written by this run (results kept as .mat)\n', numel(F));

% safety check: this run must not have written anything into the OLD data folder (outside its Analysis folders)
old_root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data');
[~, leak] = system(sprintf('find "%s" -type f -newermt "@%d" ! -path "%s/Analysis*" 2>/dev/null | head -5', old_root, round(posixtime(datetime(t_start, 'ConvertFrom', 'datenum', 'TimeZone', 'local'))), old_root));
if isempty(strtrim(leak)), fprintf('Check: nothing was written into the old %s\n', old_root);
else, fprintf(2, 'WARNING: files written into the OLD folder:\n%s\n', leak); end

fprintf('\n=========== SUMMARY ===========\nRan: %d\n', numel(done));  fprintf('   %s\n', done{:});
fprintf('Failed: %d\n', size(failed, 1));
for i = 1:size(failed, 1), fprintf('   %-38s %s\n', failed{i, 1}, failed{i, 2}); end
end

%% ------------------------------------------------------------------------
function run_alone(name, cfg, tmp)
% functions get cfg; scripts are run from a copy in tmp, because run() switches into the script's folder
% and the real config.m there would win over the temporary one
f = which(name);
if isempty(f), error('script not found on the path'); end
txt = regexprep(fileread(f), '^\s*%[^\n]*\n', '', 'lineanchors');
if startsWith(strtrim(txt), 'function')
    if nargin(name) >= 1, feval(name, cfg); else, feval(name); end
else
    g = fullfile(tmp, [name '.m']);
    if ~strcmp(f, g), copyfile(f, g); end
    run(g);
end
end

function write(folder, name, txt)
fid = fopen(fullfile(folder, name), 'w');  fwrite(fid, txt);  fclose(fid);
end

function cleanup(tmp)
rmpath(tmp);  rmdir(tmp, 's');  clear config
end
