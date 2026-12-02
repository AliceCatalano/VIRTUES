%% claude_collision_scatter_run.m
% Metric (y) vs collisions in the trial (x), same grid as the duration figures. Reads saved feature tables only.
% Writes ONLY to <output_root>/Claude_outputs/collision_scatter/{per_trial,per_min}[_rep]/.
% Two x variables: n_collisions (count per trial) and coll_per_min (= n_collisions / (duration_s/60)).
clear; clc; close all; cfg = config();
REP_LEVEL = true;   % true: Training row = one dot per repetition (output folders get a _rep suffix); false: one dot per subject (mean over reps)
r = cfg.output_root; out = fullfile(r,'Claude_outputs','collision_scatter');
P = load(fullfile(r,'perf_features.mat'),'T'); P = P.T;
eyefeat = '/home/acatalano/Desktop/Virtues_Data/Analysis/Claude_outputs/eye';
P.coll_per_min = P.n_collisions ./ (P.duration_s/60);
P = claude_apply_exclusions(P,'perf_features.mat','n_collisions');      % s16N out of the x variable
P = claude_apply_exclusions(P,'perf_features.mat','coll_per_min');
X = {'n_collisions','Collisions per trial','per_trial'; 'coll_per_min','Collisions per minute','per_min'};
list = {   % file, column, label, transform
 %  'perf_features.mat',                  'duration_s',         'Completion time (s)',     '';
 % 'perf_features.mat',                  'n_collisions',       'Collisions per trial',    '';
 'eda_features_after5s.mat',                'scl_mean',           'Tonic SCL',               '';
 'eda_features_after5s.mat',                'scr_freq',           'SCR frequency (/min)',    '';
 'eda_features_after5s.mat',                'scr_mean_amp_bc',    'SCR mean amplitude (bc)', '';
};   % list closed here: the entries below are switched off
 % 'eye_features_v2.mat',                'pupil_mean_norm',    'Pupil (normalised)',      '';
 % 'eye_features_nointerp.mat',          'gaze_entropy_fixed', 'Gaze entropy (bits)',     '';
 % 'eye_features_nointerp.mat',          'fixation_rate',      'Fixations per min',       '';
 % 'eye_features_nointerp.mat',          'fixation_mean_dur',  'Fixation mean duration',  '';
 % 'eye_features_nointerp.mat',          'saccade_count',      'Saccade count',           '';
 % 'eye_features_nointerp.mat',          'saccade_rate',       'Saccade rate',            '';
 % 'force_vibration_features_clean.mat', 'tssf',               'log TSSF',                'log';
 % 'force_vibration_features_clean.mat', 'tssv',               'log TSSV',                'log'};
if strcmp(getenv('CLAUDE_ONLY_EYE'), '1'), list = claude_eye_metric_list(); end   % eye-only run from claude_eye_generate_all.m
if strcmp(getenv('CLAUDE_ALL_METRICS'), '1'), list = claude_all_metric_list(); end   % every metric, from claude_regenerate_all.m
cache = containers.Map(); repsfx = ''; if REP_LEVEL, repsfx = '_rep'; end
for xi = 1:size(X,1)
    D = claude_metric_matrices(P,X{xi,1},[],5,10,3);
    
    for i = 1:size(list,1)
        f = list{i,1}; col = list{i,2};
        
        if ~isKey(cache,f)
            p = fullfile(eyefeat,f); if ~isfile(p), p = fullfile(cfg.output_root,f); end; if ~isfile(p), warning('missing %s, skipping',f); continue; end
            L = load(p,'T'); cache(f) = L.T;
        end
        
        T = cache(f); 
        if ~ismember(col,T.Properties.VariableNames)
            warning('%s has no column %s, skipping',f,col); 
            continue;
        end
        
        if strcmp(list{i,4},'log')
            tf = @(x) log(x + 0./(x>0)); 
        else
            tf = []; 
        end
        T = claude_apply_exclusions(T,f,col); 
        M = claude_metric_matrices(T,col,tf,5,10,3);
        claude_duration_scatter(M,D,list{i,3},fullfile(out,X{xi,3}),col,X{xi,2},['vs_' X{xi,3}]);
        ok = reshape(any(any(isfinite(M.TR),1),2),1,[]) | reshape(any(any(isfinite(M.BL),1),2),1,[]) | any(isfinite(M.TE),1);
        fprintf('[%s] %s: %d NHF, %d HF subjects with valid data (of %d in table)\n',X{xi,3},col,sum(ok&~M.grp(:)'),sum(ok&M.grp(:)'),numel(M.grp));
    end
end