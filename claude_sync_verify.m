%% claude_sync_verify.m
% Checks, for EVERY trial, that the signals share one time axis. Nothing is changed, only measured.
%
% A  Timeline audit (all streams): each stream has to cover the trial window, run forward, have no big hole,
%    and its time_unix - time_rel has to equal the trial's t0_unix.
% B  Physical check (vibration): the same hand movement is recorded twice, by the NIDAQ accelerometers (accel.mat)
%    and by the audio mixer (audio.mat). Both are turned into a 10 ms envelope (mean of real samples, no interpolation)
%    and cross-correlated. Lag = how much later the audio stream sees the same event. PASS if |lag| <= LAG_OK and the
%    correlation is clear.
% C  Collision check: every detected collision (core collision_rel, audio clock) must sit on a peak of the
%    NIDAQ envelope. Offset = time of the NIDAQ peak within +-0.5 s minus the collision time.
%
% LIMIT: eye and skin conductance share no physical event with the vibration, so B and C cannot test them.
% For them only A is possible (same PC clock). See the printed note at the end.
% Writes to <output_root>/Claude_outputs/sync_check/  (sync_audit.mat, figures)

cfg = config();
out = fullfile(cfg.output_root, 'Claude_outputs', 'sync_check');
if ~isfolder(out), mkdir(out); end

BIN      = 0.010;        % s, envelope bin
BAND     = [80 1000];    % Hz
MAXLAG   = 3;            % s, search range of the cross-correlation
LAG_OK   = 0.020;        % s, a trial passes if |lag| is below this
XC_OK    = 0.30;         % and the normalised correlation is above this
GAP_MAX  = 1.0;          % s, largest hole allowed in a stream inside the trial window
T0_TOL   = 0.005;        % s, allowed mismatch of time_unix - time_rel with t0_unix
PEAKWIN  = 0.5;          % s around a collision to look for the NIDAQ peak

rows = {};   COLL = {};
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    trials = claude_trial_list(cfg, subj);
    for k = 1:numel(trials)
        d  = trials(k).dir;
        r  = struct('subject', subj, 'phase', trials(k).phase, 'level', trials(k).level, 'rep', trials(k).rep, 'dir', d);
        r  = fill_defaults(r);
        try
            if ~isfile(fullfile(d, 'events.mat')), r.note = 'no events'; rows{end+1} = r; continue, end %#ok<AGROW>
            [a, b] = safe_trial_window(fullfile(d, 'events.mat'));
            if isnan(a) || isnan(b), r.note = 'no window'; rows{end+1} = r; continue, end %#ok<AGROW>
            r.win_s = b - a;

            %% A. timeline audit of every stream
            S = {'accel.mat', 'ACCEL', 'nidaq'; 'audio.mat', 'AUDIO', 'audio'; 'gsr.mat', 'GSR', 'gsr'; 'eye.mat', 'EYE', 'eye'};
            for q = 1:size(S, 1)
                f = fullfile(d, S{q, 1});
                if ~isfile(f), continue, end
                X = load(f, S{q, 2});   X = X.(S{q, 2});
                t = X.time_rel(:);
                inw = t >= a & t <= b;
                r.([S{q, 3} '_cover'])   = coverage(t, a, b);
                r.([S{q, 3} '_first'])   = min(t);   r.([S{q, 3} '_last']) = max(t);
                r.([S{q, 3} '_maxgap'])  = max([0; diff(t(inw))]);
                r.([S{q, 3} '_backward'])= any(diff(t) < 0);
                if isfield(X, 't0_unix') && isfield(X, 'time_unix') && ~isempty(X.time_unix)
                    r.([S{q, 3} '_t0err']) = median(X.time_unix(:) - X.time_rel(:)) - X.t0_unix;
                end
            end

            % streams stop together when the recorder stops, so the first/last time of a stream minus the NIDAQ one
            % estimates its clock offset (eye: phone clock). A few hundred ms of start/stop jitter is normal.
            r.eye_last_vs_nidaq = r.eye_last - r.nidaq_last;   r.eye_first_vs_nidaq = r.eye_first - r.nidaq_first;
            r.gsr_last_vs_nidaq = r.gsr_last - r.nidaq_last;

            %% B. vibration, NIDAQ vs audio mixer
            if isfile(fullfile(d, 'accel.mat')) && isfile(fullfile(d, 'audio.mat'))
                A  = load(fullfile(d, 'accel.mat'), 'ACCEL');   A = A.ACCEL;
                U  = load(fullfile(d, 'audio.mat'), 'AUDIO');   U = U.AUDIO;
                fsA = A.fs_nominal;   fsU = U.fs_estimated;
                r.fs_nidaq = fsA;   r.fs_audio = fsU;
                if fsA/2 > BAND(2) && fsU/2 > BAND(2) && fsU < 5000
                    edges = (a - 1):BIN:(b + 1);                          % one common grid for both
                    en = envelope(A.time_rel(:), double(A.data(:, 1:6)), fsA, BAND, edges, 1:3, 4:6);
                    cu = audio_cols(U);
                    eu = envelope(U.time_rel(:), double(U.data), fsU, BAND, edges, cu{1}, cu{2});
                    ok = isfinite(en) & isfinite(eu);
                    if sum(ok) > 500
                        en(~ok) = 0;  eu(~ok) = 0;                         % empty bins carry no information for the correlation
                        [xc, lg] = xcorr(en - mean(en), eu - mean(eu), round(MAXLAG / BIN), 'normalized');
                        [m, i]   = max(xc);
                        r.lag_s = lg(i) * BIN;   r.xc = m;
                        % collisions on the NIDAQ envelope
                        if isfile(fullfile(d, 'collision_results.mat'))
                            C  = load(fullfile(d, 'collision_results.mat'));
                            tc = C.results.collision_rel(:);   tc = tc(tc >= a & tc <= b);
                            tau = edges(1:end-1) + BIN/2;
                            off = nan(size(tc));
                            for c = 1:numel(tc)
                                w = abs(tau - tc(c)) <= PEAKWIN & isfinite(en');
                                if any(w), [~, j] = max(en(:) .* w(:)); off(c) = tau(j) - tc(c); end
                            end
                            r.n_coll = numel(tc);   r.coll_off_med = median(off, 'omitnan');
                            COLL{end+1} = [repmat(numel(rows) + 1, numel(off), 1), off]; %#ok<AGROW>
                        end
                    else
                        r.note = 'too few bins';
                    end
                else
                    r.note = 'sampling rate not usable';
                end
            end

            %% verdicts
            r.vib_pass = isfinite(r.lag_s) && abs(r.lag_s) <= LAG_OK && r.xc >= XC_OK;
            tl_bad = false;
            for q = 1:size(S, 1)
                n = S{q, 3};
                tl_bad = tl_bad | (isfinite(r.([n '_cover'])) && r.([n '_cover']) < 0.98) | r.([n '_maxgap']) > GAP_MAX ...
                               | r.([n '_backward']) | abs(r.([n '_t0err'])) > T0_TOL;
            end
            r.timeline_pass = ~tl_bad;
        catch ME
            r.note = ['error: ' ME.message(1:min(50, end))];
        end
        rows{end+1} = r; %#ok<AGROW>
    end
    fprintf('%s checked\n', subj);
end
T = struct2table([rows{:}]');
save(fullfile(out, 'sync_audit.mat'), 'T', 'COLL', 'LAG_OK', 'XC_OK');

%% Summary printed to the command window
has = isfinite(T.lag_s);
fprintf('\n=== SYNC AUDIT: %d trials ===\n', height(T));
fprintf('Vibration check possible in %d trials.  PASS %d, FAIL %d (|lag| > %.0f ms or correlation < %.2f)\n', ...
    sum(has), sum(T.vib_pass), sum(has & ~T.vib_pass), LAG_OK * 1000, XC_OK);
fprintf('Lag audio-NIDAQ over passing trials: median %.0f ms, 95%% of trials within %.0f ms\n', ...
    1000 * median(T.lag_s(T.vib_pass)), 1000 * prctile(abs(T.lag_s(T.vib_pass)), 95));
fprintf('Timeline audit (coverage, holes, direction, t0): PASS %d, FAIL %d\n', sum(T.timeline_pass), sum(~T.timeline_pass));
bad = T(has & ~T.vib_pass, {'subject', 'phase', 'level', 'rep', 'lag_s', 'xc'});
if ~isempty(bad), fprintf('\nTrials where the vibration check fails:\n'); disp(bad); end
fprintf(['\nNOT TESTABLE with these data: eye and skin conductance against the vibration.\n' ...
         'They are tied to the others only through the PC clock (time_unix - t0_unix, checked above).\n' ...
         'A 100%% proof needs one common physical marker (e.g. a light flash or a tap recorded by the eye camera,\n' ...
         'the accelerometers and a GSR artefact) at the start of each recording.\n']);

%% Figures
CN = [64 96 179]/255;  CH = [139 82 168]/255;
fig = figure('Color', 'w', 'Position', [40 40 1300 800], 'Visible', 'off');
subplot(2, 2, 1);  histogram(1000 * T.lag_s(has), 60, 'FaceColor', CN);  xline([-1 1] * LAG_OK * 1000, 'r--');
xlabel('Lag audio vs NIDAQ (ms)');  ylabel('Trials');  title(sprintf('Vibration lag, %d trials', sum(has)));  box off
subplot(2, 2, 2);  plot(1000 * T.lag_s(has), T.xc(has), '.', 'Color', CN);  yline(XC_OK, 'r--');  xline([-1 1] * LAG_OK * 1000, 'r--');
xlabel('Lag (ms)');  ylabel('Correlation');  title('Is the lag believable? (high correlation = yes)');  box off
subplot(2, 2, 3);  allc = vertcat(COLL{:});  histogram(1000 * allc(:, 2), 50, 'FaceColor', CH);  xline(0, 'k-');
xlabel('NIDAQ peak minus detected collision (ms)');  ylabel('Collisions');  title(sprintf('Collision vs NIDAQ peak, %d collisions in %d trials', sum(isfinite(allc(:, 2))), numel(COLL)));  box off
subplot(2, 2, 4);  subs = unique(T.subject);  m = nan(numel(subs), 1);
for i = 1:numel(subs), m(i) = median(T.lag_s(strcmp(T.subject, subs{i}) & has), 'omitnan'); end
plot(1:numel(subs), 1000 * m, 'o', 'Color', CN, 'MarkerFaceColor', CN);  set(gca, 'XTick', 1:numel(subs), 'XTickLabel', strrep(subs, 'subject_', ''), 'XTickLabelRotation', 90, 'FontSize', 7);
ylabel('Median lag (ms)');  title('Lag per subject (drift between sessions?)');  box off;  grid on
print(fig, fullfile(out, 'sync_overview.png'), '-dpng', '-r200');  close(fig);

% eye clock: per subject median of (last eye time - last NIDAQ time), in session order
fig = figure('Color', 'w', 'Position', [40 40 1300 450], 'Visible', 'off');  hold on
for i = 1:numel(subs)
    q = strcmp(T.subject, subs{i});
    plot(i, median(T.eye_last_vs_nidaq(q), 'omitnan'), 'o', 'Color', CN, 'MarkerFaceColor', CN);
    plot(i, median(T.gsr_last_vs_nidaq(q), 'omitnan'), 's', 'Color', CH, 'MarkerFaceColor', CH);
end
set(gca, 'XTick', 1:numel(subs), 'XTickLabel', strrep(subs, 'subject_', ''), 'XTickLabelRotation', 90, 'FontSize', 7);
ylabel('Last sample of stream minus last NIDAQ sample (s)');  legend({'eye', 'GSR'}, 'Box', 'off');  grid on;  box off
title('Clock offset of eye and GSR relative to the NIDAQ (median per subject; eye should be ~0 if synchronised)');
print(fig, fullfile(out, 'eye_gsr_clock_offset.png'), '-dpng', '-r200');  close(fig);
fprintf('Eye offset per subject (median, s): min %.2f, max %.2f\n', min(arrayfun(@(i) median(T.eye_last_vs_nidaq(strcmp(T.subject, subs{i})), 'omitnan'), 1:numel(subs))), max(arrayfun(@(i) median(T.eye_last_vs_nidaq(strcmp(T.subject, subs{i})), 'omitnan'), 1:numel(subs))));
fprintf('Done. Results in %s\n', out);

%% ---- local functions ----
function r = fill_defaults(r)
for n = {'nidaq', 'audio', 'gsr', 'eye'}
    r.([n{1} '_first']) = NaN;  r.([n{1} '_last']) = NaN;  r.([n{1} '_cover']) = NaN;  r.([n{1} '_maxgap']) = 0;  r.([n{1} '_backward']) = false;  r.([n{1} '_t0err']) = 0;
end
r.eye_last_vs_nidaq = NaN;  r.eye_first_vs_nidaq = NaN;  r.gsr_last_vs_nidaq = NaN;  r.win_s = NaN;  r.fs_nidaq = NaN;  r.fs_audio = NaN;  r.lag_s = NaN;  r.xc = NaN;  r.n_coll = NaN;  r.coll_off_med = NaN;
r.vib_pass = false;  r.timeline_pass = false;  r.note = '';
end

function c = coverage(t, a, b)
% share of the window [a b] lying between the first and last sample of the stream
c = max(0, min(max(t), b) - max(min(t), a)) / (b - a);
end

function cols = audio_cols(U)
n = U.channel_names;
L = find(ismember(n, {'ch12', 'ch13', 'ch14', 'ch11'}));   R = find(ismember(n, {'ch16', 'ch17', 'ch18'}));
if isempty(L), L = 1:min(3, size(U.data, 2)); end
if isempty(R), R = min(4, size(U.data, 2)):min(6, size(U.data, 2)); end
cols = {L, R};
end

function e = envelope(t, X, fs, band, edges, L, R)
% band-passed signed sum per side, then max of the two sides in absolute value, mean of real samples per bin
[bb, aa] = butter(4, band / (fs / 2), 'bandpass');
ok = all(isfinite(X), 2);
Y  = nan(size(X));   Y(ok, :) = filtfilt(bb, aa, X(ok, :) - median(X(ok, :), 1));
s  = max(abs(sum(Y(:, L), 2)), abs(sum(Y(:, R), 2)));
bin = discretize(t, edges);   g = ~isnan(bin) & isfinite(s);
e  = accumarray(bin(g), s(g), [numel(edges) - 1, 1], @mean, NaN);
end
