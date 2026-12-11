% claude_wood_stats_clean  -  rerun the layer-1 tests, mixed models and Test3 collision statistics WITH our exclusions and feature choices
%                             (standalone script; no existing file is edited; the earlier results are left where they are, do not use them)
%
% RUN:  cd ~/VIRTUES;  claude_wood_stats_clean        (needs the 'stats' and 'test3collision' steps of claude_wood_rerun_synced done once)
%
% WHY:  the older statistics scripts load the raw feature tables, so they kept s16N's collision counts, the eye data of s12H/s15H, and the
%       earlier skin and gaze features.
% HOW:  1. clean copies of the tables are written to Analysis_synced/claude_wood_clean/ UNDER THE NAMES THE OLD SCRIPTS EXPECT:
%            performance : s16N collision counts set to NaN
%            skin        : eda_features_after5s (first 5 s left out) + the bad-trial list           (saved as eda_features_v2.mat)
%            eye         : pupil from eye_features_v2; gaze entropy, fixation rate, fixation duration, saccade rate from
%                          eye_features_nointerp; s12H and s15H set to NaN                          (saved as eye_features_v2.mat)
%            force/accel : force_vibration_features_clean (accelerometer and force exclusions already applied)
%            Test3 collision events: s16N removed; eye values of s12H/s15H, accelerometer intensity of excluded recordings, and skin
%            values of rejected skin trials set to NaN
%       2. the SAME statistical code is run on them from temporary copies with only these changes:
%            - gaze dispersion (not one of our measures) replaced by saccade rate in the layer-1 outcome lists
%            - the two per-trial "collision response" columns left out of the mixed models (replaced by claude_collision_response)
%            - saccade rate added to the mixed models
%       3. results written as csv to Analysis_synced/claude_wood_csv/clean_stats/
% NOTE: 'gaze_entropy' in the output tables is the fixed-grid entropy (gaze_entropy_fixed).

here  = fileparts(mfilename('fullpath'));
src   = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
clean = fullfile(src, 'claude_wood_clean');
out   = fullfile(src, 'claude_wood_csv', 'clean_stats');
for d = {clean, out, fullfile(clean, 'Claude_outputs', 'test3_collision')}, if ~isfolder(d{1}), mkdir(d{1}); end, end
addpath(here, fullfile(here, 'ClaudeStats'));

%% 1. clean tables
% performance
L = load(fullfile(src, 'perf_features.mat'), 'T');   T = claude_apply_exclusions(L.T, 'perf_features.mat', 'n_collisions');
assert(~any(isfinite(T.n_collisions(strcmp(T.subject, 'subject_s16N')))), 's16N collisions still present');
save(fullfile(clean, 'perf_features.mat'), 'T');
% skin
L = load(fullfile(src, 'eda_features_after5s.mat'), 'T');   T = L.T;
for c = {'scl_mean', 'scl_mean_bc', 'scr_freq', 'scr_mean_amp', 'scr_mean_amp_bc'}
    T = claude_apply_exclusions(T, 'eda_features_after5s.mat', c{1});
end
save(fullfile(clean, 'eda_features_v2.mat'), 'T');
EDA = T;
% eye
L = load(fullfile(src, 'eye_features_v2.mat'), 'T');                              T = L.T;
N = load(fullfile(src, 'Claude_outputs', 'eye', 'eye_features_nointerp.mat'), 'T');   N = N.T;
key  = @(X) strcat(string(X.subject), '|', string(X.phase), '|', string(X.acquisition));
[found, loc] = ismember(key(T), key(N));
from = {'gaze_entropy_fixed', 'fixation_rate', 'fixation_mean_dur', 'saccade_rate'};
to   = {'gaze_entropy',       'fixation_rate', 'fixation_mean_dur', 'saccade_rate'};
for i = 1:4
    v = nan(height(T), 1);   v(found) = N.(from{i})(loc(found));   T.(to{i}) = v;
end
for c = {'pupil_mean_norm', 'gaze_entropy', 'fixation_rate', 'fixation_mean_dur', 'saccade_rate'}
    T = claude_apply_exclusions(T, 'eye_features_v2.mat', c{1});
    assert(~any(isfinite(T.(c{1})(ismember(string(T.subject), ["subject_s12H", "subject_s15H"])))), 'bad eye subjects still present');
end
save(fullfile(clean, 'eye_features_v2.mat'), 'T');
fprintf('Eye rows without a no-interpolation value (NaN for gaze measures): %d of %d\n', sum(~found), height(T));
% force and accelerometer
copyfile(fullfile(src, 'force_vibration_features_clean.mat'), clean);
copyfile(fullfile(src, 'accel_exclusion_lists.mat'), clean);
% Test3 collision events
X = load(fullfile(src, 'accel_exclusion_lists.mat'), 'tssv_subj_excl', 'tssv_acq_excl');
Q = load(fullfile(src, 'Claude_outputs', 'test3_collision', 'extracted.mat'));
Q.T  = Q.T(~strcmp(string(Q.T.subject), "subject_s16N"), :);
Q.SS = Q.SS(~strcmp(string(Q.SS.subject), "subject_s16N"), :);
Q.KE = Q.KE(~strcmp(Q.KE(:, 1), 'subject_s16N'), :);
Q.KP = Q.KP(~strcmp(Q.KP(:, 1), 'subject_s16N'), :);
bad_eye = ["subject_s12H", "subject_s15H"];
% eye
m = ismember(string(Q.T.subject), bad_eye);
for c = {'pupil_resp', 'pupil_base', 'sac_diff', 'disp_diff'}, Q.T.(c{1})(m) = NaN; end
m = ismember(string(Q.SS.subject), bad_eye);
vn = Q.SS.Properties.VariableNames;
for c = vn(startsWith(vn, {'pupil', 'sac_', 'disp_', 'r_'})), Q.SS.(c{1})(m) = NaN; end
for i = find(ismember(Q.KP(:, 1), cellstr(bad_eye)))', Q.KP{i, 3}(:) = NaN; end
% rejected skin trials (no SCR value in the cleaned skin table)
rej = EDA(ismember(string(EDA.phase), ["Test2", "Test3"]) & ~isfinite(EDA.scr_freq), :);
for r = 1:height(rej)
    s = string(rej.subject(r));   p = string(rej.phase(r));
    m = string(Q.T.subject) == s & string(Q.T.phase) == p;     Q.T.eda_resp(m) = NaN;
    m = string(Q.SS.subject) == s & string(Q.SS.phase) == p;
    for c = vn(startsWith(vn, {'eda_', 'r_'})), Q.SS.(c{1})(m) = NaN; end
    for i = find(strcmp(Q.KE(:, 1), char(s)) & strcmp(Q.KE(:, 2), char(p)))', Q.KE{i, 3}(:) = NaN; end
    fprintf('Test3 collision stats: skin not used for %s %s\n', s, p);
end
% accelerometer intensity
m = ismember(string(Q.T.subject), string(X.tssv_subj_excl));
for r = 1:size(X.tssv_acq_excl, 1)
    m = m | (string(Q.T.subject) == string(X.tssv_acq_excl{r, 1}) & string(Q.T.phase) == string(X.tssv_acq_excl{r, 2}));
end
Q.T.nidaq_peak_g(m) = NaN;
save(fullfile(clean, 'Claude_outputs', 'test3_collision', 'extracted.mat'), '-struct', 'Q');

%% 2. temporary folder: config pointing at the clean tables + patched copies of the statistics code
tmp = tempname;   mkdir(tmp);
txt = fileread(fullfile(here, 'config.m'));
k = regexp(txt, '\nend\s*\nfunction', 'once');   assert(~isempty(k), 'could not find the end of config() in config.m');
over = sprintf('    cfg.data_root = ''%s'';\n    cfg.output_root = ''%s'';\n', fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced'), clean);
put(tmp, 'config.m', [txt(1:k) over txt(k + 1:end)]);
for f = {'Claude_layer1_simple_comparisons.m', 'Claude_layer1_levels_comparisons.m'}
    txt = fileread(fullfile(here, 'ClaudeStats', f{1}));
    txt = swap(txt, '''gaze_dispersion'',   sources.eye', '''saccade_rate'',      sources.eye');
    put(tmp, f{1}, txt);
end
txt = fileread(fullfile(here, 'ClaudeStats', 'Claude_robust_lmms.m'));
txt = swap(txt, '''EDA'',''collision_scr_amp_mean_bc'',E,''''; ...', '...');
txt = swap(txt, '''Eye'',''collision_pupil_response_mean'',Y,''collision_pupil_response_mean''; ...', '''Eye'',''saccade_rate'',Y,''saccade_rate''; ...');
txt = swap(txt, 'for oc = {''scr_mean_amp_bc'',''collision_scr_amp_mean_bc''}', 'for oc = {''scr_mean_amp_bc''}');
put(tmp, 'Claude_robust_lmms.m', txt);
copyfile(fullfile(here, 'ClaudeStats', 'claude_test3_collision_03_stats.m'), tmp);

old = cd(tmp);   addpath(tmp, '-begin');   clear config
cfg = config();   assert(strcmp(cfg.output_root, clean), 'temporary config not active');
failed = {};
jobs = {'layer-1 baseline',  @() Claude_layer1_simple_comparisons(cfg, 'baseline', 'Baseline1', 'Baseline2', 'baseline_elastic')
        'layer-1 peg',       @() Claude_layer1_simple_comparisons(cfg, 'test', 'Test1', 'Test2', 'test_pegtransfer')
        'layer-1 levels',    @() Claude_layer1_levels_comparisons(cfg)
        'mixed models',      @() run_file(fullfile(tmp, 'Claude_robust_lmms.m'))
        'Test3 collisions',  @() run_file(fullfile(tmp, 'claude_test3_collision_03_stats.m'))};
for j = 1:size(jobs, 1)
    fprintf('\n##### %s #####\n', jobs{j, 1});
    try, jobs{j, 2}();
    catch ME, fprintf(2, 'FAILED %s: %s\n', jobs{j, 1}, ME.message);   failed{end+1} = jobs{j, 1}; %#ok<SAGROW>
    end
    cd(tmp);   close all force
end
cd(old);   rmpath(tmp);   rmdir(tmp, 's');   clear config

%% 3. export
C = fullfile(clean, 'Claude_outputs');
files = {'layer1_baseline_elastic_results.mat', 'baseline';  'layer1_test_pegtransfer_results.mat', 'peg';  'layer1_levels_results.mat', 'levels'};
for i = 1:3
    f = fullfile(C, 'layer1', files{i, 1});   if ~isfile(f), continue, end
    L = load(f, 'results');   n = fieldnames(L.results);
    for k = 1:numel(n)
        if istable(L.results.(n{k})), writetable(L.results.(n{k}), fullfile(out, [files{i, 2} '__' n{k} '.csv'])); end
    end
end
f = fullfile(C, 'robust_lmm', 'robust_lmm_results.mat');
if isfile(f)
    L = load(f);
    writetable(L.TR, fullfile(out, 'robust__training.csv'));
    writetable(L.TT, fullfile(out, 'robust__transfer.csv'));
    writetable(L.T3, fullfile(out, 'robust__threeway.csv'));
end
for n = {'results_primary', 'results_by_group', 'results_sensitivity', 'results_fir_clusters'}
    f = fullfile(C, 'test3_collision', [n{1} '.csv']);
    if isfile(f), copyfile(f, fullfile(out, ['test3__' n{1} '.csv'])); end
end
fprintf('\nFailed: %d %s\nResults in %s\n', numel(failed), strjoin(failed, ', '), out);

%% ----------------------------------------------------------------------------------------------------------------
function txt = swap(txt, a, b)
assert(contains(txt, a), 'the statistics script has changed, cannot find: %s', a);
txt = strrep(txt, a, b);
end

function put(folder, name, txt)
fid = fopen(fullfile(folder, name), 'w');  fwrite(fid, txt);  fclose(fid);
end

function run_file(f)
% a function of its own, so that the "clear" at the top of the old scripts only clears this workspace
run(f);
end
