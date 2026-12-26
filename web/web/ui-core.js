/* FormaWeb — utilità condivise, analisi dati e grafici SVG */

const MS_DAY = 86400000;

// MARK: Date

function ymd(d) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}
function todayStr() { return ymd(new Date()); }
function parseYMD(s) {
  const [y, m, d] = String(s).split('-').map(Number);
  return new Date(y, (m || 1) - 1, d || 1);
}
function addDays(s, n) {
  const d = parseYMD(s);
  d.setDate(d.getDate() + n);
  return ymd(d);
}
function addMonths(s, n) {
  const d = parseYMD(s);
  d.setDate(1);
  d.setMonth(d.getMonth() + n);
  return ymd(d);
}
function startOfMonth(s) { return `${s.slice(0, 7)}-01`; }
function startOfWeek(s) {
  const d = parseYMD(s);
  const offset = (d.getDay() + 6) % 7;
  d.setDate(d.getDate() - offset);
  return ymd(d);
}
function daysBetween(start, end) {
  return Math.round((parseYMD(end) - parseYMD(start)) / MS_DAY);
}
function monthGridDays(monthStr) {
  const first = parseYMD(startOfMonth(monthStr));
  const offset = (first.getDay() + 6) % 7;
  const start = new Date(first);
  start.setDate(first.getDate() - offset);
  return Array.from({ length: 42 }, (_, i) => {
    const d = new Date(start);
    d.setDate(start.getDate() + i);
    return ymd(d);
  });
}
function weekDays(dateStr) {
  const start = startOfWeek(dateStr);
  return Array.from({ length: 7 }, (_, i) => addDays(start, i));
}
function isoLocalDate(iso) {
  if (!iso) return null;
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? null : ymd(d);
}
function isoLocalTime(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}

const FMT_LONG = new Intl.DateTimeFormat('it-IT', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });
const FMT_WEEKDAY = new Intl.DateTimeFormat('it-IT', { weekday: 'long', day: 'numeric', month: 'long' });
const FMT_SHORT = new Intl.DateTimeFormat('it-IT', { day: 'numeric', month: 'short', year: 'numeric' });
const FMT_COMPACT = new Intl.DateTimeFormat('it-IT', { day: 'numeric', month: 'short' });
const FMT_MONTH = new Intl.DateTimeFormat('it-IT', { month: 'long', year: 'numeric' });
const FMT_MONTH_SHORT = new Intl.DateTimeFormat('it-IT', { month: 'short' });
const FMT_WEEKDAY_SHORT = new Intl.DateTimeFormat('it-IT', { weekday: 'short' });

function cap(s) { return s ? s.charAt(0).toUpperCase() + s.slice(1) : s; }
function dateLongYMD(s) { return cap(FMT_LONG.format(parseYMD(s))); }
function dateShortYMD(s) { return FMT_SHORT.format(parseYMD(s)); }
function dateCompactYMD(s) { return FMT_COMPACT.format(parseYMD(s)); }
function monthYearYMD(s) { return cap(FMT_MONTH.format(parseYMD(s))); }
function weekdayDateYMD(s) { return cap(FMT_WEEKDAY.format(parseYMD(s))); }
function weekdayShortYMD(s) { return cap(FMT_WEEKDAY_SHORT.format(parseYMD(s)).replace('.', '')); }
function dateLongDate(d) { return cap(FMT_LONG.format(d)); }
function dateShortDate(d) { return FMT_SHORT.format(d); }
function dateCompactDate(d) { return FMT_COMPACT.format(d); }
function monthShortDate(d) { return FMT_MONTH_SHORT.format(d).replace('.', ''); }
function dateTimeISO(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return `${dateCompactDate(d)} ${d.getFullYear()}, ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}
function dateLongISO(iso) {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '' : dateLongDate(d);
}
function relativeDayLabel(ymdStr) {
  const diff = daysBetween(todayStr(), ymdStr);
  if (diff === 0) return 'Oggi';
  if (diff === 1) return 'Domani';
  if (diff === -1) return 'Ieri';
  if (diff > 1) return `Tra ${diff} giorni`;
  return weekdayDateYMD(ymdStr);
}
function rangeLabel(start, endExclusive) {
  const last = addDays(endExclusive, -1);
  if (start === last) return dateShortYMD(start);
  if (start.slice(0, 4) === last.slice(0, 4)) return `${dateCompactYMD(start)} – ${dateCompactYMD(last)} ${start.slice(0, 4)}`;
  return `${dateShortYMD(start)} – ${dateShortYMD(last)}`;
}

// MARK: Numeri e formattazione

const NF0 = new Intl.NumberFormat('it-IT', { maximumFractionDigits: 0 });
const NF1 = new Intl.NumberFormat('it-IT', { maximumFractionDigits: 1 });
const NF2 = new Intl.NumberFormat('it-IT', { maximumFractionDigits: 2 });
function fmtNum(v, digits = 1) {
  if (v === null || v === undefined || Number.isNaN(Number(v))) return '—';
  const n = Number(v);
  return (digits <= 0 ? NF0 : digits === 1 ? NF1 : NF2).format(n);
}
function fmtInt(v) { return fmtNum(v, 0); }
function fmtKcal(v) { return `${fmtNum(v, 0)} kcal`; }
function fmtG(v) { return `${fmtNum(v, 1)} g`; }
function fmtKg(v) { return `${fmtNum(v, 1)} kg`; }
function fmtQty(q, unit) { return `${fmtNum(q, Number.isInteger(Number(q)) ? 0 : 2)} ${unit || ''}`.trim(); }
function fmtDuration(seconds) {
  if (seconds === null || seconds === undefined || seconds <= 0) return '0 min';
  const totalMinutes = Math.floor(seconds / 60);
  if (totalMinutes < 1) return `${Math.max(1, Math.round(seconds))} s`;
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  return hours > 0 ? `${hours} h ${String(minutes).padStart(2, '0')} min` : `${minutes} min`;
}
function fmtDurationPrecise(seconds) {
  if (!seconds || seconds <= 0) return '0 min';
  const total = Math.round(seconds);
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  if (h > 0) return `${h} h ${String(m).padStart(2, '0')} min ${String(s).padStart(2, '0')} s`;
  if (m > 0) return `${m} min ${String(s).padStart(2, '0')} s`;
  return `${s} s`;
}
function fmtClock(seconds) {
  const total = Math.max(0, Math.floor(seconds));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  return h > 0 ? `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}` : `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}
function fmtDistance(meters) {
  if (meters === null || meters === undefined) return '';
  return meters >= 1000 ? `${fmtNum(meters / 1000, 2)} km` : `${fmtNum(meters, 0)} m`;
}
function fmtHR(bpm) { return bpm === null || bpm === undefined ? '—' : `${fmtNum(bpm, 0)} bpm`; }
function fmtPercent(fraction) { return `${fmtNum(fraction * 100, 0)}%`; }
function fmtRest(seconds) {
  if (!seconds) return 'Nessun recupero';
  return fmtDuration(seconds);
}

// MARK: Testo e sicurezza

function esc(value) {
  return String(value === null || value === undefined ? '' : value).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}
function nl2br(value) { return esc(value).replace(/\n/g, '<br>'); }
function healthFileInput(label, cls = 'btn health') {
  return `<label class="${cls}" style="cursor:pointer">${icon('upload', 16)} ${esc(label)}<input type="file" accept=".zip,.xml,application/zip,application/xml,text/xml" data-change="importHealthFile" hidden></label>`;
}
function uid() {
  if (window.crypto && typeof window.crypto.randomUUID === 'function') return window.crypto.randomUUID();
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => {
    const r = Math.random() * 16 | 0;
    return (c === 'x' ? r : (r & 0x3 | 0x8)).toString(16);
  });
}
function cssVar(name) { return getComputedStyle(document.documentElement).getPropertyValue(name).trim(); }
function accentColors() {
  return {
    brand: cssVar('--brand') || '#0e9e70',
    coral: cssVar('--coral') || '#f26b45',
    blue: cssVar('--blue') || '#2575eb',
    purple: cssVar('--purple') || '#6557e0',
    amber: cssVar('--amber') || '#dd8a06',
    red: cssVar('--red') || '#e5385c',
    completed: cssVar('--completed') || '#0e9e70',
    gray: cssVar('--muted') || '#62736c',
  };
}
function normalizeName(name) {
  return String(name || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
}
function deepClone(value) { return JSON.parse(JSON.stringify(value)); }

// MARK: Analisi — filtri e bucket

const PERIODS = [
  { id: 'day', label: 'Giorno' },
  { id: 'week', label: 'Settimana' },
  { id: 'month', label: 'Mese' },
  { id: 'year', label: 'Anno' },
  { id: 'custom', label: 'Personalizzato' },
];

function resolveRange(filter) {
  const anchor = filter.anchor || todayStr();
  switch (filter.period) {
    case 'day': return { start: anchor, end: addDays(anchor, 1) };
    case 'week': { const s = startOfWeek(anchor); return { start: s, end: addDays(s, 7) }; }
    case 'month': { const s = startOfMonth(anchor); return { start: s, end: addMonths(s, 1) }; }
    case 'year': { const y = anchor.slice(0, 4); return { start: `${y}-01-01`, end: `${Number(y) + 1}-01-01` }; }
    case 'custom': {
      const a = filter.customStart || todayStr();
      const b = filter.customEnd || todayStr();
      const s = a <= b ? a : b;
      const e = a <= b ? b : a;
      return { start: s, end: addDays(e, 1) };
    }
    default: { const s = startOfMonth(anchor); return { start: s, end: addMonths(s, 1) }; }
  }
}

function bucketGranularity(start, end) {
  const days = Math.max(1, daysBetween(start, end));
  if (days <= 14) return 'day';
  if (days <= 120) return 'week';
  return 'month';
}

function buildBuckets(start, end, gran) {
  const g = gran || bucketGranularity(start, end);
  const list = [];
  if (g === 'day') {
    let cur = start;
    while (cur < end) {
      const next = addDays(cur, 1);
      list.push({ id: `d-${cur}`, label: dateCompactYMD(cur), start: cur, end: next });
      cur = next;
    }
  } else if (g === 'week') {
    let cur = startOfWeek(start);
    while (cur < end) {
      const next = addDays(cur, 7);
      if (next > start && cur < end) list.push({ id: `w-${cur}`, label: dateCompactYMD(cur), start: cur, end: next });
      cur = next;
    }
  } else {
    let cur = startOfMonth(start);
    while (cur < end) {
      const next = addMonths(cur, 1);
      if (next > start && cur < end) {
        list.push({ id: `m-${cur}`, label: `${monthShortDate(parseYMD(cur))} ${cur.slice(2, 4)}`, start: cur, end: next });
      }
      cur = next;
    }
  }
  return list;
}

function bucketIndexFor(dateStr, buckets) {
  for (let i = 0; i < buckets.length; i++) {
    if (dateStr >= buckets[i].start && dateStr < buckets[i].end) return i;
  }
  return buckets.length - 1;
}

// MARK: Analisi — allenamento

function setVolume(set) {
  return set.isCompleted ? Math.max(0, set.reps || 0) * Math.max(0, set.weight || 0) : 0;
}
function sessionTotals(session) {
  let completedSets = 0, totalSets = 0, totalReps = 0, volume = 0;
  for (const ex of session.exercises || []) {
    for (const set of ex.sets || []) {
      totalSets++;
      if (set.isCompleted) {
        completedSets++;
        totalReps += Math.max(0, set.reps || 0);
        volume += setVolume(set);
      }
    }
  }
  return { completedSets, totalSets, totalReps, volume };
}
function sessionVolume(session) { return sessionTotals(session).volume; }
function sessionDuration(session) {
  if (!session.completedAt) return 0;
  return Math.max(0, (new Date(session.completedAt).getTime() - new Date(session.startDate).getTime()) / 1000);
}
function completedSessionsList(sessions) {
  return (sessions || []).filter(s => s.completedAt).map(s => ({
    ...s,
    _day: isoLocalDate(s.startDate),
    _startMs: new Date(s.startDate).getTime(),
    _totals: sessionTotals(s),
    _duration: sessionDuration(s),
  })).sort((a, b) => a._startMs - b._startMs);
}
function sessionTimeValue(session) {
  const time = session.time || '';
  return time;
}
function sortEvents(events) {
  return [...events].sort((a, b) => {
    if (a.date !== b.date) return a.date < b.date ? -1 : 1;
    const at = a.time || '99:99';
    const bt = b.time || '99:99';
    if (at !== bt) return at < bt ? -1 : 1;
    return String(a.createdAt || '').localeCompare(String(b.createdAt || ''));
  });
}

function trainingSummary(sessions, events, healthWorkouts, range) {
  const gran = bucketGranularity(range.start, range.end);
  const buckets = buildBuckets(range.start, range.end, gran).map(b => ({ ...b, appCount: 0, healthCount: 0, appDuration: 0, healthDuration: 0, volume: 0 }));
  const completed = completedSessionsList(sessions).filter(s => s._day >= range.start && s._day < range.end);
  let totalDuration = 0, totalVolume = 0, completedSets = 0, totalReps = 0, rows = 0;
  for (const s of completed) {
    totalDuration += s._duration;
    totalVolume += s._totals.volume;
    completedSets += s._totals.completedSets;
    totalReps += s._totals.totalReps;
    rows += (s.exercises || []).length;
    const idx = bucketIndexFor(s._day, buckets);
    if (idx >= 0) {
      buckets[idx].appCount++;
      buckets[idx].appDuration += s._duration;
      buckets[idx].volume += s._totals.volume;
    }
  }
  const periodEvents = (events || []).filter(e => e.kindRaw !== 'rest' && e.date >= range.start && e.date < range.end);
  const dueEvents = periodEvents.filter(e => !(e.kindRaw === 'scheduled' && e.date > todayStr()));
  const completedEvents = periodEvents.filter(e => e.kindRaw === 'completed').length;
  const dueCompletedEvents = dueEvents.filter(e => e.kindRaw === 'completed').length;
  const pendingEvents = periodEvents.filter(e => e.kindRaw === 'scheduled').length;
  const skippedEvents = periodEvents.filter(e => e.kindRaw === 'skipped').length;
  const healthPeriod = (healthWorkouts || []).filter(w => { const d = isoLocalDate(w.startDate); return d && d >= range.start && d < range.end; });
  let healthDuration = 0;
  for (const w of healthPeriod) {
    healthDuration += w.durationSeconds || 0;
    const idx = bucketIndexFor(isoLocalDate(w.startDate), buckets);
    if (idx >= 0) { buckets[idx].healthCount++; buckets[idx].healthDuration += w.durationSeconds || 0; }
  }
  const days = Math.max(1, daysBetween(range.start, range.end));
  return {
    range, granularity: gran, buckets, sessions: completed, events: periodEvents, healthWorkouts: healthPeriod,
    totalDuration, totalVolume, hasVolumeData: totalVolume > 0, completedSets, totalReps,
    completedEvents, pendingEvents, skippedEvents, totalEvents: periodEvents.length,
    adherence: dueEvents.length > 0 ? dueCompletedEvents / dueEvents.length : null,
    averagePerWeek: days >= 7 ? completed.length / (days / 7) : null,
    averagePerMonth: days >= 28 ? completed.length / (days / 30.4375) : null,
    healthCount: healthPeriod.length, healthDuration, hasHealthData: healthPeriod.length > 0,
  };
}

function exerciseHistories(sessions) {
  const groups = new Map();
  const list = completedSessionsList(sessions);
  for (const session of list) {
    const perKey = new Map();
    const names = new Map();
    const setsByKey = new Map();
    for (const ex of session.exercises || []) {
      const key = normalizeName(ex.name);
      if (!key) continue;
      const completed = (ex.sets || []).filter(s => s.isCompleted);
      if (!completed.length) continue;
      const displayName = String(ex.name || '').trim();
      if (displayName) names.set(key, displayName);
      if (!perKey.has(key)) perKey.set(key, { sets: 0, reps: 0, maxWeight: 0, volume: 0 });
      const agg = perKey.get(key);
      for (const set of completed) {
        const reps = Math.max(0, set.reps || 0);
        const weight = Math.max(0, set.weight || 0);
        const volume = reps * weight;
        agg.sets++; agg.reps += reps; agg.maxWeight = Math.max(agg.maxWeight, weight); agg.volume += volume;
        if (!setsByKey.has(key)) setsByKey.set(key, []);
        setsByKey.get(key).push({ id: set.id, date: session._startMs, dateDay: session._day, sessionID: session.id, setNumber: set.setNumber, reps, weight, volume });
      }
    }
    for (const [key, agg] of perKey) {
      if (!groups.has(key)) groups.set(key, { key, name: names.get(key) || 'Esercizio', points: [], sets: [] });
      const g = groups.get(key);
      if (names.get(key)) g.name = names.get(key);
      g.points.push({ id: session.id, date: session._startMs, dateDay: session._day, sessionID: session.id, planName: session.planNameSnapshot || '', sets: agg.sets, totalReps: agg.reps, maxWeight: agg.maxWeight, volume: agg.volume });
      g.sets.push(...(setsByKey.get(key) || []));
    }
  }
  const histories = [];
  for (const g of groups.values()) {
    const points = g.points.sort((a, b) => a.date - b.date);
    const sets = g.sets.sort((a, b) => a.date - b.date);
    const weightSets = sets.filter(s => s.weight > 0).sort((a, b) => b.weight - a.weight || b.reps - a.reps || a.date - b.date);
    const volumePoints = points.filter(p => p.volume > 0).sort((a, b) => b.volume - a.volume);
    const repSets = sets.filter(s => s.reps > 0).sort((a, b) => b.reps - a.reps || b.weight - a.weight || a.date - b.date);
    const records = {
      exerciseName: g.name,
      maxWeight: weightSets[0]?.weight ?? null, maxWeightReps: weightSets[0]?.reps ?? null, maxWeightDate: weightSets[0]?.date ?? null,
      maxVolume: volumePoints[0]?.volume ?? null, maxVolumeDate: volumePoints[0]?.date ?? null,
      maxReps: repSets[0]?.reps ?? null, maxRepsWeight: repSets[0]?.weight ?? null, maxRepsDate: repSets[0]?.date ?? null,
    };
    records.hasAnyRecord = records.maxWeight !== null || records.maxVolume !== null || records.maxReps !== null;
    histories.push({ key: g.key, name: g.name, points, sets, records, sessionCount: points.length });
  }
  return histories.sort((a, b) => a.name.localeCompare(b.name, 'it'));
}

// MARK: Analisi — alimentazione

function foodTotals(items) {
  const totals = { calories: 0, protein: 0, carbs: 0, fat: 0 };
  for (const item of items || []) {
    totals.calories += Math.max(0, Number(item.calories) || 0);
    totals.protein += Math.max(0, Number(item.protein) || 0);
    totals.carbs += Math.max(0, Number(item.carbs) || 0);
    totals.fat += Math.max(0, Number(item.fat) || 0);
  }
  return totals;
}
function mealTotals(meal) { return foodTotals(meal?.items || []); }
function macroAdd(a, b) { return { calories: a.calories + b.calories, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat }; }
function macroDiv(a, n) { return n > 0 ? { calories: a.calories / n, protein: a.protein / n, carbs: a.carbs / n, fat: a.fat / n } : { calories: 0, protein: 0, carbs: 0, fat: 0 }; }
function dayTotals(day) {
  let consumed = { calories: 0, protein: 0, carbs: 0, fat: 0 };
  let planned = { calories: 0, protein: 0, carbs: 0, fat: 0 };
  for (const meal of day?.consumedMeals || []) consumed = macroAdd(consumed, mealTotals(meal));
  for (const meal of day?.plannedMeals || []) planned = macroAdd(planned, mealTotals(meal));
  return { consumed, planned };
}
function isPlannedConsumed(day, planned) {
  return !!day?.consumedMeals?.some(m => m.plannedMealID === planned.id);
}
function consumedForPlanned(day, planned) {
  return day?.consumedMeals?.find(m => m.plannedMealID === planned.id) || null;
}
function hasConsumedFood(day) {
  return !!day && (day.consumedMeals || []).some(m => (m.items || []).length > 0);
}
function hasAnyGoal(settings) {
  return !!settings && (settings.dailyCalorieGoal > 0 || settings.dailyProteinGoal > 0 || settings.dailyCarbGoal > 0 || settings.dailyFatGoal > 0);
}

function nutritionSummary(days, range) {
  const period = (days || []).filter(d => d.date >= range.start && d.date < range.end).sort((a, b) => a.date.localeCompare(b.date));
  const daily = [];
  let plannedTotal = 0, plannedConsumedTotal = 0, unplannedTotal = 0;
  const weekly = new Map();
  const monthly = new Map();
  for (const day of period) {
    const plannedIds = new Set((day.plannedMeals || []).map(m => m.id));
    const plannedCount = plannedIds.size;
    const consumedPlanned = (day.consumedMeals || []).filter(m => m.plannedMealID && plannedIds.has(m.plannedMealID));
    const consumedPlannedIds = new Set(consumedPlanned.map(m => m.plannedMealID));
    const recorded = (day.consumedMeals || []).filter(m => (m.items || []).length > 0);
    const unplanned = recorded.filter(m => !(m.plannedMealID && plannedIds.has(m.plannedMealID)));
    if (day.date <= todayStr() || consumedPlannedIds.size) {
      plannedTotal += plannedCount;
      plannedConsumedTotal += consumedPlannedIds.size;
    }
    unplannedTotal += unplanned.length;
    if (!recorded.length) continue;
    let totals = { calories: 0, protein: 0, carbs: 0, fat: 0 };
    for (const meal of recorded) totals = macroAdd(totals, mealTotals(meal));
    daily.push({
      id: day.dayKey, date: day.date, totals, recordedMealCount: recorded.length,
      plannedMealCount: plannedCount, plannedConsumedCount: consumedPlanned.length, unplannedMealCount: unplanned.length,
      hasPlan: !!day.planID || plannedIds.size > 0,
    });
    const weekStart = startOfWeek(day.date);
    const monthStart = startOfMonth(day.date);
    for (const [map, key, label] of [[weekly, weekStart, `Settimana del ${dateCompactYMD(weekStart)}`], [monthly, monthStart, monthYearYMD(monthStart)]]) {
      if (!map.has(key)) map.set(key, { start: key, label, count: 0, totals: { calories: 0, protein: 0, carbs: 0, fat: 0 } });
      const g = map.get(key);
      g.count++;
      g.totals = macroAdd(g.totals, totals);
    }
  }
  let total = { calories: 0, protein: 0, carbs: 0, fat: 0 };
  for (const d of daily) total = macroAdd(total, d.totals);
  const dailyAverage = macroDiv(total, daily.length);
  const finish = map => [...map.values()].sort((a, b) => a.start.localeCompare(b.start)).map(g => ({ id: g.start, start: g.start, label: g.label, dayCount: g.count, average: macroDiv(g.totals, g.count) }));
  return {
    range, daily, recordedDayCount: daily.length, total, dailyAverage,
    weeklyAverages: finish(weekly), monthlyAverages: finish(monthly),
    plannedMeals: plannedTotal, plannedConsumed: plannedConsumedTotal, unplannedMeals: unplannedTotal,
    adherence: plannedTotal > 0 ? plannedConsumedTotal / plannedTotal : null,
  };
}

// MARK: Analisi — Apple Salute

function healthSummary(workouts, range) {
  const gran = bucketGranularity(range.start, range.end);
  const buckets = buildBuckets(range.start, range.end, gran).map(b => ({ ...b, count: 0, duration: 0 }));
  const period = (workouts || []).filter(w => { const d = isoLocalDate(w.startDate); return d && d >= range.start && d < range.end; })
    .map(w => ({ ...w, _day: isoLocalDate(w.startDate), _startMs: new Date(w.startDate).getTime() }))
    .sort((a, b) => b._startMs - a._startMs);
  let totalDuration = 0, totalActiveEnergy = 0, activeEnergyCount = 0, totalDistanceMeters = 0, distanceCount = 0;
  let hrCount = 0, weighted = 0, weightSum = 0, maxHeartRate = null;
  const activityMap = new Map();
  for (const w of period) {
    const idx = bucketIndexFor(w._day, buckets);
    if (idx >= 0) { buckets[idx].count++; buckets[idx].duration += w.durationSeconds || 0; }
    totalDuration += w.durationSeconds || 0;
    if (w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined) { totalActiveEnergy += w.activeEnergyKcal; activeEnergyCount++; }
    if (w.distanceMeters !== null && w.distanceMeters !== undefined) { totalDistanceMeters += w.distanceMeters; distanceCount++; }
    if (w.averageHeartRate !== null && w.averageHeartRate !== undefined) {
      const dur = Math.max(1, w.durationSeconds || 0);
      weighted += w.averageHeartRate * dur; weightSum += dur; hrCount++;
    }
    if (w.maxHeartRate !== null && w.maxHeartRate !== undefined) maxHeartRate = Math.max(maxHeartRate ?? 0, w.maxHeartRate);
    const name = w.activityName || 'Allenamento';
    if (!activityMap.has(name)) activityMap.set(name, { id: name, name, symbolName: w.symbolName || 'figure.mixed.cardio', count: 0, duration: 0, energyKcal: 0, energyCount: 0 });
    const a = activityMap.get(name);
    a.count++; a.duration += w.durationSeconds || 0;
    if (w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined) { a.energyKcal += w.activeEnergyKcal; a.energyCount++; }
  }
  return {
    range, granularity: gran, buckets, workouts: period, totalCount: period.length, totalDuration,
    totalActiveEnergy, activeEnergyCount, totalDistanceMeters, distanceCount,
    averageHeartRate: weightSum > 0 ? weighted / weightSum : null, heartRateCount: hrCount, maxHeartRate,
    activityBreakdown: [...activityMap.values()].sort((a, b) => b.count - a.count || a.name.localeCompare(b.name, 'it')),
  };
}

// MARK: Grafici SVG

function niceMax(value) {
  if (!value || value <= 0) return 1;
  const exp = Math.floor(Math.log10(value));
  const base = Math.pow(10, exp);
  const frac = value / base;
  const nice = frac <= 1 ? 1 : frac <= 2 ? 2 : frac <= 2.5 ? 2.5 : frac <= 5 ? 5 : 10;
  return nice * base;
}
function axisLabel(value) {
  if (value >= 1000) return `${fmtNum(value / 1000, Math.abs(value / 1000) >= 10 ? 0 : 1)}k`;
  return fmtNum(value, value === Math.round(value) ? 0 : 1);
}

function chartLegendSVG(series, goal, unit, colors, x, y, width) {
  let out = '';
  let cx = x;
  const maxX = x + width;
  const addText = (label, color, dashed) => {
    if (cx > maxX - 30) return;
    const display = label.length > 24 ? `${label.slice(0, 23)}…` : label;
    if (dashed) {
      out += `<line x1="${cx}" y1="${y + 5}" x2="${cx + 16}" y2="${y + 5}" stroke="${color}" stroke-width="2" stroke-dasharray="4 3"/>`;
      cx += 20;
    } else {
      out += `<rect x="${cx}" y="${y}" width="9" height="9" rx="2.5" fill="${color}"/>`;
      cx += 13;
    }
    out += `<text x="${cx}" y="${y + 8.5}" class="legend-text">${esc(display)}</text>`;
    cx += Math.max(34, display.length * 5.9 + 14);
  };
  for (const s of series) addText(s.name, s.color, false);
  if (goal && goal > 0) addText(`Obiettivo ${fmtNum(goal, goal === Math.round(goal) ? 0 : 1)} ${unit}`.trim(), colors.brand, true);
  else if (unit) {
    out += `<text x="${maxX}" y="${y + 8.5}" text-anchor="end" class="legend-text">Unità: ${esc(unit)}</text>`;
  }
  return out;
}

function barChart(opts) {
  const { chartId, labels = [], series = [], goal = 0, unit = '', height = 230, selected = null, ariaLabel = '' } = opts;
  const count = labels.length;
  const prepared = series.map(s => ({ ...s, values: Array.from({ length: count }, (_, i) => Math.max(0, Number(s.values?.[i]) || 0)) }));
  const values = prepared.flatMap(s => s.values);
  if (goal > 0) values.push(goal);
  const topValue = Math.max(0, ...values);
  if (!count || topValue <= 0) return '<div class="chart-empty">Nessun dato disponibile per questo grafico.</div>';
  const colors = accentColors();
  const W = 640, H = height, left = 44, right = 14, top = 38, bottom = 38;
  const chartW = W - left - right, chartH = H - top - bottom;
  const maxV = niceMax(topValue);
  let svg = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(ariaLabel)}">`;
  svg += chartLegendSVG(prepared, goal, unit, colors, left, 8, chartW);
  for (let step = 0; step <= 4; step++) {
    const frac = step / 4;
    const y = top + chartH - frac * chartH;
    svg += `<line class="grid-line" x1="${left}" y1="${y}" x2="${left + chartW}" y2="${y}" stroke-dasharray="${step === 0 ? '' : '2 3'}"/>`;
    svg += `<text class="axis-text" x="${left - 7}" y="${y + 3.5}" text-anchor="end">${axisLabel(maxV * frac)}</text>`;
  }
  const groupW = chartW / count;
  const nSeries = Math.max(1, prepared.length);
  const inner = groupW * 0.68;
  const gap = nSeries > 1 ? 1.6 : 0;
  const barW = Math.max(1.5, (inner - gap * (nSeries - 1)) / nSeries);
  const labelStep = Math.max(1, Math.ceil(count / 8));
  for (let i = 0; i < count; i++) {
    const gx = left + i * groupW;
    const tip = `${labels[i]}: ${prepared.map(s => `${s.name} ${fmtNum(s.values[i], 1)}`).join(' · ')}`;
    svg += `<g class="chart-hit" data-pick-chart="${esc(chartId)}" data-pick-index="${i}" tabindex="0" role="button" aria-label="${esc(tip)}">`;
    svg += `<title>${esc(tip)}</title>`;
    svg += `<rect x="${gx}" y="${top}" width="${groupW}" height="${chartH}" fill="transparent"/>`;
    prepared.forEach((s, si) => {
      const v = s.values[i];
      if (v <= 0) return;
      const bh = Math.max(1.5, v / maxV * chartH);
      const bx = gx + (groupW - inner) / 2 + si * (barW + gap);
      const isSel = selected === i;
      svg += `<rect class="hit-shape" x="${bx}" y="${top + chartH - bh}" width="${barW}" height="${bh}" rx="${Math.min(3, barW / 2)}" fill="${s.color}" opacity="${selected === null ? 0.92 : isSel ? 1 : 0.42}"${isSel ? ` stroke="${colors.text || '#fff'}" stroke-width="0.8"` : ''}/>`;
    });
    svg += '</g>';
  }
  if (goal > 0) {
    const gy = top + chartH - Math.min(1, goal / maxV) * chartH;
    svg += `<line x1="${left}" y1="${gy}" x2="${left + chartW}" y2="${gy}" stroke="${colors.brand}" stroke-width="1.8" stroke-dasharray="5 4"/>`;
  }
  for (let i = 0; i < count; i += labelStep) {
    const cx = left + i * groupW + groupW / 2;
    svg += `<text class="axis-text" x="${cx}" y="${H - 14}" text-anchor="middle">${esc(labels[i])}</text>`;
  }
  svg += '</svg>';
  return `<div class="chart-wrap">${svg}</div>`;
}

function lineChart(opts) {
  const { chartId, labels = [], values = [], color = '', unit = '', height = 230, selected = null, ariaLabel = '', name = 'Valore' } = opts;
  const count = Math.min(labels.length, values.length);
  const nums = Array.from({ length: count }, (_, i) => Math.max(0, Number(values[i]) || 0));
  const topValue = Math.max(0, ...nums);
  if (!count || topValue <= 0) return '<div class="chart-empty">Nessun dato disponibile per questo grafico.</div>';
  const colors = accentColors();
  const stroke = color || colors.brand;
  const W = 640, H = height, left = 44, right = 16, top = 38, bottom = 38;
  const chartW = W - left - right, chartH = H - top - bottom;
  const maxV = niceMax(topValue);
  let svg = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(ariaLabel)}">`;
  svg += chartLegendSVG([{ name, color: stroke, values: nums }], 0, unit, colors, left, 8, chartW);
  for (let step = 0; step <= 4; step++) {
    const frac = step / 4;
    const y = top + chartH - frac * chartH;
    svg += `<line class="grid-line" x1="${left}" y1="${y}" x2="${left + chartW}" y2="${y}" stroke-dasharray="${step === 0 ? '' : '2 3'}"/>`;
    svg += `<text class="axis-text" x="${left - 7}" y="${y + 3.5}" text-anchor="end">${axisLabel(maxV * frac)}</text>`;
  }
  const stepW = chartW / Math.max(1, count);
  const pts = nums.map((v, i) => ({ x: count === 1 ? left + chartW / 2 : left + stepW * (i + 0.5), y: top + chartH - (v / maxV) * chartH, v, i }));
  if (pts.length > 1) {
    svg += `<polyline points="${pts.map(p => `${p.x.toFixed(1)},${p.y.toFixed(1)}`).join(' ')}" fill="none" stroke="${stroke}" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round"/>`;
  }
  for (const p of pts) {
    const tip = `${labels[p.i]}: ${fmtNum(p.v, 1)} ${unit}`.trim();
    svg += `<g class="chart-hit" data-pick-chart="${esc(chartId)}" data-pick-index="${p.i}" tabindex="0" role="button" aria-label="${esc(tip)}">`;
    svg += `<title>${esc(tip)}</title>`;
    svg += `<circle cx="${p.x}" cy="${p.y}" r="13" fill="transparent"/>`;
    svg += `<circle class="hit-dot" cx="${p.x}" cy="${p.y}" r="${selected === p.i ? 6.5 : 4.2}" fill="${stroke}" stroke="${cssVar('--surface') || '#fff'}" stroke-width="2"/>`;
    svg += '</g>';
  }
  const labelStep = Math.max(1, Math.ceil(count / 8));
  for (let i = 0; i < count; i += labelStep) {
    svg += `<text class="axis-text" x="${left + stepW * (i + 0.5)}" y="${H - 14}" text-anchor="middle">${esc(labels[i])}</text>`;
  }
  svg += '</svg>';
  return `<div class="chart-wrap">${svg}</div>`;
}
