%% claude_vibration_by_hand.m
% Vibration of the left and the right tool (patient-side accelerometers), as frequency content and energy. Display only.
%   Left hand = accelerometer channels 1-3, right hand = channels 4-6 (same split as Perf_extract_force_vibration_features.m).
%   Per hand the three axes are SUMMED with their sign (x+y+z), as the collision detector does. No magnitude, no band-pass, no filtering.
%   Only the mean of each axis in the trial window is removed (gravity offset). Trials whose TSSV is excluded in
%   force_vibration_features_clean.mat are left out, and so is any trial with a missing sample in its window.
%
% Figures (Claude_outputs/vibration_by_hand/):
%   spectrogram_<subject>_<trial>.png  one trial, left over right, collisions as white lines
%   psd_by_hand.png                    mean spectrum per hand, per phase, NHF and HF (mean of subjects)
%   power_by_hand.png                  energy in 80-1000 Hz per hand across the experiment, one thin line per subject, thick = mean
%   left_share.png                     left / (left + right) energy per subject across the experiment
% The per-trial spectra are kept in vibration_psd.mat (set REDO = true to recompute).

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'vibration_by_hand');
if ~isfolder(out), mkdir(out); end

REDO     = false;
BAND     = [80 1000];                      % Hz, the band TSSV uses
FMAX     = 1000;                           % Hz, upper end of the displays
EXAMPLES = {'subject_s14N', 'level_L4', 'rep_05';     % subject, folder, repetition ('main' = Test folders)
            'subject_s13H', 'level_L4', 'rep_05';
            'subject_s14N', 'Test3',    'main';
            'subject_s13H', 'Test3',    'main'};
CN = [64 96 179]/255;  CH = [139 82 168]/255;  col = {CN, CH};  gname = {'NHF', 'HF'};
cname = {'Base1', 'L1', 'L2', 'L3', 'L4', 'L5', 'Base2', 'Test1', 'Test2', 'Test3'};
subjects = cfg.all_subjects(:);   nS = numel(subjects);   hf = endsWith(subjects, 'H');

%% 1. Spectrograms of single trials
for e = 1:size(EXAMPLES, 1)
    if strcmp(EXAMPLES{e, 3}, 'main'), d = fullfile(cfg.data_root, EXAMPLES{e, 1}, EXAMPLES{e, 2});
    else, d = fullfile(cfg.data_root, EXAMPLES{e, 1}, EXAMPLES{e, 2}, EXAMPLES{e, 3}); end
    w = load_vibration(cfg, d);
    if isempty(w), fprintf('no usable vibration in %s\n', d); continue, end
    side = {w.xL, w.xR};   sname = {'Left hand (channels 1-3)', 'Right hand (channels 4-6)'};
    P = cell(1, 2);
    for k = 1:2
        [~, f, t, p] = spectrogram(side{k}, hamming(256), 192, 512, w.fs);
        P{k} = 10 * log10(p(f <= FMAX, :));   fp = f(f <= FMAX);   tp = t;
    end
    clim = [prctile([P{1}(:); P{2}(:)], 5), prctile([P{1}(:); P{2}(:)], 99.5)];   % same colour scale for both hands
    fig = figure('Color', 'w', 'Position', [40 40 1300 800], 'Visible', 'off');
    for k = 1:2
        ax = axes(fig, 'Position', [0.07, 0.55 - (k-1) * 0.42, 0.82, 0.33]);
        imagesc(ax, tp, fp, P{k}, clim);   axis(ax, 'xy');   hold(ax, 'on');
        for c = w.coll', plot(ax, c * [1 1], [0 FMAX], '-', 'Color', [1 1 1 0.8], 'LineWidth', 0.8); end
        plot(ax, [0 w.dur], BAND(1) * [1 1], ':', 'Color', [1 1 1 0.7]);
        colormap(ax, turbo);   cb = colorbar(ax);   ylabel(cb, 'Power (dB re 1 (m/s^2)^2/Hz)');
        ylabel(ax, 'Frequency (Hz)');   title(ax, sname{k}, 'FontSize', 11);   set(ax, 'TickDir', 'out', 'FontSize', 10);
        if k == 2, xlabel(ax, 'Time since trial start (s)'); end
    end
    ttl = sprintf('%s, %s %s: %d collisions', strrep(EXAMPLES{e, 1}, '_', ' '), strrep(EXAMPLES{e, 2}, '_', ' '), EXAMPLES{e, 3}, numel(w.coll));
    annotation(fig, 'textbox', [0 .94 1 .05], 'String', ttl, 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 13);
    annotation(fig, 'textbox', [0 0 1 .03], 'String', 'Signed sum x+y+z per hand, 85 ms windows. White vertical = collision, dotted = 80 Hz (lower end of the TSSV band).', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
    print(fig, fullfile(out, sprintf('spectrogram_%s_%s_%s.png', strrep(EXAMPLES{e, 1}, 'subject_', ''), EXAMPLES{e, 2}, EXAMPLES{e, 3})), '-dpng', '-r170');   close(fig);
end

%% 2. Spectrum of every usable trial (once)
psd_file = fullfile(out, 'vibration_psd.mat');
if isfile(psd_file) && ~REDO
    load(psd_file, 'R', 'f');
else
    Q = load(fullfile(cfg.output_root, 'force_vibration_features_clean.mat'), 'T');   Q = Q.T;
    ok_key = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    for i = 1:height(Q), ok_key(sprintf('%s|%s|%s', Q.subject{i}, Q.phase{i}, Q.acquisition{i})) = isfinite(Q.tssv(i)); end
    R = struct('s', {}, 'cond', {}, 'PL', {}, 'PR', {}, 'bandL', {}, 'bandR', {});   f = [];
    n_skip = 0;
    for s = 1:nS
        trials = claude_trial_list(cfg, subjects{s});
        for k = 1:numel(trials)
            tr = trials(k);
            switch tr.phase
                case 'Training',  key = sprintf('%s|level_L%d|rep_%02d', subjects{s}, tr.level, tr.rep);  cond = 2 + (tr.level - 1) * 0 + tr.level - 1;
                case 'Baseline1', key = sprintf('%s|Baseline1|Level%d', subjects{s}, tr.level);          cond = 1;
                case 'Baseline2', key = sprintf('%s|Baseline2|Level%d', subjects{s}, tr.level);          cond = 7;
                otherwise,        key = sprintf('%s|%s|main', subjects{s}, tr.phase);                    cond = 7 + str2double(tr.phase(end));
            end
            if ~isKey(ok_key, key) || ~ok_key(key), n_skip = n_skip + 1; continue, end
            w = load_vibration(cfg, tr.dir);
            if isempty(w), n_skip = n_skip + 1; continue, end
            [pl, f] = pwelch(w.xL, hamming(w.fs), round(w.fs / 2), w.fs, w.fs);   % 1 s windows = 1 Hz resolution
            pr      = pwelch(w.xR, hamming(w.fs), round(w.fs / 2), w.fs, w.fs);
            keep = f <= FMAX;   inband = f >= BAND(1) & f <= BAND(2);
            R(end+1) = struct('s', s, 'cond', cond, 'PL', pl(keep), 'PR', pr(keep), ...
                              'bandL', trapz(f(inband), pl(inband)), 'bandR', trapz(f(inband), pr(inband))); %#ok<AGROW>
        end
        if mod(s, 5) == 0, fprintf('%d/%d subjects\n', s, nS); end
    end
    f = f(f <= FMAX);
    save(psd_file, 'R', 'f');
    fprintf('%d trials used, %d left out (excluded in the clean table, or a missing sample)\n', numel(R), n_skip);
end
sidx = [R.s]';   cidx = [R.cond]';   bL = [R.bandL]';   bR = [R.bandR]';
PL = cat(2, R.PL)';   PR = cat(2, R.PR)';                  % trials x frequencies

%% 3. Subject-level values (every subject counts once per condition)
sub_mean = @(v) accumarray([sidx cidx], v, [nS 10], @(x) mean(x, 'omitnan'), NaN);
logL = sub_mean(log10(bL));    logR = sub_mean(log10(bR));
share = sub_mean(bL ./ (bL + bR));
n_trials = accumarray(cidx, 1, [10 1]);

%% 4. Spectrum per hand, per phase
grp_of = [1 2 2 2 2 2 3 4 5 6];                            % Base1 | Training | Base2 | Test1 | Test2 | Test3
gnm = {'Baseline 1', 'Training (all levels)', 'Baseline 2', 'Test 1', 'Test 2', 'Test 3'};
fig = figure('Color', 'w', 'Position', [40 40 1500 850], 'Visible', 'off');   axs = gobjects(1, 6);
for p = 1:6
    axs(p) = axes(fig, 'Position', [0.06 + mod(p-1, 3) * 0.32, 0.54 - floor((p-1) / 3) * 0.44, 0.26, 0.32]);   hold(axs(p), 'on');
    ttl = gnm{p};
    for g = 1:2
        for h = 1:2
            D = {PL, PR};   Pm = nan(0, numel(f));
            for s = find(hf == (g == 2))'
                rows = sidx == s & ismember(grp_of(cidx), p);
                if any(rows), Pm(end+1, :) = mean(10 * log10(D{h}(rows, :)), 1); end %#ok<AGROW>
            end
            if isempty(Pm), continue, end
            plot(axs(p), f, mean(Pm, 1), ifelse_style(h), 'Color', col{g} * (1 - 0.35 * (h == 1)), 'LineWidth', 1.8);
            if h == 1, ttl = sprintf('%s\n%s: %d subjects', ttl, gname{g}, size(Pm, 1)); end
        end
    end
    yl = ylim(axs(p));   plot(axs(p), BAND(1) * [1 1], yl, ':', 'Color', [.5 .5 .5]);
    title(axs(p), ttl, 'FontSize', 10);   set(axs(p), 'TickDir', 'out', 'Box', 'off', 'FontSize', 9);   grid(axs(p), 'on');
    xlabel(axs(p), 'Frequency (Hz)');   ylabel(axs(p), 'Power (dB)');   xlim(axs(p), [0 FMAX]);
end
linkaxes(axs, 'y');
annotation(fig, 'textbox', [0 .95 1 .04], 'String', 'Vibration spectrum per hand (mean of subjects, mean of dB)', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14);
annotation(fig, 'textbox', [0 0 1 .03], 'String', 'Solid dark = left hand, dashed = right hand. Blue = NHF, purple = HF. Dotted = 80 Hz.', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
print(fig, fullfile(out, 'psd_by_hand.png'), '-dpng', '-r170');   close(fig);

%% 5. Energy per hand across the experiment
fig = figure('Color', 'w', 'Position', [40 40 1500 850], 'Visible', 'off');   axs = gobjects(2, 2);
ylall = [min([logL(:); logR(:)]) max([logL(:); logR(:)])];   ylall = ylall + 0.05 * diff(ylall) * [-1 1];
for h = 1:2
    V = {logL, logR};   hn = {'Left hand', 'Right hand'};
    for g = 1:2
        axs(h, g) = axes(fig, 'Position', [0.07 + (g-1) * 0.48, 0.54 - (h-1) * 0.42, 0.40, 0.33]);   hold(axs(h, g), 'on');
        M = V{h}(hf == (g == 2), :);
        plot(axs(h, g), 1:10, M', '-', 'Color', [col{g} 0.25], 'LineWidth', 0.7);
        plot(axs(h, g), 1:10, mean(M, 1, 'omitnan'), '-o', 'Color', col{g} * 0.55, 'LineWidth', 3, 'MarkerFaceColor', col{g} * 0.55, 'MarkerSize', 5);
        set(axs(h, g), 'XTick', 1:10, 'XTickLabel', cname, 'TickDir', 'out', 'Box', 'off', 'FontSize', 9);   grid(axs(h, g), 'on');
        ylim(axs(h, g), ylall);   xlim(axs(h, g), [0.5 10.5]);   ylabel(axs(h, g), 'log10 power 80-1000 Hz');
        title(axs(h, g), sprintf('%s, %s: %d subjects', hn{h}, gname{g}, sum(any(isfinite(M), 2))), 'FontSize', 10);
    end
end
annotation(fig, 'textbox', [0 .95 1 .04], 'String', 'Vibration energy (80-1000 Hz) per hand', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14);
annotation(fig, 'textbox', [0 0 1 .03], 'String', sprintf('Thin = one subject, thick = mean of subjects. %d trials in total.', sum(n_trials)), 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
print(fig, fullfile(out, 'power_by_hand.png'), '-dpng', '-r170');   close(fig);

%% 6. Which hand does the work? left / (left + right)
fig = figure('Color', 'w', 'Position', [40 40 1500 520], 'Visible', 'off');
for g = 1:2
    ax = axes(fig, 'Position', [0.07 + (g-1) * 0.48, 0.20, 0.40, 0.62]);   hold(ax, 'on');
    M = share(hf == (g == 2), :);
    plot(ax, [0.5 10.5], [0.5 0.5], '-', 'Color', [.6 .6 .6]);
    plot(ax, 1:10, M', '-', 'Color', [col{g} 0.25], 'LineWidth', 0.7);
    plot(ax, 1:10, mean(M, 1, 'omitnan'), '-o', 'Color', col{g} * 0.55, 'LineWidth', 3, 'MarkerFaceColor', col{g} * 0.55, 'MarkerSize', 5);
    set(ax, 'XTick', 1:10, 'XTickLabel', cname, 'TickDir', 'out', 'Box', 'off', 'FontSize', 9);   grid(ax, 'on');
    ylim(ax, [0 1]);   xlim(ax, [0.5 10.5]);   ylabel(ax, 'Left / (left + right) energy');
    title(ax, sprintf('%s: %d subjects', gname{g}, sum(any(isfinite(M), 2))), 'FontSize', 11);
end
annotation(fig, 'textbox', [0 .93 1 .06], 'String', 'Share of the vibration energy (80-1000 Hz) on the left hand', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 14);
annotation(fig, 'textbox', [0 0 1 .04], 'String', '0.5 = both hands equal. Thin = one subject, thick = mean of subjects.', 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 9);
print(fig, fullfile(out, 'left_share.png'), '-dpng', '-r170');   close(fig);
fprintf('Done. Figures in %s\n', out);

%% ---- local functions ----
function w = load_vibration(cfg, d)
% Left (x+y+z of channels 1-3) and right (channels 4-6) signed sums in the trial window, in m/s^2. Empty if anything is missing.
w = [];
if ~isfile(fullfile(d, 'accel.mat')) || ~isfile(fullfile(d, 'events.mat')), return, end
[a, b] = safe_trial_window(fullfile(d, 'events.mat'));
if isnan(a) || isnan(b), return, end
A = load(fullfile(d, 'accel.mat'), 'ACCEL');   A = A.ACCEL;
m = A.time_rel >= a & A.time_rel <= b;
X = A.data(m, :) * cfg.accel_sensitivity_ms2_per_V;
if size(X, 1) < 3 * A.fs_nominal || any(~isfinite(X(:))), return, end
X = X - mean(X, 1);                                        % gravity offset only
w.xL = sum(X(:, 1:3), 2);   w.xR = sum(X(:, 4:6), 2);
w.fs = A.fs_nominal;   w.dur = b - a;   w.coll = [];
if isfile(fullfile(d, 'collision_results.mat'))
    C = load(fullfile(d, 'collision_results.mat'));   c = C.results.collision_rel(:);
    w.coll = c(c >= a & c <= b) - a;
end
end

function s = ifelse_style(h)
if h == 1, s = '-'; else, s = '--'; end
end
