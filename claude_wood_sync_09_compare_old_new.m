%% claude_wood_sync_09_compare_old_new.m
% =========================================================================
% Compare the OLD .mat files (convert2mat.m, ~/Desktop/Virtues_Data) with
% the NEW ones (claude_wood_convert2mat_synced.m, ~/Desktop/Virtues_Data_synced)
% for ONE trial.  Read-only on both folders.
%
% PRINTS per stream
%   samples old / new        (eye can be fewer: duplicate rows removed)
%   shift of time_unix       new - old for the same samples (s). This is the
%                            correction that was applied. For eye, samples
%                            are matched by the phone timestamp.
%   shift of time_rel        includes the change of t0 (old t0 could be set
%                            by uncorrected eye/event times)
%   flags                    what the new converter could not verify
% PLOTS
%   the same 6 s around the START event, old vs new: NIDAQ vibration
%   envelope, audio envelope, GSR, pupil, with START/END lines. In the new
%   files everything should line up on the same clock.
%
% Note: data VALUES are identical in old and new files (no filtering, no
% resampling); only time axes, the eye duplicate removal and the GSR
% start-up rows differ.
% =========================================================================
clear; clc; close all;

REL     = 'subject_s20N/Test3';      % trial to compare (path below the subject root)
OLD_ROOT = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data');
NEW_ROOT = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
WIN_S    = [-2 4];                   % plot window around START (s)

old = load_all(fullfile(OLD_ROOT, REL));
new = load_all(fullfile(NEW_ROOT, REL));
if isfield(new, 'SYNC'), S = new.SYNC; else, S = struct(); end

fprintf('%s\n', REL);
fprintf('t0_unix   old %.4f   new %.4f   (new - old = %+.4f s)\n', old.GLOBAL.t0_unix, new.GLOBAL.t0_unix, new.GLOBAL.t0_unix - old.GLOBAL.t0_unix);
fprintf('trial START time_rel  old %.3f  new %.3f s\n', old.GLOBAL.t_trial_start, new.GLOBAL.t_trial_start);
fprintf('trial END   time_rel  old %.3f  new %.3f s\n\n', old.GLOBAL.t_trial_end, new.GLOBAL.t_trial_end);

fprintf('%-7s %10s %10s %16s %16s  %s\n', 'stream', 'n old', 'n new', 'unix shift (s)', 'rel shift (s)', 'correction applied / flags');
for st = {'ACCEL','FORCE','AUDIO','GSR','EYE','EVENTS'}
    s = st{1};
    if ~isfield(old, s) || ~isfield(new, s), fprintf('%-7s missing in old or new\n', s); continue; end
    o = old.(s);  n = new.(s);
    [du, dr] = shifts(s, o, n);
    flags = '';
    if isfield(n, 'sync_flags') && ~isempty(n.sync_flags), flags = [' | FLAGS: ' strjoin(n.sync_flags, '; ')]; end
    corr = '';
    if isfield(n, 'time_correction'), corr = n.time_correction; end
    fprintf('%-7s %10d %10d %16s %16s  %s%s\n', s, numel(o.time_unix), numel(n.time_unix), du, dr, corr, flags);
end
if isfield(S, 'eye_fraction_present')
    fprintf('\neye samples present: %.0f %% of 200 Hz\n', 100*S.eye_fraction_present);
end
for f = {'nidaq_lost_inside_s','audio_lost_inside_s','eye_lost_inside_s'}
    if isfield(S, f{1}), fprintf('%-22s %.2f s missing inside START..END\n', f{1}, S.(f{1})); end
end

%% plots: same window around START, old vs new ----------------------------
figure('Name', ['claude_wood 09: ' REL], 'Color', 'w', 'Position', [50 50 1300 800]);
lab = {'OLD (convert2mat.m)', 'NEW (claude\_wood\_convert2mat\_synced.m)'};
D = {old, new};
for c = 1:2
    X = D{c};  ts = X.GLOBAL.t_trial_start;  te = X.GLOBAL.t_trial_end;
    rows = {};
    if isfield(X, 'ACCEL'), rows{end+1} = {'NIDAQ |accel| (hp)', X.ACCEL.time_rel, hp_env(X.ACCEL.data)}; end
    if isfield(X, 'AUDIO'), rows{end+1} = {'audio |x| (hp)', X.AUDIO.time_rel, hp_env(X.AUDIO.data)}; end
    if isfield(X, 'GSR'),   rows{end+1} = {'GSR (Ohm)', X.GSR.time_rel, X.GSR.GSR_ohm}; end
    if isfield(X, 'EYE')
        j = find(strcmp(X.EYE.channel_names, 'pupil_diameter_left'), 1);
        if ~isempty(j), rows{end+1} = {'pupil left', X.EYE.time_rel, X.EYE.data(:, j)}; end
    end
    for r = 1:numel(rows)
        ax(r, c) = subplot(numel(rows), 2, 2*(r-1) + c); %#ok<SAGROW>
        t = rows{r}{2};  y = rows{r}{3};
        m = t > ts + WIN_S(1) & t < ts + WIN_S(2);
        plot(t(m) - ts, y(m), '.-', 'MarkerSize', 3); hold on; grid on;
        xline(0, 'g-', 'START');
        if isfield(X, 'EVENTS')
            ev = X.EVENTS.time_rel - ts;  ev = ev(ev > WIN_S(1) & ev < WIN_S(2));
            for e = ev', xline(e, 'm:'); end
        end
        ylabel(rows{r}{1});
        if r == 1, title(lab{c}); end
    end
    xlabel(ax(numel(rows), c), 'time from START event of that file (s)');
end
linkaxes(ax(:), 'x');

%% ------------------------------------------------------------------------
function X = load_all(folder)
    X = struct();
    names = {'accel','force','audio','gsr','eye','events','global_tvec','sync_info'};
    for i = 1:numel(names)
        f = fullfile(folder, [names{i} '.mat']);
        if isfile(f)
            L = load(f);  fn = fieldnames(L);  X.(fn{1}) = L.(fn{1});
        end
    end
    if ~isfield(X, 'GLOBAL'), error('No global_tvec.mat in %s', folder); end
end

function [du, dr] = shifts(s, o, n)
% median shift of the same samples between old and new
    if strcmp(s, 'EYE') && isfield(n, 'time_unix_phone')
        [~, io, in] = intersect(o.time_unix, n.time_unix_phone);     % old eye time = phone time
    elseif strcmp(s, 'GSR') && isfield(o, 'timestamp_shimmer') && isfield(n, 'timestamp_shimmer')
        [~, io, in] = intersect(o.timestamp_shimmer, n.timestamp_shimmer);
    elseif numel(o.time_unix) == numel(n.time_unix)
        io = (1:numel(o.time_unix))';  in = io;
    else
        du = 'n differs';  dr = '';  return;
    end
    a = n.time_unix(in) - o.time_unix(io);  b = n.time_rel(in) - o.time_rel(io);
    du = range_str(a);  dr = range_str(b);
end

function s = range_str(x)
    if isempty(x), s = 'no match'; return; end
    if max(x) - min(x) < 1e-3, s = sprintf('%+.4f', median(x));
    else, s = sprintf('%+.3f..%+.3f', min(x), max(x)); end
end

function e = hp_env(X)
% crude vibration envelope for display: remove slow part, rectify, sum channels
    X = double(X);  X(isnan(X)) = 0;
    e = sum(abs(X - movmean(X, 15)), 2);
    e = movmean(e, 15);
end
