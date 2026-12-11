function claude_wood_check_test_windows(data_root)
% claude_wood_check_test_windows  -  READ-ONLY check of the Test1 / Test2 / Test3 trial windows.
%
% WHY: the old atlas says Test1 lasts 102 s (NHF) / 92 s (HF), the rerun on the synchronised data gives 84 / 73 s, and the
%      old events on the Wood PC give 84 s too. Run this on BOTH machines (old data there, new data here) and compare the CSVs.
%
% WHAT IT DOES (nothing is modified): for every subject_*/Test1|Test2|Test3/events.mat it applies exactly the rule of
%      safe_trial_window.m  (t_end = last END label, t_start = last [Publisher] event_spacebar before t_end; Test3: t_end-180 s)
%      and also lists EVERY spacebar press as "seconds before END", so you can see restarts and stray presses.
%
% USAGE:   claude_wood_check_test_windows                         % default: ~/Desktop/Virtues_Data_synced
%          claude_wood_check_test_windows('/path/to/Virtues_Data') % e.g. the old data on the other machine
% OUTPUT:  ~/Desktop/Virtues_Data/Analysis/claude_wood_sync/claude_wood_test_windows_<foldername>.csv
if nargin < 1, data_root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced'); end
[~, tag] = fileparts(data_root);
out = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis', 'claude_wood_sync');
if ~isfolder(out), mkdir(out); end
rows = {};
S = dir(fullfile(data_root, 'subject_s*'));
for i = 1:numel(S)
    for ph = {'Test1', 'Test2', 'Test3'}
        f = fullfile(data_root, S(i).name, ph{1}, 'events.mat');
        if ~isfile(f), continue, end
        L = load(f, 'EVENTS'); E = L.EVENTS;
        if ~isfield(E, 'data') || ~isfield(E, 'time_rel'), continue, end
        lab = E.data(:); t = E.time_rel(:);
        if numel(lab) ~= numel(t), continue, end
        is_end = contains(lab, 'END') & ~contains(lab, 'START');
        kb = contains(lab, '[Publisher]') & contains(lab, 'event_spacebar');
        if ~any(is_end), continue, end
        te = t(find(is_end, 1, 'last'));
        k = t(kb & t < te);
        if isempty(k), ts = NaN; else, ts = k(end); end
        if strcmp(ph{1}, 'Test3'), ts = max(te - 180, min([k; te])); end
        rows(end+1, :) = {S(i).name, ph{1}, te - ts, numel(k), strjoin(arrayfun(@(x) sprintf('%.1f', te - x), k', 'UniformOutput', false), ' ')}; %#ok<AGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'subject', 'phase', 'window_s', 'n_spacebar_before_end', 'spacebar_s_before_end'});
writetable(T, fullfile(out, ['claude_wood_test_windows_' tag '.csv']));
for ph = {'Test1', 'Test2', 'Test3'}
    for g = {'N', 'H'}
        m = strcmp(T.phase, ph{1}) & endsWith(T.subject, g{1});
        fprintf('%s %s: n=%d  mean window %.1f s  median %.1f s  min %.1f s\n', ph{1}, g{1}, sum(m), mean(T.window_s(m)), median(T.window_s(m)), min(T.window_s(m)));
    end
end
short = T(T.window_s < 20 & ~strcmp(T.phase, 'Test3'), :);
disp('Windows shorter than 20 s (suspicious):'); disp(short);
fprintf('CSV: %s\n', fullfile(out, ['claude_wood_test_windows_' tag '.csv']));
end
