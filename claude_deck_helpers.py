"""claude_deck_helpers.py - slide helpers in the style of the VIRTUES supervisor decks.

Uses the theme and layouts of an earlier deck (TITLE_DARK, CONTENT): dark title slides, white content slides with a small
teal section label, Cambria titles, light grey rounded cards, Calibri body text. Needs python-pptx.
"""
from copy import deepcopy
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.enum.dml import MSO_THEME_COLOR
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import MSO_ANCHOR
from PIL import Image

W, H = 13.333, 7.5
X0, XW = 0.6, 12.1          # content left edge and width
Y0 = 1.55                   # content top (below the title)


def open_template(path):
    """Open the template deck and remove all its slides, keeping theme, masters and layouts."""
    prs = Presentation(path)
    sld = prs.slides._sldIdLst
    for s in list(sld):
        prs.part.drop_rel(s.rId)
        sld.remove(s)
    return prs


def _layout(prs, name):
    return next(l for l in prs.slide_layouts if l.name == name)


def title_slide(prs, title, subtitle, notes=''):
    s = prs.slides.add_slide(_layout(prs, 'TITLE_DARK'))
    ph = {p.placeholder_format.idx: p for p in s.placeholders}
    ph[100].text_frame.text = title
    ph[101].text_frame.text = subtitle
    if notes:
        s.notes_slide.notes_text_frame.text = notes
    return s


def content_slide(prs, kicker, title, notes=''):
    s = prs.slides.add_slide(_layout(prs, 'CONTENT'))
    ph = {p.placeholder_format.idx: p for p in s.placeholders}
    ph[100].text_frame.text = kicker
    ph[101].text_frame.text = title
    if notes:
        s.notes_slide.notes_text_frame.text = notes
    return s


def card(s, x, y, w, h):
    sh = s.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    sh.adjustments[0] = 0.04
    sh.fill.solid(); sh.fill.fore_color.theme_color = MSO_THEME_COLOR.BACKGROUND_2
    sh.line.fill.background()
    sh.shadow.inherit = False
    return sh


def text(s, x, y, w, h, runs, size=14, color=MSO_THEME_COLOR.TEXT_1, bold=False, anchor=MSO_ANCHOR.TOP, font=None):
    """runs: a string, or a list of paragraphs; each paragraph a string or a list of (text, {bold, color, italic}) tuples."""
    tb = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame; tf.word_wrap = True; tf.vertical_anchor = anchor
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    paras = [runs] if isinstance(runs, str) else runs
    for i, para in enumerate(paras):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.space_after = Pt(4)
        for t, o in ([(para, {})] if isinstance(para, str) else para):
            r = p.add_run(); r.text = t
            r.font.size = Pt(o.get('size', size)); r.font.bold = o.get('bold', bold); r.font.italic = o.get('italic', False)
            r.font.color.theme_color = o.get('color', color)
            if font or o.get('font'):
                r.font.name = o.get('font', font)
    return tb


def bullets(s, x, y, w, h, items, size=14, color=MSO_THEME_COLOR.TEXT_1):
    """items: strings, or (text, level) tuples; a string starting with '**...**:' gets a bold lead-in."""
    tb = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    for i, it in enumerate(items):
        t, lvl = (it, 0) if isinstance(it, str) else it
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.space_after = Pt(5)
        pPr = p._p.get_or_add_pPr()
        ind = 0.25 + 0.25 * lvl
        pPr.set('marL', str(int(ind * 914400))); pPr.set('indent', str(int(-0.22 * 914400)))
        bu = pPr.makeelement('{http://schemas.openxmlformats.org/drawingml/2006/main}buChar', {'char': '•' if lvl == 0 else '–'})
        pPr.append(bu)
        lead = None
        if t.startswith('**') and '**' in t[2:]:
            k = t.index('**', 2); lead, t = t[2:k], t[k + 2:]
        if lead:
            r = p.add_run(); r.text = lead; r.font.bold = True; r.font.size = Pt(size - lvl); r.font.color.theme_color = color
        r = p.add_run(); r.text = t; r.font.size = Pt(size - lvl); r.font.color.theme_color = color
    return tb


def fit_h(*cards):
    """Common height for cards side by side: cards = (body, w, size) tuples."""
    return max(0.75 + est_height(b, w - 0.4, sz) for b, w, sz in cards)


def est_height(body, w, size):
    """Rough height (in) of a bullet list or paragraph in a text box of width w at font size `size` (Calibri)."""
    import math
    items = [body] if isinstance(body, str) else [b if isinstance(b, str) else b[0] for b in body]
    cpl = max(10, (w - 0.3) / (0.0068 * size))            # characters per line
    lines = sum(math.ceil(len(t.replace('**', '')) / cpl) for t in items)
    return lines * size * 1.22 / 72 + len(items) * 5 / 72


def card_with_text(s, x, y, w, h, head, body, size=13):
    """Grey card, teal bold heading, then bullet list (list) or paragraph (str). h=None: fit the text."""
    if h is None:                                          # fit the text, and match other cards already on this row
        h = 0.75 + est_height(body, w - 0.4, size)
        row = [sh for sh in s.shapes if sh.shape_type == 1 and abs(sh.top - Inches(y)) < 9144]
        h = max([h] + [sh.height / 914400 for sh in row])
        for sh in row:
            sh.height = Inches(h)
    card(s, x, y, w, h)
    text(s, x + 0.2, y + 0.15, w - 0.4, 0.35, head, size=15, color=MSO_THEME_COLOR.ACCENT_2, bold=True)
    if isinstance(body, str):
        text(s, x + 0.2, y + 0.55, w - 0.4, h - 0.7, body, size=size)
    else:
        bullets(s, x + 0.2, y + 0.55, w - 0.4, h - 0.7, body, size=size)


def image_fit(s, path, x, y, w, h, align='center'):
    """Insert an image as large as possible inside the box, keeping its aspect ratio."""
    with Image.open(path) as im:
        iw, ih = im.size
    sc = min(w / iw, h / ih)
    pw, ph_ = iw * sc, ih * sc
    px = x + (w - pw) / 2 if align == 'center' else x
    py = y + (h - ph_) / 2
    return s.shapes.add_picture(path, Inches(px), Inches(py), Inches(pw), Inches(ph_))


def caption(s, x, y, w, t):
    return text(s, x, y, w, 0.3, t, size=11, color=MSO_THEME_COLOR.TEXT_2)


def code_box(s, x, y, w, h, code, ref, size=10):
    """Monospace code excerpt on a light card, with the file:line reference above it."""
    card(s, x, y, w, h)
    text(s, x + 0.15, y + 0.1, w - 0.3, 0.3, ref, size=11, color=MSO_THEME_COLOR.ACCENT_2, bold=True)
    tb = s.shapes.add_textbox(Inches(x + 0.15), Inches(y + 0.45), Inches(w - 0.3), Inches(h - 0.55))
    tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    for i, line in enumerate(code.strip('\n').split('\n')):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        r = p.add_run(); r.text = line; r.font.name = 'Courier New'; r.font.size = Pt(size)
        r.font.color.theme_color = MSO_THEME_COLOR.TEXT_1
    return tb


def path_list(s, x, y, w, h, head, rows, size=12):
    """Card listing figure files (bold, monospace-free) with a comment after each: rows = [(path, comment), ...]."""
    card(s, x, y, w, h)
    text(s, x + 0.2, y + 0.15, w - 0.4, 0.35, head, size=15, color=MSO_THEME_COLOR.ACCENT_2, bold=True)
    tb = s.shapes.add_textbox(Inches(x + 0.2), Inches(y + 0.6), Inches(w - 0.4), Inches(h - 0.7))
    tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    for i, (pth, com) in enumerate(rows):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph(); p.space_after = Pt(5)
        r = p.add_run(); r.text = pth; r.font.bold = True; r.font.size = Pt(size - 1); r.font.color.theme_color = MSO_THEME_COLOR.ACCENT_2
        r = p.add_run(); r.text = '  ' + com; r.font.size = Pt(size); r.font.color.theme_color = MSO_THEME_COLOR.TEXT_1
    return tb
