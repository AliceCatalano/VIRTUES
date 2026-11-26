% claude_eye_trial_features.m  - saccade / fixation / entropy features of ONE eye trial, no interpolation.
% r = claude_eye_trial_features(EYE, t_start, t_end). Method and parameters: see claude_eye_extract_features_nointerp.m.
% Second output sac_t: saccade onset times. Third output trace: per-sample signals for plotting (claude_eye_method_example.m).
% Order of r: saccade_count, saccade_rate, saccade_peak_deg_s, fixation_count, fixation_rate, fixation_mean_dur, gaze_entropy_fixed, valid_s,
%   dup_frac, raw_hz, device_saccade_rate, device_fixation_rate, thr_deg_s, first_gap_s, last_gap_s, n_unsorted, max_dt_s, cover_frac
function [r, sac_t, trace] = claude_eye_trial_features(E, a, b)
    PX_PER_DEG = 15.5; FLOOR_DEG = 30; LAMBDA = 6; H = 0.010; MAXGAP = 0.020;
    MIN_SAC = 0.015; MERGE = 0.020; MIN_FIX = 0.100;
    ch = E.channel_names; t = E.time_rel(:); D = E.data;
    w = t>=a & t<=b; t = t(w); D = D(w, :);
    n_unsorted = sum(diff(t)<0); [t, o] = sort(t); D = D(o, :);          % reorder only; rows stay together
    c = @(nm) D(:, strcmp(ch, nm));
    x = c('x'); y = c('y'); bl = c('blink')==1; devS = c('saccade'); devF = c('fixation');
    N = numel(t); dt = [diff(t); 0]; dup_frac = mean([false; diff(x)==0 & diff(y)==0]);
    raw_hz = N/max(t(end)-t(1), eps);
    good = ~bl & isfinite(x) & isfinite(y);
    % real samples at or before t-H and t+H
    jm = local_last_le(t,  t-H); jp = local_last_le(t,  t+H);
    badc = [0; cumsum(~good)]; gapc = cumsum([0; diff(t)>MAXGAP]);       % badc(k+1) = number of bad samples in 1..k
    vx = nan(N, 1); vy = nan(N, 1);
    ok = jm>=1 & jp>=1 & jp>jm & good;
    ii = find(ok); m = jm(ii); p = jp(ii);
    okk = (badc(p+1)-badc(m))==0 & (gapc(p)-gapc(m))==0 & (t(p)-t(m))>=H;
    ii = ii(okk); jmi = jm(ii); jpi = jp(ii); span = t(jpi)-t(jmi);
    vx(ii) = (x(jpi)-x(jmi))./span; vy(ii) = (y(jpi)-y(jmi))./span;
    def = isfinite(vx) & isfinite(vy);
    sx = sqrt(max(median(vx(def).^2)-median(vx(def))^2, 0)); sy = sqrt(max(median(vy(def).^2)-median(vy(def))^2, 0));
    floorpx = FLOOR_DEG*PX_PER_DEG; rx = max(LAMBDA*sx, floorpx); ry = max(LAMBDA*sy, floorpx);
    above = false(N, 1); above(def) = (vx(def)./rx).^2 + (vy(def)./ry).^2 > 1;
    tnext = @(k) t(min(k+1, N));
    [st, en] = local_runs(above);
    if numel(st)>1
        for g = 1:numel(st)-1
            if t(st(g+1))-t(en(g)) < MERGE && all(def(en(g):st(g+1))),  above(en(g):st(g+1)) = true; end
        end
        [st, en] = local_runs(above);
    end
    durs = tnext(en)-t(st); kS = durs >= MIN_SAC; st = st(kS); en = en(kS);
    sac_t = t(st);                     % saccade onset times (s), native sample times
    sac = false(N, 1); speed = hypot(vx, vy)/PX_PER_DEG; pk = nan(numel(st), 1);
    for q = 1:numel(st),  sac(st(q):en(q)) = true; pk(q) = max(speed(st(q):en(q))); end
    [fs, fe] = local_runs(def & ~sac); fd = tnext(fe)-t(fs); fd = fd(fd>=MIN_FIX);
    wdt = min(dt, MAXGAP); valid_s = sum(wdt(def)); mins = max(valid_s, eps)/60;
    % time-weighted fixed-grid entropy over non-blink samples
    bx = discretize(x(good), 0:100:1600); by = discretize(y(good), 0:100:1200); wg = wdt(good); k = isfinite(bx)&isfinite(by);
    P = accumarray([bx(k) by(k)],  wg(k),  [16 12]); P = P(:)/max(sum(P(:)), eps); P = P(P>0); ent = -sum(P.*log2(P));
    dS = sum(diff([0; devS(:)>0])==1)/mins; dF = sum(diff([0; devF(:)>0])==1)/mins;
    thr_deg = hypot(rx, ry)/sqrt(2)/PX_PER_DEG;
    trace = struct('t', t, 'x', x, 'y', y, 'blink', bl, 'speed_deg_s', speed, 'defined', def, 'saccade', sac, ...
                   'sac_on', t(st), 'sac_off', tnext(en), 'fix_on', t(fs(tnext(fe)-t(fs) >= MIN_FIX)), 'fix_off', tnext(fe(tnext(fe)-t(fs) >= MIN_FIX)), ...
                   'thr_deg_s', hypot(rx, ry)/sqrt(2)/PX_PER_DEG, 'rx_deg_s', rx/PX_PER_DEG, 'ry_deg_s', ry/PX_PER_DEG, 'vx', vx/PX_PER_DEG, 'vy', vy/PX_PER_DEG);
    r = [numel(st),  numel(st)/mins,  median(pk, 'omitnan'),  numel(fd),  numel(fd)/mins,  local_mean(fd),  ent,  valid_s,  dup_frac,  raw_hz,  dS,  dF,  thr_deg,  ...
         t(1)-a,  b-t(end),  n_unsorted,  max(diff(t)),  valid_s/max(b-a, eps)];
end
function j = local_last_le(t,  q)
    % index of the last sample with t <= q (0 if none). t non-decreasing.
    [~, ~, j] = histcounts(q, [t; inf]); j(q>=t(end)) = numel(t);
end
function [st, en] = local_runs(b)
    d = diff([0; b(:); 0]); st = find(d==1); en = find(d==-1)-1;
end
function m = local_mean(v)
    if isempty(v),  m = NaN; else,  m = mean(v); end
end
