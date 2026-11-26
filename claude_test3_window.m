function [t_start, t_end] = claude_test3_window(ev_path)
% Window of the Test3 phase: the 180 s before the end event (the same idea as the resting-state block).
% The keyboard press is not trusted as the start (extra presses, late presses).
% If the recording cannot support 180 s (task closed early, e.g. s08H), the start is the first keypress
% (or TEST_START if there is none), so the window is shorter than 180 s.
LEN = 180;
[~, t_end] = safe_trial_window(ev_path);
t_start = NaN;
if isnan(t_end), return, end

L      = load(ev_path, 'EVENTS');
labels = L.EVENTS.data;
t      = L.EVENTS.time_rel;  if iscell(t), t = str2double(t); end

keys = t(contains(labels, 'event_spacebar') & t < t_end);
if ~isempty(keys), t_first = min(keys);
else,              t_first = min(t(contains(labels, 'START')));
end
t_start = max(t_end - LEN, t_first);
end
