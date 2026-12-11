#!/usr/bin/env python3
"""
claude_wood_final_deck.py   (new file; the original deck is NOT touched, a copy with the changes is written next to it)

INPUT   ~/Desktop/Virtues_Data_synced/VIRTUES what happened during training.pptx
OUTPUT  ~/Desktop/Virtues_Data_synced/VIRTUES what happened during training v2.pptx

Needs python-pptx, Pillow, numpy and ffmpeg. Run  claude_wood_final_deck_figures.py  first (it draws fig_collision_phases.png and fig_pupil_rest.png).
Two figures come from MATLAB scripts that YOU run (claude_wood_scl_raw_by_phase.m, claude_wood_collisions_by_orientation.m): if their png is
missing the corresponding change is simply skipped and printed, so this script can be run again after they exist.

WHAT IT CHANGES (numbers are the slide numbers of the ORIGINAL deck)
  1. COLOURS. Slides 5 and 7 (learning curves) were blue/pink: every blue pixel is turned into the blue of slide 4 (#2a63be) and every pink one into
     its purple (#8e3fa0). This is done on the picture itself: a pixel is a mixture of white and one of the two old colours, so the same mixture of
     white and the new colour replaces it (anti-aliased edges and pale error bars keep their transparency). Black text and grey lines are not touched.
     Slides 11 and 13 (panels from MATLAB, blue/purple of a slightly different tone) get the same treatment.
  2. NEW SLIDE after 7: collisions per trial and the orientation of the shape (collisions_by_orientation.png, from MATLAB).
  3. SLIDE 9: stays "SCL minus own rest"; only the colours change (claude_wood_scl_raw_by_phase.m is no longer used).
  4. SLIDE 10: three figures side by side: pupil in the peg-transfer tests (existing), raw pupil at the two rests (new), SCR per minute in the two
     elastic baselines (existing figure of the atlas).
  5. SLIDE 11: the SCL panel is cut out. NEW SLIDE after it: saccade, pupil and SCR before / during / after training (fig_collision_phases.png).
  6. SLIDE 12: the SCL panel is cut out too (same reason: SCL is not a collision response).
  7. NEW SLIDE after 12: the video of a real trial with the collision kind marked on every collision (level_L4.mp4 cut to 30 s and compressed).
  8. SLIDE 13: the SCL panel is cut out.
"""
import os, copy, subprocess, csv
import numpy as np
from PIL import Image
from pptx import Presentation
from pptx.util import Emu

HOME = os.path.expanduser("~")
SRC = HOME + "/Desktop/Virtues_Data_synced/VIRTUES what happened during training.pptx"
DST = HOME + "/Desktop/Virtues_Data_synced/VIRTUES what happened during training v2 claude build.pptx"   # never the file you edit by hand
AN = HOME + "/Desktop/Virtues_Data/Analysis_synced"
FINAL = AN + "/claude_wood_final"
TMP = os.environ.get("CLAUDE_TMP", "/tmp/claude_wood_final_tmp")
os.makedirs(TMP, exist_ok=True)

# ------------------------------------------------------------------ colour helpers
def hexrgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)

NEW_NHF, NEW_HF = hexrgb("#2a63be"), hexrgb("#8e3fa0")

def recolour(path_in, path_out, mapping):
    """mapping = [(old_rgb, new_rgb), ...]. Every pixel is p = 255 - a*(255 - old) for some a in 0..1 (old colour mixed with white);
    it becomes 255 - a*(255 - new). A pixel is assigned to the old colour whose 'depth' direction (255 - colour) is closest."""
    im = np.asarray(Image.open(path_in).convert("RGB"), float)
    d = 255.0 - im
    out = im.copy()
    D = np.array([255.0 - np.array(o, float) for o, _ in mapping])
    Dn = D / np.linalg.norm(D, axis=1, keepdims=True)
    mag = np.linalg.norm(d, axis=2)
    cos = np.einsum("hwc,kc->hwk", d / np.maximum(mag, 1e-9)[..., None], Dn)
    best = cos.argmax(axis=2)
    ok = (mag > 12) & (cos.max(axis=2) > 0.985)
    for k, (o, n) in enumerate(mapping):
        a = np.clip((d @ D[k]) / (D[k] @ D[k]), 0, 1)
        newp = 255.0 - a[..., None] * (255.0 - np.array(n, float))
        sel = ok & (best == k)
        out[sel] = newp[sel]
    Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8)).save(path_out)

def cut_panels(path_in, path_out, top, keep_cols):
    """crop the top rows away and keep only the listed column ranges (the SCL panel is left out)"""
    im = Image.open(path_in).convert("RGB")
    parts = [im.crop((a, top, b, im.height)) for a, b in keep_cols]
    W = sum(p.width for p in parts)
    res = Image.new("RGB", (W, parts[0].height), "white")
    x = 0
    for p in parts:
        res.paste(p, (x, 0))
        x += p.width
    res.save(path_out)
    return res.size


from PIL import ImageDraw, ImageFont
def pil_bracket(path, x1, x2, y, label, color=(20, 33, 61), fs=40, leg=None, lw=None):
    """draw a square bracket (legs pointing down) from x1 to x2 at height y on the png and write the label above it"""
    im = Image.open(path).convert("RGB")
    d = ImageDraw.Draw(im)
    leg = leg or int(fs * 0.45); lw = lw or max(2, int(fs / 14))
    d.line([(x1, y + leg), (x1, y), (x2, y), (x2, y + leg)], fill=color, width=lw)
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", fs if label.startswith("*") else int(fs * 0.8))
    w = d.textlength(label, font=font)
    d.text(((x1 + x2) / 2 - w / 2, y - fs * 1.15), label, fill=color, font=font)
    im.save(path)

# ------------------------------------------------------------------ pptx helpers
prs = Presentation(SRC)
SL = list(prs.slides)                      # original slides, original numbering
S = {i + 1: s for i, s in enumerate(SL)}

def pic_of(slide, n=0):
    return [sh for sh in slide.shapes if sh.shape_type == 13][n]

def put_picture(slide, old, path, left=None, top=None, width=None, height=None):
    """new picture at the place of `old` (or the given box), same z-order; the old one is removed"""
    l, t = (old.left, old.top) if left is None else (left, top)
    w, h = (old.width, old.height) if width is None else (width, height)
    new = slide.shapes.add_picture(path, l, t, w, h)
    old._element.addprevious(new._element)
    old._element.getparent().remove(old._element)
    return new

def fit(path, box_w, box_h):
    w, h = Image.open(path).size
    s = min(box_w / w, box_h / h)
    return int(w * s), int(h * s)

def set_paras(shape, texts):
    """keep the formatting of the existing paragraphs/runs, replace their text (one string per paragraph)"""
    tf = shape.text_frame
    paras = tf.paragraphs
    for i, p in enumerate(paras):
        if i < len(texts):
            runs = p.runs
            runs[0].text = texts[i]
            for r in runs[1:]:
                r._r.getparent().remove(r._r)
        else:
            p._p.getparent().remove(p._p)

def text_shape(slide, startswith):
    for sh in slide.shapes:
        if sh.has_text_frame and sh.text_frame.text.startswith(startswith):
            return sh
    raise KeyError(startswith)

def new_slide_like(template, after_slide):
    """empty slide on the same layout and background as `template`, with copies of its non-picture shapes; placed after `after_slide`"""
    ns = prs.slides.add_slide(template.slide_layout)
    for sh in list(ns.shapes):
        sh._element.getparent().remove(sh._element)
    bg = template._element.cSld.find("{http://schemas.openxmlformats.org/presentationml/2006/main}bg")
    if bg is not None:
        ns._element.cSld.insert(0, copy.deepcopy(bg))
    for sh in template.shapes:
        if sh.shape_type != 13:
            ns.shapes._spTree.append(copy.deepcopy(sh._element))
    lst = prs.slides._sldIdLst
    ids = list(lst)
    el = ids[-1]
    lst.remove(el)
    anchor = [e for e in lst if int(e.get("id")) == after_slide.slide_id][0]
    anchor.addnext(el)
    return ns

def drop(slide, names):
    for sh in list(slide.shapes):
        if sh.name in names:
            sh._element.getparent().remove(sh._element)

todo = []

# ------------------------------------------------------------------ 1. colours: slides 5 and 7, and the blue/purple of 11 and 13
BLUE_OLD, PINK_OLD = (55, 138, 221), (212, 83, 126)
for n in (5, 7):
    sl = S[n]
    p = pic_of(sl)
    src = os.path.join(TMP, "s%d_old.png" % n)
    open(src, "wb").write(p.image.blob)
    dst = os.path.join(TMP, "s%d_new.png" % n)
    recolour(src, dst, [(BLUE_OLD, NEW_NHF), (PINK_OLD, NEW_HF)])
    put_picture(sl, p, dst)

def recolour_panels(n, top, keep_cols, out):
    """slides 11, 12, 13: write the image without its SCL panel; 11 and 13 also get the exact colours of slide 4"""
    sl = S[n]
    p = pic_of(sl)
    a = os.path.join(TMP, "s%d_orig.png" % n)
    open(a, "wb").write(p.image.blob)
    b = os.path.join(TMP, "s%d_noscl.png" % n)
    cut_panels(a, b, top, keep_cols)
    if n in (11, 13):
        recolour(b, out, [((64, 96, 179), NEW_NHF), ((139, 82, 168), NEW_HF)])
    else:
        Image.open(b).save(out)
    return p, out

# ------------------------------------------------------------------ slide 4: bars with significance brackets (redrawn from the data)
f4 = FINAL + "/sig_bars_before_after.png"
if os.path.isfile(f4):
    p4 = pic_of(S[4])
    put_picture(S[4], p4, f4)
    set_paras(text_shape(S[4], "In each pair"), ["Light bar = before training, solid bar = after. Brackets: paired t-test, or signed-rank (†) where the differences are not normal; FDR over 12 measures. *** p < .001, n.s. = not significant."])
else:
    todo.append("slide 4 NOT changed: run claude_wood_significance_figures.py")

# ------------------------------------------------------------------ 5/6. slide 11 (and its new companion), slide 12, slide 13: SCL panel out
p, f = recolour_panels(11, 40, [(0, 1031), (1536, 2002)], os.path.join(TMP, "s11_new.png"))
if os.path.isfile(FINAL + "/sig_collision_training.png"):
    f = FINAL + "/sig_collision_training.png"          # redrawn with the analysis-window brackets
w, h = fit(f, 10200000, 3150000)
put_picture(S[11], p, f, (prs.slide_width - w) // 2, p.top, w, h)

p, f = recolour_panels(12, 40, [(0, 1124), (1675, 2157)], os.path.join(TMP, "s12_new.png"))
w, h = fit(f, 10566400, 3181350)
put_picture(S[12], p, f, (prs.slide_width - w) // 2, p.top, w, h)
set_paras(text_shape(S[12], "8,460 collisions"), ["8,460 collisions from the accelerometer, grouped into four kinds (PCA, k-means). Collisions of Training, HF and NHF pooled. SCL not shown (slow signal). Atlas slides 80–85."])

p, f = recolour_panels(13, 0, [(0, 1032), (1536, 2002)], os.path.join(TMP, "s13_new.png"))
w, h = fit(f, 10566400, 2584450)
put_picture(S[13], p, f, (prs.slide_width - w) // 2, p.top, w, h)
set_paras(text_shape(S[13], "Pupil and SCL"), ["Pupil", "no clear difference"])
foot = text_shape(S[13], "Blue = NHF")
t = foot.text_frame.text
set_paras(foot, [t.replace("14/12 skin.", "14/12 skin. SCL not shown (slow signal).") if "SCL not shown" not in t else t])

set_paras(text_shape(S[11], "Solid = collisions"), ["Solid = collisions, dotted = 7 s before the trial start (change from the reference window). Brackets = analysis window; stars = after minus control vs 0, not corrected. Blue = NHF, purple = HF."])
# ------------------------------------------------------------------ 5. new slide after 11: before / during / after training
f = FINAL + "/sig_collision_phases.png"
if not os.path.isfile(f):
    f = FINAL + "/fig_collision_phases.png"
if os.path.isfile(f):
    ns = new_slide_like(S[11], S[11])
    set_paras(text_shape(ns, "AROUND COLLISIONS"), ["AROUND COLLISIONS · BEFORE, DURING AND AFTER TRAINING"])
    ttl = ns.shapes.title
    set_paras(ttl, ["Eyes reacted early; the skin response came with training"])
    ttl.width = Emu(11379200)
    w, h = fit(f, 7300000, 4400000)
    ns.shapes.add_picture(f, 812800, 1650000, w, h)
    boxes = [sh for sh in ns.shapes if sh.has_text_frame and sh.text_frame.text[:2] in ("1 ", "2 ", "3 ", "HF")]
    texts = [["1 · Saccades", "jump before training in both groups (p = .02 NHF, .02 HF) and in Training (p = .009, .001)"],
             ["2 · Pupil", "no consistent bump (only HF in Baseline2 dips, p = .011 uncorrected)"],
             ["3 · Skin (SCR)", "little before training (p = .94 NHF, .50 HF); peak ≈ 3 s in Training (p = .048, .018)"],
             ["After training", "few collisions in Baseline2 (SCR: 46 NHF, 32 HF): nothing conclusive"]]
    for k, (b_, tx) in enumerate(zip(boxes, texts)):
        set_paras(b_, tx)
        b_.left, b_.top, b_.width, b_.height = Emu(8400000), Emu(1700000 + k * 1080000), Emu(2980000), Emu(960000)
    set_paras(text_shape(ns, "Solid = collisions"), ["Solid = collisions, dotted = control; mean ± SE. Brackets = analysis window, stars = after minus control vs 0 per group, not corrected. Blue = NHF, purple = HF."])
else:
    todo.append("fig_collision_phases.png missing: run claude_wood_final_deck_figures.py")

# ------------------------------------------------------------------ 9. slide 9: kept as SCL minus own rest, only recoloured
p = pic_of(S[9])
a9 = os.path.join(TMP, "s9_old.png"); b9 = os.path.join(TMP, "s9_new.png")
open(a9, "wb").write(p.image.blob)
recolour(a9, b9, [(BLUE_OLD, NEW_NHF), (PINK_OLD, NEW_HF)])
# brackets (pixel positions measured on this picture: ticks at x = 140, 332, 520, 708, 896, 1084; y axis 0 at 647, 4.5 at 10)
# p_fdr of claude_wood_stats_clean, scl_mean_bc: Baseline1 vs Baseline2 NHF .0008, HF .0003 (***); Test1 vs Test2 HF .0005 (***), NHF .078 (n.s.)
pil_bracket(b9, 140, 708, 123, "***", fs=30)
pil_bracket(b9, 332, 896, 59, "HF ***   NHF n.s.", fs=30)
put_picture(S[9], p, b9)
set_paras(text_shape(S[9], "SCL minus"), ["SCL minus each subject’s rest, same subjects in every phase. Brackets: paired t-tests (differences normal), FDR-corrected. HF vs NHF gap not significant (smallest p = .29). Atlas slides 12–13."])

# ------------------------------------------------------------------ 10. slide 10: three figures
S10 = S[10]
f_rest = FINAL + "/sig_pupil_rest.png"
if not os.path.isfile(f_rest):
    f_rest = FINAL + "/fig_pupil_rest.png"
f_scr = AN + "/Claude_outputs/phase_plots/scr_freq/scr_freq_baseline.png"
if os.path.isfile(f_rest) and os.path.isfile(f_scr):
    old = pic_of(S10)
    f_pt = os.path.join(TMP, "s10_pupil_tests.png")
    open(f_pt, "wb").write(old.image.blob)
    # pupil in the tests: Test1 vs Test2, p_fdr of peg__within_*.csv pupil_mean_norm (6e-6 NHF, 7e-6 HF)
    pil_bracket(f_pt, 426, 682, 100, "***†", fs=40);  pil_bracket(f_pt, 1435, 1690, 100, "***", fs=40)
    f_scr2 = os.path.join(TMP, "s10_scr_sig.png")
    Image.open(f_scr).convert("RGB").save(f_scr2)
    # SCR per minute: Baseline1 vs Baseline2, p_fdr of baseline__within_*.csv scr_freq: NHF .0038 (**), HF not significant
    pil_bracket(f_scr2, 490, 873, 150, "**", fs=40);  pil_bracket(f_scr2, 1498, 1882, 150, "n.s.", fs=40)
    f_scr = f_scr2
    boxes = {sh.text_frame.text.split("\n")[0]: sh for sh in S10.shapes if sh.has_text_frame and sh.text_frame.text.startswith(("Pupil after", "Pupil at rest", "Skin responses"))}
    # slide 10 = the two pupil figures side by side, each with its box
    W = 5200000
    for x, fp, key in [(819150, f_pt, "Pupil after training"), (6172200, f_rest, "Pupil at rest")]:
        w, h = fit(fp, W, 2500000)
        S10.shapes.add_picture(fp, x + (W - w) // 2, 1900000, w, h)
        boxes[key].left, boxes[key].width, boxes[key].top = Emu(x), Emu(W), Emu(4600000)
    set_paras(S10.shapes.title, ["Pupils shrink over time"])
    set_paras(text_shape(S10, "Pupil normalised"), ["Brackets: paired t-test (HF), signed-rank † (NHF, differences not normal), FDR-corrected; rests: signed-rank, not corrected. *** p < .001, ** p < .01. Synced atlas, slides 34, 42–43 and 110."])
    pr = boxes["Pupil at rest"]
    set_paras(pr, ["Pupil at rest", "smaller at the final rest than the first (median −0.13 mm NHF, −0.17 mm HF), unrelated to improvement"])
    skin = boxes["Skin responses"]
    old._element.getparent().remove(old._element)
    # new slide after 10 = skin responses per minute in the two elastic baselines
    ns = new_slide_like(S10, S10)
    set_paras(ns.shapes.title, ["Skin responses thin out over time"])
    for sh in list(ns.shapes):
        if sh.has_text_frame and sh.text_frame.text.startswith(("Pupil after", "Pupil at rest")):
            sh._element.getparent().remove(sh._element)
    w, h = fit(f_scr, 6667500, 3300000)
    ns.shapes.add_picture(f_scr, (prs.slide_width - w) // 2, 1750000, w, h)
    for sh in ns.shapes:
        if sh.has_text_frame and sh.text_frame.text.startswith("Skin responses\n"):
            set_paras(sh, ["Skin responses", "fewer per minute from Baseline1 to Baseline2 (NHF 9.2 → 6.2, HF 9.0 → 7.6)"])
            sh.left, sh.width, sh.top, sh.height = Emu((prs.slide_width - 6667500) // 2), Emu(6667500), Emu(5000000), Emu(750000)
    skin._element.getparent().remove(skin._element)
    set_paras(text_shape(ns, "Brackets:"), ["SCR frequency per minute at each level of the two elastic baselines. Thin lines = people, bold = group mean. Bracket: Baseline1 vs Baseline2, paired t-test (differences normal), FDR-corrected (** p < .01). Synced atlas, slide 34."])
else:
    todo.append("slide 10 NOT changed: figures missing")

# ------------------------------------------------------------------ 2. new slide after 7: collisions and orientation
f = FINAL + "/collisions_by_orientation.png"
if os.path.isfile(f):
    ns = new_slide_like(S[5], S[7])
    for sh in list(ns.shapes):                      # keep only the kicker, the title and the footnote of slide 5
        keep = sh.is_placeholder or (sh.has_text_frame and sh.text_frame.text.startswith(("BEHAVIOUR", "Mean ± SE")))
        if not keep:
            sh._element.getparent().remove(sh._element)
    set_paras(text_shape(ns, "BEHAVIOUR"), ["BEHAVIOUR · DURING TRAINING"])
    set_paras(ns.shapes.title, ["Collisions per trial, by the orientation of the shape"])
    w, h = fit(f, 10566400, 4350000)
    ns.shapes.add_picture(f, (prs.slide_width - w) // 2, 1700000, w, h)
    set_paras(text_shape(ns, "Mean ± SE"), ["Top: a line joins only repetitions with the same orientation. Bottom: mean over the repetitions of that orientation. p = Friedman test across orientations (uncorrected). Orientation is not randomised: it is also a moment of the training and a position on the board."])
else:
    todo.append("collisions-by-orientation slide NOT added: run claude_wood_collisions_by_orientation.m in MATLAB, then run this script again")

# ------------------------------------------------------------------ 7. video slide after 12
src_mp4 = AN.replace("Analysis_synced", "Analysis") + "/claude_wood_video/level_L4.mp4"
clip = os.path.join(TMP, "types_clip.mp4")
poster = os.path.join(TMP, "types_poster.png")
if os.path.isfile(src_mp4):
    if not os.path.isfile(clip):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "14", "-t", "30", "-i", src_mp4, "-c:v", "libx264", "-crf", "27", "-preset", "medium",
                        "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "64k", clip], check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "4.3", "-i", clip, "-frames:v", "1", poster], check=True)
    ns = new_slide_like(S[12], S[12])
    set_paras(text_shape(ns, "AROUND COLLISIONS"), ["AROUND COLLISIONS · THE FOUR KINDS IN A REAL TRIAL"])
    set_paras(ns.shapes.title, ["What the four kinds look like in a real trial"])
    set_paras(text_shape(ns, "8,460 collisions"), ["One demonstration recording (level 4, repetition 1, 30 s). Side panels: signals of each tool. Colour = kind of collision. Press play."])
    vw, vh = fit(poster, 10566400, 2800000)
    ns.shapes.add_movie(clip, (prs.slide_width - vw) // 2, 1700000, vw, vh, poster_frame_image=poster, mime_type="video/mp4")
    boxes = [sh for sh in ns.shapes if sh.has_text_frame and sh.text_frame.text.startswith(("Strong", "Weak", "Slow", "High"))]
    for b in boxes:
        b.top = Emu(1700000 + vh + 170000)
else:
    todo.append("video slide NOT added: %s not found" % src_mp4)

# ================================================================== NEW "TESTS" SLIDES (explain what was tested, n, variables, result)
from pptx.dml.color import RGBColor
from pptx.util import Pt
INK_RGB = RGBColor(0x14, 0x21, 0x3D)

def stat_slide(after, kicker, title, fig, boxes, foot, fig_h=2750000, fig_w=10300000):
    """slide with the look of slide 11: kicker, title, a figure, four boxes (what was tested / subjects / variables / result), footnote"""
    ns = new_slide_like(S[11], after)
    set_paras(text_shape(ns, "AROUND COLLISIONS"), [kicker])
    ttl = ns.shapes.title
    set_paras(ttl, [title])
    ttl.width = Emu(11379200)
    w, h = fit(fig, fig_w, fig_h)
    ns.shapes.add_picture(fig, (prs.slide_width - w) // 2, 1560000, w, h)
    bx = [sh for sh in ns.shapes if sh.has_text_frame and not sh.is_placeholder and sh.text_frame.text[:2] in ("1 ", "2 ", "3 ", "HF")]
    bx.sort(key=lambda b: b.left)
    for b, (lead, tx) in zip(bx, boxes):
        set_paras(b, [lead, tx])
        b.top, b.height = Emu(4380000), Emu(1820000)
        for r in b.text_frame.paragraphs[0].runs:
            r.font.color.rgb = INK_RGB
        for p_ in b.text_frame.paragraphs[1:]:
            for r in p_.runs:
                r.font.size = Pt(10)
    set_paras(text_shape(ns, "Solid = collisions"), [foot])
    return ns

def table_slide(after, kicker, title, header, rows, widths, foot, font=9.5, top=1560000, row_h=300000):
    """slide with a native table (navy header, light rows) under the kicker and title of slide 11"""
    ns = new_slide_like(S[11], after)
    set_paras(text_shape(ns, "AROUND COLLISIONS"), [kicker])
    ttl = ns.shapes.title
    set_paras(ttl, [title]);  ttl.width = Emu(11379200)
    for sh in list(ns.shapes):
        if sh.has_text_frame and not sh.is_placeholder and sh.text_frame.text[:2] in ("1 ", "2 ", "3 ", "HF"):
            sh._element.getparent().remove(sh._element)
    total = sum(widths)
    W = 10883392
    gs = ns.shapes.add_table(len(rows) + 1, len(header), Emu(812800), Emu(top), Emu(W), Emu(row_h * (len(rows) + 1)))
    tb = gs.table
    for j, wd in enumerate(widths):
        tb.columns[j].width = Emu(int(W * wd / total))
    for i in range(len(rows) + 1):
        tb.rows[i].height = Emu(row_h)
        for j in range(len(header)):
            c = tb.cell(i, j)
            c.text = header[j] if i == 0 else str(rows[i - 1][j])
            c.margin_left = c.margin_right = Emu(60000); c.margin_top = c.margin_bottom = Emu(20000)
            c.fill.solid()
            c.fill.fore_color.rgb = INK_RGB if i == 0 else (RGBColor(0xF1, 0xF1, 0xF6) if i % 2 else RGBColor(0xFF, 0xFF, 0xFF))
            for p_ in c.text_frame.paragraphs:
                for r in p_.runs:
                    r.font.size = Pt(font); r.font.bold = (i == 0); r.font.color.rgb = RGBColor(255, 255, 255) if i == 0 else INK_RGB
    set_paras(text_shape(ns, "Solid = collisions"), [foot])
    return ns

F = FINAL
# ---- after slide 13 (Test3): map of all tests, then the Test3 table (inserted second so it comes first)
table_slide(S[13], "WHAT WE TESTED · THE WHOLE STUDY", "One table with every family of tests",
    ["Question", "Test", "Subjects", "Tests", "p < .05", "after correction"],
    [["Before vs after training, elastic (12 measures)", "paired t-test, or signed-rank if not normal (7 of 24)", "47 (NHF 22–24, HF 23)", 24, 20, "20 (FDR)"],
     ["Before vs after, peg transfer (12 measures)", "paired t-test, or signed-rank if not normal (8 of 24)", "47", 24, 6, "5 (FDR)"],
     ["HF vs NHF at baseline and in the peg tests", "rank-sum (normality not assessed), before / after / change", "47", 72, 4, "0 (FDR)"],
     ["Differences between levels 1–5", "omnibus and pairwise, pooled and per group", "47", 180, 121, "117 (FDR)"],
     ["HF vs NHF at each level, and on the change between levels", "rank-sum (normality not assessed)", "43–47", 108, 14, "8 (FDR, within outcome)"],
     ["Haptic × level and haptic × repetition, training", "mixed models, classic / robust", "47", 60, "13 / 4", "8 classic / 0 robust (FDR)"],
     ["Time effects in transfer; three-way interaction (SCR amplitude)", "mixed models, classic / robust", "47", 26, "4", "transfer 2 classic / 0 robust (FDR); three-way 2 of 2, also robust"],
     ["HF vs NHF, 11 measures × 5 phases", "Welch t-test or rank-sum by normality; Cohen's d", "47, 15–24 per group", 54, 2, "not corrected"],
     ["Learning within an orientation; identical shape", "slope per person; paired", "38–47", 28, "13", "not corrected"],
     ["Collision response vs control (4 signals × 6 conditions × 2 groups)", "signed-rank, after − control", "11–23 per group", 48, 9, "not corrected"],
     ["Response by kind of collision", "signed-rank; Friedman", "13–38", 20, 5, "3 (FDR over 16)"],
     ["Test3: collision responses, feedback swap", "signed-rank, mixed models", "15–46", 50, 10, "3 (FDR, primary)"],
     ["SCL by phase; pupil at the rests; force per duration", "rank-sum; signed-rank", "42–47", 21, 3, "not corrected"]],
    [3.6, 2.6, 1.6, 0.6, 0.7, 1.9],
    "Counts are the rows of the result tables (claude_wood_csv, claude_wood_learning, claude_wood_control). Test chosen by normality where checked (claude_wood_choose_tests.py). Level differences and mixed models were not re-chosen. Some tests overlap.",
    font=8.5, top=1700000, row_h=282000)

t3 = [["Is there a response above chance? (vs random quiet moments)", "Saccade-rate change", 39, "+0.40 /s [0.26, 0.54]", "< .001", ".001"],
      ["", "Gaze dispersion (earlier measure)", 39, "+11.4 px [5.9, 16.9]", ".0001", ".002"],
      ["", "Pupil", 39, "+0.019 mm [0.003, 0.035]", ".023", ".12"],
      ["", "Skin (driver, 1–4 s)", 38, "+0.035 [−0.02, 0.09]", ".24", ".51"],
      ["By group (response above chance)", "Saccade rate: NHF, feedback ON", 20, "+0.49", "< .001", ""],
      ["", "Saccade rate: HF, feedback OFF", 19, "+0.31", ".003", ""],
      ["HF (off) minus NHF (on)", "Saccade, pupil, skin, skin–pupil coupling", "34–39", "all CIs include 0", ".53 – .96", "≥ .85"],
      ["", "Collisions per minute (all subjects)", 46, "−2.45 [−6.07, 1.17]", ".18", ".44"],
      ["Test3 minus Test2, HF − NHF", "Skin, pupil", "28–31", "CIs include 0", ".74 – .93", "≥ .86"],
      ["Loudness of the collision → skin", "log audio intensity, by group", 42, "+0.06 [−0.02, 0.13]", ".14", ".44"],
      ["Time in the trial → skin", "slope with time", 42, "−0.21 [−0.33, −0.08]", ".002", ".017"]]
table_slide(S[13], "AROUND COLLISIONS · TEST3, FEEDBACK SWAPPED", "Test3: collisions trigger responses; the groups do not differ",
    ["Question", "Measure / test", "Subjects", "Estimate [95 % CI]", "p", "p (FDR)"], t3, [3.2, 3.2, 0.9, 2.2, 0.9, 0.9],
    "Subjects: 47 in Test3 (NHF feedback ON, HF OFF); fewer where eye or skin data were unusable. Collisions per minute NHF 9.8, HF 7.3 (rank-sum p = .27). Gaze dispersion is not one of our final measures.",
    font=10, top=1560000, row_h=330000)

# ---- after slide 12 (kinds): statistics of the kinds
f = F + "/fig_stat_kinds.png"
stat_slide(S[12], "AROUND COLLISIONS · KINDS", "Only strong collisions give a response on their own", f,
    [("What was tested", "Each collision of Training got a kind from its accelerometer spectrum. Per person, the median response (after − control) of each kind, tested against 0 (signed-rank). 16 tests, FDR."),
     ("Subjects", "37–38 people for strong, weak and high-frequency collisions; only 24, 21 and 13 for the slow kind (102, 73, 31 collisions). HF and NHF pooled."),
     ("Variables", "Saccade rate, pupil, SCR (SCL left out: slow signal). Same windows and controls as the collision slides."),
     ("Result", "Strong: saccade FDR = .002, SCR FDR = .003. No other kind passes. Strong vs weak SCR p = .006, vs high frequency p = .005 (after seeing the data, uncorrected). Friedman across the four kinds: p = .17 (saccade), .56 (SCR).")],
    "Training only. Dark bars = FDR < .05, grey = not significant. Strong collisions are also the hardest hits (0.55 g), so kind and strength cannot be separated here.")

# ---- after slide 8: force, then HF vs NHF overall, then per level (inserted in reverse so they read in this order)
stat_slide(S[8], "BEHAVIOUR · DURING TRAINING", "Feedback did not change the other measures", F + "/fig_stat_levels.png",
    [("What was tested", "HF vs NHF at each level of Training. Rank-sum test on each person's mean at that level (normality was not assessed per level, and fixation duration is very skewed); 12 outcomes × 5 levels = 60 tests. Dots = Cohen's d with 95 % CI."),
     ("Subjects", "43–47 per test (NHF 21–24, HF 21–23): fewer where skin, eye or force data were excluded."),
     ("Variables", "Completion time, collisions, TSSV, TSSF (behaviour); SCL, SCR frequency and amplitude (skin); pupil, saccade rate, fixation rate and duration, gaze entropy (eye)."),
     ("Result", "8 of 60 pass FDR (within outcome): fixation rate higher in HF and fixation duration shorter, levels 1–4. Saccade rate p < .05 at 3 levels but FDR = .08. Nothing for time, collisions, force, skin or pupil. The mixed-model SCL and SCR effects compare each level with level 1 and do not survive the robust version.")],
    "Filled dot = rank-sum FDR (within outcome) < .05. Purple = HF higher, blue = NHF higher. Per-level comparison has no reference level; each level has its own learning.")
stat_slide(S[8], "BEHAVIOUR · DURING AND AFTER TRAINING", "HF and NHF barely differ on any measure, in any phase", F + "/fig_stat_haptic.png",
    [("What was tested", "HF vs NHF for 11 measures in 5 contrasts: Baseline1, mean of Training, change Baseline1 → Baseline2, change Test1 → Test2, Test3. Welch t-test where both groups are normal, rank-sum where not (decided by the normality check). One value per person. 54 comparisons."),
     ("Subjects", "47 in total (NHF 24, HF 23); 15–24 per group per comparison, fewer for eye, skin and force."),
     ("Variables", "Same 11 measures as the per-level figure: behaviour, force, skin and eye."),
     ("Result", "2 of 54 p < .05, both fixation rate (Training p = .008, Test3 p = .049), uncorrected; about 3 expected by chance. Fixation duration (very skewed, rank-sum, not in the figure): shorter in HF in Training, p = .011.")],
    "Cohen's d (HF − NHF) with 95 % CI. Filled dot and * = p < .05, not corrected. Purple = HF higher, blue = NHF higher.")
fp = F + "/force_per_duration.png"
if os.path.isfile(fp):
    stat_slide(S[8], "BEHAVIOUR · DURING AND AFTER TRAINING", "They got faster without pushing harder", fp,
        [("What was tested", "Force per second: RMS force = √(TSSF / duration). Before vs after training (Baseline1 → 2, Test1 → 2, signed-rank), HF vs NHF in every phase (rank-sum), slope over the training repetitions."),
         ("Subjects", "43 people with usable force (NHF 22, HF 21); 4 excluded by the accelerometer and force lists."),
         ("Variables", "Duration, TSSF and RMS force (phases and training repetitions). Assumes TSSF is a sum over the trial."),
         ("Result", "Duration halves and TSSF falls with it, but RMS force does not change (p = .48 – .96) and HF = NHF in all phases (p ≥ .18). Slope over training: +0.026 NHF (p = .077), +0.043 HF (p = .023, uncorrected).")],
        "Elastic and peg RMS cannot be compared (different tasks). Test3 lasts a fixed 180 s.")
else:
    todo.append("force slide NOT added: force_per_duration.png missing (run claude_wood_force_per_duration.m)")

# ---- after slide 7: statistics of learning inside an orientation
stat_slide(S[7], "BEHAVIOUR · DURING TRAINING", "Learning inside one orientation: where it is significant", F + "/fig_stat_orientation.png",
    [("What was tested", "Per person and level, a straight line over the repetitions of the same orientation (separate starting value for each orientation). Slope in % per repetition, signed-rank vs 0 across people. 20 tests."),
     ("Subjects", "47 for time; 45–46 for collisions; 38–39 for TSSV; 42–43 for TSSF (force exclusions). HF and NHF pooled; they do not differ (0 of 20)."),
     ("Variables", "Completion time, collisions per trial, TSSV, TSSF (log), levels 1–5."),
     ("Result", "Time falls at all 5 levels, collisions at levels 4 and 5, TSSV at level 5, TSSF at level 4. Identical shape on identical pegs (level 4): rep 3 → 10, time −5.9 s (p = .011), collisions −1.6 (p = .011).")],
    "Filled dot = p < .05, not corrected for the 20 tests. *** p < .001, ** p < .01, * p < .05.")

prs.save(DST)
print("written", DST)
for t in todo:
    print("TODO:", t)
