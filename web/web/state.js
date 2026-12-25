/* FormaWeb — stato, API, helper condivisi */

const state = {
  data: null,
  ui: createDefaultUI(),
  busy: false,
};

const TABS = [
  { id: 'today', label: 'Oggi', icon: 'home', title: 'Oggi', sub: 'Riepilogo della giornata' },
  { id: 'training', label: 'Allenamento', icon: 'dumbbell', title: 'Allenamento', sub: 'Schede, calendario e storico' },
  { id: 'nutrition', label: 'Alimentazione', icon: 'utensils', title: 'Alimentazione', sub: 'Piani, pasti e giornate' },
  { id: 'progress', label: 'Progressi', icon: 'chart', title: 'Progressi', sub: 'Analisi e statistiche' },
  { id: 'settings', label: 'Impostazioni', icon: 'settings', title: 'Impostazioni', sub: 'Obiettivi, dati e backup' },
];

function createDefaultUI() {
  const today = todayStr();
  return {
    tab: 'today',
    detail: null,
    workoutTab: 'plans',
    nutritionTab: 'plans',
    progressTab: 'training',
    modals: [],
    selectedDate: today,
    calMode: 'month',
    nutritionCalDate: today,
    progressFilter: { period: 'month', anchor: today, customStart: addDays(today, -29), customEnd: today },
    chartSel: {},
    nutritionMetric: 'calories',
    nutritionAverageMode: 'weekly',
    exerciseMetric: 'maxWeight',
    hrMetric: 'average',
    planDraft: null,
    nutritionDraft: null,
    restTimer: null,
    exportFormat: 'pdf',
    exportContent: 'complete',
    exportBusy: false,
  };
}

// MARK: Accesso ai dati

function D() { return state.data; }
function isStaticWeb() { return D()?.meta?.platform === 'static-web'; }
function settings() { return D()?.settings || { dailyCalorieGoal: 0, dailyProteinGoal: 0, dailyCarbGoal: 0, dailyFatGoal: 0, dashboard: {} }; }
function dashboardPrefs() { return { showNutrition: true, showHealth: true, showUpcoming: true, showProgress: true, ...(settings().dashboard || {}) }; }
function findPlan(id) { return (D()?.workoutPlans || []).find(p => p.id === id) || null; }
function findEvent(id) { return (D()?.calendarEvents || []).find(e => e.id === id) || null; }
function findSession(id) { return (D()?.workoutSessions || []).find(s => s.id === id) || null; }
function findNutritionPlan(id) { return (D()?.nutritionPlans || []).find(p => p.id === id) || null; }
function findDay(dayKey) { return (D()?.nutritionDays || []).find(d => d.dayKey === dayKey) || null; }
function findHealthWorkout(uuid) { return (D()?.healthWorkouts || []).find(w => w.healthKitUUID === uuid) || null; }
function activeSession() { return (D()?.workoutSessions || []).find(s => !s.completedAt) || null; }
function sortedEventsForDay(dateStr) { return sortEvents((D()?.calendarEvents || []).filter(e => e.date === dateStr)); }
function planMuscleGroups(plan) {
  const seen = new Set();
  const result = [];
  for (const ex of [...(plan.exercises || [])].sort((a, b) => a.orderIndex - b.orderIndex)) {
    if (!seen.has(ex.muscleGroupRaw)) { seen.add(ex.muscleGroupRaw); result.push(ex.muscleGroupRaw); }
  }
  return result;
}
function muscleGroups() { return ['Petto', 'Schiena', 'Spalle', 'Bicipiti', 'Tricipiti', 'Gambe', 'Glutei', 'Core', 'Cardio', 'Corpo libero', 'Altro']; }
function muscleTone(group) {
  switch (group) {
    case 'Petto': return 'coral';
    case 'Schiena': return 'blue';
    case 'Spalle': return 'amber';
    case 'Bicipiti': case 'Tricipiti': return 'purple';
    case 'Gambe': case 'Glutei': return 'brand';
    case 'Core': return 'amber';
    case 'Cardio': return 'red';
    case 'Corpo libero': return 'brand';
    default: return 'gray';
  }
}
function muscleIcon(group) {
  switch (group) {
    case 'Petto': case 'Bicipiti': case 'Tricipiti': return 'dumbbell';
    case 'Schiena': return 'repeat';
    case 'Gambe': case 'Glutei': return 'play';
    case 'Core': return 'target';
    case 'Cardio': return 'heart';
    default: return 'sparkles';
  }
}
function eventMeta(kind) {
  switch (kind) {
    case 'completed': return { label: 'Completato', tone: 'green', icon: 'check', grad: '' };
    case 'skipped': return { label: 'Saltato', tone: 'amber', icon: 'skip', grad: 'amber' };
    case 'rest': return { label: 'Riposo', tone: 'purple', icon: 'moon', grad: 'purple' };
    default: return { label: 'Programmato', tone: 'blue', icon: 'calendar', grad: 'blue' };
  }
}

// MARK: Rete

async function refresh() {
  const res = await fetch('/api/bootstrap', { cache: 'no-store' });
  if (!res.ok) {
    let message = 'Impossibile leggere i dati locali.';
    try { const j = await res.json(); if (j.error) message = j.error; } catch (e) {}
    throw new Error(message);
  }
  state.data = await res.json();
}

async function apiAction(type, payload = {}) {
  const res = await fetch('/api/action', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ type, payload }),
  });
  let json = null;
  try { json = await res.json(); } catch (e) {}
  if (!res.ok || !json || json.ok === false) throw new Error(json?.error || 'Operazione non riuscita.');
  return json.result || {};
}

async function runAction(type, payload = {}, opts = {}) {
  try {
    const result = await apiAction(type, payload);
    if (opts.closeModal === 'top') state.ui.modals.pop();
    else if (opts.closeModal === 'all') state.ui.modals = [];
    await refresh();
    if (typeof opts.after === 'function') opts.after(result);
    render(Boolean(opts.preserveScroll), opts.scrollTop);
    if (opts.toast) toast(opts.toast, 'success');
    return result;
  } catch (err) {
    toast(err.message || 'Operazione non riuscita', 'error');
    return null;
  }
}

// MARK: Toast

function toast(message, type = 'success') {
  const root = document.getElementById('toast-root');
  if (!root) return;
  const el = document.createElement('div');
  el.className = `toast ${type === 'error' ? 'error' : type === 'success' ? 'success' : ''}`;
  el.innerHTML = `${icon(type === 'error' ? 'alert' : 'check', 17)}<span>${esc(message)}</span>`;
  root.appendChild(el);
  setTimeout(() => {
    el.style.transition = 'opacity .25s, transform .25s';
    el.style.opacity = '0';
    el.style.transform = 'translateY(-6px)';
    setTimeout(() => el.remove(), 280);
  }, type === 'error' ? 4600 : 3200);
}

// MARK: Tema

function storedTheme() {
  try { return localStorage.getItem('forma-theme') || 'system'; } catch (e) { return 'system'; }
}
function applyTheme() {
  const theme = storedTheme();
  const root = document.documentElement;
  if (theme === 'light' || theme === 'dark') root.setAttribute('data-theme', theme);
  else root.removeAttribute('data-theme');
}
function themeLabel() {
  const t = storedTheme();
  return t === 'light' ? 'Tema chiaro' : t === 'dark' ? 'Tema scuro' : 'Tema di sistema';
}
function themeIcon() {
  const t = storedTheme();
  return t === 'dark' ? 'moon' : t === 'light' ? 'sun' : 'monitor';
}
function cycleTheme() {
  const order = ['system', 'light', 'dark'];
  const next = order[(order.indexOf(storedTheme()) + 1) % order.length];
  try { localStorage.setItem('forma-theme', next); } catch (e) {}
  applyTheme();
  if (state.data) render(true);
}

// MARK: Modali e navigazione

function topModal() { return state.ui.modals[state.ui.modals.length - 1] || null; }
function openModal(modal) {
  state.ui.modals.push(modal);
  renderModals();
}
function disposeModal(modal) {
  if (modal && typeof modal.onClose === 'function') {
    try { modal.onClose(); } catch (err) { /* risorsa già rilasciata */ }
  }
}
function releaseModals() {
  for (const modal of state.ui.modals || []) disposeModal(modal);
  state.ui.modals = [];
}
function closeModal() {
  const modal = state.ui.modals.pop();
  disposeModal(modal);
  renderModals();
}
function closeAllModals() {
  releaseModals();
  renderModals();
}
function confirmModal(opts) {
  openModal({ type: 'confirm', title: opts.title || 'Conferma', message: opts.message || '', confirmLabel: opts.confirmLabel || 'Conferma', danger: !!opts.danger, onConfirm: opts.onConfirm || (() => {}) });
}
function goTab(tab) {
  state.ui.tab = tab;
  state.ui.detail = null;
  releaseModals();
  state.ui.restTimer = null;
  render();
  window.scrollTo(0, 0);
}
function openDetail(detail) {
  state.ui.detail = detail;
  releaseModals();
  if (detail.type !== 'active') state.ui.restTimer = null;
  render();
  window.scrollTo(0, 0);
}
function goBack() {
  const d = state.ui.detail;
  releaseModals();
  state.ui.restTimer = null;
  if (!d) { render(); return; }
  if (d.type === 'planEditor') {
    state.ui.planDraft = null;
    state.ui.detail = d.planId ? { type: 'plan', planId: d.planId } : null;
    if (!d.planId) state.ui.workoutTab = 'plans';
  } else if (d.type === 'nutritionPlanEditor') {
    state.ui.nutritionDraft = null;
    state.ui.detail = d.planId ? { type: 'nutritionPlan', planId: d.planId } : null;
    if (!d.planId) state.ui.nutritionTab = 'plans';
  } else if (d.type === 'session') {
    const session = findSession(d.sessionId);
    if (session && session.eventID && findEvent(session.eventID)) state.ui.detail = { type: 'event', eventId: session.eventID };
    else { state.ui.detail = null; state.ui.tab = 'training'; state.ui.workoutTab = 'history'; }
  } else if (d.type === 'healthWorkout') {
    state.ui.detail = null;
    state.ui.tab = 'progress';
    state.ui.progressTab = 'health';
  } else if (d.type === 'exercise') {
    state.ui.detail = null;
    state.ui.tab = 'progress';
  } else {
    state.ui.detail = null;
  }
  render();
  window.scrollTo(0, 0);
}

// MARK: Bozze

function newExerciseDraft() {
  return { id: uid(), name: '', muscleGroupRaw: 'Altro', exerciseDescription: '', targetSets: 3, targetReps: 10, targetWeight: 0, restSeconds: 60, notes: '' };
}
function newFoodDraft() {
  return { id: uid(), name: '', quantity: 0, unit: 'g', calories: 0, protein: 0, carbs: 0, fat: 0, notes: '' };
}
function newMealDraft(name = '') {
  return { id: uid(), name, notes: '', items: [] };
}
function planToDraft(plan) {
  return {
    name: plan?.name || '',
    planDescription: plan?.planDescription || '',
    notes: plan?.notes || '',
    exercises: deepClone(plan?.exercises || []).sort((a, b) => a.orderIndex - b.orderIndex).map(ex => ({
      id: ex.id, name: ex.name, muscleGroupRaw: ex.muscleGroupRaw, exerciseDescription: ex.exerciseDescription || '',
      targetSets: ex.targetSets, targetReps: ex.targetReps, targetWeight: ex.targetWeight, restSeconds: ex.restSeconds, notes: ex.notes || '',
    })),
  };
}
function nutritionPlanToDraft(plan) {
  return {
    name: plan?.name || '',
    planDescription: plan?.planDescription || '',
    notes: plan?.notes || '',
    meals: deepClone(plan?.meals || []).sort((a, b) => a.orderIndex - b.orderIndex).map(meal => ({
      id: meal.id, name: meal.name, notes: meal.notes || '',
      items: (meal.items || []).map(item => ({
        id: item.id, name: item.name, quantity: item.quantity, unit: item.unit, calories: item.calories,
        protein: item.protein, carbs: item.carbs, fat: item.fat, notes: item.notes || '',
      })),
    })),
  };
}
function foodToDraft(item) {
  return {
    id: item.id || uid(), name: item.name || '', quantity: Number(item.quantity) || 0, unit: item.unit || 'g',
    calories: Number(item.calories) || 0, protein: Number(item.protein) || 0, carbs: Number(item.carbs) || 0,
    fat: Number(item.fat) || 0, notes: item.notes || '',
  };
}
function mealToDraft(meal) {
  return { id: meal?.id || uid(), name: meal?.name || '', notes: meal?.notes || '', items: (meal?.items || []).map(foodToDraft) };
}
function draftTotals(items) { return foodTotals(items || []); }
