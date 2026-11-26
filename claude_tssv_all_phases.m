%% claude_tssv_all_phases.m
% log TSSV over the 6 phases (Baseline1, Training L1-L5 x 10 reps, Baseline2, Test1, Test2, Test3).
%   Fig 1 (per subject, saved for every subject): full timeline + per-level learning curves.
%   Fig 2 (all subjects, NHF row / HF row): thin line per subject, bold group mean; baselines pre->post per
%         level, training reps per level, Test1->Test2->Test3.
%   Fig 3 (is it one subject or a shared change?): subject-level deltas per contrast and group, with
%         n up / n down, the mean, and the mean after dropping the single most influential subject.
% Reuses claude_apply_exclusions / claude_metric_matrices. Writes only to <output_root>/Claude_outputs/tssv_phases/
clear; clc; close all; cfg = config(); r = cfg.output_root;
out = fullfile(r,'Claude_outputs','tssv_phases'); if ~isfolder(fullfile(out,'subjects')), mkdir(fullfile(out,'subjects')); end
f = 'force_vibration_features_clean.mat'; col = 'tssv'; ylab = 'log TSSV';
L = load(fullfile(r,f),'T'); T = claude_apply_exclusions(L.T,f,col);
disp('Phases found in table:'); disp(unique(cellstr(T.phase))');
tf = @(x) log(x + 0./(x>0));
M = claude_metric_matrices(T,col,tf); [nL,nR,nS] = size(M.TR); grp = logical(M.grp(:)); subs = M.subjects;
% Tests: Test3 is fixed-time, so all three tests are shown as TSSV PER MINUTE (total TSSV / (duration/60)).
% Durations from perf_features.mat (Test3 now comes from the core tables like Test1/2).
P = load(fullfile(r,'perf_features.mat'),'T'); P = P.T;
TE = nan(3,nS);
tot = double(T.(col)); for s = 1:nS
    for k = 1:3
        q = strcmp(cellstr(T.subject),subs{s}) & strcmp(cellstr(T.phase),sprintf('Test%d',k));
        p = strcmp(cellstr(P.subject),subs{s}) & strcmp(cellstr(P.phase),sprintf('Test%d',k));
        if any(q) && any(p), TE(k,s) = tf(mean(tot(q),'omitnan') / (mean(P.duration_s(p),'omitnan')/60)); end
    end
end
TE(~isfinite(TE)) = NaN; ylT = [min(TE(:)) max(TE(:))]; ylT = ylT + 0.05*diff(ylT)*[-1 1];
allv = [M.TR(:); M.BL(:)]; yl = [min(allv) max(allv)]; yl = yl + 0.05*diff(yl)*[-1 1];   % common y for everything
CN = [64 96 179]/255; CH = [139 82 168]/255; col2 = {CN,CH}; dark = {CN*.55,CH*.55}; gname = {'NHF','HF'};
lc = lines(5); nm = @(s) strrep(strrep(s,'subject_',''),'_','\_');

%% ---------- Fig 1: every subject ----------
for s = 1:nS
    g = grp(s)+1; fig = figure('Color','w','Position',[60 60 1300 500],'Visible','off');
    ax = subplot(1,2,1); hold(ax,'on'); x0 = 0; tk = []; tl = {};
    seg = @(v,x) plot(ax,x,v,'-o','Color',dark{g},'LineWidth',1.8,'MarkerFaceColor',dark{g},'MarkerSize',5);
    % Baseline1
    xb1 = x0+(1:nL); seg(M.BL(:,1,s)',xb1); tk(end+1) = mean(xb1); tl{end+1} = 'Base1 L1-5'; x0 = xb1(end)+1;
    % Training
    for l = 1:nL
        xr = x0+(1:nR); plot(ax,xr,squeeze(M.TR(l,:,s)),'-o','Color',lc(l,:),'LineWidth',1.8,'MarkerFaceColor',lc(l,:),'MarkerSize',5);
        tk(end+1) = mean(xr); tl{end+1} = sprintf('Train L%d',l); x0 = xr(end)+1;
    end
    xb2 = x0+(1:nL); seg(M.BL(:,2,s)',xb2); tk(end+1) = mean(xb2); tl{end+1} = 'Base2 L1-5'; x0 = xb2(end)+1;
    xt = x0+(1:3); plot(ax,xt,TE(:,s)','-s','Color',dark{g},'LineWidth',1.8,'MarkerFaceColor',dark{g},'MarkerSize',5); tk(end+1) = mean(xt); tl{end+1} = 'Test1-2-3 (per min)';
    set(ax,'XTick',tk,'XTickLabel',tl,'XTickLabelRotation',45,'TickDir','out','Box','off','FontSize',10);
    ylim(ax,[min(yl(1),ylT(1)) max(yl(2),ylT(2))]); xlim(ax,[0 xt(end)+1]); ylabel(ax,ylab); title(ax,'Full timeline (Test1-3 are per-minute values)'); grid(ax,'on');
    ax2 = subplot(1,2,2); hold(ax2,'on');
    for l = 1:nL, plot(ax2,1:nR,squeeze(M.TR(l,:,s)),'-o','Color',lc(l,:),'LineWidth',1.8,'MarkerFaceColor',lc(l,:),'MarkerSize',5); end
    legend(ax2,arrayfun(@(k) sprintf('L%d',k),1:nL,'UniformOutput',false),'Location','best','Box','off');
    set(ax2,'XTick',1:nR,'TickDir','out','Box','off','FontSize',10); ylim(ax2,yl); xlabel(ax2,'Repetition'); ylabel(ax2,ylab);
    title(ax2,'Learning curve per level'); grid(ax2,'on');
    annotation(fig,'textbox',[0 .94 1 .06],'String',sprintf('%s (%s)',nm(subs{s}),gname{g}),'EdgeColor','none','HorizontalAlignment','center','FontSize',14,'FontWeight','bold');
    print(fig,fullfile(out,'subjects',sprintf('%s_trajectory.png',strrep(subs{s},'subject_',''))),'-dpng','-r150'); close(fig);
end

%% ---------- Fig 2: all subjects by group ----------
fig = figure('Color','w','Position',[40 40 1600 850],'Visible','off');
W = [.34 .40 .11]; X = [.05 .05+W(1)+.04 .05+W(1)+W(2)+.08]; Yb = [.55 .08]; H = .33;
for g = 1:2
    idx = find(grp == (g==2))'; c = col2{g}; d = dark{g}; lcol = c+(1-c)*.6;
    % baselines pre->post per level
    ax = axes('Position',[X(1) Yb(g) W(1) H]); hold(ax,'on');
    for l = 1:nL
        xx = (l-1)*3+[1 2];
        for s = idx, plot(ax,xx,[M.BL(l,1,s) M.BL(l,2,s)],'-','Color',lcol,'LineWidth',.8); end
        plot(ax,xx,[nanmean_(M.BL(l,1,idx)) nanmean_(M.BL(l,2,idx))],'-o','Color',d,'LineWidth',3,'MarkerFaceColor',d,'MarkerEdgeColor','w','MarkerSize',7);
    end
    set(ax,'XTick',(0:nL-1)*3+1.5,'XTickLabel',arrayfun(@(k) sprintf('L%d',k),1:nL,'UniformOutput',false),'TickDir','out','Box','off'); ylim(ax,yl); xlim(ax,[0 nL*3+0.5]);
    ylabel(ax,sprintf('%s  (%s, n=%d)',ylab,gname{g},numel(idx))); grid(ax,'on'); set(ax,'XGrid','off'); if g==1, title(ax,'Elastic baselines: pre \rightarrow post (per level)'); end
    % training
    ax = axes('Position',[X(2) Yb(g) W(2) H]); hold(ax,'on');
    for l = 1:nL
        xx = (l-1)*(nR+1)+(1:nR);
        for s = idx, plot(ax,xx,squeeze(M.TR(l,:,s)),'-','Color',lcol,'LineWidth',.8); end
        mu = arrayfun(@(k) nanmean_(M.TR(l,k,idx)),1:nR);
        plot(ax,xx,mu,'-o','Color',d,'LineWidth',3,'MarkerFaceColor',d,'MarkerEdgeColor','w','MarkerSize',6);
    end
    set(ax,'XTick',((0:nL-1)*(nR+1)+(nR+1)/2),'XTickLabel',arrayfun(@(k) sprintf('L%d',k),1:nL,'UniformOutput',false),'TickDir','out','Box','off'); ylim(ax,yl); xlim(ax,[0 nL*(nR+1)]);
    grid(ax,'on'); set(ax,'XGrid','off'); if g==1, title(ax,'Training: 10 reps per level'); end
    % tests
    ax = axes('Position',[X(3) Yb(g) W(3) H]); hold(ax,'on');
    for s = idx, plot(ax,1:3,TE(:,s)','-','Color',lcol,'LineWidth',.8); end
    plot(ax,1:3,arrayfun(@(k) nanmean_(TE(k,idx)),1:3),'-o','Color',d,'LineWidth',3,'MarkerFaceColor',d,'MarkerEdgeColor','w','MarkerSize',7);
    set(ax,'XTick',1:3,'XTickLabel',{'Test1','Test2','Test3'},'TickDir','out','Box','off'); ylim(ax,ylT); xlim(ax,[.5 3.5]); grid(ax,'on'); set(ax,'XGrid','off');
    if g==1, title(ax,'Peg transfer (log TSSV / min)'); end
end
print(fig,fullfile(out,'tssv_all_subjects_6phases.png'),'-dpng','-r200'); close(fig);

%% ---------- Fig 3: one subject or shared change? ----------
D = struct('name',{},'v',{});
D(1).name = 'Baseline: post - pre (mean L1-5)'; D(1).v = squeeze(nanmean_(M.BL(:,2,:),1) - nanmean_(M.BL(:,1,:),1))';
D(2).name = 'Training: last3 - first3 (mean L1-5)'; D(2).v = squeeze(nanmean_(nanmean_(M.TR(:,nR-2:nR,:),2) - nanmean_(M.TR(:,1:3,:),2),1))';
D(3).name = 'Test2 - Test1'; D(3).v = TE(2,:)-TE(1,:);
D(4).name = 'Test3 - Test2'; D(4).v = TE(3,:)-TE(2,:);
D(5).name = 'Test3 - Test1'; D(5).v = TE(3,:)-TE(1,:);
fig = figure('Color','w','Position',[40 40 1500 520],'Visible','off'); R = {};
for k = 1:numel(D)
    ax = subplot(1,numel(D),k); hold(ax,'on'); v = D(k).v(:)';
    for g = 1:2
        idx = find(grp' == (g==2) & isfinite(v)); x0 = g;
        jit = (mod((1:numel(idx))*0.6180339887,1)-.5)*.35;
        plot(ax,x0+jit,v(idx),'o','MarkerFaceColor',col2{g},'MarkerEdgeColor','w','MarkerSize',8);
        if isempty(idx), continue; end
        mu = mean(v(idx)); [~,iw] = max(abs(v(idx)-mu)); rest = v(idx); rest(iw) = []; mu2 = mean(rest);
        plot(ax,x0+[-.3 .3],mu*[1 1],'-','Color',dark{g},'LineWidth',3);
        plot(ax,x0+[-.3 .3],mu2*[1 1],'--','Color',dark{g},'LineWidth',2);
        text(ax,x0,yl2(v),sprintf('%d\\uparrow %d\\downarrow',sum(v(idx)>0),sum(v(idx)<0)),'HorizontalAlignment','center','FontSize',9,'VerticalAlignment','top');
        R(end+1,:) = {D(k).name,gname{g},numel(idx),sum(v(idx)>0),sum(v(idx)<0),mu,mu2,subs{idx(iw)},v(idx(iw))}; %#ok<AGROW>
    end
    plot(ax,[.4 2.6],[0 0],'-','Color',[.7 .7 .7]); title(ax,strrep(D(k).name,'_','\_'),'FontSize',9);
    set(ax,'XTick',1:2,'XTickLabel',gname,'TickDir','out','Box','off'); xlim(ax,[.4 2.6]); if k==1, ylabel(ax,['\Delta ' ylab]); end
end
annotation(fig,'textbox',[0 .93 1 .07],'String','Subject-level change (dots). Solid = group mean, dashed = mean without the most influential subject','EdgeColor','none','HorizontalAlignment','center','FontSize',12);
print(fig,fullfile(out,'tssv_change_consistency.png'),'-dpng','-r200'); close(fig);
Tr = cell2table(R,'VariableNames',{'contrast','group','n','n_up','n_down','mean','mean_without_top','most_influential','its_delta'});
disp(Tr); save(fullfile(out,'tssv_change_consistency.mat'),'Tr');
fprintf('Figures saved to %s\n',out);

function m = nanmean_(x,dim)
    if nargin < 2, dim = find(size(x)~=1,1); if isempty(dim), dim = 1; end, end
    ok = isfinite(x); x(~ok) = 0; n = sum(ok,dim); m = sum(x,dim)./n; m(n==0) = NaN;
end
function y = yl2(v), y = max(v(isfinite(v))); end
