/* FormaWeb — generazione PDF nel browser (modalità statica / Vercel) con jsPDF */
(function () {
  'use strict';
  const W = 595.28, H = 841.89, MX = 36, TOP = 58, BOTTOM = 48;
  const CW = W - MX * 2;
  const C = {
    ink: [23, 28, 36], muted: [102, 112, 133], brand: [14, 158, 112], brandDark: [11, 90, 71],
    nutrition: [242, 107, 69], health: [229, 56, 92], energy: [232, 148, 10], schedule: [37, 117, 235],
    progress: [101, 87, 224], light: [242, 245, 247], border: [220, 226, 232], white: [255, 255, 255],
  };
  const TITLES = {
    complete: 'Report completo', workoutPlans: 'Schede di allenamento', workoutHistory: 'Storico allenamenti',
    healthWorkouts: 'Dati Apple Watch', nutritionPlans: 'Piani alimentari', nutritionHistory: 'Storico alimentazione', statistics: 'Statistiche',
  };
  const SUMMARIES = {
    complete: 'Tutte le sezioni: schede, storico, Apple Watch, alimentazione e statistiche.',
    workoutPlans: 'Schede con esercizi, serie, ripetizioni, carichi, recuperi e note.',
    workoutHistory: 'Sessioni completate con serie eseguite, carichi, volume, durata e note.',
    healthWorkouts: 'Allenamenti importati da Apple Salute con origine e parametri registrati.',
    nutritionPlans: 'Piani alimentari con pasti, alimenti e valori nutrizionali inseriti.',
    nutritionHistory: 'Pasti realmente consumati e giornate registrate.',
    statistics: 'Statistiche complessive di allenamento, esercizi e alimentazione.',
  };
  const FILE = { complete: 'Report_completo', workoutPlans: 'Schede_allenamento', workoutHistory: 'Storico_allenamenti', healthWorkouts: 'Apple_Watch', nutritionPlans: 'Piani_alimentari', nutritionHistory: 'Storico_alimentazione', statistics: 'Statistiche' };

  function makeDoc() {
    const jsPDFCtor = window.jspdf && window.jspdf.jsPDF;
    if (!jsPDFCtor) throw new Error('Libreria PDF non caricata.');
    return new jsPDFCtor({ unit: 'pt', format: 'a4', orientation: 'portrait', compress: true });
  }
  function tint(c, a) { return [Math.round(c[0] + (255 - c[0]) * (1 - a)), Math.round(c[1] + (255 - c[1]) * (1 - a)), Math.round(c[2] + (255 - c[2]) * (1 - a))]; }
  function stampNow() { const d = new Date(); const p = n => String(n).padStart(2, '0'); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}_${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`; }

  async function build(snapshot, content) {
    if (!TITLES[content]) throw new Error('Contenuto di esportazione non valido.');
    const doc = makeDoc();
    const now = new Date();
    const generatedAt = `${String(now.getDate()).padStart(2, '0')}/${String(now.getMonth() + 1).padStart(2, '0')}/${now.getFullYear()}, ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
    const stamp = stampNow();
    const range = { start: (function () {
      const dates = [];
      snapshot.workoutSessions.forEach(s => { if (s.completedAt) { const d = isoLocalDate(s.startDate); if (d) dates.push(d); } });
      snapshot.calendarEvents.forEach(e => dates.push(e.date));
      snapshot.nutritionDays.forEach(d => dates.push(d.date));
      snapshot.healthWorkouts.forEach(w => { const d = isoLocalDate(w.startDate); if (d) dates.push(d); });
      const past = dates.filter(d => d <= todayStr());
      return past.length ? past.sort()[0] : todayStr();
    })(), end: addDays(todayStr(), 1) };

    const ctx = {
      doc, y: TOP, title: TITLES[content], content,
      newPage() { doc.addPage(); ctx.y = TOP; },
      ensure(h) { if (ctx.y + h > H - BOTTOM) ctx.newPage(); },
      setFont(size, bold, color) { doc.setFont('helvetica', bold ? 'bold' : 'normal'); doc.setFontSize(size); const c = color || C.ink; doc.setTextColor(c[0], c[1], c[2]); },
      text(str, x, y, size = 8.6, bold = false, color = C.ink, align = 'left', maxWidth = null) {
        ctx.setFont(size, bold, color);
        let value = String(str === null || str === undefined ? '' : str);
        if (maxWidth) { const lines = doc.splitTextToSize(value, maxWidth); value = lines[0] || ''; }
        if (align === 'center') doc.text(value, x, y, { align: 'center' });
        else if (align === 'right') doc.text(value, x, y, { align: 'right' });
        else doc.text(value, x, y);
      },
      para(value, opts = {}) {
        const size = opts.size || 8.8, bold = !!opts.bold, color = opts.color || C.ink, gap = opts.gap === undefined ? 5 : opts.gap;
        const text = String(value === null || value === undefined ? '' : value).trim();
        if (!text) return;
        ctx.setFont(size, bold, color);
        const lines = doc.splitTextToSize(text, opts.width || CW);
        const lh = size * 1.32;
        const needed = lines.length * lh + gap;
        if (needed <= H - BOTTOM - TOP) ctx.ensure(needed);
        for (const line of lines) {
          if (ctx.y + lh > H - BOTTOM) ctx.newPage();
          ctx.text(line, opts.x || MX, ctx.y + size, size, bold, color);
          ctx.y += lh;
        }
        ctx.y += gap;
      },
      h2(value) { ctx.ensure(34); ctx.y += 6; ctx.text(value, MX, ctx.y + 12, 15, true, C.ink); ctx.y += 22; },
      h3(value, color = C.brandDark) { ctx.ensure(22); ctx.y += 4; ctx.text(value, MX, ctx.y + 9.5, 10, true, color, 'left', CW); ctx.y += 16; },
      gap(h) { ctx.y += h; },
      table(headers, rows, widths, aligns = [], opts = {}) {
        const fs = opts.fontSize || 7.2, headerColor = opts.headerColor || C.brandDark;
        if (!rows.length) { ctx.para('Nessun dato disponibile.', { color: C.muted, size: 8.2 }); return; }
        const total = widths.reduce((a, b) => a + b, 0); const colW = widths.map(w => CW * w / total);
        const padX = 3.5, padY = 3.2, lh = fs * 1.24;
        const drawHeader = () => {
          ctx.setFont(fs - 0.2, true, C.white);
          const wrapped = headers.map((h, i) => doc.splitTextToSize(String(h), colW[i] - padX * 2));
          const hh = Math.max(...wrapped.map(x => x.length)) * lh + padY * 2;
          if (ctx.y + hh > H - BOTTOM) ctx.newPage();
          doc.setFillColor(headerColor[0], headerColor[1], headerColor[2]); doc.rect(MX, ctx.y, CW, hh, 'F');
          let x = MX;
          wrapped.forEach((lines, i) => { lines.forEach((line, li) => ctx.text(line, aligns[i] === 'center' ? x + colW[i] / 2 : aligns[i] === 'right' ? x + colW[i] - padX : x + padX, ctx.y + padY + fs - 0.2 + li * lh, fs - 0.2, true, C.white, aligns[i] || 'left')); x += colW[i]; });
          ctx.y += hh;
        };
        drawHeader();
        rows.forEach((row, ri) => {
          const cells = headers.map((_, i) => { let s = row[i] === null || row[i] === undefined ? '' : String(row[i]); return s.length > 280 ? s.slice(0, 280) + '…' : s; });
          ctx.setFont(fs, false, C.ink);
          const wrapped = cells.map((cell, i) => cell ? doc.splitTextToSize(cell, colW[i] - padX * 2) : []);
          const rh = Math.max(fs + 2, ...wrapped.map(x => x.length * lh)) + padY * 2;
          if (ctx.y + rh > H - BOTTOM) { ctx.newPage(); drawHeader(); }
          if (ri % 2 === 1) { doc.setFillColor(C.light[0], C.light[1], C.light[2]); doc.rect(MX, ctx.y, CW, rh, 'F'); }
          let x = MX;
          wrapped.forEach((lines, i) => {
            lines.forEach((line, li) => ctx.text(line, aligns[i] === 'center' ? x + colW[i] / 2 : aligns[i] === 'right' ? x + colW[i] - padX : x + padX, ctx.y + padY + fs + li * lh, fs, false, C.ink, aligns[i] || 'left'));
            x += colW[i];
          });
          doc.setDrawColor(C.border[0], C.border[1], C.border[2]); doc.setLineWidth(0.3); doc.line(MX, ctx.y + rh, MX + CW, ctx.y + rh);
          ctx.y += rh;
        });
        ctx.y += 7;
      },
      statCards(items) {
        const cols = 3, gap = 6, cw = (CW - gap * (cols - 1)) / cols, ch = 44;
        for (let i = 0; i < items.length; i += cols) {
          ctx.ensure(ch + gap);
          for (let j = 0; j < cols && i + j < items.length; j++) {
            const item = items[i + j]; const x = MX + j * (cw + gap);
            doc.setFillColor(C.light[0], C.light[1], C.light[2]); doc.roundedRect(x, ctx.y, cw, ch, 6, 6, 'F');
            ctx.text(item[0].toUpperCase(), x + 8, ctx.y + 13, 5.8, true, C.muted, 'left', cw - 16);
            let size = 11; ctx.setFont(size, true, item[2] || C.brand);
            while (doc.getTextWidth(String(item[1])) > cw - 16 && size > 7.5) { size -= 0.5; ctx.setFont(size, true, item[2] || C.brand); }
            ctx.text(item[1], x + 8, ctx.y + 30, size, true, item[2] || C.brand, 'left', cw - 16);
          }
          ctx.y += ch + gap;
        }
        ctx.y += 3;
      },
      chart(title, labels, series, opts = {}) {
        const kind = opts.kind || 'bar', goal = opts.goal || 0, unit = opts.unit || '', note = opts.note || '', height = opts.height || 150;
        const values = series.flatMap(s => s.values.map(v => Math.max(0, Number(v) || 0)));
        if (goal > 0) values.push(goal);
        const top = Math.max(0, ...values);
        if (!labels.length || top <= 0) return;
        ctx.ensure(height + 48);
        ctx.text(title, MX, ctx.y + 10, 9.2, true, C.ink); ctx.y += 18;
        let lx = MX;
        series.forEach(s => { doc.setFillColor(...s.color); doc.roundedRect(lx, ctx.y - 5, 6, 6, 1.2, 1.2, 'F'); ctx.text(s.name, lx + 9, ctx.y, 6.6, false, C.muted); lx += 9 + doc.getTextWidth(s.name) + 10; });
        if (goal > 0) { doc.setDrawColor(...C.brand); doc.setLineWidth(1); doc.setLineDashPattern([3, 2], 0); doc.line(lx, ctx.y - 2, lx + 13, ctx.y - 2); doc.setLineDashPattern([], 0); ctx.text(`Obiettivo ${fmtNum(goal, goal === Math.round(goal) ? 0 : 1)} ${unit}`, lx + 16, ctx.y, 6.6, false, C.brand); }
        else if (unit) ctx.text(`Unità: ${unit}`, W - MX, ctx.y, 6.6, false, C.muted, 'right');
        ctx.y += 9;
        const left = MX + 32, right = W - MX - 4, topY = ctx.y, bottomY = topY + height;
        const chartW = right - left, chartH = height, maxV = niceMax(top);
        const allIntegers = values.every(v => Math.abs(v - Math.round(v)) < 1e-9);
        const ticks = allIntegers && maxV <= 5 ? Math.max(1, Math.round(maxV)) : 4;
        doc.setLineWidth(0.3);
        for (let s = 0; s <= ticks; s++) {
          const gy = bottomY - (s / ticks) * chartH;
          doc.setDrawColor(...C.border); doc.line(left, gy, right, gy);
          ctx.text(axisLabel(maxV * s / ticks), left - 5, gy + 2.2, 6, false, C.muted, 'right');
        }
        const n = labels.length, gw = chartW / n;
        if (kind === 'bar') {
          const ns = series.length, inner = gw * 0.68, gap = ns > 1 ? 1.2 : 0, bw = Math.max(1.2, (inner - gap * (ns - 1)) / ns);
          series.forEach((sr, si) => { doc.setFillColor(...sr.color); sr.values.forEach((v, i) => { const val = Math.max(0, Number(v) || 0); if (val <= 0) return; const bh = val / maxV * chartH; doc.roundedRect(left + i * gw + (gw - inner) / 2 + si * (bw + gap), bottomY - bh, bw, bh, Math.min(1.5, bw / 2), Math.min(1.5, bw / 2), 'F'); }); });
        } else {
          const sr = series[0]; const pts = sr.values.map((v, i) => [n === 1 ? left + chartW / 2 : left + gw * (i + 0.5), bottomY - Math.max(0, Number(v) || 0) / maxV * chartH]);
          doc.setDrawColor(...sr.color); doc.setLineWidth(1.6);
          for (let i = 1; i < pts.length; i++) doc.line(pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1]);
          doc.setFillColor(...sr.color); pts.forEach(p => doc.circle(p[0], p[1], 2.1, 'F'));
        }
        if (goal > 0) { const gy = bottomY - Math.min(1, goal / maxV) * chartH; doc.setDrawColor(...C.brand); doc.setLineWidth(1.1); doc.setLineDashPattern([4, 3], 0); doc.line(left, gy, right, gy); doc.setLineDashPattern([], 0); }
        const step = Math.max(1, Math.ceil(n / 8));
        for (let i = 0; i < n; i += step) ctx.text(String(labels[i]).slice(0, 14), left + gw * (i + 0.5), bottomY + 11, 6, false, C.muted, 'center');
        ctx.y = bottomY + 17;
        if (note) ctx.para(note, { size: 6.5, color: C.muted, gap: 4 });
        else ctx.y += 5;
      },
    };

    // MARK: Copertina
    const coverH = 118;
    const coverTop = ctx.y;
    doc.setFillColor(...C.brandDark); doc.roundedRect(MX, coverTop, CW, coverH, 12, 12, 'F');
    doc.setFillColor(...C.brand); doc.circle(W - MX - 52, coverTop + coverH - 46, 33, 'F');
    ctx.text('F O R M A', MX + 16, coverTop + 22, 7.2, true, [225, 240, 235]);
    ctx.text(TITLES[content], MX + 16, coverTop + 50, 21, true, C.white, 'left', CW - 125);
    ctx.setFont(8.2, false, [235, 245, 241]);
    const summaryLines = doc.splitTextToSize(SUMMARIES[content], CW - 135);
    summaryLines.slice(0, 2).forEach((line, i) => ctx.text(line, MX + 16, coverTop + 68 + i * 11, 8.2, false, [235, 245, 241]));
    const coverMeta = `Generato il ${generatedAt}${content === 'statistics' ? ` · Periodo statistiche: ${rangeLabel(range.start, range.end)}` : ''}`;
    ctx.text(coverMeta, MX + 16, coverTop + coverH - 13, 7.2, false, [225, 240, 235]);
    ctx.y = coverTop + coverH + 14;

    if (content === 'complete') {
      ctx.h3('Indice del report', C.ink);
      ctx.table(['#', 'Sezione', 'Contenuto'], [
        ['01', 'Schede di allenamento', 'Esercizi, serie, ripetizioni, carichi e recuperi.'],
        ['02', 'Storico allenamenti', 'Sessioni completate e dettaglio delle serie eseguite.'],
        ['03', 'Dati Apple Watch', 'Allenamenti importati da Apple Salute con origine e parametri.'],
        ['04', 'Piani alimentari', 'Pasti, alimenti e valori nutrizionali inseriti manualmente.'],
        ['05', 'Storico alimentazione', 'Giornate registrate, pasti consumati e alimenti.'],
        ['06', 'Statistiche', 'Riepiloghi, grafici, record personali e medie alimentari.'],
      ], [0.07, 0.27, 0.66], ['center', 'left', 'left'], { headerColor: C.brandDark, fontSize: 7.8 });
    }

    // MARK: Sezioni
    const sections = [];
    const plans = () => {
      ctx.h2(`Schede di allenamento · ${snapshot.workoutPlans.length}`);
      if (!snapshot.workoutPlans.length) { ctx.para('Nessuna scheda di allenamento salvata.', { color: C.muted }); return; }
      snapshot.workoutPlans.forEach(plan => {
        const exs = [...(plan.exercises || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
        ctx.h3(plan.name); ctx.para(`${exs.length} esercizi · ${exs.reduce((a, e) => a + (e.targetSets || 0), 0)} serie totali · ultima modifica ${dateTimeISO(plan.updatedAt)}`, { color: C.muted, size: 8.2, gap: 3 });
        if (plan.planDescription) ctx.para(`Descrizione: ${plan.planDescription}`, { size: 8.4, gap: 2 });
        if (plan.notes) ctx.para(`Note: ${plan.notes}`, { color: C.muted, size: 8.2, gap: 4 });
        ctx.table(['Esercizio', 'Gruppo', 'Serie × rip.', 'Peso', 'Recupero', 'Descrizione e note'], exs.map(e => [e.name, e.muscleGroupRaw, `${e.targetSets} × ${e.targetReps}`, e.targetWeight > 0 ? `${fmtNum(e.targetWeight, 2)} kg` : 'Corpo libero', `${e.restSeconds} s`, [e.exerciseDescription, e.notes].filter(Boolean).join(' · ')]), [0.23, 0.13, 0.11, 0.12, 0.10, 0.31], ['left', 'left', 'center', 'center', 'center', 'left'], { headerColor: C.brandDark });
        ctx.gap(4);
      });
    };
    const history = () => {
      const sessions = completedSessionsList(snapshot.workoutSessions).sort((a, b) => b._startMs - a._startMs);
      ctx.h2(`Storico allenamenti · ${sessions.length} sessioni`);
      if (!sessions.length) { ctx.para('Nessuna sessione di allenamento completata nello storico.', { color: C.muted }); return; }
      const totalDuration = sessions.reduce((a, s) => a + s._duration, 0), totalVolume = sessions.reduce((a, s) => a + s._totals.volume, 0), totalSets = sessions.reduce((a, s) => a + s._totals.completedSets, 0);
      ctx.statCards([['Sessioni completate', String(sessions.length), C.brand], ['Durata totale', fmtDuration(totalDuration), C.schedule], ['Volume sollevato', totalVolume > 0 ? fmtKg(totalVolume) : 'Non disponibile', C.energy], ['Serie completate', String(totalSets), C.progress]]);
      ctx.table(['Data', 'Scheda', 'Durata', 'Esercizi', 'Serie', 'Volume', 'Note'], sessions.map(s => [dateTimeISO(s.startDate), s.planNameSnapshot || 'Allenamento', fmtDuration(s._duration), (s.exercises || []).length, `${s._totals.completedSets}/${s._totals.totalSets}`, s._totals.volume > 0 ? fmtKg(s._totals.volume) : '—', s.notes]), [0.17, 0.24, 0.10, 0.08, 0.09, 0.11, 0.21], ['left', 'left', 'center', 'center', 'center', 'center', 'left'], { headerColor: C.brandDark });
      ctx.h3('Dettaglio delle sessioni');
      sessions.forEach(s => {
        ctx.h3(`${dateTimeISO(s.startDate)} · ${s.planNameSnapshot || 'Allenamento'}`, C.brandDark);
        ctx.para(`Durata ${fmtDuration(s._duration)} · Serie ${s._totals.completedSets} su ${s._totals.totalSets} · Volume ${fmtKg(s._totals.volume)}`, { color: C.muted, size: 8, gap: 3 });
        if (s.notes) ctx.para(`Note: ${s.notes}`, { size: 8, gap: 3 });
        const rows = [];
        [...(s.exercises || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0)).forEach(e => {
          const sets = [...(e.sets || [])].sort((a, b) => a.setNumber - b.setNumber);
          if (!sets.length) rows.push([e.name, '—', '—', '—', '—', e.isCompleted ? 'Sì' : 'No']);
          sets.forEach(st => rows.push([e.name, st.setNumber, Math.max(0, st.reps || 0), `${fmtNum(Math.max(0, st.weight || 0), 2)} kg`, st.isCompleted ? `${fmtNum(setVolume(st), 2)} kg` : '—', st.isCompleted ? 'Sì' : 'No']));
        });
        ctx.table(['Esercizio', 'Serie', 'Rip.', 'Peso', 'Volume', 'Completata'], rows, [0.36, 0.08, 0.09, 0.15, 0.17, 0.15], ['left', 'center', 'center', 'center', 'center', 'center'], { headerColor: C.brandDark, fontSize: 6.9 });
      });
    };
    const health = () => {
      ctx.h2(`Dati Apple Watch e Apple Salute · ${snapshot.healthWorkouts.length} allenamenti`);
      if (!snapshot.healthWorkouts.length) { ctx.para('Nessun allenamento importato da Apple Salute.', { color: C.muted }); return; }
      const summary = healthSummary(snapshot.healthWorkouts, range);
      ctx.statCards([
        ['Allenamenti importati', String(snapshot.healthWorkouts.length), C.health],
        ['Durata totale', fmtDuration(summary.totalDuration), C.schedule],
        ['Calorie attive', summary.activeEnergyCount ? fmtKcal(summary.totalActiveEnergy) : 'Non disponibile', C.energy],
        ['Distanza', summary.distanceCount ? fmtDistance(summary.totalDistanceMeters) : 'Non disponibile', C.brand],
        ['FC media', summary.averageHeartRate !== null ? fmtHR(summary.averageHeartRate) : 'Non disponibile', C.health],
        ['Con frequenza cardiaca', `${summary.heartRateCount} su ${snapshot.healthWorkouts.length}`, C.progress],
      ]);
      ctx.table(['Data', 'Attività', 'Durata', 'kcal attive', 'Distanza', 'FC media', 'FC max', 'Fonte'], snapshot.healthWorkouts.map(w => [dateTimeISO(w.startDate), w.activityName, fmtDuration(w.durationSeconds), w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined ? fmtNum(w.activeEnergyKcal, 0) : '—', w.distanceMeters !== null && w.distanceMeters !== undefined ? fmtDistance(w.distanceMeters) : '—', w.averageHeartRate !== null && w.averageHeartRate !== undefined ? fmtNum(w.averageHeartRate, 0) : '—', w.maxHeartRate !== null && w.maxHeartRate !== undefined ? fmtNum(w.maxHeartRate, 0) : '—', w.sourceName || '—']), [0.16, 0.19, 0.10, 0.10, 0.11, 0.10, 0.10, 0.14], ['left', 'left', 'center', 'center', 'center', 'center', 'center', 'left'], { headerColor: C.health });
      ctx.para('Il simbolo — indica un dato non registrato o non disponibile in Apple Salute. FC in battiti al minuto.', { size: 7.2, color: C.muted });
      const asc = [...snapshot.healthWorkouts].sort((a, b) => new Date(a.startDate) - new Date(b.startDate));
      const energy = asc.filter(w => w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined);
      if (energy.length) ctx.chart('Calorie attive per allenamento', energy.map(w => dateCompactYMD(isoLocalDate(w.startDate))), [{ name: 'Calorie attive', values: energy.map(w => w.activeEnergyKcal), color: C.energy }], { goal: 0, unit: 'kcal', note: `Solo allenamenti con calorie attive registrate (${energy.length} su ${snapshot.healthWorkouts.length}).`, height: 90 });
      const hr = asc.filter(w => w.averageHeartRate !== null && w.averageHeartRate !== undefined);
      if (hr.length) ctx.chart('Frequenza cardiaca media per allenamento', hr.map(w => dateCompactYMD(isoLocalDate(w.startDate))), [{ name: 'FC media', values: hr.map(w => w.averageHeartRate), color: C.health }], { kind: 'line', goal: 0, unit: 'bpm', note: `Solo allenamenti con frequenza cardiaca media disponibile (${hr.length} su ${snapshot.healthWorkouts.length}).`, height: 90 });
      ctx.h3('Origine dei dati', C.health);
      ctx.table(['Data', 'Attività', 'Fonte', 'Bundle identifier', 'Dispositivo', 'Campioni FC'], snapshot.healthWorkouts.map(w => [dateTimeISO(w.startDate), w.activityName, w.sourceName || '—', w.sourceBundleID || '—', w.deviceName || '—', (w.heartRateSamples || []).length]), [0.17, 0.19, 0.19, 0.20, 0.15, 0.10], ['left', 'left', 'left', 'left', 'left', 'center'], { headerColor: C.health, fontSize: 6.6 });
    };
    const nutritionPlans = () => {
      ctx.h2(`Piani alimentari · ${snapshot.nutritionPlans.length}`);
      if (!snapshot.nutritionPlans.length) { ctx.para('Nessun piano alimentare salvato.', { color: C.muted }); return; }
      snapshot.nutritionPlans.forEach(plan => {
        const totals = foodTotals((plan.meals || []).flatMap(m => m.items || []));
        ctx.h3(plan.name, C.nutrition);
        ctx.para(`${(plan.meals || []).length} pasti · totale giornata ${fmtKcal(totals.calories)} · P ${fmtG(totals.protein)} · C ${fmtG(totals.carbs)} · G ${fmtG(totals.fat)}`, { color: C.muted, size: 8.2, gap: 3 });
        if (plan.planDescription) ctx.para(`Descrizione: ${plan.planDescription}`, { size: 8.4, gap: 2 });
        if (plan.notes) ctx.para(`Note: ${plan.notes}`, { color: C.muted, size: 8.2, gap: 4 });
        [...(plan.meals || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0)).forEach(meal => {
          const mt = mealTotals(meal); const items = [...(meal.items || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
          ctx.h3(`${meal.name} · ${fmtKcal(mt.calories)}`, C.nutrition);
          if (meal.notes) ctx.para(`Note: ${meal.notes}`, { color: C.muted, size: 8, gap: 2 });
          if (!items.length) ctx.para('Nessun alimento inserito in questo pasto.', { color: C.muted, size: 8 });
          else ctx.table(['Alimento', 'Quantità', 'kcal', 'Proteine g', 'Carb. g', 'Grassi g', 'Note'], items.map(i => [i.name, `${fmtNum(i.quantity, 2)} ${i.unit}`, fmtNum(i.calories), fmtNum(i.protein), fmtNum(i.carbs), fmtNum(i.fat), i.notes]), [0.27, 0.14, 0.09, 0.10, 0.09, 0.09, 0.22], ['left', 'center', 'center', 'center', 'center', 'center', 'left'], { headerColor: C.nutrition, fontSize: 6.9 });
        });
        ctx.gap(4);
      });
      ctx.para('I valori nutrizionali sono quelli inseriti dall\'utente e non provengono da banche dati esterne. I piani sono promemoria personali e non costituiscono prescrizioni mediche o nutrizionali.', { size: 7.2, color: C.muted });
    };
    const nutritionHistory = () => {
      const summary = nutritionSummary(snapshot.nutritionDays, range);
      ctx.h2(`Storico alimentazione · ${summary.recordedDayCount} giorni registrati`);
      if (!snapshot.nutritionDays.some(d => (d.consumedMeals || []).length)) { ctx.para('Nessun pasto consumato registrato nello storico alimentare.', { color: C.muted }); return; }
      const avg = summary.dailyAverage;
      ctx.statCards([['Giorni registrati', String(summary.recordedDayCount), C.nutrition], ['Media giornaliera', fmtKcal(avg.calories), C.energy], ['Aderenza pasti previsti', summary.adherence !== null ? fmtPercent(summary.adherence) : '—', C.brand], ['Pasti fuori piano', String(summary.unplannedMeals), C.progress]]);
      if (summary.daily.length) {
        ctx.table(['Data', 'kcal', 'Proteine g', 'Carboidrati g', 'Grassi g', 'Pasti registrati', 'Previsti consumati'], summary.daily.map(d => [dateLongYMD(d.date), fmtNum(d.totals.calories, 0), fmtNum(d.totals.protein, 1), fmtNum(d.totals.carbs, 1), fmtNum(d.totals.fat, 1), d.recordedMealCount, `${d.plannedConsumedCount} / ${d.plannedMealCount}`]), [0.27, 0.10, 0.12, 0.14, 0.11, 0.12, 0.14], ['left', 'center', 'center', 'center', 'center', 'center', 'center'], { headerColor: C.nutrition });
        ctx.para('La media giornaliera è calcolata solo sui giorni con almeno un alimento consumato registrato.', { size: 7.2, color: C.muted });
      }
      ctx.h3('Dettaglio alimenti consumati', C.nutrition);
      const rows = [];
      snapshot.nutritionDays.forEach(d => { const pids = new Set((d.plannedMeals || []).map(m => m.id)); [...(d.consumedMeals || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0)).forEach(meal => { const origin = meal.plannedMealID && pids.has(meal.plannedMealID) ? 'Da piano' : 'Extra'; const items = [...(meal.items || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0)); if (!items.length) rows.push([d.date, meal.name, origin, '—', '—', '—', '—', '—', '—']); items.forEach(it => rows.push([d.date, meal.name, origin, it.name, `${fmtNum(it.quantity, 2)} ${it.unit}`, fmtNum(it.calories, 1), fmtNum(it.protein, 1), fmtNum(it.carbs, 1), fmtNum(it.fat, 1)])); }); });
      if (!rows.length) ctx.para('Nessun alimento consumato registrato.', { color: C.muted });
      else ctx.table(['Data', 'Pasto', 'Origine', 'Alimento', 'Quantità', 'kcal', 'P g', 'C g', 'G g'], rows, [0.12, 0.13, 0.09, 0.23, 0.14, 0.08, 0.07, 0.07, 0.07], ['left', 'left', 'center', 'left', 'center', 'center', 'center', 'center', 'center'], { headerColor: C.nutrition, fontSize: 6.6 });
    };
    const statistics = () => {
      const tr = trainingSummary(snapshot.workoutSessions, snapshot.calendarEvents, snapshot.healthWorkouts, range);
      const nu = nutritionSummary(snapshot.nutritionDays, range);
      const histories = exerciseHistories(snapshot.workoutSessions);
      ctx.h2(`Statistiche complessive · ${rangeLabel(range.start, range.end)}`);
      ctx.h3('Allenamento');
      ctx.statCards([['Allenamenti in app', String(tr.sessions.length), C.brand], ['Allenamenti Apple Watch', String(tr.healthCount), C.health], ['Durata in app', fmtDuration(tr.totalDuration), C.schedule], ['Volume sollevato', tr.hasVolumeData ? fmtKg(tr.totalVolume) : 'Non disponibile', C.energy], ['Aderenza al piano', tr.adherence !== null ? fmtPercent(tr.adherence) : '—', C.progress], ['Serie completate', String(tr.completedSets), C.brand]]);
      const avgParts = [];
      if (tr.averagePerWeek !== null) avgParts.push(`${fmtNum(tr.averagePerWeek, 1)} a settimana`);
      if (tr.averagePerMonth !== null) avgParts.push(`${fmtNum(tr.averagePerMonth, 1)} al mese`);
      ctx.para(`${avgParts.length ? 'Media allenamenti in app: ' + avgParts.join(' · ') + '.' : 'Media allenamenti in app non calcolata: il periodo è inferiore a una settimana.'} Eventi completati ${tr.completedEvents} su ${tr.totalEvents} nel periodo (programmati non completati: ${tr.pendingEvents}, saltati: ${tr.skippedEvents}).`, { size: 8, color: C.muted });
      if (tr.sessions.length || tr.healthCount) {
        const series = [{ name: 'In app', values: tr.buckets.map(b => b.appCount), color: C.brand }];
        if (tr.hasHealthData) series.push({ name: 'Apple Watch', values: tr.buckets.map(b => b.healthCount), color: C.health });
        ctx.chart(`Frequenza allenamenti per ${tr.granularity === 'day' ? 'giorno' : tr.granularity === 'week' ? 'settimana' : 'mese'}`, tr.buckets.map(b => b.label), series, { goal: 0, unit: 'allenamenti', note: 'Origini distinte: allenamenti registrati nell\'app e allenamenti importati da Apple Salute.' });
        ctx.table(['Periodo', 'Inizio', 'Fine', 'App', 'Minuti app', 'Volume kg', 'Watch', 'Minuti Watch'], tr.buckets.map(b => [b.label, b.start, addDays(b.end, -1), b.appCount, fmtNum(b.appDuration / 60, 1), b.volume > 0 ? fmtNum(b.volume, 1) : '—', b.healthCount, fmtNum(b.healthDuration / 60, 1)]), [0.13, 0.12, 0.12, 0.08, 0.14, 0.15, 0.10, 0.16], ['left', 'center', 'center', 'center', 'center', 'center', 'center', 'center'], { headerColor: C.brandDark, fontSize: 6.8 });
      } else ctx.para('Nessun allenamento registrato o importato nel periodo.', { color: C.muted });
      ctx.h3('Esercizi e record personali');
      const withRecords = histories.filter(h => h.records.hasAnyRecord);
      if (!withRecords.length) ctx.para('Nessuna serie completata con valori registrati: non sono disponibili record o progressioni per esercizio.', { color: C.muted });
      else {
        ctx.table(['Esercizio', 'Carico massimo', 'Rip. al carico max', 'Volume massimo', 'Data record'], withRecords.map(h => { const r = h.records; return [h.name, r.maxWeight !== null ? `${fmtNum(r.maxWeight, 2)} kg` : '—', r.maxWeightReps !== null ? String(r.maxWeightReps) : '—', r.maxVolume !== null ? `${fmtNum(r.maxVolume, 2)} kg` : '—', r.maxWeightDate ? dateShortDate(new Date(r.maxWeightDate)) : r.maxVolumeDate ? dateShortDate(new Date(r.maxVolumeDate)) : '—']; }), [0.30, 0.17, 0.15, 0.20, 0.18], ['left', 'center', 'center', 'center', 'center'], { headerColor: C.brandDark, fontSize: 7 });
        histories.filter(h => h.points.some(p => p.maxWeight > 0)).sort((a, b) => b.sessionCount - a.sessionCount).slice(0, 3).forEach(h => {
          const pts = h.points.filter(p => p.maxWeight > 0);
          ctx.chart(`Carico massimo – ${h.name}`, pts.map(p => dateCompactYMD(p.dateDay)), [{ name: 'Carico massimo', values: pts.map(p => p.maxWeight), color: C.progress }], { kind: 'line', goal: 0, unit: 'kg', note: `Solo sessioni con carico maggiore di zero per l'esercizio (${pts.length}).`, height: 90 });
        });
      }
      ctx.h3('Alimentazione');
      const avg = nu.dailyAverage;
      ctx.statCards([['Giorni registrati', String(nu.recordedDayCount), C.nutrition], ['Media calorie', nu.recordedDayCount ? fmtKcal(avg.calories) : 'Non disponibile', C.energy], ['Media proteine', nu.recordedDayCount ? fmtG(avg.protein) : 'Non disponibile', C.brand], ['Media carboidrati', nu.recordedDayCount ? fmtG(avg.carbs) : 'Non disponibile', C.schedule], ['Media grassi', nu.recordedDayCount ? fmtG(avg.fat) : 'Non disponibile', C.nutrition], ['Aderenza pasti previsti', nu.adherence !== null ? fmtPercent(nu.adherence) : '—', C.progress]]);
      if (!nu.recordedDayCount) ctx.para('Nessun giorno con alimenti consumati registrato nel periodo.', { color: C.muted });
      else {
        const goal = Number(snapshot.settings.dailyCalorieGoal || 0);
        if (nu.daily.length <= 31) {
          ctx.chart('Calorie consumate per giorno', nu.daily.map(d => dateCompactYMD(d.date)), [{ name: 'Calorie', values: nu.daily.map(d => d.totals.calories), color: C.nutrition }], { goal, unit: 'kcal', note: goal > 0 ? `Linea tratteggiata: obiettivo giornaliero impostato (${fmtKcal(goal)}).` : 'Nessun obiettivo giornaliero impostato.', height: 100 });
        } else {
          const useMonths = nu.monthlyAverages.length > 1; const source = useMonths ? nu.monthlyAverages : nu.weeklyAverages;
          ctx.chart(useMonths ? 'Media giornaliera calorie per mese' : 'Media giornaliera calorie per settimana', source.map(b => useMonths ? `${monthShortDate(parseYMD(b.start))} ${b.start.slice(2, 4)}` : dateCompactYMD(b.start)), [{ name: 'Media calorie', values: source.map(b => b.average.calories), color: C.nutrition }], { goal, unit: 'kcal', note: 'Media calcolata sui giorni registrati di ciascun periodo. Linea tratteggiata: obiettivo giornaliero, se impostato.', height: 100 });
        }
        const useMonths = nu.monthlyAverages.length >= 2; const avgRows = useMonths ? nu.monthlyAverages : nu.weeklyAverages;
        ctx.table(['Periodo', 'Giorni registrati', 'Media kcal', 'Media proteine g', 'Media carboidrati g', 'Media grassi g'], avgRows.map(b => [useMonths ? b.label : `Settimana del ${dateCompactYMD(b.start)}`, b.dayCount, fmtNum(b.average.calories, 0), fmtNum(b.average.protein, 1), fmtNum(b.average.carbs, 1), fmtNum(b.average.fat, 1)]), [0.28, 0.14, 0.14, 0.15, 0.15, 0.14], ['left', 'center', 'center', 'center', 'center', 'center'], { headerColor: C.nutrition, fontSize: 6.9 });
      }
      ctx.para('Le statistiche descrivono i dati registrati. Eventuali sovrapposizioni temporali tra alimentazione e allenamento non vengono interpretate come rapporti di causa-effetto.', { size: 7.2, color: C.muted });
    };

    const blocks = [];
    if (content === 'complete' || content === 'workoutPlans') blocks.push(plans);
    if (content === 'complete' || content === 'workoutHistory') blocks.push(history);
    if (content === 'complete' || content === 'healthWorkouts') blocks.push(health);
    if (content === 'complete' || content === 'nutritionPlans') blocks.push(nutritionPlans);
    if (content === 'complete' || content === 'nutritionHistory') blocks.push(nutritionHistory);
    if (content === 'complete' || content === 'statistics') blocks.push(statistics);
    blocks.forEach((fn, i) => { if (content === 'complete' && i > 0) ctx.newPage(); fn(); });
    ctx.ensure(24);
    ctx.para('Documento generato localmente da FormaWeb. I dati provengono esclusivamente dall\'archivio locale del browser e, per la sezione Apple Watch, da dati importati da Apple Salute. Forma non fornisce prescrizioni mediche o nutrizionali.', { size: 7, color: C.muted, gap: 0 });

    // Intestazioni e piè di pagina su tutte le pagine
    const pages = doc.getNumberOfPages();
    for (let p = 1; p <= pages; p++) {
      doc.setPage(p);
      ctx.text('F O R M A', MX, 28, 7.4, true, C.brandDark);
      ctx.text(`Report Forma · ${TITLES[content]}`, W - MX, 28, 6.8, false, C.muted, 'right');
      doc.setDrawColor(...C.border); doc.setLineWidth(0.5); doc.line(MX, 36, W - MX, 36); doc.line(MX, H - 30, W - MX, H - 30);
      ctx.text(`Forma · Documento generato il ${generatedAt}`, MX, H - 18, 6.4, false, C.muted);
      ctx.text(`Pagina ${p}`, W - MX, H - 18, 6.4, false, C.muted, 'right');
    }
    const bytes = new Uint8Array(doc.output('arraybuffer'));
    return [bytes, `Forma_${FILE[content]}_${stamp}.pdf`, 'application/pdf'];
  }

  window.LocalPDF = { build };
})();
