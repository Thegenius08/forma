/* FormaWeb — backend locale nel browser per deploy statici (Vercel).
   Su Windows/exe il server Python risponde a /api/ping e viene usato quello.
   Su hosting statico i dati vengono salvati in IndexedDB nel browser. */
(function () {
  'use strict';

  const realFetch = window.fetch ? window.fetch.bind(window) : null;
  const DB_NAME = 'formaweb_static';
  const DB_STORE = 'kv';
  const DB_KEY = 'state';
  const LS_KEY = 'formaweb_static_state';

  const DEFAULT_DASHBOARD = { showNutrition: true, showHealth: true, showUpcoming: true, showProgress: true };

  function nowISO() { return new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'); }
  function clean(v) { return v === null || v === undefined ? '' : String(v).trim(); }
  function num(v, def = 0, min = null, max = null) {
    let n = typeof v === 'number' ? v : parseFloat(String(v ?? '').replace(',', '.'));
    if (!Number.isFinite(n)) n = def;
    if (min !== null && n < min) n = min;
    if (max !== null && n > max) n = max;
    return n;
  }
  function intv(v, def = 0, min = null, max = null) { return Math.round(num(v, def, min, max)); }
  function asBool(v) { return v === true || v === 1 || v === '1' || v === 'true'; }
  function normalizeISO(v, fallback = null) {
    if (!v) return fallback || nowISO();
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? (fallback || nowISO()) : d.toISOString().replace(/\.\d{3}Z$/, 'Z');
  }
  function clone(v) { return JSON.parse(JSON.stringify(v)); }
  function fail(message) { throw new Error(message); }
  function validDate(s) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(s || '')) return false;
    const [y, m, d] = s.split('-').map(Number);
    const dt = new Date(y, m - 1, d);
    return dt.getFullYear() === y && dt.getMonth() === m - 1 && dt.getDate() === d;
  }
  function validTime(s) {
    if (s === null || s === undefined || s === '') return true;
    const match = /^(\d{2}):(\d{2})$/.exec(s);
    return !!match && Number(match[1]) <= 23 && Number(match[2]) <= 59;
  }
  function localMidnightISO(ymdStr) {
    const [y, m, d] = ymdStr.split('-').map(Number);
    return new Date(y, m - 1, d, 0, 0, 0).toISOString().replace(/\.\d{3}Z$/, 'Z');
  }
  function localDateTimeISO(ymdStr, timeStr) {
    const [y, m, d] = ymdStr.split('-').map(Number);
    const [hh, mm] = (timeStr || '00:00').split(':').map(Number);
    return new Date(y, m - 1, d, hh || 0, mm || 0, 0).toISOString().replace(/\.\d{3}Z$/, 'Z');
  }
  function stampNow() {
    const d = new Date();
    const p = n => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}_${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
  }

  // MARK: Stato e persistenza

  function defaultState() {
    return {
      meta: {
        app: 'FormaWeb', version: '1.6.0', platform: 'static-web', backupSchemaVersion: 1,
        today: todayStr(), healthAvailable: false, healthImported: 0,
        storagePath: 'IndexedDB locale del browser (' + location.host + ')',
      },
      settings: {
        dailyCalorieGoal: 0, dailyProteinGoal: 0, dailyCarbGoal: 0, dailyFatGoal: 0,
        dashboard: { ...DEFAULT_DASHBOARD }, updatedAt: nowISO(),
      },
      workoutPlans: [], calendarEvents: [], workoutSessions: [],
      nutritionPlans: [], nutritionDays: [], healthWorkouts: [],
    };
  }

  let state = null;
  let loadPromise = null;
  let idbPromise = null;

  function openIDB() {
    if (idbPromise) return idbPromise;
    idbPromise = new Promise((resolve, reject) => {
      try {
        const req = indexedDB.open(DB_NAME, 1);
        req.onupgradeneeded = () => { if (!req.result.objectStoreNames.contains(DB_STORE)) req.result.createObjectStore(DB_STORE); };
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      } catch (err) { reject(err); }
    });
    return idbPromise;
  }

  async function idbGet() {
    try {
      const db = await openIDB();
      return await new Promise((resolve, reject) => {
        const tx = db.transaction(DB_STORE, 'readonly');
        const req = tx.objectStore(DB_STORE).get(DB_KEY);
        req.onsuccess = () => resolve(req.result || null);
        req.onerror = () => reject(req.error);
      });
    } catch (err) { return null; }
  }

  async function idbPut(value) {
    try {
      const db = await openIDB();
      await new Promise((resolve, reject) => {
        const tx = db.transaction(DB_STORE, 'readwrite');
        tx.objectStore(DB_STORE).put(value, DB_KEY);
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
      });
      return true;
    } catch (err) { return false; }
  }

  function sanitizeState(raw) {
    const base = defaultState();
    if (!raw || typeof raw !== 'object') return base;
    const st = { ...base, ...raw };
    st.meta = { ...base.meta, ...(raw.meta || {}) };
    st.settings = { ...base.settings, ...(raw.settings || {}) };
    st.settings.dashboard = { ...DEFAULT_DASHBOARD, ...((raw.settings && raw.settings.dashboard) || {}) };
    for (const key of ['workoutPlans', 'calendarEvents', 'workoutSessions', 'nutritionPlans', 'nutritionDays', 'healthWorkouts']) {
      if (!Array.isArray(st[key])) st[key] = [];
    }
    return st;
  }

  async function ensureLoaded() {
    if (state) return state;
    if (!loadPromise) {
      loadPromise = (async () => {
        let stored = await idbGet();
        if (!stored) {
          try { const raw = localStorage.getItem(LS_KEY); if (raw) stored = JSON.parse(raw); } catch (err) {}
        }
        state = sanitizeState(stored);
        return state;
      })();
    }
    return loadPromise;
  }

  async function persist() {
    if (!state) return;
    state.meta.today = todayStr();
    state.meta.healthImported = state.healthWorkouts.length;
    const ok = await idbPut(clone(state));
    if (ok) {
      try { localStorage.removeItem(LS_KEY); } catch (err) {}
      return;
    }
    try {
      localStorage.setItem(LS_KEY, JSON.stringify(state));
    } catch (err) {
      fail('Impossibile salvare i dati nel browser: spazio di archiviazione non disponibile. Esporta un backup JSON e libera spazio.');
    }
  }

  async function publicSnapshot() {
    await ensureLoaded();
    state.meta.today = todayStr();
    state.meta.healthImported = state.healthWorkouts.length;
    return clone(state);
  }

  // MARK: Helper dominio

  const MUSCLE = ['Petto', 'Schiena', 'Spalle', 'Bicipiti', 'Tricipiti', 'Gambe', 'Glutei', 'Core', 'Cardio', 'Corpo libero', 'Altro'];
  function muscle(v) { const s = clean(v) || 'Altro'; return MUSCLE.includes(s) ? s : 'Altro'; }
  function findPlan(id) { return state.workoutPlans.find(p => p.id === id) || null; }
  function findEvent(id) { return state.calendarEvents.find(e => e.id === id) || null; }
  function findSession(id) { return state.workoutSessions.find(s => s.id === id) || null; }
  function findNutritionPlan(id) { return state.nutritionPlans.find(p => p.id === id) || null; }
  function findDay(dayKey) { return state.nutritionDays.find(d => d.dayKey === dayKey) || null; }
  function activeSessionForEvent(eventId) { return state.workoutSessions.find(s => s.eventID === eventId && !s.completedAt) || null; }
  function sortedByOrder(list) { return [...(list || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0)); }

  function ensureDay(dateStr, dayKey) {
    if (!validDate(dateStr)) fail('Data non valida.');
    const key = dayKey || dateStr;
    let day = findDay(key);
    if (!day) {
      const now = nowISO();
      day = { dayKey: key, date: dateStr, planID: null, planNameSnapshot: '', createdAt: now, updatedAt: now, plannedMeals: [], consumedMeals: [] };
      state.nutritionDays.push(day);
    }
    return day;
  }
  function touchDay(day) { day.updatedAt = nowISO(); }
  function nextOrder(list) { return list.reduce((m, x) => Math.max(m, x.orderIndex || 0), -1) + 1; }
  function renumber(list) { [...list].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0)).forEach((x, i) => { x.orderIndex = i; }); }

  function validateFood(raw, index) {
    const name = clean(raw.name);
    if (!name) fail('Ogni alimento deve avere un nome.');
    const quantity = num(raw.quantity, 0);
    if (!(quantity > 0)) fail(`Alimento "${name}": la quantità deve essere maggiore di zero.`);
    const unit = clean(raw.unit);
    if (!unit) fail(`Alimento "${name}": inserisci un'unità di misura.`);
    return {
      id: clean(raw.id) || uid(), name, quantity, unit,
      calories: num(raw.calories, 0, 0), protein: num(raw.protein, 0, 0),
      carbs: num(raw.carbs, 0, 0), fat: num(raw.fat, 0, 0),
      notes: clean(raw.notes), orderIndex: index,
    };
  }
  function validateMeal(raw, index) {
    const name = clean(raw.name);
    if (!name) fail('Ogni pasto deve avere un nome.');
    return { id: clean(raw.id) || uid(), name, notes: clean(raw.notes), orderIndex: index, items: (raw.items || []).map(validateFood) };
  }

  // MARK: Azioni

  function optionalNumber(v) {
    if (v === null || v === undefined || v === '') return null;
    const n = num(v, NaN);
    return Number.isFinite(n) ? n : null;
  }
  function normalizeHealthWorkout(raw) {
    const samples = (Array.isArray(raw.heartRateSamples) ? raw.heartRateSamples : []).map(s => ({
      id: clean(s && s.id) || uid(), timestamp: normalizeISO(s && s.timestamp), bpm: Math.max(0, num(s && s.bpm, 0)),
    })).filter(s => s.bpm > 0).sort((a, b) => new Date(a.timestamp) - new Date(b.timestamp));
    return {
      healthKitUUID: clean(raw.healthKitUUID) || uid(),
      activityTypeRaw: intv(raw.activityTypeRaw, 0),
      activityName: clean(raw.activityName) || 'Allenamento',
      symbolName: clean(raw.symbolName) || 'figure.mixed.cardio',
      startDate: normalizeISO(raw.startDate), endDate: normalizeISO(raw.endDate),
      durationSeconds: Math.max(0, num(raw.durationSeconds, 0)),
      activeEnergyKcal: optionalNumber(raw.activeEnergyKcal),
      distanceMeters: optionalNumber(raw.distanceMeters),
      distanceTypeName: clean(raw.distanceTypeName) || null,
      averageHeartRate: optionalNumber(raw.averageHeartRate),
      maxHeartRate: optionalNumber(raw.maxHeartRate),
      sourceName: clean(raw.sourceName), sourceBundleID: clean(raw.sourceBundleID),
      deviceName: clean(raw.deviceName) || null, importedAt: normalizeISO(raw.importedAt),
      heartRateSamples: samples,
    };
  }

  const ACTIONS = {
    save_plan(p) {
      const name = clean(p.name);
      if (!name) fail('Inserisci un nome per la scheda.');
      const exercises = (p.exercises || []).map((raw, i) => {
        const exName = clean(raw.name);
        if (!exName) fail(`Esercizio ${i + 1}: inserisci il nome.`);
        return {
          id: clean(raw.id) || uid(), name: exName, exerciseDescription: clean(raw.exerciseDescription),
          muscleGroupRaw: muscle(raw.muscleGroupRaw || raw.muscleGroup),
          targetSets: intv(raw.targetSets, 3, 1, 20), targetReps: intv(raw.targetReps, 10, 1, 200),
          targetWeight: num(raw.targetWeight, 0, 0), restSeconds: intv(raw.restSeconds, 60, 0, 3600),
          notes: clean(raw.notes), orderIndex: i,
        };
      });
      const now = nowISO();
      const id = clean(p.id);
      const existing = id ? findPlan(id) : null;
      if (existing) {
        Object.assign(existing, { name, planDescription: clean(p.planDescription), notes: clean(p.notes), updatedAt: now, exercises });
        return { id };
      }
      const planId = id || uid();
      state.workoutPlans.push({ id: planId, name, planDescription: clean(p.planDescription), notes: clean(p.notes), createdAt: now, updatedAt: now, exercises });
      return { id: planId };
    },
    duplicate_plan(p) {
      const plan = findPlan(clean(p.id));
      if (!plan) fail('Scheda non trovata.');
      const now = nowISO();
      const copy = {
        id: uid(), name: `${plan.name} (copia)`, planDescription: plan.planDescription || '', notes: plan.notes || '',
        createdAt: now, updatedAt: now,
        exercises: sortedByOrder(plan.exercises).map((ex, i) => ({ ...clone(ex), id: uid(), orderIndex: i })),
      };
      state.workoutPlans.push(copy);
      return { id: copy.id };
    },
    delete_plan(p) { state.workoutPlans = state.workoutPlans.filter(x => x.id !== clean(p.id)); return {}; },

    save_event(p) {
      const date = clean(p.date);
      if (!validDate(date)) fail('Data non valida.');
      const time = clean(p.time) || null;
      if (!validTime(time)) fail('Orario non valido.');
      const plan = findPlan(clean(p.planID));
      if (!plan) fail('Scheda non trovata.');
      const notes = clean(p.notes);
      const now = nowISO();
      const eventId = clean(p.id);
      const existing = eventId ? findEvent(eventId) : null;
      if (existing) {
        if (existing.kindRaw === 'rest' || existing.kindRaw === 'completed') fail('Questo evento non può essere modificato.');
        if (activeSessionForEvent(eventId)) fail('C\'è un allenamento in corso collegato a questo evento. Terminalo o annullalo prima di modificarlo.');
      }
      state.calendarEvents = state.calendarEvents.filter(e => !(e.date === date && e.kindRaw === 'rest' && e.id !== (eventId || '')));
      if (existing) {
        Object.assign(existing, { date, time, kindRaw: 'scheduled', planID: plan.id, planNameSnapshot: plan.name, notes, updatedAt: now });
        return { id: existing.id };
      }
      const id = eventId || uid();
      state.calendarEvents.push({ id, date, time, kindRaw: 'scheduled', planID: plan.id, planNameSnapshot: plan.name, sessionID: null, notes, createdAt: now, updatedAt: now });
      return { id };
    },
    mark_event_completed(p) {
      const event = findEvent(clean(p.id));
      if (!event) fail('Evento non trovato.');
      if (event.kindRaw !== 'scheduled') fail('Questa operazione non è disponibile per lo stato attuale dell\'evento.');
      if (activeSessionForEvent(event.id)) fail('C\'è un allenamento in corso collegato a questo evento.');
      event.kindRaw = 'completed'; event.sessionID = null; event.updatedAt = nowISO();
      return {};
    },
    mark_event_skipped(p) {
      const event = findEvent(clean(p.id));
      if (!event) fail('Evento non trovato.');
      if (event.kindRaw !== 'scheduled') fail('Solo un evento programmato può essere saltato.');
      if (activeSessionForEvent(event.id)) fail('C\'è un allenamento in corso collegato a questo evento.');
      event.kindRaw = 'skipped'; event.updatedAt = nowISO();
      return {};
    },
    restore_event(p) {
      const event = findEvent(clean(p.id));
      if (!event) fail('Evento non trovato.');
      if (event.kindRaw !== 'skipped') fail('Solo un evento saltato può essere ripristinato.');
      event.kindRaw = 'scheduled'; event.updatedAt = nowISO();
      return {};
    },
    reopen_event(p) {
      const event = findEvent(clean(p.id));
      if (!event) fail('Evento non trovato.');
      if (event.kindRaw !== 'completed') fail('Solo un evento completato può essere riaperto.');
      if (state.workoutSessions.some(s => s.eventID === event.id || s.id === event.sessionID)) fail('L\'evento ha una sessione registrata e non può essere riaperto.');
      event.kindRaw = 'scheduled'; event.sessionID = null; event.updatedAt = nowISO();
      return {};
    },
    delete_event(p) {
      const event = findEvent(clean(p.id));
      if (!event) fail('Evento non trovato.');
      if (state.workoutSessions.some(s => s.eventID === event.id || s.id === event.sessionID)) fail('L\'evento ha una sessione registrata e non può essere eliminato.');
      state.calendarEvents = state.calendarEvents.filter(e => e.id !== event.id);
      return {};
    },
    mark_rest(p) {
      const date = clean(p.date);
      if (!validDate(date)) fail('Data non valida.');
      const events = state.calendarEvents.filter(e => e.date === date);
      if (events.some(e => e.kindRaw !== 'rest')) fail('Nel giorno selezionato sono presenti allenamenti. Spostali o eliminali prima di segnare un giorno di riposo.');
      if (events.some(e => e.kindRaw === 'rest')) return {};
      const now = nowISO();
      state.calendarEvents.push({ id: uid(), date, time: null, kindRaw: 'rest', planID: null, planNameSnapshot: '', sessionID: null, notes: clean(p.notes), createdAt: now, updatedAt: now });
      return {};
    },
    remove_rest(p) { state.calendarEvents = state.calendarEvents.filter(e => !(e.date === clean(p.date) && e.kindRaw === 'rest')); return {}; },

    start_session(p) {
      const event = findEvent(clean(p.eventID));
      if (!event) fail('Evento non trovato.');
      if (event.kindRaw === 'rest' || event.kindRaw === 'skipped') fail('Questo evento non può essere avviato.');
      if (event.sessionID) {
        const existing = findSession(event.sessionID);
        if (existing) {
          if (!existing.completedAt) return { sessionID: existing.id };
          fail('Questo allenamento è già stato completato e registrato.');
        }
      }
      if (state.workoutSessions.some(s => !s.completedAt && s.eventID !== event.id)) fail('C\'è già un altro allenamento in corso. Terminalo o annullalo prima di iniziarne uno nuovo.');
      const plan = event.planID ? findPlan(event.planID) : null;
      if (!plan) fail('La scheda collegata non è più disponibile. Scegli una scheda per questo allenamento.');
      const planExercises = sortedByOrder(plan.exercises);
      if (!planExercises.length) fail('La scheda non contiene esercizi. Aggiungine almeno uno prima di iniziare.');
      const now = nowISO();
      const sessionId = uid();
      const exerciseCopies = planExercises.map((ex, idx) => ({
        id: uid(), name: ex.name, muscleGroupRaw: ex.muscleGroupRaw || 'Altro',
        exerciseDescription: ex.exerciseDescription || '', notes: ex.notes || '', restSeconds: ex.restSeconds || 0,
        targetSets: ex.targetSets, targetReps: ex.targetReps, targetWeight: ex.targetWeight, orderIndex: idx, isCompleted: false,
        sets: Array.from({ length: Math.max(1, ex.targetSets || 1) }, (_, i) => ({ id: uid(), setNumber: i + 1, reps: 0, weight: 0, isCompleted: false })),
      }));
      state.workoutSessions.push({ id: sessionId, planID: plan.id, planNameSnapshot: plan.name, eventID: event.id, startDate: now, completedAt: null, notes: '', exercises: exerciseCopies });
      event.sessionID = sessionId; event.planNameSnapshot = plan.name; event.updatedAt = now;
      return { sessionID: sessionId };
    },
    update_set(p) {
      let found = null;
      for (const s of state.workoutSessions) for (const ex of s.exercises || []) for (const st of ex.sets || []) if (st.id === p.setID) found = { session: s, exercise: ex, set: st };
      if (!found) fail('Serie non trovata.');
      if (found.session.completedAt) fail('La sessione è già completata e non può essere modificata.');
      if ('reps' in p) found.set.reps = intv(p.reps, found.set.reps, 0, 100000);
      if ('weight' in p) found.set.weight = num(p.weight, found.set.weight, 0, 100000);
      if ('isCompleted' in p) {
        found.set.isCompleted = asBool(p.isCompleted);
        if (found.set.isCompleted) found.exercise.isCompleted = found.exercise.sets.every(x => x.isCompleted);
        else found.exercise.isCompleted = false;
      }
      return {};
    },
    toggle_exercise(p) {
      const found = findPerformedExercise(p.exerciseID);
      if (!found) fail('Esercizio della sessione non trovato.');
      if (found.session.completedAt) fail('La sessione è già completata e non può essere modificata.');
      found.exercise.isCompleted = 'isCompleted' in p ? asBool(p.isCompleted) : !found.exercise.isCompleted;
      return {};
    },
    add_set(p) {
      const found = findPerformedExercise(p.exerciseID);
      if (!found) fail('Esercizio della sessione non trovato.');
      if (found.session.completedAt) fail('La sessione è già completata e non può essere modificata.');
      const nextNumber = found.exercise.sets.reduce((m, s) => Math.max(m, s.setNumber || 0), 0) + 1;
      const set = { id: uid(), setNumber: nextNumber, reps: 0, weight: 0, isCompleted: false };
      found.exercise.sets.push(set); found.exercise.isCompleted = false;
      return { setID: set.id };
    },
    delete_set(p) {
      let found = null;
      for (const s of state.workoutSessions) for (const ex of s.exercises || []) {
        const st = (ex.sets || []).find(x => x.id === p.setID);
        if (st) found = { session: s, exercise: ex, set: st };
      }
      if (!found) fail('Serie non trovata.');
      if (found.session.completedAt) fail('La sessione è già completata e non può essere modificata.');
      if (found.exercise.sets.length <= 1) fail('Ogni esercizio deve mantenere almeno una serie.');
      found.exercise.sets = found.exercise.sets.filter(x => x.id !== found.set.id);
      found.exercise.sets.sort((a, b) => a.setNumber - b.setNumber).forEach((x, i) => { x.setNumber = i + 1; });
      if (found.exercise.isCompleted && !found.exercise.sets.every(x => x.isCompleted)) found.exercise.isCompleted = false;
      return {};
    },
    update_exercise_notes(p) {
      const found = findPerformedExercise(p.exerciseID);
      if (!found) fail('Esercizio della sessione non trovato.');
      if (found.session.completedAt) fail('La sessione è già completata e non può essere modificata.');
      found.exercise.notes = clean(p.notes);
      return {};
    },
    update_session_notes(p) {
      const session = findSession(p.sessionID);
      if (!session) fail('Sessione non trovata.');
      if (session.completedAt) fail('La sessione è già completata e non può essere modificata.');
      session.notes = clean(p.notes);
      return {};
    },
    finish_session(p) {
      const session = findSession(p.sessionID);
      if (!session) fail('Sessione non trovata.');
      if (session.completedAt) return {};
      const now = nowISO();
      session.completedAt = now;
      if ('notes' in p) session.notes = clean(p.notes);
      if (session.eventID) {
        const event = findEvent(session.eventID);
        if (event) { event.kindRaw = 'completed'; event.sessionID = session.id; event.planNameSnapshot = session.planNameSnapshot || event.planNameSnapshot; event.updatedAt = now; }
      }
      return {};
    },
    cancel_session(p) {
      const session = findSession(p.sessionID);
      if (!session) fail('Sessione non trovata.');
      if (session.completedAt) fail('La sessione è già completata.');
      if (session.eventID) { const event = findEvent(session.eventID); if (event && event.sessionID === session.id) { event.sessionID = null; event.updatedAt = nowISO(); } }
      state.workoutSessions = state.workoutSessions.filter(s => s.id !== session.id);
      return {};
    },

    save_nutrition_plan(p) {
      const name = clean(p.name);
      if (!name) fail('Inserisci un nome per il piano alimentare.');
      const meals = (p.meals || []).map(validateMeal);
      const now = nowISO();
      const id = clean(p.id);
      const existing = id ? findNutritionPlan(id) : null;
      if (existing) {
        Object.assign(existing, { name, planDescription: clean(p.planDescription), notes: clean(p.notes), updatedAt: now, meals });
        return { id };
      }
      const planId = id || uid();
      state.nutritionPlans.push({ id: planId, name, planDescription: clean(p.planDescription), notes: clean(p.notes), createdAt: now, updatedAt: now, meals });
      return { id: planId };
    },
    duplicate_nutrition_plan(p) {
      const plan = findNutritionPlan(clean(p.id));
      if (!plan) fail('Piano alimentare non trovato.');
      const now = nowISO();
      const copy = {
        id: uid(), name: `${plan.name} (copia)`, planDescription: plan.planDescription || '', notes: plan.notes || '', createdAt: now, updatedAt: now,
        meals: sortedByOrder(plan.meals).map((meal, mi) => ({ id: uid(), name: meal.name, notes: meal.notes || '', orderIndex: mi, items: sortedByOrder(meal.items).map((it, ii) => ({ ...clone(it), id: uid(), orderIndex: ii })) })),
      };
      state.nutritionPlans.push(copy);
      return { id: copy.id };
    },
    delete_nutrition_plan(p) { state.nutritionPlans = state.nutritionPlans.filter(x => x.id !== clean(p.id)); return {}; },

    assign_plan(p) {
      const date = clean(p.date);
      if (!validDate(date)) fail('Data non valida.');
      const plan = findNutritionPlan(clean(p.planID));
      if (!plan) fail('Piano alimentare non trovato.');
      if (!sortedByOrder(plan.meals).length) fail('Il piano non contiene pasti. Aggiungine almeno uno prima di assegnarlo.');
      const day = ensureDay(date);
      day.date = date;
      const oldNameById = new Map(day.plannedMeals.map(m => [m.id, clean(m.name).toLowerCase()]));
      const linked = day.consumedMeals.filter(cm => cm.plannedMealID).map(cm => ({ cm, oldName: oldNameById.get(cm.plannedMealID) || '' }));
      for (const cm of day.consumedMeals) cm.plannedMealID = null;
      day.planID = plan.id; day.planNameSnapshot = plan.name;
      day.plannedMeals = sortedByOrder(plan.meals).map((meal, mi) => ({
        id: uid(), name: meal.name, notes: meal.notes || '', orderIndex: mi,
        items: sortedByOrder(meal.items).map((it, ii) => ({
          id: uid(), name: it.name, quantity: it.quantity, unit: it.unit, calories: it.calories, protein: it.protein, carbs: it.carbs, fat: it.fat, notes: it.notes || '', orderIndex: ii,
        })),
      }));
      const usedNewIds = new Set();
      for (const { cm, oldName } of linked) {
        const target = day.plannedMeals.find(m => clean(m.name).toLowerCase() === oldName && !usedNewIds.has(m.id));
        if (target) { cm.plannedMealID = target.id; usedNewIds.add(target.id); }
      }
      touchDay(day);
      return { dayKey: day.dayKey };
    },
    remove_plan_from_day(p) {
      const day = findDay(clean(p.dayKey));
      if (!day) return {};
      for (const cm of day.consumedMeals) cm.plannedMealID = null;
      day.plannedMeals = []; day.planID = null; day.planNameSnapshot = '';
      touchDay(day);
      return {};
    },
    save_planned_meal(p) {
      const date = clean(p.date);
      if (!validDate(date)) fail('Data non valida.');
      const day = ensureDay(date, clean(p.dayKey) || null);
      const draft = validateMeal({ name: p.name, notes: p.notes, items: p.items || [] });
      const mealId = clean(p.mealID || p.id);
      const existing = mealId ? day.plannedMeals.find(m => m.id === mealId) : null;
      if (existing) { existing.name = draft.name; existing.notes = draft.notes; existing.items = draft.items; }
      else day.plannedMeals.push({ id: mealId || uid(), name: draft.name, notes: draft.notes, orderIndex: nextOrder(day.plannedMeals), items: draft.items });
      touchDay(day);
      return { mealID: existing ? existing.id : day.plannedMeals[day.plannedMeals.length - 1].id, dayKey: day.dayKey };
    },
    delete_planned_meal(p) {
      for (const day of state.nutritionDays) {
        const idx = day.plannedMeals.findIndex(m => m.id === p.mealID);
        if (idx < 0) continue;
        const removedId = day.plannedMeals[idx].id;
        day.plannedMeals.splice(idx, 1);
        for (const cm of day.consumedMeals) if (cm.plannedMealID === removedId) cm.plannedMealID = null;
        renumber(day.plannedMeals); touchDay(day);
        break;
      }
      return {};
    },
    mark_consumed(p) {
      let found = null;
      for (const day of state.nutritionDays) { const meal = day.plannedMeals.find(m => m.id === p.plannedMealID); if (meal) found = { day, meal }; }
      if (!found) fail('Pasto previsto non trovato.');
      const existing = found.day.consumedMeals.find(m => m.plannedMealID === found.meal.id);
      if (existing) return { consumedID: existing.id };
      const id = uid();
      found.day.consumedMeals.push({
        id, name: found.meal.name, notes: found.meal.notes || '', orderIndex: nextOrder(found.day.consumedMeals), plannedMealID: found.meal.id, consumedAt: nowISO(),
        items: sortedByOrder(found.meal.items).map((it, i) => ({ ...clone(it), id: uid(), orderIndex: i })),
      });
      touchDay(found.day);
      return { consumedID: id };
    },
    undo_consumed(p) {
      let found = null;
      for (const day of state.nutritionDays) { const meal = day.plannedMeals.find(m => m.id === p.plannedMealID); if (meal) found = { day, meal }; }
      if (!found) fail('Pasto previsto non trovato.');
      found.day.consumedMeals = found.day.consumedMeals.filter(m => m.plannedMealID !== found.meal.id);
      renumber(found.day.consumedMeals); touchDay(found.day);
      return {};
    },
    save_consumed_meal(p) {
      const date = clean(p.date);
      if (!validDate(date)) fail('Data non valida.');
      const day = ensureDay(date, clean(p.dayKey) || null);
      const draft = validateMeal({ name: p.name, notes: p.notes, items: p.items || [] });
      const mealId = clean(p.mealID || p.id);
      const existing = mealId ? day.consumedMeals.find(m => m.id === mealId) : null;
      if (existing) {
        existing.name = draft.name; existing.notes = draft.notes; existing.items = draft.items; existing.consumedAt = nowISO();
      } else {
        const newMeal = { id: mealId || uid(), name: draft.name, notes: draft.notes, orderIndex: nextOrder(day.consumedMeals), plannedMealID: clean(p.plannedMealID) || null, consumedAt: nowISO(), items: draft.items };
        day.consumedMeals.push(newMeal);
      }
      touchDay(day);
      return { mealID: existing ? existing.id : day.consumedMeals[day.consumedMeals.length - 1].id, dayKey: day.dayKey };
    },
    delete_consumed_meal(p) {
      for (const day of state.nutritionDays) {
        const idx = day.consumedMeals.findIndex(m => m.id === p.mealID);
        if (idx < 0) continue;
        day.consumedMeals.splice(idx, 1); renumber(day.consumedMeals); touchDay(day);
        break;
      }
      return {};
    },

    save_goals(p) {
      state.settings.dailyCalorieGoal = num(p.calories, 0, 0);
      state.settings.dailyProteinGoal = num(p.protein, 0, 0);
      state.settings.dailyCarbGoal = num(p.carbs, 0, 0);
      state.settings.dailyFatGoal = num(p.fat, 0, 0);
      state.settings.updatedAt = nowISO();
      return {};
    },
    save_dashboard(p) {
      const next = { ...DEFAULT_DASHBOARD, ...state.settings.dashboard };
      for (const key of ['showNutrition', 'showHealth', 'showUpcoming', 'showProgress']) if (key in p) next[key] = asBool(p[key]);
      state.settings.dashboard = next; state.settings.updatedAt = nowISO();
      return { dashboard: next };
    },
    merge_health_workouts(p) {
      const incoming = p && Array.isArray(p.healthWorkouts) ? p.healthWorkouts : null;
      if (!incoming || !incoming.length) fail('Nessun allenamento Apple Salute da importare.');
      const byId = new Map(state.healthWorkouts.map(w => [w.healthKitUUID, w]));
      const fingerprint = new Map(state.healthWorkouts.map(w => [`${w.startDate}|${w.endDate}|${w.activityName}`, w.healthKitUUID]));
      const seen = new Set();
      let added = 0, updated = 0, skipped = 0, samples = 0;
      for (const raw of incoming) {
        if (!raw || typeof raw !== 'object') continue;
        const w = normalizeHealthWorkout(raw);
        if (seen.has(w.healthKitUUID)) continue;
        seen.add(w.healthKitUUID);
        const fp = `${w.startDate}|${w.endDate}|${w.activityName}`;
        let existing = byId.get(w.healthKitUUID);
        if (!existing) {
          const otherId = fingerprint.get(fp);
          if (otherId && otherId !== w.healthKitUUID) {
            existing = byId.get(otherId);
            w.healthKitUUID = otherId;
          }
        }
        if (!existing) {
          state.healthWorkouts.push(w);
          byId.set(w.healthKitUUID, w);
          added++;
        } else {
          const merged = { ...w };
          for (const key of ['activeEnergyKcal', 'distanceMeters', 'distanceTypeName', 'averageHeartRate', 'maxHeartRate', 'deviceName']) {
            if (merged[key] === null || merged[key] === undefined) merged[key] = existing[key];
          }
          if (!merged.heartRateSamples.length) merged.heartRateSamples = existing.heartRateSamples;
          Object.assign(existing, merged);
          updated++;
        }
        fingerprint.set(fp, w.healthKitUUID);
        samples += w.heartRateSamples.length;
      }
      return { added, updated, skipped, total: added + updated, samples };
    },
    delete_imported_health() { state.healthWorkouts = []; return {}; },
    delete_all_data() {
      const fresh = defaultState();
      state.settings = fresh.settings; state.workoutPlans = []; state.calendarEvents = []; state.workoutSessions = [];
      state.nutritionPlans = []; state.nutritionDays = []; state.healthWorkouts = [];
      return {};
    },
  };

  function findPerformedExercise(exerciseId) {
    for (const session of state.workoutSessions) for (const exercise of session.exercises || []) if (exercise.id === exerciseId) return { session, exercise };
    return null;
  }

  async function handleAction(type, payload) {
    await ensureLoaded();
    const fn = ACTIONS[type];
    if (!fn) fail('Azione non riconosciuta.');
    const before = clone(state);
    try {
      const result = fn(payload || {}) || {};
      await persist();
      return result;
    } catch (err) {
      state = before;
      throw err;
    }
  }

  // MARK: Backup JSON

  function toBackupDTO() {
    const events = state.calendarEvents.map(e => ({
      id: e.id, date: localMidnightISO(e.date), time: e.time ? localDateTimeISO(e.date, e.time) : null,
      kindRaw: e.kindRaw, planID: e.planID || null, planNameSnapshot: e.planNameSnapshot || '',
      sessionID: e.sessionID || null, notes: e.notes || '', createdAt: e.createdAt, updatedAt: e.updatedAt,
    }));
    const days = state.nutritionDays.map(d => ({
      dayKey: d.dayKey, date: localMidnightISO(d.date), planID: d.planID || null, planNameSnapshot: d.planNameSnapshot || '',
      createdAt: d.createdAt, updatedAt: d.updatedAt,
      plannedMeals: sortedByOrder(d.plannedMeals), consumedMeals: sortedByOrder(d.consumedMeals),
    }));
    const settings = state.settings;
    return {
      schemaVersion: 1, app: 'Forma', exportedAt: nowISO(),
      settings: { dailyCalorieGoal: settings.dailyCalorieGoal, dailyProteinGoal: settings.dailyProteinGoal, dailyCarbGoal: settings.dailyCarbGoal, dailyFatGoal: settings.dailyFatGoal, updatedAt: settings.updatedAt },
      workoutPlans: state.workoutPlans, workoutSessions: state.workoutSessions, calendarEvents: events,
      nutritionPlans: state.nutritionPlans, nutritionDays: days, healthWorkouts: state.healthWorkouts,
    };
  }

  async function importBackup(rawText) {
    let data;
    try { data = JSON.parse(rawText); } catch (err) { fail('Il file non è un backup JSON valido: ' + err.message); }
    if (!data || typeof data !== 'object' || Array.isArray(data)) fail('Il file non è un backup JSON valido di Forma.');
    if (data.schemaVersion !== 1) fail(data.schemaVersion === undefined ? 'Il file non è un backup di Forma (manca schemaVersion). Per i dati Apple Salute usa «Importa file Apple Salute» con export.zip o export.xml.' : `Schema del backup non supportato (versione ${data.schemaVersion}). Versione supportata: 1.`);
    for (const key of ['workoutPlans', 'workoutSessions', 'calendarEvents', 'nutritionPlans', 'nutritionDays', 'healthWorkouts']) {
      if (!(key in data)) fail(`Backup non valido: manca '${key}'. Un backup completo di Forma deve contenere tutte le sezioni.`);
      if (!Array.isArray(data[key])) fail(`Backup non valido: '${key}' deve essere una lista.`);
      if (data[key].some(item => !item || typeof item !== 'object' || Array.isArray(item))) fail(`Backup non valido: '${key}' contiene elementi non validi.`);
    }
    if (data.settings !== undefined && data.settings !== null && (typeof data.settings !== 'object' || Array.isArray(data.settings))) fail("Backup non valido: 'settings' deve essere un oggetto.");
    const unique = (values, label) => { const seen = new Set(); for (const value of values) { const text = clean(value); if (!text) continue; if (seen.has(text)) fail(`Backup non valido: ${label} duplicati.`); seen.add(text); } };
    unique(data.workoutPlans.map(p => p.id), 'identificativi scheda');
    unique(data.workoutSessions.map(s => s.id), 'identificativi sessione');
    unique(data.calendarEvents.map(e => e.id), 'identificativi evento');
    unique(data.nutritionPlans.map(p => p.id), 'identificativi piano alimentare');
    unique(data.nutritionDays.map(d => d.dayKey), 'giornate alimentari');
    unique(data.healthWorkouts.map(w => w.healthKitUUID), 'allenamenti Apple Salute');
    if (data.healthWorkouts.some(w => !clean(w.healthKitUUID))) fail('Backup non valido: allenamento Apple Salute senza identificativo HealthKit.');
    const fresh = defaultState();
    const bSettings = data.settings || {};
    fresh.settings.dailyCalorieGoal = num(bSettings.dailyCalorieGoal, 0, 0);
    fresh.settings.dailyProteinGoal = num(bSettings.dailyProteinGoal, 0, 0);
    fresh.settings.dailyCarbGoal = num(bSettings.dailyCarbGoal, 0, 0);
    fresh.settings.dailyFatGoal = num(bSettings.dailyFatGoal, 0, 0);
    fresh.settings.updatedAt = normalizeISO(bSettings.updatedAt);
    fresh.workoutPlans = (data.workoutPlans || []).map(p => ({
      id: clean(p.id) || uid(), name: clean(p.name) || 'Scheda senza nome', planDescription: clean(p.planDescription), notes: clean(p.notes),
      createdAt: normalizeISO(p.createdAt), updatedAt: normalizeISO(p.updatedAt),
      exercises: (p.exercises || []).map((ex, i) => ({
        id: clean(ex.id) || uid(), name: clean(ex.name) || 'Esercizio', exerciseDescription: clean(ex.exerciseDescription),
        muscleGroupRaw: muscle(ex.muscleGroupRaw), targetSets: intv(ex.targetSets, 3, 1, 20), targetReps: intv(ex.targetReps, 10, 1, 200),
        targetWeight: num(ex.targetWeight, 0, 0), restSeconds: intv(ex.restSeconds, 60, 0, 3600), notes: clean(ex.notes), orderIndex: intv(ex.orderIndex, i),
      })),
    }));
    fresh.workoutSessions = (data.workoutSessions || []).map(s => ({
      id: clean(s.id) || uid(), planID: clean(s.planID) || null, planNameSnapshot: clean(s.planNameSnapshot), eventID: clean(s.eventID) || null,
      startDate: normalizeISO(s.startDate), completedAt: s.completedAt ? normalizeISO(s.completedAt) : null, notes: clean(s.notes),
      exercises: (s.exercises || []).map((ex, i) => ({
        id: clean(ex.id) || uid(), name: clean(ex.name) || 'Esercizio', muscleGroupRaw: muscle(ex.muscleGroupRaw), exerciseDescription: clean(ex.exerciseDescription),
        notes: clean(ex.notes), restSeconds: intv(ex.restSeconds, 60, 0, 3600), targetSets: intv(ex.targetSets, 3, 1, 20), targetReps: intv(ex.targetReps, 10, 1, 200),
        targetWeight: num(ex.targetWeight, 0, 0), orderIndex: intv(ex.orderIndex, i), isCompleted: asBool(ex.isCompleted),
        sets: (ex.sets || []).map(st => ({ id: clean(st.id) || uid(), setNumber: intv(st.setNumber, 1, 1), reps: intv(st.reps, 0, 0), weight: num(st.weight, 0, 0), isCompleted: asBool(st.isCompleted) })),
      })),
    }));
    fresh.calendarEvents = (data.calendarEvents || []).map(e => {
      const kind = ['scheduled', 'completed', 'skipped', 'rest'].includes(e.kindRaw) ? e.kindRaw : 'scheduled';
      return {
        id: clean(e.id) || uid(), date: isoLocalDate(e.date) || todayStr(), time: e.time ? isoLocalTime(e.time) : null, kindRaw: kind,
        planID: clean(e.planID) || null, planNameSnapshot: clean(e.planNameSnapshot), sessionID: clean(e.sessionID) || null,
        notes: clean(e.notes), createdAt: normalizeISO(e.createdAt), updatedAt: normalizeISO(e.updatedAt),
      };
    });
    fresh.nutritionPlans = (data.nutritionPlans || []).map(p => ({
      id: clean(p.id) || uid(), name: clean(p.name) || 'Piano senza nome', planDescription: clean(p.planDescription), notes: clean(p.notes),
      createdAt: normalizeISO(p.createdAt), updatedAt: normalizeISO(p.updatedAt),
      meals: (p.meals || []).map((m, mi) => ({
        id: clean(m.id) || uid(), name: clean(m.name) || 'Pasto', notes: clean(m.notes), orderIndex: intv(m.orderIndex, mi),
        items: (m.items || []).map((it, ii) => ({
          id: clean(it.id) || uid(), name: clean(it.name), quantity: num(it.quantity, 0), unit: clean(it.unit) || 'g',
          calories: num(it.calories, 0, 0), protein: num(it.protein, 0, 0), carbs: num(it.carbs, 0, 0), fat: num(it.fat, 0, 0), notes: clean(it.notes), orderIndex: intv(it.orderIndex, ii),
        })),
      })),
    }));
    fresh.nutritionDays = (data.nutritionDays || []).map(d => {
      const date = isoLocalDate(d.date) || todayStr();
      return {
        dayKey: clean(d.dayKey) || date, date, planID: clean(d.planID) || null, planNameSnapshot: clean(d.planNameSnapshot),
        createdAt: normalizeISO(d.createdAt), updatedAt: normalizeISO(d.updatedAt),
        plannedMeals: (d.plannedMeals || []).map((m, mi) => ({
          id: clean(m.id) || uid(), name: clean(m.name) || 'Pasto', notes: clean(m.notes), orderIndex: intv(m.orderIndex, mi),
          items: (m.items || []).map((it, ii) => ({ id: clean(it.id) || uid(), name: clean(it.name), quantity: num(it.quantity, 0), unit: clean(it.unit) || 'g', calories: num(it.calories, 0, 0), protein: num(it.protein, 0, 0), carbs: num(it.carbs, 0, 0), fat: num(it.fat, 0, 0), notes: clean(it.notes), orderIndex: intv(it.orderIndex, ii) })),
        })),
        consumedMeals: (d.consumedMeals || []).map((m, mi) => ({
          id: clean(m.id) || uid(), name: clean(m.name) || 'Pasto', notes: clean(m.notes), orderIndex: intv(m.orderIndex, mi),
          plannedMealID: clean(m.plannedMealID) || null, consumedAt: normalizeISO(m.consumedAt),
          items: (m.items || []).map((it, ii) => ({ id: clean(it.id) || uid(), name: clean(it.name), quantity: num(it.quantity, 0), unit: clean(it.unit) || 'g', calories: num(it.calories, 0, 0), protein: num(it.protein, 0, 0), carbs: num(it.carbs, 0, 0), fat: num(it.fat, 0, 0), notes: clean(it.notes), orderIndex: intv(it.orderIndex, ii) })),
        })),
      };
    });
    fresh.healthWorkouts = (data.healthWorkouts || []).map(w => ({
      healthKitUUID: clean(w.healthKitUUID) || uid(), activityTypeRaw: intv(w.activityTypeRaw, 0), activityName: clean(w.activityName) || 'Allenamento',
      symbolName: clean(w.symbolName) || 'figure.mixed.cardio', startDate: normalizeISO(w.startDate), endDate: normalizeISO(w.endDate),
      durationSeconds: num(w.durationSeconds, 0, 0), activeEnergyKcal: w.activeEnergyKcal === null || w.activeEnergyKcal === undefined ? null : num(w.activeEnergyKcal, 0),
      distanceMeters: w.distanceMeters === null || w.distanceMeters === undefined ? null : num(w.distanceMeters, 0),
      distanceTypeName: clean(w.distanceTypeName) || null, averageHeartRate: w.averageHeartRate === null || w.averageHeartRate === undefined ? null : num(w.averageHeartRate, 0),
      maxHeartRate: w.maxHeartRate === null || w.maxHeartRate === undefined ? null : num(w.maxHeartRate, 0),
      sourceName: clean(w.sourceName), sourceBundleID: clean(w.sourceBundleID), deviceName: clean(w.deviceName) || null, importedAt: normalizeISO(w.importedAt),
      heartRateSamples: (w.heartRateSamples || []).map(s => ({ id: clean(s.id) || uid(), timestamp: normalizeISO(s.timestamp), bpm: num(s.bpm, 0, 0) })),
    }));
    const beforeImport = state;
    state = sanitizeState(fresh);
    try { await persist(); } catch (err) { state = beforeImport; throw err; }
    return {
      workoutPlans: fresh.workoutPlans.length, workoutSessions: fresh.workoutSessions.length, calendarEvents: fresh.calendarEvents.length,
      nutritionPlans: fresh.nutritionPlans.length, nutritionDays: fresh.nutritionDays.length, healthWorkouts: fresh.healthWorkouts.length,
    };
  }

  // MARK: Export CSV / JSON (stile server)

  function csvEscape(value) {
    let s = value === null || value === undefined ? '' : String(value);
    const stripped = s.replace(/^[ \t\r\n\v\f]+/, '');
    if (/^[=+\-@]/.test(stripped) && !/^-\d+(,\d+)?$/.test(stripped)) s = "'" + s;
    return /[";\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  }
  function csvBytes(rows) {
    const text = rows.map(row => row.map(csvEscape).join(';')).join('\r\n') + '\r\n';
    const body = new TextEncoder().encode(text);
    const out = new Uint8Array(body.length + 3);
    out.set([0xEF, 0xBB, 0xBF], 0); out.set(body, 3);
    return out;
  }
  function ncell(v, digits = 1) {
    if (v === null || v === undefined) return '';
    const n = Number(v); if (!Number.isFinite(n)) return '';
    let s = n.toFixed(digits); if (s.includes('.')) s = s.replace(/0+$/, '').replace(/\.$/, '');
    return s.replace('.', ',');
  }
  function yesno(v) { return v ? 'Sì' : 'No'; }
  function fileDt(iso) { const d = new Date(iso); return Number.isNaN(d.getTime()) ? '' : `${ymd(d)} ${isoLocalTime(iso)}`; }
  function makeTables() {
    const snap = clone(state);
    const all = [];
    const wplans = [['Scheda', 'Descrizione_scheda', 'Note_scheda', 'Esercizio', 'Gruppo_muscolare', 'Descrizione_esercizio', 'Serie', 'Ripetizioni', 'Peso_kg', 'Recupero_secondi', 'Note_esercizio']];
    for (const p of snap.workoutPlans) { const exs = sortedByOrder(p.exercises); if (!exs.length) wplans.push([p.name, p.planDescription, p.notes, '', '', '', '', '', '', '', '']); for (const e of exs) wplans.push([p.name, p.planDescription, p.notes, e.name, e.muscleGroupRaw, e.exerciseDescription, e.targetSets, e.targetReps, ncell(e.targetWeight, 2), e.restSeconds, e.notes]); }
    all.push(['workoutPlans', 'Schede_allenamento', wplans]);
    const wh = [['ID_sessione', 'Data', 'Ora_inizio', 'Ora_fine', 'Durata_min', 'Scheda', 'Esercizio', 'Gruppo_muscolare', 'Numero_serie', 'Ripetizioni', 'Peso_kg', 'Volume_kg', 'Serie_completata', 'Note_sessione', 'Note_esercizio']];
    for (const s of completedSessionsList(snap.workoutSessions).sort((a, b) => b._startMs - a._startMs)) {
      const exs = [...(s.exercises || [])].sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0));
      if (!exs.length) wh.push([s.id, isoLocalDate(s.startDate), isoLocalTime(s.startDate), isoLocalTime(s.completedAt), ncell(s._duration / 60, 2), s.planNameSnapshot, '', '', '', '', '', '', '', s.notes, '']);
      for (const e of exs) {
        const sets = [...(e.sets || [])].sort((a, b) => a.setNumber - b.setNumber);
        if (!sets.length) wh.push([s.id, isoLocalDate(s.startDate), isoLocalTime(s.startDate), isoLocalTime(s.completedAt), ncell(s._duration / 60, 2), s.planNameSnapshot, e.name, e.muscleGroupRaw, '', '', '', '', '', s.notes, e.notes]);
        for (const st of sets) wh.push([s.id, isoLocalDate(s.startDate), isoLocalTime(s.startDate), isoLocalTime(s.completedAt), ncell(s._duration / 60, 2), s.planNameSnapshot, e.name, e.muscleGroupRaw, st.setNumber, Math.max(0, st.reps || 0), ncell(st.weight, 2), st.isCompleted ? ncell(setVolume(st), 2) : '', yesno(st.isCompleted), s.notes, e.notes]);
      }
    }
    all.push(['workoutHistory', 'Storico_allenamenti', wh]);
    const hs = [['ID_HealthKit', 'Tipo_attivita', 'Codice_tipo', 'Inizio', 'Fine', 'Durata_min', 'Calorie_attive_kcal', 'Distanza_m', 'Tipo_distanza', 'FC_media_bpm', 'FC_massima_bpm', 'Campioni_FC', 'Fonte', 'Bundle_fonte', 'Dispositivo', 'Importato_il']];
    for (const w of snap.healthWorkouts) hs.push([w.healthKitUUID, w.activityName, w.activityTypeRaw, fileDt(w.startDate), fileDt(w.endDate), ncell((w.durationSeconds || 0) / 60, 2), ncell(w.activeEnergyKcal), ncell(w.distanceMeters), w.distanceTypeName || '', ncell(w.averageHeartRate), ncell(w.maxHeartRate), (w.heartRateSamples || []).length, w.sourceName || '', w.sourceBundleID || '', w.deviceName || '', fileDt(w.importedAt)]);
    all.push(['healthWorkouts', 'Apple_Salute_allenamenti', hs]);
    const hsample = [['ID_HealthKit', 'Tipo_attivita', 'Inizio_allenamento', 'Timestamp_campione', 'Frequenza_cardiaca_bpm']];
    for (const w of snap.healthWorkouts) for (const s of [...(w.heartRateSamples || [])].sort((a, b) => new Date(a.timestamp) - new Date(b.timestamp))) hsample.push([w.healthKitUUID, w.activityName, fileDt(w.startDate), fileDt(s.timestamp), ncell(s.bpm)]);
    all.push(['healthSamples', 'Apple_Salute_frequenza_cardiaca', hsample]);
    const np = [['Piano', 'Descrizione_piano', 'Note_piano', 'Pasto', 'Note_pasto', 'Alimento', 'Quantita', 'Unita', 'Calorie_kcal', 'Proteine_g', 'Carboidrati_g', 'Grassi_g', 'Note_alimento']];
    for (const p of snap.nutritionPlans) { const meals = sortedByOrder(p.meals); if (!meals.length) np.push([p.name, p.planDescription, p.notes, '', '', '', '', '', '', '', '', '', '']); for (const m of meals) { const items = sortedByOrder(m.items); if (!items.length) np.push([p.name, p.planDescription, p.notes, m.name, m.notes, '', '', '', '', '', '', '', '']); for (const it of items) np.push([p.name, p.planDescription, p.notes, m.name, m.notes, it.name, ncell(it.quantity, 2), it.unit, ncell(it.calories), ncell(it.protein), ncell(it.carbs), ncell(it.fat), it.notes]); } }
    all.push(['nutritionPlans', 'Piani_alimentari', np]);
    const nh = [['Data', 'Pasto', 'Origine', 'Collegato_a_pasto_previsto', 'Alimento', 'Quantita', 'Unita', 'Calorie_kcal', 'Proteine_g', 'Carboidrati_g', 'Grassi_g', 'Note_alimento', 'Note_pasto']];
    for (const d of snap.nutritionDays) {
      const pids = new Set((d.plannedMeals || []).map(m => m.id));
      for (const m of sortedByOrder(d.consumedMeals)) {
        const linked = !!m.plannedMealID && pids.has(m.plannedMealID);
        const items = sortedByOrder(m.items);
        if (!items.length) nh.push([d.date, m.name, linked ? 'Da piano' : 'Extra', yesno(linked), '', '', '', '', '', '', '', '', m.notes]);
        for (const it of items) nh.push([d.date, m.name, linked ? 'Da piano' : 'Extra', yesno(linked), it.name, ncell(it.quantity, 2), it.unit, ncell(it.calories), ncell(it.protein), ncell(it.carbs), ncell(it.fat), it.notes, m.notes]);
      }
    }
    all.push(['nutritionHistory', 'Storico_alimentazione', nh]);

    const range = { start: earliestDate(snap) || todayStr(), end: addDays(todayStr(), 1) };
    const tr = trainingSummary(snap.workoutSessions, snap.calendarEvents, snap.healthWorkouts, range);
    const he = healthSummary(snap.healthWorkouts, range);
    const st = [['Periodo', 'Inizio', 'Fine', 'Allenamenti_in_app', 'Durata_in_app_min', 'Volume_in_app_kg', 'Allenamenti_Apple_Watch', 'Durata_Apple_Salute_min']];
    for (const b of tr.buckets) st.push([b.label, b.start, addDays(b.end, -1), b.appCount, ncell(b.appDuration / 60, 2), b.volume > 0 ? ncell(b.volume) : '', b.healthCount, ncell(b.healthDuration / 60, 2)]);
    st.push(['TOTALE', range.start, addDays(range.end, -1), tr.sessions.length, ncell(tr.totalDuration / 60, 2), tr.hasVolumeData ? ncell(tr.totalVolume) : '', tr.healthCount, ncell(tr.healthDuration / 60, 2)]);
    st.push([]); st.push(['Riepilogo', 'Valore']); st.push(['Periodo statistica', `${range.start} – ${addDays(range.end, -1)}`]);
    st.push(['Eventi completati', tr.completedEvents]); st.push(['Eventi programmati (non ancora completati)', tr.pendingEvents]); st.push(['Eventi saltati', tr.skippedEvents]); st.push(['Eventi totali', tr.totalEvents]);
    st.push(['Aderenza al piano (%)', tr.adherence !== null ? ncell(tr.adherence * 100) : '']); st.push(['Serie completate', tr.completedSets]); st.push(['Ripetizioni totali', tr.totalReps]);
    st.push(['Volume totale (kg)', tr.hasVolumeData ? ncell(tr.totalVolume) : '']); st.push(['Durata allenamenti in app (min)', ncell(tr.totalDuration / 60, 2)]);
    st.push(['Allenamenti Apple Salute', he.totalCount]); st.push(['Durata Apple Salute (min)', ncell(he.totalDuration / 60, 2)]);
    st.push(['Calorie attive Apple Salute (kcal)', he.activeEnergyCount ? ncell(he.totalActiveEnergy) : '']); st.push(['Distanza Apple Salute (m)', he.distanceCount ? ncell(he.totalDistanceMeters) : '']);
    st.push(['Frequenza cardiaca media Apple Salute (bpm)', ncell(he.averageHeartRate)]);
    all.push(['statsTraining', 'Statistiche_allenamento', st]);

    const se = [['Esercizio', 'Data', 'Scheda', 'Serie_completate', 'Ripetizioni_totali', 'Carico_massimo_kg', 'Volume_kg']];
    for (const h of exerciseHistories(snap.workoutSessions)) for (const p of h.points) se.push([h.name, p.dateDay, p.planName, p.sets, p.totalReps, ncell(p.maxWeight, 2), ncell(p.volume, 2)]);
    all.push(['statsExercises', 'Statistiche_esercizi', se]);

    const nu = nutritionSummary(snap.nutritionDays, range);
    const sn = [['Riepilogo', 'Valore']];
    sn.push(['Periodo statistica', `${range.start} – ${addDays(range.end, -1)}`]); sn.push(['Giorni registrati', nu.recordedDayCount]);
    sn.push(['Media giornaliera calorie (kcal)', ncell(nu.dailyAverage.calories)]); sn.push(['Media giornaliera proteine (g)', ncell(nu.dailyAverage.protein)]);
    sn.push(['Media giornaliera carboidrati (g)', ncell(nu.dailyAverage.carbs)]); sn.push(['Media giornaliera grassi (g)', ncell(nu.dailyAverage.fat)]);
    sn.push(['Pasti previsti', nu.plannedMeals]); sn.push(['Pasti previsti consumati', nu.plannedConsumed]); sn.push(['Aderenza pasti previsti (%)', nu.adherence !== null ? ncell(nu.adherence * 100) : '']); sn.push(['Pasti consumati fuori piano', nu.unplannedMeals]);
    sn.push([]); sn.push(['Data', 'Calorie_kcal', 'Proteine_g', 'Carboidrati_g', 'Grassi_g', 'Pasti_registrati', 'Pasti_previsti', 'Pasti_previsti_consumati', 'Pasti_fuori_piano']);
    for (const d of nu.daily) sn.push([d.date, ncell(d.totals.calories), ncell(d.totals.protein), ncell(d.totals.carbs), ncell(d.totals.fat), d.recordedMealCount, d.plannedMealCount, d.plannedConsumedCount, d.unplannedMealCount]);
    all.push(['statsNutrition', 'Statistiche_alimentazione', sn]);
    return all;
  }

  function earliestDate(snap) {
    const dates = [];
    for (const s of snap.workoutSessions) if (s.completedAt) { const d = isoLocalDate(s.startDate); if (d) dates.push(d); }
    for (const e of snap.calendarEvents) dates.push(e.date);
    for (const d of snap.nutritionDays) dates.push(d.date);
    for (const w of snap.healthWorkouts) { const d = isoLocalDate(w.startDate); if (d) dates.push(d); }
    const past = dates.filter(d => d <= todayStr());
    return past.length ? past.sort()[0] : null;
  }

  // ZIP minimale (metodo store) per i CSV multipli
  const CRC_TABLE = (() => {
    const t = new Uint32Array(256);
    for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1); t[n] = c >>> 0; }
    return t;
  })();
  function crc32(bytes) { let c = 0xFFFFFFFF; for (let i = 0; i < bytes.length; i++) c = CRC_TABLE[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; }
  function makeZip(files) {
    const enc = new TextEncoder(); const chunks = []; const central = []; let offset = 0;
    const u16 = n => [n & 255, (n >>> 8) & 255];
    const u32 = n => [n & 255, (n >>> 8) & 255, (n >>> 16) & 255, (n >>> 24) & 255];
    const now = new Date(); const dosTime = (now.getHours() << 11) | (now.getMinutes() << 5) | (now.getSeconds() >> 1);
    const dosDate = ((Math.max(1980, now.getFullYear()) - 1980) << 9) | ((now.getMonth() + 1) << 5) | now.getDate();
    for (const f of files) {
      const nameBytes = enc.encode(f.name); const data = f.bytes; const crc = crc32(data);
      const local = new Uint8Array([...u32(0x04034b50), ...u16(20), ...u16(0x0800), ...u16(0), ...u16(dosTime), ...u16(dosDate), ...u32(crc), ...u32(data.length), ...u32(data.length), ...u16(nameBytes.length), ...u16(0)]);
      chunks.push(local, nameBytes, data);
      central.push({ nameBytes, crc, size: data.length, offset });
      offset += local.length + nameBytes.length + data.length;
    }
    const centralParts = []; let centralSize = 0;
    for (const c of central) {
      const header = new Uint8Array([...u32(0x02014b50), ...u16(20), ...u16(20), ...u16(0x0800), ...u16(0), ...u16(dosTime), ...u16(dosDate), ...u32(c.crc), ...u32(c.size), ...u32(c.size), ...u16(c.nameBytes.length), ...u16(0), ...u16(0), ...u16(0), ...u16(0), ...u32(0), ...u32(c.offset)]);
      centralParts.push(header, c.nameBytes); centralSize += header.length + c.nameBytes.length;
    }
    const eocd = new Uint8Array([...u32(0x06054b50), ...u16(0), ...u16(0), ...u16(central.length), ...u16(central.length), ...u32(centralSize), ...u32(offset), ...u16(0)]);
    const all = [...chunks, ...centralParts, eocd];
    const total = all.reduce((a, b) => a + b.length, 0); const out = new Uint8Array(total); let pos = 0;
    for (const part of all) { out.set(part, pos); pos += part.length; }
    return out;
  }

  function exportJSON() {
    const data = new TextEncoder().encode(JSON.stringify(toBackupDTO(), null, 2));
    return [data, `Forma_Backup_${stampNow()}.json`, 'application/json; charset=utf-8'];
  }
  function exportCSV(content) {
    const stamp = stampNow(); const tables = makeTables();
    const pick = (keys) => tables.filter(t => keys.includes(t[0]));
    const single = (key) => pick([key]);
    let chosen;
    if (content === 'complete') chosen = tables;
    else if (content === 'healthWorkouts') chosen = pick(['healthWorkouts', 'healthSamples']);
    else if (content === 'statistics') chosen = pick(['statsTraining', 'statsExercises', 'statsNutrition']);
    else chosen = single(content);
    const files = chosen.map(t => ({ name: `Forma_${t[1]}_${stamp}.csv`, bytes: csvBytes(t[2]) }));
    if (files.length === 1) return [files[0].bytes, files[0].name, 'text/csv; charset=utf-8'];
    return [makeZip(files), `Forma_CSV_${stamp}.zip`, 'application/zip'];
  }

  // MARK: Router locale

  function jsonResponse(obj, status = 200) {
    return new Response(JSON.stringify(obj), { status, headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' } });
  }
  function errorResponse(message, status = 400) { return jsonResponse({ ok: false, error: message }, status); }

  async function handleLocal(url, init) {
    const method = (init && init.method) || 'GET';
    try {
      if (url.pathname === '/api/bootstrap') return jsonResponse(await publicSnapshot());
      if (url.pathname === '/api/action' && method === 'POST') {
        let body;
        try { body = JSON.parse(init.body || '{}'); } catch (err) { return errorResponse('Richiesta non valida.'); }
        const result = await handleAction(body.type, body.payload || {});
        return jsonResponse({ ok: true, result });
      }
      if (url.pathname === '/api/import' && method === 'POST') {
        await ensureLoaded();
        const result = await importBackup(typeof init.body === 'string' ? init.body : await new Response(init.body).text());
        return jsonResponse({ ok: true, result });
      }
      if (url.pathname === '/api/export' && method === 'GET') {
        await ensureLoaded();
        const format = (url.searchParams.get('format') || 'pdf').toLowerCase();
        const content = url.searchParams.get('content') || 'complete';
        let result;
        if (format === 'json') result = exportJSON();
        else if (format === 'csv') result = exportCSV(content);
        else if (format === 'pdf') {
          if (!window.LocalPDF || typeof window.LocalPDF.build !== 'function') fail('Generazione PDF non disponibile in questa modalità.');
          result = await window.LocalPDF.build(clone(state), content);
        } else fail('Formato di esportazione non valido.');
        const [bytes, filename, mime] = result;
        const blob = new Blob([bytes], { type: 'application/octet-stream' });
        return new Response(blob, { status: 200, headers: { 'Content-Type': 'application/octet-stream', 'X-Filename': filename, 'X-Original-Type': mime || '', 'Cache-Control': 'no-store' } });
      }
      if (url.pathname === '/api/shutdown' && method === 'POST') return jsonResponse({ ok: true });
      return errorResponse('Endpoint non trovato.', 404);
    } catch (err) {
      return errorResponse(err && err.message ? err.message : 'Operazione non riuscita.', err && err.status ? err.status : 400);
    }
  }

  // MARK: Rilevamento modalità (server Python locale vs backend nel browser)

  let modePromise = null;
  function detectMode() {
    if (!realFetch) return Promise.resolve(false);
    if (!modePromise) {
      modePromise = (async () => {
        try {
          const res = await realFetch('/api/ping', { cache: 'no-store' });
          if (!res.ok) return false;
          const type = res.headers.get('content-type') || '';
          if (!type.includes('application/json')) return false;
          const data = await res.json();
          return data && data.app === 'FormaWeb';
        } catch (err) { return false; }
      })();
    }
    return modePromise;
  }

  window.FormaWebMode = { isStatic: () => detectMode().then(ok => !ok) };

  if (realFetch) {
    window.fetch = async function (input, init) {
      let urlString;
      if (typeof input === 'string') urlString = input;
      else if (input && typeof input.url === 'string') urlString = input.url;
      else urlString = String(input);
      let url;
      try { url = new URL(urlString, location.href); } catch (err) { return realFetch(input, init); }
      if (url.origin !== location.origin || !url.pathname.startsWith('/api/')) return realFetch(input, init);
      const serverMode = await detectMode();
      if (serverMode) return realFetch(input, init);
      return handleLocal(url, init || {});
    };
  }
})();
