%% claude_scr_find_outlier.m
% SCR mean amplitude (bc): (1) largest values in L5 rep 1, (2) every level x rep cell where a subject is
% more than 3 SD above/below its own group (NHF/HF) mean. Exclusions applied. Read-only on data.
% Writes <output_root>/Claude_outputs/scr_rep_lines/scr_outliers_3sd.mat
clear; clc; cfg = config(); r = cfg.output_root; thr = 3;
f = 'eda_features_v2.mat'; col = 'scr_mean_amp_bc';
L = load(fullfile(r,f),'T'); T = claude_apply_exclusions(L.T,f,col);

% --- (1) top values in L5 rep 1 and overall ---
m = strcmp(cellstr(T.phase),'level_L5') & strcmp(cellstr(T.acquisition),'rep_01');
S = T(m,:); [~,i] = sort(S.(col),'descend','MissingPlacement','last');
disp('Top 5 in L5 rep_01:'); disp(S(i(1:min(5,end)),{'subject','phase','acquisition',col}));
[~,j] = sort(T.(col),'descend','MissingPlacement','last');
disp('Top 8 over all trials:'); disp(T(j(1:8),{'subject','phase','acquisition',col}));

% --- (2) |z| > thr within group, per level x rep ---
M = claude_metric_matrices(T,col); [nL,nR,~] = size(M.TR); grp = logical(M.grp(:));
R = {}; gn = {'NHF','HF'};
for l = 1:nL, for k = 1:nR, for g = 0:1
    idx = find(grp == g); v = squeeze(M.TR(l,k,idx)); ok = isfinite(v);
    if sum(ok) < 4, continue; end
    mu = mean(v(ok)); sd = std(v(ok)); if sd == 0, continue; end
    z = (v - mu)/sd;
    for q = find(ok & abs(z) > thr)'
        R(end+1,:) = {l, k, M.subjects{idx(q)}, gn{g+1}, v(q), mu, sd, z(q)}; %#ok<AGROW>
    end
end, end, end
fprintf('\n=== %s: %d cells with |z| > %g (within group) ===\n', col, size(R,1), thr);
if ~isempty(R)
    Tr = cell2table(R,'VariableNames',{'level','rep','subject','group','value','grp_mean','grp_sd','z'});
    disp(Tr);
    od = fullfile(r,'Claude_outputs','scr_rep_lines'); if ~isfolder(od), mkdir(od); end
    save(fullfile(od,'scr_outliers_3sd.mat'),'Tr');
    [u,~,jj] = unique(Tr.subject); c = accumarray(jj,1); [~,o] = sort(c,'descend');
    fprintf('Flags per subject: '); for q = o(:)', fprintf('%s=%d  ',u{q},c(q)); end, fprintf('\n');
end
