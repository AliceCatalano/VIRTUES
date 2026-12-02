function claude_single_subject_pipeline(subj, steps, opts)
% Runs the whole pipeline for ONE subject, from the raw CSVs to the claude_ figures, without touching the group results.
%   claude_single_subject_pipeline('subject_Rachael')
%   claude_single_subject_pipeline('subject_Rachael', {'review'})        % only some parts (see STEPS)
%   claude_single_subject_pipeline('subject_Rachael', {}, struct('rest', 'pretrial', 'exclude_phases', {{'Test2','Test3'}}))
% STEPS: 'convert'   raw CSV -> .mat (convert2mat) + timing correction from the raw CSVs (claude_resync_subject)
%        'resync'    only the timing correction
%        'synccheck' audio-mixer vs NI-DAQ lag per trial (claude_sync_verify)
%        'align'     measure the lag, shift the NI-DAQ onto the audio clock where it is off by whole read blocks, measure again
%        'collisions' CollisionAnalysis_Auto (collision_results.mat in every trial folder)
%        'features'  core + claude feature tables
%        'review'    one figure per trial with the detected collisions (video check) + frequency analysis of every collision
%        'plots'     learning curves (phase plots, P1-P4, rep lines, rep 1 vs rep 10 per level), collision-locked / response
% OPTS:  rest           'resting' (default: resting block R1) or 'pretrial' (1 s after the first sample to 1 s before TRIAL_START
%                       of Baseline1/Level1, for a subject without a usable resting block)
%        exclude_phases phases removed from the feature tables before the plots (e.g. practice / play trials); their
%                       collisions stay in the review and frequency analysis
%
% How it stays separate: a temporary config.m (copy of the real one, in a temporary folder that is also the current folder)
% sets cfg.all_subjects = {subj} and cfg.output_root = <Analysis>/single_subject/<subj>, so every script reads and writes
% only there. Core files are not edited; convert2mat, eye_quality_report, the resting baselines and claude_tss_duration_pairs
% are run as temporary copies. The .mat files in the subject's own trial folders ARE written, as for every subject.
% Log: <single-subject root>/pipeline_log_<date>.txt

if nargin < 2 || isempty(steps), steps = {'convert', 'align', 'collisions', 'features', 'review'}; end   % 'plots' only when asked
if nargin < 3, opts = struct(); end
if ~isfield(opts, 'rest'), opts.rest = 'resting'; end
if ~isfield(opts, 'exclude_phases'), opts.exclude_phases = {}; end
real = config();
root = fullfile(real.output_root, 'single_subject', subj);  if ~isfolder(root), mkdir(root); end
repo = fileparts(mfilename('fullpath'));
tmp  = tempname;  mkdir(tmp);  c0 = onCleanup(@() cleanup(tmp));
diary(fullfile(root, sprintf('pipeline_log_%s.txt', datestr(now, 'yyyy-mm-dd_HHMM'))));  c1 = onCleanup(@() diary('off'));

% ---- temporary copies
txt = fileread(fullfile(repo, 'config.m'));
k   = regexp(txt, '\nend\s*\nfunction', 'once');  assert(~isempty(k), 'could not find the end of config() in config.m');
write(tmp, 'config.m', [txt(1:k) sprintf(['    %% --- single-subject run (claude_single_subject_pipeline) ---\n' ...
      '    cfg.all_subjects = {''%s''};\n    cfg.subjects_H = {};  cfg.subjects_N = cfg.all_subjects;\n    cfg.output_root  = ''%s'';\n'], subj, root) txt(k + 1:end)]);
write(tmp, 'claude_tmp_convert2mat.m', regexprep(fileread(fullfile(repo, 'convert2mat.m')), 'SUBJECTS_TO_RUN\s*=\s*\{[^}]*\};', sprintf('SUBJECTS_TO_RUN = {''%s''};', subj), 'once'));
txt = strrep(fileread(fullfile(repo, 'eye_quality_report.m')), '%save(fullfile(cfg.output_root,''eye_quality.mat''),''T_qual'');', 'save(fullfile(cfg.output_root,''eye_quality.mat''),''T_qual''); return');
write(tmp, 'claude_tmp_eye_quality_report.m', regexprep(txt, '\n\s*writetable\([^\n]*', ''));
txt = fileread(fullfile(repo, 'claude_tss_duration_pairs.m'));           % your version, but saved to file and not shown
txt = strrep(strrep(txt, '%exportgraphics(fig, file', 'exportgraphics(fig, file'), '''Visible'', ''on''', '''Visible'', ''off''');
write(tmp, 'claude_tmp_tss_pairs.m', txt);
if strcmp(opts.rest, 'pretrial')
    write(tmp, 'gsr_rest_baseline.m', rest_template('gsr'));  write(tmp, 'eye_rest_baseline.m', rest_template('eye'));
else                                                                   % resting block too short -> no reference instead of an error
    txt = regexprep(fileread(fullfile(repo, 'gsr_rest_baseline.m')), '(\n\s*)(proc = gsr_preprocess\(gsr_path, cfg, t_start, t_win_end\);)', ...
          '$1try, $2 catch ME, warning(''gsr_rest_baseline: %s -- no resting reference'', ME.message); rest_ref = []; return; end', 'once');
    write(tmp, 'gsr_rest_baseline.m', txt);
end

addpath(repo, fullfile(repo, 'ClaudeStats'));  addpath(tmp, '-begin');
old = cd(tmp);  c2 = onCleanup(@() cd(old));     % files in the current folder win over the path, so work from tmp
cfg = config();
assert(strcmp(cfg.output_root, root) && isequal(cfg.all_subjects, {subj}), 'temporary config not active');
fprintf('Single-subject run for %s -> %s  (rest reference: %s; excluded from plots: %s)\n', subj, root, opts.rest, strjoin(opts.exclude_phases, ', '));

S = {};
if ismember('convert', steps),    S = [S; {'claude_tmp_convert2mat'}]; end
if any(ismember({'convert', 'resync'}, steps)), S = [S; {'claude_resync_subject'}]; end
if ismember('synccheck', steps), S = [S; {'claude_sync_verify'}]; end
if ismember('align', steps), S = [S; {'claude_sync_verify'; 'claude_align_nidaq_to_audio'; 'claude_sync_verify'}]; end
if ismember('collisions', steps), S = [S; {'CollisionAnalysis_Auto'}]; end
if ismember('features', steps)
    S = [S; {'perf_extract_features'; 'Perf_extract_force_vibration_features'; 'accel_exclusion_list'; 'gsr_extract_features_v2'; ...
             'claude_tmp_eye_quality_report'; 'eye_extract_features_v2'; 'claude_eda_features_after5s'; 'claude_eye_extract_features_nointerp'}];
end
if ismember('review', steps), S = [S; {'claude_collision_review'; 'claude_collision_frequency'}]; end
if ismember('plots', steps)
    S = [S; {'claude_tmp_exclude_phases'; 'claude_tmp_metric_lists'; 'claude_collision_events'; 'claude_collision_locked'; 'claude_collision_response'; ...
             'ALL:claude_phase_plots_run'; 'ALL:claude_metric_plots_run'; 'claude_tssv_rep_lines'; 'claude_scr_rep_lines'; ...
             'claude_scl_scr_timecourse'; 'claude_tmp_tss_pairs'; 'claude_metric_summary_numbers'}];
end
done = {};  failed = {};
for i = 1:numel(S)
    name = S{i};  all_m = startsWith(name, 'ALL:');  name = erase(name, 'ALL:');
    fprintf('\n##### [%d/%d] %s #####\n', i, numel(S), name);
    if all_m, setenv('CLAUDE_ALL_METRICS', '1'); end
    try
        run_alone(name, cfg, tmp, opts);  done{end+1} = name; %#ok<AGROW>
    catch ME
        where = '';  if ~isempty(ME.stack), where = sprintf(' (%s line %d)', ME.stack(1).name, ME.stack(1).line); end
        fprintf(2, 'FAILED %s: %s%s\n', name, ME.message, where);  failed(end+1, :) = {name, [ME.message where]}; %#ok<AGROW>
    end
    setenv('CLAUDE_ALL_METRICS', '');  close all force
end
F = dir(fullfile(root, '**', '*.csv'));  for i = 1:numel(F), delete(fullfile(F(i).folder, F(i).name)); end   % no-csv rule
fprintf('\n=========== SUMMARY ===========\nRan: %d\n', numel(done));  fprintf('   %s\n', done{:});
fprintf('Failed: %d\n', size(failed, 1));
for i = 1:size(failed, 1), fprintf('   %-38s %s\n', failed{i, 1}, failed{i, 2}); end
end

%% ---- steps that live here
function exclude_phases(cfg, phases)
% remove the given phases from this subject's feature tables (only in the single-subject folder)
if isempty(phases), return, end
for f = {'perf_features.mat', 'force_vibration_features.mat', 'force_vibration_features_clean.mat', 'eda_features_v2.mat', ...
         'eda_features_after5s.mat', 'eye_features_v2.mat', fullfile('Claude_outputs', 'eye', 'eye_features_nointerp.mat')}
    p = fullfile(cfg.output_root, f{1});  if ~isfile(p), continue, end
    L = load(p);  n0 = height(L.T);  L.T = L.T(~ismember(cellstr(L.T.phase), phases), :);
    save(p, '-struct', 'L');  fprintf('%s: %d -> %d rows\n', f{1}, n0, height(L.T));
end
end

function claude_tmp_metric_lists_make(tmp, cfg)
% If this subject has no resting reference, plot raw pupil (mm) and raw SCR amplitude (uS) instead of the rest-normalised ones.
repl = {};
E = load(fullfile(cfg.output_root, 'eye_features_v2.mat'), 'T');
if all(~isfinite(E.T.pupil_mean_norm)), repl(end+1, :) = {'pupil_mean_norm', 'pupil_mean', 'Pupil (normalised to rest)', 'Pupil (mm), no resting reference'}; end
G = fullfile(cfg.output_root, 'eda_features_after5s.mat');
if isfile(G), G = load(G, 'T'); if all(~isfinite(G.T.scr_mean_amp_bc)), repl(end+1, :) = {'scr_mean_amp_bc', 'scr_mean_amp', 'SCR mean amplitude (bc)', 'SCR mean amplitude (uS), no resting reference'}; end, end
for f = {'claude_eye_metric_list', 'claude_all_metric_list'}
    txt = fileread(which(f{1}));
    for i = 1:size(repl, 1), txt = strrep(strrep(txt, repl{i, 3}, repl{i, 4}), ['''' repl{i, 1} ''''], ['''' repl{i, 2} '''']); end
    write(tmp, [f{1} '.m'], txt);
end
fprintf('Metric lists for plotting: %d column(s) replaced by raw versions\n', size(repl, 1));
end

function txt = rest_template(kind)
% Resting reference from the recording BEFORE Baseline1/Level1 starts (1 s after the first sample to 1 s before TRIAL_START).
% Same output fields as gsr_rest_baseline.m / eye_rest_baseline.m.
head = ['function rest_ref = %s_rest_baseline(subj, cfg)\n' ...
        '%% TEMPORARY (claude_single_subject_pipeline, rest = ''pretrial''): reference = pre-trial part of Baseline1/Level1.\n' ...
        'd = fullfile(cfg.data_root, subj, ''Baseline1'', ''Level1'');  rest_ref = [];\n' ...
        'f = fullfile(d, ''%s.mat'');  if ~isfile(f), return, end\n' ...
        '[a, ~] = safe_trial_window(fullfile(d, ''events.mat''));  X = load(f);  X = X.(char(fieldnames(X)));\n' ...
        't0 = min(X.time_rel) + 1;  t1 = a - 1;  if t1 - t0 < 3, return, end\n' ...
        'keep = fullfile(d, ''%s_preprocessed.mat'');  had = isfile(keep);  if had, copyfile(keep, [keep ''.bak'']); end   %% the preprocessing saves here: put the trial''s own file back afterwards\n'];
restore = 'if had, movefile([keep ''.bak''], keep); else, delete(keep); end\nend\n';
if strcmp(kind, 'gsr')
    body = ['proc = gsr_preprocess(f, cfg, t0, t1);\n' ...
            'rest_ref.tonic_mean = mean(proc.tonic);  rest_ref.tonic_std = std(proc.tonic);\n' ...
            'rest_ref.phasic_mean = mean(proc.phasic);  rest_ref.phasic_std = std(proc.phasic);\n' ...
            'rest_ref.gsr_mean = mean(proc.gsr_us);  rest_ref.gsr_std = std(proc.gsr_us);\n' ...
            'rest_ref.source = f;  rest_ref.window = [t0 t1];\n' ...
            'fprintf(''  pre-trial reference [%%.1f-%%.1f s]: tonic_mean=%%.4f uS\\n'', t0, t1, rest_ref.tonic_mean);\n' restore];
else
    body = ['proc = eye_preprocess(f, cfg, t0, t1);  v = proc.pupil(isfinite(proc.pupil));  if numel(v) < 2, return, end\n' ...
            'rest_ref.pupil_mean = mean(v);  rest_ref.pupil_std = std(v);  rest_ref.source = f;  rest_ref.window = [t0 t1];\n' ...
            'fprintf(''  pre-trial eye reference [%%.1f-%%.1f s]: pupil_mean=%%.4f mm\\n'', t0, t1, rest_ref.pupil_mean);\n' restore];
end
txt = sprintf([head body], kind, kind, kind);
end

function run_alone(name, cfg, tmp, opts)
% functions get cfg; scripts are run from a copy in tmp, because run() switches into the script's folder
% and the real config.m there would win over the temporary one
switch name
    case 'claude_tmp_metric_lists',   claude_tmp_metric_lists_make(tmp, cfg);  return
    case 'claude_tmp_exclude_phases', exclude_phases(cfg, opts.exclude_phases);  return
end
f = which(name);  txt = regexprep(fileread(f), '^\s*%[^\n]*\n', '', 'lineanchors');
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
