import io
import math
import os
from datetime import datetime, timedelta
from xml.sax.saxutils import escape as xml_escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT, TA_RIGHT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.utils import simpleSplit
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import Flowable, PageBreak, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

import analytics
import core
import db

PAGE_W, PAGE_H = A4
MARGIN_X = 36
MARGIN_TOP = 50
MARGIN_BOTTOM = 42
USABLE_W = PAGE_W - 2 * MARGIN_X

BRAND = colors.HexColor("#0E9E70")
BRAND_DARK = colors.HexColor("#0B5A47")
NUTRITION = colors.HexColor("#F26B45")
HEALTH = colors.HexColor("#E5385C")
ENERGY = colors.HexColor("#E8940A")
SCHEDULE = colors.HexColor("#2575EB")
PROGRESS = colors.HexColor("#5C63EB")
INK = colors.HexColor("#171C24")
MUTED = colors.HexColor("#667085")
LIGHT = colors.HexColor("#F2F5F7")
BORDER = colors.HexColor("#DCE2E8")
WHITE = colors.white


def _register_fonts():
    pairs = [
        (r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\segoeuib.ttf"),
        (r"C:\Windows\Fonts\arial.ttf", r"C:\Windows\Fonts\arialbd.ttf"),
        ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
    ]
    for regular, bold in pairs:
        if os.path.exists(regular) and os.path.exists(bold):
            try:
                pdfmetrics.registerFont(TTFont("Forma", regular))
                pdfmetrics.registerFont(TTFont("Forma-Bold", bold))
                return "Forma", "Forma-Bold"
            except Exception:
                continue
    return "Helvetica", "Helvetica-Bold"


FONT, FONT_B = _register_fonts()

STYLE_TITLE = ParagraphStyle("Title", fontName=FONT_B, fontSize=16, leading=19, textColor=INK, spaceAfter=4)
STYLE_H2 = ParagraphStyle("H2", fontName=FONT_B, fontSize=11, leading=14, textColor=INK, spaceBefore=8, spaceAfter=3)
STYLE_H3 = ParagraphStyle("H3", fontName=FONT_B, fontSize=9.5, leading=12, textColor=BRAND_DARK, spaceBefore=5, spaceAfter=2)
STYLE_BODY = ParagraphStyle("Body", fontName=FONT, fontSize=8.6, leading=12, textColor=INK)
STYLE_SMALL = ParagraphStyle("Small", fontName=FONT, fontSize=7.4, leading=9.8, textColor=INK)
STYLE_MUTED = ParagraphStyle("Muted", fontName=FONT, fontSize=7.6, leading=10.2, textColor=MUTED)
STYLE_NOTE = ParagraphStyle("Note", fontName=FONT, fontSize=7, leading=9, textColor=MUTED)
STYLE_HEAD = ParagraphStyle("Head", fontName=FONT_B, fontSize=7.2, leading=8.6, textColor=WHITE)


def P(text, style=STYLE_BODY):
    safe = xml_escape("" if text is None else str(text)).replace("\n", "<br/>")
    return Paragraph(safe, style)


def P_cell(text, align=TA_LEFT, header=False, size=None):
    if header:
        style = ParagraphStyle("CellHead", parent=STYLE_HEAD, alignment=align, fontSize=size or 7.2, leading=(size or 7.2) + 1.5)
    else:
        style = ParagraphStyle("Cell", parent=STYLE_SMALL, alignment=align, fontSize=size or 7.4, leading=(size or 7.4) + 1.8)
    safe = xml_escape("" if text is None else str(text)).replace("\n", "<br/>")
    return Paragraph(safe, style)


def _safe(text, limit=280):
    text = "" if text is None else str(text).strip()
    if len(text) > limit:
        return text[:limit].rstrip() + "…"
    return text


# MARK: Flowables


class CoverFlowable(Flowable):
    def __init__(self, title, subtitle, meta, height=104):
        super().__init__()
        self.title = title
        self.subtitle_lines = simpleSplit(subtitle, FONT, 8.8, USABLE_W - 32)
        self.meta = meta
        self.height = height

    def wrap(self, availWidth, availHeight):
        self.width = availWidth
        return availWidth, self.height

    def draw(self):
        c = self.canv
        w, h = self.width, self.height
        c.saveState()
        clip = c.beginPath()
        clip.roundRect(0, 0, w, h, 12)
        c.clipPath(clip, stroke=0, fill=0)
        c.setFillColor(BRAND_DARK)
        c.roundRect(0, 0, w, h, 12, stroke=0, fill=1)
        c.setFillColor(BRAND)
        c.circle(w - 30, h - 22, 46, stroke=0, fill=1)
        c.setFillColor(colors.Color(1, 1, 1, alpha=0.10))
        c.circle(26, 8, 56, stroke=0, fill=1)
        c.setFillColor(colors.Color(1, 1, 1, alpha=0.85))
        c.setFont(FONT_B, 7.5)
        c.drawString(16, h - 22, "F O R M A")
        c.setFillColor(WHITE)
        c.setFont(FONT_B, 22)
        c.drawString(16, h - 48, self.title[:48])
        c.setFont(FONT, 8.8)
        y = h - 63
        for line in self.subtitle_lines[:2]:
            c.drawString(16, y, line)
            y -= 11
        c.setFillColor(colors.Color(1, 1, 1, alpha=0.82))
        c.setFont(FONT, 7.4)
        c.drawString(16, 12, self.meta[:130])
        c.restoreState()


class ChartFlowable(Flowable):
    def __init__(self, title, labels, series, kind="bar", goal=None, unit="", note="", height=174):
        super().__init__()
        self.title = title
        self.labels = list(labels or [])
        self.series = []
        count = len(self.labels)
        for s in series or []:
            values = list(s.get("values") or [])
            values = (values + [0.0] * count)[:count]
            self.series.append({"name": s.get("name", ""), "values": [max(0.0, float(v or 0)) for v in values], "color": s.get("color", BRAND)})
        self.kind = kind
        self.goal = float(goal) if goal and goal > 0 else None
        self.unit = unit
        self.note = note
        self.height = height

    def wrap(self, availWidth, availHeight):
        self.width = availWidth
        return availWidth, self.height

    def _axis_max(self):
        values = [v for s in self.series for v in s["values"]]
        if self.goal:
            values.append(self.goal)
        top = max(values) if values else 0
        if top <= 0:
            return 1.0
        exp = math.floor(math.log10(top))
        base = 10 ** exp
        frac = top / base
        nice = 1 if frac <= 1 else 2 if frac <= 2 else 2.5 if frac <= 2.5 else 5 if frac <= 5 else 10
        return nice * base

    def _axis_label(self, value):
        if value >= 1000:
            k = value / 1000
            return f"{analytics.fmt_num(k, 0 if abs(k) >= 10 else 1)}k"
        return analytics.fmt_num(value, 0 if value == round(value) else 1)

    def draw(self):
        c = self.canv
        w, h = self.width, self.height
        c.saveState()
        c.setFillColor(INK)
        c.setFont(FONT_B, 9.2)
        c.drawString(0, h - 11, self.title[:90])
        # legenda
        lx = 0
        ly = h - 24
        c.setFont(FONT, 6.8)
        for s in self.series:
            c.setFillColor(s["color"])
            c.roundRect(lx, ly, 6, 6, 1, stroke=0, fill=1)
            lx += 9
            c.setFillColor(MUTED)
            c.drawString(lx, ly + 0.5, s["name"][:26])
            lx += c.stringWidth(s["name"][:26], FONT, 6.8) + 11
        if self.goal:
            c.setStrokeColor(BRAND)
            c.setLineWidth(1.1)
            c.setDash([3, 2], 0)
            c.line(lx, ly + 3, lx + 13, ly + 3)
            c.setDash()
            lx += 16
            c.setFillColor(BRAND)
            label = f"Obiettivo {analytics.fmt_num(self.goal, 1 if self.goal != round(self.goal) else 0)} {self.unit}".strip()
            c.drawString(lx, ly + 0.5, label)
        elif self.unit:
            c.setFillColor(MUTED)
            c.drawRightString(w, ly + 0.5, f"Unità: {self.unit}")
        # area grafico
        left, right = 34, w - 6
        bottom = 30
        top = h - 38
        chart_w, chart_h = right - left, top - bottom
        axis_max = self._axis_max()
        c.setFont(FONT, 6.4)
        for step in range(5):
            frac = step / 4
            gy = bottom + frac * chart_h
            c.setStrokeColor(BORDER)
            c.setLineWidth(0.35 if step else 0.65)
            c.line(left, gy, right, gy)
            c.setFillColor(MUTED)
            c.drawRightString(left - 4, gy - 2.2, self._axis_label(axis_max * frac))
        count = len(self.labels)
        if count == 0:
            c.restoreState()
            return
        group_w = chart_w / count
        if self.kind == "bar":
            n = max(1, len(self.series))
            inner = group_w * 0.68
            gap = 1.2 if n > 1 else 0
            bar_w = max(1.2, (inner - gap * (n - 1)) / n)
            for si, s in enumerate(self.series):
                c.setFillColor(s["color"])
                for i, value in enumerate(s["values"]):
                    if value <= 0:
                        continue
                    bh = value / axis_max * chart_h
                    bx = left + group_w * i + (group_w - inner) / 2 + si * (bar_w + gap)
                    c.roundRect(bx, bottom, bar_w, bh, min(1.5, bar_w / 2), stroke=0, fill=1)
        else:
            s = self.series[0]
            values = s["values"]
            pts = []
            for i, value in enumerate(values):
                px = left + group_w * (i + 0.5) if count > 1 else left + chart_w / 2
                py = bottom + (value / axis_max) * chart_h
                pts.append((px, py))
            if len(pts) > 1:
                c.setStrokeColor(s["color"])
                c.setLineWidth(1.7)
                p = c.beginPath()
                p.moveTo(*pts[0])
                for pt in pts[1:]:
                    p.lineTo(*pt)
                c.drawPath(p, stroke=1, fill=0)
            c.setFillColor(s["color"])
            for px, py in pts:
                c.circle(px, py, 2.2, stroke=0, fill=1)
        if self.goal:
            gy = bottom + (self.goal / axis_max) * chart_h
            c.setStrokeColor(BRAND)
            c.setLineWidth(1.1)
            c.setDash([3, 2], 0)
            c.line(left, gy, right, gy)
            c.setDash()
        # etichette asse x
        max_labels = 8
        step = max(1, int(math.ceil(count / max_labels)))
        c.setFillColor(MUTED)
        c.setFont(FONT, 6.2)
        for i in range(0, count, step):
            cx = left + group_w * (i + 0.5)
            c.drawCentredString(cx, bottom - 10, str(self.labels[i])[:14])
        if self.note:
            c.setFillColor(MUTED)
            c.setFont(FONT, 6.4)
            lines = simpleSplit(self.note, FONT, 6.4, w)[:2]
            ny = 13 if len(lines) > 1 else 7
            for line in lines:
                c.drawString(0, ny, line)
                ny -= 7.5
        c.restoreState()


# MARK: Helpers contenuto PDF


def _stat_cards(items):
    cards = []
    for title, value, color in items:
        color_hex = color.hexval().replace("0x", "#") if hasattr(color, "hexval") else "#0E9E70"
        html = (
            f'<font name="{FONT_B}" size="6.3" color="#667085">{xml_escape(title.upper())}</font><br/>'
            f'<font name="{FONT_B}" size="11.5" color="{color_hex}">{xml_escape(value)}</font>'
        )
        cards.append(Paragraph(html, ParagraphStyle("Stat", fontName=FONT, fontSize=8, leading=10.5)))
    rows = []
    for i in range(0, len(cards), 3):
        row = cards[i:i + 3]
        while len(row) < 3:
            row.append("")
        rows.append(row)
    if not rows:
        return []
    col_w = USABLE_W / 3
    table = Table(rows, colWidths=[col_w] * 3)
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), LIGHT),
        ("BOX", (0, 0), (-1, -1), 0.4, BORDER),
        ("INNERGRID", (0, 0), (-1, -1), 0.4, colors.white),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 7),
        ("RIGHTPADDING", (0, 0), (-1, -1), 7),
        ("TOPPADDING", (0, 0), (-1, -1), 7),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
    ]))
    return [table, Spacer(1, 7)]


def _table(headers, rows, widths, aligns=None, header_bg=BRAND_DARK, font_size=7.4):
    if not rows:
        return [P("Nessun dato disponibile.", STYLE_MUTED), Spacer(1, 4)]
    aligns = aligns or [TA_LEFT] * len(headers)
    total = sum(widths) or 1
    col_widths = [USABLE_W * w / total for w in widths]
    data = [[P_cell(h, aligns[i], header=True, size=font_size - 0.2) for i, h in enumerate(headers)]]
    for row in rows:
        cells = []
        for i, _ in enumerate(headers):
            value = _safe(row[i]) if i < len(row) else ""
            cells.append(P_cell(value, aligns[i], size=font_size))
        data.append(cells)
    table = Table(data, colWidths=col_widths, repeatRows=1)
    style = [
        ("BACKGROUND", (0, 0), (-1, 0), header_bg),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [WHITE, LIGHT]),
        ("LINEBELOW", (0, 0), (-1, -1), 0.3, BORDER),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 3.5),
        ("RIGHTPADDING", (0, 0), (-1, -1), 3.5),
        ("TOPPADDING", (0, 0), (-1, -1), 3.2),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3.2),
    ]
    table.setStyle(TableStyle(style))
    result = [table, Spacer(1, 7)]
    return result


def _heading(text, style=STYLE_H2):
    return [Spacer(1, 2), P(text, style)]


# MARK: Sezioni PDF


def _build_cover(snapshot, content_label, subtitle, generated_at, period_text=None):
    meta = f"Generato il {generated_at}"
    if period_text:
        meta += f" · Periodo statistiche: {period_text}"
    return [CoverFlowable(content_label, subtitle, meta), Spacer(1, 12)]


def _section_plans(snap):
    story = []
    plans = snap["workoutPlans"]
    story += _heading(f"Schede di allenamento · {len(plans)}")
    if not plans:
        story.append(P("Nessuna scheda di allenamento salvata.", STYLE_MUTED))
        return story
    for plan in plans:
        exercises = plan["exercises"]
        story.append(P(plan["name"], STYLE_H3))
        updated = analytics.local_datetime_text(plan["updatedAt"])
        story.append(P(f"{len(exercises)} esercizi · {sum(e['targetSets'] for e in exercises)} serie totali · ultima modifica {updated}", STYLE_MUTED))
        if plan.get("planDescription"):
            story.append(P(f"Descrizione: {plan['planDescription']}", STYLE_BODY))
        if plan.get("notes"):
            story.append(P(f"Note: {plan['notes']}", STYLE_MUTED))
        rows = []
        for ex in sorted(exercises, key=lambda e: (e.get("orderIndex", 0), e["name"])):
            note_parts = [p for p in [ex.get("exerciseDescription") or "", ex.get("notes") or ""] if p]
            weight = f"{analytics.fmt_num(ex['targetWeight'], 2)} kg" if ex["targetWeight"] > 0 else "Corpo libero"
            rows.append([ex["name"], ex["muscleGroupRaw"], f"{ex['targetSets']} × {ex['targetReps']}", weight, f"{ex['restSeconds']} s", " · ".join(note_parts)])
        story += _table(["Esercizio", "Gruppo", "Serie × rip.", "Peso", "Recupero", "Descrizione e note"], rows, [0.23, 0.13, 0.11, 0.12, 0.10, 0.31], [TA_LEFT, TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_LEFT], BRAND_DARK)
        story.append(Spacer(1, 5))
    return story


def _section_history(snap):
    story = []
    sessions = analytics.completed_sessions(snap)
    story += _heading(f"Storico allenamenti · {len(sessions)} sessioni")
    if not sessions:
        story.append(P("Nessuna sessione di allenamento completata nello storico.", STYLE_MUTED))
        return story
    total_duration = sum(analytics.session_duration(s) for s in sessions)
    total_volume = sum(analytics.session_totals(s)["volume"] for s in sessions)
    total_sets = sum(analytics.session_totals(s)["completedSets"] for s in sessions)
    story += _stat_cards([
        ("Sessioni completate", str(len(sessions)), BRAND),
        ("Durata totale", analytics.fmt_duration(total_duration), SCHEDULE),
        ("Volume sollevato", analytics.fmt_kg(total_volume) if total_volume > 0 else "Non disponibile", ENERGY),
        ("Serie completate", str(total_sets), PROGRESS),
    ])
    rows = []
    for s in sessions:
        totals = analytics.session_totals(s)
        rows.append([
            analytics.local_datetime_text(s["startDate"]), s["planNameSnapshot"] or "Allenamento",
            analytics.fmt_duration(analytics.session_duration(s)), len(s["exercises"]),
            f"{totals['completedSets']}/{totals['totalSets']}",
            analytics.fmt_kg(totals["volume"]) if totals["volume"] > 0 else "—", s["notes"],
        ])
    story += _table(["Data", "Scheda", "Durata", "Esercizi", "Serie", "Volume", "Note"], rows, [0.17, 0.24, 0.10, 0.08, 0.09, 0.11, 0.21], [TA_LEFT, TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_LEFT], BRAND_DARK)
    story += _heading("Dettaglio delle sessioni", STYLE_H3)
    for s in sessions:
        story.append(P(f"{analytics.local_datetime_text(s['startDate'])} · {s['planNameSnapshot'] or 'Allenamento'}", STYLE_H3))
        totals = analytics.session_totals(s)
        story.append(P(f"Durata {analytics.fmt_duration(analytics.session_duration(s))} · Serie {totals['completedSets']} su {totals['totalSets']} · Volume {analytics.fmt_kg(totals['volume'])}", STYLE_MUTED))
        if s.get("notes"):
            story.append(P(f"Note: {s['notes']}", STYLE_SMALL))
        rows = []
        for ex in sorted(s["exercises"], key=lambda e: (e.get("orderIndex", 0), e["name"])):
            sets = sorted(ex.get("sets", []), key=lambda x: x.get("setNumber", 0))
            if not sets:
                rows.append([ex["name"], "—", "—", "—", "—", "Sì" if ex.get("isCompleted") else "No"])
            for st in sets:
                rows.append([ex["name"], st["setNumber"], max(0, st["reps"]), f"{analytics.fmt_num(max(0, st['weight']), 2)} kg", f"{analytics.fmt_num(analytics.set_volume(st), 2)} kg" if st.get("isCompleted") else "—", "Sì" if st.get("isCompleted") else "No"])
        story += _table(["Esercizio", "Serie", "Rip.", "Peso", "Volume", "Completata"], rows, [0.36, 0.08, 0.09, 0.15, 0.17, 0.15], [TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER], BRAND_DARK, 7.0)
    return story


def _section_health(snap, start, end):
    story = []
    workouts = snap["healthWorkouts"]
    story += _heading(f"Dati Apple Watch e Apple Salute · {len(workouts)} allenamenti")
    if not workouts:
        story.append(P("Nessun allenamento importato da Apple Salute.", STYLE_MUTED))
        return story
    summary = analytics.health_summary(snap, start, end)
    story += _stat_cards([
        ("Allenamenti importati", str(len(workouts)), HEALTH),
        ("Durata totale", analytics.fmt_duration(summary["totalDuration"]), SCHEDULE),
        ("Calorie attive", analytics.fmt_kcal(summary["totalActiveEnergy"]) if summary["activeEnergyCount"] else "Non disponibile", ENERGY),
        ("Distanza", analytics.fmt_distance(summary["totalDistanceMeters"]) if summary["distanceCount"] else "Non disponibile", BRAND),
        ("FC media", f"{analytics.fmt_num(summary['averageHeartRate'], 0)} bpm" if summary["averageHeartRate"] is not None else "Non disponibile", HEALTH),
        ("Con frequenza cardiaca", f"{summary['heartRateCount']} su {len(workouts)}", PROGRESS),
    ])
    rows = []
    for w in workouts:
        rows.append([
            analytics.local_datetime_text(w["startDate"]), w["activityName"], analytics.fmt_duration(w.get("durationSeconds")),
            analytics.fmt_num(w.get("activeEnergyKcal"), 0) if w.get("activeEnergyKcal") is not None else "—",
            analytics.fmt_distance(w.get("distanceMeters")) if w.get("distanceMeters") is not None else "—",
            analytics.fmt_num(w.get("averageHeartRate"), 0) if w.get("averageHeartRate") is not None else "—",
            analytics.fmt_num(w.get("maxHeartRate"), 0) if w.get("maxHeartRate") is not None else "—",
            w.get("sourceName") or "—",
        ])
    story += _table(["Data", "Attività", "Durata", "kcal attive", "Distanza", "FC media", "FC max", "Fonte"], rows, [0.16, 0.19, 0.10, 0.10, 0.11, 0.10, 0.10, 0.14], [TA_LEFT, TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_LEFT], HEALTH)
    story.append(P("Il simbolo — indica un dato non registrato o non disponibile in Apple Salute. FC in battiti al minuto.", STYLE_NOTE))
    asc = sorted(workouts, key=lambda w: db.parse_iso(w["startDate"]))
    energy = [w for w in asc if w.get("activeEnergyKcal") is not None]
    if energy:
        story.append(Spacer(1, 6))
        story.append(ChartFlowable("Calorie attive per allenamento", [analytics.date_compact(analytics.local_date_of(w["startDate"])) for w in energy], [{"name": "Calorie attive", "values": [w["activeEnergyKcal"] for w in energy], "color": ENERGY}], "bar", None, "kcal", f"Solo allenamenti con calorie attive registrate ({len(energy)} su {len(workouts)})."))
    hr = [w for w in asc if w.get("averageHeartRate") is not None]
    if hr:
        story.append(Spacer(1, 4))
        story.append(ChartFlowable("Frequenza cardiaca media per allenamento", [analytics.date_compact(analytics.local_date_of(w["startDate"])) for w in hr], [{"name": "FC media", "values": [w["averageHeartRate"] for w in hr], "color": HEALTH}], "line", None, "bpm", f"Solo allenamenti con frequenza cardiaca media disponibile ({len(hr)} su {len(workouts)})."))
    story += _heading("Origine dei dati", STYLE_H3)
    rows = [[analytics.local_datetime_text(w["startDate"]), w["activityName"], w.get("sourceName") or "—", w.get("sourceBundleID") or "—", w.get("deviceName") or "—", len(w.get("heartRateSamples", []))] for w in workouts]
    story += _table(["Data", "Attività", "Fonte", "Bundle identifier", "Dispositivo", "Campioni FC"], rows, [0.17, 0.19, 0.19, 0.20, 0.15, 0.10], [TA_LEFT, TA_LEFT, TA_LEFT, TA_LEFT, TA_LEFT, TA_CENTER], HEALTH, 6.8)
    return story


def _section_nutrition_plans(snap):
    story = []
    plans = snap["nutritionPlans"]
    story += _heading(f"Piani alimentari · {len(plans)}")
    if not plans:
        story.append(P("Nessun piano alimentare salvato.", STYLE_MUTED))
        return story
    for plan in plans:
        totals = analytics.food_totals([item for meal in plan["meals"] for item in meal.get("items", [])])
        story.append(P(plan["name"], STYLE_H3))
        story.append(P(f"{len(plan['meals'])} pasti · totale giornata {analytics.fmt_kcal(totals['calories'])} · P {analytics.fmt_g(totals['protein'])} · C {analytics.fmt_g(totals['carbs'])} · G {analytics.fmt_g(totals['fat'])}", STYLE_MUTED))
        if plan.get("planDescription"):
            story.append(P(f"Descrizione: {plan['planDescription']}", STYLE_BODY))
        if plan.get("notes"):
            story.append(P(f"Note: {plan['notes']}", STYLE_MUTED))
        for meal in plan["meals"]:
            mt = analytics.meal_totals(meal)
            story.append(P(f"{meal['name']} · {analytics.fmt_kcal(mt['calories'])}", STYLE_H3))
            if meal.get("notes"):
                story.append(P(f"Note: {meal['notes']}", STYLE_MUTED))
            items = meal.get("items", [])
            if not items:
                story.append(P("Nessun alimento inserito in questo pasto.", STYLE_MUTED))
            else:
                rows = [[i["name"], f"{analytics.fmt_num(i['quantity'], 2)} {i['unit']}", analytics.fmt_num(i["calories"]), analytics.fmt_num(i["protein"]), analytics.fmt_num(i["carbs"]), analytics.fmt_num(i["fat"]), i.get("notes") or ""] for i in items]
                story += _table(["Alimento", "Quantità", "kcal", "Proteine g", "Carb. g", "Grassi g", "Note"], rows, [0.27, 0.14, 0.09, 0.10, 0.09, 0.09, 0.22], [TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_LEFT], NUTRITION, 7.0)
        story.append(Spacer(1, 5))
    story.append(P("I valori nutrizionali sono quelli inseriti dall'utente e non provengono da banche dati esterne. I piani sono promemoria personali e non costituiscono prescrizioni mediche o nutrizionali.", STYLE_NOTE))
    return story


def _section_nutrition_history(snap, start, end):
    story = []
    summary = analytics.nutrition_summary(snap, start, end)
    has_consumed = any(day.get("consumedMeals") for day in snap["nutritionDays"])
    story += _heading(f"Storico alimentazione · {summary['recordedDayCount']} giorni registrati")
    if not has_consumed:
        story.append(P("Nessun pasto consumato registrato nello storico alimentare.", STYLE_MUTED))
        return story
    avg = summary["dailyAverage"]
    story += _stat_cards([
        ("Giorni registrati", str(summary["recordedDayCount"]), NUTRITION),
        ("Media giornaliera", analytics.fmt_kcal(avg["calories"]), ENERGY),
        ("Aderenza pasti previsti", analytics.fmt_percent(summary["adherence"]) if summary["adherence"] is not None else "—", BRAND),
        ("Pasti fuori piano", str(summary["unplannedMeals"]), PROGRESS),
    ])
    if summary["daily"]:
        rows = [[analytics.date_long(d["date"]), analytics.fmt_num(d["totals"]["calories"], 0), analytics.fmt_num(d["totals"]["protein"], 1), analytics.fmt_num(d["totals"]["carbs"], 1), analytics.fmt_num(d["totals"]["fat"], 1), d["recordedMealCount"], f"{d['plannedConsumedCount']} / {d['plannedMealCount']}"] for d in summary["daily"]]
        story += _table(["Data", "kcal", "Proteine g", "Carboidrati g", "Grassi g", "Pasti registrati", "Previsti consumati"], rows, [0.27, 0.10, 0.12, 0.14, 0.11, 0.12, 0.14], [TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER], NUTRITION, 7.2)
        story.append(P("La media giornaliera è calcolata solo sui giorni con almeno un alimento consumato registrato.", STYLE_NOTE))
    story += _heading("Dettaglio alimenti consumati", STYLE_H3)
    rows = []
    for day in snap["nutritionDays"]:
        planned_ids = {m["id"] for m in day.get("plannedMeals", [])}
        for meal in day.get("consumedMeals", []):
            linked = meal.get("plannedMealID") in planned_ids
            origin = "Da piano" if linked else "Extra"
            if not meal.get("items"):
                rows.append([day["date"], meal["name"], origin, "—", "—", "—", "—", "—", "—"])
            for item in meal.get("items", []):
                rows.append([day["date"], meal["name"], origin, item["name"], f"{analytics.fmt_num(item['quantity'], 2)} {item['unit']}", analytics.fmt_num(item["calories"]), analytics.fmt_num(item["protein"]), analytics.fmt_num(item["carbs"]), analytics.fmt_num(item["fat"])])
    if not rows:
        story.append(P("Nessun alimento consumato registrato.", STYLE_MUTED))
    else:
        story += _table(["Data", "Pasto", "Origine", "Alimento", "Quantità", "kcal", "P g", "C g", "G g"], rows, [0.12, 0.13, 0.09, 0.23, 0.14, 0.08, 0.07, 0.07, 0.07], [TA_LEFT, TA_LEFT, TA_CENTER, TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER], NUTRITION, 6.8)
    return story


def _section_statistics(snap, start, end, settings):
    story = []
    training = analytics.training_summary(snap, start, end)
    nutrition = analytics.nutrition_summary(snap, start, end)
    histories = analytics.exercise_histories(snap)
    story += _heading(f"Statistiche complessive · {analytics.range_label(start, end)}")
    story.append(Spacer(1, 2))
    story.append(P("Allenamento", STYLE_H3))
    story += _stat_cards([
        ("Allenamenti in app", str(len(training["sessions"])), BRAND),
        ("Allenamenti Apple Watch", str(training["healthCount"]), HEALTH),
        ("Durata in app", analytics.fmt_duration(training["totalDuration"]), SCHEDULE),
        ("Volume sollevato", analytics.fmt_kg(training["totalVolume"]) if training["hasVolumeData"] else "Non disponibile", ENERGY),
        ("Aderenza al piano", analytics.fmt_percent(training["adherence"]) if training["adherence"] is not None else "—", PROGRESS),
        ("Serie completate", str(training["completedSets"]), BRAND),
    ])
    avg_parts = []
    if training["averagePerWeek"] is not None:
        avg_parts.append(f"{analytics.fmt_num(training['averagePerWeek'], 1)} a settimana")
    if training["averagePerMonth"] is not None:
        avg_parts.append(f"{analytics.fmt_num(training['averagePerMonth'], 1)} al mese")
    avg_text = ("Media allenamenti in app: " + " · ".join(avg_parts) + ".") if avg_parts else "Media allenamenti in app non calcolata: il periodo è inferiore a una settimana."
    story.append(P(f"{avg_text} Eventi completati {training['completedEvents']} su {training['totalEvents']} nel periodo (programmati non completati: {training['pendingEvents']}, saltati: {training['skippedEvents']}).", STYLE_MUTED))
    if training["sessions"] or training["healthCount"]:
        series = [{"name": "In app", "values": [b["appCount"] for b in training["buckets"]], "color": BRAND}]
        if training["hasHealthData"]:
            series.append({"name": "Apple Watch", "values": [b["healthCount"] for b in training["buckets"]], "color": HEALTH})
        story.append(Spacer(1, 4))
        story.append(ChartFlowable(f"Frequenza allenamenti per {training['granularity']}", [b["label"] for b in training["buckets"]], series, "bar", None, "allenamenti", "Origini distinte: allenamenti registrati nell'app e allenamenti importati da Apple Salute."))
        rows = [[b["label"], b["start"].isoformat(), (b["end"] - timedelta(days=1)).isoformat(), b["appCount"], analytics.fmt_num(b["appDuration"] / 60, 1), analytics.fmt_num(b["volume"], 1) if b["volume"] > 0 else "—", b["healthCount"], analytics.fmt_num(b["healthDuration"] / 60, 1)] for b in training["buckets"]]
        story += _table(["Periodo", "Inizio", "Fine", "App", "Minuti app", "Volume kg", "Watch", "Minuti Watch"], rows, [0.13, 0.12, 0.12, 0.08, 0.14, 0.15, 0.10, 0.16], [TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER], BRAND_DARK, 6.9)
    else:
        story.append(P("Nessun allenamento registrato o importato nel periodo.", STYLE_MUTED))

    story.append(P("Esercizi e record personali", STYLE_H3))
    with_records = [h for h in histories if h["records"]["hasAnyRecord"]]
    if not with_records:
        story.append(P("Nessuna serie completata con valori registrati: non sono disponibili record o progressioni per esercizio.", STYLE_MUTED))
    else:
        rows = []
        for h in with_records:
            r = h["records"]
            rows.append([h["name"], f"{analytics.fmt_num(r['maxWeight'], 2)} kg" if r["maxWeight"] is not None else "—", r["maxWeightReps"] if r["maxWeightReps"] is not None else "—", f"{analytics.fmt_num(r['maxVolume'], 2)} kg" if r["maxVolume"] is not None else "—", analytics.date_short(r["maxWeightDate"].date()) if r["maxWeightDate"] else (analytics.date_short(r["maxVolumeDate"].date()) if r["maxVolumeDate"] else "—")])
        story += _table(["Esercizio", "Carico massimo", "Rip. al carico max", "Volume massimo", "Data record"], rows, [0.30, 0.17, 0.15, 0.20, 0.18], [TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER], BRAND_DARK, 7.2)
        chart_histories = sorted([h for h in histories if any(p["maxWeight"] > 0 for p in h["points"])], key=lambda h: -h["sessionCount"])[:3]
        for h in chart_histories:
            pts = [p for p in h["points"] if p["maxWeight"] > 0]
            story.append(Spacer(1, 4))
            story.append(ChartFlowable(f"Carico massimo – {h['name']}", [analytics.date_compact(p["dateDay"]) for p in pts], [{"name": "Carico massimo", "values": [p["maxWeight"] for p in pts], "color": PROGRESS}], "line", None, "kg", f"Solo sessioni con carico maggiore di zero per l'esercizio ({len(pts)})."))

    story.append(P("Alimentazione", STYLE_H3))
    avg = nutrition["dailyAverage"]
    story += _stat_cards([
        ("Giorni registrati", str(nutrition["recordedDayCount"]), NUTRITION),
        ("Media calorie", analytics.fmt_kcal(avg["calories"]) if nutrition["recordedDayCount"] else "Non disponibile", ENERGY),
        ("Media proteine", analytics.fmt_g(avg["protein"]) if nutrition["recordedDayCount"] else "Non disponibile", BRAND),
        ("Media carboidrati", analytics.fmt_g(avg["carbs"]) if nutrition["recordedDayCount"] else "Non disponibile", SCHEDULE),
        ("Media grassi", analytics.fmt_g(avg["fat"]) if nutrition["recordedDayCount"] else "Non disponibile", NUTRITION),
        ("Aderenza pasti previsti", analytics.fmt_percent(nutrition["adherence"]) if nutrition["adherence"] is not None else "—", PROGRESS),
    ])
    if nutrition["recordedDayCount"] == 0:
        story.append(P("Nessun giorno con alimenti consumati registrato nel periodo.", STYLE_MUTED))
    else:
        goal = float(settings.get("dailyCalorieGoal") or 0)
        if len(nutrition["daily"]) <= 31:
            story.append(ChartFlowable("Calorie consumate per giorno", [analytics.date_compact(d["date"]) for d in nutrition["daily"]], [{"name": "Calorie", "values": [d["totals"]["calories"] for d in nutrition["daily"]], "color": NUTRITION}], "bar", goal if goal > 0 else None, "kcal", ("Linea tratteggiata: obiettivo giornaliero impostato (" + analytics.fmt_kcal(goal) + ").") if goal > 0 else "Nessun obiettivo giornaliero impostato."))
        else:
            uses_months = len(nutrition["monthlyAverages"]) > 1
            source = nutrition["monthlyAverages"] if uses_months else nutrition["weeklyAverages"]
            labels = [analytics.date_compact(b["start"]) if not uses_months else f"{analytics.MONTHS_SHORT[b['start'].month - 1]} {str(b['start'].year)[2:]}" for b in source]
            title = "Media giornaliera calorie per mese" if uses_months else "Media giornaliera calorie per settimana"
            story.append(ChartFlowable(title, labels, [{"name": "Media calorie", "values": [b["average"]["calories"] for b in source], "color": NUTRITION}], "bar", goal if goal > 0 else None, "kcal", "Media calcolata sui giorni registrati di ciascun periodo. Linea tratteggiata: obiettivo giornaliero, se impostato."))
        use_months = len(nutrition["monthlyAverages"]) >= 2
        avg_rows = nutrition["monthlyAverages"] if use_months else nutrition["weeklyAverages"]
        rows = []
        for b in avg_rows:
            label = b["label"] if use_months else f"Settimana del {analytics.date_compact(b['start'])}"
            rows.append([label, b["dayCount"], analytics.fmt_num(b["average"]["calories"], 0), analytics.fmt_num(b["average"]["protein"], 1), analytics.fmt_num(b["average"]["carbs"], 1), analytics.fmt_num(b["average"]["fat"], 1)])
        story += _table(["Periodo", "Giorni registrati", "Media kcal", "Media proteine g", "Media carboidrati g", "Media grassi g"], rows, [0.28, 0.14, 0.14, 0.15, 0.15, 0.14], [TA_LEFT, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER, TA_CENTER], NUTRITION, 7.0)
    story.append(P("Le statistiche descrivono i dati registrati. Eventuali sovrapposizioni temporali tra alimentazione e allenamento non vengono interpretate come rapporti di causa-effetto.", STYLE_NOTE))
    return story


# MARK: Entry point


FILE_LABELS = {
    "complete": "Report_completo", "workoutPlans": "Schede_allenamento", "workoutHistory": "Storico_allenamenti",
    "healthWorkouts": "Apple_Watch", "nutritionPlans": "Piani_alimentari", "nutritionHistory": "Storico_alimentazione",
    "statistics": "Statistiche",
}
CONTENT_TITLES = {
    "complete": "Report completo", "workoutPlans": "Schede di allenamento", "workoutHistory": "Storico allenamenti",
    "healthWorkouts": "Dati Apple Watch", "nutritionPlans": "Piani alimentari", "nutritionHistory": "Storico alimentazione",
    "statistics": "Statistiche",
}
CONTENT_SUMMARIES = {
    "complete": "Tutte le sezioni: schede, storico, Apple Watch, alimentazione e statistiche.",
    "workoutPlans": "Schede con esercizi, serie, ripetizioni, carichi, recuperi e note.",
    "workoutHistory": "Sessioni completate con serie eseguite, carichi, volume, durata e note.",
    "healthWorkouts": "Allenamenti importati da Apple Salute con origine e parametri registrati.",
    "nutritionPlans": "Piani alimentari con pasti, alimenti e valori nutrizionali inseriti.",
    "nutritionHistory": "Pasti realmente consumati e giornate registrate.",
    "statistics": "Statistiche complessive di allenamento, esercizi e alimentazione.",
}


def export_pdf(conn, content):
    if content not in CONTENT_TITLES:
        raise core.ActionError("Contenuto di esportazione non valido.")
    snap = core.snapshot(conn)
    start, end = analytics.report_period(snap)
    now_local = datetime.now()
    stamp = now_local.strftime("%Y-%m-%d_%H%M%S")
    generated_at = now_local.strftime("%d/%m/%Y, %H:%M")
    period_text = analytics.range_label(start, end) if content == "statistics" else None
    story = _build_cover(snap, CONTENT_TITLES[content], CONTENT_SUMMARIES[content], generated_at, period_text)

    if content == "complete":
        story.append(P("Indice del report", STYLE_H2))
        index_rows = [
            ["01", "Schede di allenamento", "Esercizi, serie, ripetizioni, carichi e recuperi."],
            ["02", "Storico allenamenti", "Sessioni completate e dettaglio delle serie eseguite."],
            ["03", "Dati Apple Watch", "Allenamenti importati da Apple Salute con origine e parametri registrati."],
            ["04", "Piani alimentari", "Pasti, alimenti e valori nutrizionali inseriti manualmente."],
            ["05", "Storico alimentazione", "Giornate registrate, pasti consumati e alimenti."],
            ["06", "Statistiche", "Riepiloghi, grafici, record personali e medie alimentari."],
        ]
        story += _table(["#", "Sezione", "Contenuto"], index_rows, [0.07, 0.27, 0.66], [TA_CENTER, TA_LEFT, TA_LEFT], BRAND_DARK, 8)

    sections = []
    if content in ("complete", "workoutPlans"):
        sections.append(lambda: _section_plans(snap))
    if content in ("complete", "workoutHistory"):
        sections.append(lambda: _section_history(snap))
    if content in ("complete", "healthWorkouts"):
        sections.append(lambda: _section_health(snap, start, end))
    if content in ("complete", "nutritionPlans"):
        sections.append(lambda: _section_nutrition_plans(snap))
    if content in ("complete", "nutritionHistory"):
        sections.append(lambda: _section_nutrition_history(snap, start, end))
    if content in ("complete", "statistics"):
        sections.append(lambda: _section_statistics(snap, start, end, snap["settings"]))

    for idx, builder in enumerate(sections):
        if content == "complete" and idx > 0:
            story.append(PageBreak())
        story += builder()

    story.append(Spacer(1, 10))
    story.append(P("Documento generato localmente da FormaWeb. I dati provengono esclusivamente dall'archivio locale dell'app e, per la sezione Apple Watch, da dati importati da Apple Salute. Forma non fornisce prescrizioni mediche o nutrizionali.", STYLE_NOTE))

    title = f"Forma – {CONTENT_TITLES[content]}"

    def draw_header_footer(canvas, doc):
        canvas.saveState()
        canvas.setFont(FONT_B, 7.5)
        canvas.setFillColor(BRAND_DARK)
        canvas.drawString(MARGIN_X, PAGE_H - 30, "F O R M A")
        canvas.setFont(FONT, 7)
        canvas.setFillColor(MUTED)
        canvas.drawRightString(PAGE_W - MARGIN_X, PAGE_H - 30, f"Report Forma · {CONTENT_TITLES[content]}")
        canvas.setStrokeColor(BORDER)
        canvas.setLineWidth(0.5)
        canvas.line(MARGIN_X, PAGE_H - 37, PAGE_W - MARGIN_X, PAGE_H - 37)
        canvas.line(MARGIN_X, 31, PAGE_W - MARGIN_X, 31)
        canvas.setFont(FONT, 6.4)
        canvas.setFillColor(MUTED)
        canvas.drawString(MARGIN_X, 21, f"Forma · Documento generato il {generated_at}")
        canvas.drawRightString(PAGE_W - MARGIN_X, 21, f"Pagina {doc.page}")
        canvas.restoreState()

    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer, pagesize=A4, leftMargin=MARGIN_X, rightMargin=MARGIN_X,
        topMargin=MARGIN_TOP, bottomMargin=MARGIN_BOTTOM,
        title=title, author="Forma", creator="FormaWeb",
    )
    doc.build(story, onFirstPage=draw_header_footer, onLaterPages=draw_header_footer)
    return f"Forma_{FILE_LABELS[content]}_{stamp}.pdf", "application/pdf", buffer.getvalue()


