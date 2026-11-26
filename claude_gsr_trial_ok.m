function [ok, why] = claude_gsr_trial_ok(gsr_out)
% Is the skin-conductance trace of this trial usable? One definition for all claude_ scripts. Reads core gsr_out only.
%   tonic below 0   the tonic/phasic split failed (the measured conductance itself is never negative)
%   dead            mean measured conductance below 0.05 uS: the channel reads about 0 (contact lost / no signal)
%   flat            measured conductance changes by less than 0.01 uS over the whole trial (frozen channel)
y = gsr_out.gsr_us(:);
ok = true;   why = '';
if min(gsr_out.tonic) < 0,       ok = false;  why = 'tonic below 0';
elseif mean(y) < 0.05,           ok = false;  why = 'dead (mean < 0.05 uS)';
elseif max(y) - min(y) < 0.01,   ok = false;  why = 'flat (range < 0.01 uS)';
end
end
