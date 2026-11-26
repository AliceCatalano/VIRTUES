function M = claude_metric_matrices(T, metric, transform, nL, nR, nT)
% Turn a per-trial feature table into the Level x Rep x Subject (+ Group) matrices.
%   T         table with subject, phase, acquisition and the metric column
%             (perf_features, eda_features_v2, eye_features_v2, force_vibration_features_clean ...)
%   metric    column name, e.g. 'duration_s'
%   transform optional function handle applied to the metric first, e.g. @log (non-finite -> NaN)
% Output struct M:
%   TR  nL x nR x nS   training: level_L1..L5 x rep_01..rep_10
%   BL  nL x 2  x nS   elastic baseline: Level1..5 acquisitions x [Baseline1 Baseline2]
%   TE  nT x nS        peg transfer: Test1, Test2 (, Test3)
%   grp nS x 1 logical true = HF (subject name ends in H), false = NHF (N)
%   subjects  nS x 1 cellstr (sorted)
% A cell with several rows is averaged. Missing cells stay NaN.
    if nargin < 3 || isempty(transform), transform = @(x) x; end
    if nargin < 4, nL = 5; end
    if nargin < 5, nR = 10; end
    if nargin < 6, nT = 2; end          % number of Test phases (use 3 to include Test3)
    subj = cellstr(T.subject); phase = cellstr(T.phase); acq = cellstr(T.acquisition);
    y = transform(double(T.(metric))); y(~isfinite(y)) = NaN;
    [us, ~, si] = unique(subj); nS = numel(us);
    S1 = zeros(nL, nR, nS); N1 = S1; S2 = zeros(nL, 2, nS); N2 = S2; S3 = zeros(nT, nS); N3 = S3;
    for i = 1:numel(y)
        if isnan(y(i)), continue; end
        s = si(i);
        t = regexp(phase{i}, '^level_L(\d+)$', 'tokens', 'once');
        if ~isempty(t)
            r = regexp(acq{i}, '^rep_(\d+)$', 'tokens', 'once');
            if isempty(r), continue; end
            l = str2double(t{1}); k = str2double(r{1});
            if l >= 1 && l <= nL && k >= 1 && k <= nR, S1(l,k,s) = S1(l,k,s) + y(i); N1(l,k,s) = N1(l,k,s) + 1; end
            continue
        end
        t = regexp(phase{i}, '^Baseline(\d+)$', 'tokens', 'once');
        if ~isempty(t)
            r = regexp(acq{i}, '^Level(\d+)$', 'tokens', 'once');
            if isempty(r), continue; end
            b = str2double(t{1}); l = str2double(r{1});
            if b >= 1 && b <= 2 && l >= 1 && l <= nL, S2(l,b,s) = S2(l,b,s) + y(i); N2(l,b,s) = N2(l,b,s) + 1; end
            continue
        end
        t = regexp(phase{i}, '^Test(\d+)$', 'tokens', 'once');
        if ~isempty(t)
            b = str2double(t{1});
            if b >= 1 && b <= nT, S3(b,s) = S3(b,s) + y(i); N3(b,s) = N3(b,s) + 1; end
        end
    end
    M.TR = S1 ./ N1; M.TR(N1 == 0) = NaN;
    M.BL = S2 ./ N2; M.BL(N2 == 0) = NaN;
    M.TE = S3 ./ N3; M.TE(N3 == 0) = NaN;
    M.grp = cellfun(@(q) q(end) == 'H', us); M.subjects = us;
end