function claude_align_nidaq_to_audio(cfg)
% Shifts the NI-DAQ time (accel.mat AND force.mat, same stream) of a trial onto the audio-mixer clock, by the lag measured
% with claude_sync_verify.m (cross-correlation of the vibration recorded by both, 10 ms resolution).
% Why: in some trials the NI-DAQ stamps arrive 1-3 read blocks (300 samples = 0.1 s at 3 kHz) late, so the same vibration
% appears 0.1-0.3 s later in the NI-DAQ than in the audio mixer. Collisions are detected on the audio clock.
% Applied only when the correlation is clear (xc >= 0.3) and |lag| >= 0.05 s. Repeatable: shifts add up (lag measured on the current time).
% The original time stays in ACCEL.time_unix_orig / FORCE.time_unix_orig; the shift in .nidaq_shift_s.
% Needs <output_root>/Claude_outputs/sync_check/sync_audit.mat (claude_sync_verify.m).

L = load(fullfile(cfg.output_root, 'Claude_outputs', 'sync_check', 'sync_audit.mat'), 'T');  T = L.T;
n = 0;
for i = 1:height(T)
    lag = T.lag_s(i);
    if ~(isfinite(lag) && T.xc(i) >= 0.3 && abs(lag) >= 0.05), continue, end
    for S = {'accel.mat', 'ACCEL'; 'force.mat', 'FORCE'}'
        f = fullfile(T.dir{i}, S{1});  if ~isfile(f), continue, end
        X = load(f, S{2});  X = X.(S{2});
        if ~isfield(X, 'time_unix_orig'), X.time_unix_orig = X.time_unix; X.nidaq_shift_s = 0; end
        X.nidaq_shift_s = X.nidaq_shift_s - lag;                 % adds to an earlier shift (the lag was measured on the current time)
        X.time_unix = X.time_unix_orig + X.nidaq_shift_s;  X.time_rel = X.time_unix - X.t0_unix;
        s.(S{2}) = X;  save(f, '-struct', 's');  s = struct();
    end
    n = n + 1;
    fprintf('%-50s NI-DAQ shifted by %+.2f s (xc %.2f)\n', strrep(T.dir{i}, cfg.data_root, ''), -lag, T.xc(i));
end
fprintf('%d trials aligned to the audio clock\n', n);
end
