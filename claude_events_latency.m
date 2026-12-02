%% claude_events_latency.m
% Do the event labels carry their own timestamp (e.g. "TRIAL_START 1778336944.02")? If yes, compare it with the
% recording_time the analysis uses. Read-only. Prints the labels of one trial, then the latency over all trials.
cfg = config();
d = fullfile(cfg.data_root, 'subject_s14N', 'level_L4', 'rep_05');
L = load(fullfile(d, 'events.mat'), 'EVENTS');   E = L.EVENTS;
disp(E.data(1:min(12, numel(E.data))));
lat = [];  who = {};
for s = 1:numel(cfg.all_subjects)
    TL = claude_trial_list(cfg, cfg.all_subjects{s}); for kk = 1:numel(TL), tr = TL(kk);
        f = fullfile(tr.dir, 'events.mat');   if ~isfile(f), continue, end
        L = load(f, 'EVENTS');   E = L.EVENTS;   lab = E.data;
        for i = find(contains(lab, 'TRIAL_START') | contains(lab, 'TRIAL_END'))'
            v = regexp(lab{i}, '\d{10}(\.\d+)?', 'match');
            if ~isempty(v), lat(end+1, 1) = E.time_unix(i) - str2double(v{end}); who{end+1, 1} = lab{i}(1:min(11, end)); end %#ok<AGROW>
        end
    end
end
for k = {'TRIAL_START', 'TRIAL_END'}
    x = lat(strncmp(who, k{1}, 11));
    fprintf('%s: n=%d, recording_time minus embedded time: median %.2f s, 5-95%%: %.2f to %.2f s\n', k{1}, numel(x), median(x), prctile(x, 5), prctile(x, 95));
end
