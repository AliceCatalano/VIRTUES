%% claude_test3_window_check.m
% How is the Test3 window defined for each subject, and does it match the fixed 180 s?
% Shows: where the start came from (keyboard / TRIAL_START), the window length, and the start the
% resting-state rule would give (end - 180 s). Read-only.

cfg = config();
fixed_len = 180;                                   % Test3 protocol length, s

subs = cfg.all_subjects(:);
rows = {};
for i = 1:numel(subs)
    ev_path = fullfile(cfg.data_root, subs{i}, 'Test3', 'events.mat');
    [a, b]  = safe_trial_window(ev_path);            % old rule: last keypress before END
    [a2, b2] = claude_test3_window(ev_path);         % new rule: 180 s before END
    if isnan(a) || isnan(b), rows(end+1, :) = {subs{i}, NaN, NaN, 'none', NaN, NaN, NaN, NaN}; continue, end

    L      = load(ev_path, 'EVENTS');
    labels = L.EVENTS.data;
    t      = L.EVENTS.time_rel;  if iscell(t), t = str2double(t); end
    kb     = contains(labels, '[Publisher]') & contains(labels, 'event_spacebar') & t < b;
    if any(kb), src = 'keyboard'; else, src = 'TRIAL_START'; end

    n_keys = sum(contains(labels, 'event_spacebar'));
    rows(end+1, :) = {subs{i}, a, b, src, b - a, n_keys, a2, b2 - a2};
end
T = cell2table(rows, 'VariableNames', {'subject', 't_start', 't_end', 'start_from', 'length_s', 'n_spacebar_events', 'new_start', 'new_length_s'});
T.diff_from_180 = T.length_s - fixed_len;
disp(T)

fprintf('\nStart from keyboard: %d, from TRIAL_START: %d, none: %d\n', sum(strcmp(T.start_from, 'keyboard')), sum(strcmp(T.start_from, 'TRIAL_START')), sum(strcmp(T.start_from, 'none')));
fprintf('Window length (s): median %.1f, min %.1f, max %.1f\n', median(T.length_s, 'omitnan'), min(T.length_s), max(T.length_s));
fprintf('Subjects more than 5 s away from %d s: %d\n', fixed_len, sum(abs(T.diff_from_180) > 5));

% Event labels of the first subject, so you can see what is logged
L = load(fullfile(cfg.data_root, subs{1}, 'Test3', 'events.mat'), 'EVENTS');
disp(table(L.EVENTS.time_rel(:), L.EVENTS.data(:), 'VariableNames', {'time_rel', 'label'}))
