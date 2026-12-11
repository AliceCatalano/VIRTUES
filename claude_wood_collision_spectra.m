%% claude_wood_collision_spectra.m  -  frequency characterization of every detected collision, on the NIDAQ ACCELEROMETER  (standalone script, read-only, new file)
%
% QUESTION: do collisions differ in their intrinsic vibration character (spectrum, rise, decay), and do these "collision types" differ by
%           group, phase, level?   Everything here is computed on the NIDAQ accelerometer (accel.mat), NOT on the audio mixer.
%           The audio is only the source of the collision TIMES (collision_results.mat, as in every analysis of the pipeline).
%
% WHAT IT DOES
%  1. For every detected collision (all of them, no isolation) of Training / Test1 / Test2 / Test3 it cuts the accelerometer from -0.05 s to +0.25 s
%     around the detection time. Per axis: baseline (mean of the window) removed and scaled to g with V2G = 1/0.4, as CollisionAnalysis_Auto does.
%     ASSUMPTION: the impact is close to time 0 (the detection time is the peak of a 20 ms audio envelope).
%  2. Chooses the sensor side (LEFT = columns 1-3, RIGHT = columns 4-6 of ACCEL.data) with the larger vibration in the window, and uses its three axes:
%       peak_g            maximum of the 3-axis magnitude of the high-passed signal in the window (comparable to peak_accel_g of the pipeline)
%       peak_freq_Hz      frequency of the maximum of the summed (x+y+z) spectrum
%       centroid_Hz       spectral centroid (power-weighted mean frequency)
%       frac_<band>       share of power in bands 5-25, 25-50, 50-100, 100-250, 250-500, 500-1000 Hz (bands above fs/2 are empty, NOT an error)
%       level_db          total power in dB (g^2/Hz summed, arbitrary reference)
%       snr_db            power of the window / power 0.5-0.2 s BEFORE the collision
%       rise_ms           10 % -> 90 % of the envelope peak (envelope = 3-axis magnitude of the high-passed signal, 5 ms smoothing)
%       half_decay_ms     envelope peak -> 50 % of it
%     Spectrum = Welch (50 ms Hamming windows, 50 % overlap). The sampling rate is read from the file (ACCEL.fs_nominal): nothing above fs/2 can be seen.
%     The high-pass is crude (subtracts a moving average of 1/5 Hz length); it only serves the envelope and peak_g.
%  3. EXCLUSIONS (Analysis_synced/accel_exclusion_lists.mat, the same lists as accel_exclusion_list.m): excluded subjects and single acquisitions are skipped
%     entirely. Collisions after the end of the NIDAQ recording have no signal: the window check (>= 80 % of the samples must exist) skips them,
%     collisions BEFORE the loss are kept.
%  4. Per subject and phase takes the MEDIAN of every feature (each subject once), compares NHF vs HF in Training and the change Test3 - Training between
%     groups (rank-sum, uncorrected), as in claude_wood_extra_tests.m.
%  5. Clusters the collisions (standardised features, PCA, k-means for k = 2..4, k by mean silhouette) and shows how clusters are distributed over group, phase.
%     A cluster is a description, not proof of different physical collision types.
%
% NEEDS: Signal Processing Toolbox (pwelch), Statistics Toolbox (kmeans, silhouette, ranksum, pca). Subject s16N is skipped as everywhere.
% OUTPUT: ~/Desktop/Virtues_Data/Analysis_synced/claude_wood_csv/extra_tests/S_collision_spectra.csv (one row per collision), S_subject_phase_medians.csv,
%         S_cluster_counts.csv, S_report.txt, S_mean_spectra.png, S_pca_clusters.png.   Run time: several minutes.

root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data', 'Analysis_synced');
out  = fullfile(root, 'claude_wood_csv', 'extra_tests');  if ~isfolder(out), mkdir(out); end
rep  = fopen(fullfile(out, 'S_report.txt'), 'w');
P = @(varargin) say(rep, varargin{:});
cfg = config();  cfg.data_root = fullfile(getenv('HOME'), 'Desktop', 'Virtues_Data_synced');
Lp = load(fullfile(root, 'perf_features.mat'), 'T');  PF = Lp.T;                  % trial durations of the rerun (corrected Test windows)
XL = load(fullfile(root, 'accel_exclusion_lists.mat'), 'tssv_subj_excl', 'tssv_acq_excl');

PRE = 0.05;  POST = 0.25;  NOISE = [-0.5 -0.2];  FMAX = 1000;  V2G = 1 / 0.4;
bands  = [5 25; 25 50; 50 100; 100 250; 250 500; 500 1000];
bnames = {'f5_25', 'f25_50', 'f50_100', 'f100_250', 'f250_500', 'f500_1000'};

%% 1. features of every collision
rows = {};   spec = {};   fgrid = [];   fs_seen = [];   n_excl = 0;   n_nosig = 0;
for s = 1:numel(cfg.all_subjects)
    subj = cfg.all_subjects{s};
    if strcmp(subj, 'subject_s16N') || ismember(subj, XL.tssv_subj_excl), continue, end
    trials = claude_trial_list(cfg, subj);
    for tr = 1:numel(trials)
        ph = trials(tr).phase;
        if ~ismember(ph, {'Training', 'Test1', 'Test2', 'Test3'}), continue, end
        d = trials(tr).dir;
        if ~isfile(fullfile(d, 'collision_results.mat')) || ~isfile(fullfile(d, 'accel.mat')) || ~isfile(fullfile(d, 'events.mat')), continue, end
        if strcmp(ph, 'Training'), pphase = sprintf('level_L%d', trials(tr).level); acq = sprintf('rep_%02d', trials(tr).rep);
        else, pphase = ph; acq = 'main'; end
        if any(strcmp(XL.tssv_acq_excl(:, 1), subj) & strcmp(XL.tssv_acq_excl(:, 2), pphase) & strcmp(XL.tssv_acq_excl(:, 3), acq)), n_excl = n_excl + 1; continue, end
        i = strcmp(string(PF.subject), subj) & strcmp(string(PF.phase), pphase) & strcmp(string(PF.acquisition), acq);
        if sum(i) ~= 1 || ~isfinite(PF.duration_s(i)), continue, end
        [~, b] = safe_trial_window(fullfile(d, 'events.mat'));   if isnan(b), continue, end
        a = b - PF.duration_s(i);                                              % same window as the rerun
        C = load(fullfile(d, 'collision_results.mat'));   tc = sort(C.results.collision_rel(:));   tc = tc(tc >= a & tc <= b);
        if isempty(tc), continue, end
        A = load(fullfile(d, 'accel.mat'));   ACC = A.ACCEL;
        fs = ACC.fs_nominal;   ta = ACC.time_rel(:);   D = ACC.data * V2G;   fs_seen(end+1) = fs; %#ok<AGROW>
        for k = 1:numel(tc)
            j = find(ta >= tc(k) - PRE & ta <= tc(k) + POST);
            if numel(j) < 0.8 * (PRE + POST) * fs, n_nosig = n_nosig + 1; continue, end        % NIDAQ ended (or gap): no signal for this collision
            w = D(j, :) - mean(D(j, :), 1);
            hp = w - movmean(w, max(3, round(fs / 5)), 1);                                     % crude high-pass
            eL = sum(hp(:, 1:3) .^ 2, 'all');   eR = sum(hp(:, 4:6) .^ 2, 'all');
            if eR > eL, cols = 4:6; side = 'R'; else, cols = 1:3; side = 'L'; end
            wv = w(:, cols);   hv = hp(:, cols);
            nw = min(size(wv, 1), round(0.05 * fs));
            [pxx, f] = pwelch(wv, hamming(nw), floor(nw / 2), 2^nextpow2(4 * nw), fs);        % one column per axis
            pxx = sum(pxx, 2);   keepf = f >= 5 & f <= min(FMAX, fs / 2);   f = f(keepf);   pxx = pxx(keepf);
            if isempty(fgrid), fgrid = (5:5:min(FMAX, fs / 2))'; end
            tot = sum(pxx);   [~, ip] = max(pxx);
            fr = nan(1, size(bands, 1));
            for q = 1:size(bands, 1), fr(q) = sum(pxx(f >= bands(q, 1) & f < bands(q, 2))) / tot; end
            jn = find(ta >= tc(k) + NOISE(1) & ta <= tc(k) + NOISE(2));
            snr = NaN;
            if numel(jn) > 0.5 * diff(NOISE) * fs
                wn = D(jn, cols) - mean(D(jn, cols), 1);   snr = 10 * log10(mean(sum(wv .^ 2, 2)) / mean(sum(wn .^ 2, 2)));
            end
            env = movmean(sqrt(sum(hv .^ 2, 2)), max(1, round(0.005 * fs)));   [pk, ipk] = max(env);
            i10 = find(env(1:ipk) >= 0.1 * pk, 1, 'first');   i90 = find(env(1:ipk) >= 0.9 * pk, 1, 'first');
            idc = find(env(ipk:end) <= 0.5 * pk, 1, 'first');
            rise = 1000 * (i90 - i10) / fs;   dec = NaN;  if ~isempty(idc), dec = 1000 * (idc - 1) / fs; end
            rows(end+1, :) = [{subj, endsWith(subj, 'H'), ph, trials(tr).level, trials(tr).rep, tc(k), side, pk, f(ip), sum(f .* pxx) / tot}, num2cell(fr), ...
                {10 * log10(tot), snr, rise, dec}]; %#ok<AGROW>
            spec{end+1} = interp1(f, 10 * log10(pxx / tot), fgrid, 'linear', NaN)'; %#ok<AGROW>   % spectrum shape (dB re total), for the figure
        end
    end
    fprintf('%s done (%d collisions so far)\n', subj, size(rows, 1));
end
vn = [{'subject', 'HF', 'phase', 'level', 'rep', 't_collision', 'side', 'peak_g', 'peak_freq_Hz', 'centroid_Hz'}, bnames, {'level_db', 'snr_db', 'rise_ms', 'half_decay_ms'}];
T = cell2table(rows, 'VariableNames', vn);   T.HF = double(T.HF);
SP = cell2mat(spec');
P('claude_wood_collision_spectra (NIDAQ accelerometer)  %s\n%d collisions analysed; %d trials skipped by the accelerometer exclusion list; %d collisions without NIDAQ signal (after its end).\n', datestr(now), height(T), n_excl, n_nosig);
P('Accelerometer fs = %s Hz, so spectra reach up to %g Hz.\n', mat2str(unique(round(fs_seen))), min(FMAX, min(fs_seen) / 2));

feat = [{'peak_g', 'peak_freq_Hz', 'centroid_Hz'}, bnames, {'level_db', 'snr_db', 'rise_ms', 'half_decay_ms'}];
phs  = {'Training', 'Test1', 'Test2', 'Test3'};
P('\nMedian over all collisions, by phase and group:\n');
for p = 1:4
    for g = 0:1
        m = strcmp(T.phase, phs{p}) & T.HF == g;
        P('  %-8s %-3s n=%5d  peak %.2f g  peak freq %5.0f Hz  centroid %5.0f Hz  rise %4.1f ms  half-decay %5.1f ms\n', phs{p}, ternary(g, 'HF', 'NHF'), sum(m), median(T.peak_g(m)), median(T.peak_freq_Hz(m)), median(T.centroid_Hz(m)), median(T.rise_ms(m)), median(T.half_decay_ms(m), 'omitnan'));
    end
end

%% 2. per subject and phase medians; NHF vs HF in Training; Test3 - Training between groups
subs = unique(T.subject);
M = nan(numel(subs), 4, numel(feat));   hf = false(numel(subs), 1);
for i = 1:numel(subs)
    hf(i) = endsWith(subs{i}, 'H');
    for p = 1:4, m = strcmp(T.subject, subs{i}) & strcmp(T.phase, phs{p}); if sum(m) >= 2, for v = 1:numel(feat), M(i, p, v) = median(T.(feat{v})(m), 'omitnan'); end, end, end
end
rowsS = {};
P('\nPer-subject medians (each subject once): NHF vs HF in Training, and the change Test3 - Training NHF vs HF (rank-sum, uncorrected)\n');
for v = 1:numel(feat)
    a = M(~hf, 1, v);  b = M(hf, 1, v);   a = a(isfinite(a));  b = b(isfinite(b));
    ch = M(:, 4, v) - M(:, 1, v);   c1 = ch(~hf & isfinite(ch));   c2 = ch(hf & isfinite(ch));
    p1 = ranksum(a, b);  p2 = ranksum(c1, c2);
    rowsS(end+1, :) = {feat{v}, median(a), median(b), p1, median(c1), median(c2), p2}; %#ok<AGROW>
    P('  %-14s Training NHF %9.3g  HF %9.3g  p=%.3g | change Test3-Training NHF %+9.3g  HF %+9.3g  p=%.3g\n', feat{v}, median(a), median(b), p1, median(c1), median(c2), p2);
end
writetable(cell2table(rowsS, 'VariableNames', {'feature', 'median_NHF_training', 'median_HF_training', 'p_ranksum_training', 'median_change_NHF', 'median_change_HF', 'p_ranksum_change'}), fullfile(out, 'S_subject_phase_medians.csv'));

%% 3. clusters of collisions
Z = T{:, feat};   ok = all(isfinite(Z), 2);   Zs = zscore(Z(ok, :));
[~, score, ~, ~, expl] = pca(Zs);   Y = score(:, 1:min(5, size(score, 2)));
rng(1);   best = -inf;   K = 2;   lab = [];
for k = 2:4
    l = kmeans(Y, k, 'Replicates', 10);   sil = mean(silhouette(Y, l));
    P('  k = %d: mean silhouette %.3f\n', k, sil);
    if sil > best, best = sil; K = k; lab = l; end
end
P('Chosen k = %d (silhouette %.3f; below ~0.25 means weak structure). PCA: first 2 components explain %.0f %% / %.0f %% of the variance.\n', K, best, expl(1), expl(2));
T.cluster = nan(height(T), 1);   T.cluster(ok) = lab;
writetable(T, fullfile(out, 'S_collision_spectra.csv'));
rowsC = {};
for c = 1:K
    m = T.cluster == c;
    P('  cluster %d: n=%d (%.0f %%), peak %.2f g, peak freq %.0f Hz, centroid %.0f Hz, rise %.1f ms, half-decay %.1f ms, HF share %.0f %%, Test3 share %.0f %%\n', c, sum(m), 100 * sum(m) / sum(ok), median(T.peak_g(m)), median(T.peak_freq_Hz(m)), median(T.centroid_Hz(m)), median(T.rise_ms(m)), median(T.half_decay_ms(m), 'omitnan'), 100 * mean(T.HF(m)), 100 * mean(strcmp(T.phase(m), 'Test3')));
    for p = 1:4, for g = 0:1, mm = strcmp(T.phase, phs{p}) & T.HF == g & ok; rowsC(end+1, :) = {c, phs{p}, ternary(g, 'HF', 'NHF'), sum(mm & T.cluster == c) / max(1, sum(mm))}; end, end %#ok<AGROW>
end
writetable(cell2table(rowsC, 'VariableNames', {'cluster', 'phase', 'group', 'fraction_of_collisions_in_cluster'}), fullfile(out, 'S_cluster_counts.csv'));

%% 4. figures
figure('Visible', 'off', 'Position', [100 100 1100 420]);
col = {[64 96 179] / 255, [139 82 168] / 255};
for p = 1:4
    subplot(1, 4, p);  hold on
    for g = 0:1
        m = strcmp(T.phase, phs{p}) & T.HF == g;   plot(fgrid, median(SP(m, :), 1, 'omitnan'), 'Color', col{g + 1}, 'LineWidth', 1.5);
    end
    title(phs{p});  xlabel('Hz');  if p == 1, ylabel('median spectrum (dB re total)'); legend({'NHF', 'HF'}); end
    set(gca, 'XScale', 'log');  grid on
end
sgtitle('Median spectrum of all detected collisions (NIDAQ accelerometer, louder side, 3 axes)');
saveas(gcf, fullfile(out, 'S_mean_spectra.png'));
figure('Visible', 'off', 'Position', [100 100 700 600]);
scatter(score(:, 1), score(:, 2), 6, lab, 'filled');  xlabel('PC1');  ylabel('PC2');  title(sprintf('Collisions in PCA space, k-means k = %d', K));  colorbar;
saveas(gcf, fullfile(out, 'S_pca_clusters.png'));
fclose(rep);
fprintf('Done. Files in %s\n', out);

%% local functions
function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end

function say(fid, fmt, varargin)
s = sprintf(fmt, varargin{:});  fprintf('%s', s);  fprintf(fid, '%s', s);
end
