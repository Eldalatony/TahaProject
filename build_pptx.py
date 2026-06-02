# -*- coding: utf-8 -*-
"""Generates the Safer City project presentation following the required
15-slide academic structure. Saves to the user's Desktop."""
import os
from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.enum.shapes import MSO_SHAPE

# ── Brand palette (from lib/theme/app_theme.dart) ──────────────────────────
BG1       = RGBColor(0x0A, 0x16, 0x28)
ACCENT    = RGBColor(0x21, 0x96, 0xF3)
ACCENT_L  = RGBColor(0x4D, 0xA6, 0xFF)
ACCENT_LL = RGBColor(0x8E, 0xC8, 0xFF)
WHITE     = RGBColor(0xFF, 0xFF, 0xFF)
MUTED     = RGBColor(0xB8, 0xC6, 0xDC)
CARD      = RGBColor(0x12, 0x2A, 0x4E)
CARD2     = RGBColor(0x0D, 0x20, 0x40)
GREEN     = RGBColor(0x35, 0xC7, 0x59)
CODEBG    = RGBColor(0x07, 0x10, 0x1F)

HERE = os.path.dirname(os.path.abspath(__file__))
LOGO = os.path.join(HERE, "assets", "logo.png")

# placeholders — edit on the title slide or tell me your details
NAME    = "Taha Yassin Mohamed"
COURSE  = "GN341 — Mobile Computing"
COLLEGE = "Arab Academy for Science, Technology & Maritime Transport"
DATE    = "June 3, 2026"

prs = Presentation()
prs.slide_width  = Inches(13.333)
prs.slide_height = Inches(7.5)
SW, SH = prs.slide_width, prs.slide_height
BLANK = prs.slide_layouts[6]


def add_slide():
    s = prs.slides.add_slide(BLANK)
    bg = s.shapes.add_shape(MSO_SHAPE.RECTANGLE, 0, 0, SW, SH)
    bg.fill.solid(); bg.fill.fore_color.rgb = BG1
    bg.line.fill.background(); bg.shadow.inherit = False
    band = s.shapes.add_shape(MSO_SHAPE.RECTANGLE, 0, 0, Inches(0.18), SH)
    band.fill.solid(); band.fill.fore_color.rgb = ACCENT
    band.line.fill.background(); band.shadow.inherit = False
    return s


def textbox(slide, l, t, w, h, anchor=MSO_ANCHOR.TOP):
    tb = slide.shapes.add_textbox(l, t, w, h)
    tf = tb.text_frame; tf.word_wrap = True; tf.vertical_anchor = anchor
    return tf


def set_run(r, text, size, color, bold=False, italic=False, font="Calibri"):
    r.text = text
    r.font.size = Pt(size); r.font.color.rgb = color
    r.font.bold = bold; r.font.italic = italic; r.font.name = font


def title(slide, text, sub=None, num=None):
    label = f"{num}.  {text}" if num else text
    tf = textbox(slide, Inches(0.6), Inches(0.35), Inches(12.2), Inches(1.0))
    set_run(tf.paragraphs[0].add_run(), label, 30, WHITE, bold=True)
    ln = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(0.62), Inches(1.18),
                                Inches(1.5), Pt(4))
    ln.fill.solid(); ln.fill.fore_color.rgb = ACCENT_L
    ln.line.fill.background(); ln.shadow.inherit = False
    if sub:
        sf = textbox(slide, Inches(0.62), Inches(1.30), Inches(12), Inches(0.55))
        set_run(sf.paragraphs[0].add_run(), sub, 15, ACCENT_LL, italic=True)


def bullets(slide, items, left=Inches(0.7), top=Inches(1.85),
            width=Inches(12), height=Inches(5.2), size=18, gap=10):
    tf = textbox(slide, left, top, width, height)
    first = True
    for it in items:
        text, lvl = it if isinstance(it, tuple) else (it, 0)
        p = tf.paragraphs[0] if first else tf.add_paragraph()
        first = False
        p.level = lvl; p.space_after = Pt(gap)
        marker = "•  " if lvl == 0 else "–  "
        col = WHITE if lvl == 0 else MUTED
        sz = size if lvl == 0 else size - 3
        set_run(p.add_run(), marker + text, sz, col)
    return tf


def card(slide, l, t, w, h, head, lines, head_color=ACCENT_L, body_size=12.5):
    box = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, l, t, w, h)
    box.fill.solid(); box.fill.fore_color.rgb = CARD
    box.line.color.rgb = ACCENT; box.line.width = Pt(0.75)
    box.shadow.inherit = False
    tf = box.text_frame; tf.word_wrap = True
    tf.margin_left = Inches(0.18); tf.margin_right = Inches(0.15)
    tf.margin_top = Inches(0.12)
    set_run(tf.paragraphs[0].add_run(), head, 15, head_color, bold=True)
    for line in lines:
        np = tf.add_paragraph(); np.space_before = Pt(3)
        set_run(np.add_run(), line, body_size, WHITE)
    return box


def make_table(slide, data, left, top, width, height, col_widths=None,
               head_size=13, body_size=12, head_fill=ACCENT):
    rows, cols = len(data), len(data[0])
    gtbl = slide.shapes.add_table(rows, cols, left, top, width, height)
    tbl = gtbl.table
    # turn off the built-in banded style by setting our own fills
    if col_widths:
        for i, cw in enumerate(col_widths):
            tbl.columns[i].width = cw
    for r in range(rows):
        for c in range(cols):
            cell = tbl.cell(r, c)
            cell.margin_left = Inches(0.1); cell.margin_right = Inches(0.08)
            cell.margin_top = Inches(0.04); cell.margin_bottom = Inches(0.04)
            cell.vertical_anchor = MSO_ANCHOR.MIDDLE
            if r == 0:
                cell.fill.solid(); cell.fill.fore_color.rgb = head_fill
            else:
                cell.fill.solid()
                cell.fill.fore_color.rgb = CARD if r % 2 else CARD2
            para = cell.text_frame.paragraphs[0]
            run = para.add_run()
            set_run(run, str(data[r][c]),
                    head_size if r == 0 else body_size,
                    WHITE, bold=(r == 0))
    return tbl


# ════════════════════════════════════════════════════════════════════════
# 1 — Title Slide
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
if os.path.exists(LOGO):
    try:
        s.shapes.add_picture(LOGO, Inches(5.97), Inches(0.85), height=Inches(1.6))
    except Exception:
        pass
tf = textbox(s, Inches(1), Inches(2.55), Inches(11.3), Inches(1.2),
             anchor=MSO_ANCHOR.MIDDLE)
tf.paragraphs[0].alignment = PP_ALIGN.CENTER
set_run(tf.paragraphs[0].add_run(), "SAFER ", 46, ACCENT_LL, bold=True)
set_run(tf.paragraphs[0].add_run(), "CITY", 46, WHITE, bold=True)
sf = textbox(s, Inches(1), Inches(3.75), Inches(11.3), Inches(0.7))
sf.paragraphs[0].alignment = PP_ALIGN.CENTER
set_run(sf.paragraphs[0].add_run(),
        "An AI-Powered Civic Issue Reporting Platform", 21, ACCENT_L)
meta = textbox(s, Inches(1), Inches(4.9), Inches(11.3), Inches(2))
for txt, sz, col in [
    (NAME, 18, WHITE),
    (COURSE, 16, MUTED),
    (COLLEGE, 16, MUTED),
    (DATE, 15, ACCENT_LL),
]:
    p = meta.paragraphs[0] if txt == NAME else meta.add_paragraph()
    p.alignment = PP_ALIGN.CENTER; p.space_after = Pt(4)
    set_run(p.add_run(), txt, sz, col, bold=(txt == NAME))

# ════════════════════════════════════════════════════════════════════════
# 2 — Introduction / Problem Statement
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Introduction / Problem Statement", num=2)
bullets(s, [
    "Cities receive thousands of citizen reports — potholes, broken street lights, flooding, damaged signage.",
    "Reporting today is fragmented (phone calls, paper forms) and offers citizens no way to track progress.",
    "On the city's side, a human admin is overwhelmed by three hard problems:",
    ("Duplicates — many people report the same issue as separate tickets.", 1),
    ("Triage — deciding what is most urgent is slow and subjective.", 1),
    ("Abuse — fake or spam reports waste limited resources.", 1),
    "Why it matters: faster, fairer issue handling means safer streets, better use of public budget, and citizens who trust the system.",
], gap=8)

# ════════════════════════════════════════════════════════════════════════
# 3 — Learning Objectives
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Learning Objectives",
      "After this presentation, the audience will understand:", num=3)
bullets(s, [
    "How a single Flutter codebase delivers a cross-platform app (Android, iOS, Web, Desktop).",
    "How Firebase provides authentication and a real-time NoSQL database for live data.",
    "How three different ML paradigms (clustering + classification) automate civic triage.",
    "How trained models are served via a FastAPI service and consumed by a mobile app.",
    "Why Explainable AI and a graceful offline fallback make an ML feature production-worthy.",
], top=Inches(2.0), gap=14)

# ════════════════════════════════════════════════════════════════════════
# 4 — Project Overview
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Project Overview", num=4)
bullets(s, [
    "Safer City is a two-sided civic platform connecting citizens with the city administration.",
    "Citizens report local issues with a photo, category, GPS location and description — then track status in real time.",
    "An AI-assisted admin console clusters duplicates, ranks issues by priority, and flags fraud.",
], top=Inches(1.9), gap=10)
card(s, Inches(0.7), Inches(4.35), Inches(5.8), Inches(2.4), "Target Users — Citizens", [
    "Residents who want a quick, trackable",
    "way to report civic problems from their",
    "phone and stay informed on the outcome.",
], body_size=14)
card(s, Inches(6.85), Inches(4.35), Inches(5.8), Inches(2.4), "Target Users — City Admins", [
    "Municipal staff who triage incoming",
    "reports, assign them to districts, and",
    "resolve issues efficiently with AI help.",
], head_color=GREEN, body_size=14)

# ════════════════════════════════════════════════════════════════════════
# 5 — Features & Functionalities
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Features & Functionalities", num=5)
bullets(s, [
    "Authentication: email/password, Google Sign-In, and password reset.",
    "Issue reporting: photo (camera/gallery), category, one-tap GPS, description with validation.",
    "Real-time tracking: citizens see live status updates (reported → assigned → in progress → resolved).",
    "AI duplicate detection: groups multiple reports of the same real-world issue.",
    "AI priority ranking: scores each issue low / medium / high / critical for triage.",
    "AI fraud detection: flags suspicious reports with plain-English reasons.",
    "Admin actions: assign district, change status, add notes; role-based access control.",
], top=Inches(1.8), size=17, gap=8)

# ════════════════════════════════════════════════════════════════════════
# 6 — System Architecture
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "System Architecture", "Three tiers, cleanly separated", num=6)
y = Inches(2.5); w = Inches(3.7); h = Inches(2.7); gap = Inches(0.55)
x1 = Inches(0.7); x2 = x1 + w + gap; x3 = x2 + w + gap
card(s, x1, y, w, h, "Frontend — Flutter", [
    "Citizen + admin UI",
    "Firebase SDK (Auth, Firestore)",
    "Android · iOS · Web · Desktop",
], body_size=13)
card(s, x2, y, w, h, "Backend — Firebase", [
    "Authentication (providers)",
    "Cloud Firestore (NoSQL)",
    "Cloud Storage (photos)",
], head_color=GREEN, body_size=13)
card(s, x3, y, w, h, "ML Service — Python", [
    "FastAPI  /analyze  endpoint",
    "3 scikit-learn models (.joblib)",
    "Returns ranked + explained data",
], head_color=ACCENT_LL, body_size=13)
for ax in (x1 + w + Emu(15000), x2 + w + Emu(15000)):
    a = s.shapes.add_shape(MSO_SHAPE.RIGHT_ARROW, ax, y + Inches(1.05),
                           Inches(0.5), Inches(0.5))
    a.fill.solid(); a.fill.fore_color.rgb = ACCENT_L
    a.line.fill.background(); a.shadow.inherit = False
note = textbox(s, Inches(0.7), Inches(5.55), Inches(12), Inches(1))
set_run(note.paragraphs[0].add_run(),
        "Data flow: Flutter reads/writes Firebase in real time. The admin dashboard "
        "POSTs all claims to the ML service over HTTP and renders the analysis returned.",
        14, MUTED, italic=True)

# ════════════════════════════════════════════════════════════════════════
# 7 — Technology Stack (table)
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Technology Stack", num=7)
data = [
    ["Tool", "Purpose", "Why we chose it"],
    ["Flutter (Dart)", "Cross-platform UI", "One codebase for mobile, web & desktop"],
    ["Firebase Auth", "Sign-in & identity", "Built-in Google/email providers, secure"],
    ["Cloud Firestore", "Real-time database", "Live sync, scalable NoSQL, easy SDK"],
    ["Cloud Storage", "Photo uploads", "Integrates directly with Firebase"],
    ["Geolocator / Image Picker", "GPS & camera", "Reliable device APIs for reporting"],
    ["scikit-learn", "ML models", "Standard, well-documented, fast to train"],
    ["FastAPI + Uvicorn", "Serve the models", "Lightweight, async, auto API docs"],
]
make_table(s, data, Inches(0.7), Inches(1.85), Inches(12), Inches(5.0),
           col_widths=[Inches(3.2), Inches(3.8), Inches(5.0)],
           head_size=14, body_size=12.5)

# ════════════════════════════════════════════════════════════════════════
# 8 — Database Design
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Database Design",
      "Cloud Firestore (NoSQL) — collections of documents", num=8)
cw = Inches(3.0); ch = Inches(2.55); top = Inches(1.95)
xs = [Inches(0.7), Inches(3.85), Inches(7.0), Inches(10.15)]
card(s, xs[0], top, cw, ch, "users", [
    "uid", "fullName", "email", "phone",
    "nationalId", "createdAt",
], body_size=12)
card(s, xs[1], top, cw, ch, "claims", [
    "citizenId  →  users", "title, description", "issueType, status",
    "location (lat,lng)", "assignedDistrict?", "adminNote?, createdAt",
], head_color=GREEN, body_size=12)
card(s, xs[2], top, cw, ch, "notifications", [
    "citizenId  →  users", "claimId  →  claims", "type, message",
    "sentAt", "read",
], head_color=ACCENT_LL, body_size=12)
card(s, xs[3], top, cw, ch, "district_admins", [
    "districtName", "adminName", "phoneNo", "email",
], body_size=12)
rel = textbox(s, Inches(0.7), Inches(4.8), Inches(12), Inches(2))
set_run(rel.paragraphs[0].add_run(), "Relationships", 17, ACCENT_L, bold=True)
for line in [
    "One user  →  many claims      (claims.citizenId references users.uid)",
    "One claim  →  many notifications   (notifications.claimId references claims)",
    "One claim  →  one district      (claims.assignedDistrict references district_admins)",
]:
    p = rel.add_paragraph(); p.space_before = Pt(5)
    set_run(p.add_run(), "•  " + line, 14, WHITE)

# ════════════════════════════════════════════════════════════════════════
# 9 — Code Highlights
# ════════════════════════════════════════════════════════════════════════
def code_card(slide, l, t, w, h, head, code_lines):
    box = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, l, t, w, h)
    box.fill.solid(); box.fill.fore_color.rgb = CODEBG
    box.line.color.rgb = ACCENT; box.line.width = Pt(0.75)
    box.shadow.inherit = False
    tf = box.text_frame; tf.word_wrap = True
    tf.margin_left = Inches(0.18); tf.margin_top = Inches(0.1)
    set_run(tf.paragraphs[0].add_run(), head, 14, ACCENT_LL, bold=True)
    for ln in code_lines:
        p = tf.add_paragraph(); p.space_before = Pt(1)
        set_run(p.add_run(), ln, 11, RGBColor(0x9C, 0xD3, 0xA8), font="Consolas")

s = add_slide()
title(s, "Code Highlights", num=9)
code_card(s, Inches(0.7), Inches(1.85), Inches(6.0), Inches(3.3),
          "1 · Real-time Firestore stream (admin)", [
    "FirebaseFirestore.instance",
    "  .collection('claims')",
    "  .snapshots()              // live updates",
    "  .listen(_onClaims);",
])
code_card(s, Inches(6.95), Inches(1.85), Inches(5.7), Inches(3.3),
          "2 · ML call with graceful fallback", [
    "try {",
    "  result = await MlApiService",
    "      .analyze(claims);   // trained models",
    "} catch (_) {",
    "  result = ClaimIntelligence",
    "      .analyze(claims);   // offline baseline",
    "}",
])
ex = textbox(s, Inches(0.7), Inches(5.4), Inches(12), Inches(1.7))
set_run(ex.paragraphs[0].add_run(),
        "Snippet 1: Firestore .snapshots() pushes every change to the UI instantly — "
        "no manual refresh.", 14, WHITE)
p = ex.add_paragraph(); p.space_before = Pt(6)
set_run(p.add_run(),
        "Snippet 2: the dashboard tries the real AI models first; if the service is "
        "offline it automatically falls back to an on-device engine, so it never crashes.",
        14, WHITE)

# ════════════════════════════════════════════════════════════════════════
# 10 — UI / Screenshots
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "UI / Screenshots", "Replace each box with a screenshot of the running app", num=10)
labels = ["Welcome / Login", "Report an Issue", "Citizen Home", "Admin Dashboard"]
xs = [Inches(0.7), Inches(3.75), Inches(6.8), Inches(9.85)]
for x, lab in zip(xs, labels):
    ph = s.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, x, Inches(2.1),
                            Inches(2.75), Inches(4.0))
    ph.fill.solid(); ph.fill.fore_color.rgb = CARD2
    ph.line.color.rgb = ACCENT_L; ph.line.width = Pt(1)
    ph.line.dash_style = None; ph.shadow.inherit = False
    tf = ph.text_frame; tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    tf.paragraphs[0].alignment = PP_ALIGN.CENTER
    set_run(tf.paragraphs[0].add_run(), "🖼\n" + lab, 14, ACCENT_LL, bold=True)

# ════════════════════════════════════════════════════════════════════════
# 11 — Challenges Faced & Solutions (table)
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Challenges Faced & Solutions", num=11)
data = [
    ["Challenge", "Solution"],
    ["Class imbalance — fraud is rare (~3%)",
     "Balanced class weights; evaluate with ROC-AUC, precision & recall, not accuracy"],
    ["Train/serve skew between training & API",
     "One shared feature-engineering module used by both training and the live service"],
    ["No real labeled data yet",
     "Generated ~1,600 realistic synthetic, labeled claims to train and test on"],
    ["ML service could go offline",
     "Automatic fallback to an on-device rule-based engine; UI never breaks"],
    ["Google Sign-In differs Web vs Android",
     "Firebase popup OAuth on web; native google_sign_in + SHA-1 / client ID on Android"],
    ["White gap at bottom of login page",
     "Made the gradient background fill the full screen height"],
]
make_table(s, data, Inches(0.7), Inches(1.85), Inches(12), Inches(5.0),
           col_widths=[Inches(4.6), Inches(7.4)], head_size=14, body_size=12)

# ════════════════════════════════════════════════════════════════════════
# 12 — Testing & Results
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Testing & Results", num=12)
bullets(s, [
    "What was tested: authentication flows, issue submission, real-time sync, and the three ML models.",
    "Platforms: Google Chrome (web), and Android (Flutter run on a physical Samsung device).",
    "Model evaluation on a held-out 25% test set:",
    ("Duplicate detection — pairwise F1 ≈ 0.98, Adjusted Rand Index ≈ 0.98.", 1),
    ("Priority ranking — accuracy ≈ 0.74, best on the critical class (F1 ≈ 0.85).", 1),
    ("Fraud detection — ROC-AUC ≈ 1.00, recall ≈ 0.93 with zero false positives.", 1),
    "Manual results: sign-in (email + Google) works; reports appear live on the admin dashboard, correctly grouped and ranked.",
], top=Inches(1.85), size=17, gap=8)

# ════════════════════════════════════════════════════════════════════════
# 13 — Comparison Table
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Comparison", "Manual reporting vs. Safer City", num=13)
data = [
    ["Aspect", "Traditional / Manual", "Safer City"],
    ["Reporting channel", "Phone calls, paper forms", "Mobile app with photo + GPS"],
    ["Duplicate handling", "Manual, error-prone", "Automatic AI clustering"],
    ["Prioritization", "Subjective, slow", "AI priority score (0–100)"],
    ["Fraud / spam", "Hard to detect", "AI fraud flag with reasons"],
    ["Citizen tracking", "None / unclear", "Real-time status updates"],
    ["Scalability", "Limited by staff", "Scales with cloud + models"],
]
make_table(s, data, Inches(0.7), Inches(1.95), Inches(12), Inches(4.6),
           col_widths=[Inches(3.0), Inches(4.5), Inches(4.5)],
           head_size=14, body_size=12.5)

# ════════════════════════════════════════════════════════════════════════
# 14 — Future Work
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Future Work", num=14)
bullets(s, [
    "Server-side authorization with Firestore security rules and custom claims.",
    "Image-based AI to auto-detect the issue type from the uploaded photo (CNN / TFLite).",
    "Interactive map view of issues with hotspot clustering for admins.",
    "Push notifications (FCM) for instant status-change alerts.",
    "Retrain the models on real reports as data grows; add an active-learning loop.",
    "More sign-in options (Apple) and multi-language support.",
], top=Inches(1.95), gap=12)

# ════════════════════════════════════════════════════════════════════════
# 15 — Final Checklist / Summary
# ════════════════════════════════════════════════════════════════════════
s = add_slide()
title(s, "Summary — Key Takeaways", num=15)
bullets(s, [
    "Safer City digitizes civic reporting end-to-end, for both citizens and city admins.",
    "One Flutter codebase + Firebase delivers a real-time, cross-platform app.",
    "Three trained ML models (clustering + classification) automate duplicates, priority, and fraud.",
    "Every AI decision is explainable, with a graceful offline fallback for reliability.",
    "The methodology — feature engineering, imbalance handling, honest evaluation — is what scales to real data.",
], top=Inches(2.0), gap=14)

# ── save to Desktop ─────────────────────────────────────────────────────
candidates = [
    os.path.join(os.environ.get("USERPROFILE", HERE), "OneDrive", "Desktop"),
    os.path.join(os.environ.get("USERPROFILE", HERE), "Desktop"),
    HERE,
]
dest_dir = next((d for d in candidates if os.path.isdir(d)), HERE)
out = os.path.join(dest_dir, "SaferCity_Presentation.pptx")
prs.save(out)
print("Saved:", out, "(", len(prs.slides._sldIdLst), "slides )")
