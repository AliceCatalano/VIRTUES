%% claude_eye_duplicate_scan.m
% Which recordings have doubled eye rows? Read-only: checks every eye.mat of every subject.
% Doubled row = time step < 1 ms AND same x,y as the row before.

cfg = config();
tiny_step = 0.001;                       % seconds

rows = {};
for s = 1:numel(cfg.all_subjects)
    subj  = cfg.all_subjects{s};
    files = dir(fullfile(cfg.data_root, subj, '**', 'eye.mat'));
    for f = 1:numel(files)
        E  = load(fullfile(files(f).folder, 'eye.mat'), 'EYE');
        t  = E.EYE.time_rel(:);
        x  = E.EYE.data(:, strcmp(E.EYE.channel_names, 'x'));
        y  = E.EYE.data(:, strcmp(E.EYE.channel_names, 'y'));

        dt        = diff(t);
        doubled   = dt < tiny_step & diff(x) == 0 & diff(y) == 0;
        pct_dup   = 100 * mean(doubled);
        n_back    = sum(dt < 0);

        folder = strrep(files(f).folder, fullfile(cfg.data_root, subj), '');
        rows(end+1, :) = {subj, folder, numel(t), pct_dup, n_back};
    end
    fprintf('%s done\n', subj);
end

T = cell2table(rows, 'VariableNames', {'subject','folder','n_rows','pct_doubled','n_backwards'});
out = fullfile(cfg.output_root, 'Claude_outputs', 'eye');
if ~isfolder(out), mkdir(out); end
save(fullfile(out, 'eye_duplicate_scan.mat'), 'T');

%% Summary per subject
affected = T.pct_doubled > 1;            % more than 1% doubled
[subs, ~, k] = unique(T.subject);
n_files    = accumarray(k, 1);
n_affected = accumarray(k, affected);
disp(table(subs, n_files, n_affected));
fprintf('Subjects with at least one doubled recording: %d of %d\n', sum(n_affected > 0), numel(subs));
