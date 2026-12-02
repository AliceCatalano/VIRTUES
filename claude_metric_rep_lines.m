function claude_metric_rep_lines(M, label, outdir, tag)
% One figure per training level: metric vs repetition, NHF (left) | HF (right).
% Thin light line per subject + bold dark mean line; same group colours as claude_metric_plots.m.
% Y-limits identical for both panels and all levels. M from claude_metric_matrices.
    if ~exist(outdir,'dir'), mkdir(outdir); end
    [nL,nR,~] = size(M.TR); x = 1:nR; grp = logical(M.grp(:));
    CN = [64 96 179]/255; CH = [139 82 168]/255; col = {CN,CH}; dark = {CN*.55,CH*.55}; names = {'NHF','HF'};
    ymin = min(M.TR(:)); ymax = max(M.TR(:)); pad = 0.05*(ymax-ymin); yl = [ymin-pad ymax+pad];
    for l = 1:nL
        Y = reshape(M.TR(l,:,:), size(M.TR,2), []);   % nR x nS (reshape keeps the shape with one subject)
        fig = figure('Color','w','Position',[60 60 1100 480],'Visible','off');
        for g = 1:2
            ax = subplot(1,2,g); hold(ax,'on'); idx = find(grp == (g==2))';
            for s = idx
                if any(isfinite(Y(:,s))), plot(ax,x,Y(:,s),'-','Color',col{g}+(1-col{g})*.6,'LineWidth',.8); end
            end
            mu = nan(1,nR);
            for k = 1:nR, v = Y(k,idx); v = v(isfinite(v)); if ~isempty(v), mu(k) = mean(v); end, end
            plot(ax,x,mu,'-o','Color',dark{g},'LineWidth',3.2,'MarkerFaceColor',dark{g},'MarkerEdgeColor','w','MarkerSize',8);
            title(ax,sprintf('%s (n=%d)',names{g},sum(any(isfinite(Y(:,idx)),1)))); xlabel(ax,'Repetition'); ylabel(ax,label);
            set(ax,'XTick',x,'TickDir','out','Box','off','FontSize',11); xlim(ax,[0.5 nR+0.5]); ylim(ax,yl);
            grid(ax,'on'); set(ax,'XGrid','off');
        end
        annotation(fig,'textbox',[0 .94 1 .06],'String',sprintf('Level %d',l),'EdgeColor','none','HorizontalAlignment','center','FontSize',14,'FontWeight','bold');
        print(fig,fullfile(outdir,sprintf('%s_L%d_rep_lines.png',tag,l)),'-dpng','-r200'); close(fig);
    end
    fprintf('Saved %d figures to %s\n',nL,outdir);
end
