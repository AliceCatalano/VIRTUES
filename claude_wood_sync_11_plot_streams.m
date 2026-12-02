%% claude_wood_sync_11_plot_streams.m
% =========================================================================
% One figure per trial showing ALL data streams on the SAME corrected time
% axis, read from the NEW synchronised files (~/Desktop/Virtues_Data_synced).
% Read-only on the .mat files; writes PNGs into OUT_DIR.
%
% WHICH TRIALS (per subject, edit PICK below)
%   one trial of every phase:    Baseline1, Baseline2, Test1, Test2, Test3,
%                                resting_state
%   one repetition of every training level:  level_L1 ... level_L5 (rep_01;
%                                if rep_01 is missing the first rep found)
%   + the trial of that subject with the LEAST eye data (to show what a
%     near-empty eye stream looks like)
%   Folders ending in _X (bad attempts of a redo) are never used.
%
% WHAT THE PANELS SHOW (rows, top to bottom; x = seconds, time_rel of the
% new file, green line = TRIAL_START, red line = TRIAL_END)
%   1 NIDAQ accelerometers  ai9-ai11 (left tool, warm colours) and
%                           ai12-ai14 (right tool, cool colours), slow
%                           drift/gravity removed (x - 0.1 s moving mean)
%   2 NIDAQ force           F1..F6 (raw, volts after the difference pairs)
%   3 audio mixer           envelope of every channel (|x - 0.1 s mean|,
%                           smoothed over 50 ms). Which channel is which
%                           depends on the session, so no left/right claim
%   4 GSR                   GSR_ohm
%   5 eye                   pupil diameter left/right. Dots = the real
%                           samples, so GAPS are visible. Written under the
%                           panel: samples in START..END, % of 200 Hz,
%                           longest gap
%   Events (rows of the events file) are drawn as dotted lines in all panels.
%   The title carries what the converter flagged (NIDAQ k, unusable NIDAQ,
%   GSR clock fallback).
%
% NOTE the x range is START-8 s .. END+8 s, so you also see the data just
% before and after the trial. Data outside that range exists but is not shown.
% =========================================================================
clear; clc; close all;

NEW_ROOT = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
OUT_DIR  = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis', 'claude_wood_sync', 'stream_plots');
SUBJECTS = {'subject_s08H', 'subject_s15H', 'subject_s26H', 'subject_s31H'};
% (s10H, s11N and the other noisy NIDAQ subjects are in your exclusion list: add them here only if you want to look)
MARGIN_S = 8;          % seconds shown before START and after END
ADD_WORST_EYE = true;  % add the trial with the least eye data per subject

% candidates per wanted trial, in order of preference (the first one that exists is used)
PICK = { ...
    {'Baseline1/Level1', 'Baseline1/Level2', 'Baseline1/Level3'}, ...
    {'Baseline2/Level1', 'Baseline2/Level2', 'Baseline2/Level3'}, ...
    {'Test1'}, {'Test2'}, {'Test3'}, ...
    {'resting_state/*'}, ...
    {'level_L1/rep_01', 'level_L1/rep_02', 'level_L1/*'}, ...
    {'level_L2/rep_01', 'level_L2/rep_02', 'level_L2/*'}, ...
    {'level_L3/rep_01', 'level_L3/rep_02', 'level_L3/*'}, ...
    {'level_L4/rep_01', 'level_L4/rep_02', 'level_L4/*'}, ...
    {'level_L5/rep_01', 'level_L5/rep_02', 'level_L5/*'}};

if ~exist(OUT_DIR, 'dir'), mkdir(OUT_DIR); end
summary = {};

for si = 1:numel(SUBJECTS)
    sub = SUBJECTS{si};
    f = dir(fullfile(NEW_ROOT, sub, '**', 'sync_info.mat'));
    rels = cell(numel(f), 1);
    for j = 1:numel(f)
        rels{j} = strrep(strrep(f(j).folder, [fullfile(NEW_ROOT, sub) filesep], ''), filesep, '/');
    end
    rels = rels(~endsWith(rels, '_X'));                       % never the bad attempts
    fprintf('\n%s: %d trials\n', sub, numel(rels));

    chosen = {};
    for p = 1:numel(PICK)
        for c = 1:numel(PICK{p})
            hit = rels(match_glob(rels, PICK{p}{c}));
            if ~isempty(hit), hit = sort(hit); chosen{end+1} = hit{1}; break; end %#ok<AGROW>
        end
    end
    if ADD_WORST_EYE
        fr = nan(numel(rels), 1);
        for j = 1:numel(rels)
            S = load(fullfile(NEW_ROOT, sub, rels{j}, 'sync_info.mat'));
            if isfield(S.SYNC, 'eye_fraction_present'), fr(j) = S.SYNC.eye_fraction_present;
            else, fr(j) = 0; end                                % no eye data at all
        end
        [~, jw] = min(fr);
        chosen{end+1} = rels{jw};
        fprintf('  trial with the least eye data: %s (%.1f %%)\n', rels{jw}, 100 * fr(jw));
    end
    chosen = unique(chosen, 'stable');

    for j = 1:numel(chosen)
        rel = chosen{j};
        try
            row = plot_trial(fullfile(NEW_ROOT, sub, rel), sub, rel, MARGIN_S, fullfile(OUT_DIR, sub));
            summary(end+1, :) = row; %#ok<SAGROW>
        catch ME
            fprintf('  %-28s ERROR: %s\n', rel, ME.message);
        end
    end
end

if ~isempty(summary)
    T = cell2table(summary, 'VariableNames', {'subject', 'trial', 'eye_samples_in_trial', 'eye_pct_of_200Hz', ...
        'eye_longest_gap_s', 'nidaq_k', 'nidaq_k_verified', 'flags'});
    disp(T);
    writetable(T, fullfile(OUT_DIR, 'claude_wood_stream_plots_summary.csv'));
end
fprintf('\nFigures are in %s\n', OUT_DIR);

%% ------------------------------------------------------------------------
function row = plot_trial(folder, sub, rel, margin, out_dir)
    X = load_all(folder);
    G = X.GLOBAL;  ts = G.t_trial_start;  te = G.t_trial_end;
    if isnan(te), te = ts + 30; end
    xl = [ts - margin, te + margin];

    fig = figure('Color', 'w', 'Position', [30 30 1500 1000], 'Visible', 'off');
    tl = tiledlayout(5, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    ax = gobjects(5, 1);
    flags = {};

    % --- 1 accelerometers ---
    ax(1) = nexttile; hold on; grid on;
    if isfield(X, 'ACCEL')
        A = X.ACCEL;  [t, Y] = cut_window(A.time_rel, A.data, xl);
        Y = Y - movmean(Y, 300, 1, 'omitnan');
        cols = [0.85 0.2 0.1; 0.95 0.5 0.1; 0.8 0.7 0.1; 0.1 0.3 0.8; 0.1 0.6 0.8; 0.3 0.4 0.6];
        [td, Yd] = decimate_for_plot(t, Y);
        for c = 1:size(Yd, 2), plot(td, Yd(:, c), 'Color', [cols(c, :) 0.8], 'LineWidth', 0.5); end
        legend(A.channel_names, 'Location', 'northeastoutside', 'Box', 'off');
        flags = add_flags(flags, A);
        if isfield(A, 'usable') && ~A.usable, flags{end+1} = 'in your accel exclusion list'; end
    else
        text(0.5, 0.5, 'no accel.mat', 'Units', 'normalized', 'HorizontalAlignment', 'center');
    end
    ylabel('accel (V, hp)');

    % --- 2 force ---
    ax(2) = nexttile; hold on; grid on;
    if isfield(X, 'FORCE')
        Fo = X.FORCE;  [t, Y] = cut_window(Fo.time_rel, Fo.data, xl);
        [td, Yd] = decimate_for_plot(t, Y);
        plot(td, Yd, 'LineWidth', 0.5);
        legend(Fo.channel_names, 'Location', 'northeastoutside', 'Box', 'off');
    else
        text(0.5, 0.5, 'no force.mat', 'Units', 'normalized', 'HorizontalAlignment', 'center');
    end
    ylabel('force (V)');

    % --- 3 audio mixer ---
    ax(3) = nexttile; hold on; grid on;
    if isfield(X, 'AUDIO')
        Au = X.AUDIO;  [t, Y] = cut_window(Au.time_rel, Au.data, xl);
        Y = double(Y);  Y(isnan(Y)) = 0;
        E = movmean(abs(Y - movmean(Y, 300, 1)), 150, 1);
        [td, Ed] = decimate_for_plot(t, E);
        plot(td, Ed, 'LineWidth', 0.6);
        legend(Au.channel_names, 'Location', 'northeastoutside', 'Box', 'off');
        flags = add_flags(flags, Au);
    else
        text(0.5, 0.5, 'no audio.mat', 'Units', 'normalized', 'HorizontalAlignment', 'center');
    end
    ylabel('mixer envelope');

    % --- 4 GSR ---
    ax(4) = nexttile; hold on; grid on;
    if isfield(X, 'GSR')
        Gs = X.GSR;  m = Gs.time_rel >= xl(1) & Gs.time_rel <= xl(2);
        plot(Gs.time_rel(m), Gs.GSR_ohm(m), '.-', 'Color', [0.1 0.5 0.2], 'MarkerSize', 4);
        flags = add_flags(flags, Gs);
        if ~any(m), text(0.5, 0.5, 'no GSR samples in this range', 'Units', 'normalized', 'HorizontalAlignment', 'center'); end
    else
        text(0.5, 0.5, 'no gsr.mat', 'Units', 'normalized', 'HorizontalAlignment', 'center');
    end
    ylabel('GSR (Ohm)');

    % --- 5 eye ---
    ax(5) = nexttile; hold on; grid on;
    n_in = 0;  pct = 0;  longest = NaN;
    if isfield(X, 'EYE')
        E = X.EYE;
        jl = find(strcmp(E.channel_names, 'pupil_diameter_left'), 1);
        jr = find(strcmp(E.channel_names, 'pupil_diameter_right'), 1);
        m = E.time_rel >= xl(1) & E.time_rel <= xl(2);
        if jl, plot(E.time_rel(m), E.data(m, jl), '.', 'Color', [0.8 0.3 0.1], 'MarkerSize', 3); end
        if jr, plot(E.time_rel(m), E.data(m, jr), '.', 'Color', [0.1 0.4 0.8], 'MarkerSize', 3); end
        legend({'pupil left', 'pupil right'}, 'Location', 'northeastoutside', 'Box', 'off');
        inside = E.time_rel >= ts & E.time_rel <= te;
        n_in = sum(inside);  pct = 100 * n_in / max(1, (te - ts) * 200);
        tt = [ts; E.time_rel(inside); te];
        longest = max(diff(tt));
        flags = add_flags(flags, E);
        if ~any(m), text(0.5, 0.5, 'NO EYE SAMPLES in this range', 'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontSize', 14, 'Color', [0.8 0 0]); end
    else
        text(0.5, 0.5, 'no eye.mat', 'Units', 'normalized', 'HorizontalAlignment', 'center', 'FontSize', 14, 'Color', [0.8 0 0]);
    end
    ylabel('pupil (mm)');
    xlabel(sprintf('time_{rel} (s)     eye: %d samples inside START..END = %.1f %% of 200 Hz, longest gap %.2f s', n_in, pct, longest));

    for a = 1:5
        xlim(ax(a), xl);
        xline(ax(a), ts, 'g-', 'LineWidth', 1.5);  xline(ax(a), te, 'r-', 'LineWidth', 1.5);
        if isfield(X, 'EVENTS')
            for e = X.EVENTS.time_rel(:)', xline(ax(a), e, 'k:'); end
        end
    end
    linkaxes(ax, 'x');

    S = X.SYNC;
    k = NaN; kv = NaN;
    if isfield(S, 'nidaq_k'), k = S.nidaq_k; kv = S.nidaq_k_verified; end
    if isfield(S, 'redo_note'), redo = char(S.redo_note); else, redo = ''; end
    title(tl, sprintf('%s / %s     NIDAQ backlog k=%g (verified %g)     %s', strrep(sub, '_', '\_'), strrep(rel, '_', '\_'), k, kv, strrep(redo, '_', '\_')), 'FontWeight', 'bold');

    if ~exist(out_dir, 'dir'), mkdir(out_dir); end
    fn = fullfile(out_dir, [strrep(rel, '/', '_') '.png']);
    try
        exportgraphics(fig, fn, 'Resolution', 110);
    catch
        print(fig, fn, '-dpng', '-r110');
    end
    close(fig);
    fprintf('  %-28s eye %6d samples (%5.1f %%)   k=%g   -> %s\n', rel, n_in, pct, k, fn);
    row = {sub, rel, n_in, pct, longest, k, kv, strjoin(unique(string(flags(~cellfun(@isempty, flags)))), ' | ')};
end

function [t, Y] = cut_window(t, Y, xl)
    m = t >= xl(1) & t <= xl(2);
    t = t(m);  Y = double(Y(m, :));
end

function flags = add_flags(flags, S)
% append the converter flags of one stream struct (if any) as a row cell
    if isfield(S, 'sync_flags') && ~isempty(S.sync_flags)
        f = cellstr(S.sync_flags);
        flags = [flags, reshape(f, 1, [])];
    end
end

function [td, Yd] = decimate_for_plot(t, Y)
% keep the plot light: at most ~40000 points per channel
    d = max(1, floor(numel(t) / 40000));
    td = t(1:d:end);  Yd = Y(1:d:end, :);
end

function ok = match_glob(rels, pattern)
% pattern with an optional * as the last path part, e.g. 'level_L3/*' or 'Test1'
    if endsWith(pattern, '/*')
        ok = startsWith(rels, pattern(1:end-1));
    else
        ok = strcmp(rels, pattern);
    end
end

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
