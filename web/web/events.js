/* FormaWeb — eventi, azioni, avvio */

function clampNum(v, min, max) { return Math.min(max, Math.max(min, v)); }

// MARK: Riconoscimento alimento da foto

let foodCameraStream = null;

function releaseFoodCameraStream() {
  if (foodCameraStream) {
    try { foodCameraStream.getTracks().forEach(track => { try { track.stop(); } catch (err) {} }); } catch (err) {}
    foodCameraStream = null;
  }
  const video = document.getElementById('food-camera-video');
  if (video) { try { video.srcObject = null; } catch (err) {} }
}

function foodPhotoModal() {
  const modal = topModal();
  return modal && modal.type === 'foodPhoto' ? modal : null;
}

function defaultFoodMealName() {
  const hour = new Date().getHours();
  if (hour < 11) return 'Colazione';
  if (hour < 15) return 'Pranzo';
  if (hour < 18) return 'Spuntino';
  return 'Cena';
}

function foodCameraErrorMessage(err) {
  const name = err && err.name ? err.name : '';
  if (name === 'NotAllowedError' || name === 'PermissionDeniedError' || name === 'SecurityError') {
    return 'Permesso fotocamera negato o bloccato dal browser. Consenti l\'accesso alla fotocamera nelle impostazioni del sito oppure scegli una foto dalla galleria.';
  }
  if (name === 'NotFoundError' || name === 'DevicesNotFoundError' || name === 'OverconstrainedError') {
    return 'Nessuna fotocamera disponibile su questo dispositivo. Puoi scegliere una foto dalla galleria.';
  }
  if (name === 'NotReadableError' || name === 'TrackStartError' || name === 'AbortError') {
    return 'La fotocamera è occupata da un\'altra applicazione o non è avviabile. Chiudila e riprova, oppure scegli una foto dalla galleria.';
  }
  return `Impossibile avviare la fotocamera${err && err.message ? `: ${err.message}` : ''}. Puoi scegliere una foto dalla galleria.`;
}

async function startFoodCamera(modal) {
  if (!modal || modal._closed) return;
  releaseFoodCameraStream();
  modal.step = 'camera';
  modal.cameraReady = false;
  modal.cameraError = '';
  modal.loadingPhase = 'loading';
  renderModals();
  const media = navigator.mediaDevices;
  if (!media || typeof media.getUserMedia !== 'function') {
    modal.cameraError = 'Fotocamera non disponibile in questo browser o contesto non sicuro (serve HTTPS oppure localhost). Puoi scegliere una foto dalla galleria.';
    renderModals();
    return;
  }
  let stream = null;
  try {
    try {
      stream = await media.getUserMedia({ video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 }, height: { ideal: 960 } }, audio: false });
    } catch (firstErr) {
      const retryable = firstErr && ['OverconstrainedError', 'NotFoundError', 'DevicesNotFoundError', 'TypeError'].includes(firstErr.name);
      if (!retryable) throw firstErr;
      stream = await media.getUserMedia({ video: true, audio: false });
    }
  } catch (err) {
    if (modal._closed) return;
    modal.cameraError = foodCameraErrorMessage(err);
    modal.cameraReady = false;
    renderModals();
    return;
  }
  if (modal._closed || topModal() !== modal || modal.step !== 'camera') {
    try { stream.getTracks().forEach(track => track.stop()); } catch (err) {}
    return;
  }
  foodCameraStream = stream;
  modal.cameraReady = true;
  modal.cameraError = '';
  renderModals();
  const video = document.getElementById('food-camera-video');
  if (video) {
    video.srcObject = stream;
    try { await video.play(); } catch (err) { /* l'autoplay può richiedere un gesto */ }
  }
}

function openFoodPhotoModal(dayKey, date, targetMeal) {
  releaseFoodCameraStream();
  const target = targetMeal && targetMeal.type === 'mealEdit' && targetMeal.draft ? targetMeal : null;
  const draftMealName = target ? (String(target.draft.name || '').trim() || defaultFoodMealName()) : null;
  const modal = {
    type: 'foodPhoto', dayKey: dayKey || (target && target.dayKey) || todayStr(), date: date || (target && target.date) || dayKey || todayStr(),
    step: 'camera', cameraReady: false, cameraError: '', loadingPhase: 'loading',
    photo: null, results: null, selectedIndex: 0, manualId: '', quantity: 100,
    mealName: draftMealName || defaultFoodMealName(), addToDraft: !!target, targetMeal: target, draftMealName, override: null,
    busy: false, error: '', _closed: false,
  };
  modal.onClose = () => { modal._closed = true; releaseFoodCameraStream(); };
  openModal(modal);
  startFoodCamera(modal);
}

function loadFoodPhotoImage(dataUrl) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error('Immagine non valida o formato non supportato dal browser. Usa JPEG o PNG.'));
    img.src = dataUrl;
  });
}

function downscaleFoodImage(img, maxSide = 1280) {
  const width = img.naturalWidth || img.width;
  const height = img.naturalHeight || img.height;
  if (!width || !height) throw new Error('Immagine non valida.');
  const scale = Math.min(1, maxSide / Math.max(width, height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(width * scale));
  canvas.height = Math.max(1, Math.round(height * scale));
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Impossibile elaborare l\'immagine in questo browser.');
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
  return canvas.toDataURL('image/jpeg', 0.86);
}

function readFoodPhotoFile(file) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      URL.revokeObjectURL(url);
      try { resolve(downscaleFoodImage(img)); } catch (err) { reject(err); }
    };
    img.onerror = () => {
      URL.revokeObjectURL(url);
      reject(new Error('Impossibile leggere la foto. Formato non supportato dal browser (usa JPEG o PNG).'));
    };
    img.src = url;
  });
}

async function analyzeFoodPhoto(modal) {
  if (!modal || modal._closed) return;
  releaseFoodCameraStream();
  modal.step = 'analyzing';
  modal.loadingPhase = 'loading';
  modal.error = '';
  modal.results = null;
  modal.manualId = '';
  modal.override = null;
  modal.busy = false;
  renderModals();
  try {
    if (!window.FoodAI) throw new Error('Modulo di riconoscimento non caricato. Ricarica la pagina e riprova.');
    const img = await loadFoodPhotoImage(modal.photo);
    const results = await window.FoodAI.classifyImage(img, {
      onProgress: phase => {
        modal.loadingPhase = phase;
        const el = document.getElementById('food-photo-phase');
        if (el) el.textContent = phase === 'analyzing' ? 'Riconoscimento del piatto in corso.' : 'Caricamento dei modelli di riconoscimento (solo la prima volta).';
      },
    });
    if (modal._closed || !state.ui.modals.includes(modal)) return;
    if (!results || !results.length) throw new Error('Nessun alimento riconosciuto. Prova con un\'altra foto.');
    modal.results = results;
    modal.selectedIndex = 0;
    modal.manualId = '';
    modal.override = null;
    modal.quantity = Math.max(1, Math.round(results[0].portion || 100));
    modal.mealName = modal.mealName || defaultFoodMealName();
    modal.step = 'result';
    renderModals();
  } catch (err) {
    if (modal._closed || !state.ui.modals.includes(modal)) return;
    modal.step = 'error';
    modal.error = err && err.message ? err.message : 'Riconoscimento non riuscito.';
    renderModals();
  }
}

async function captureFoodPhoto() {
  const modal = foodPhotoModal();
  if (!modal || modal.step !== 'camera' || modal.busy) return;
  const video = document.getElementById('food-camera-video');
  if (!video || !video.videoWidth || !video.videoHeight) {
    toast('Fotocamera non ancora pronta. Attendi un istante o scegli una foto dalla galleria.', 'error');
    return;
  }
  const maxSide = 1280;
  const scale = Math.min(1, maxSide / Math.max(video.videoWidth, video.videoHeight));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(video.videoWidth * scale));
  canvas.height = Math.max(1, Math.round(video.videoHeight * scale));
  const ctx = canvas.getContext('2d');
  if (!ctx) { toast('Impossibile acquisire la foto.', 'error'); return; }
  ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
  let dataUrl;
  try { dataUrl = canvas.toDataURL('image/jpeg', 0.86); } catch (err) { toast('Impossibile acquisire la foto.', 'error'); return; }
  releaseFoodCameraStream();
  modal.photo = dataUrl;
  await analyzeFoodPhoto(modal);
}

function findMealInDays(mealId, kind) {
  for (const day of D()?.nutritionDays || []) {
    const list = kind === 'consumed' ? day.consumedMeals || [] : day.plannedMeals || [];
    const meal = list.find(m => m.id === mealId);
    if (meal) return { day, meal };
  }
  return null;
}

function chooseWorkoutChart(chartId, index) {
  state.ui.chartSel[chartId] = index;
  render(true);
}

let audioContext = null;
function beep() {
  try {
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return;
    audioContext = audioContext || new Ctx();
    if (audioContext.state === 'suspended') audioContext.resume();
    const osc = audioContext.createOscillator();
    const gain = audioContext.createGain();
    osc.type = 'sine';
    osc.frequency.value = 880;
    gain.gain.value = 0.045;
    osc.connect(gain);
    gain.connect(audioContext.destination);
    osc.start();
    setTimeout(() => { try { osc.stop(); } catch (e) {} }, 260);
  } catch (e) {}
}

function scrollToId(id) {
  setTimeout(() => { const el = document.getElementById(id); if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' }); }, 60);
}

async function completeFromSkipped(eventId) {
  try {
    await apiAction('restore_event', { id: eventId });
    await apiAction('mark_event_completed', { id: eventId });
    await refresh();
    render(true);
    toast('Allenamento segnato come completato senza serie registrate.', 'success');
  } catch (err) {
    toast(err.message || 'Operazione non riuscita.', 'error');
  }
}

async function doExportDownload() {
  if (state.ui.exportBusy) return;
  const fmt = state.ui.exportFormat || 'pdf';
  const content = fmt === 'json' ? 'complete' : (state.ui.exportContent || 'complete');
  state.ui.exportBusy = true;
  render(true);
  try {
    const params = new URLSearchParams({ format: fmt, content, inline: '1' });
    const res = await fetch(`/api/export?${params.toString()}`, { cache: 'no-store' });
    if (!res.ok) {
      let msg = 'Esportazione non riuscita.';
      try { const j = await res.json(); if (j.error) msg = j.error; } catch (e) {}
      throw new Error(msg);
    }
    const blob = await res.blob();
    let filename = `Forma_${fmt}.${fmt === 'json' ? 'json' : fmt}`;
    const headerName = res.headers.get('X-Filename');
    if (headerName) filename = headerName;
    else {
      const cd = res.headers.get('Content-Disposition') || '';
      const match = cd.match(/filename="?([^";]+)"?/i);
      if (match) filename = match[1];
    }
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url; a.download = filename; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
    state.ui.exportBusy = false;
    render(true);
    toast(`File generato: ${filename}`, 'success');
  } catch (err) {
    state.ui.exportBusy = false;
    render(true);
    toast(err.message || 'Esportazione non riuscita.', 'error');
  }
}

async function importBackupText(text) {
  try {
    const res = await fetch('/api/import', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: text });
    let json = null;
    try { json = await res.json(); } catch (e) {}
    if (!res.ok || !json || json.ok === false) throw new Error(json?.error || 'Importazione non riuscita.');
    await refresh();
    state.ui.chartSel = {};
    state.ui.restTimer = null;
    state.ui.modals = [];
    const r = json.result || {};
    const msg = `Backup importato: ${r.workoutPlans || 0} schede · ${r.workoutSessions || 0} sessioni · ${r.calendarEvents || 0} eventi · ${r.nutritionPlans || 0} piani · ${r.nutritionDays || 0} giornate · ${r.healthWorkouts || 0} allenamenti Apple Watch.`;
    render(true);
    toast(msg, 'success');
  } catch (err) {
    toast(err.message || 'Importazione non riuscita.', 'error');
  }
}

// MARK: Click

document.addEventListener('click', async (e) => {
  if (e.target && e.target.matches && e.target.matches('[data-act="backdrop"]')) {
    closeModal();
    return;
  }
  const pick = e.target.closest('[data-pick-chart]');
  if (pick) {
    chooseWorkoutChart(pick.dataset.pickChart, Number(pick.dataset.pickIndex));
    return;
  }
  const el = e.target.closest('[data-act]');
  if (!el) return;
  const act = el.dataset.act;
  if (el.disabled) return;

  try {
    switch (act) {
      case 'navTab': goTab(el.dataset.tab); break;
      case 'back': goBack(); break;
      case 'closeModal': closeModal(); break;
      case 'confirmModal': {
        const modal = topModal();
        if (modal && modal.type === 'confirm') {
          const fn = modal.onConfirm;
          state.ui.modals.pop();
          renderModals();
          if (typeof fn === 'function') await fn();
        }
        break;
      }
      case 'cycleTheme': cycleTheme(); break;
      case 'setWorkoutTab': state.ui.workoutTab = el.dataset.tab; render(); break;
      case 'setNutritionTab': state.ui.nutritionTab = el.dataset.tab; render(); break;
      case 'setProgressTab': state.ui.progressTab = el.dataset.tab; render(); break;
      case 'gotoTrainingCalendar': state.ui.tab = 'training'; state.ui.workoutTab = 'calendar'; state.ui.detail = null; render(); window.scrollTo(0, 0); break;
      case 'gotoProgress': state.ui.tab = 'progress'; state.ui.detail = null; render(); window.scrollTo(0, 0); break;
      case 'gotoGoals': state.ui.tab = 'settings'; state.ui.detail = null; render(); scrollToId('goal-cal'); break;
      case 'gotoDashboardPrefs': state.ui.tab = 'settings'; state.ui.detail = null; render(); scrollToId('home-prefs'); break;
      case 'gotoHealthProgress': state.ui.tab = 'progress'; state.ui.progressTab = 'health'; state.ui.detail = null; render(); window.scrollTo(0, 0); break;
      case 'openExport': state.ui.detail = { type: 'export' }; state.ui.modals = []; render(); window.scrollTo(0, 0); break;
      case 'openPlan': openDetail({ type: 'plan', planId: el.dataset.id }); break;
      case 'openEvent': openDetail({ type: 'event', eventId: el.dataset.id }); break;
      case 'openSession': openDetail({ type: 'session', sessionId: el.dataset.id }); break;
      case 'openActive': openDetail({ type: 'active', sessionId: el.dataset.id }); break;
      case 'openHealthWorkout': openDetail({ type: 'healthWorkout', uuid: el.dataset.uuid }); break;
      case 'openNutritionPlan': openDetail({ type: 'nutritionPlan', planId: el.dataset.id }); break;
      case 'openDay': openDetail({ type: 'nutritionDay', dayKey: el.dataset.date }); break;
      case 'openExercise': {
        const range = resolveRange(state.ui.progressFilter);
        openDetail({ type: 'exercise', key: el.dataset.key, start: range.start, end: range.end });
        state.ui.exerciseMetric = 'maxWeight';
        state.ui.chartSel = {};
        render();
        break;
      }

      // Filtri periodo
      case 'setPeriod': state.ui.progressFilter.period = el.dataset.period; state.ui.chartSel = {}; render(true); break;
      case 'filterToday': {
        const t = todayStr();
        state.ui.progressFilter.anchor = t;
        if (state.ui.progressFilter.period === 'custom') { state.ui.progressFilter.customStart = t; state.ui.progressFilter.customEnd = t; }
        state.ui.chartSel = {}; render(true); break;
      }

      // Schede
      case 'newPlan': state.ui.planDraft = planToDraft(null); state.ui.detail = { type: 'planEditor', planId: null }; state.ui.modals = []; state.ui.tab = 'training'; render(); window.scrollTo(0, 0); break;
      case 'editPlan': {
        const plan = findPlan(el.dataset.id);
        if (plan) { state.ui.planDraft = planToDraft(plan); state.ui.detail = { type: 'planEditor', planId: plan.id }; state.ui.modals = []; render(); window.scrollTo(0, 0); }
        break;
      }
      case 'dupPlan': {
        const res = await runAction('duplicate_plan', { id: el.dataset.id }, { preserveScroll: true, toast: 'Scheda duplicata.' });
        break;
      }
      case 'delPlan': {
        const plan = findPlan(el.dataset.id);
        if (!plan) break;
        confirmModal({
          title: 'Eliminare la scheda?', message: `La scheda "${plan.name}" e i suoi esercizi verranno eliminati. Gli allenamenti già programmati o registrati restano nel calendario e nello storico con il nome della scheda.`, confirmLabel: 'Elimina scheda', danger: true,
          onConfirm: async () => {
            await runAction('delete_plan', { id: plan.id }, {
              preserveScroll: true, toast: 'Scheda eliminata.',
              after: () => { if (state.ui.detail?.type === 'plan' && state.ui.detail.planId === plan.id) { state.ui.detail = null; state.ui.workoutTab = 'plans'; state.ui.tab = 'training'; } },
            });
          },
        });
        break;
      }
      case 'schedulePlan': openModal({ type: 'eventEdit', eventId: null, planId: el.dataset.id, date: todayStr(), time: null, notes: '', lockPlan: true }); break;
      case 'setPlanGroupView': state.ui.planGroupView = el.dataset.value; render(true); break;
      case 'planExerciseAdd': openModal({ type: 'exerciseEdit', index: null, draft: newExerciseDraft() }); break;
      case 'planExerciseEdit': {
        const index = Number(el.dataset.index);
        const ex = state.ui.planDraft?.exercises?.[index];
        if (ex) openModal({ type: 'exerciseEdit', index, draft: deepClone(ex) });
        break;
      }
      case 'planExerciseDelete': {
        const index = Number(el.dataset.index);
        const draft = state.ui.planDraft;
        if (!draft || !draft.exercises[index]) break;
        confirmModal({
          title: 'Eliminare l\'esercizio?', message: `"${draft.exercises[index].name}" verrà rimosso dalla bozza della scheda.`, confirmLabel: 'Elimina esercizio', danger: true,
          onConfirm: () => { draft.exercises.splice(index, 1); render(true); },
        });
        break;
      }
      case 'planExerciseMove': {
        const index = Number(el.dataset.index);
        const dir = Number(el.dataset.dir);
        const arr = state.ui.planDraft?.exercises;
        const target = index + dir;
        if (arr && target >= 0 && target < arr.length) { [arr[index], arr[target]] = [arr[target], arr[index]]; render(true); }
        break;
      }

      // Calendario allenamenti
      case 'setCalMode': state.ui.calMode = el.dataset.mode; render(); break;
      case 'calPrev': {
        const sel = state.ui.selectedDate || todayStr();
        state.ui.selectedDate = state.ui.calMode === 'month' ? addMonths(startOfMonth(sel), -1) : state.ui.calMode === 'week' ? addDays(sel, -7) : addDays(sel, -1);
        render(); break;
      }
      case 'calNext': {
        const sel = state.ui.selectedDate || todayStr();
        state.ui.selectedDate = state.ui.calMode === 'month' ? addMonths(startOfMonth(sel), 1) : state.ui.calMode === 'week' ? addDays(sel, 7) : addDays(sel, 1);
        render(); break;
      }
      case 'calToday': state.ui.selectedDate = todayStr(); render(); break;
      case 'selectWorkoutDate': state.ui.selectedDate = el.dataset.date; render(); break;
      case 'selectDateOpenDay': state.ui.selectedDate = el.dataset.date; state.ui.calMode = 'day'; render(); window.scrollTo(0, 0); break;
      case 'newEvent': {
        const plans = D()?.workoutPlans || [];
        const date = el.dataset.date || (state.ui.tab === 'training' ? state.ui.selectedDate : todayStr()) || todayStr();
        openModal({ type: 'eventEdit', eventId: null, planId: plans[0]?.id || null, date, time: null, notes: '', lockPlan: false });
        break;
      }
      case 'editEvent': {
        const event = findEvent(el.dataset.id);
        if (event) openModal({ type: 'eventEdit', eventId: event.id, planId: event.planID, date: event.date, time: event.time, notes: event.notes || '', lockPlan: false });
        break;
      }
      case 'startEvent': {
        await runAction('start_session', { eventID: el.dataset.id }, {
          preserveScroll: false, toast: 'Allenamento avviato.',
          after: (res) => { state.ui.detail = { type: 'active', sessionId: res.sessionID }; state.ui.tab = 'training'; state.ui.restTimer = null; },
        });
        window.scrollTo(0, 0);
        break;
      }
      case 'completeEvent': {
        const event = findEvent(el.dataset.id);
        if (!event) break;
        confirmModal({
          title: 'Segnare l\'allenamento come completato?', message: 'L\'allenamento sarà segnato come completato senza serie registrate. Potrai aggiungere i dettagli in seguito con "Registra esecuzione".', confirmLabel: 'Segna come completato',
          onConfirm: async () => { await runAction('mark_event_completed', { id: event.id }, { preserveScroll: true, toast: 'Allenamento segnato come completato.' }); },
        });
        break;
      }
      case 'skipEvent': await runAction('mark_event_skipped', { id: el.dataset.id }, { preserveScroll: true, toast: 'Allenamento contrassegnato come saltato.' }); break;
      case 'restoreEvent': await runAction('restore_event', { id: el.dataset.id }, { preserveScroll: true, toast: 'Allenamento ripristinato come programmato.' }); break;
      case 'completeSkipped': {
        const id = el.dataset.id;
        confirmModal({
          title: 'Segnare l\'allenamento come completato?', message: 'L\'allenamento sarà ripristinato e segnato come completato senza serie registrate. Potrai registrare i dettagli in seguito.', confirmLabel: 'Segna come completato',
          onConfirm: async () => { await completeFromSkipped(id); },
        });
        break;
      }
      case 'reopenEvent': await runAction('reopen_event', { id: el.dataset.id }, { preserveScroll: true, toast: 'Evento riaperto come programmato.' }); break;
      case 'deleteEvent': {
        const id = el.dataset.id;
        confirmModal({
          title: 'Eliminare l\'evento?', message: 'L\'evento verrà rimosso dal calendario. Questa operazione non è reversibile.', confirmLabel: 'Elimina evento', danger: true,
          onConfirm: async () => {
            await runAction('delete_event', { id }, {
              preserveScroll: true, toast: 'Evento eliminato.',
              after: () => { if (state.ui.detail?.type === 'event' && state.ui.detail.eventId === id) { state.ui.detail = null; state.ui.tab = 'training'; state.ui.workoutTab = 'calendar'; } },
            });
          },
        });
        break;
      }
      case 'markRest': await runAction('mark_rest', { date: el.dataset.date }, { preserveScroll: true, toast: 'Giorno segnato come riposo.' }); break;
      case 'removeRest': await runAction('remove_rest', { date: el.dataset.date }, { preserveScroll: true, toast: 'Giorno di riposo rimosso.' }); break;
      case 'removeRestFromEvent': {
        const date = el.dataset.date;
        await runAction('remove_rest', { date }, {
          preserveScroll: false, toast: 'Giorno di riposo rimosso.',
          after: () => { state.ui.detail = null; state.ui.tab = 'training'; state.ui.workoutTab = 'calendar'; state.ui.selectedDate = date; state.ui.calMode = 'day'; },
        });
        window.scrollTo(0, 0);
        break;
      }

      // Sessione attiva
      case 'toggleSet': {
        const setID = el.dataset.setId;
        let target = null;
        for (const s of D()?.workoutSessions || []) {
          for (const ex of s.exercises || []) {
            const found = (ex.sets || []).find(x => x.id === setID);
            if (found) { target = { set: found, exercise: ex }; break; }
          }
          if (target) break;
        }
        if (!target) break;
        const newValue = !target.set.isCompleted;
        const rest = target.exercise.restSeconds || 0;
        const name = target.exercise.name || '';
        const res = await runAction('update_set', { setID, isCompleted: newValue }, { preserveScroll: true });
        if (res && newValue && rest > 0) startRestTimer(rest, name);
        break;
      }
      case 'toggleExercise': await runAction('toggle_exercise', { exerciseID: el.dataset.id }, { preserveScroll: true }); break;
      case 'addSet': await runAction('add_set', { exerciseID: el.dataset.exerciseId }, { preserveScroll: true, toast: 'Serie aggiunta.' }); break;
      case 'deleteSet': {
        const setID = el.dataset.setId;
        confirmModal({
          title: 'Eliminare la serie?', message: 'La serie e i valori inseriti verranno rimossi dalla sessione. Le serie successive verranno rinumerate.', confirmLabel: 'Elimina serie', danger: true,
          onConfirm: async () => { await runAction('delete_set', { setID }, { preserveScroll: true, toast: 'Serie eliminata.' }); },
        });
        break;
      }
      case 'finishWorkout': {
        const session = activeSession();
        if (!session) break;
        const totals = sessionTotals(session);
        const message = totals.completedSets === 0 ? 'Nessuna serie è stata contrassegnata come completata. La sessione verrà salvata nello storico con zero serie completate. Vuoi terminare comunque?' : `Verranno salvate ${totals.completedSets} ${totals.completedSets === 1 ? 'serie completata' : 'serie completate'}. La sessione sarà disponibile nello storico e negli esercizi collegati.`;
        confirmModal({
          title: 'Terminare l\'allenamento?', message, confirmLabel: 'Termina e salva',
          onConfirm: async () => {
            const notes = document.getElementById('session-notes')?.value || session.notes || '';
            const sessionId = session.id;
            await runAction('finish_session', { sessionID: sessionId, notes }, {
              preserveScroll: false, toast: 'Allenamento salvato nello storico.',
              after: () => { state.ui.restTimer = null; state.ui.detail = { type: 'session', sessionId }; state.ui.tab = 'training'; state.ui.workoutTab = 'history'; },
            });
            window.scrollTo(0, 0);
          },
        });
        break;
      }
      case 'cancelWorkout': {
        const session = activeSession();
        if (!session) break;
        confirmModal({
          title: 'Annullare l\'allenamento?', message: 'La sessione in corso e i valori inseriti verranno eliminati. La scheda originale non viene modificata.', confirmLabel: 'Annulla allenamento', danger: true,
          onConfirm: async () => {
            const sessionId = session.id;
            const eventId = session.eventID;
            await runAction('cancel_session', { sessionID: sessionId }, {
              preserveScroll: false, toast: 'Allenamento annullato.',
              after: () => {
                state.ui.restTimer = null;
                state.ui.tab = 'training';
                if (eventId && findEvent(eventId)) { state.ui.detail = { type: 'event', eventId }; state.ui.workoutTab = 'calendar'; }
                else { state.ui.detail = null; state.ui.workoutTab = 'history'; }
              },
            });
            window.scrollTo(0, 0);
          },
        });
        break;
      }
      case 'restAdd': if (state.ui.restTimer) { state.ui.restTimer.endAt += 15000; state.ui.restTimer.total += 15; updateRestBar(); } break;
      case 'restSkip': state.ui.restTimer = null; updateRestBar(); break;

      // Piani alimentari
      case 'newNutritionPlan': state.ui.nutritionDraft = nutritionPlanToDraft(null); state.ui.detail = { type: 'nutritionPlanEditor', planId: null }; state.ui.modals = []; state.ui.tab = 'nutrition'; render(); window.scrollTo(0, 0); break;
      case 'editNutritionPlan': {
        const plan = findNutritionPlan(el.dataset.id);
        if (plan) { state.ui.nutritionDraft = nutritionPlanToDraft(plan); state.ui.detail = { type: 'nutritionPlanEditor', planId: plan.id }; state.ui.modals = []; render(); window.scrollTo(0, 0); }
        break;
      }
      case 'dupNutritionPlan': await runAction('duplicate_nutrition_plan', { id: el.dataset.id }, { preserveScroll: true, toast: 'Piano duplicato.' }); break;
      case 'delNutritionPlan': {
        const plan = findNutritionPlan(el.dataset.id);
        if (!plan) break;
        confirmModal({
          title: 'Eliminare il piano alimentare?', message: `Il piano "${plan.name}" verrà eliminato. Le giornate già programmate mantengono i pasti previsti e i pasti consumati restano nello storico.`, confirmLabel: 'Elimina piano', danger: true,
          onConfirm: async () => {
            await runAction('delete_nutrition_plan', { id: plan.id }, {
              preserveScroll: true, toast: 'Piano eliminato.',
              after: () => { if (state.ui.detail?.type === 'nutritionPlan' && state.ui.detail.planId === plan.id) { state.ui.detail = null; state.ui.nutritionTab = 'plans'; state.ui.tab = 'nutrition'; } },
            });
          },
        });
        break;
      }
      case 'assignPlan': openModal({ type: 'assignPlanDay', planId: el.dataset.planId, lockPlan: true, date: todayStr(), fixedDate: false }); break;
      case 'assignPlanDay': openModal({ type: 'assignPlanDay', planId: el.dataset.planId || null, lockPlan: false, date: el.dataset.date || todayStr(), fixedDate: true }); break;
      case 'nutritionMealAdd': openModal({ type: 'mealEdit', context: 'plan', index: null, draft: newMealDraft() }); break;
      case 'nutritionMealEdit': {
        const index = Number(el.dataset.index);
        const meal = state.ui.nutritionDraft?.meals?.[index];
        if (meal) openModal({ type: 'mealEdit', context: 'plan', index, draft: mealToDraft(meal) });
        break;
      }
      case 'nutritionMealDelete': {
        const index = Number(el.dataset.index);
        const draft = state.ui.nutritionDraft;
        if (!draft || !draft.meals[index]) break;
        confirmModal({ title: 'Eliminare il pasto?', message: `"${draft.meals[index].name}" verrà rimosso dalla bozza del piano.`, confirmLabel: 'Elimina pasto', danger: true, onConfirm: () => { draft.meals.splice(index, 1); render(true); } });
        break;
      }
      case 'nutritionMealMove': {
        const index = Number(el.dataset.index); const dir = Number(el.dataset.dir);
        const arr = state.ui.nutritionDraft?.meals; const target = index + dir;
        if (arr && target >= 0 && target < arr.length) { [arr[index], arr[target]] = [arr[target], arr[index]]; render(true); }
        break;
      }

      // Calendario alimentazione
      case 'nutCalPrev': state.ui.nutritionCalDate = addMonths(startOfMonth(state.ui.nutritionCalDate || todayStr()), -1); render(); break;
      case 'nutCalNext': state.ui.nutritionCalDate = addMonths(startOfMonth(state.ui.nutritionCalDate || todayStr()), 1); render(); break;
      case 'nutCalToday': state.ui.nutritionCalDate = todayStr(); render(); break;
      case 'selectNutritionDate': state.ui.nutritionCalDate = el.dataset.date; render(); break;

      // Giornata alimentare
      case 'consumeMeal': await runAction('mark_consumed', { plannedMealID: el.dataset.id }, { preserveScroll: true, toast: 'Pasto segnato come consumato.' }); break;
      case 'undoConsumed': {
        const id = el.dataset.id;
        confirmModal({ title: 'Segnare il pasto come non consumato?', message: 'Il pasto realmente consumato collegato verrà eliminato. Il pasto previsto resterà disponibile.', confirmLabel: 'Segna come non consumato', danger: true, onConfirm: async () => { await runAction('undo_consumed', { plannedMealID: id }, { preserveScroll: true, toast: 'Pasto segnato come non consumato.' }); } });
        break;
      }
      case 'editPlannedMeal': {
        const found = findMealInDays(el.dataset.id, 'planned');
        if (found) openModal({ type: 'mealEdit', context: 'planned', index: null, dayKey: found.day.dayKey, date: found.day.date, mealId: found.meal.id, plannedMealId: null, draft: mealToDraft(found.meal) });
        break;
      }
      case 'deletePlannedMeal': {
        const id = el.dataset.id;
        confirmModal({ title: 'Eliminare il pasto previsto?', message: 'Il pasto previsto verrà rimosso dalla giornata. Gli eventuali pasti consumati collegati restano registrati.', confirmLabel: 'Elimina pasto previsto', danger: true, onConfirm: async () => { await runAction('delete_planned_meal', { mealID: id }, { preserveScroll: true, toast: 'Pasto previsto eliminato.' }); } });
        break;
      }
      case 'editConsumedMeal': {
        const found = findMealInDays(el.dataset.id, 'consumed');
        if (found) openModal({ type: 'mealEdit', context: 'consumed', index: null, dayKey: found.day.dayKey, date: found.day.date, mealId: found.meal.id, plannedMealId: found.meal.plannedMealID || null, draft: mealToDraft(found.meal) });
        break;
      }
      case 'deleteConsumedMeal': {
        const id = el.dataset.id;
        confirmModal({ title: 'Eliminare il pasto consumato?', message: 'Il pasto realmente consumato e i suoi alimenti verranno eliminati dallo storico alimentare.', confirmLabel: 'Elimina pasto consumato', danger: true, onConfirm: async () => { await runAction('delete_consumed_meal', { mealID: id }, { preserveScroll: true, toast: 'Pasto consumato eliminato.' }); } });
        break;
      }
      case 'addPlannedMeal': openModal({ type: 'mealEdit', context: 'planned', index: null, dayKey: el.dataset.dayKey, date: el.dataset.date, mealId: null, plannedMealId: null, draft: newMealDraft() }); break;
      case 'addConsumedMeal': openModal({ type: 'mealEdit', context: 'consumed', index: null, dayKey: el.dataset.dayKey, date: el.dataset.date, mealId: null, plannedMealId: null, draft: newMealDraft() }); break;
      case 'removePlanDay': {
        const dayKey = el.dataset.dayKey;
        confirmModal({ title: 'Rimuovere piano e pasti previsti?', message: 'I pasti previsti e il collegamento al piano verranno rimossi da questa giornata. I pasti già consumati restano invariati.', confirmLabel: 'Rimuovi piano e pasti previsti', danger: true, onConfirm: async () => { await runAction('remove_plan_from_day', { dayKey }, { preserveScroll: true, toast: 'Piano e pasti previsti rimossi dalla giornata.' }); } });
        break;
      }

      // Modali annidati (pasto / alimento)
      case 'foodAddOpen': {
        const meal = topModal();
        if (meal && meal.type === 'mealEdit') openModal({ type: 'foodEdit', index: null, draft: newFoodDraft() });
        break;
      }
      case 'foodEditOpen': {
        const meal = topModal();
        const index = Number(el.dataset.index);
        if (meal && meal.type === 'mealEdit' && meal.draft.items[index]) openModal({ type: 'foodEdit', index, draft: deepClone(meal.draft.items[index]) });
        break;
      }
      case 'foodDelete': {
        const meal = topModal();
        const index = Number(el.dataset.index);
        if (meal && meal.type === 'mealEdit' && meal.draft.items[index]) { meal.draft.items.splice(index, 1); renderModals(); }
        break;
      }

      // Progressi
      case 'setNutritionMetric': state.ui.nutritionMetric = el.dataset.metric; state.ui.chartSel = {}; render(true); break;
      case 'setNutritionAverageMode': state.ui.nutritionAverageMode = el.dataset.mode; state.ui.chartSel = {}; render(true); break;
      case 'setExerciseMetric': state.ui.exerciseMetric = el.dataset.metric; delete state.ui.chartSel['ex-prog']; render(true); break;
      case 'setHrMetric': state.ui.hrMetric = el.dataset.metric; state.ui.chartSel = {}; render(true); break;

      // Esportazione e dati
      case 'setExportFormat': state.ui.exportFormat = el.dataset.format; render(true); break;
      case 'doExport': await doExportDownload(); break;
      case 'deleteHealth': confirmModal({ title: 'Rimuovere i dati Apple Salute importati?', message: 'Gli allenamenti importati da Apple Salute e i loro campioni di frequenza cardiaca verranno rimossi dall\'app. I dati originali in Apple Salute non vengono toccati.', confirmLabel: 'Rimuovi dati importati', danger: true, onConfirm: async () => { await runAction('delete_imported_health', {}, { preserveScroll: true, toast: 'Dati Apple Salute importati rimossi.' }); } }); break;
      case 'deleteAllData': confirmModal({
        title: 'Eliminare tutti i dati dell\'app?', message: 'Tutti i dati dell\'app verranno eliminati definitivamente: schede, eventi, sessioni, piani e giornate alimentari, dati Apple Salute importati, obiettivi e preferenze Home. I dati originali in Apple Salute non vengono modificati. L\'operazione non è reversibile.', confirmLabel: 'Elimina tutti i dati', danger: true,
        onConfirm: async () => {
          try {
            await apiAction('delete_all_data', {});
            await refresh();
            const fresh = createDefaultUI();
            state.ui = { ...fresh, tab: 'today' };
            render(); window.scrollTo(0, 0); toast('Tutti i dati dell\'app sono stati eliminati.', 'success');
          } catch (err) { toast(err.message || 'Operazione non riuscita.', 'error'); }
        },
      }); break;
      case 'shutdownApp': {
        const staticMode = await window.FormaWebMode.isStatic();
        if (staticMode) {
          confirmModal({
            title: 'FormaWeb nel browser', message: 'In questa versione non c\'è un server locale da chiudere: i dati sono salvati solo in questo browser. Puoi semplicemente chiudere la scheda. Per conservarne una copia, esporta un backup JSON.', confirmLabel: 'Ho capito',
            onConfirm: async () => {},
          });
          break;
        }
        confirmModal({
          title: 'Chiudere FormaWeb?', message: 'Il server locale verrà arrestato. Tutti i dati sono già salvati sul PC. Per riaprire l\'app fai doppio clic su FormaWeb.exe.', confirmLabel: 'Chiudi FormaWeb',
          onConfirm: async () => {
            try {
              await fetch('/api/shutdown', { method: 'POST' });
              state.ui.modals = [];
              renderModals();
              document.getElementById('app').innerHTML = '<div class="boot"><div class="boot-logo">F</div><p>FormaWeb è stato chiuso. Puoi chiudere questa scheda.</p></div>';
            } catch (err) { toast('Impossibile chiudere FormaWeb. Chiudi il processo dall\'Utilità di sistema.', 'error'); }
          },
        });
        break;
      }
      case 'confirmHealthImport': {
        const modal = topModal();
        if (!modal || modal.type !== 'healthImportConfirm' || modal.busy) break;
        modal.busy = true;
        renderModals();
        try {
          const res = await apiAction('merge_health_workouts', { healthWorkouts: modal.result.workouts, fileName: modal.result.fileName });
          state.ui.modals = state.ui.modals.filter(m => m !== modal);
          await refresh();
          state.ui.chartSel = {};
          render(true);
          if (res.total > 0) {
            const parts = [`${res.added} nuovi`, `${res.updated} aggiornati`];
            if (res.skipped) parts.push(`${res.skipped} duplicati ignorati`);
            toast(`Apple Salute: ${res.total} allenamenti (${parts.join(', ')}) · ${res.samples} campioni FC.`, 'success');
          } else {
            toast(`Apple Salute: nessun nuovo allenamento (${res.skipped} duplicati già presenti).`, 'success');
          }
        } catch (err) {
          modal.busy = false;
          renderModals();
          toast(err.message || 'Importazione Apple Salute non riuscita.', 'error');
        }
        break;
      }
      case 'openFoodCamera': {
        const parent = topModal();
        const targetMeal = parent && parent.type === 'mealEdit' ? parent : null;
        openFoodPhotoModal(
          el.dataset.dayKey || (targetMeal && targetMeal.dayKey) || todayStr(),
          el.dataset.date || (targetMeal && targetMeal.date) || el.dataset.dayKey || todayStr(),
          targetMeal
        );
        break;
      }
      case 'captureFoodPhoto':
        await captureFoodPhoto();
        break;
      case 'retryFoodCamera': {
        const modal = foodPhotoModal();
        if (modal) {
          modal.photo = null;
          modal.results = null;
          modal.manualId = '';
          modal.override = null;
          modal.error = '';
          modal.busy = false;
          modal.mealName = modal.mealName || defaultFoodMealName();
          startFoodCamera(modal);
        }
        break;
      }
      case 'selectFoodPhotoResult': {
        const modal = foodPhotoModal();
        if (modal && modal.step === 'result' && modal.results) {
          const idx = Number(el.dataset.index);
          if (modal.results[idx]) {
            modal.manualId = '';
            modal.override = null;
            modal.selectedIndex = idx;
            modal.quantity = Math.max(1, Math.round(modal.results[idx].portion || 100));
            renderModals();
          }
        }
        break;
      }
      case 'setFoodPhotoQty': {
        const modal = foodPhotoModal();
        if (modal && modal.step === 'result') {
          modal.quantity = clampNum(parseIntVal(el.dataset.qty, 100), 1, 3000);
          modal.override = null;
          renderModals();
        }
        break;
      }
      case 'resetFoodPhotoValues': {
        const modal = foodPhotoModal();
        if (modal && modal.step === 'result') {
          modal.override = null;
          renderModals();
        }
        break;
      }
      case 'confirmFoodPhoto': {
        const modal = foodPhotoModal();
        if (!modal || modal.step !== 'result' || modal.busy) break;
        const manualFood = modal.manualId ? ((window.FoodRecognitionDB || []).find(f => f.id === modal.manualId) || null) : null;
        const sel = manualFood || (modal.results && modal.results[modal.selectedIndex || 0]);
        if (!sel) break;
        const qty = clampNum(parseIntVal(modal.quantity, sel.portion || 100), 1, 3000);
        if (!(qty > 0)) { toast('Inserisci una quantità valida in grammi.', 'error'); break; }
        const round1 = value => Math.round(value * 10) / 10;
        const override = modal.override || null;
        const kcal = override ? round1(Math.max(0, Number(override.kcal) || 0)) : Math.round(sel.kcal * qty / 100);
        const protein = override ? round1(Math.max(0, Number(override.protein) || 0)) : round1(sel.protein * qty / 100);
        const carbs = override ? round1(Math.max(0, Number(override.carbs) || 0)) : round1(sel.carbs * qty / 100);
        const fat = override ? round1(Math.max(0, Number(override.fat) || 0)) : round1(sel.fat * qty / 100);
        const confidenceNote = manualFood ? 'alimento scelto manualmente' : `confidenza ${foodPhotoConfidenceLabel(sel.confidence)}`;
        const editedNote = override ? ' · valori modificati manualmente' : '';
        modal.busy = true;
        renderModals();
        try {
          const item = {
            id: uid(), name: sel.name, quantity: qty, unit: 'g', calories: kcal, protein, carbs, fat,
            notes: `Stima da foto · ${confidenceNote}${editedNote} · riferimento ${sel.kcal} kcal/100 g`, orderIndex: 0,
          };
          // Se la fotocamera è stata aperta da un pasto in modifica, aggiunge l'alimento alla bozza del pasto.
          if (modal.addToDraft) {
            const target = modal.targetMeal;
            if (!target || target.type !== 'mealEdit' || !target.draft || !state.ui.modals.includes(target)) {
              throw new Error('Il pasto di destinazione non è più aperto. Riprova.');
            }
            if (!String(target.draft.name || '').trim()) target.draft.name = modal.draftMealName || defaultFoodMealName();
            if (!Array.isArray(target.draft.items)) target.draft.items = [];
            item.orderIndex = target.draft.items.length;
            target.draft.items.push(item);
            state.ui.modals = state.ui.modals.filter(m => m !== modal);
            renderModals();
            toast(`Aggiunto a ${target.draft.name}: ${sel.name} · ${qty} g · ${fmtKcal(kcal)} (stima). Puoi modificare l'alimento con la matita.`, 'success');
            break;
          }
          const mealName = FOOD_PHOTO_MEALS.includes(modal.mealName) ? modal.mealName : 'Altro';
          // Se nel giorno esiste già un pasto consumato con lo stesso nome (es. Cena), aggiunge l'alimento a quel pasto.
          const day = findDay(modal.dayKey);
          const sameName = day ? [...(day.consumedMeals || [])]
            .sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0))
            .reverse()
            .find(m => String(m.name || '').trim().toLowerCase() === mealName.toLowerCase()) : null;
          let payload;
          if (sameName) {
            const items = [...(sameName.items || [])]
              .sort((a, b) => (a.orderIndex || 0) - (b.orderIndex || 0))
              .map((existing, index) => ({ ...existing, orderIndex: index }));
            item.orderIndex = items.length;
            items.push(item);
            payload = {
              dayKey: modal.dayKey, date: modal.date, mealID: sameName.id, plannedMealID: sameName.plannedMealID || null,
              name: sameName.name, notes: sameName.notes || 'Aggiunto con riconoscimento da foto (stima automatica).', items,
            };
          } else {
            payload = { dayKey: modal.dayKey, date: modal.date, name: mealName, notes: 'Aggiunto con riconoscimento da foto (stima automatica).', items: [item] };
          }
          await apiAction('save_consumed_meal', payload);
          state.ui.modals = state.ui.modals.filter(m => m !== modal);
          await refresh();
          state.ui.detail = { type: 'nutritionDay', dayKey: modal.dayKey };
          state.ui.tab = 'nutrition';
          state.ui.nutritionTab = 'calendar';
          render(true);
          toast(`Aggiunto a ${mealName}: ${sel.name} · ${qty} g · ${fmtKcal(kcal)} (stima).`, 'success');
        } catch (err) {
          modal.busy = false;
          renderModals();
          toast(err.message || 'Impossibile aggiungere l\'alimento.', 'error');
        }
        break;
      }
      case 'toggleDash': {
        const prefs = dashboardPrefs();
        const key = el.dataset.key;
        const next = { ...prefs, [key]: !prefs[key] };
        await runAction('save_dashboard', { showNutrition: next.showNutrition, showHealth: next.showHealth, showUpcoming: next.showUpcoming, showProgress: next.showProgress }, { preserveScroll: true });
        break;
      }
      default: break;
    }
  } catch (err) {
    toast(err.message || 'Operazione non riuscita.', 'error');
  }
});

// MARK: Submit moduli

document.addEventListener('submit', async (e) => {
  const form = e.target.closest('form[data-form]');
  if (!form) return;
  e.preventDefault();
  const kind = form.dataset.form;
  const fd = new FormData(form);
  try {
    if (kind === 'exerciseEdit') {
      const modal = topModal();
      if (!modal || modal.type !== 'exerciseEdit') return;
      const name = String(fd.get('name') || '').trim();
      if (!name) { toast('Inserisci il nome dell\'esercizio.', 'error'); return; }
      const draft = {
        id: modal.draft.id || uid(), name,
        muscleGroupRaw: String(fd.get('muscleGroupRaw') || 'Altro'),
        exerciseDescription: String(fd.get('exerciseDescription') || '').trim(),
        targetSets: clampNum(parseIntVal(fd.get('targetSets'), 3), 1, 20),
        targetReps: clampNum(parseIntVal(fd.get('targetReps'), 10), 1, 200),
        targetWeight: Math.max(0, parseNum(fd.get('targetWeight'), 0)),
        restSeconds: clampNum(parseIntVal(fd.get('restSeconds'), 60), 0, 3600),
        notes: String(fd.get('notes') || '').trim(),
      };
      const draftPlan = state.ui.planDraft;
      if (!draftPlan) return;
      if (modal.index !== null && modal.index !== undefined && draftPlan.exercises[modal.index]) draftPlan.exercises[modal.index] = draft;
      else draftPlan.exercises.push(draft);
      closeModal();
      render(true);
      return;
    }

    if (kind === 'eventEdit') {
      const modal = topModal();
      if (!modal || modal.type !== 'eventEdit') return;
      const planId = modal.lockPlan ? modal.planId : String(fd.get('planID') || '');
      if (!planId || !findPlan(planId)) { toast('Seleziona una scheda valida.', 'error'); return; }
      const date = String(fd.get('date') || '');
      if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) { toast('Seleziona un giorno valido.', 'error'); return; }
      const timeEnabled = fd.get('timeEnabled') !== null;
      const time = timeEnabled ? String(fd.get('time') || '') : null;
      if (timeEnabled && !/^\d{2}:\d{2}$/.test(time || '')) { toast('Seleziona un orario valido oppure disattiva l\'orario.', 'error'); return; }
      await runAction('save_event', { id: modal.eventId || null, planID: planId, date, time, notes: String(fd.get('notes') || '').trim() }, { closeModal: 'top', preserveScroll: true, toast: modal.eventId ? 'Allenamento aggiornato.' : 'Allenamento programmato.' });
      return;
    }

    if (kind === 'assignPlanDay') {
      const modal = topModal();
      if (!modal || modal.type !== 'assignPlanDay') return;
      const planId = modal.lockPlan ? modal.planId : String(fd.get('planID') || '');
      const date = modal.fixedDate ? modal.date : String(fd.get('date') || '');
      if (!planId) { toast('Seleziona un piano alimentare.', 'error'); return; }
      await runAction('assign_plan', { planID: planId, date }, {
        closeModal: 'top', preserveScroll: true, toast: 'Piano assegnato alla giornata.',
        after: (res) => { if (state.ui.detail?.type === 'nutritionDay') state.ui.detail.dayKey = res.dayKey; },
      });
      return;
    }

    if (kind === 'mealEdit') {
      const modal = topModal();
      if (!modal || modal.type !== 'mealEdit') return;
      const nameEl = form.querySelector('[data-modal-field="name"]');
      const notesEl = form.querySelector('[data-modal-field="notes"]');
      modal.draft.name = String(nameEl?.value || modal.draft.name || '').trim();
      modal.draft.notes = String(notesEl?.value || modal.draft.notes || '').trim();
      if (!modal.draft.name) { toast('Inserisci un nome per il pasto.', 'error'); return; }
      if (modal.context === 'plan') {
        const draftPlan = state.ui.nutritionDraft;
        if (!draftPlan) return;
        const clean = deepClone(modal.draft);
        if (modal.index !== null && modal.index !== undefined && draftPlan.meals[modal.index]) draftPlan.meals[modal.index] = clean;
        else draftPlan.meals.push(clean);
        closeModal();
        render(true);
      } else if (modal.context === 'planned') {
        await runAction('save_planned_meal', { dayKey: modal.dayKey, date: modal.date, mealID: modal.draft.id, name: modal.draft.name, notes: modal.draft.notes, items: modal.draft.items }, { closeModal: 'top', preserveScroll: true, toast: 'Pasto previsto salvato.' });
      } else if (modal.context === 'consumed') {
        await runAction('save_consumed_meal', { dayKey: modal.dayKey, date: modal.date, mealID: modal.draft.id, plannedMealID: modal.plannedMealId || null, name: modal.draft.name, notes: modal.draft.notes, items: modal.draft.items }, { closeModal: 'top', preserveScroll: true, toast: 'Pasto consumato salvato.' });
      }
      return;
    }

    if (kind === 'foodEdit') {
      const modal = topModal();
      if (!modal || modal.type !== 'foodEdit') return;
      const name = String(fd.get('name') || '').trim();
      const unit = String(fd.get('unit') || '').trim();
      const quantity = parseNum(fd.get('quantity'), 0);
      if (!name) { toast('Inserisci il nome dell\'alimento.', 'error'); return; }
      if (!(quantity > 0)) { toast('La quantità deve essere maggiore di zero.', 'error'); return; }
      if (!unit) { toast('Inserisci un\'unità di misura (ad esempio g, ml o pz).', 'error'); return; }
      const draft = {
        id: modal.draft.id || uid(), name, quantity, unit,
        calories: Math.max(0, parseNum(fd.get('calories'), 0)), protein: Math.max(0, parseNum(fd.get('protein'), 0)),
        carbs: Math.max(0, parseNum(fd.get('carbs'), 0)), fat: Math.max(0, parseNum(fd.get('fat'), 0)),
        notes: String(fd.get('notes') || '').trim(),
      };
      const parent = state.ui.modals[state.ui.modals.length - 2];
      if (parent && parent.type === 'mealEdit' && parent.draft) {
        if (modal.index !== null && modal.index !== undefined && parent.draft.items[modal.index]) parent.draft.items[modal.index] = draft;
        else parent.draft.items.push(draft);
      }
      state.ui.modals.pop();
      renderModals();
      return;
    }

    if (kind === 'planEditor') {
      const draft = state.ui.planDraft;
      if (!draft) return;
      draft.name = String(form.querySelector('#plan-name')?.value || draft.name || '').trim();
      draft.planDescription = String(form.querySelector('#plan-desc')?.value || draft.planDescription || '').trim();
      draft.notes = String(form.querySelector('#plan-notes')?.value || draft.notes || '').trim();
      if (!draft.name) { toast('Inserisci un nome per la scheda.', 'error'); return; }
      if (draft.exercises.some(ex => !String(ex.name || '').trim())) { toast('Ogni esercizio deve avere un nome.', 'error'); return; }
      const payload = {
        id: state.ui.detail?.planId || null, name: draft.name, planDescription: draft.planDescription, notes: draft.notes,
        exercises: draft.exercises.map(ex => ({ id: ex.id, name: String(ex.name).trim(), muscleGroupRaw: ex.muscleGroupRaw, exerciseDescription: ex.exerciseDescription || '', targetSets: ex.targetSets, targetReps: ex.targetReps, targetWeight: ex.targetWeight, restSeconds: ex.restSeconds, notes: ex.notes || '' })),
      };
      await runAction('save_plan', payload, {
        preserveScroll: false, toast: 'Scheda salvata.',
        after: (res) => { state.ui.planDraft = null; state.ui.detail = { type: 'plan', planId: res.id }; state.ui.tab = 'training'; state.ui.workoutTab = 'plans'; },
      });
      window.scrollTo(0, 0);
      return;
    }

    if (kind === 'nutritionPlanEditor') {
      const draft = state.ui.nutritionDraft;
      if (!draft) return;
      draft.name = String(form.querySelector('#np-name')?.value || draft.name || '').trim();
      draft.planDescription = String(form.querySelector('#np-desc')?.value || draft.planDescription || '').trim();
      draft.notes = String(form.querySelector('#np-notes')?.value || draft.notes || '').trim();
      if (!draft.name) { toast('Inserisci un nome per il piano alimentare.', 'error'); return; }
      if (draft.meals.some(m => !String(m.name || '').trim())) { toast('Ogni pasto deve avere un nome.', 'error'); return; }
      if (draft.meals.some(m => (m.items || []).some(item => !String(item.name || '').trim() || !(Number(item.quantity) > 0)))) { toast('Controlla gli alimenti: ogni alimento deve avere nome e quantità maggiore di zero.', 'error'); return; }
      const payload = {
        id: state.ui.detail?.planId || null, name: draft.name, planDescription: draft.planDescription, notes: draft.notes,
        meals: draft.meals.map(meal => ({ id: meal.id, name: String(meal.name).trim(), notes: meal.notes || '', items: (meal.items || []).map(item => ({ id: item.id, name: String(item.name).trim(), quantity: item.quantity, unit: item.unit, calories: item.calories, protein: item.protein, carbs: item.carbs, fat: item.fat, notes: item.notes || '' })) })),
      };
      await runAction('save_nutrition_plan', payload, {
        preserveScroll: false, toast: 'Piano alimentare salvato.',
        after: (res) => { state.ui.nutritionDraft = null; state.ui.detail = { type: 'nutritionPlan', planId: res.id }; state.ui.tab = 'nutrition'; state.ui.nutritionTab = 'plans'; },
      });
      window.scrollTo(0, 0);
      return;
    }

    if (kind === 'goals') {
      const payload = {
        calories: Math.max(0, parseNum(fd.get('calories'), 0)), protein: Math.max(0, parseNum(fd.get('protein'), 0)),
        carbs: Math.max(0, parseNum(fd.get('carbs'), 0)), fat: Math.max(0, parseNum(fd.get('fat'), 0)),
      };
      await runAction('save_goals', payload, { preserveScroll: true, toast: 'Obiettivi salvati.' });
      return;
    }
  } catch (err) {
    toast(err.message || 'Operazione non riuscita.', 'error');
  }
});

// MARK: Cambi (input, select, date)

document.addEventListener('change', async (e) => {
  const el = e.target.closest('[data-change]');
  if (!el) return;
  const kind = el.dataset.change;
  try {
    if (kind === 'setField') {
      const setID = el.dataset.setId;
      const field = el.dataset.field;
      let target = null;
      for (const s of D()?.workoutSessions || []) {
        for (const ex of s.exercises || []) {
          const found = (ex.sets || []).find(x => x.id === setID);
          if (found) { target = { set: found, session: s }; break; }
        }
        if (target) break;
      }
      if (!target || target.session.completedAt) { render(true); return; }
      let value;
      if (field === 'reps') value = parseIntVal(el.value, 0);
      else value = parseNum(el.value, 0);
      if (value < 0) { toast('Il valore non può essere negativo.', 'error'); render(true); return; }
      if (field === 'weight' && value > 100000) value = 100000;
      if (field === 'reps' && value > 100000) value = 100000;
      if (field === 'reps' && String(el.value).trim() === '') value = 0;
      await runAction('update_set', { setID, [field]: value }, { preserveScroll: true });
      return;
    }
    if (kind === 'exerciseNotes') {
      await runAction('update_exercise_notes', { exerciseID: el.dataset.exerciseId, notes: el.value }, { preserveScroll: true });
      return;
    }
    if (kind === 'sessionNotes') {
      const session = activeSession();
      if (!session) return;
      await runAction('update_session_notes', { sessionID: session.id, notes: el.value }, { preserveScroll: true });
      return;
    }
    if (kind === 'filterAnchor') { state.ui.progressFilter.anchor = el.value || todayStr(); state.ui.chartSel = {}; render(true); return; }
    if (kind === 'filterStart') {
      state.ui.progressFilter.customStart = el.value || todayStr();
      if (state.ui.progressFilter.customStart > state.ui.progressFilter.customEnd) state.ui.progressFilter.customEnd = state.ui.progressFilter.customStart;
      state.ui.chartSel = {}; render(true); return;
    }
    if (kind === 'filterEnd') {
      state.ui.progressFilter.customEnd = el.value || todayStr();
      if (state.ui.progressFilter.customEnd < state.ui.progressFilter.customStart) state.ui.progressFilter.customStart = state.ui.progressFilter.customEnd;
      state.ui.chartSel = {}; render(true); return;
    }
    if (kind === 'exportContent') { state.ui.exportContent = el.value; render(true); return; }
    if (kind === 'foodPhotoFile') {
      const file = el.files && el.files[0];
      el.value = '';
      if (!file) return;
      const modal = foodPhotoModal();
      if (!modal || modal.busy) return;
      if (file.size > 30 * 1024 * 1024) { toast('Foto troppo grande (massimo 30 MB).', 'error'); return; }
      releaseFoodCameraStream();
      modal.step = 'analyzing';
      modal.loadingPhase = 'loading';
      modal.photo = '';
      modal.results = null;
      modal.manualId = '';
      modal.override = null;
      modal.error = '';
      renderModals();
      try {
        const dataUrl = await readFoodPhotoFile(file);
        modal.photo = dataUrl;
        await analyzeFoodPhoto(modal);
      } catch (err) {
        if (modal._closed) return;
        modal.step = 'error';
        modal.error = err && err.message ? err.message : 'Impossibile leggere la foto.';
        modal.photo = '';
        renderModals();
      }
      return;
    }
    if (kind === 'foodPhotoQty') {
      const modal = foodPhotoModal();
      if (modal && modal.step === 'result') {
        modal.quantity = clampNum(parseIntVal(el.value, modal.quantity || 100), 1, 3000);
        modal.override = null;
        renderModals();
      }
      return;
    }
    if (kind === 'foodPhotoMeal') {
      const modal = foodPhotoModal();
      if (modal) {
        modal.mealName = el.value;
        renderModals();
      }
      return;
    }
    if (kind === 'foodPhotoOther') {
      const modal = foodPhotoModal();
      if (modal && modal.step === 'result') {
        modal.manualId = el.value || '';
        modal.override = null;
        const picked = modal.manualId ? (window.FoodRecognitionDB || []).find(f => f.id === modal.manualId) : null;
        if (picked) modal.quantity = Math.max(1, Math.round(picked.portion || 100));
        renderModals();
      }
      return;
    }
    if (['foodPhotoKcal', 'foodPhotoProtein', 'foodPhotoCarbs', 'foodPhotoFat'].includes(kind)) {
      const modal = foodPhotoModal();
      if (modal && modal.step === 'result') {
        const fieldKey = { foodPhotoKcal: 'kcal', foodPhotoProtein: 'protein', foodPhotoCarbs: 'carbs', foodPhotoFat: 'fat' }[kind];
        const readInput = id => Math.max(0, parseNum((document.getElementById(id) || {}).value, 0));
        modal.override = {
          kcal: readInput('food-photo-kcal'), protein: readInput('food-photo-protein'),
          carbs: readInput('food-photo-carbs'), fat: readInput('food-photo-fat'),
        };
        modal.override[fieldKey] = Math.max(0, parseNum(el.value, 0));
        renderModals();
      }
      return;
    }
    if (kind === 'importFile') {
      const file = el.files && el.files[0];
      el.value = '';
      if (!file) return;
      if (file.size > 150 * 1024 * 1024) { toast('Il file è troppo grande (massimo 150 MB).', 'error'); return; }
      const text = await file.text();
      confirmModal({
        title: 'Importare il backup?', message: 'Tutti i dati attuali dell\'app (schede, calendario, storico, piani alimentari, giornate, dati Apple Salute importati e obiettivi) verranno sostituiti con quelli del backup. L\'operazione non è reversibile.', confirmLabel: 'Sostituisci tutti i dati', danger: true,
        onConfirm: async () => { await importBackupText(text); },
      });
      return;
    }
    if (kind === 'importHealthFile') {
      const file = el.files && el.files[0];
      el.value = '';
      if (!file) return;
      if (!window.HealthImport) { toast('Lettura dei file Apple Salute non disponibile.', 'error'); return; }
      const token = uid();
      openModal({ type: 'healthImportBusy', id: token, fileName: file.name || 'file selezionato' });
      await new Promise(resolve => setTimeout(resolve, 60));
      try {
        const result = await HealthImport.parseFile(file);
        const busyIndex = state.ui.modals.findIndex(m => m.type === 'healthImportBusy' && m.id === token);
        if (busyIndex < 0) return;
        state.ui.modals.splice(busyIndex, 1);
        openModal({ type: 'healthImportConfirm', result, busy: false });
      } catch (err) {
        const busyIndex = state.ui.modals.findIndex(m => m.type === 'healthImportBusy' && m.id === token);
        if (busyIndex >= 0) { state.ui.modals.splice(busyIndex, 1); renderModals(); }
        toast(err && err.message ? err.message : 'Importazione Apple Salute non riuscita.', 'error');
      }
      return;
    }
  } catch (err) {
    toast(err.message || 'Operazione non riuscita.', 'error');
  }
});

// MARK: Input (sincronizzazione bozze modali)

document.addEventListener('input', (e) => {
  const t = e.target;
  if (!t || !t.dataset) return;
  if (t.dataset.draft) {
    const which = t.dataset.draft;
    const field = t.dataset.field;
    if (which === 'plan' && state.ui.planDraft && field) state.ui.planDraft[field] = t.value;
    else if (which === 'nutrition' && state.ui.nutritionDraft && field) state.ui.nutritionDraft[field] = t.value;
  } else if (t.dataset.modalField) {
    const modal = topModal();
    if (modal && modal.draft) modal.draft[t.dataset.modalField] = t.value;
  }
});

// MARK: Tastiera

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') {
    if (state.ui.modals.length) { e.preventDefault(); closeModal(); }
    return;
  }
  if ((e.key === 'Enter' || e.key === ' ') && e.target && e.target.matches && e.target.matches('[data-pick-chart]')) {
    e.preventDefault();
    chooseWorkoutChart(e.target.dataset.pickChart, Number(e.target.dataset.pickIndex));
  }
});

// MARK: Avvio

let timerStarted = false;
function startTimerLoop() {
  if (timerStarted) return;
  timerStarted = true;
  setInterval(() => {
    updateElapsed();
    updateRestBar();
  }, 400);
}

async function initApp() {
  applyTheme();
  try {
    await refresh();
    render();
    startTimerLoop();
  } catch (err) {
    const app = document.getElementById('app');
    app.innerHTML = `<div class="boot"><div class="boot-logo">F</div><p>Impossibile avviare FormaWeb: ${esc(err.message || 'errore sconosciuto')}</p><button type="button" class="btn primary" id="boot-retry">Riprova</button></div>`;
    const retry = document.getElementById('boot-retry');
    if (retry) retry.addEventListener('click', initApp);
  }
}

initApp();
