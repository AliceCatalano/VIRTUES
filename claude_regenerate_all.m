function claude_regenerate_all(only)
% Regenerates every claude_ per-metric figure from the current feature tables (all metrics, not only eye).
% Eye-specific and collision outputs: claude_eye_generate_all.m.
%   claude_regenerate_all                      % everything below
%   claude_regenerate_all({'claude_scr_rep_lines'})   % only these steps
% Log: <output_root>/Claude_outputs/regenerate_log_<date>.txt

if nargin < 1, only = {}; end
cfg  = config();
repo = fileparts(mfilename('fullpath'));  addpath(repo, fullfile(repo, 'ClaudeStats'));
co   = fullfile(cfg.output_root, 'Claude_outputs');
diary(fullfile(co, sprintf('regenerate_log_%s.txt', datestr(now, 'yyyy-mm-dd_HHMM'))));  c1 = onCleanup(@() diary('off'));

steps = {
    'claude_eda_features_after5s'          % SCL/SCR features without the first 5 s, failed / dead / flat channels left out
    'ALL:claude_phase_plots_run'           % every metric (claude_all_metric_list.m)
    'ALL:claude_metric_plots_run'
    'ALL:claude_duration_scatter_run'
    'ALL:claude_collision_scatter_run'
    'claude_tssv_all_phases'
    'claude_tssv_rep_lines'
    'claude_scr_rep_lines'
    'claude_scl_scr_timecourse'
    'claude_tss_duration_pairs'
    'claude_metric_summary_numbers'        % numbers for the slide comments
    };
if ~isempty(only), steps = steps(ismember(erase(steps, 'ALL:'), only)); end
done = {};  failed = {};
for k = 1:numel(steps)
    name = steps{k};  all_m = startsWith(name, 'ALL:');  name = erase(name, 'ALL:');
    fprintf('\n##### [%d/%d] %s #####\n', k, numel(steps), name);
    if all_m, setenv('CLAUDE_ALL_METRICS', '1'); end
    try
        run_alone(name);                                  % own workspace: many scripts start with "clear"
        done{end+1} = name; %#ok<AGROW>
    catch ME
        fprintf(2, 'FAILED %s: %s\n', name, ME.message);  failed(end+1, :) = {name, ME.message}; %#ok<AGROW>
    end
    setenv('CLAUDE_ALL_METRICS', '');  close all force
end
fprintf('\n=========== SUMMARY ===========\nRan: %d\n', numel(done));  fprintf('   %s\n', done{:});
fprintf('Failed: %d\n', size(failed, 1));
for k = 1:size(failed, 1), fprintf('   %-34s %s\n', failed{k, 1}, failed{k, 2}); end
end

function run_alone(name)
f = which(name);  txt = regexprep(fileread(f), '^\s*%[^\n]*\n', '', 'lineanchors');
if startsWith(strtrim(txt), 'function'), feval(name); else, run(f); end
end
