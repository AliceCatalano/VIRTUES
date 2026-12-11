# -*- coding: utf-8 -*-
import os, copy
from pptx import Presentation
from pptx.util import Emu, Pt
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.dml import MSO_THEME_COLOR
from pptx.dml.color import RGBColor
from PIL import Image
from newnums import load
from content import OLD, PH, judge
D=load()
NEWDIR='/home/acatalano/Desktop/Virtues_Data/Analysis_synced/Claude_outputs'
HERE=os.path.dirname(os.path.abspath(__file__))
newf={}
for r,d,f in os.walk(NEWDIR):
    for x in f:
        if x.endswith('.png'): newf.setdefault(x,os.path.join(r,x))
def old(n): return os.path.join(HERE,'old',n)
prs=Presentation('/home/acatalano/Downloads/VIRTUES_analysis_atlas.pptx')
# drop all slides, keep theme/layouts
sl=prs.slides._sldIdLst
for sid in list(sl):
    prs.part.drop_rel(sid.rId); sl.remove(sid)
LAY={l.name:l for l in prs.slide_layouts}
W=prs.slide_width; X0=548640; CW=11064240
RED=RGBColor(0xB0,0x2A,0x2A); GRN=RGBColor(0x2E,0x7D,0x32); AMB=RGBColor(0xB2,0x6A,0x00)

def slide(section,title):
    s=prs.slides.add_slide(LAY['CONTENT'])
    for ph in s.placeholders:
        i=ph.placeholder_format.idx
        if i==100: ph.text=section
        elif i==101: ph.text=title
    return s
def panel(s,x,y,w,h):
    r=s.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE,Emu(x),Emu(y),Emu(w),Emu(h))
    r.adjustments[0]=0.04; r.fill.solid(); r.fill.fore_color.theme_color=MSO_THEME_COLOR.BACKGROUND_2
    r.line.fill.background(); r.shadow.inherit=False
    return r
def text(s,x,y,w,h,items,size=12,head=None,color=None,bullets=True):
    tb=s.shapes.add_textbox(Emu(x),Emu(y),Emu(w),Emu(h)); tf=tb.text_frame; tf.word_wrap=True
    tf.margin_left=tf.margin_right=tf.margin_top=tf.margin_bottom=0
    first=True
    if head:
        p=tf.paragraphs[0]; r=p.add_run(); r.text=head; r.font.bold=True; r.font.size=Pt(size+1); r.font.color.theme_color=MSO_THEME_COLOR.TEXT_1; first=False
        p.space_after=Pt(3)
    for it in items:
        p=tf.paragraphs[0] if first else tf.add_paragraph(); first=False
        p.space_after=Pt(3)
        if isinstance(it,tuple): b,t=it
        else: b,t=None,it
        pre='• ' if bullets else ''
        if b:
            r=p.add_run(); r.text=pre+b+' '; r.font.bold=True; r.font.size=Pt(size); r.font.color.theme_color=MSO_THEME_COLOR.TEXT_1; pre=''
        r=p.add_run(); r.text=pre+t; r.font.size=Pt(size)
        if color: r.font.color.rgb=color
        else: r.font.color.theme_color=MSO_THEME_COLOR.TEXT_1
    return tb
def cap(s,y,t,size=10):
    tb=s.shapes.add_textbox(Emu(X0),Emu(y),Emu(CW),Emu(250000)); tf=tb.text_frame; tf.word_wrap=True
    tf.margin_left=tf.margin_right=tf.margin_top=tf.margin_bottom=0
    r=tf.paragraphs[0].add_run(); r.text=t; r.font.size=Pt(size); r.font.color.theme_color=MSO_THEME_COLOR.TEXT_2
def pic(s,path,x,y,w,h):
    im=Image.open(path); a=im.width/im.height
    if w/h>a: ww,hh=int(h*a),h
    else: ww,hh=w,int(w/a)
    s.shapes.add_picture(path,Emu(x+(w-ww)//2),Emu(y+(h-hh)//2),Emu(ww),Emu(hh))
def lab(s,x,y,t,col):
    tb=s.shapes.add_textbox(Emu(x),Emu(y),Emu(5000000),Emu(200000)); tf=tb.text_frame; tf.word_wrap=False
    tf.margin_left=tf.margin_right=tf.margin_top=tf.margin_bottom=0
    r=tf.paragraphs[0].add_run(); r.text=t; r.font.bold=True; r.font.size=Pt(11); r.font.color.rgb=col
OLDC=RGBColor(0x8A,0x8A,0x8A); NEWC=RGBColor(0x1F,0x4E,0xA8)
def grid(s,names,y0,total_h,cols=None,label_old=True):
    """old row on top, new row below, one column per image name"""
    n=len(names); gap=120000; colw=(CW-gap*(n-1))//n; rowh=(total_h-gap-200000*2)//2
    for r,(src,tag,col) in enumerate((('old','OLD  (atlas, other machine)',OLDC),('new','NEW  (synced data, rerun 2 Dec)',NEWC))):
        yy=y0+r*(rowh+gap+200000)
        lab(s,X0,yy,tag,col)
        for i,nm in enumerate(names):
            p=old(nm) if src=='old' else newf[nm]
            pic(s,p,X0+i*(colw+gap),yy+200000,colw,rowh)
def fmt(v): return '%.3g'%v if abs(v)<100 else '%.0f'%v
def oldstr(o): return ('%s–%s'%(fmt(o[0]),fmt(o[1]))) if isinstance(o,tuple) else fmt(o)
def numline(m,phs,groups=('N','H')):
    out=[]
    for g in groups:
        parts=[]
        for ph in phs:
            if ph in OLD[m][g]:
                o=OLD[m][g][ph]; n=D[(m,g,ph)]['mean']; j=judge(o,n)
                parts.append('%s %s→%s%s'%(ph,oldstr(o),fmt(n),'' if j=='same' else ' ('+j+')'))
            else:
                parts.append('%s –→%s'%(ph,fmt(D[(m,g,ph)]['mean'])))
        out.append('%s: '%('NHF' if g=='N' else 'HF')+';  '.join(parts))
    return out
def dl(m,g,c):
    d=D[(m,g,c)]; return '%d up / %d down, p=%.2g'%(d['up'],d['down'],d['p'])

# ---------------------------------------------------------------- front matter
s=prs.slides.add_slide(LAY['TITLE_DARK'])
for ph in s.placeholders:
    if ph.placeholder_format.idx==100: ph.text='VIRTUES: old vs synchronised data'
    elif ph.placeholder_format.idx==101: ph.text='Atlas companion: every figure of the analysis, before (clock-sync correction) and after, with what changed and what did not'

s=slide('0 Read me first','Bottom line')
panel(s,X0,1417320,CW,4700000)
text(s,731520,1520000,CW-360000,4500000,[
 ('Group-level results did not change.','124 of the 130 numbers quoted in the old atlas are reproduced within rounding (±5 %) by the rerun on the synchronised files; direction, ranking of levels, learning and group conclusions are the same. The 6 that differ are 5–8 % off (Test1 HF duration 98.6 vs 92 s, Test1 collisions NHF 4.3 vs 4.0, Test3 collisions NHF 9.8 vs 9.3, TSSV Baseline1 NHF 0.38 vs 0.40, Test2 fixation duration HF 1.07 vs 1.0, L1 saccade count NHF 25.5 vs 24).'),
 ('The Test1 / Test2 durations are now the atlas ones:','Test1 103 s (NHF) / 99 s (HF), Test2 72 / 63 s (atlas 102/92 and 72/65). The first rerun gave 84 / 73 s because the repo rule took the LAST spacebar press as the start, which is the direction-change press in the early subjects. The rerun now takes the FIRST press (Shimmer connected), with 4 hard-coded exceptions (s02N and s03H Test1, s22N and s25H Test2) that start at the first GSR sample.'),
 ('Why so little change from the sync itself:','the corrections move streams by milliseconds to ~3 s (events −0.7…−3.7 s, audio +8 ms, NIDAQ blocks 100 ms, eye −6 ms). Metrics are averaged over 20–180 s windows, so only edge effects survive. Collision counts: identical (s20N 154 vs 154; training events 1650 NHF / 1314 HF).'),
 ('Collision-locked responses:','pupil (NHF, p = .0035) and the SCL rise (HF, p = .001) are reproduced; saccade (NHF) and SCR (both groups) keep the direction but are now trends (p = .055–.07), weaker than the atlas. Control moments are now fixed (seeded per collision), so these values are reproducible.'),
],size=13)
cap(s,6309359,'Old = figures and numbers in VIRTUES_analysis_atlas.pptx (other machine, 47 subjects).  New = claude_wood_rerun_synced on Virtues_Data_synced, 2 Dec 2026 (second rerun), same scripts, same threshold 0.015, your exclusion lists, Test1/Test2 start = first spacebar press.')

s=slide('0 Read me first','How the comparison was made, and its limits')
panel(s,X0,1417320,5394960,4800000); panel(s,6217920,1417320,5394960,4800000)
text(s,731520,1520000,5030000,4600000,[
 ('OLD','the 171 figures embedded in the atlas (named as the files that made them) and the numbers written on its slides.'),
 ('NEW','the same figure files regenerated into Analysis_synced/Claude_outputs by the same scripts (claude_phase_plots_run, claude_metric_plots_run, claude_collision_*, …), run on Virtues_Data_synced.'),
 ('Layout of every figure slide:','grey OLD row on top, blue NEW row below, one explanation per batch. Batches that need more than one slide have the explanation on the first slide.'),
 ('Numbers:','NEW values come from the rerun log (claude_metric_summary_numbers, subject means). OLD values are only those quoted in the atlas text.'),
],size=12,head='What is compared')
text(s,6400000,1520000,5030000,4600000,[
 ('No old tables here.','Old feature files live on the other machine, so I cannot subtract old from new per subject. The numerical comparison is limited to numbers quoted in the atlas.'),
 ('Subject sets differ slightly:','new uses your exclusion lists (TSSV: 8 subjects, TSSF: 4); n in each figure title shows it (e.g. TSSV NHF n=18 instead of 17 for baselines).'),
 ('Pixel positions of dots can change by chance:','e.g. random jitter in the dot plots. Judge by the means and the counts, which I print in the text.'),
 ('Not rerun:','statistics section (LMMs, SURG-TLX, effects) and Test3 FIR models – they need inputs only on the other machine. Section 7 / 6 of the atlas therefore stays as it is.'),
],size=12,head='Limits')

s=slide('0 Read me first','What was corrected, and what it can touch')
tbl=[('Correction','Size','Can it move…','Verdict'),
 ('Events: time written inside the event text instead of arrival time','START/END were 0.7–3.7 s late','trial window: duration, every per-trial total (collisions, TSSV, TSSF, saccades), SCL/SCR means','≈ −1 s on every Test1/Test2 duration (checked on 40 trials); no effect on conclusions'),
 ('Audio epoch: lowest envelope of (arrival − pc_time) instead of median','+7.7 ms','collision times (±8 ms)','none visible (154 vs 154 collisions in s20N)'),
 ('NIDAQ batch backlog (k × 100 ms, k=0 in ~83 % of trials)','0.1–0.9 s in 17 %','TSSV/TSSF timing vs collisions; totals unaffected','window totals unchanged; time-locked analyses cleaner'),
 ('Eye clock: phone → PC, +6 ms vs NIDAQ; near-duplicate rows removed (s02–s14)','−0.02…−2.2 s (+36.5 s Rachael); 8–19 % rows','fixation / saccade counts and rates, pupil, collision-locked saccades','means within 5 %; collision-locked saccade response slightly stronger'),
 ('GSR: Shimmer hardware counter instead of Bluetooth arrival','0.3–1.7 s stalls','SCR timing relative to collisions; means unchanged','SCL/SCR numbers equal within rounding'),
 ('User exclusion lists (accel/force) applied inside the converter','10 subjects TSSV/TSSF','n in TSSV/TSSF figures','n 17→18, etc.')]
sh=s.shapes.add_table(len(tbl),4,Emu(X0),Emu(1420000),Emu(CW),Emu(4700000)).table
for c,w in enumerate((3000000,1900000,3300000,2864240)): sh.columns[c].width=Emu(w)
for r,row in enumerate(tbl):
    for c,t in enumerate(row):
        cell=sh.cell(r,c); cell.text=t
        for p in cell.text_frame.paragraphs:
            for rn in p.runs: rn.font.size=Pt(10.5); rn.font.bold=(r==0)

# --------------------------------------------------------------- numbers tables
def table_slide(title,rows,cols=('Metric','Group','Phase','Old (atlas)','New','Δ'),sec='0 Numbers'):
    s=slide(sec,title)
    n=len(rows)+1; h=min(4900000,270000*n)
    t=s.shapes.add_table(n,len(cols),Emu(X0),Emu(1400000),Emu(CW),Emu(h)).table
    for c,w in enumerate((2700000,900000,1300000,2200000,2200000,1764240)): t.columns[c].width=Emu(w)
    for c,x in enumerate(cols): t.cell(0,c).text=x
    for r,row in enumerate(rows,1):
        for c,x in enumerate(row[:-1]): t.cell(r,c).text=str(x)
        t.cell(r,len(cols)-1).text=row[-1][0]
    for r in range(n):
        for c in range(len(cols)):
            for p in t.cell(r,c).text_frame.paragraphs:
                for rn in p.runs:
                    rn.font.size=Pt(10); rn.font.bold=(r==0)
                    if r>0 and c==len(cols)-1 and rows[r-1][-1][1]: rn.font.color.rgb=rows[r-1][-1][1]
    return s
LBL={'duration_s':'Completion time (s)','n_collisions':'Collisions (trial; tests /min)','tssv':'TSSV (log)','tssf':'TSSF (log)','scl_mean':'SCL (µS)','scr_freq':'SCR frequency (/min)',
     'pupil_mean_norm':'Pupil (norm.)','gaze_entropy_fixed':'Gaze entropy (bits)','fixation_rate':'Fixation rate (/min)','fixation_mean_dur':'Fixation duration (s)',
     'saccade_count':'Saccade count','saccade_rate':'Saccade rate (/min)','scr_mean_amp_bc':'SCR amplitude (bc)'}
allrows=[]
for m in OLD:
    for g in 'NH':
        for ph,o in OLD[m][g].items():
            n=D[(m,g,ph)]['mean']; j=judge(o,n)
            ref=o if not isinstance(o,tuple) else sum(o)/2
            dd=n-ref
            col=None if j=='same' else (RED if abs(dd)>0.1*abs(ref) else AMB)
            allrows.append((LBL[m],'NHF' if g=='N' else 'HF',PH[ph],oldstr(o),fmt(n),('same' if j=='same' else '%+.3g (%s)'%(dd,j),col)))
for i in range(0,len(allrows),16):
    s=table_slide('Every quoted number: old → new (%d–%d of %d)'%(i+1,min(i+16,len(allrows)),len(allrows)),allrows[i:i+16])
cap(s,6350000,'Red: > 10 % away from the atlas value; amber: 5–10 %; "same" = within rounding. Ranges (a–b) in the atlas are tested against their midpoint ± tolerance.')

# significance changes
sig=[('Collisions Test1→Test2 (per min)','NHF','18 of 23 more, p = .001',dl('n_collisions','N','T2-T1'),('same',None)),
 ('Collisions Test1→Test2 (per min)','HF','16 of 22 more, p = .046',dl('n_collisions','H','T2-T1'),('same',None)),
 ('TSSV Test1→Test2 (per min)','NHF','11 up / 7 down (n.s.)',dl('tssv','N','T2-T1'),('same',None)),
 ('TSSV Test1→Test2 (per min)','HF','10 up / 8 down',dl('tssv','H','T2-T1'),('same',None)),
 ('TSSV Test2→Test3','NHF / HF','15 of 19, 16 of 19 (p ≤ .007)',dl('tssv','N','T3-T2')+'  |  '+dl('tssv','H','T3-T2'),('same',None)),
 ('TSSF Test2→Test3','HF','18 of 21, p = .002',dl('tssf','H','T3-T2'),('same',None)),
 ('TSSF Test2→Test3','NHF','14 of 22, p = .12',dl('tssf','N','T3-T2'),('now p = .039 (was n.s.)',AMB)),
 ('SCR frequency Baseline1→2','NHF','18 of 22 fewer, p = .001',dl('scr_freq','N','B2-B1'),('weaker (p .001→.006)',AMB)),
 ('SCR frequency Test1→Test2','NHF','13 of 20 fewer, p = .06',dl('scr_freq','N','T2-T1'),('trend gone',AMB)),
 ('Completion Test1→Test2','NHF / HF','23 of 24 faster; 20 of 23',dl('duration_s','N','T2-T1')+'  |  '+dl('duration_s','H','T2-T1'),('same / stronger',None)),
 ('SCL Baseline1→2','NHF / HF','17/22 p=.002; 18/22 p<.001',dl('scl_mean','N','B2-B1')+'  |  '+dl('scl_mean','H','B2-B1'),('same',None)),
 ('Pupil Test1→Test2','NHF / HF','22/22; 19/19 lower',dl('pupil_mean_norm','N','T2-T1')+'  |  '+dl('pupil_mean_norm','H','T2-T1'),('same',None)),
 ('Saccade count Baseline1→2','NHF / HF','22 of 23; 21 of 21 lower',dl('saccade_count','N','B2-B1')+'  |  '+dl('saccade_count','H','B2-B1'),('same',None))]
s=slide('0 Numbers','Paired tests quoted in the atlas: what survives')
t=s.shapes.add_table(len(sig)+1,5,Emu(X0),Emu(1350000),Emu(CW),Emu(4400000)).table
for c,w in enumerate((2900000,900000,2300000,3000000,1964240)): t.columns[c].width=Emu(w)
for c,x in enumerate(('Contrast','Group','Old (atlas)','New (rerun)','Change')): t.cell(0,c).text=x
for r,row in enumerate(sig,1):
    for c,x in enumerate(row[:4]): t.cell(r,c).text=x
    t.cell(r,4).text=row[4][0]
for r in range(len(sig)+1):
    for c in range(5):
        for p in t.cell(r,c).text_frame.paragraphs:
            for rn in p.runs:
                rn.font.size=Pt(9.5); rn.font.bold=(r==0)
                if r>0 and c==4 and sig[r-1][4][1]: rn.font.color.rgb=sig[r-1][4][1]
cap(s,6480000,'up/down = number of subjects whose difference is positive / negative; p = Wilcoxon signed-rank on subject means (claude_metric_summary_numbers).')

s=slide('0 Numbers','Test1 / Test2 windows: resolved')
panel(s,X0,1417320,CW,4700000)
text(s,731520,1520000,CW-360000,4500000,[
 ('What the atlas says:','Test1 → Test2: 102 → 72 s (NHF), 92 → 65 s (HF).'),
 ('First rerun (84 → 67 s, 73 → 56 s) was wrong:','the repo rule (safe_trial_window.m) takes the LAST spacebar press before END as the start. In Test1/Test2 the first press (3–10 s after TRIAL_START) is the Shimmer connecting = real start; early subjects pressed again at the direction change of the peg transfer (≈ 25–40 s before END), and s30N pressed by mistake 1.9 s before END. The last-press rule therefore kept only the second half of those trials.'),
 ('Rule used now (temporary copy inside claude_wood_rerun_synced; repo file untouched):','Test1/Test2 start = FIRST press. Four trials where the first press is not the start (checked against the first GSR sample, the moment the Shimmer connected): s02N Test1 and s25H Test2 (no press at all), s03H Test1 (single press 76 s after TRIAL_START) and s22N Test2 (single press at 27.7 s): they start at the first usable GSR sample.'),
 ('Result:','Test1 103 / 99 s, Test2 72 / 63 s (NHF / HF), Test1 → Test2 −31 s (24 of 24 faster) and −35 s (22 of 23). Atlas 102 / 92 and 72 / 65. Baselines, levels and Test3 (fixed 180 s) were never affected.'),
 ('Not caused by the synchronisation:','old and new events give the same windows within −1.2 s under the same rule (checked on 40 Test trials).'),
 ('Still to decide for the thesis:','state the rule (first press = Shimmer connection; later presses ignored). Remaining difference to the atlas: HF Test1 98.6 vs 92 s (+7 %), the other three Test means are within 1 %.'),
],size=12.5)

# --------------------------------------------------------------- metric blocks
sections={'duration_s':'1 Performance','n_collisions':'1 Performance','tssv':'2 Vibration and force','tssf':'2 Vibration and force',
 'scl_mean':'3 Skin conductance','scr_freq':'3 Skin conductance','scr_mean_amp_bc':'3 Skin conductance',
 'pupil_mean_norm':'4 Eye','gaze_entropy_fixed':'4 Eye','fixation_rate':'4 Eye','fixation_mean_dur':'4 Eye','saccade_count':'4 Eye','saccade_rate':'4 Eye'}
NAME={'duration_s':'Completion time','n_collisions':'Collisions','tssv':'TSSV','tssf':'TSSF','scl_mean':'SCL','scr_freq':'SCR frequency','scr_mean_amp_bc':'SCR amplitude',
 'pupil_mean_norm':'Pupil (norm.)','gaze_entropy_fixed':'Gaze entropy','fixation_rate':'Fixation rate','fixation_mean_dur':'Fixation duration','saccade_count':'Saccade count','saccade_rate':'Saccade rate'}
READ={ # hand-written reading per metric: (A baseline/tests, B levels, C per-subject)
'duration_s':(
  ['Training halves the time in both groups and everyone is faster (23 of 23, p = 3e-5): same as the atlas.',
   'Test1/Test2 are ~18 / ~5–9 s shorter than in the atlas (window issue, slide 9). The Test1→Test2 gain shrinks to −17 s (19 of 24 faster, p = .04; HF 18 of 23).',
   'Test3 is 180 s by design (HF mean 178: a few windows are shorter than 180 s).'],
  ['Level lengths are the atlas ones (L1 23/21 s … L4 50/46 s longest, L5 42/40); L5−L1 = +19 s in all 47 subjects who have both.',
   ],
  ['P1 level means, P4 baseline change: same pattern as before. P3 (tests): the new Test1 column has individual subjects near 2–40 s (s30N, s18N, s13H, s19H); that is the window issue.']),
'n_collisions':(
  ['Fewer collisions per trial after training (5.7→3.1 NHF, 5.6→2.9 HF; 18 of 22 and 22 of 22 fewer): unchanged.',
   'Per minute in tests the rise Test1→Test2→Test3 is still there (NHF 4.0→6.7→9.8). HF Test1 is now 5.1 (was 4.5) so the HF rise Test1→Test2 is weaker (+1.2, 16 of 22, p = .07, was p = .046).',
   'Detection itself is unchanged: threshold 0.015, 0.5 s refractory; same count in s20N (154 vs 154).'],
  ['Collisions follow trial length and difficulty: L1 1.5, L2 3.6/3.3, L3 3.2, L4 6.0/5.4 (most), L5 4.8/4.5. New NHF L2/L4 are 3–7 % above the atlas (n 23 vs 22 subjects).'],
  ['P1/P4 same shape. A per-trial rate in P3 is more spread in the new row because Test1 windows are shorter in a few subjects.']),
'tssv':(
  ['Baselines: 0.38→−0.41 NHF, 0.37→−0.42 HF (atlas 0.40/0.37→−0.41/−0.43): ≈ 2.2× less vibration, 16 of 17 and 18 of 19 lower, unchanged.',
   'Test1→Test2 per minute: NHF +0.61 (12 up / 6 down, p = .02) is new; it is most likely produced by the Test1 outlier (log TSSV ≈ −5, probably s30N, 2-s window). Without it the atlas statement "not consistent" holds. HF unchanged (10/8).',
   'Test2→Test3 up in both groups (p = .008 / .0007): unchanged.'],
  ['Follows the level, L1 −1.09/−1.32, L4 0.49/0.41 highest, L5 0.25/0.10: identical to the atlas.'],
  ['P1 identical (see old/new level means). P3: the new Test1 panel contains the −5 outlier (axis now −6…4), which stretches the "change by group" panel to +6.5.']),
'tssf':(
  ['Baselines 5.92→5.01 NHF and 6.03→4.98 HF (atlas 5.92/6.04→5.02/4.98): unchanged.',
   'Test2→Test3: HF up (18 of 21, p = .0024) as before; NHF now 16 of 22, p = .036 (atlas 14 of 22, p = .12): the NHF/HF difference seen in the atlas shrinks.'],
  ['L1 3.6/3.3 lowest, L4 6.76/6.67 highest: unchanged. L5−L1 = +2.7/+2.9 log (21 of 21).'],
  ['P1–P4 same shape; the user exclusion list removes 4 subjects (n 21/22).']),
'scl_mean':(
  ['SCL rises over the session: Baseline 3.6→4.8 (NHF), 4.1→6.5 (HF), same as the atlas (17/22 p = .002 and 18/22 p < .001 → now 17/22 p = .0017, 18/22 p = .0003).',
   'Test1→Test2 +1.41 µS NHF (12 of 19, p = .03), +2.02 HF (18 of 22, p = .001), Test3 higher again: unchanged.'],
  ['Slow drift, not a level effect: L1 3.7/4.5 → L5 4.4/6.2 µS (identical to the atlas), L4 not higher than L3.'],
  ['P1–P4: higher in Baseline2 at every level, drift across levels in HF: same pattern.']),
'scr_freq':(
  ['Baseline1→2 fewer SCRs: 9.2→6.2 (NHF; 18 of 21, p = .006, atlas p = .001), 9.0→7.6 (HF; 14 of 22, n.s.): same direction, a bit weaker.',
   'Test1→Test2 in NHF: atlas 13 of 20 fewer (p = .06); now 9 up / 9 down: the trend is gone. Test3 up in both (p = .001 / .006): unchanged.'],
  ['6–8 per minute at every level; no trend: same.'],
  ['P1–P4 flat/mixed: same.']),
'scr_mean_amp_bc':(
  ['Nothing in the atlas was quoted numerically. New values 0.06–0.10 (baseline-corrected) with no Baseline1→2 or Test1→2 change; Test3 larger (NHF +0.047, 14 of 17, p = .003; HF +0.022, p = .053), matching the atlas statement.'],
  ['Flat across levels (0.062–0.086); a few HF subjects with large responses in L3: same as before.'],
  ['P1–P4: no consistent change, wider spread in HF: same.']),
'pupil_mean_norm':(
  ['Pupil is smaller after training (0.21→0.11 NHF, 0.22→0.14 HF; 17 of 21 / 18 of 20 lower): unchanged.',
   'Test2 below Test1 in every subject (22/22 and 19/19), Test3 partly up again (19 of 22, 16 of 19): unchanged.'],
  ['Falls from L1 0.20 to 0.15/0.16 at L5 in both groups: unchanged.'],
  ['P1–P4 same: lower from L1 to L3–L5, Baseline2 below Baseline1 at every level.']),
'gaze_entropy_fixed':(
  ['Baselines ≈ 2.7 bits (2.73/2.67 → 2.75/2.65, no change); tests 3.4–3.7 bits.',
   'Test1 (NHF 3.48) and Test2 (HF 3.44) are 0.1–0.2 below the atlas range, the Test-window effect again. Test3 HF − Test2 HF = +0.18 bits (14 of 20, p = .005) is new.'],
  ['Follows the level: L1 2.46/2.44, L4 3.09/3.05 highest, L5 2.52/2.51: identical.'],
  ['P1: L4 highest; P2–P4 no consistent change: same.']),
'fixation_rate':(
  ['Baselines NHF 67→75, HF 74→82 per min (atlas 66→72, 73→82). Now Baseline2 > Baseline1 in NHF (15 up / 8 down, p = .03), the atlas called this "not consistent".',
   'Tests 49–52 (NHF), 58–65 (HF), no change: same.'],
  ['Peak at L4 (78 / 93; atlas 77 / 92). HF higher at every level: same.'],
  ['P1: HF above NHF at every level; P2–P4 mixed: same.']),
'fixation_mean_dur':(
  ['Baselines ≈ 1.0 s (NHF) and 0.9 s (HF); NHF slightly shorter after training now significant (−0.11 s, 16 of 23, p = .02, atlas "not consistent").',
   'Tests: NHF 1.27/1.23, HF 1.04/1.08 s vs atlas 1.2 / 1.0: +5–8 %, Test-window effect.'],
  ['Shortest at L4: 0.86 (NHF) / 0.68 s (HF), atlas 0.87 / 0.68; NHF L3 outlier (1.18 s) still there.'],
  ['P1–P4 no consistent change: same.']),
'saccade_count':(
  ['Baselines 72.6→36.5 (NHF), 76.2→37.3 (HF): halves with trial length (22 of 23, 21 of 21 lower): unchanged.',
   'Test3 166 / 184 (atlas 167 / 185): fixed 180 s, not comparable.'],
  ['Follows trial length: L1 25.5/24.7 (atlas 24), L4 67/69, L5 46/47.'],
  ['P1 follows length; P3 Test3 high only through window length; P4 largest drop at L4–L5: same.']),
'saccade_rate':(
  ['Baselines 71.6→80.0 (NHF), 78.0→85.2 (HF) per min (atlas 71→78, 78→87): not consistent (14 up / 9 down, p = .07; 14 / 7, p = .11).',
   'Tests 54–64 per min, no change: same.'],
  ['Highest at L4: 83 / 95.5 per min (atlas 83 / 95): identical.'],
  ['P1: L4 highest; P2–P4 no consistent change: same.'])}
READ['duration_s']=(
  ['Training halves the time in both groups and everyone is faster (23 of 23, p = 3e-5): same as the atlas.',
   'Tests: 103→72 s (NHF) and 99→63 s (HF); atlas 102→72 and 92→65. Test1→Test2 −31 s (24 of 24 faster) and −35 s (22 of 23): the atlas said 23 of 24 and 20 of 23. Only HF Test1 is above the atlas (+7 %).',
   'Test3 is 180 s by design (HF mean 178: a few windows are shorter than 180 s).'],
  ['Level lengths are the atlas ones (L1 23/21 s … L4 50/46 s longest, L5 42/40); L5−L1 = +19 s in all subjects who have both.'],
  ['P1 level means, P4 baseline change and P3 (tests) show the same pattern as the atlas; the Test1 column has no more very short windows.'])
READ['n_collisions']=(
  ['Fewer collisions per trial after training (5.7→3.1 NHF, 5.6→2.9 HF; 18 of 22 and 22 of 22 fewer): unchanged.',
   'Per minute in the tests: NHF 4.3→6.9→9.8, HF 4.4→6.5→7.3 (atlas 4.0→6.6→9.3 and 4.5→6.3→7.3). Test1→Test2 more collisions in 18 of 23 (p = .002) and 16 of 22 (p = .036): the atlas said p = .001 and .046.',
   'Detection itself is unchanged: threshold 0.015, 0.5 s refractory; same count in s20N (154 vs 154).'],
  ['Collisions follow trial length and difficulty: L1 1.5, L2 3.6/3.3, L3 3.2, L4 6.0/5.4 (most), L5 4.8/4.5. New NHF L2/L4 are 3–7 % above the atlas (n 23 vs 22 subjects).'],
  ['P1/P3/P4 same shape as the atlas.'])
READ['tssv']=(
  ['Baselines: 0.38→−0.41 NHF, 0.37→−0.42 HF (atlas 0.40/0.37→−0.41/−0.43): ≈ 2.2× less vibration, 16 of 17 and 18 of 19 lower, unchanged.',
   'Test1→Test2 per minute: NHF +0.39 (11 up / 7 down, p = .06), HF +0.33 (10 / 8, p = .25): exactly the atlas statement "not consistent" (11/7 and 10/8).',
   'Test2→Test3 up in both groups (15 of 19, p = .007; 17 of 19, p = .002): unchanged.'],
  ['Follows the level, L1 −1.09/−1.32, L4 0.49/0.41 highest, L5 0.25/0.10: identical to the atlas.'],
  ['P1 identical (see old/new level means). P3 and P4 have the same shape as before.'])
READ['tssf'][0][1]='Test2→Test3: HF up (18 of 21, p = .003) as before; NHF now 16 of 22, p = .039 (atlas 14 of 22, p = .12): the NHF/HF difference seen in the atlas shrinks. Test1→Test2 no change (p = .82 / .79), as in the atlas.'
READ['scr_freq'][0][1]='Test1→Test2 in NHF: atlas 13 of 20 fewer (p = .06); now 8 up / 11 down (p = .14): the trend is weaker. Test3 up in both (p = .002 / .005): unchanged.'
READ['gaze_entropy_fixed']=(
  ['Baselines ≈ 2.7 bits (2.73/2.67 → 2.75/2.65, no change); tests 3.5–3.7 bits, the atlas value (≈ 3.7).',
   'Test3 − Test2 in HF = +0.11 bits (14 of 20, p = .023): small, new relative to the atlas ("no change").'],
  ['Follows the level: L1 2.46/2.44, L4 3.09/3.05 highest, L5 2.52/2.51: identical.'],
  ['P1: L4 highest; P2–P4 no consistent change: same.'])
READ['fixation_mean_dur'][0][1]='Tests: NHF 1.26/1.24 s, HF 1.00/1.07 s vs atlas 1.2 / 1.0: same (HF Test2 +6 %).'
def metric_block(m):
    sec=sections[m]; nm=NAME[m]
    # A baselines and tests
    s=slide(sec,'%s: baselines and tests, old vs new'%nm)
    grid(s,['%s_baseline.png'%m,'%s_test.png'%m],1350000,3550000)
    panel(s,X0,4950000,CW,1330000)
    lines=numline(m,['B1','B2','T1','T2','T3'])
    text(s,731520,5010000,CW-360000,1250000,[('Old→new means:',lines[0]),('',lines[1])]+[('Reading:',READ[m][0][0])] if False else
         [('Old→new, '+lines[0].split(':')[0],lines[0].split(':',1)[1].strip()),('Old→new, '+lines[1].split(':')[0],lines[1].split(':',1)[1].strip())]+[('',t) for t in READ[m][0]],size=10)
    cap(s,6330000,'phase_plots/%s/%s_baseline.png, %s_test.png  ·  claude_phase_plots_run.m  ·  Tests: per minute for collisions / TSSV / TSSF / SCR; Test3 fixed 180 s'%(m,m,m))
    # B levels
    s=slide(sec,'%s: training levels, old vs new'%nm)
    grid(s,['%s_training_L%d.png'%(m,i) for i in (1,2,3)],1350000,3400000)
    panel(s,X0,4850000,CW,1430000)
    lines=numline(m,['L1','L2','L3','L4','L5'])
    text(s,731520,4900000,CW-360000,1350000,[('Old→new, NHF',lines[0].split(':',1)[1].strip()),('Old→new, HF',lines[1].split(':',1)[1].strip())]+[('',t) for t in READ[m][1]],size=10)
    cap(s,6330000,'phase_plots/%s/%s_training_L1..L3.png (L4, L5 on the next slide)'%(m,m))
    s=slide(sec,'%s: levels L4–L5 (cont.)'%nm)
    grid(s,['%s_training_L%d.png'%(m,i) for i in (4,5)],1350000,4300000)
    cap(s,6000000,'Same explanation as the previous slide. L5−L1 (new): NHF %.3g, HF %.3g; %s | %s'%(D[(m,'N','L5-L1')]['mean'],D[(m,'H','L5-L1')]['mean'],dl(m,'N','L5-L1'),dl(m,'H','L5-L1')),size=11)
    # C per-subject
    s=slide(sec,'%s: per-subject P1–P2, old vs new'%nm)
    grid(s,['%s_P1_level_mean.png'%m,'%s_P2_level_delta_last3_first3.png'%m],1350000,3500000)
    panel(s,X0,4900000,CW,1380000)
    d=[('P1 / P2:','level means (P1) and last-3 minus first-3 repetitions per level (P2).'),
       ('P3 / P4:','next slide: Test1/2/3 per subject (P3), Baseline2 − Baseline1 per level (P4).'),
       ('New counts:','B2−B1: NHF %s | HF %s; T2−T1: NHF %s | HF %s.'%(dl(m,'N','B2-B1'),dl(m,'H','B2-B1'),dl(m,'N','T2-T1'),dl(m,'H','T2-T1')))]+[('',t) for t in READ[m][2]]
    text(s,731520,4950000,CW-360000,1300000,d,size=10)
    cap(s,6330000,'metric_plots/%s/ · claude_metric_plots_run.m · dots = subjects, bars = mean ± SD'%m)
    s=slide(sec,'%s: per-subject P3–P4 (cont.)'%nm)
    grid(s,['%s_P3_test_pre_post.png'%m,'%s_P4_baseline_delta.png'%m],1350000,4400000)
    cap(s,6000000,'Same explanation as the previous slide.',size=11)
for m in ['duration_s','n_collisions','tssv','tssf','scl_mean','scr_freq','scr_mean_amp_bc','pupil_mean_norm','gaze_entropy_fixed','fixation_rate','fixation_mean_dur','saccade_count','saccade_rate']:
    metric_block(m)

# --------------------------------------------------------------- other figure families
s=slide('2 Vibration and force','TSSV, all subjects × 6 phases, old vs new')
grid(s,['tssv_all_subjects_6phases.png','tssv_change_consistency.png'],1350000,3700000)
panel(s,X0,5150000,CW,1130000)
text(s,731520,5200000,CW-360000,1050000,[
 ('Left: every subject in the 6 phases; right: how many subjects go up/down for each change, dashed = mean without the most influential subject.',''),
 ('New counts:','Baseline post−pre NHF 1 up / 16 down (mean −0.78), HF 1/18 (−0.83); Training last3−first3 NHF 10/9, HF 12/8; Test2−Test1 NHF 11/7 (+0.39, without s36N +0.30), HF 10/8 (+0.33); Test3−Test2 NHF 15/4, HF 17/2.'),
 ('Reading:','identical to the atlas, including "Test1→Test2 not consistent".')],size=10.5)
cap(s,6330000,'tssv_phases/ · claude_tssv_all_phases.m (+ 47 single-subject figures in tssv_phases/subjects/)')

s=slide('3 Skin conductance','SCL and SCR in the trial (L4), old vs new')
grid(s,['overview_L4.png'],1350000,4350000)
text(s,X0,5800000,CW,500000,[('Dashed = SCL (left axis), solid = SCR (right axis); thin = subject, bold = mean; grey = first 5 s.','New: the same shape; the log lists many excluded repetitions ("dead", "flat", "tonic below 0"): s02N (L2–L4), s10H (L2–L5), s41H (L3–L4), s34N (flat), s08H L5 reps 5–8. The same sensor failures as in the atlas data-quality slide, so the exclusion is unchanged.')],size=10.5)
cap(s,6330000,'scl_scr_timecourse/overview_L1..L5, inspect_L*_<group>_<highest|lowest> (20 single-subject figures) · claude_scl_scr_timecourse.m')

s=slide('3 Skin conductance','SCR amplitude by repetition (L4), old vs new')
grid(s,['scr_mean_amp_bc_L4_rep_lines.png'],1350000,4350000)
text(s,X0,5800000,CW,500000,[('One line per subject across the 10 repetitions of the level; bold = group mean.','Same flat, noisy picture as before (no learning in SCR amplitude).')],size=10.5)
cap(s,6330000,'scr_rep_lines/ · claude_scr_rep_lines.m; tssv_rep_lines/ has the same plot for TSSV (L1–L5, new only here)')

# collision response
RESP={'Saccade rate':'saccade','Pupil':'pupil','SCL':'scl','SCR':'scr'}
txt={'saccade':('Saccade rate','Burst 0.5–2.5 s after the collision, nothing before. NHF training: median +0.066/s (14 of 23, p = .068) vs atlas +0.10/s (17 of 23, p = .02): same direction, but now only a trend. HF +0.014/s (11 of 21, p = .61; atlas +0.09, p = .45): n.s. in both. Before the collision: p = .83 / .32 → no anticipation.'),
     'pupil':('Pupil','Small dilation 1–3 s after. NHF training +0.043 mm (18 of 23, p = .0035; atlas +0.055, 20 of 23, p = .0002): present but weaker. HF +0.029 mm (16 of 21, p = .079; atlas 13 of 21): a trend. Before the collision: p = .09 / .34.'),
     'scl':('SCL','Tonic level barely moves. HF training +0.019 µS after (19 of 22, p = .001; atlas +0.015, 18 of 22, p = .006): same, but the HF level is also already higher BEFORE the collision (p = .004), so treat with care. NHF none (p = .43): same.'),
     'scr':('SCR','Phasic response 1–5 s after. HF +0.011 µS (15 of 22, p = .072; atlas +0.014, 15 of 22, p = .03): same size, weaker p. NHF +0.014 µS (16 of 23, p = .055; atlas +0.026, 18 of 23, p = .001): half the size, only a trend: the atlas SCR effect is weaker here in both groups.')}
for k in ('saccade','pupil','scl','scr'):
    nm,tx=txt[k]
    s=slide('5 Around collisions','%s: collision vs control, old vs new'%nm)
    grid(s,['%s_training_levels.png'%k],1350000,3800000)
    panel(s,X0,5250000,CW,1030000)
    text(s,731520,5300000,CW-360000,950000,[('Reading (new vs atlas):',tx)],size=10.5)
    cap(s,6330000,'collision_response/%s_training_levels.png (+ %s_phases.png) · claude_collision_response.m · each dot = subject: collision − control moment (control now seeded by the collision itself, so reproducible); next slide: windows before / after the collision'%(k,k))
    s=slide('5 Around collisions','%s: before / after the collision (cont.)'%nm)
    grid(s,['%s_rise_before.png'%k,'%s_rise_after.png'%k],1350000,4400000)
    cap(s,6000000,'Same explanation as the previous slide. Left: change BEFORE the collision (should be ~0: no anticipation); right: change AFTER.',size=11)
s=slide('5 Around collisions','Collision-locked signals and counts (new)')
pic(s,newf['CL_Training_L4.png'],X0,1350000,CW//2-60000,3300000); pic(s,newf['CL_event_counts.png'],X0+CW//2+60000,1350000,CW//2-60000,3300000)
panel(s,X0,4800000,CW,1450000)
text(s,731520,4850000,CW-360000,1350000,[
 ('Left (CL_Training_L4):','average of the signal in −2…+6 s around isolated collisions: saccade rate peaks 0–1 s after, SCR rises 2–4 s after, pupil and SCL almost flat on this raw scale – the atlas description holds on the new data.'),
 ('Right (CL_event_counts):','number of isolated collisions per subject and condition. Counts: Training NHF 1650 events in 23 subjects (atlas figure 1712), HF 1314 (1395): −4 %/−6 %, (not explained; collision detection itself is unchanged, so this is an eye-window effect).'),
 ('The old CL images are not embedded in the atlas,','so no old row; the atlas text (slide 88) is the reference.')],size=10.5)
cap(s,6330000,'collision_locked/ (20 figures) · claude_collision_locked.m')

# scatter, new only
s=slide('1–4 All metrics','Metric vs duration / collisions (new)')
pic(s,newf['tssv_vs_duration.png'],X0,1350000,CW//2-60000,3400000); pic(s,newf['n_collisions_vs_per_trial.png'],X0+CW//2+60000,1350000,CW//2-60000,3400000)
panel(s,X0,4850000,CW,1400000)
text(s,731520,4900000,CW-360000,1300000,[
 ('Left, TSSV vs trial duration:','one dot per subject, rows = pre / training / post, columns = L1–L5 and tests; shows that totals follow duration.'),
 ('Right, collisions per trial vs collisions per trial:','by construction a straight line; the other 12 metrics have the same grid against collisions (per_trial, per_min).'),
 ('Old versions of these grids are not embedded in the atlas,','so they are shown for the new data only. The atlas statement "across subjects r = −0.48…+0.12 between duration and collisions per minute" can be re-checked in collision_scatter/per_min/duration_s_vs_per_min.png.')],size=10.5)
cap(s,6330000,'duration_scatter/ (13 figures), collision_scatter/per_min (13), per_trial (13) · claude_duration_scatter_run.m, claude_collision_scatter_run.m')

s=slide('9 Catalogue','Catalogue of figure folders')
tbl=[('Folder','Files','What it holds','Compared on'),
 ('phase_plots/<metric>/','13 × 7','baseline, test, training L1–L5 line plots','slides per metric'),
 ('metric_plots/<metric>/','13 × 4','P1–P4 per-subject summaries','slides per metric'),
 ('duration_scatter, collision_scatter','13 + 26','metric vs duration / collisions','new only'),
 ('tssv_phases (+ subjects/)','3 + 47','TSSV 6 phases, per subject','one slide'),
 ('tssv_rep_lines, scr_rep_lines','5 + 5','repetition curves','SCR L4 old vs new'),
 ('scl_scr_timecourse','25','SCL/SCR inside trial (+ highest/lowest subjects)','L4 old vs new'),
 ('collision_response','21','collision vs control, 4 signals','4 slides'),
 ('collision_locked','22','collision-locked raw signals, event counts, intensity','new only'),
 ('tss_duration_pairs','—','TSSV/TSSF vs duration: first vs last repetition','new only (no old image embedded)'),
 ('eye/, metric_summary_numbers.mat','—','tables used for slides 5–9','—')]
t=s.shapes.add_table(len(tbl),4,Emu(X0),Emu(1400000),Emu(CW),Emu(3800000)).table
for c,w in enumerate((3300000,1100000,4500000,2164240)): t.columns[c].width=Emu(w)
for r,row in enumerate(tbl):
    for c,x in enumerate(row):
        t.cell(r,c).text=x
        for p in t.cell(r,c).text_frame.paragraphs:
            for rn in p.runs: rn.font.size=Pt(10.5); rn.font.bold=(r==0)

s=slide('10 What is left','Open items')
panel(s,X0,1417320,CW,4700000)
text(s,731520,1520000,CW-360000,4500000,[
 ('1. Collision-response controls:','control moments are now seeded per collision, so these values are reproducible. The old atlas random draw cannot be recovered, so small differences from it remain.'),
 ('2. Window rule for the thesis:','state that Test1/Test2 start at the first press (Shimmer connection); later presses (direction change, mistakes) are ignored; 4 trials use the first GSR sample.'),
 ('3. Statistics section (LMMs, SURG-TLX, effects, Test3 FIR):','not rerun; copy demographics / SURG-TLX / questionnaire inputs from the other machine, then claude_wood_rerun_synced({\'stats\'}).'),
 ('4. Old-vs-new per subject:','copy the old feature tables (perf_features.mat, eye_features_v2.mat, eda_features_v2.mat, force_vibration_features_clean.mat) next to the new ones in Analysis_synced and I can produce subject-level differences and Bland–Altman plots.'),
 ('5. NIDAQ backlog k for s09N–s12H','still unverified; these subjects are in your exclusion list for TSSV/TSSF anyway.'),
 ('6. Git:','commit claude_wood_rerun_synced.m, claude_wood_sync_11_plot_streams.m, claude_wood_check_test_windows.m and FT29125.cal on both machines.'),
],size=12.5)
prs.save('/home/acatalano/Desktop/Virtues_Data/Analysis_synced/VIRTUES_old_vs_synced_atlas.pptx')
print(len(prs.slides))
