%% claude_tssv_rep_lines.m
% One figure per training level (L1..L5): log TSSV vs repetition (1..10), NHF (left) and HF (right).
% Thin light line per subject + bold dark mean line. Same group colours as claude_metric_plots.m.
% Y-limits are identical for both panels AND for all five levels.
% Reads force_vibration_features_clean.mat; writes PNGs to <output_root>/Claude_outputs/tssv_rep_lines/
clear; clc; close all; cfg = config(); r = cfg.output_root;
out = fullfile(r,'Claude_outputs','tssv_rep_lines'); if ~isfolder(out), mkdir(out); end
f = 'force_vibration_features_clean.mat';
L = load(fullfile(r,f),'T'); T = L.T;
T = claude_apply_exclusions(T,f,'tssv');
M = claude_metric_matrices(T,'tssv',@(x) log(x + 0./(x>0)));   % non-positive -> NaN
nL = size(M.TR,1); nR = size(M.TR,2); x = 1:nR; grp = logical(M.grp(:));
CN = [64 96 179]/255; CH = [139 82 168]/255; col = {CN,CH}; dark = {CN*.55,CH*.55}; names = {'NHF','HF'};
ymin = min(M.TR(:)); ymax = max(M.TR(:)); pad = 0.05*(ymax-ymin); yl = [ymin-pad ymax+pad];   % common to all levels
for l = 1:nL
    Y = reshape(M.TR(l,:,:), size(M.TR,2), []);   % nR x nS (reshape, not squeeze: keeps the shape with one subject)                 % nR x nS
    fig = figure('Color','w','Position',[60 60 1100 480],'Visible','off');
    for g = 1:2
        ax = subplot(1,2,g); hold(ax,'on'); idx = find(grp == (g==2))';
        for s = idx
            if any(isfinite(Y(:,s))), plot(ax,x,Y(:,s),'-','Color',col{g}+(1-col{g})*.6,'LineWidth',.8); end
        end
        mu = nan(1,nR);
        for k = 1:nR, v = Y(k,idx); v = v(isfinite(v)); if ~isempty(v), mu(k) = mean(v); end, end
        plot(ax,x,mu,'-o','Color',dark{g},'LineWidth',3.2,'MarkerFaceColor',dark{g},'MarkerEdgeColor','w','MarkerSize',8);
        n = sum(any(isfinite(Y(:,idx)),1));
        title(ax,sprintf('%s (n=%d)',names{g},n)); xlabel(ax,'Repetition'); ylabel(ax,'log TSSV');
        set(ax,'XTick',x,'TickDir','out','Box','off','FontSize',11); xlim(ax,[0.5 nR+0.5]); ylim(ax,yl);
        grid(ax,'on'); set(ax,'XGrid','off');
    end
    annotation(fig,'textbox',[0 .94 1 .06],'String',sprintf('Level %d',l),'EdgeColor','none','HorizontalAlignment','center','FontSize',14,'FontWeight','bold');
    print(fig,fullfile(out,sprintf('tssv_L%d_rep_lines.png',l)),'-dpng','-r200'); close(fig);
end
fprintf('Saved %d figures to %s\n',nL,out);
