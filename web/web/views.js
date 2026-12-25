/* FormaWeb — viste principali: shell, Oggi, Allenamento */

function inputNumValue(v) {
  if (v === null || v === undefined) return '';
  const n = Number(v);
  if (!Number.isFinite(n)) return '';
  return Number.isInteger(n) ? String(n) : String(n).replace('.', ',');
}
function chipHTML(text, tone = '', iconName = '') {
  return `<span class="chip ${tone}">${iconName ? icon(iconName, 11) : ''}${esc(text)}</span>`;
}
function badgeHTML(text, tone = '', iconName = '') {
  return `<span class="badge ${tone}">${iconName ? icon(iconName, 12) : ''}${esc(text)}</span>`;
}
function statTileHTML({ iconName, value, title, sub = '', tone = '' }) {
  return `<div class="stat-tile ${tone}">
    <div class="stat-head">${icon(iconName, 16)}</div>
    <div class="stat-value">${esc(value)}</div>
    <div class="stat-title">${esc(title)}</div>${sub ? `<div class="stat-sub">${esc(sub)}</div>` : ''}
  </div>`;
}
function emptyHTML(iconName, title, message, actionHtml = '', compact = false) {
  return `<div class="empty ${compact ? 'compact' : ''}"><div class="empty-icon">${icon(iconName, 28)}</div><h3>${esc(title)}</h3><p>${esc(message)}</p>${actionHtml}</div>`;
}
function backRowHTML(label = 'Indietro') {
  return `<div class="back-row"><button type="button" class="btn ghost sm" data-act="back">${icon('arrow-left', 15)} ${esc(label)}</button></div>`;
}
function pageHeadHTML(title, lead = '', actions = '') {
  return `<div class="page-head"><div><h1>${esc(title)}</h1>${lead ? `<p class="lead">${esc(lead)}</p>` : ''}</div>${actions ? `<div class="actions">${actions}</div>` : ''}</div>`;
}
function macroStripHTML(totals) {
  return `<div class="macro-strip">
    <div class="macro-cell" style="color:var(--amber)"><strong>${fmtNum(totals.calories, 0)}</strong><small>kcal</small></div>
    <div class="macro-cell" style="color:var(--brand-strong)"><strong>${fmtNum(totals.protein, 1)}</strong><small>Proteine g</small></div>
    <div class="macro-cell" style="color:var(--blue)"><strong>${fmtNum(totals.carbs, 1)}</strong><small>Carboidrati g</small></div>
    <div class="macro-cell" style="color:var(--coral)"><strong>${fmtNum(totals.fat, 1)}</strong><small>Grassi g</small></div>
  </div>`;
}
function macroBigHTML(totals) {
  return `<div class="macro-big">
    <div class="macro-tile" style="color:var(--amber)"><strong>${fmtNum(totals.calories, 0)}</strong><span>Calorie kcal</span></div>
    <div class="macro-tile" style="color:var(--brand-strong)"><strong>${fmtNum(totals.protein, 1)}</strong><span>Proteine g</span></div>
    <div class="macro-tile" style="color:var(--blue)"><strong>${fmtNum(totals.carbs, 1)}</strong><span>Carboidrati g</span></div>
    <div class="macro-tile" style="color:var(--coral)"><strong>${fmtNum(totals.fat, 1)}</strong><span>Grassi g</span></div>
  </div>`;
}
function goalRowsHTML(totals, settings, showCalories = true) {
  const defs = [
    { kind: 'calories', label: 'Calorie', iconName: 'flame', color: 'var(--amber)', value: totals.calories, goal: settings.dailyCalorieGoal, fmt: v => fmtKcal(v), compact: v => `${fmtNum(v, 0)} kcal` },
    { kind: 'protein', label: 'Proteine', iconName: 'bolt', color: 'var(--brand)', value: totals.protein, goal: settings.dailyProteinGoal, fmt: v => fmtG(v), compact: v => `${fmtNum(v, 1)} g` },
    { kind: 'carbs', label: 'Carboidrati', iconName: 'leaf', color: 'var(--blue)', value: totals.carbs, goal: settings.dailyCarbGoal, fmt: v => fmtG(v), compact: v => `${fmtNum(v, 1)} g` },
    { kind: 'fat', label: 'Grassi', iconName: 'drop', color: 'var(--coral)', value: totals.fat, goal: settings.dailyFatGoal, fmt: v => fmtG(v), compact: v => `${fmtNum(v, 1)} g` },
  ].filter(d => d.goal > 0 && (showCalories || d.kind !== 'calories'));
  if (!defs.length) return '';
  return `<div class="goal-list">${defs.map(d => {
    const fraction = d.value / d.goal;
    const width = Math.min(100, Math.max(0, fraction * 100));
    const cls = d.kind === 'calories' ? '' : d.kind === 'protein' ? '' : d.kind === 'carbs' ? ' blue' : ' coral';
    return `<div class="goal-row">
      <div class="goal-head"><span class="goal-label" style="color:${d.color}">${icon(d.iconName, 13)}<span style="color:var(--text)">${d.label}</span></span><span class="goal-num">${esc(d.compact(d.value))} / ${esc(d.compact(d.goal))} · ${fmtPercent(fraction)}</span></div>
      <div class="progress${cls}"><i style="width:${width}%;background:${d.color}"></i></div>
    </div>`;
  }).join('')}</div>`;
}

// MARK: Shell

function currentTabMeta() {
  return TABS.find(t => t.id === state.ui.tab) || TABS[0];
}
function topbarMeta() {
  const d = state.ui.detail;
  if (!d) return { title: currentTabMeta().title, sub: currentTabMeta().sub };
  switch (d.type) {
    case 'plan': return { title: 'Scheda di allenamento', sub: 'Allenamento' };
    case 'planEditor': return { title: d.planId ? 'Modifica scheda' : 'Nuova scheda', sub: 'Allenamento' };
    case 'event': return { title: 'Dettaglio allenamento', sub: 'Calendario' };
    case 'active': return { title: 'Allenamento in corso', sub: 'Sessione attiva' };
    case 'session': return { title: 'Sessione', sub: 'Storico allenamenti' };
    case 'nutritionPlan': return { title: 'Piano alimentare', sub: 'Alimentazione' };
    case 'nutritionPlanEditor': return { title: d.planId ? 'Modifica piano' : 'Nuovo piano', sub: 'Alimentazione' };
    case 'nutritionDay': return { title: 'Giornata alimentare', sub: 'Alimentazione' };
    case 'exercise': return { title: 'Andamento esercizio', sub: 'Progressi' };
    case 'healthWorkout': return { title: 'Allenamento Apple Watch', sub: 'Progressi' };
    case 'export': return { title: 'Esporta e backup', sub: 'Impostazioni' };
    default: return { title: currentTabMeta().title, sub: currentTabMeta().sub };
  }
}
function renderSidebar() {
  const active = state.ui.tab;
  return `<aside class="sidebar">
    <div class="brand"><div class="brand-mark">F</div><div class="brand-text"><strong>Forma</strong><span>Allenamento &amp; alimentazione</span></div></div>
    <nav class="side-nav" aria-label="Navigazione principale">
      ${TABS.map(t => `<button type="button" class="nav-item ${active === t.id ? 'active' : ''}" data-act="navTab" data-tab="${t.id}">${icon(t.icon, 19)}<span>${t.label}</span></button>`).join('')}
    </nav>
    <div class="side-foot">
      <button type="button" class="theme-btn" data-act="cycleTheme" title="Cambia tema">${icon(themeIcon(), 16)}<span>${themeLabel()}</span></button>
      <div class="side-note">${icon('lock', 14)}<span>${isStaticWeb() ? 'Dati salvati solo in questo browser. Nessun account, nessun cloud.' : 'Dati salvati solo su questo PC. Nessun account, nessun cloud.'}</span></div>
    </div>
  </aside>`;
}
function renderTopbar() {
  const meta = topbarMeta();
  return `<header class="topbar">
    <div class="topbar-left"><div class="brand-mark" style="width:30px;height:30px;border-radius:9px;font-size:18px">F</div><div style="min-width:0"><div class="topbar-title">${esc(meta.title)}</div><div class="topbar-sub">${esc(meta.sub)}</div></div></div>
    <div class="topbar-actions">
      <button type="button" class="btn ghost icon sm" data-act="openExport" title="Esporta e backup" aria-label="Esporta e backup">${icon('download', 16)}</button>
      <button type="button" class="btn ghost icon sm" data-act="cycleTheme" title="${esc(themeLabel())}" aria-label="${esc(themeLabel())}">${icon(themeIcon(), 16)}</button>
    </div>
  </header>`;
}
function renderBottomNav() {
  return `<nav class="bottom-nav" aria-label="Navigazione">${TABS.map(t => `<button type="button" class="nav-item ${state.ui.tab === t.id ? 'active' : ''}" data-act="navTab" data-tab="${t.id}">${icon(t.icon, 20)}<span>${t.label}</span></button>`).join('')}</nav>`;
}
function restBarHTML() {
  const r = state.ui.restTimer;
  if (!r) return '';
  const remaining = Math.max(0, Math.ceil((r.endAt - Date.now()) / 1000));
  const pct = r.total > 0 ? Math.min(100, (remaining / r.total) * 100) : 0;
  return `<div class="rest-bar">
    <div class="rest-ring" style="--p:${pct}%"><i>${icon('timer', 15)}</i></div>
    <div><small>Recupero · ${esc(r.exerciseName || '')}</small><div class="rest-time">${fmtClock(remaining)}</div></div>
    <div class="spacer"></div>
    <button type="button" class="btn" data-act="restAdd">+15 s</button>
    <button type="button" class="btn solid" data-act="restSkip">Salta</button>
  </div>`;
}
function updateRestBar() {
  const r = state.ui.restTimer;
  const root = document.getElementById('rest-root');
  if (!r) { if (root) root.innerHTML = ''; return; }
  const remainingMs = r.endAt - Date.now();
  if (remainingMs <= 0) {
    state.ui.restTimer = null;
    if (root) root.innerHTML = '';
    toast('Recupero terminato: puoi riprendere la serie successiva.', 'success');
    beep();
    return;
  }
  if (root && !root.querySelector('.rest-bar')) root.innerHTML = restBarHTML();
  const el = root?.querySelector('.rest-bar');
  if (el) {
    const remaining = Math.max(0, Math.ceil(remainingMs / 1000));
    const t = el.querySelector('.rest-time');
    if (t) t.textContent = fmtClock(remaining);
    const ring = el.querySelector('.rest-ring');
    if (ring) ring.style.setProperty('--p', `${r.total > 0 ? Math.min(100, (remaining / r.total) * 100) : 0}%`);
  }
}
function updateElapsed() {
  document.querySelectorAll('.js-elapsed').forEach(el => {
    const start = new Date(el.dataset.start).getTime();
    if (!Number.isNaN(start)) el.textContent = fmtClock((Date.now() - start) / 1000);
  });
}
function startRestTimer(seconds, exerciseName) {
  if (!seconds || seconds <= 0) return;
  const duration = Number(seconds);
  state.ui.restTimer = { endAt: Date.now() + duration * 1000, total: duration, exerciseName: exerciseName || '' };
  render(true);
}

function render(preserveScroll = false, scrollTopOverride = null) {
  if (!state.data) return;
  const y = scrollTopOverride !== null && scrollTopOverride !== undefined ? scrollTopOverride : window.scrollY;
  const app = document.getElementById('app');
  app.innerHTML = `<div class="shell">
    ${renderSidebar()}
    <div class="main">
      ${renderTopbar()}
      <main class="content" id="main-content">${renderCurrent()}</main>
    </div>
    ${renderBottomNav()}
    <div id="rest-root">${state.ui.restTimer ? restBarHTML() : ''}</div>
  </div>`;
  renderModals();
  updateElapsed();
  updateRestBar();
  if (preserveScroll) window.scrollTo(0, y);
}

function renderCurrent() {
  if (state.ui.detail) return renderDetail();
  switch (state.ui.tab) {
    case 'training': return renderTraining();
    case 'nutrition': return renderNutrition();
    case 'progress': return renderProgress();
    case 'settings': return renderSettings();
    default: return renderToday();
  }
}
function renderDetail() {
  const d = state.ui.detail;
  switch (d.type) {
    case 'plan': return renderPlanDetail(d.planId);
    case 'planEditor': return renderPlanEditor();
    case 'event': return renderEventDetail(d.eventId);
    case 'active': return renderActive(d.sessionId);
    case 'session': return renderSessionDetail(d.sessionId);
    case 'nutritionPlan': return renderNutritionPlanDetail(d.planId);
    case 'nutritionPlanEditor': return renderNutritionPlanEditor();
    case 'nutritionDay': return renderNutritionDay(d.dayKey);
    case 'exercise': return renderExerciseDetail();
    case 'healthWorkout': return renderHealthWorkoutDetail(d.uuid);
    case 'export': return renderExport();
    default: return '';
  }
}

// MARK: Oggi

function heroHTML({ eyebrow, title, sub, note = '', statusLabel, statusIcon, grad = '', stats = [], actions = '' }) {
  return `<section class="card hero-card ${grad}">
    <div class="hero">
      <div class="hero-top">
        <div><div class="eyebrow">${esc(eyebrow)}</div><h2>${esc(title)}</h2><div class="hero-sub">${esc(sub)}</div></div>
        <span class="badge">${icon(statusIcon, 12)} ${esc(statusLabel)}</span>
      </div>
      ${stats.length ? `<div class="hero-stats">${stats.map(s => `<div class="hero-stat"><strong>${esc(s.value)}</strong><span>${esc(s.label)}</span></div>`).join('')}</div>` : ''}
      ${note ? `<div class="hero-note">${esc(note)}</div>` : ''}
      ${actions ? `<div class="hero-actions">${actions}</div>` : ''}
    </div>
  </section>`;
}

function renderToday() {
  const today = todayStr();
  const prefs = dashboardPrefs();
  const active = activeSession();
  const todayEvents = sortedEventsForDay(today);
  const scheduled = todayEvents.find(e => e.kindRaw === 'scheduled');
  const completed = [...todayEvents].filter(e => e.kindRaw === 'completed').sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)))[0];
  const skipped = todayEvents.find(e => e.kindRaw === 'skipped');
  const rest = todayEvents.find(e => e.kindRaw === 'rest');
  let hero = '';
  if (active) {
    const totals = sessionTotals(active);
    const exercised = (active.exercises || []).filter(e => e.isCompleted).length;
    hero = heroHTML({
      eyebrow: 'Allenamento in corso', title: active.planNameSnapshot || 'Allenamento', sub: `Iniziato alle ${isoLocalTime(active.startDate)}`,
      statusLabel: 'In corso', statusIcon: 'play',
      stats: [
        { value: `${totals.completedSets}/${totals.totalSets}`, label: 'Serie' },
        { value: fmtKg(totals.volume), label: 'Volume' },
        { value: `${exercised}/${(active.exercises || []).length}`, label: 'Esercizi' },
      ],
      actions: `<button type="button" class="btn" data-act="openActive" data-id="${esc(active.id)}">${icon('play', 16)} Riprendi allenamento</button><button type="button" class="btn ghost" data-act="gotoTrainingCalendar">${icon('calendar', 16)} Apri calendario</button>`,
    });
  } else if (scheduled) {
    const plan = scheduled.planID ? findPlan(scheduled.planID) : null;
    const title = plan?.name || scheduled.planNameSnapshot || 'Allenamento programmato';
    const canStart = !!plan && (plan.exercises || []).length > 0;
    const stats = [];
    if (scheduled.time) stats.push({ value: scheduled.time, label: 'Orario' });
    if (plan) { stats.push({ value: String((plan.exercises || []).length), label: 'Esercizi' }); stats.push({ value: String((plan.exercises || []).reduce((a, e) => a + (e.targetSets || 0), 0)), label: 'Serie' }); }
    let note = scheduled.notes || 'Scheda pronta per l\'allenamento di oggi.';
    if (!plan) note = 'La scheda collegata non è più disponibile. Modifica l\'evento dal calendario.';
    else if (!(plan.exercises || []).length) note = 'La scheda non contiene esercizi. Aggiungine almeno uno prima di iniziare.';
    hero = heroHTML({
      eyebrow: 'Oggi', title, sub: 'Allenamento programmato', note, statusLabel: 'Programmato', statusIcon: 'calendar', grad: 'blue', stats,
      actions: `${canStart ? `<button type="button" class="btn" data-act="startEvent" data-id="${esc(scheduled.id)}">${icon('play', 16)} Avvia allenamento</button>` : ''}<button type="button" class="btn ghost" data-act="${canStart ? 'openEvent' : 'gotoTrainingCalendar'}" ${canStart ? `data-id="${esc(scheduled.id)}"` : ''}>${icon('calendar', 16)} Apri calendario</button>`,
    });
  } else if (completed) {
    const linked = completed.sessionID ? findSession(completed.sessionID) : null;
    if (linked && linked.completedAt) {
      const totals = sessionTotals(linked);
      hero = heroHTML({
        eyebrow: 'Oggi', title: linked.planNameSnapshot || 'Allenamento completato', sub: `Completato alle ${isoLocalTime(linked.completedAt)}`,
        note: completed.notes || '', statusLabel: 'Completato', statusIcon: 'check',
        stats: [{ value: fmtDuration(sessionDuration(linked)), label: 'Durata' }, { value: `${totals.completedSets}/${totals.totalSets}`, label: 'Serie' }, { value: fmtKg(totals.volume), label: 'Volume' }],
        actions: `<button type="button" class="btn" data-act="openSession" data-id="${esc(linked.id)}">${icon('eye', 16)} Vedi sessione</button><button type="button" class="btn ghost" data-act="gotoTrainingCalendar">${icon('calendar', 16)} Apri calendario</button>`,
      });
    } else {
      const plan = completed.planID ? findPlan(completed.planID) : null;
      const canRecord = !!plan && (plan.exercises || []).length > 0;
      hero = heroHTML({
        eyebrow: 'Oggi', title: plan?.name || completed.planNameSnapshot || 'Allenamento completato', sub: 'Segnato come completato senza dettagli',
        note: canRecord ? 'Puoi registrare serie e carichi in qualsiasi momento.' : 'La scheda collegata non è più disponibile.',
        statusLabel: 'Completato', statusIcon: 'check',
        actions: cannotRecordAction(canRecord, completed.id),
      });
    }
  } else if (skipped) {
    hero = heroHTML({
      eyebrow: 'Oggi', title: 'Allenamento saltato', sub: 'L\'allenamento previsto per oggi è stato contrassegnato come saltato.', note: 'Puoi ripristinarlo dal calendario se desideri recuperarlo.',
      statusLabel: 'Saltato', statusIcon: 'skip', grad: 'amber',
      actions: `<button type="button" class="btn" data-act="gotoTrainingCalendar">${icon('calendar', 16)} Apri calendario</button>`,
    });
  } else if (rest) {
    hero = heroHTML({
      eyebrow: 'Oggi', title: 'Giorno di riposo', sub: 'Recupero e rigenerazione: nessun allenamento previsto.',
      statusLabel: 'Riposo', statusIcon: 'moon', grad: 'purple',
      actions: `<button type="button" class="btn ghost" data-act="gotoTrainingCalendar">${icon('calendar', 16)} Apri calendario</button>`,
    });
  } else {
    hero = heroHTML({
      eyebrow: 'Oggi', title: 'Nessun allenamento previsto', sub: 'Programma una scheda dal calendario oppure concediti una giornata di recupero.',
      statusLabel: 'Libero', statusIcon: 'sparkles',
      actions: `<button type="button" class="btn" data-act="gotoTrainingCalendar">${icon('plus', 16)} Programma allenamento</button>`,
    });
  }

  const cards = [];
  if (prefs.showNutrition) cards.push(renderDashNutrition(today));
  if (prefs.showHealth) cards.push(renderDashHealth());
  const sideCards = [];
  if (prefs.showUpcoming) sideCards.push(renderDashUpcoming(today, active, scheduled));
  if (prefs.showProgress) sideCards.push(renderDashProgress(today));
  const greetHour = new Date().getHours();
  const greeting = greetHour >= 5 && greetHour < 12 ? 'Buongiorno' : greetHour >= 12 && greetHour < 18 ? 'Buon pomeriggio' : 'Buonasera';
  return `<div class="dash-hero">
      <div class="page-head">
        <div><h1>${greeting}</h1><p class="lead">${esc(dateLongYMD(today))}</p></div>
        <div class="actions"><button type="button" class="btn ghost sm" data-act="gotoDashboardPrefs">${icon('settings', 15)} Personalizza Home</button></div>
      </div>
      ${hero}
    </div>
    ${cards.length ? `<div class="grid two" style="margin-bottom:16px">${cards.join('')}</div>` : ''}
    ${sideCards.length ? `<div class="grid two">${sideCards.join('')}</div>` : ''}
    ${!prefs.showNutrition && !prefs.showHealth && !prefs.showUpcoming && !prefs.showProgress ? `<div class="info-box blue">${icon('info', 17)}<span>Tutte le schede della Home sono nascoste. Riattivale da Personalizza Home.</span></div>` : ''}`;
}

function cannotRecordAction(canRecord, eventId) {
  return canRecord
    ? `<button type="button" class="btn" data-act="startEvent" data-id="${esc(eventId)}">${icon('edit', 16)} Registra esecuzione</button><button type="button" class="btn ghost" data-act="openEvent" data-id="${esc(eventId)}">${icon('calendar', 16)} Apri calendario</button>`
    : `<button type="button" class="btn" data-act="gotoTrainingCalendar">${icon('calendar', 16)} Apri calendario</button>`;
}

function renderDashNutrition(today) {
  const day = findDay(today);
  const st = settings();
  let body = '';
  if (day) {
    const totals = dayTotals(day);
    const planName = day.planNameSnapshot || ((day.plannedMeals || []).length ? 'Pasti programmati manualmente' : 'Nessun piano assegnato');
    const plannedCount = (day.plannedMeals || []).length;
    const consumedCount = (day.plannedMeals || []).filter(m => isPlannedConsumed(day, m)).length;
    body += macroStripHTML(totals.consumed);
    if (plannedCount > 0) {
      body += `<div class="row small muted" style="gap:6px">${icon('list', 14)}<span>Pasti previsti consumati: <strong style="color:var(--text)">${consumedCount} di ${plannedCount}</strong></span></div>`;
      body += `<div class="chips-scroll">${day.plannedMeals.map(m => chipHTML(m.name, isPlannedConsumed(day, m) ? '' : 'gray', isPlannedConsumed(day, m) ? 'check' : '' )).join('')}</div>`;
    } else if (!hasConsumedFood(day)) {
      body += `<div class="small muted">Nessun pasto pianificato o registrato per oggi.</div>`;
    }
    if (hasAnyGoal(st)) {
      body += `<hr class="divider">${goalRowsHTML(totals.consumed, st, true)}`;
    } else {
      body += `<div class="row between"><span class="small muted">Obiettivi giornalieri non impostati.</span><button type="button" class="link-btn" data-act="gotoGoals">Imposta obiettivi ${icon('arrow-right', 14)}</button></div>`;
    }
    body += `<button type="button" class="btn coral block" data-act="openDay" data-date="${today}">${icon('edit', 16)} Gestisci giornata</button>`;
    return `<section class="card stack"><div class="row top between"><div><h3 style="font-size:17px;font-weight:800">Alimentazione di oggi</h3><div class="small muted" style="margin-top:2px">Piano: ${esc(planName)}</div></div><div class="icon-tile sm coral">${icon('utensils', 17)}</div></div>${body}</section>`;
  }
  return `<section class="card stack"><div class="row top between"><div><h3 style="font-size:17px;font-weight:800">Alimentazione di oggi</h3><div class="small muted" style="margin-top:2px">Nessun piano assegnato</div></div><div class="icon-tile sm coral">${icon('utensils', 17)}</div></div>
    ${emptyHTML('utensils', 'Nessun piano per oggi', 'Assegna un piano alimentare o registra i pasti realmente consumati.', `<button type="button" class="btn coral sm" data-act="openDay" data-date="${today}">${icon('plus', 15)} Pianifica alimentazione</button>`, true)}
  </section>`;
}

function renderDashHealth() {
  const workouts = D()?.healthWorkouts || [];
  const latest = workouts[0];
  let body = '';
  if (latest) {
    body = `<div class="list-item clickable" data-act="openHealthWorkout" data-uuid="${esc(latest.healthKitUUID)}">
      <div class="thumb red">${icon('heart', 19)}</div>
      <div class="grow"><div class="row-title">${esc(latest.activityName)}</div><div class="row-sub">${esc(dateTimeISO(latest.startDate))}</div>
        <div class="chips" style="margin-top:6px">${chipHTML(fmtDuration(latest.durationSeconds), 'red', 'clock')}${latest.activeEnergyKcal !== null && latest.activeEnergyKcal !== undefined ? chipHTML(fmtKcal(latest.activeEnergyKcal), 'amber', 'flame') : ''}${latest.averageHeartRate !== null && latest.averageHeartRate !== undefined ? chipHTML(`FC ${fmtHR(latest.averageHeartRate)}`, 'red', 'heart') : ''}</div>
      </div>${icon('chevron-right', 16, 'chev')}
    </div>`;
  } else {
    const healthIntro = isStaticWeb()
      ? 'La sincronizzazione automatica con Apple Salute (HealthKit) non è disponibile in questa versione web: FormaWeb non si collega ad Apple Salute né all\'app Fitness.'
      : 'Su Windows la sincronizzazione automatica HealthKit non è disponibile: FormaWeb non si collega ad Apple Salute né all\'app Fitness.';
    body = `<p class="small muted" style="line-height:1.5">${healthIntro} Importa il file esportato da Apple Salute (export.zip o export.xml) oppure un backup JSON dell'app iOS Forma per consultare gli allenamenti Apple Watch.</p>`;
  }
  const backupButton = `<button type="button" class="btn ghost block" data-act="openExport">${icon('upload', 16)} Importa backup JSON</button>`;
  const buttons = latest
    ? `<div class="row wrap">${healthFileInput('Importa file Apple Salute', 'btn ghost')}${backupButton.replace('block', '')}</div>`
    : `${healthFileInput('Importa file Apple Salute', 'btn health block')}${backupButton}`;
  return `<section class="card stack"><div class="row top between"><div><h3 style="font-size:17px;font-weight:800">Apple Watch e Apple Salute</h3><div class="small muted" style="margin-top:2px">${workouts.length ? `${workouts.length} ${workouts.length === 1 ? 'allenamento importato' : 'allenamenti importati'}` : 'Nessun dato importato'}</div></div><div class="icon-tile sm red">${icon('heart', 17)}</div></div>${body}${buttons}</section>`;
}

function renderDashUpcoming(today, active, primaryScheduled) {
  const excluded = new Set();
  if (active?.eventID) excluded.add(active.eventID);
  if (!active && primaryScheduled) excluded.add(primaryScheduled.id);
  const upcoming = sortEvents((D()?.calendarEvents || []).filter(e => e.kindRaw === 'scheduled' && e.date >= today && !excluded.has(e.id))).slice(0, 3);
  return `<section class="card stack"><div class="row top between"><div><h3 style="font-size:17px;font-weight:800">Prossimi allenamenti</h3><div class="small muted" style="margin-top:2px">Eventi programmati nel calendario</div></div><div class="icon-tile sm blue">${icon('calendar', 17)}</div></div>
    ${upcoming.length ? `<div class="list">${upcoming.map(e => {
      const meta = eventMeta(e.kindRaw);
      return `<div class="list-item clickable" data-act="openEvent" data-id="${esc(e.id)}">
        <div class="thumb blue" style="width:42px;height:42px;flex-basis:42px;flex-direction:column;gap:0;border-radius:12px"><span style="font-size:9px;font-weight:800;text-transform:uppercase;opacity:.85">${esc(weekdayShortYMD(e.date).slice(0, 3))}</span><strong style="font-size:16px;line-height:1.1">${parseYMD(e.date).getDate()}</strong></div>
        <div class="grow"><div class="row-title">${esc(e.planNameSnapshot || 'Allenamento')}</div><div class="row-sub">${esc(relativeDayLabel(e.date))}${e.time ? ` · ore ${esc(e.time)}` : ''}</div></div>${icon('chevron-right', 16, 'chev')}
      </div>`;
    }).join('')}</div>` : `<p class="small muted">Nessun altro allenamento programmato.</p>`}
  </section>`;
}

function renderDashProgress(today) {
  const weekStart = startOfWeek(today);
  const weekEnd = addDays(weekStart, 7);
  const sessions = completedSessionsList(D()?.workoutSessions || []).filter(s => s._day >= weekStart && s._day < weekEnd);
  const healthCount = (D()?.healthWorkouts || []).filter(w => { const d = isoLocalDate(w.startDate); return d && d >= weekStart && d < weekEnd; }).length;
  const weekEvents = (D()?.calendarEvents || []).filter(e => e.kindRaw !== 'rest' && e.date >= weekStart && e.date < weekEnd);
  const completedEvents = weekEvents.filter(e => e.kindRaw === 'completed').length;
  const volume = sessions.reduce((a, s) => a + s._totals.volume, 0);
  const mini = (iconName, value, label) => `<div class="mini-stat">${icon(iconName, 15)}<strong>${esc(value)}</strong><span>${esc(label)}</span></div>`;
  return `<section class="card stack"><div class="row top between"><div><h3 style="font-size:17px;font-weight:800">Questa settimana</h3><div class="small muted" style="margin-top:2px">Riepilogo dei progressi</div></div><div class="icon-tile sm purple">${icon('chart', 17)}</div></div>
    <div class="mini-grid">
      ${mini('dumbbell', String(sessions.length), 'In app')}
      ${mini('watch', String(healthCount), 'Apple Watch')}
      ${mini('check', weekEvents.length ? `${completedEvents}/${weekEvents.length}` : '—', 'Completati / programmati')}
      ${mini('scale', volume > 0 ? fmtKg(volume) : '—', 'Volume sollevato')}
    </div>
    <button type="button" class="btn soft-purple block" data-act="gotoProgress">Vai ai Progressi ${icon('arrow-right', 15)}</button>
  </section>`;
}

// MARK: Allenamento — struttura e schede

function renderTraining() {
  const tabs = [{ id: 'plans', label: 'Schede' }, { id: 'calendar', label: 'Calendario' }, { id: 'history', label: 'Storico' }];
  const sub = `<div class="subnav"><div class="segmented">${tabs.map(t => `<button type="button" class="${state.ui.workoutTab === t.id ? 'active' : ''}" data-act="setWorkoutTab" data-tab="${t.id}">${t.label}</button>`).join('')}</div>
    <div class="row">${state.ui.workoutTab === 'calendar' ? `<button type="button" class="btn ghost sm" data-act="calToday">${icon('calendar', 15)} Oggi</button>` : ''}${state.ui.workoutTab === 'plans' ? `<button type="button" class="btn primary sm" data-act="newPlan">${icon('plus', 15)} Nuova scheda</button>` : state.ui.workoutTab === 'calendar' ? `<button type="button" class="btn primary sm" data-act="newEvent">${icon('plus', 15)} Nuovo allenamento</button>` : ''}</div></div>`;
  let content = '';
  if (state.ui.workoutTab === 'calendar') content = renderWorkoutCalendar();
  else if (state.ui.workoutTab === 'history') content = renderWorkoutHistory();
  else content = renderPlansList();
  return sub + content;
}

function renderPlansList() {
  const plans = [...(D()?.workoutPlans || [])].sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
  if (!plans.length) {
    return `<div class="card">${emptyHTML('dumbbell', 'Nessuna scheda di allenamento', 'Crea la tua prima scheda: aggiungi esercizi, serie, ripetizioni, carichi e tempi di recupero. Potrai programmarla nel calendario e registrare i valori realmente eseguiti.', `<button type="button" class="btn primary" data-act="newPlan">${icon('plus', 16)} Nuova scheda</button>`)}</div>`;
  }
  return `<div class="grid auto">${plans.map(plan => {
    const groups = planMuscleGroups(plan);
    const sets = (plan.exercises || []).reduce((a, e) => a + (e.targetSets || 0), 0);
    return `<article class="card plan-card clickable" data-act="openPlan" data-id="${esc(plan.id)}">
      <div class="plan-head">
        <div class="icon-tile">${icon('dumbbell', 21)}</div>
        <div class="grow"><h3>${esc(plan.name)}</h3>${plan.planDescription ? `<p>${esc(plan.planDescription)}</p>` : ''}</div>
        <div class="row" style="gap:2px;flex:0 0 auto">
          <button type="button" class="icon-btn-plain" data-act="editPlan" data-id="${esc(plan.id)}" title="Modifica scheda" aria-label="Modifica scheda">${icon('edit', 16)}</button>
          <button type="button" class="icon-btn-plain" data-act="dupPlan" data-id="${esc(plan.id)}" title="Duplica scheda" aria-label="Duplica scheda">${icon('copy', 16)}</button>
          <button type="button" class="icon-btn-plain" data-act="delPlan" data-id="${esc(plan.id)}" title="Elimina scheda" aria-label="Elimina scheda">${icon('trash', 16)}</button>
        </div>
      </div>
      ${(plan.exercises || []).length ? `<div class="chips-scroll">${groups.map(g => chipHTML(g, muscleTone(g), muscleIcon(g))).join('')}</div>` : `<div class="small muted">Nessun esercizio inserito</div>`}
      <div class="plan-meta"><span>${icon('list', 13)} ${(plan.exercises || []).length} ${(plan.exercises || []).length === 1 ? 'esercizio' : 'esercizi'}</span><span>${icon('repeat', 13)} ${sets} serie</span><span style="margin-left:auto">${esc(dateShortYMD(isoLocalDate(plan.updatedAt)))}</span></div>
    </article>`;
  }).join('')}</div>`;
}

function renderPlanDetail(planId) {
  const plan = findPlan(planId);
  if (!plan) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Scheda non trovata', 'La scheda potrebbe essere stata eliminata.')}</div>`;
  const exercises = [...(plan.exercises || [])].sort((a, b) => a.orderIndex - b.orderIndex);
  const groups = [];
  const map = new Map();
  for (const ex of exercises) {
    if (!map.has(ex.muscleGroupRaw)) { map.set(ex.muscleGroupRaw, []); groups.push(ex.muscleGroupRaw); }
    map.get(ex.muscleGroupRaw).push(ex);
  }
  const groupedMode = state.ui.planGroupView !== 'order';
  const exerciseHTML = (ex, number) => `<div class="card exercise-card">
      <div class="exercise-head">
        <div class="exercise-num">${number !== null ? number : icon(muscleIcon(ex.muscleGroupRaw), 13)}</div>
        <div class="grow"><h4>${esc(ex.name)}</h4>
          <div class="chips" style="margin-top:6px">${chipHTML(ex.muscleGroupRaw, muscleTone(ex.muscleGroupRaw), muscleIcon(ex.muscleGroupRaw))}${chipHTML(`${ex.targetSets} × ${ex.targetReps}`, '', 'repeat')}${chipHTML(ex.targetWeight > 0 ? fmtKg(ex.targetWeight) : 'Corpo libero', 'amber', 'scale')}${chipHTML(`Recupero ${fmtRest(ex.restSeconds)}`, 'blue', 'timer')}</div>
        </div>
      </div>
      ${ex.exerciseDescription ? `<div class="exercise-desc">${esc(ex.exerciseDescription)}</div>` : ''}
      ${ex.notes ? `<div class="small muted" style="margin-top:7px;display:flex;gap:6px;align-items:flex-start">${icon('note', 14)}<span class="notes-text">${esc(ex.notes)}</span></div>` : ''}
    </div>`;
  let exercisesHtml = '';
  if (!exercises.length) {
    exercisesHtml = `<div class="card">${emptyHTML('list', 'Scheda vuota', 'Aggiungi almeno un esercizio per poter programmare e avviare l\'allenamento.', `<button type="button" class="btn primary" data-act="editPlan" data-id="${esc(plan.id)}">${icon('edit', 16)} Aggiungi esercizi</button>`, true)}</div>`;
  } else {
    const toggle = exercises.length > 1 ? `<div class="segmented" style="margin-bottom:10px"><button type="button" class="${groupedMode ? 'active' : ''}" data-act="setPlanGroupView" data-value="group">Per gruppo</button><button type="button" class="${!groupedMode ? 'active' : ''}" data-act="setPlanGroupView" data-value="order">Ordine</button></div>` : '';
    let list = '';
    if (groupedMode) {
      groups.forEach(g => {
        list += `<div class="group-title">${icon(muscleIcon(g), 15)} ${esc(g)} <span class="muted" style="font-weight:600">· ${map.get(g).length}</span></div><div class="exercise-stack" style="margin-bottom:12px">${map.get(g).map(ex => exerciseHTML(ex, null)).join('')}</div>`;
      });
    } else {
      list = `<div class="exercise-stack">${exercises.map((ex, i) => exerciseHTML(ex, i + 1)).join('')}</div>`;
    }
    exercisesHtml = toggle + list;
  }
  return `${backRowHTML()}
  <section class="card hero-card" style="margin-bottom:14px"><div class="hero">
    <div class="hero-top"><div class="row top" style="gap:11px"><div class="icon-tile" style="background:rgba(255,255,255,.16)">${icon('dumbbell', 22)}</div><div><h2>${esc(plan.name)}</h2>${plan.planDescription ? `<div class="hero-sub">${esc(plan.planDescription)}</div>` : ''}</div></div></div>
    ${groups.length ? `<div class="chips" style="margin-top:12px">${groups.map(g => `<span class="chip" style="background:rgba(255,255,255,.16);color:#fff">${icon(muscleIcon(g), 11)}${esc(g)}</span>`).join('')}</div>` : ''}
    <div class="hero-stats" style="margin-top:13px"><div class="hero-stat"><strong>${exercises.length}</strong><span>Esercizi</span></div><div class="hero-stat"><strong>${exercises.reduce((a, e) => a + e.targetSets, 0)}</strong><span>Serie totali</span></div><div class="hero-stat"><strong>${esc(dateShortYMD(isoLocalDate(plan.updatedAt)))}</strong><span>Ultima modifica</span></div></div>
  </div></section>
  <div class="row wrap" style="margin-bottom:14px">
    <button type="button" class="btn primary" data-act="schedulePlan" data-id="${esc(plan.id)}"${exercises.length ? '' : ' disabled'}>${icon('calendar', 16)} Programma allenamento</button>
    <button type="button" class="btn soft" data-act="editPlan" data-id="${esc(plan.id)}">${icon('edit', 15)} Modifica</button>
    <button type="button" class="btn ghost" data-act="dupPlan" data-id="${esc(plan.id)}">${icon('copy', 15)} Duplica</button>
    <button type="button" class="btn danger" data-act="delPlan" data-id="${esc(plan.id)}">${icon('trash', 15)} Elimina</button>
  </div>
  ${!exercises.length ? `<div class="warn-strip" style="margin-bottom:14px">${icon('alert', 16)}<span>Aggiungi almeno un esercizio per programmare la scheda.</span></div>` : ''}
  ${plan.notes ? `<div class="card" style="margin-bottom:14px"><h3 style="font-size:15px;font-weight:800;margin-bottom:6px">Note personali</h3><p class="small muted notes-text">${esc(plan.notes)}</p></div>` : ''}
  <div class="section-title"><div><h2>Esercizi</h2><p>${exercises.length ? 'Gli esercizi vengono copiati nella sessione quando avvii l\'allenamento.' : 'La scheda non contiene ancora esercizi.'}</p></div></div>
  ${exercisesHtml}`;
}

function renderPlanEditor() {
  const d = state.ui.planDraft;
  if (!d) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Bozza non disponibile', 'Torna alle schede e riprova.')}</div>`;
  const title = state.ui.detail?.planId ? 'Modifica scheda' : 'Nuova scheda';
  const exHtml = d.exercises.length ? d.exercises.map((ex, i) => `
    <div class="edit-row">
      <div class="order-btns">
        <button type="button" data-act="planExerciseMove" data-index="${i}" data-dir="-1"${i === 0 ? ' disabled' : ''} aria-label="Sposta su">${icon('chevron-up', 13)}</button>
        <button type="button" data-act="planExerciseMove" data-index="${i}" data-dir="1"${i === d.exercises.length - 1 ? ' disabled' : ''} aria-label="Sposta giù">${icon('chevron-down', 13)}</button>
      </div>
      <div class="grow"><div class="row-title">${esc(ex.name || 'Esercizio senza nome')}</div><div class="row-sub">${ex.targetSets} × ${ex.targetReps} · ${ex.targetWeight > 0 ? fmtKg(ex.targetWeight) : 'Corpo libero'} · recupero ${fmtRest(ex.restSeconds)} · ${esc(ex.muscleGroupRaw)}</div></div>
      <div class="row-actions">
        <button type="button" class="icon-btn-plain" data-act="planExerciseEdit" data-index="${i}" aria-label="Modifica esercizio">${icon('edit', 16)}</button>
        <button type="button" class="icon-btn-plain" data-act="planExerciseDelete" data-index="${i}" aria-label="Elimina esercizio">${icon('trash', 16)}</button>
      </div>
    </div>`).join('') : `<p class="hint">Nessun esercizio inserito. Aggiungi il primo esercizio per iniziare a costruire la scheda.</p>`;
  return `${backRowHTML('Annulla')}
    <form data-form="planEditor" novalidate class="stack">
      <div class="page-head"><div><h1>${title}</h1><p class="lead">Compila i dettagli e costruisci la scheda esercizio per esercizio.</p></div></div>
      <div class="card builder-section">
        <h3>Dettagli</h3>
        <div class="form-grid">
          <div class="field span-2"><label for="plan-name">Nome scheda</label><input class="input" id="plan-name" data-draft="plan" data-field="name" value="${esc(d.name)}" placeholder="Es. Upper A — Forza" autocomplete="off"></div>
          <div class="field span-2"><label for="plan-desc">Descrizione (facoltativa)</label><textarea class="input" id="plan-desc" data-draft="plan" data-field="planDescription" rows="2">${esc(d.planDescription)}</textarea></div>
          <div class="field span-2"><label for="plan-notes">Note personali (facoltative)</label><textarea class="input" id="plan-notes" data-draft="plan" data-field="notes" rows="2">${esc(d.notes)}</textarea></div>
        </div>
      </div>
      <div class="card builder-section">
        <div class="row between"><div><h3>Esercizi <span class="muted" style="font-weight:600">· ${d.exercises.length} · ${d.exercises.reduce((a, e) => a + Number(e.targetSets || 0), 0)} serie</span></h3><p class="hint" style="margin:3px 0 0">Usa le frecce per riordinare. Le modifiche vengono salvate solo premendo Salva scheda.</p></div></div>
        <div class="stack sm" style="margin-top:12px">${exHtml}</div>
        <button type="button" class="btn soft" style="margin-top:12px" data-act="planExerciseAdd">${icon('plus', 16)} Aggiungi esercizio</button>
      </div>
      <div class="row" style="justify-content:flex-end;gap:8px;flex-wrap:wrap">
        <button type="button" class="btn ghost" data-act="back">Annulla</button>
        <button type="submit" class="btn primary">${icon('save', 16)} Salva scheda</button>
      </div>
    </form>`;
}

// MARK: Calendario allenamenti

function eventCardHTML(event) {
  const meta = eventMeta(event.kindRaw);
  const isRest = event.kindRaw === 'rest';
  return `<div class="card tight clickable" data-act="openEvent" data-id="${esc(event.id)}" style="margin-bottom:8px">
    <div class="row top">
      <div class="icon-tile sm ${meta.grad === 'amber' ? 'amber' : meta.grad === 'purple' ? 'purple' : meta.grad === 'blue' ? 'blue' : meta.tone === 'green' ? '' : 'gray'}">${icon(isRest ? 'moon' : event.kindRaw === 'completed' ? 'check' : event.kindRaw === 'skipped' ? 'skip' : 'calendar', 17)}</div>
      <div class="grow"><div class="row between" style="gap:7px;align-items:flex-start"><strong style="font-size:14.5px;overflow-wrap:anywhere">${esc(isRest ? 'Giorno di riposo' : event.planNameSnapshot || 'Allenamento')}</strong>${badgeHTML(meta.label, meta.tone, meta.icon)}</div>
        <div class="small muted" style="margin-top:3px;display:flex;align-items:center;gap:5px">${icon('clock', 13)} ${event.time ? esc(event.time) : 'Senza orario'}</div>
        ${event.notes ? `<div class="small muted notes-text" style="margin-top:5px">${esc(event.notes)}</div>` : ''}
      </div>
      ${icon('chevron-right', 16, 'chev')}
    </div>
  </div>`;
}

function eventDotsForDay(dateStr) {
  const events = (D()?.calendarEvents || []).filter(e => e.date === dateStr);
  const order = ['completed', 'scheduled', 'skipped', 'rest'];
  const tones = { completed: 'green', scheduled: 'blue', skipped: 'amber', rest: 'purple' };
  return order.filter(k => events.some(e => e.kindRaw === k)).slice(0, 3).map(k => `<i class="${tones[k]}"></i>`).join('');
}

function monthGridHTML(selectedDate, markersFn, actName) {
  const days = monthGridDays(selectedDate);
  const month = selectedDate.slice(0, 7);
  const today = todayStr();
  const initials = ['L', 'M', 'M', 'G', 'V', 'S', 'D'];
  return `<div class="cal-weekdays">${initials.map(d => `<span>${d}</span>`).join('')}</div>
  <div class="cal-grid">${days.map(d => {
    const out = d.slice(0, 7) !== month;
    const cls = `cal-cell${out ? ' out' : ''}${d === selectedDate ? ' selected' : ''}${d === today ? ' today' : ''}`;
    return `<button type="button" class="${cls}" data-act="${actName}" data-date="${d}" aria-label="${esc(dateLongYMD(d))}"><span class="cal-day">${parseYMD(d).getDate()}</span><span class="cal-dots">${markersFn(d)}</span></button>`;
  }).join('')}</div>`;
}

function weekStripHTML(selectedDate, markersFn, actName) {
  const days = weekDays(selectedDate);
  const today = todayStr();
  return `<div class="week-strip">${days.map(d => {
    const cls = `week-day${d === selectedDate ? ' selected' : ''}${d === today ? ' today' : ''}`;
    return `<button type="button" class="${cls}" data-act="${actName}" data-date="${d}" aria-label="${esc(dateLongYMD(d))}"><span class="wd">${esc(weekdayShortYMD(d))}</span><span class="dn">${parseYMD(d).getDate()}</span><span class="cal-dots">${markersFn(d)}</span></button>`;
  }).join('')}</div>`;
}

function calModeTitle(selectedDate, mode) {
  if (mode === 'week') return { title: rangeLabel(startOfWeek(selectedDate), addDays(startOfWeek(selectedDate), 7)), sub: 'Settimana' };
  if (mode === 'day') return { title: weekdayDateYMD(selectedDate), sub: String(parseYMD(selectedDate).getFullYear()) };
  return { title: monthYearYMD(selectedDate), sub: '' };
}

function renderWorkoutCalendar() {
  const sel = state.ui.selectedDate || todayStr();
  const mode = state.ui.calMode || 'month';
  const meta = calModeTitle(sel, mode);
  const modes = [{ id: 'month', label: 'Mese' }, { id: 'week', label: 'Settimana' }, { id: 'day', label: 'Giorno' }];
  const card = `<div class="card cal-card">
    <div class="cal-nav">
      <button type="button" class="btn ghost icon sm" data-act="calPrev" aria-label="Periodo precedente">${icon('chevron-left', 16)}</button>
      <div style="text-align:center;min-width:0"><h3>${esc(meta.title)}</h3>${meta.sub ? `<div class="small muted">${esc(meta.sub)}</div>` : ''}</div>
      <button type="button" class="btn ghost icon sm" data-act="calNext" aria-label="Periodo successivo">${icon('chevron-right', 16)}</button>
    </div>
    ${mode === 'month' ? monthGridHTML(sel, eventDotsForDay, 'selectWorkoutDate') : weekStripHTML(sel, eventDotsForDay, 'selectWorkoutDate')}
  </div>`;
  const legend = `<div class="legend" style="margin:11px 2px 14px"><span><i class="dot blue"></i> Programmato</span><span><i class="dot green"></i> Completato</span><span><i class="dot amber"></i> Saltato</span><span><i class="dot purple"></i> Riposo</span></div>`;
  const modeSwitch = `<div class="segmented" style="margin-bottom:12px">${modes.map(m => `<button type="button" class="${mode === m.id ? 'active' : ''}" data-act="setCalMode" data-mode="${m.id}">${m.label}</button>`).join('')}</div>`;
  return `${modeSwitch}${card}${legend}${mode === 'week' ? renderWeekAgenda(sel) : renderDayWorkoutSection(sel)}`;
}

function renderDayWorkoutSection(sel) {
  const events = sortedEventsForDay(sel);
  const rest = events.find(e => e.kindRaw === 'rest');
  const workouts = events.filter(e => e.kindRaw !== 'rest');
  const isToday = sel === todayStr();
  let html = `<div class="section-title"><div><div class="row" style="gap:8px"><h2>${esc(weekdayDateYMD(sel))}</h2>${isToday ? badgeHTML('Oggi', '', '') : ''}</div><p>${parseYMD(sel).getFullYear()} · ${events.length ? `${workouts.length} ${workouts.length === 1 ? 'allenamento' : 'allenamenti'}${rest ? ' · riposo' : ''}` : 'nessun evento'}</p></div></div>`;
  if (!events.length) {
    html += `<div class="card">${emptyHTML('calendar', 'Nessun evento', 'Programma un allenamento con una delle tue schede oppure segna questo giorno come riposo.', `<div class="row wrap" style="justify-content:center"><button type="button" class="btn primary" data-act="newEvent" data-date="${sel}">${icon('plus', 16)} Programma scheda</button><button type="button" class="btn soft-purple" data-act="markRest" data-date="${sel}">${icon('moon', 16)} Segna giorno di riposo</button></div>`)}</div>`;
  } else {
    html += events.map(eventCardHTML).join('');
    if (rest) {
      html += `<div class="row wrap"><button type="button" class="btn primary" data-act="newEvent" data-date="${sel}">${icon('plus', 16)} Programma allenamento</button><button type="button" class="btn soft-purple" data-act="removeRest" data-date="${sel}">${icon('moon', 16)} Rimuovi riposo</button></div>`;
    } else {
      html += `<button type="button" class="btn ghost block" data-act="newEvent" data-date="${sel}">${icon('plus', 16)} Aggiungi allenamento</button>`;
    }
  }
  return html;
}

function renderWeekAgenda(sel) {
  const days = weekDays(sel);
  const weekStart = days[0];
  const weekEnd = addDays(weekStart, 7);
  const weekEvents = (D()?.calendarEvents || []).filter(e => e.kindRaw !== 'rest' && e.date >= weekStart && e.date < weekEnd);
  const restDays = days.filter(d => (D()?.calendarEvents || []).some(e => e.date === d && e.kindRaw === 'rest')).length;
  let html = `<div class="section-title"><div><h2>Agenda settimanale</h2><p>${esc(rangeLabel(weekStart, weekEnd))} · ${weekEvents.length} ${weekEvents.length === 1 ? 'allenamento' : 'allenamenti'} · ${restDays} ${restDays === 1 ? 'giorno di riposo' : 'giorni di riposo'}</p></div></div><div class="stack sm">`;
  for (const day of days) {
    const events = sortedEventsForDay(day);
    const isToday = day === todayStr();
    html += `<div class="card tight agenda-day ${day === sel ? 'selected' : ''}">
      <button type="button" class="agenda-day-head" data-act="selectDateOpenDay" data-date="${day}">
        <strong>${esc(weekdayDateYMD(day))}</strong>${isToday ? badgeHTML('Oggi', '') : ''}
        <span class="small muted" style="font-weight:600">${events.length ? `${events.length} ${events.length === 1 ? 'evento' : 'eventi'}` : 'Nessun evento'}</span>${icon('chevron-right', 15, 'chev')}
      </button>
      ${events.length ? events.map(e => {
        const meta = eventMeta(e.kindRaw);
        return `<button type="button" class="agenda-item" data-act="openEvent" data-id="${esc(e.id)}">
          <div class="thumb ${meta.grad === 'amber' ? 'amber' : meta.grad === 'purple' ? 'purple' : meta.grad === 'blue' ? 'blue' : 'gray'}">${icon(e.kindRaw === 'rest' ? 'moon' : e.kindRaw === 'completed' ? 'check' : e.kindRaw === 'skipped' ? 'skip' : 'calendar', 14)}</div>
          <div class="grow"><div class="row-title" style="font-size:13px">${esc(e.kindRaw === 'rest' ? 'Giorno di riposo' : e.planNameSnapshot || 'Allenamento')}</div><div class="row-sub">${e.time ? `Ore ${esc(e.time)} · ` : ''}${esc(meta.label)}</div></div>${icon('chevron-right', 14, 'chev')}
        </button>`;
      }).join('') : `<div class="small muted" style="padding:2px 2px 4px">Nessun allenamento o giorno di riposo programmato. Tocca l'intestazione per aprire il giorno.</div>`}
    </div>`;
  }
  return html + '</div>';
}

function renderEventDetail(eventId) {
  const event = findEvent(eventId);
  if (!event) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Evento non trovato', 'L\'evento potrebbe essere stato eliminato.')}</div>`;
  const isRest = event.kindRaw === 'rest';
  const plan = event.planID ? findPlan(event.planID) : null;
  const active = event.sessionID ? findSession(event.sessionID) : null;
  const activeSess = active && !active.completedAt ? active : null;
  const completedSess = active && active.completedAt ? active : null;
  const canStart = (event.kindRaw === 'scheduled' || event.kindRaw === 'completed') && !activeSess && !completedSess && plan && (plan.exercises || []).length > 0;
  const meta = eventMeta(event.kindRaw);
  const grad = event.kindRaw === 'scheduled' ? 'blue' : event.kindRaw === 'completed' ? 'green' : event.kindRaw === 'skipped' ? 'amber' : 'purple';
  const hero = `<section class="card hero-card ${grad}" style="margin-bottom:14px"><div class="hero">
    <div class="hero-top"><div class="row top" style="gap:11px"><div class="icon-tile" style="background:rgba(255,255,255,.16)">${icon(isRest ? 'moon' : event.kindRaw === 'completed' ? 'check' : event.kindRaw === 'skipped' ? 'skip' : 'calendar', 22)}</div><div><div class="eyebrow">${esc(meta.label)}</div><h2>${esc(isRest ? 'Giorno di riposo' : event.planNameSnapshot || 'Allenamento')}</h2><div class="hero-sub">${esc(dateLongYMD(event.date))}${event.time ? ` · ore ${esc(event.time)}` : ''}</div></div></div></div>
  </div></section>`;
  const rows = [`<div class="kv-row"><div class="kv-icon">${icon('calendar', 13)}</div><div><small>Data</small><strong>${esc(dateLongYMD(event.date))}</strong></div></div>`,
    `<div class="kv-row"><div class="kv-icon">${icon('clock', 13)}</div><div><small>Orario</small><strong>${event.time ? esc(event.time) : 'Senza orario'}</strong></div></div>`,
    `<div class="kv-row"><div class="kv-icon">${icon(meta.icon, 13)}</div><div><small>Stato</small><strong>${esc(meta.label)}</strong></div></div>`];
  if (!isRest) {
    if (plan) {
      rows.push(`<div class="kv-row"><div class="kv-icon">${icon('dumbbell', 13)}</div><div><small>Scheda</small><strong>${esc(plan.name)}</strong></div></div>`);
      rows.push(`<div class="kv-row"><div class="kv-icon">${icon('list', 13)}</div><div><small>Esercizi · serie previste</small><strong>${(plan.exercises || []).length} esercizi · ${(plan.exercises || []).reduce((a, e) => a + e.targetSets, 0)} serie</strong></div></div>`);
    } else {
      rows.push(`<div class="kv-row"><div class="kv-icon" style="background:var(--amber-soft);color:var(--amber)">${icon('alert', 13)}</div><div><small>Scheda</small><strong>${esc(event.planNameSnapshot || 'Non disponibile')}${event.planNameSnapshot ? ' (non più disponibile)' : ''}</strong></div></div>`);
    }
  }
  if (completedSess) {
    const t = sessionTotals(completedSess);
    rows.push(`<div class="kv-row"><div class="kv-icon">${icon('timer', 13)}</div><div><small>Durata</small><strong>${fmtDuration(sessionDuration(completedSess))}</strong></div></div>`);
    rows.push(`<div class="kv-row"><div class="kv-icon">${icon('check', 13)}</div><div><small>Serie completate</small><strong>${t.completedSets} su ${t.totalSets}</strong></div></div>`);
    rows.push(`<div class="kv-row"><div class="kv-icon">${icon('scale', 13)}</div><div><small>Volume</small><strong>${fmtKg(t.volume)}</strong></div></div>`);
  }
  let actions = '';
  if (activeSess) {
    const t = sessionTotals(activeSess);
    actions = `<div class="card stack"><div class="info-box">${icon('play', 17)}<span>Allenamento in corso dalle ${esc(isoLocalTime(activeSess.startDate))}. Serie completate: ${t.completedSets} su ${t.totalSets}.</span></div><button type="button" class="btn primary block" data-act="openActive" data-id="${esc(activeSess.id)}">${icon('play', 16)} Riprendi allenamento</button></div>`;
  } else if (event.kindRaw === 'scheduled') {
    let warn = '';
    if (!plan) warn = `<div class="info-box amber">${icon('alert', 17)}<span>La scheda collegata non è più disponibile. Modifica l'evento per scegliere una nuova scheda.</span></div>`;
    else if (!(plan.exercises || []).length) warn = `<div class="info-box amber">${icon('alert', 17)}<span>La scheda non contiene esercizi. Aggiungine almeno uno dalla sezione Schede per poter avviare l'allenamento.</span></div>`;
    actions = `<div class="card stack">${warn}
      ${canStart ? `<button type="button" class="btn primary block" data-act="startEvent" data-id="${esc(event.id)}">${icon('play', 16)} Avvia allenamento</button>` : ''}
      <div class="row wrap"><button type="button" class="btn soft-blue" data-act="editEvent" data-id="${esc(event.id)}">${icon('edit', 15)} Modifica / Sposta</button><button type="button" class="btn soft-amber" data-act="skipEvent" data-id="${esc(event.id)}">${icon('skip', 15)} Salta</button><button type="button" class="btn soft" data-act="completeEvent" data-id="${esc(event.id)}">${icon('check', 15)} Segna come completato</button></div>
      <button type="button" class="btn danger block" data-act="deleteEvent" data-id="${esc(event.id)}">${icon('trash', 15)} Elimina evento</button>
    </div>`;
  } else if (event.kindRaw === 'skipped') {
    actions = `<div class="card stack"><div class="info-box amber">${icon('skip', 17)}<span>Questo allenamento è stato contrassegnato come saltato. Puoi ripristinarlo come programmato oppure segnarlo come completato.</span></div>
      <button type="button" class="btn primary block" data-act="restoreEvent" data-id="${esc(event.id)}">${icon('rotate', 16)} Ripristina come programmato</button>
      <button type="button" class="btn soft block" data-act="completeSkipped" data-id="${esc(event.id)}">${icon('check', 15)} Segna come completato</button>
      <button type="button" class="btn danger block" data-act="deleteEvent" data-id="${esc(event.id)}">${icon('trash', 15)} Elimina evento</button></div>`;
  } else if (event.kindRaw === 'completed') {
    if (completedSess) {
      actions = `<div class="card stack"><div class="info-box">${icon('check', 17)}<span>Allenamento completato con dettagli registrati.</span></div><button type="button" class="btn primary block" data-act="openSession" data-id="${esc(completedSess.id)}">${icon('eye', 16)} Apri sessione</button></div>`;
    } else {
      actions = `<div class="card stack"><div class="info-box">${icon('check', 17)}<span>Questo allenamento è stato segnato come completato senza serie registrate. Puoi registrare i dettagli in seguito.</span></div>
        ${canStart ? `<button type="button" class="btn primary block" data-act="startEvent" data-id="${esc(event.id)}">${icon('edit', 16)} Registra esecuzione</button>` : `<div class="info-box amber">${icon('alert', 17)}<span>La scheda collegata non è più disponibile o è vuota: non è possibile registrare i dettagli dell'esecuzione.</span></div>`}
        <button type="button" class="btn soft-blue block" data-act="reopenEvent" data-id="${esc(event.id)}">${icon('rotate', 15)} Riapri come programmato</button>
        <button type="button" class="btn danger block" data-act="deleteEvent" data-id="${esc(event.id)}">${icon('trash', 15)} Elimina evento</button></div>`;
    }
  } else {
    actions = `<div class="card stack"><div class="info-box" style="background:var(--purple-soft)">${icon('moon', 17)}<span>Questo giorno è segnato come riposo. Per programmare un allenamento, rimuovi il riposo e aggiungi un evento dal calendario.</span></div><button type="button" class="btn soft-purple block" data-act="removeRestFromEvent" data-date="${esc(event.date)}">${icon('moon', 15)} Rimuovi giorno di riposo</button></div>`;
  }
  return `${backRowHTML()}${hero}<div class="grid two"><div class="card stack"><h3 style="font-size:15px;font-weight:800">Dettagli</h3><div class="kv">${rows.join('')}</div>${event.notes ? `<hr class="divider"><div><small class="muted">Note</small><p class="small notes-text" style="margin-top:4px">${esc(event.notes)}</p></div>` : ''}</div>${actions}</div>`;
}

// MARK: Sessione attiva e storico

function renderActive(sessionId) {
  const session = findSession(sessionId);
  if (!session) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Sessione non trovata', 'L\'allenamento potrebbe essere stato annullato o eliminato.')}</div>`;
  if (session.completedAt) return renderSessionDetailContent(session);
  const totals = sessionTotals(session);
  const exercises = [...(session.exercises || [])].sort((a, b) => a.orderIndex - b.orderIndex);
  const doneEx = exercises.filter(e => e.isCompleted).length;
  const progress = totals.totalSets > 0 ? Math.round((totals.completedSets / totals.totalSets) * 100) : 0;
  const exerciseHtml = exercises.map((ex, idx) => {
    const sets = [...(ex.sets || [])].sort((a, b) => a.setNumber - b.setNumber);
    const exTotals = { volume: sets.filter(s => s.isCompleted).reduce((a, s) => a + (s.reps || 0) * (s.weight || 0), 0) };
    const target = `Obiettivo: ${ex.targetSets} × ${ex.targetReps} · ${ex.targetWeight > 0 ? fmtKg(ex.targetWeight) : 'corpo libero'} · recupero ${fmtRest(ex.restSeconds)}`;
    const rows = sets.map(set => `<div class="set-row${set.isCompleted ? '' : ' undone'}">
      <span class="set-num">${set.setNumber}</span>
      <input class="input" inputmode="numeric" data-change="setField" data-set-id="${esc(set.id)}" data-field="reps" value="${esc(inputNumValue(set.reps))}" aria-label="Ripetizioni serie ${set.setNumber}">
      <input class="input" inputmode="decimal" data-change="setField" data-set-id="${esc(set.id)}" data-field="weight" value="${esc(inputNumValue(set.weight))}" aria-label="Peso in kg serie ${set.setNumber}">
      <button type="button" class="set-check ${set.isCompleted ? 'done' : ''}" data-act="toggleSet" data-set-id="${esc(set.id)}" aria-label="${set.isCompleted ? 'Segna serie come non completata' : 'Segna serie come completata'}" title="${set.isCompleted ? 'Completata' : 'Da completare'}">${icon('check', 17)}</button>
      <button type="button" class="icon-btn-plain" data-act="deleteSet" data-set-id="${esc(set.id)}"${sets.length <= 1 ? ' disabled' : ''} aria-label="Elimina serie" title="Elimina serie">${icon('trash', 14)}</button>
    </div>`).join('');
    return `<div class="card exercise-card">
      <div class="exercise-head">
        <div class="exercise-num">${idx + 1}</div>
        <div class="grow"><h4>${esc(ex.name)}</h4><div class="row-sub">${esc(target)}</div>${ex.exerciseDescription ? `<div class="exercise-desc">${esc(ex.exerciseDescription)}</div>` : ''}</div>
        <button type="button" class="set-check ${ex.isCompleted ? 'done' : ''}" data-act="toggleExercise" data-id="${esc(ex.id)}" title="Segna esercizio completato" aria-label="${ex.isCompleted ? 'Segna esercizio come non completato' : 'Segna esercizio come completato'}">${icon('check', 17)}</button>
      </div>
      <div class="set-grid">
        <div class="set-row header"><span>Serie</span><span style="text-align:center">Rip.</span><span style="text-align:center">Peso (kg)</span><span></span><span></span></div>
        ${rows}
      </div>
      <div class="exercise-foot"><button type="button" class="link-btn" data-act="addSet" data-exercise-id="${esc(ex.id)}">${icon('plus', 14)} Aggiungi serie</button><span class="small muted mono">Volume ${fmtKg(exTotals.volume)}</span></div>
      <div class="field" style="margin-top:10px"><textarea class="input" data-change="exerciseNotes" data-exercise-id="${esc(ex.id)}" rows="1" placeholder="Note esercizio (facoltative)" style="min-height:40px;padding:8px 10px;font-size:13px">${esc(ex.notes || '')}</textarea></div>
    </div>`;
  }).join('');
  return `${backRowHTML('Indietro (resta in corso)')}
  <section class="card hero-card" style="margin-bottom:14px"><div class="hero">
    <div class="hero-top"><div><div class="eyebrow">Allenamento in corso</div><h2>${esc(session.planNameSnapshot || 'Allenamento')}</h2><div class="hero-sub">${icon('clock', 14)} <span class="js-elapsed" data-start="${esc(session.startDate)}">${fmtClock((Date.now() - new Date(session.startDate).getTime()) / 1000)}</span> trascorsi · ${doneEx}/${exercises.length} esercizi completati</div></div><span class="badge">${icon('play', 12)} In corso</span></div>
    <div class="summary-bar"><div><strong>${totals.completedSets}/${totals.totalSets}</strong><span>Serie completate</span></div><div><strong>${fmtKg(totals.volume)}</strong><span>Volume</span></div><div><strong>${esc(String(exercises.length))}</strong><span>Esercizi</span></div></div>
    <div class="progress" style="margin-top:13px;background:rgba(255,255,255,.2)"><i style="width:${progress}%;background:#fff"></i></div>
  </div></section>
  <div class="stack">${exerciseHtml || `<div class="card">${emptyHTML('info', 'Nessun esercizio', 'Questa sessione non contiene esercizi. Puoi aggiungere note e terminarla per salvarla nello storico.')}</div>`}</div>
  <div class="card" style="margin-top:14px"><div class="field"><label for="session-notes">Note allenamento (facoltative)</label><textarea class="input" id="session-notes" data-change="sessionNotes" rows="3" placeholder="Scrivi qui le tue note…">${esc(session.notes || '')}</textarea><span class="hint">Verranno salvate con la sessione al termine dell'allenamento.</span></div></div>
  <div class="row wrap" style="justify-content:flex-end;margin-top:16px">
    <button type="button" class="btn danger" data-act="cancelWorkout">${icon('x', 16)} Annulla allenamento</button>
    <button type="button" class="btn primary" data-act="finishWorkout">${icon('check', 16)} Termina allenamento</button>
  </div>`;
}

function renderSessionDetailContent(session, embedded = false) {
  const totals = sessionTotals(session);
  const exercises = [...(session.exercises || [])].sort((a, b) => a.orderIndex - b.orderIndex);
  const cards = exercises.map((ex, idx) => {
    const sets = [...(ex.sets || [])].sort((a, b) => a.setNumber - b.setNumber);
    const exVol = sets.filter(s => s.isCompleted).reduce((a, s) => a + (s.reps || 0) * (s.weight || 0), 0);
    return `<div class="card exercise-card">
      <div class="exercise-head"><div class="exercise-num">${idx + 1}</div><div class="grow"><h4>${esc(ex.name)}</h4><div class="chips" style="margin-top:6px">${chipHTML(ex.muscleGroupRaw, muscleTone(ex.muscleGroupRaw), muscleIcon(ex.muscleGroupRaw))}${ex.isCompleted ? chipHTML('Completato', '', 'check') : ''}</div>${ex.exerciseDescription ? `<div class="exercise-desc">${esc(ex.exerciseDescription)}</div>` : ''}</div></div>
      ${sets.length ? `<div class="set-grid" style="margin-top:10px">
        <div class="set-row header" style="grid-template-columns:30px minmax(0,1fr) minmax(0,1fr) minmax(0,1.15fr) 28px"><span>Serie</span><span style="text-align:center">Rip.</span><span style="text-align:center">Peso</span><span style="text-align:center">Volume</span><span></span></div>
        ${sets.map(s => `<div class="set-row${s.isCompleted ? '' : ' undone'}" style="grid-template-columns:30px minmax(0,1fr) minmax(0,1fr) minmax(0,1.15fr) 28px"><span class="set-num">${s.setNumber}</span><span class="mono center">${Math.max(0, s.reps || 0)}</span><span class="mono center">${fmtKg(Math.max(0, s.weight || 0))}</span><span class="mono center">${s.isCompleted ? fmtKg(setVolume(s)) : '—'}</span><span style="color:${s.isCompleted ? 'var(--brand)' : 'var(--faint)'};display:grid;place-items:center">${icon(s.isCompleted ? 'check' : 'x', 15)}</span></div>`).join('')}
      </div>` : `<p class="hint" style="margin-top:9px">Nessuna serie registrata per questo esercizio.</p>`}
      ${ex.notes ? `<div class="small muted" style="margin-top:8px;display:flex;gap:6px;align-items:flex-start">${icon('note', 14)}<span class="notes-text">${esc(ex.notes)}</span></div>` : ''}
      <div class="exercise-foot"><span class="small muted">Serie completate: ${sets.filter(s => s.isCompleted).length} su ${sets.length}</span><span class="small muted mono">Volume ${fmtKg(exVol)}</span></div>
    </div>`;
  }).join('');
  const content = `<section class="card hero-card" style="margin-bottom:14px"><div class="hero">
      <div class="hero-top"><div class="row top" style="gap:11px"><div class="icon-tile" style="background:rgba(255,255,255,.16)">${icon('check', 22)}</div><div><div class="eyebrow">Sessione completata</div><h2>${esc(session.planNameSnapshot || 'Allenamento')}</h2><div class="hero-sub">${esc(dateTimeISO(session.startDate))}${session.completedAt ? ` · fine ${esc(isoLocalTime(session.completedAt))}` : ''}</div></div></div></div>
      <div class="summary-bar"><div><strong>${fmtDuration(sessionDuration(session))}</strong><span>Durata</span></div><div><strong>${totals.completedSets}/${totals.totalSets}</strong><span>Serie</span></div><div><strong>${fmtKg(totals.volume)}</strong><span>Volume</span></div></div>
    </div></section>
    ${session.notes ? `<div class="card" style="margin-bottom:14px"><h3 style="font-size:15px;font-weight:800;margin-bottom:5px">Note dell'allenamento</h3><p class="small muted notes-text">${esc(session.notes)}</p></div>` : ''}
    ${cards ? `<div class="stack">${cards}</div>` : `<div class="card">${emptyHTML('list', 'Nessun esercizio registrato', 'Questa sessione è stata salvata senza esercizi o serie.')}</div>`}`;
  return embedded ? content : `${backRowHTML()}${content}`;
}
function renderSessionDetail(sessionId) {
  const session = findSession(sessionId);
  if (!session) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Sessione non trovata', 'La sessione potrebbe essere stata eliminata.')}</div>`;
  return renderSessionDetailContent(session);
}

function renderWorkoutHistory() {
  const sessions = [...(D()?.workoutSessions || [])].sort((a, b) => String(b.startDate).localeCompare(String(a.startDate)));
  const active = sessions.find(s => !s.completedAt);
  const completed = sessions.filter(s => s.completedAt);
  let html = '';
  if (active) {
    html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Allenamento in corso</h2><p>Riprendi la sessione già avviata.</p></div></div><div class="list-item clickable" data-act="openActive" data-id="${esc(active.id)}"><div class="thumb">${icon('play', 19)}</div><div class="grow"><div class="row-title">${esc(active.planNameSnapshot || 'Allenamento')}</div><div class="row-sub">Iniziato ${esc(dateTimeISO(active.startDate))}</div></div>${icon('chevron-right', 16, 'chev')}</div></div>`;
  }
  if (!completed.length) {
    html += `<div class="card">${emptyHTML('history', 'Nessun allenamento nello storico', 'Avvia un allenamento dal calendario: al termine troverai qui serie, carichi, volume e durata della sessione.', `<button type="button" class="btn primary" data-act="gotoTrainingCalendar">${icon('calendar', 16)} Apri calendario</button>`)}</div>`;
    return html;
  }
  const totalDuration = completed.reduce((a, s) => a + sessionDuration(s), 0);
  const totalVolume = completed.reduce((a, s) => a + sessionTotals(s).volume, 0);
  html += `<div class="card" style="margin-bottom:14px"><div class="macro-strip" style="background:transparent;padding:0;grid-template-columns:repeat(3,1fr)"><div class="macro-cell"><strong>${completed.length}</strong><small>Sessioni</small></div><div class="macro-cell"><strong>${fmtDuration(totalDuration)}</strong><small>Durata totale</small></div><div class="macro-cell"><strong>${totalVolume > 0 ? fmtKg(totalVolume) : '—'}</strong><small>Volume totale</small></div></div></div>`;
  html += `<div class="list">${completed.map(s => {
    const t = sessionTotals(s);
    return `<div class="card tight clickable" data-act="openSession" data-id="${esc(s.id)}">
      <div class="row top"><div class="icon-tile sm">${icon('check', 17)}</div><div class="grow"><div class="row-title">${esc(s.planNameSnapshot || 'Allenamento')}</div><div class="row-sub">${esc(dateTimeISO(s.startDate))}</div>
        <div class="chips" style="margin-top:7px">${chipHTML(fmtDuration(sessionDuration(s)), '', 'clock')}${chipHTML(`${t.completedSets} serie`, 'purple', 'repeat')}${t.volume > 0 ? chipHTML(fmtKg(t.volume), 'amber', 'scale') : ''}</div></div>${icon('chevron-right', 16, 'chev')}</div>
    </div>`;
  }).join('')}</div>`;
  return html;
}
