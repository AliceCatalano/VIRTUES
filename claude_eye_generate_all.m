function claude_eye_generate_all(redo_features, only)
% Regenerates EVERY claude_ figure and result that uses eye data (after the eye clock fix).
%   claude_eye_generate_all          % features already rebuilt by claude_rerun_after_eye_fix: skip them
%   claude_eye_generate_all(true)    % also rebuild eye_features_v2.mat and eye_features_nointerp.mat first
%   claude_eye_generate_all(false, {'Claude_run_eye_lmms', ...})   % only these steps
% Log: <output_root>/Claude_outputs/eye_generate_log_<date>.txt. A step that fails is reported, the rest goes on.
% The ClaudeStats scripts also write .csv tables; per the no-csv rule the .csv files created by this run are deleted at the end
% (each script also saves its results as .mat).

if nargin < 1, redo_features = false; end
if nargin < 2, only = {}; end
cfg = config();
repo = fileparts(mfilename('fullpath'));
addpath(repo, fullfile(repo, 'ClaudeStats'));        % run() switches into a script's own folder, so the repo must be on the path
co  = fullfile(cfg.output_root, 'Claude_outputs');
diary(fullfile(co, sprintf('eye_generate_log_%s.txt', datestr(now, 'yyyy-mm-dd_HHMM'))));
c1 = onCleanup(@() diary('off'));
t_start = now;

steps = {};
if redo_features
    steps = [steps; {'eye_extract_features_v2'; 'claude_eye_extract_features_nointerp'}];
end
steps = [steps; {
    'Claude_eye_extract_features_v2'      % ClaudeStats corrected detector (200 Hz grid) -> eye/eye_features_claude.mat, used by the stats below
    'claude_eye_duplicate_scan'           % duplicated eye rows per trial
    'claude_eye_dup_impact'               % does the no-interpolation detector change the subjects with duplicated rows?
    'claude_collision_events'             % isolated collisions (needed by the two below)
    'claude_collision_locked'             % pupil + saccade rate around collisions (and SCL/SCR)
    'claude_collision_response'           % collision vs matched control moments
    'EYE_ONLY:claude_phase_plots_run'     % phase plots, eye metrics only
    'EYE_ONLY:claude_metric_plots_run'
    'EYE_ONLY:claude_duration_scatter_run'
    'EYE_ONLY:claude_collision_scatter_run'
    'Claude_test3_analysis'               % Test3 (feedback swapped)
    'claude_test3_collision_02_extract'   % Test2 / Test3 collision responses incl. pupil and gaze
    'claude_test3_collision_03_stats'
    'claude_test3_collision_04_controls'
    'claude_test3_collision_05_injection'
    'Claude_run_eye_lmms'                 % gaze mixed models, original vs corrected detector
    'Claude_run_layer1'                   % simple comparisons incl. pupil, gaze entropy, fixations
    'Claude_robust_lmms'
    'Claude_Surg_tlx'                     % needed by Claude_exploratory_angles
    'Claude_effects_demographics_mediation'
    'Claude_exploratory_angles'
    }];

if ~isempty(only), steps = steps(ismember(erase(steps, 'EYE_ONLY:'), only)); end
done = {};  failed = {};
for k = 1:numel(steps)
    name = steps{k};  eye_only = startsWith(name, 'EYE_ONLY:');  name = erase(name, 'EYE_ONLY:');
    fprintf('\n##### [%d/%d] %s%s #####\n', k, numel(steps), name, repmat(' (eye metrics only)', 1, eye_only));
    if eye_only, setenv('CLAUDE_ONLY_EYE', '1'); end
    try
        run_alone(name, cfg);
        done{end+1} = name; %#ok<AGROW>
    catch ME
        fprintf(2, 'FAILED %s: %s\n', name, ME.message);
        failed(end+1, :) = {name, ME.message}; %#ok<AGROW>
    end
    setenv('CLAUDE_ONLY_EYE', '');
    close all force
end

%% no-csv rule: remove the .csv files this run created
F = dir(fullfile(co, '**', '*.csv'));
F = F([F.datenum] >= t_start);
for i = 1:numel(F), delete(fullfile(F(i).folder, F(i).name)); end
fprintf('\nDeleted %d .csv files written by this run (results kept as .mat)\n', numel(F));

fprintf('\n=========== SUMMARY ===========\nRan: %d\n', numel(done));  fprintf('   %s\n', done{:});
fprintf('Failed: %d\n', size(failed, 1));
for k = 1:size(failed, 1), fprintf('   %-38s %s\n', failed{k, 1}, failed{k, 2}); end
end

function run_alone(name, cfg)
% functions get cfg, scripts run in this function's own workspace (many start with "clear")
f = which(name);
if isempty(f), error('not on the path'); end
txt = regexprep(fileread(f), '^\s*%[^\n]*\n', '', 'lineanchors');
if startsWith(strtrim(txt), 'function')
    if nargin(name) >= 1, feval(name, cfg); else, feval(name); end
else
    run(f);
end
end
