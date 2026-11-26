function T = claude_apply_exclusions(T, file, col)
% Sets the metric to NaN for subjects known to have corrupted readings, so they drop out of the plots.
% Edit the lists below. TSSF/TSSV need nothing here: force_vibration_features_clean.mat already has
% accel_exclusion_list.m's subject AND per-acquisition exclusions applied as NaN.
    eye_bad  = {'subject_s12H','subject_s15H'};   % eye_known_bad in plot_unified_training_trends.m ("per methods doc")
    coll_bad = {'subject_s16N'};                  % exclude_s16n_collisions.m (a no-op if you already ran it)
    bad = {};
    if ismember(file, {'eye_features_v2.mat','eye_features_nointerp.mat'}), bad = eye_bad; end   % s15H is ~60 Hz with ~30% coverage; s12H per methods doc
        if strcmp(col, 'n_collisions') || strcmp(col, 'coll_per_min'), bad = coll_bad; end
    % skin-conductance trials where the tonic/phasic split failed (tonic below 0 although the measured conductance never is):
    % {subject, phase, acquisition}. Dropped from every SCL / SCR column. Found 2026-11-20, see FIGURE_GUIDE.md section 10.
    sc_bad = {'subject_s41H','level_L5','rep_01'; 'subject_s41H','level_L4','rep_03'; 'subject_s41H','level_L4','rep_04'; 'subject_s41H','level_L4','rep_05'; ...
              'subject_s41H','level_L4','rep_06'; 'subject_s41H','level_L4','rep_07'; 'subject_s41H','level_L4','rep_08'; 'subject_s41H','level_L4','rep_09'; ...
              'subject_s41H','level_L4','rep_10'; 'subject_s41H','level_L3','rep_01'; 'subject_s41H','level_L3','rep_09'; ...
              'subject_s02N','level_L2','rep_09'; 'subject_s02N','level_L2','rep_10'; 'subject_s02N','level_L4','rep_06'; 'subject_s02N','level_L4','rep_10'; ...
              'subject_s02N','Baseline2','Level3'; 'subject_s02N','Baseline2','Level4'; 'subject_s10H','level_L1','rep_05'; 'subject_s10H','Test3','main'};
    is_eda_file = ismember(file, {'eda_features_v2.mat','eda_features_after5s.mat'});
    is_sc_col   = startsWith(col, {'scl','scr','gsr','collision_scr','collision_response'});
    if is_eda_file && is_sc_col
        for k = 1:size(sc_bad,1)
            m = strcmp(cellstr(T.subject),sc_bad{k,1}) & strcmp(cellstr(T.phase),sc_bad{k,2}) & strcmp(cellstr(T.acquisition),sc_bad{k,3});
            T.(col)(m) = NaN;
        end
    end
    % single-trial exclusions: {file, column, subject, phase, acquisition}
    trial_bad = {'eda_features_v2.mat','scr_mean_amp_bc','subject_s41H','level_L5','rep_01'};   % 5.77 uS artefact, drove y-range
    for k = 1:size(trial_bad,1)
        if ismember(file,{trial_bad{k,1},'eda_features_after5s.mat'}) && strcmp(col,trial_bad{k,2})
            m = strcmp(cellstr(T.subject),trial_bad{k,3}) & strcmp(cellstr(T.phase),trial_bad{k,4}) & strcmp(cellstr(T.acquisition),trial_bad{k,5});
            T.(col)(m) = NaN;
        end
    end
    if isempty(bad), return; end
    m = ismember(cellstr(T.subject), bad);
    T.(col)(m) = NaN;
end