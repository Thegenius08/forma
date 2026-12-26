/* FormaWeb — viste Alimentazione, Progressi, Impostazioni, Export */

const EXPORT_FORMATS = [
  { id: 'pdf', title: 'PDF', icon: 'file', subtitle: 'Report impaginato con riepiloghi, tabelle e grafici' },
  { id: 'csv', title: 'CSV', icon: 'table', subtitle: 'Tabelle leggibili con Excel, Numbers e altri fogli di calcolo' },
  { id: 'json', title: 'JSON', icon: 'braces', subtitle: 'Copia completa dei dati, reimportabile nell\'app' },
];
const EXPORT_CONTENTS = [
  { id: 'complete', title: 'Report completo', icon: 'file', summary: 'Tutte le sezioni: schede, storico, Apple Watch, alimentazione e statistiche.' },
  { id: 'workoutPlans', title: 'Schede di allenamento', icon: 'dumbbell', summary: 'Schede con esercizi, serie, ripetizioni, carichi, recuperi e note.' },
  { id: 'workoutHistory', title: 'Storico allenamenti', icon: 'history', summary: 'Sessioni completate con serie eseguite, carichi, volume, durata e note.' },
  { id: 'healthWorkouts', title: 'Dati Apple Watch', icon: 'watch', summary: 'Allenamenti importati da Apple Salute con origine e parametri registrati.' },
  { id: 'nutritionPlans', title: 'Piani alimentari', icon: 'utensils', summary: 'Piani alimentari con pasti, alimenti e valori nutrizionali inseriti.' },
  { id: 'nutritionHistory', title: 'Storico alimentazione', icon: 'list', summary: 'Pasti realmente consumati e giornate registrate.' },
  { id: 'statistics', title: 'Statistiche', icon: 'chart', summary: 'Statistiche complessive di allenamento, esercizi e alimentazione.' },
];

// MARK: Alimentazione — elenco e dettaglio piani

function renderNutrition() {
  const tabs = [{ id: 'plans', label: 'Piani' }, { id: 'calendar', label: 'Calendario' }];
  const sub = `<div class="subnav"><div class="segmented">${tabs.map(t => `<button type="button" class="${state.ui.nutritionTab === t.id ? 'active' : ''}" data-act="setNutritionTab" data-tab="${t.id}">${t.label}</button>`).join('')}</div>
    <div class="row">${state.ui.nutritionTab === 'calendar' ? `<button type="button" class="btn ghost sm" data-act="nutCalToday">${icon('calendar', 15)} Oggi</button>` : `<button type="button" class="btn coral sm" data-act="newNutritionPlan">${icon('plus', 15)} Nuovo piano</button>`}</div></div>`;
  return sub + (state.ui.nutritionTab === 'calendar' ? renderNutritionCalendar() : renderNutritionPlansList());
}

function planDailyTotals(plan) {
  return foodTotals((plan.meals || []).flatMap(m => m.items || []));
}
function templateFoodRowHTML(item) {
  return `<div class="food-row"><div class="grow"><div class="food-name">${esc(item.name)}</div><div class="food-macros">${esc(fmtQty(item.quantity, item.unit))} · P ${fmtG(item.protein)} · C ${fmtG(item.carbs)} · G ${fmtG(item.fat)}</div>${item.notes ? `<div class="food-note">${esc(item.notes)}</div>` : ''}</div><span class="food-kcal">${fmtKcal(item.calories)}</span></div>`;
}
function templateMealCardHTML(meal) {
  const totals = mealTotals(meal);
  const items = [...(meal.items || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
  return `<div class="card meal-card">
    <div class="meal-head"><div><h4>${esc(meal.name)}</h4>${meal.notes ? `<div class="meal-macros notes-text">${esc(meal.notes)}</div>` : ''}</div><strong class="mono" style="color:var(--coral-strong);white-space:nowrap">${fmtKcal(totals.calories)}</strong></div>
    <div class="meal-macros">${items.length} ${items.length === 1 ? 'alimento' : 'alimenti'} · P ${fmtG(totals.protein)} · C ${fmtG(totals.carbs)} · G ${fmtG(totals.fat)}</div>
    <div class="stack sm" style="margin-top:10px">${items.length ? items.map(templateFoodRowHTML).join('') : `<p class="hint">Nessun alimento inserito in questo pasto.</p>`}</div>
  </div>`;
}

function renderNutritionPlansList() {
  const plans = [...(D()?.nutritionPlans || [])].sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
  if (!plans.length) {
    return `<div class="card">${emptyHTML('utensils', 'Nessun piano alimentare', 'Crea i tuoi piani personalizzati con pasti e alimenti. I valori nutrizionali sono quelli che inserisci manualmente: Forma non utilizza banche dati esterne e non inventa valori.', `<button type="button" class="btn coral" data-act="newNutritionPlan">${icon('plus', 16)} Nuovo piano</button>`)}</div>`;
  }
  return `<div class="grid auto">${plans.map(plan => {
    const meals = plan.meals || [];
    const totals = planDailyTotals(plan);
    const foodCount = meals.reduce((a, m) => a + (m.items || []).length, 0);
    return `<article class="card plan-card clickable" data-act="openNutritionPlan" data-id="${esc(plan.id)}">
      <div class="plan-head"><div class="icon-tile coral">${icon('utensils', 21)}</div><div class="grow"><h3>${esc(plan.name)}</h3>${plan.planDescription ? `<p>${esc(plan.planDescription)}</p>` : ''}</div>
        <div class="row" style="gap:2px;flex:0 0 auto"><button type="button" class="icon-btn-plain" data-act="editNutritionPlan" data-id="${esc(plan.id)}" title="Modifica piano" aria-label="Modifica piano">${icon('edit', 16)}</button><button type="button" class="icon-btn-plain" data-act="dupNutritionPlan" data-id="${esc(plan.id)}" title="Duplica piano" aria-label="Duplica piano">${icon('copy', 16)}</button><button type="button" class="icon-btn-plain" data-act="delNutritionPlan" data-id="${esc(plan.id)}" title="Elimina piano" aria-label="Elimina piano">${icon('trash', 16)}</button></div>
      </div>
      ${meals.length ? macroStripHTML(totals) : `<div class="small muted">Nessun pasto inserito</div>`}
      <div class="plan-meta"><span>${icon('utensils', 13)} ${meals.length} ${meals.length === 1 ? 'pasto' : 'pasti'}</span><span>${icon('list', 13)} ${foodCount} ${foodCount === 1 ? 'alimento' : 'alimenti'}</span><span style="margin-left:auto">${esc(dateShortYMD(isoLocalDate(plan.updatedAt)))}</span></div>
    </article>`;
  }).join('')}</div>`;
}

function renderNutritionPlanDetail(planId) {
  const plan = findNutritionPlan(planId);
  if (!plan) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Piano non trovato', 'Il piano alimentare potrebbe essere stato eliminato.')}</div>`;
  const meals = [...(plan.meals || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
  const totals = planDailyTotals(plan);
  const foodCount = meals.reduce((a, m) => a + (m.items || []).length, 0);
  return `${backRowHTML()}
  <section class="card hero-card coral" style="background:var(--coral-grad);margin-bottom:14px"><div class="hero">
    <div class="hero-top"><div class="row top" style="gap:11px"><div class="icon-tile" style="background:rgba(255,255,255,.16)">${icon('utensils', 22)}</div><div><h2>${esc(plan.name)}</h2>${plan.planDescription ? `<div class="hero-sub">${esc(plan.planDescription)}</div>` : ''}</div></div></div>
    <div class="hero-stats" style="margin-top:13px"><div class="hero-stat"><strong>${meals.length}</strong><span>Pasti</span></div><div class="hero-stat"><strong>${foodCount}</strong><span>Alimenti</span></div><div class="hero-stat"><strong>${fmtKcal(totals.calories)}</strong><span>Calorie del piano</span></div></div>
  </div></section>
  <div class="row wrap" style="margin-bottom:14px">
    <button type="button" class="btn coral" data-act="assignPlan" data-plan-id="${esc(plan.id)}"${meals.length ? '' : ' disabled'}>${icon('calendar', 16)} Assegna a un giorno</button>
    <button type="button" class="btn soft-coral" data-act="editNutritionPlan" data-id="${esc(plan.id)}">${icon('edit', 15)} Modifica</button>
    <button type="button" class="btn ghost" data-act="dupNutritionPlan" data-id="${esc(plan.id)}">${icon('copy', 15)} Duplica</button>
    <button type="button" class="btn danger" data-act="delNutritionPlan" data-id="${esc(plan.id)}">${icon('trash', 15)} Elimina</button>
  </div>
  ${!meals.length ? `<div class="warn-strip" style="margin-bottom:14px">${icon('alert', 16)}<span>Aggiungi almeno un pasto per assegnare il piano a un giorno.</span></div>` : ''}
  ${plan.notes ? `<div class="card" style="margin-bottom:14px"><h3 style="font-size:15px;font-weight:800;margin-bottom:6px">Note personali</h3><p class="small muted notes-text">${esc(plan.notes)}</p></div>` : ''}
  <div class="card stack" style="margin-bottom:14px">
    <div><h3 style="font-size:16px;font-weight:800">Totali giornalieri del piano</h3><p class="small muted" style="margin-top:2px">Somma dei valori nutrizionali inseriti per tutti i pasti.</p></div>
    ${macroStripHTML(totals)}
    <div class="info-box coral">${icon('info', 17)}<span>I valori sono calcolati esclusivamente sui dati inseriti manualmente. Questo piano è un promemoria personale e non costituisce una prescrizione medica o nutrizionale.</span></div>
  </div>
  <div class="section-title"><div><h2>Pasti</h2><p>${meals.length ? 'Organizzati nell\'ordine della giornata.' : 'Il piano non contiene ancora pasti.'}</p></div></div>
  ${meals.length ? `<div class="stack">${meals.map(templateMealCardHTML).join('')}</div>` : `<div class="card">${emptyHTML('utensils', 'Nessun pasto', 'Aggiungi colazione, spuntino, pranzo, merenda, cena o qualsiasi altro pasto tu voglia.', `<button type="button" class="btn coral" data-act="editNutritionPlan" data-id="${esc(plan.id)}">${icon('edit', 16)} Aggiungi pasti</button>`, true)}</div>`}`;
}

function renderNutritionPlanEditor() {
  const d = state.ui.nutritionDraft;
  if (!d) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Bozza non disponibile', 'Torna ai piani e riprova.')}</div>`;
  const title = state.ui.detail?.planId ? 'Modifica piano' : 'Nuovo piano';
  const meals = d.meals || [];
  const totals = draftTotals(meals.flatMap(m => m.items || []));
  const mealsHtml = meals.length ? meals.map((meal, i) => {
    const t = draftTotals(meal.items || []);
    return `<div class="edit-row">
      <div class="order-btns"><button type="button" data-act="nutritionMealMove" data-index="${i}" data-dir="-1"${i === 0 ? ' disabled' : ''} aria-label="Sposta su">${icon('chevron-up', 13)}</button><button type="button" data-act="nutritionMealMove" data-index="${i}" data-dir="1"${i === meals.length - 1 ? ' disabled' : ''} aria-label="Sposta giù">${icon('chevron-down', 13)}</button></div>
      <div class="grow"><div class="row-title">${esc(meal.name || 'Pasto senza nome')} <span class="mono" style="color:var(--coral-strong);font-size:12.5px;margin-left:5px">${fmtKcal(t.calories)}</span></div><div class="row-sub">${(meal.items || []).length} ${(meal.items || []).length === 1 ? 'alimento' : 'alimenti'} · P ${fmtG(t.protein)} · C ${fmtG(t.carbs)} · G ${fmtG(t.fat)}</div></div>
      <div class="row-actions"><button type="button" class="icon-btn-plain" data-act="nutritionMealEdit" data-index="${i}" aria-label="Modifica pasto">${icon('edit', 16)}</button><button type="button" class="icon-btn-plain" data-act="nutritionMealDelete" data-index="${i}" aria-label="Elimina pasto">${icon('trash', 16)}</button></div>
    </div>`;
  }).join('') : `<p class="hint">Nessun pasto inserito. Aggiungi colazione, spuntino, pranzo, merenda, cena o un pasto personalizzato.</p>`;
  return `${backRowHTML('Annulla')}
  <form data-form="nutritionPlanEditor" novalidate class="stack">
    <div class="page-head"><div><h1>${title}</h1><p class="lead">Organizza i pasti della giornata e inserisci gli alimenti con i valori nutrizionali che utilizzi.</p></div></div>
    <div class="card builder-section">
      <h3>Dettagli</h3>
      <div class="form-grid">
        <div class="field span-2"><label for="np-name">Nome piano</label><input class="input" id="np-name" data-draft="nutrition" data-field="name" value="${esc(d.name)}" placeholder="Es. Giornata tipo — mantenimento" autocomplete="off"></div>
        <div class="field span-2"><label for="np-desc">Descrizione (facoltativa)</label><textarea class="input" id="np-desc" data-draft="nutrition" data-field="planDescription" rows="2">${esc(d.planDescription)}</textarea></div>
        <div class="field span-2"><label for="np-notes">Note personali (facoltative)</label><textarea class="input" id="np-notes" data-draft="nutrition" data-field="notes" rows="2">${esc(d.notes)}</textarea></div>
      </div>
    </div>
    <div class="card builder-section">
      <h3>Pasti della giornata <span class="muted" style="font-weight:600">· ${meals.length} · ${fmtKcal(totals.calories)}</span></h3>
      <p class="hint" style="margin:3px 0 0">Usa le frecce per riordinare i pasti. Tocca Modifica per cambiare nome, alimenti e quantità.</p>
      <div class="stack sm" style="margin-top:12px">${mealsHtml}</div>
      <button type="button" class="btn soft-coral" style="margin-top:12px" data-act="nutritionMealAdd">${icon('plus', 16)} Aggiungi pasto</button>
      ${meals.length ? `<div class="macro-strip" style="margin-top:12px">${[['Calorie', totals.calories, 0, 'kcal', 'var(--amber)'], ['Proteine', totals.protein, 1, 'g', 'var(--brand-strong)'], ['Carboidrati', totals.carbs, 1, 'g', 'var(--blue)'], ['Grassi', totals.fat, 1, 'g', 'var(--coral)']].map(([label, val, digits, unit, color]) => `<div class="macro-cell" style="color:${color}"><strong>${fmtNum(val, digits)}</strong><small>${label} ${unit}</small></div>`).join('')}</div>` : ''}
    </div>
    <div class="row" style="justify-content:flex-end;gap:8px;flex-wrap:wrap"><button type="button" class="btn ghost" data-act="back">Annulla</button><button type="submit" class="btn coral">${icon('save', 16)} Salva piano</button></div>
  </form>`;
}

// MARK: Calendario alimentazione e giornata

function nutDotsForDay(dateStr) {
  const day = findDay(dateStr);
  if (!day) return '';
  let out = '';
  if (day.planID || (day.plannedMeals || []).length) out += '<i class="coral"></i>';
  if (hasConsumedFood(day)) out += '<i class="green"></i>';
  return out;
}

function renderNutritionCalendar() {
  const sel = state.ui.nutritionCalDate || todayStr();
  const card = `<div class="card cal-card">
    <div class="cal-nav"><button type="button" class="btn ghost icon sm" data-act="nutCalPrev" aria-label="Mese precedente">${icon('chevron-left', 16)}</button><div style="text-align:center"><h3>${esc(monthYearYMD(sel))}</h3></div><button type="button" class="btn ghost icon sm" data-act="nutCalNext" aria-label="Mese successivo">${icon('chevron-right', 16)}</button></div>
    ${monthGridHTML(sel, nutDotsForDay, 'selectNutritionDate')}
  </div>`;
  const legend = `<div class="legend" style="margin:11px 2px 14px"><span><i class="dot coral"></i> Piano o pasti previsti</span><span><i class="dot green"></i> Pasti consumati registrati</span></div>`;
  const day = findDay(sel);
  const isToday = sel === todayStr();
  let body = '';
  if (day) {
    const totals = dayTotals(day);
    const planTitle = day.planNameSnapshot || ((day.plannedMeals || []).length ? 'Pasti previsti manualmente' : 'Nessun piano assegnato');
    body = `<div class="row top" style="gap:10px"><div class="icon-tile coral sm">${icon('utensils', 17)}</div><div class="grow"><div class="row-title">${esc(planTitle)}</div><div class="row-sub">${(day.plannedMeals || []).length} pasti previsti · ${(day.consumedMeals || []).filter(m => (m.items || []).length).length} pasti consumati registrati</div></div></div>
      ${hasConsumedFood(day) ? `<div><div class="eyebrow" style="margin-bottom:6px">Consumato</div>${macroStripHTML(totals.consumed)}</div>` : `<p class="small muted">Nessun pasto consumato registrato per questo giorno.</p>`}
      ${(day.plannedMeals || []).length ? `<div class="day-split"><div><small>Previsto</small><strong>${fmtKcal(totals.planned.calories)}</strong></div><div class="arrow">${icon('arrow-right', 18)}</div><div style="text-align:right"><small>Consumato</small><strong style="color:var(--coral-strong)">${fmtKcal(totals.consumed.calories)}</strong></div></div>` : ''}`;
  } else {
    body = `<div class="row top" style="gap:10px"><div class="icon-tile coral sm">${icon('utensils', 17)}</div><div class="grow"><div class="row-title">Nessun piano assegnato</div><div class="row-sub">Assegna un piano alimentare a questo giorno oppure registra direttamente i pasti realmente consumati.</div></div></div>`;
  }
  const cardDay = `<div class="card stack"><div class="row" style="gap:8px"><h2 style="font-size:19px;font-weight:800">${esc(weekdayDateYMD(sel))}</h2>${isToday ? badgeHTML('Oggi', 'coral') : ''}</div><div class="small muted" style="margin-top:-8px">${parseYMD(sel).getFullYear()}</div>${body}<button type="button" class="btn coral block" data-act="openDay" data-date="${sel}">${icon('edit', 16)} ${day ? 'Gestisci giornata' : 'Apri giornata'}</button></div>`;
  return `${card}${legend}${cardDay}`;
}

function dayFoodRowHTML(item) {
  return `<div class="food-row"><div class="grow"><div class="food-name">${esc(item.name)}</div><div class="food-macros">${esc(fmtQty(item.quantity, item.unit))} · P ${fmtG(item.protein)} · C ${fmtG(item.carbs)} · G ${fmtG(item.fat)}</div>${item.notes ? `<div class="food-note">${esc(item.notes)}</div>` : ''}</div><span class="food-kcal">${fmtKcal(item.calories)}</span></div>`;
}

function plannedMealCardHTML(day, meal) {
  const totals = mealTotals(meal);
  const consumed = isPlannedConsumed(day, meal);
  const items = [...(meal.items || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
  return `<div class="card meal-card">
    <div class="meal-head"><div class="grow"><h4>${esc(meal.name)}</h4><div class="meal-macros">${items.length} ${items.length === 1 ? 'alimento' : 'alimenti'} · P ${fmtG(totals.protein)} · C ${fmtG(totals.carbs)} · G ${fmtG(totals.fat)}</div></div><div style="text-align:right;flex:0 0 auto"><div class="mono" style="font-weight:800;color:var(--coral-strong)">${fmtKcal(totals.calories)}</div><div style="margin-top:4px">${badgeHTML(consumed ? 'Consumato' : 'Previsto', consumed ? '' : 'blue', consumed ? 'check' : 'calendar')}</div></div></div>
    ${meal.notes ? `<div class="small muted notes-text" style="margin-top:8px">${esc(meal.notes)}</div>` : ''}
    <div class="stack sm" style="margin-top:10px">${items.length ? items.map(dayFoodRowHTML).join('') : `<p class="hint">Nessun alimento previsto in questo pasto.</p>`}</div>
    <hr class="divider">
    <div class="meal-actions">
      ${consumed ? `<button type="button" class="btn sm soft-amber" data-act="undoConsumed" data-id="${esc(meal.id)}">${icon('rotate', 14)} Segna non consumato</button>` : `<button type="button" class="btn sm primary" data-act="consumeMeal" data-id="${esc(meal.id)}">${icon('check', 14)} Segna consumato</button>`}
      <div class="row" style="gap:3px"><button type="button" class="icon-btn-plain" data-act="editPlannedMeal" data-id="${esc(meal.id)}" title="Modifica pasto previsto" aria-label="Modifica pasto previsto">${icon('edit', 16)}</button><button type="button" class="icon-btn-plain" data-act="deletePlannedMeal" data-id="${esc(meal.id)}" title="Elimina pasto previsto" aria-label="Elimina pasto previsto">${icon('trash', 16)}</button></div>
    </div>
  </div>`;
}

function consumedMealCardHTML(day, meal) {
  const totals = mealTotals(meal);
  const plannedIds = new Set((day.plannedMeals || []).map(m => m.id));
  const fromPlan = !!meal.plannedMealID && plannedIds.has(meal.plannedMealID);
  const items = [...(meal.items || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
  return `<div class="card meal-card">
    <div class="meal-head"><div class="grow"><h4>${esc(meal.name)}</h4><div class="meal-macros">${items.length} ${items.length === 1 ? 'alimento' : 'alimenti'} · P ${fmtG(totals.protein)} · C ${fmtG(totals.carbs)} · G ${fmtG(totals.fat)}</div></div><div style="text-align:right;flex:0 0 auto"><div class="mono" style="font-weight:800;color:var(--coral-strong)">${fmtKcal(totals.calories)}</div><div style="margin-top:4px">${badgeHTML(fromPlan ? 'Da piano' : 'Extra', fromPlan ? '' : 'purple', fromPlan ? 'check' : 'plus')}</div></div></div>
    ${meal.notes ? `<div class="small muted notes-text" style="margin-top:8px">${esc(meal.notes)}</div>` : ''}
    <div class="stack sm" style="margin-top:10px">${items.length ? items.map(dayFoodRowHTML).join('') : `<p class="hint">Nessun alimento registrato in questo pasto.</p>`}</div>
    <hr class="divider">
    <div class="meal-actions">
      <button type="button" class="btn sm soft-coral" data-act="editConsumedMeal" data-id="${esc(meal.id)}">${icon('edit', 14)} Modifica consumato</button>
      <button type="button" class="icon-btn-plain" data-act="deleteConsumedMeal" data-id="${esc(meal.id)}" title="Elimina pasto consumato" aria-label="Elimina pasto consumato">${icon('trash', 16)}</button>
    </div>
  </div>`;
}

function renderNutritionDay(dayKey) {
  const date = dayKey;
  const day = findDay(dayKey);
  const safeDay = day || { dayKey, date, planID: null, planNameSnapshot: '', plannedMeals: [], consumedMeals: [] };
  const totals = dayTotals(safeDay);
  const planned = [...(safeDay.plannedMeals || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
  const consumed = [...(safeDay.consumedMeals || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
  const planTitle = safeDay.planNameSnapshot || (planned.length ? 'Pasti previsti manualmente' : 'Nessun piano assegnato');
  const st = settings();
  const hasPlan = !!safeDay.planID || planned.length > 0;
  return `${backRowHTML()}
  <div class="page-head"><div><h1>${esc(weekdayDateYMD(date))}</h1><p class="lead">${parseYMD(date).getFullYear()}${date === todayStr() ? ' · Oggi' : ''}</p></div><div class="actions"><button type="button" class="btn primary sm" data-act="openFoodCamera" data-day-key="${esc(dayKey)}" data-date="${esc(date)}">${icon('camera', 15)} Riconosci da foto</button><button type="button" class="btn coral sm" data-act="assignPlanDay" data-date="${esc(date)}"${safeDay.planID ? ` data-plan-id="${esc(safeDay.planID)}"` : ''}>${icon('calendar', 15)} ${safeDay.planID ? 'Cambia piano' : 'Assegna piano'}</button></div></div>
  <div class="card stack" style="margin-bottom:16px">
    <div class="plan-line"><div class="icon-tile coral sm">${icon('utensils', 17)}</div><div class="grow"><small>Piano alimentare</small><strong>${esc(planTitle)}</strong></div></div>
    <div class="day-split"><div><small>Previsto</small><strong>${fmtKcal(totals.planned.calories)}</strong></div><div class="arrow">${icon('arrow-right', 18)}</div><div style="text-align:right"><small>Consumato</small><strong style="color:var(--coral-strong)">${fmtKcal(totals.consumed.calories)}</strong></div></div>
    ${hasAnyGoal(st) ? goalRowsHTML(totals.consumed, st, true) : `<div class="row between wrap"><span class="small muted">Obiettivi giornalieri non impostati.</span><button type="button" class="link-btn" data-act="gotoGoals">Imposta obiettivi ${icon('arrow-right', 14)}</button></div>`}
    ${hasPlan ? `<div class="row between wrap"><button type="button" class="btn sm ghost" data-act="removePlanDay" data-day-key="${esc(dayKey)}">${icon('trash', 14)} Rimuovi piano e pasti previsti</button></div>` : ''}
  </div>
  <div class="section-title"><div><h2>Pasti previsti</h2><p>Copia del piano per questo giorno. Puoi modificarli senza cambiare il piano originale.</p></div><button type="button" class="btn sm soft-coral" data-act="addPlannedMeal" data-day-key="${esc(dayKey)}" data-date="${esc(date)}">${icon('plus', 14)} Aggiungi</button></div>
  ${planned.length ? `<div class="stack" style="margin-bottom:16px">${planned.map(m => plannedMealCardHTML(safeDay, m)).join('')}</div>` : `<div class="card tight"><p class="small muted">Nessun pasto previsto per questo giorno. Assegna un piano o aggiungi un pasto manualmente.</p></div>`}
  <div class="section-title"><div><h2>Pasti consumati</h2><p>Ciò che hai realmente mangiato, separato dai pasti previsti.</p></div><div class="row wrap"><button type="button" class="btn sm soft-coral" data-act="openFoodCamera" data-day-key="${esc(dayKey)}" data-date="${esc(date)}">${icon('camera', 14)} Riconosci da foto</button><button type="button" class="btn sm primary" data-act="addConsumedMeal" data-day-key="${esc(dayKey)}" data-date="${esc(date)}">${icon('plus', 14)} Aggiungi</button></div></div>
  ${consumed.length ? `<div class="stack">${consumed.map(m => consumedMealCardHTML(safeDay, m)).join('')}</div>` : `<div class="card tight"><p class="small muted">Nessun pasto consumato registrato. Segna un pasto previsto come consumato oppure aggiungi ciò che hai mangiato realmente.</p></div>`}`;
}

// MARK: Progressi

function renderProgress() {
  const tabs = [{ id: 'training', label: 'Allenamento' }, { id: 'nutrition', label: 'Alimentazione' }, { id: 'health', label: 'Apple Watch' }];
  const sub = `<div class="subnav"><div class="segmented">${tabs.map(t => `<button type="button" class="${state.ui.progressTab === t.id ? 'active' : ''}" data-act="setProgressTab" data-tab="${t.id}">${t.label}</button>`).join('')}</div></div>`;
  const filter = renderPeriodFilter();
  let content = '';
  if (state.ui.progressTab === 'nutrition') content = renderNutritionProgress();
  else if (state.ui.progressTab === 'health') content = renderHealthProgress();
  else content = renderTrainingProgress();
  return sub + filter + content;
}

function renderPeriodFilter() {
  const f = state.ui.progressFilter;
  const range = resolveRange(f);
  const chips = PERIODS.map(p => `<button type="button" class="filter-chip ${f.period === p.id ? 'active' : ''}" data-act="setPeriod" data-period="${p.id}">${p.label}</button>`).join('');
  let controls = '';
  if (f.period === 'custom') {
    controls = `<div class="filter-controls"><div class="field"><label for="pf-start">Dal</label><input class="input" id="pf-start" type="date" value="${esc(f.customStart)}" data-change="filterStart"></div><div class="field"><label for="pf-end">Al</label><input class="input" id="pf-end" type="date" value="${esc(f.customEnd)}" data-change="filterEnd"></div></div>`;
  } else {
    controls = `<div class="filter-controls"><div class="field"><label for="pf-anchor">Data di riferimento</label><input class="input" id="pf-anchor" type="date" value="${esc(f.anchor)}" data-change="filterAnchor"></div><button type="button" class="btn ghost sm" data-act="filterToday">${icon('calendar', 15)} Oggi</button></div>`;
  }
  return `<div class="card filter-card" style="margin-bottom:14px"><div class="filter-chips">${chips}</div>${controls}<div class="filter-range">${icon('calendar', 14)} ${esc(rangeLabel(range.start, range.end))}</div></div>`;
}

function tileGrid(tiles) { return `<div class="grid tiles tiles-${tiles.length}" style="margin-bottom:14px">${tiles.map(statTileHTML).join('')}</div>`; }

function selectedDetailBox(html) { return `<div class="chart-detail">${html}</div>`; }

function renderTrainingProgress() {
  const range = resolveRange(state.ui.progressFilter);
  const allSessions = D()?.workoutSessions || [];
  const summary = trainingSummary(allSessions, D()?.calendarEvents || [], D()?.healthWorkouts || [], range);
  const histories = exerciseHistories(allSessions);
  const tracked = histories.filter(h => h.points.some(p => p.dateDay >= range.start && p.dateDay < range.end));
  const records = histories.filter(h => h.records.hasAnyRecord);
  const avgParts = [];
  if (summary.averagePerWeek !== null) avgParts.push(`Media ${fmtNum(summary.averagePerWeek, 1)} a settimana`);
  if (summary.averagePerMonth !== null) avgParts.push(`${fmtNum(summary.averagePerMonth, 1)} al mese`);
  const freqSub = avgParts.length ? avgParts.join(' · ') : 'Seleziona almeno una settimana per le medie';
  const tiles = [
    { iconName: 'dumbbell', value: String(summary.sessions.length), title: 'Allenamenti in app', sub: freqSub, tone: '' },
    { iconName: 'watch', value: String(summary.healthCount), title: 'Apple Watch', sub: 'Importati da file Apple Salute o backup', tone: 'red' },
    { iconName: 'clock', value: fmtDuration(summary.totalDuration), title: 'Durata in app', sub: summary.hasHealthData ? `+ Apple Watch: ${fmtDuration(summary.healthDuration)}` : 'Solo allenamenti registrati nell\'app', tone: 'blue' },
    { iconName: 'scale', value: summary.hasVolumeData ? fmtKg(summary.totalVolume) : 'Non disponibile', title: 'Volume sollevato', sub: summary.hasVolumeData ? 'Solo serie completate con carico' : 'Nessun carico registrato nel periodo', tone: 'amber' },
    { iconName: 'check', value: summary.adherence !== null ? fmtPercent(summary.adherence) : '—', title: 'Aderenza al piano', sub: summary.totalEvents ? `${summary.completedEvents} su ${summary.totalEvents} eventi` : 'Nessun evento nel periodo', tone: 'purple' },
    { iconName: 'repeat', value: String(summary.completedSets), title: 'Serie completate', sub: summary.completedSets ? `${fmtInt(summary.totalReps)} ripetizioni totali` : 'Nessuna serie completata', tone: '' },
  ];
  let html = tileGrid(tiles);
  const colors = accentColors();
  const freqKey = 'tr-freq';
  const selIdx = state.ui.chartSel[freqKey];
  const hasSel = Number.isInteger(selIdx) && selIdx >= 0 && selIdx < summary.buckets.length;
  const series = [{ name: 'In app', values: summary.buckets.map(b => b.appCount), color: colors.brand }];
  if (summary.hasHealthData) series.push({ name: 'Apple Watch', values: summary.buckets.map(b => b.healthCount), color: colors.red });
  let chartHtml = '';
  if (!summary.sessions.length && !summary.healthCount) {
    chartHtml = emptyHTML('chart', 'Nessun allenamento nel periodo', 'Completa un allenamento in app o importa dati Apple Salute per vedere il grafico.', '', true);
  } else {
    chartHtml = barChart({ chartId: freqKey, labels: summary.buckets.map(b => b.label), series, height: 238, selected: hasSel ? selIdx : null, ariaLabel: 'Frequenza allenamenti per periodo' });
    if (hasSel) {
      const b = summary.buckets[selIdx];
      const last = addDays(b.end, -1);
      const label = b.start === last ? dateLongYMD(b.start) : `${dateShortYMD(b.start)} – ${dateShortYMD(last)}`;
      chartHtml += selectedDetailBox(`<strong>${esc(label)}</strong><span class="muted">In app: ${b.appCount} allenamenti · ${fmtDuration(b.appDuration)}${b.volume > 0 ? ` · volume ${fmtKg(b.volume)}` : ''}</span>${summary.hasHealthData ? `<br><span class="muted">Apple Watch: ${b.healthCount} allenamenti · ${fmtDuration(b.healthDuration)}</span>` : ''}`);
    } else {
      chartHtml += `<p class="hint" style="margin-top:8px">Tocca una barra del grafico per visualizzare il dettaglio del periodo.</p>`;
    }
  }
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Frequenza allenamenti</h2><p>Allenamenti per ${summary.granularity === 'day' ? 'giorno' : summary.granularity === 'week' ? 'settimana' : 'mese'} nel periodo selezionato. Le serie sono distinte per origine.</p></div></div>${chartHtml}</div>`;

  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Record personali</h2><p>Migliori prestazioni su tutto lo storico, calcolate solo sulle serie contrassegnate come completate.</p></div></div>`;
  if (!records.length) {
    html += `<p class="small muted">Completa almeno una serie con ripetizioni per registrare i tuoi primi record personali.</p>`;
  } else {
    html += `<div class="list">${records.map(h => {
      const r = h.records;
      const rec = (title, value, detail, color) => `<div style="background:var(--surface-2);border-radius:12px;padding:9px 10px;min-width:0"><div class="tiny muted" style="font-weight:700">${title}</div><div class="mono" style="font-weight:800;color:${color};font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(value)}</div><div class="tiny muted" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(detail)}</div></div>`;
      return `<div class="list-item clickable" style="display:block" data-act="openExercise" data-key="${esc(h.key)}">
        <div class="row between" style="margin-bottom:8px"><strong style="font-size:14px">${esc(h.name)}</strong><span class="row"><span class="small muted">${h.sessionCount} ${h.sessionCount === 1 ? 'sessione' : 'sessioni'}</span>${icon('chevron-right', 15, 'chev')}</span></div>
        <div class="grid" style="grid-template-columns:repeat(3,minmax(0,1fr));gap:7px">
          ${rec('Carico massimo', r.maxWeight !== null ? fmtKg(r.maxWeight) : '—', r.maxWeightReps !== null ? `× ${r.maxWeightReps} rip.` : 'solo corpo libero', 'var(--amber)')}
          ${rec('Ripetizioni max', r.maxReps !== null ? String(r.maxReps) : '—', r.maxRepsWeight !== null ? (r.maxRepsWeight > 0 ? fmtKg(r.maxRepsWeight) : 'corpo libero') : 'nessuna serie', 'var(--blue)')}
          ${rec('Volume massimo', r.maxVolume !== null ? fmtKg(r.maxVolume) : '—', r.maxVolumeDate ? dateShortDate(new Date(r.maxVolumeDate)) : 'nessun carico', 'var(--purple)')}
        </div>
      </div>`;
    }).join('')}</div>`;
  }
  html += `</div>`;

  html += `<div class="card"><div class="section-title" style="margin-top:0"><div><h2>Andamento per esercizio</h2><p>Apri un esercizio per grafici di carico, volume e ripetizioni, record e dettaglio delle serie.</p></div></div>`;
  if (!tracked.length) {
    html += `<p class="small muted">Nessun esercizio con serie completate nel periodo selezionato.</p>`;
  } else {
    html += `<div class="list">${tracked.map(h => {
      const points = h.points.filter(p => p.dateDay >= range.start && p.dateDay < range.end);
      const latest = points[points.length - 1];
      const summaryText = latest ? `${latest.maxWeight > 0 ? `Carico max ${fmtKg(latest.maxWeight)}` : 'Corpo libero'}${latest.volume > 0 ? ` · Volume ${fmtKg(latest.volume)}` : ''} · ${latest.totalReps} rip.` : '';
      return `<div class="list-item clickable" data-act="openExercise" data-key="${esc(h.key)}"><div class="thumb purple" style="width:34px;height:34px;flex-basis:34px;border-radius:10px">${icon('chart', 17)}</div><div class="grow"><div class="row-title">${esc(h.name)}</div><div class="row-sub">${points.length} ${points.length === 1 ? 'sessione' : 'sessioni'} nel periodo${summaryText ? ` · ${esc(summaryText)}` : ''}</div></div>${icon('chevron-right', 16, 'chev')}</div>`;
    }).join('')}</div>`;
  }
  html += `</div>`;
  return html;
}

function metricMeta(kind) {
  const st = settings();
  const colors = accentColors();
  switch (kind) {
    case 'protein': return { label: 'Proteine', short: 'P', unit: 'g', color: colors.brand, goal: st.dailyProteinGoal, value: t => t.protein, digits: 1 };
    case 'carbs': return { label: 'Carboidrati', short: 'C', unit: 'g', color: colors.blue, goal: st.dailyCarbGoal, value: t => t.carbs, digits: 1 };
    case 'fat': return { label: 'Grassi', short: 'G', unit: 'g', color: colors.coral, goal: st.dailyFatGoal, value: t => t.fat, digits: 1 };
    default: return { label: 'Calorie', short: 'kcal', unit: 'kcal', color: colors.amber, goal: st.dailyCalorieGoal, value: t => t.calories, digits: 0 };
  }
}

function renderNutritionProgress() {
  const range = resolveRange(state.ui.progressFilter);
  const summary = nutritionSummary(D()?.nutritionDays || [], range);
  const st = settings();
  const colors = accentColors();
  const metric = state.ui.nutritionMetric || 'calories';
  const mm = metricMeta(metric);
  const avgMode = state.ui.nutritionAverageMode || 'weekly';
  const avg = summary.dailyAverage;
  const tiles = [
    { iconName: 'calendar', value: String(summary.recordedDayCount), title: 'Giorni registrati', sub: 'Giorni con almeno un alimento consumato', tone: 'coral' },
    { iconName: 'chart', value: fmtKcal(avg.calories), title: 'Media giornaliera', sub: `P ${fmtG(avg.protein)} · C ${fmtG(avg.carbs)} · G ${fmtG(avg.fat)}`, tone: 'amber' },
    { iconName: 'check', value: summary.adherence !== null ? fmtPercent(summary.adherence) : '—', title: 'Aderenza pasti previsti', sub: summary.plannedMeals > 0 ? `${summary.plannedConsumed} su ${summary.plannedMeals} pasti previsti` : 'Nessun pasto previsto nel periodo', tone: '' },
    { iconName: 'plus', value: String(summary.unplannedMeals), title: 'Pasti fuori piano', sub: 'Pasti consumati non collegati a un pasto previsto', tone: 'purple' },
  ];
  let html = tileGrid(tiles);

  // Obiettivi
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Obiettivi e media giornaliera</h2><p>Confronto tra la media dei giorni registrati e gli obiettivi giornalieri impostati.</p></div></div>`;
  if (hasAnyGoal(st)) {
    html += goalRowsHTML(avg, st, true);
    html += `<p class="hint" style="margin-top:10px">Medie calcolate su ${summary.recordedDayCount} ${summary.recordedDayCount === 1 ? 'giorno registrato' : 'giorni registrati'} nel periodo. Gli obiettivi non impostati non vengono mostrati.</p><div class="row" style="justify-content:flex-end;margin-top:8px"><button type="button" class="link-btn" data-act="gotoGoals">Modifica obiettivi ${icon('arrow-right', 14)}</button></div>`;
  } else {
    html += `<p class="small muted" style="margin-bottom:10px">Nessun obiettivo giornaliero impostato. Gli obiettivi sono facoltativi e servono solo per confrontare i valori registrati.</p><button type="button" class="btn soft-coral block" data-act="gotoGoals">${icon('target', 16)} Imposta obiettivi</button>`;
  }
  html += `</div>`;

  // Grafico giornaliero
  const dailyKey = 'nut-daily';
  const selIdx = state.ui.chartSel[dailyKey];
  const hasSel = Number.isInteger(selIdx) && selIdx >= 0 && selIdx < summary.daily.length;
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Andamento giornaliero</h2><p>Valori realmente consumati giorno per giorno. Tocca una barra per il dettaglio.</p></div></div>`;
  const metricButtons = ['calories', 'protein', 'carbs', 'fat'].map(k => `<button type="button" class="${metric === k ? 'active' : ''}" data-act="setNutritionMetric" data-metric="${k}">${metricMeta(k).short}</button>`).join('');
  html += `<div class="segmented" style="margin-bottom:8px">${metricButtons}</div>`;
  if (!summary.daily.length) {
    html += emptyHTML('chart', 'Nessun dato alimentare', 'Registra i pasti consumati dal calendario alimentazione per visualizzare grafici e medie.', '', true);
  } else {
    html += barChart({ chartId: dailyKey, labels: summary.daily.map(d => dateCompactYMD(d.date)), series: [{ name: mm.label, values: summary.daily.map(d => mm.value(d.totals)), color: mm.color }], goal: mm.goal > 0 ? mm.goal : 0, unit: mm.unit, height: 238, selected: hasSel ? selIdx : null, ariaLabel: `Andamento giornaliero ${mm.label}` });
    if (hasSel) {
      const d = summary.daily[selIdx];
      const value = mm.value(d.totals);
      html += selectedDetailBox(`<div class="row between"><strong>${esc(dateLongYMD(d.date))}</strong><span class="mono" style="font-weight:800;color:${mm.color}">${esc(mm.digits === 0 ? fmtKcal(value) : fmtG(value))}</span></div>
        ${mm.goal > 0 ? `<div class="muted" style="margin-top:3px">Obiettivo: ${mm.digits === 0 ? fmtKcal(mm.goal) : fmtG(mm.goal)} · ${fmtPercent(value / mm.goal)}</div>` : ''}
        <div class="muted" style="margin-top:4px">Calorie ${fmtKcal(d.totals.calories)} · P ${fmtG(d.totals.protein)} · C ${fmtG(d.totals.carbs)} · G ${fmtG(d.totals.fat)}</div>
        <div class="muted" style="margin-top:3px">Pasti registrati: ${d.recordedMealCount} · Pasti previsti consumati: ${d.plannedConsumedCount} su ${d.plannedMealCount}</div>
        <button type="button" class="btn sm soft-coral" style="margin-top:8px" data-act="openDay" data-date="${esc(d.date)}">${icon('external', 14)} Apri giornata</button>`);
    } else {
      html += `<p class="hint" style="margin-top:8px">Tocca una barra del grafico per visualizzare il dettaglio del giorno.</p>`;
    }
  }
  html += `</div>`;

  // Medie settimanali / mensili
  const averages = avgMode === 'monthly' ? summary.monthlyAverages : summary.weeklyAverages;
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Medie settimanali e mensili</h2><p>Media giornaliera dei valori registrati, raggruppata per settimana o per mese.</p></div></div>
    <div class="segmented" style="margin-bottom:8px"><button type="button" class="${avgMode === 'weekly' ? 'active' : ''}" data-act="setNutritionAverageMode" data-mode="weekly">Settimanale</button><button type="button" class="${avgMode === 'monthly' ? 'active' : ''}" data-act="setNutritionAverageMode" data-mode="monthly">Mensile</button></div>`;
  if (!averages.length) {
    html += `<p class="small muted">Nessun giorno registrato nel periodo selezionato.</p>`;
  } else {
    html += barChart({ chartId: 'nut-avg', labels: averages.map(b => avgMode === 'weekly' ? dateCompactYMD(b.start) : `${monthShortDate(parseYMD(b.start))} ${b.start.slice(2, 4)}`), series: [{ name: 'Media calorie', values: averages.map(b => b.average.calories), color: colors.coral }], goal: st.dailyCalorieGoal > 0 ? st.dailyCalorieGoal : 0, unit: 'kcal', height: 210, selected: null, ariaLabel: 'Media calorie per periodo' });
    html += `<p class="hint" style="margin:6px 0 10px">Media delle calorie giornaliere per ${avgMode === 'weekly' ? 'settimana' : 'mese'}. Le barre includono solo i giorni con almeno un alimento consumato registrato.</p>`;
    html += `<div class="stack sm">${averages.map(b => `<div class="list-item" style="align-items:flex-start"><div class="grow"><div class="row-title" style="font-size:13.5px">${esc(b.label)}</div><div class="row-sub">Media su ${b.dayCount} ${b.dayCount === 1 ? 'giorno registrato' : 'giorni registrati'}</div><div class="small muted mono" style="margin-top:3px">P ${fmtG(b.average.protein)} · C ${fmtG(b.average.carbs)} · G ${fmtG(b.average.fat)}</div></div><strong class="mono" style="color:var(--coral-strong);white-space:nowrap">${fmtKcal(b.average.calories)}</strong></div>`).join('')}</div>`;
  }
  html += `</div>`;

  // Regolarità
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Regolarità dei pasti</h2><p>Quanti pasti previsti sono stati segnati come consumati e quanti pasti sono stati registrati fuori piano.</p></div></div>`;
  if (summary.adherence !== null) {
    html += `<div class="goal-row"><div class="goal-head"><span class="goal-label" style="color:var(--brand-strong)">${icon('check', 13)}<span style="color:var(--text)">Pasti previsti consumati</span></span><span class="goal-num">${summary.plannedConsumed} su ${summary.plannedMeals} · ${fmtPercent(summary.adherence)}</span></div><div class="progress"><i style="width:${Math.min(100, Math.max(0, summary.adherence * 100))}%"></i></div></div>`;
  } else {
    html += `<p class="small muted">Nessun pasto previsto nel periodo selezionato: l'aderenza non è calcolabile.</p>`;
  }
  html += `<div class="small muted" style="margin-top:11px;display:flex;gap:7px;align-items:center">${icon('plus', 15)}<span>Pasti consumati fuori piano: <strong style="color:var(--text)">${summary.unplannedMeals}</strong></span></div>
    <p class="hint" style="margin-top:9px">I dati descrivono la regolarità rispetto al piano alimentare. Non indicano relazioni di causa-effetto tra alimentazione e prestazioni sportive.</p></div>`;

  // Elenco giornate
  html += `<div class="card"><div class="section-title" style="margin-top:0"><div><h2>Giornate registrate</h2><p>Tocca una giornata per consultare e modificare i pasti.</p></div></div>`;
  if (!summary.daily.length) {
    html += `<p class="small muted">Nessuna giornata con alimenti consumati registrati nel periodo.</p>`;
  } else {
    html += `<div class="list">${[...summary.daily].reverse().map(d => `<div class="list-item clickable" data-act="openDay" data-date="${esc(d.date)}"><div class="thumb coral" style="width:34px;height:34px;flex-basis:34px;border-radius:10px">${icon('calendar', 16)}</div><div class="grow"><div class="row-title" style="font-size:13.5px">${esc(dateLongYMD(d.date))}</div><div class="row-sub">${d.recordedMealCount} ${d.recordedMealCount === 1 ? 'pasto registrato' : 'pasti registrati'} · previsti consumati ${d.plannedConsumedCount} su ${d.plannedMealCount} · P ${fmtG(d.totals.protein)} · C ${fmtG(d.totals.carbs)} · G ${fmtG(d.totals.fat)}</div></div><strong class="mono" style="color:var(--coral-strong);white-space:nowrap">${fmtKcal(d.totals.calories)}</strong>${icon('chevron-right', 15, 'chev')}</div>`).join('')}</div>`;
  }
  html += `</div>`;
  return html;
}

function renderHealthProgress() {
  const workouts = D()?.healthWorkouts || [];
  if (!workouts.length) {
    return `<div class="card">${emptyHTML('heart', 'Nessun dato da Apple Salute', `${isStaticWeb() ? 'In questa versione web la sincronizzazione automatica con Apple Salute (HealthKit) non è disponibile.' : 'Su Windows la sincronizzazione automatica HealthKit non è disponibile.'} Puoi importare direttamente il file esportato da Apple Salute (export.zip o export.xml) oppure un backup JSON creato dall'app iOS Forma per consultare gli allenamenti Apple Watch e i loro parametri.`, `<div class="row wrap" style="justify-content:center">${healthFileInput('Importa file Apple Salute', 'btn health')}<button type="button" class="btn ghost" data-act="openExport">${icon('upload', 16)} Importa backup JSON</button></div>`)}</div>`;
  }
  const range = resolveRange(state.ui.progressFilter);
  const summary = healthSummary(workouts, range);
  const colors = accentColors();
  const tiles = [
    { iconName: 'watch', value: String(summary.totalCount), title: 'Allenamenti Apple Watch', sub: 'Importati da Apple Salute o da backup nel periodo', tone: 'red' },
    { iconName: 'clock', value: fmtDuration(summary.totalDuration), title: 'Durata totale', sub: 'Somma delle durate registrate', tone: 'blue' },
    { iconName: 'flame', value: summary.activeEnergyCount ? fmtKcal(summary.totalActiveEnergy) : 'Non disponibile', title: 'Calorie attive', sub: summary.activeEnergyCount ? `Somma su ${summary.activeEnergyCount} ${summary.activeEnergyCount === 1 ? 'allenamento' : 'allenamenti'} con dato` : 'Nessun dato disponibile nel periodo', tone: 'amber' },
    { iconName: 'target', value: summary.distanceCount ? fmtDistance(summary.totalDistanceMeters) : 'Non disponibile', title: 'Distanza', sub: summary.distanceCount ? `Somma su ${summary.distanceCount} ${summary.distanceCount === 1 ? 'allenamento' : 'allenamenti'} con distanza` : 'Nessun dato disponibile nel periodo', tone: '' },
    { iconName: 'heart', value: summary.averageHeartRate !== null ? fmtHR(summary.averageHeartRate) : 'Non disponibile', title: 'Frequenza cardiaca media', sub: summary.heartRateCount ? `Media pesata sulla durata su ${summary.heartRateCount} ${summary.heartRateCount === 1 ? 'allenamento' : 'allenamenti'}` : 'Nessun dato disponibile nel periodo', tone: 'red' },
    { iconName: 'heart', value: summary.maxHeartRate !== null ? fmtHR(summary.maxHeartRate) : 'Non disponibile', title: 'Frequenza cardiaca massima', sub: summary.maxHeartRate !== null ? 'Valore più alto tra gli allenamenti con dato' : 'Nessun dato disponibile nel periodo', tone: 'red' },
  ];
  let html = tileGrid(tiles);
  html += `<p class="hint" style="margin:-4px 0 12px 2px">Dati importati da un file Apple Salute o da un backup dell'app iOS. ${isStaticWeb() ? 'In questa versione web' : 'Su Windows'} la sincronizzazione automatica HealthKit non è disponibile e i dati mancanti non vengono stimati.</p>`;

  // Frequenza
  const freqKey = 'health-freq';
  const freqSel = state.ui.chartSel[freqKey];
  const freqHasSel = Number.isInteger(freqSel) && freqSel >= 0 && freqSel < summary.buckets.length;
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Frequenza Apple Watch</h2><p>Allenamenti importati per periodo. Tocca una barra per il dettaglio.</p></div></div>`;
  if (!summary.totalCount) {
    html += `<p class="small muted">Nessun allenamento Apple Watch nel periodo selezionato.</p>`;
  } else {
    html += barChart({ chartId: freqKey, labels: summary.buckets.map(b => b.label), series: [{ name: 'Apple Watch', values: summary.buckets.map(b => b.count), color: colors.red }], unit: 'allenamenti', height: 220, selected: freqHasSel ? freqSel : null, ariaLabel: 'Frequenza allenamenti Apple Watch' });
    if (freqHasSel) {
      const b = summary.buckets[freqSel];
      const last = addDays(b.end, -1);
      html += selectedDetailBox(`<strong>${esc(b.start === last ? dateLongYMD(b.start) : `${dateShortYMD(b.start)} – ${dateShortYMD(last)}`)}</strong><span class="muted">${b.count} ${b.count === 1 ? 'allenamento' : 'allenamenti'} · durata ${fmtDuration(b.duration)}</span>`);
    } else {
      html += `<p class="hint" style="margin-top:8px">Tocca una barra del grafico per visualizzare il dettaglio del periodo.</p>`;
    }
  }
  html += `</div>`;

  // Frequenza cardiaca
  const hrKey = 'health-hr';
  const hrMetric = state.ui.hrMetric || 'average';
  const hrPoints = summary.workouts.filter(w => (hrMetric === 'average' ? w.averageHeartRate : w.maxHeartRate) !== null && (hrMetric === 'average' ? w.averageHeartRate : w.maxHeartRate) !== undefined).sort((a, b) => a._startMs - b._startMs);
  const hrSel = state.ui.chartSel[hrKey];
  const hrHasSel = Number.isInteger(hrSel) && hrSel >= 0 && hrSel < hrPoints.length;
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Andamento frequenza cardiaca</h2><p>Valori registrati da Apple Watch e importati dal backup. I dati mancanti non vengono stimati.</p></div></div>
    <div class="segmented" style="margin-bottom:8px"><button type="button" class="${hrMetric === 'average' ? 'active' : ''}" data-act="setHrMetric" data-metric="average">Media</button><button type="button" class="${hrMetric === 'maximum' ? 'active' : ''}" data-act="setHrMetric" data-metric="maximum">Massima</button></div>`;
  if (!hrPoints.length) {
    html += `<p class="small muted">Nessun dato di frequenza cardiaca disponibile per gli allenamenti del periodo selezionato.</p>`;
  } else {
    const values = hrPoints.map(w => hrMetric === 'average' ? w.averageHeartRate : w.maxHeartRate);
    const labels = hrPoints.map(w => dateCompactYMD(w._day));
    html += lineChart({ chartId: hrKey, labels, values, color: colors.red, unit: 'bpm', height: 230, selected: hrHasSel ? hrSel : null, ariaLabel: 'Andamento frequenza cardiaca' });
    if (hrHasSel) {
      const w = hrPoints[hrSel];
      html += selectedDetailBox(`<div class="row between"><strong>${esc(w.activityName)}</strong><span class="mono" style="font-weight:800;color:var(--red)">${fmtHR(values[hrSel])}</span></div><div class="muted" style="margin-top:3px">${esc(dateTimeISO(w.startDate))}</div><div class="muted" style="margin-top:3px">FC media: ${w.averageHeartRate !== null && w.averageHeartRate !== undefined ? fmtHR(w.averageHeartRate) : 'non registrata'} · FC massima: ${w.maxHeartRate !== null && w.maxHeartRate !== undefined ? fmtHR(w.maxHeartRate) : 'non registrata'} · Campioni: ${(w.heartRateSamples || []).length}</div><button type="button" class="btn sm soft-red" style="margin-top:8px" data-act="openHealthWorkout" data-uuid="${esc(w.healthKitUUID)}">${icon('external', 14)} Apri dettaglio allenamento</button>`);
    } else {
      html += `<p class="hint" style="margin-top:8px">Tocca un punto del grafico per visualizzare il dettaglio dell'allenamento.</p>`;
    }
  }
  html += `</div>`;

  // Attività
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Attività</h2><p>Ripartizione degli allenamenti importati nel periodo.</p></div></div>`;
  if (!summary.activityBreakdown.length) {
    html += `<p class="small muted">Nessuna attività nel periodo selezionato.</p>`;
  } else {
    html += `<div class="list">${summary.activityBreakdown.map(a => `<div class="list-item"><div class="thumb red" style="width:36px;height:36px;flex-basis:36px;border-radius:10px">${icon('heart', 17)}</div><div class="grow"><div class="row-title" style="font-size:13.5px">${esc(a.name)}</div><div class="row-sub">${a.count} ${a.count === 1 ? 'allenamento' : 'allenamenti'} · ${fmtDuration(a.duration)}</div></div>${a.energyCount ? `<strong class="mono small" style="color:var(--amber);white-space:nowrap">${fmtKcal(a.energyKcal)}</strong>` : ''}</div>`).join('')}</div>`;
  }
  html += `</div>`;

  // Elenco allenamenti
  html += `<div class="card"><div class="section-title" style="margin-top:0"><div><h2>Allenamenti Apple Watch</h2><p>Tocca un allenamento per consultare tutti i dati importati e la frequenza cardiaca.</p></div></div>`;
  if (!summary.workouts.length) {
    html += `<p class="small muted">Nessun allenamento Apple Watch nel periodo selezionato.</p>`;
  } else {
    html += `<div class="list">${summary.workouts.map(w => {
      const parts = [fmtDuration(w.durationSeconds)];
      if (w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined) parts.push(fmtKcal(w.activeEnergyKcal));
      if (w.distanceMeters !== null && w.distanceMeters !== undefined) parts.push(fmtDistance(w.distanceMeters));
      if (w.averageHeartRate !== null && w.averageHeartRate !== undefined) parts.push(`FC media ${fmtHR(w.averageHeartRate)}`);
      return `<div class="list-item clickable" data-act="openHealthWorkout" data-uuid="${esc(w.healthKitUUID)}"><div class="thumb red" style="width:36px;height:36px;flex-basis:36px;border-radius:11px">${icon('heart', 17)}</div><div class="grow"><div class="row-title" style="font-size:13.5px">${esc(w.activityName)}</div><div class="row-sub">${esc(dateTimeISO(w.startDate))}</div><div class="row-sub">${esc(parts.join(' · '))}${w.sourceName ? `<br>Origine: ${esc(w.sourceName)}` : ''}</div></div>${icon('chevron-right', 16, 'chev')}</div>`;
    }).join('')}</div>`;
  }
  html += `<div class="row wrap" style="margin-top:12px">${healthFileInput('Importa altri file Apple Salute', 'btn health sm')}</div>`;
  html += `</div>`;
  return html;
}

function renderExerciseDetail() {
  const d = state.ui.detail;
  const histories = exerciseHistories(D()?.workoutSessions || []);
  const h = histories.find(x => x.key === d.key);
  if (!h) return backRowHTML() + `<div class="card">${emptyHTML('chart', 'Esercizio non trovato', 'Non ci sono serie completate per questo esercizio.')}</div>`;
  const points = h.points.filter(p => p.dateDay >= d.start && p.dateDay < d.end);
  const metric = state.ui.exerciseMetric || 'maxWeight';
  const metricDefs = {
    maxWeight: { label: 'Carico massimo', short: 'Carico', unit: 'kg', color: accentColors().purple, value: p => p.maxWeight, fmt: v => fmtKg(v) },
    volume: { label: 'Volume', short: 'Volume', unit: 'kg', color: accentColors().blue, value: p => p.volume, fmt: v => fmtKg(v) },
    reps: { label: 'Ripetizioni', short: 'Ripetizioni', unit: 'rip.', color: accentColors().brand, value: p => p.totalReps, fmt: v => `${fmtInt(v)} rip.` },
  };
  const md = metricDefs[metric];
  const chartKey = 'ex-prog';
  const sel = state.ui.chartSel[chartKey];
  const hasSel = Number.isInteger(sel) && sel >= 0 && sel < points.length;
  const hasMetricData = points.some(p => md.value(p) > 0);
  const totalSetsForSession = (sessionID) => h.sets.filter(s => s.sessionID === sessionID).sort((a, b) => a.setNumber - b.setNumber);
  let html = `${backRowHTML()}
  <section class="card hero-card purple" style="margin-bottom:14px"><div class="hero">
    <div class="hero-top"><div class="row top" style="gap:11px"><div class="icon-tile" style="background:rgba(255,255,255,.16)">${icon('chart', 22)}</div><div><h2>${esc(h.name)}</h2><div class="hero-sub">Periodo: ${esc(rangeLabel(d.start, d.end))}</div></div></div></div>
    <div class="hero-stats" style="margin-top:13px"><div class="hero-stat"><strong>${points.length}</strong><span>Sessioni nel periodo</span></div><div class="hero-stat"><strong>${h.sessionCount}</strong><span>Sessioni in totale</span></div><div class="hero-stat"><strong>${h.sets.length}</strong><span>Serie completate</span></div></div>
  </div></section>
  <div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Record personali</h2><p>Calcolati su tutto lo storico, solo serie completate.</p></div></div>
    <div class="grid" style="grid-template-columns:repeat(3,minmax(0,1fr));gap:8px">
      ${[[ 'Carico massimo', h.records.maxWeight !== null ? fmtKg(h.records.maxWeight) : '—', h.records.maxWeightDate ? `${h.records.maxWeightReps !== null ? `× ${h.records.maxWeightReps} rip. · ` : ''}${dateShortDate(new Date(h.records.maxWeightDate))}` : 'Nessun carico registrato', 'var(--amber)' ],
         [ 'Ripetizioni massime', h.records.maxReps !== null ? String(h.records.maxReps) : '—', h.records.maxRepsDate ? `${h.records.maxRepsWeight !== null ? (h.records.maxRepsWeight > 0 ? `${fmtKg(h.records.maxRepsWeight)} · ` : 'corpo libero · ') : ''}${dateShortDate(new Date(h.records.maxRepsDate))}` : 'Nessuna serie completata', 'var(--blue)' ],
         [ 'Volume massimo', h.records.maxVolume !== null ? fmtKg(h.records.maxVolume) : '—', h.records.maxVolumeDate ? dateShortDate(new Date(h.records.maxVolumeDate)) : 'Nessun carico registrato', 'var(--purple)' ]].map(([title, val, detail, color]) => `<div style="background:var(--surface-2);border-radius:13px;padding:10px;min-width:0"><div class="tiny muted" style="font-weight:700">${title}</div><div class="mono" style="font-weight:800;color:${color};font-size:14px;margin-top:2px">${esc(val)}</div><div class="tiny muted" style="margin-top:2px;overflow-wrap:anywhere">${esc(detail)}</div></div>`).join('')}
    </div>
  </div>`;
  html += `<div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Progressione</h2><p>Andamento per sessione nel periodo selezionato.</p></div></div>
    <div class="segmented" style="margin-bottom:8px">${Object.entries(metricDefs).map(([key, def]) => `<button type="button" class="${metric === key ? 'active' : ''}" data-act="setExerciseMetric" data-metric="${key}">${def.short}</button>`).join('')}</div>`;
  if (!points.length) {
    html += `<p class="small muted">Nessuna sessione con questo esercizio nel periodo selezionato. Torna ai Progressi e cambia il filtro periodo per vedere lo storico.</p>`;
  } else if (!hasMetricData) {
    html += `<div class="info-box purple" style="background:var(--purple-soft)">${icon('info', 17)}<span>${metric === 'maxWeight' ? 'Nessun carico è stato registrato per questo esercizio nel periodo: nelle serie completate il peso è 0 kg (corpo libero). Seleziona Ripetizioni per vedere l\'andamento.' : metric === 'volume' ? 'Il volume è 0 perché nessuna serie completata nel periodo ha un carico maggiore di zero. Seleziona Ripetizioni per vedere l\'andamento.' : 'Nessuna ripetizione è stata registrata nelle serie completate del periodo.'}</span></div>`;
  } else {
    html += lineChart({ chartId: chartKey, labels: points.map(p => dateCompactDate(new Date(p.date))), values: points.map(p => md.value(p)), color: md.color, unit: md.unit, height: 238, selected: hasSel ? sel : null, ariaLabel: `Progressione ${md.label}`, name: md.label });
    if (hasSel) {
      const p = points[sel];
      html += selectedDetailBox(`<div class="row between"><strong>${esc(dateLongDate(new Date(p.date)))}</strong><span class="mono" style="font-weight:800;color:${md.color}">${md.fmt(md.value(p))}</span></div>${p.planName ? `<div class="muted" style="margin-top:3px">Scheda: ${esc(p.planName)}</div>` : ''}<div class="muted" style="margin-top:3px">Serie completate: ${p.sets} · Ripetizioni: ${p.totalReps} · Carico massimo: ${fmtKg(p.maxWeight)} · Volume: ${fmtKg(p.volume)}</div>`);
    } else {
      html += `<p class="hint" style="margin-top:8px">Tocca un punto del grafico per visualizzare i valori della sessione.</p>`;
    }
  }
  html += `</div>`;
  html += `<div class="card"><div class="section-title" style="margin-top:0"><div><h2>Sessioni nel periodo</h2><p>Apri una sessione per vedere il dettaglio delle singole serie.</p></div></div>`;
  if (!points.length) {
    html += `<p class="small muted">Nessuna sessione da mostrare per il periodo selezionato.</p>`;
  } else {
    html += `<div class="stack sm">${[...points].reverse().map(p => {
      const sets = totalSetsForSession(p.sessionID);
      return `<details class="card tight" style="background:var(--surface-2);box-shadow:none"><summary style="cursor:pointer;list-style:none"><div class="row between"><div><strong style="font-size:13.5px">${esc(dateLongDate(new Date(p.date)))}</strong><div class="small muted" style="margin-top:2px">${esc(p.planName || 'Allenamento')} · Carico max ${fmtKg(p.maxWeight)} · Volume ${fmtKg(p.volume)} · ${p.totalReps} rip.</div></div>${icon('chevron-down', 16, 'chev')}</div></summary><div class="stack sm" style="margin-top:10px">${sets.length ? sets.map(s => `<div class="row between" style="background:var(--surface);border-radius:10px;padding:8px 10px"><span class="small mono muted">Serie ${s.setNumber}</span><span class="small mono">${s.reps} rip.</span><span class="small mono">${fmtKg(s.weight)}</span><span class="small mono" style="color:var(--purple);font-weight:700">${fmtKg(s.volume)}</span></div>`).join('') : `<p class="small muted">Nessuna serie completata registrata.</p>`}</div></details>`;
    }).join('')}</div>`;
  }
  html += `</div>`;
  return html;
}

function renderHealthWorkoutDetail(uuid) {
  const w = findHealthWorkout(uuid);
  if (!w) return backRowHTML() + `<div class="card">${emptyHTML('alert', 'Allenamento non trovato', 'I dati importati potrebbero essere stati rimossi.')}</div>`;
  const samples = [...(w.heartRateSamples || [])].sort((a, b) => new Date(a.timestamp) - new Date(b.timestamp));
  const colors = accentColors();
  const tiles = [
    { iconName: 'clock', value: fmtDurationPrecise(w.durationSeconds), title: 'Durata', sub: 'Durata registrata da Apple Watch', tone: 'blue' },
    { iconName: 'flame', value: w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined ? fmtKcal(w.activeEnergyKcal) : 'Non registrato', title: 'Calorie attive', sub: w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined ? 'Valore registrato da Apple Watch' : 'Dato assente in Apple Salute', tone: 'amber' },
    { iconName: 'target', value: w.distanceMeters !== null && w.distanceMeters !== undefined ? fmtDistance(w.distanceMeters) : 'Non registrato', title: 'Distanza', sub: w.distanceMeters !== null && w.distanceMeters !== undefined ? (w.distanceTypeName || 'Distanza registrata') : 'Dato assente in Apple Salute', tone: '' },
    { iconName: 'heart', value: w.averageHeartRate !== null && w.averageHeartRate !== undefined ? fmtHR(w.averageHeartRate) : 'Non registrata', title: 'Frequenza cardiaca media', sub: w.averageHeartRate !== null && w.averageHeartRate !== undefined ? 'Calcolata dai campioni importati' : 'Nessun campione disponibile', tone: 'red' },
    { iconName: 'heart', value: w.maxHeartRate !== null && w.maxHeartRate !== undefined ? fmtHR(w.maxHeartRate) : 'Non registrata', title: 'Frequenza cardiaca massima', sub: w.maxHeartRate !== null && w.maxHeartRate !== undefined ? 'Valore massimo tra i campioni' : 'Nessun campione disponibile', tone: 'red' },
    { iconName: 'chart', value: String(samples.length), title: 'Campioni frequenza cardiaca', sub: samples.length ? 'Durante l\'attività' : 'Nessun campione registrato', tone: 'purple' },
  ];
  let html = `${backRowHTML()}
  <section class="card hero-card red" style="margin-bottom:14px"><div class="hero">
    <div class="hero-top"><div class="row top" style="gap:11px"><div class="icon-tile" style="background:rgba(255,255,255,.16)">${icon('heart', 22)}</div><div><h2>${esc(w.activityName)}</h2><div class="hero-sub">${esc(dateLongISO(w.startDate))} · ${esc(isoLocalTime(w.startDate))} – ${esc(isoLocalTime(w.endDate))}</div></div></div></div>
    <div class="hero-note" style="display:flex;align-items:center;gap:6px">${icon('watch', 15)} ${esc(w.sourceName ? `Origine: ${w.sourceName}` : 'Origine non disponibile')}</div>
  </div></section>
  ${tileGrid(tiles)}
  <div class="card" style="margin-bottom:14px"><div class="section-title" style="margin-top:0"><div><h2>Frequenza cardiaca durante l'attività</h2><p>${samples.length ? `${samples.length} campioni registrati tra inizio e fine allenamento. Tocca il grafico per leggere un valore.` : 'Nessun campione di frequenza cardiaca registrato per questo allenamento.'}</p></div></div>`;
  if (!samples.length) {
    html += `<div class="info-box red">${icon('info', 17)}<span>Apple Salute non ha fornito campioni di frequenza cardiaca per questo allenamento. Il dato non viene stimato.</span></div>`;
  } else {
    const key = 'health-hr-samples';
    const sel = state.ui.chartSel[key];
    const hasSel = Number.isInteger(sel) && sel >= 0 && sel < samples.length;
    html += lineChart({ chartId: key, labels: samples.map(s => isoLocalTime(s.timestamp)), values: samples.map(s => s.bpm), color: colors.red, unit: 'bpm', height: 240, selected: hasSel ? sel : null, ariaLabel: 'Campioni frequenza cardiaca', name: 'Battiti al minuto' });
    if (hasSel) {
      const s = samples[sel];
      html += selectedDetailBox(`<div class="row between"><strong>${esc(isoLocalTime(s.timestamp))}</strong><span class="mono" style="font-weight:800;color:var(--red)">${fmtHR(s.bpm)}</span></div>`);
    } else {
      html += `<p class="hint" style="margin-top:8px">Tocca il grafico per leggere il valore di un campione.</p>`;
    }
  }
  html += `</div>
  <div class="card stack"><h2 style="font-size:16px;font-weight:800">Origine e dati importati</h2><p class="small muted" style="margin-top:-8px">Informazioni fornite da Apple Salute per questo allenamento.</p>
    <div class="kv">
      <div class="kv-row"><div class="kv-icon">${icon('apple', 13)}</div><div><small>Fonte</small><strong>${esc(w.sourceName || 'Non disponibile')}</strong></div></div>
      <div class="kv-row"><div class="kv-icon">${icon('file', 13)}</div><div><small>Bundle identifier della fonte</small><strong>${esc(w.sourceBundleID || 'Non disponibile')}</strong></div></div>
      <div class="kv-row"><div class="kv-icon">${icon('watch', 13)}</div><div><small>Dispositivo</small><strong>${esc(w.deviceName || 'Non disponibile')}</strong></div></div>
      <div class="kv-row mono"><div class="kv-icon">${icon('list', 13)}</div><div><small>Identificativo HealthKit</small><strong>${esc(w.healthKitUUID)}</strong></div></div>
      <div class="kv-row"><div class="kv-icon">${icon('clock', 13)}</div><div><small>Importato il</small><strong>${esc(dateTimeISO(w.importedAt))}</strong></div></div>
    </div>
    <div class="info-box red">${icon('lock', 17)}<span>Dati importati da un file Apple Salute o da un backup dell'app iOS e salvati solo ${isStaticWeb() ? 'in questo browser' : 'su questo PC'}. FormaWeb non si collega direttamente ad Apple Salute. I valori non disponibili non vengono stimati né completati automaticamente.</span></div>
  </div>`;
  return html;
}

// MARK: Impostazioni

function renderSettings() {
  const staticMode = isStaticWeb();
  const st = settings();
  const prefs = dashboardPrefs();
  const nHealth = (D()?.healthWorkouts || []).length;
  const toggle = (key, title, sub) => `<div class="toggle-row"><div><strong>${title}</strong><small>${sub}</small></div><button type="button" class="switch ${prefs[key] ? 'on' : ''}" role="switch" aria-checked="${prefs[key] ? 'true' : 'false'}" aria-label="${esc(title)}" data-act="toggleDash" data-key="${key}"></button></div>`;
  return `<div class="page-head"><div><h1>Impostazioni</h1><p class="lead">Obiettivi, Home, dati e backup. ${staticMode ? 'Tutto resta su questo dispositivo.' : 'Tutto resta su questo PC.'}</p></div></div>
  <div class="grid two">
    <div class="stack">
      <section class="card stack">
        <div class="row top"><div class="icon-tile red">${icon('heart', 21)}</div><div class="grow"><h2 style="font-size:17px;font-weight:800">Apple Salute e Apple Watch</h2><div class="small muted" style="margin-top:2px">${nHealth ? `${nHealth} ${nHealth === 1 ? 'allenamento importato' : 'allenamenti importati'} da Apple Salute o backup` : 'Nessun dato importato'}</div></div></div>
        <p class="small muted" style="line-height:1.55">${staticMode ? 'In questa versione web la sincronizzazione automatica con Apple Salute (HealthKit) non è disponibile' : 'Su Windows la sincronizzazione automatica con Apple Salute (HealthKit) non è disponibile'} e FormaWeb non si collega all'app Fitness. Puoi importare il file esportato da Apple Salute (<strong>export.zip</strong> o <strong>export.xml</strong>) oppure un backup JSON dell'app iOS Forma: allenamenti, calorie, distanza e frequenza cardiaca vengono aggiunti senza toccare gli altri dati. La sincronizzazione HealthKit automatica resta esclusiva dell'app iOS su iPhone.</p>
        <div class="row wrap">${healthFileInput('Importa file Apple Salute', 'btn health')}<button type="button" class="btn ghost" data-act="openExport">${icon('upload', 16)} Importa backup JSON</button>${nHealth ? `<button type="button" class="btn soft-red" data-act="gotoHealthProgress">${icon('watch', 16)} Vedi dati Apple Watch</button>` : ''}</div>
        <p class="hint">Formati supportati: <strong>export.zip</strong> (esportazione completa di Salute) e <strong>export.xml</strong> (estratto dallo ZIP). I dati vengono letti nel browser; nessun dato viene caricato su Internet.</p>
      </section>

      <section class="card">
        <h2 style="font-size:17px;font-weight:800">Obiettivi giornalieri</h2>
        <p class="small muted" style="margin:4px 0 12px">Facoltativi: servono solo per confrontare i valori registrati. Imposta 0 per lasciare un obiettivo non impostato. Non sono prescrizioni mediche o nutrizionali.</p>
        <form data-form="goals" novalidate class="stack sm">
          <div class="form-grid">
            <div class="field"><label for="goal-cal">Calorie (kcal)</label><input class="input" id="goal-cal" name="calories" inputmode="decimal" value="${esc(inputNumValue(st.dailyCalorieGoal))}" placeholder="0"></div>
            <div class="field"><label for="goal-prot">Proteine (g)</label><input class="input" id="goal-prot" name="protein" inputmode="decimal" value="${esc(inputNumValue(st.dailyProteinGoal))}" placeholder="0"></div>
            <div class="field"><label for="goal-carbs">Carboidrati (g)</label><input class="input" id="goal-carbs" name="carbs" inputmode="decimal" value="${esc(inputNumValue(st.dailyCarbGoal))}" placeholder="0"></div>
            <div class="field"><label for="goal-fat">Grassi (g)</label><input class="input" id="goal-fat" name="fat" inputmode="decimal" value="${esc(inputNumValue(st.dailyFatGoal))}" placeholder="0"></div>
          </div>
          <div class="row" style="justify-content:flex-end"><button type="submit" class="btn primary">${icon('save', 16)} Salva obiettivi</button></div>
        </form>
      </section>

      <section class="card" id="home-prefs">
        <h2 style="font-size:17px;font-weight:800">Personalizza Home</h2>
        <p class="small muted" style="margin:4px 0 6px">L'allenamento di oggi e l'allenamento in corso restano sempre visibili. Le modifiche vengono applicate subito.</p>
        ${toggle('showNutrition', 'Alimentazione', 'Pasti previsti, calorie e macro di oggi')}
        ${toggle('showHealth', 'Apple Watch e Apple Salute', 'Ultimo allenamento importato e accesso al backup')}
        ${toggle('showUpcoming', 'Prossimi allenamenti', 'Eventi programmati nel calendario')}
        ${toggle('showProgress', 'Progressi settimanali', 'Riepilogo della settimana in corso')}
      </section>
    </div>

    <div class="stack">
      <section class="card stack">
        <div class="row top"><div class="icon-tile">${icon('download', 21)}</div><div class="grow"><h2 style="font-size:17px;font-weight:800">Esporta e backup</h2><div class="small muted" style="margin-top:2px">PDF, CSV, JSON e importazione</div></div></div>
        <p class="small muted" style="line-height:1.55">Esporta schede, storico, dati Apple Watch importati, piani e giornate alimentari, statistiche e report completi. Il backup JSON è compatibile con l'app iOS Forma e può essere reimportato qui o su iPhone.</p>
        <button type="button" class="btn primary block" data-act="openExport">${icon('download', 16)} Apri esporta e backup</button>
      </section>

      <section class="card stack">
        <div class="row top"><div class="icon-tile gray">${icon('lock', 21)}</div><div class="grow"><h2 style="font-size:17px;font-weight:800">Dati e privacy</h2><div class="small muted" style="margin-top:2px">${staticMode ? 'Archivio locale del browser' : 'Archivio locale SQLite'}</div></div></div>
        <div class="kv"><div class="kv-row"><div class="kv-icon">${icon('lock', 13)}</div><div><small>Percorso archivio</small><strong style="font-family:ui-monospace,Consolas,monospace;font-size:11px">${esc(D()?.meta?.storagePath || '')}</strong></div></div></div>
        <p class="small muted" style="line-height:1.55">Nessun account, nessun server esterno, nessuna telemetria. ${staticMode ? 'I dati vengono salvati esclusivamente in IndexedDB nel tuo browser, su questo dispositivo, e non vengono inviati al servizio di hosting.' : 'I dati vengono salvati esclusivamente in un database SQLite su questo computer.'} I file esportati vengono scaricati nella cartella Download del browser.</p>
        ${nHealth ? `<button type="button" class="btn soft-red block" data-act="deleteHealth">${icon('heart', 16)} Rimuovi dati Apple Salute importati</button>` : ''}
        <div class="divider"></div>
        <button type="button" class="btn danger block" data-act="deleteAllData">${icon('trash', 16)} Elimina tutti i dati dell'app</button>
        <p class="hint">L'eliminazione di tutti i dati non è reversibile. I dati originali in Apple Salute non vengono toccati. Esporta prima un backup JSON se vuoi conservarne una copia.</p>
      </section>

      <section class="card stack">
        <div class="row top"><div class="icon-tile blue">${icon('info', 21)}</div><div class="grow"><h2 style="font-size:17px;font-weight:800">Informazioni e note</h2><div class="small muted" style="margin-top:2px">FormaWeb ${esc(D()?.meta?.version || '1.6.0')} · ${staticMode ? 'Web app nel browser' : 'Web app locale per Windows'}</div></div></div>
        <div class="info-box blue">${icon('info', 17)}<span>${staticMode ? 'FormaWeb è la versione web dell\'app iOS Forma: i dati restano nel browser del dispositivo e non vengono inviati a server esterni.' : 'FormaWeb è la versione web locale dell\'app iOS Forma: si apre nel browser tramite un eseguibile Windows e salva i dati solo sul PC.'} Non fornisce prescrizioni mediche o nutrizionali e non stima valori mancanti.</span></div>
        <p class="hint">I valori nutrizionali sono quelli inseriti manualmente. Le statistiche descrivono i dati registrati e non implicano rapporti di causa-effetto tra alimentazione e prestazioni. In caso di dubbi su salute, alimentazione o allenamento rivolgiti a un professionista qualificato.</p>
        ${staticMode ? '' : `<button type="button" class="btn ghost sm" style="align-self:flex-start" data-act="shutdownApp">${icon('x', 14)} Chiudi FormaWeb</button>`}
      </section>
    </div>
  </div>`;
}

function renderExport() {
  const fmt = state.ui.exportFormat || 'pdf';
  const content = fmt === 'json' ? 'complete' : (state.ui.exportContent || 'complete');
  const fmtDef = EXPORT_FORMATS.find(f => f.id === fmt) || EXPORT_FORMATS[0];
  const contentDef = EXPORT_CONTENTS.find(c => c.id === content) || EXPORT_CONTENTS[0];
  const contentField = fmt === 'json'
    ? `<div class="info-box">${icon('info', 17)}<span>Il backup JSON include sempre tutti i dati: schede, calendario, sessioni e serie, piani e giornate alimentari, dati Apple Salute importati e obiettivi. Può essere reimportato nell'app iOS o in FormaWeb.</span></div>`
    : `<div class="field"><label for="export-content">Contenuto</label><select class="input" id="export-content" data-change="exportContent">${EXPORT_CONTENTS.map(c => `<option value="${c.id}"${c.id === content ? ' selected' : ''}>${esc(c.title)}</option>`).join('')}</select><span class="hint">${esc(contentDef.summary)}</span></div>`;
  const footerHint = fmt === 'csv' && content === 'complete'
    ? 'Il report completo in CSV genera più file (schede, storico, Apple Watch, alimentazione e statistiche) condivisi insieme in un archivio ZIP.'
    : fmt === 'pdf' ? 'Il PDF include copertina, riepiloghi, tabelle e grafici. Il contenuto selezionato determina le sezioni incluse.' : fmt === 'csv' ? 'Il file viene generato localmente e scaricato nella cartella Download del browser.' : 'Il backup viene generato localmente e scaricato nella cartella Download del browser.';
  return `${backRowHTML('Indietro')}
  <div class="page-head"><div><h1>Esporta e backup</h1><p class="lead">Genera file sul computer e condividili tu stesso. Nessun dato viene inviato a server esterni.</p></div></div>
  <div class="grid two">
    <div class="stack">
      <section class="card stack">
        <h2 style="font-size:16px;font-weight:800">Esporta</h2>
        <div><span class="field-label">Formato</span><div class="segmented" style="margin-top:5px">${EXPORT_FORMATS.map(f => `<button type="button" class="${fmt === f.id ? 'active' : ''}" data-act="setExportFormat" data-format="${f.id}">${f.title}</button>`).join('')}</div></div>
        <div class="row" style="gap:8px;align-items:flex-start;background:var(--surface-2);border-radius:12px;padding:10px 11px"><span style="color:var(--brand-strong)">${icon(fmtDef.icon, 17)}</span><span class="small muted">${esc(fmtDef.subtitle)}</span></div>
        ${contentField}
        <button type="button" class="btn primary block" data-act="doExport"${state.ui.exportBusy ? ' disabled' : ''}>${state.ui.exportBusy ? '<span class="spinner"></span> Generazione in corso…' : `${icon('download', 16)} ${fmt === 'json' ? 'Esporta backup JSON' : fmt === 'pdf' ? 'Genera e scarica PDF' : 'Genera e scarica CSV'}`}</button>
        <p class="hint">${esc(footerHint)}</p>
      </section>
      <section class="card stack" id="import-health">
        <div class="row top"><div class="icon-tile red">${icon('heart', 21)}</div><div class="grow"><h2 style="font-size:16px;font-weight:800">Importa file Apple Salute</h2><div class="small muted" style="margin-top:2px">export.zip oppure export.xml</div></div></div>
        <p class="small muted" style="line-height:1.55">Legge direttamente l'esportazione di Apple Salute: allenamenti, durata, calorie attive, distanza, frequenza cardiaca media e massima e campioni di frequenza cardiaca. I dati vengono aggiunti alla sezione Apple Watch senza sostituire schede, diario, obiettivi o backup. Nessun valore viene stimato.</p>
        ${healthFileInput('Scegli file Apple Salute…', 'btn health block')}
        <p class="hint">${isStaticWeb() ? 'Il file viene letto ed elaborato solo nel browser. Nessun upload su Internet.' : 'Il file viene letto ed elaborato nel browser; i soli allenamenti estratti vengono salvati nell\'archivio locale. Nessun upload su Internet.'}</p>
      </section>
      <section class="card stack">
        <h2 style="font-size:16px;font-weight:800">Importa backup JSON di Forma</h2>
        <p class="small muted" style="line-height:1.55">Puoi reimportare un backup creato da FormaWeb o dall'app iOS Forma. L'importazione sostituisce tutti i dati attuali dell'app (schede, calendario, storico, piani alimentari, giornate, dati Apple Salute importati e obiettivi). L'operazione non è reversibile: esporta prima un backup se necessario. L'esportazione di Apple Salute non è un backup di Forma: per quella usa la sezione qui sopra.</p>
        <label class="btn soft-blue block" style="cursor:pointer">${icon('upload', 16)} Scegli file JSON…<input type="file" id="import-file" accept=".json,application/json" data-change="importFile" hidden></label>
        <p class="hint">${isStaticWeb() ? 'Il file viene letto ed elaborato solo nel browser. Nessun upload su Internet.' : 'Il file viene letto solo in locale dal browser e inviato all\'app in esecuzione su 127.0.0.1. Nessun upload su Internet.'}</p>
      </section>
    </div>
    <div class="stack">
      <section class="card stack">
        <h2 style="font-size:16px;font-weight:800">Cosa contiene il backup JSON</h2>
        <div class="kv">
          <div class="kv-row"><div class="kv-icon">${icon('dumbbell', 13)}</div><div><small>Allenamento</small><strong>Schede, esercizi, eventi del calendario, sessioni, esercizi eseguiti e serie</strong></div></div>
          <div class="kv-row"><div class="kv-icon" style="background:var(--coral-soft);color:var(--coral-strong)">${icon('utensils', 13)}</div><div><small>Alimentazione</small><strong>Piani, pasti, alimenti, giornate, pasti previsti e consumati con valori inseriti</strong></div></div>
          <div class="kv-row"><div class="kv-icon" style="background:var(--red-soft);color:var(--red)">${icon('heart', 13)}</div><div><small>Apple Salute</small><strong>Allenamenti importati, origine, parametri e campioni di frequenza cardiaca</strong></div></div>
          <div class="kv-row"><div class="kv-icon" style="background:var(--purple-soft);color:var(--purple)">${icon('target', 13)}</div><div><small>Impostazioni</small><strong>Obiettivi giornalieri</strong></div></div>
        </div>
        <div class="info-box">${icon('info', 17)}<span>Il backup JSON di FormaWeb usa lo stesso schema (versione 1) dell'app iOS: può essere importato su iPhone dall'app Forma e viceversa. Le preferenze della Home non sono incluse nel backup.</span></div>
      </section>
    </div>
  </div>`;
}
