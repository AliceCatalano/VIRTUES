function trials = claude_trial_list(cfg, subj)
% All trial folders of one subject: phase, level (NaN if none), rep (NaN if none), dir.
% Phases: Baseline1, Baseline2 (levels 1-5), Training (levels 1-5, reps 1-10), Test1, Test2.
base   = fullfile(cfg.data_root, subj);
trials = struct('phase', {}, 'level', {}, 'rep', {}, 'dir', {});

for b = {'Baseline1', 'Baseline2'}
    for lv = 1:5
        trials(end+1) = struct('phase', b{1}, 'level', lv, 'rep', NaN, 'dir', fullfile(base, b{1}, sprintf('Level%d', lv)));
    end
end
for lv = 1:5
    for r = 1:cfg.n_training_reps
        d = fullfile(base, sprintf('level_L%d', lv), sprintf('rep_%02d', r));
        if ~isfolder(d) && isfolder([d '_R']), d = [d '_R']; end
        trials(end+1) = struct('phase', 'Training', 'level', lv, 'rep', r, 'dir', d);
    end
end
for p = {'Test1', 'Test2', 'Test3'}
    trials(end+1) = struct('phase', p{1}, 'level', NaN, 'rep', NaN, 'dir', fullfile(base, p{1}));
end
end
