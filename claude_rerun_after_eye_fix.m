function claude_rerun_after_eye_fix(csv_root, method)
% Fixes the eye clock and reruns everything that depends on eye time / eye_features_v2.mat.
%   claude_rerun_after_eye_fix('/path/to/the/csv/folder')   % with the raw-CSV check
%   claude_rerun_after_eye_fix('')                          % without it (eye.mat already holds recording_time)
%   claude_rerun_after_eye_fix('', 'end')                   % write the end-of-recording (GSR) offset instead
% method: 'recording_time' (default) or 'end'; both are always measured and compared, see claude_eye_clock_fix.
% Everything printed is saved in <output_root>/Claude_outputs/sync_check/rerun_log_<date>.txt
%
% Before a step runs, its .mat inputs in <output_root> are checked. A step whose input is missing (and not made by an
% earlier step) is SKIPPED and listed at the end with the missing file. A step that crashes is listed too; the rest goes on.

if nargin < 1, csv_root = ''; end
if nargin < 2, method = 'recording_time'; end
cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'sync_check');
if ~isfolder(out), mkdir(out); end
diary(fullfile(out, sprintf('rerun_log_%s.txt', datestr(now, 'yyyy-mm-dd_HHMM'))));
cleanup = onCleanup(@() diary('off'));

%% 1. measure only, stop if something is odd
fprintf('\n##### 1. Measuring eye clock offsets #####\n');
R = claude_eye_clock_fix(cfg, csv_root, false, method);
if ~isempty(csv_root) && any(R.csv_matches == 0)
    disp(R(R.csv_matches == 0, {'folder', 'note'}));
    error('Some eye.mat files differ from their eye.csv. Stopped before changing anything.');
end
if strcmp(method, 'end'), used = R.offset_end_s; else, used = R.offset_s; end      % only the offset that will be written
if any(abs(used) > 5)
    disp(R(abs(used) > 5, {'folder', 'offset_s', 'offset_end_s'}));
    error('Offsets above 5 s: not the expected phone-clock problem. Stopped before changing anything.');
end

%% 2. write the corrected time into eye.mat
fprintf('\n##### 2. Writing corrected eye time #####\n');
claude_eye_clock_fix(cfg, csv_root, true, method);

%% 3. everything downstream, in dependency order
steps = {
    % features
    'eye_extract_features_v2'             % eye_preprocess_v2 + eye_rest_baseline -> eye_features_v2.mat (T, T_coll)
    'claude_eye_extract_features_nointerp'
    'merge_modality_tables'               % -> merged_features.mat
    % core statistics
    'run_eye_lmms'
    'run_eye_transfer_lmms'
    'run_training_lmms_3way'
    'run_correlation_analyses'
    'run_cross_modal_correlations'
    'run_mediation_analysis'
    'Eye_hypotheses'
    'Cross_modality_edaEye_analyses'
    'Cross_modality_edaEye_analysePt2s'
    'cross_modality_tssv_tssf_eda_pupil'
    'Eye_collBins_groups'
    'Unified_intensity_bins'
    'Cross_modality_corrected_c3_c4'
    'collision_bins_subject_level'
    'collision_hypothesis_tests'
    'run_perf_physiology_correlation'
    % core figures
    'plot_learning_curves'
    'plot_learning_curves_levels'
    'plot_layer1_levels'
    'plot_transfer_paired_estimation'
    'plot_transfer_curves'
    'plot_level_divergence'
    'plot_all_level_divergence_figures'
    'plot_correlation_forest'
    'print_table3_transfer'
    'plot_unified_training_trends'
    'Plot_paper_figures'
    % claude figures
    'claude_collision_locked'
    'claude_collision_response'
    'claude_phase_plots_run'
    'claude_metric_plots_run'
    'claude_duration_scatter_run'
    'claude_collision_scatter_run'
    'claude_sync_verify'                  % slow; the eye offset should now be ~0
    };

done = {};  skipped = {};  failed = {};
for k = 1:numel(steps)
    name = steps{k};
    miss = missing_inputs(name, cfg);
    if ~isempty(miss)
        fprintf('\n----- SKIP %s: missing %s\n', name, strjoin(miss, ', '));
        skipped(end+1, :) = {name, strjoin(miss, ', ')}; %#ok<AGROW>
        continue
    end
    fprintf('\n##### %s #####\n', name);
    try
        run_alone(name, cfg);
        done{end+1} = name; %#ok<AGROW>
    catch ME
        fprintf(2, 'FAILED %s: %s\n', name, ME.message);
        failed(end+1, :) = {name, ME.message}; %#ok<AGROW>
    end
    close all
end

%% summary
fprintf('\n=========== SUMMARY ===========\n');
fprintf('Ran: %d\n', numel(done));  fprintf('   %s\n', done{:});
fprintf('Skipped (input missing): %d\n', size(skipped, 1));
for k = 1:size(skipped, 1), fprintf('   %-36s %s\n', skipped{k, 1}, skipped{k, 2}); end
fprintf('Failed: %d\n', size(failed, 1));
for k = 1:size(failed, 1), fprintf('   %-36s %s\n', failed{k, 1}, failed{k, 2}); end
fprintf('Log in %s\n', out);
end

%% ---- local functions ----
function run_alone(name, cfg)
% functions get cfg, scripts run in this function's own workspace (many start with "clear")
f = which(name);
txt = fileread(f);
if startsWith(strtrim(regexprep(txt, '^\s*%[^\n]*\n', '', 'lineanchors')), 'function')
    if nargin(name) >= 1, feval(name, cfg); else, feval(name); end
else
    run(f);
end
end

function miss = missing_inputs(name, cfg)
% .mat files the script loads from output_root that do not exist (its own output files are not inputs)
txt   = fileread(which(name));
loads = regexp(txt, 'load\(\s*fullfile\(\s*cfg\.output_root\s*,\s*''([^'']+\.mat)''', 'tokens');
loads = unique(cellfun(@(c) c{1}, loads, 'UniformOutput', false));
miss  = loads(~cellfun(@(f) isfile(fullfile(cfg.output_root, f)), loads));
end
