/* FormaWeb — modali */

function parseNum(value, fallback = 0) {
  if (typeof value === 'number') return Number.isFinite(value) ? value : fallback;
  const text = String(value ?? '').trim().replace(/\s/g, '').replace(',', '.');
  if (!text) return fallback;
  const n = Number(text);
  return Number.isFinite(n) ? n : fallback;
}
function parseIntVal(value, fallback = 0) {
  const n = Math.round(parseNum(value, fallback));
  return Number.isFinite(n) ? n : fallback;
}

function modalShell(modal, opts = {}) {
  const { title, subtitle = '', body = '', footer = '', size = '' } = opts;
  return `<div class="modal-backdrop" data-act="backdrop">
    <div class="modal ${size}" role="dialog" aria-modal="true" aria-label="${esc(title)}">
      <div class="modal-head">
        <div><h2>${esc(title)}</h2>${subtitle ? `<p>${esc(subtitle)}</p>` : ''}</div>
        <button type="button" class="icon-btn-plain" data-act="closeModal" aria-label="Chiudi">${icon('x', 18)}</button>
      </div>
      ${body}
      ${footer}
    </div>
  </div>`;
}

function renderModals() {
  const root = document.getElementById('modal-root');
  if (!root) return;
  if (!state.ui.modals.length) {
    root.innerHTML = '';
    document.body.classList.remove('modal-open');
    return;
  }
  document.body.classList.add('modal-open');
  root.innerHTML = state.ui.modals.map((modal, index) => renderModal(modal, index)).join('');
}

function renderModal(modal, index) {
  switch (modal.type) {
    case 'confirm': return renderConfirmModal(modal);
    case 'healthImportBusy': return renderHealthImportBusyModal(modal);
    case 'healthImportConfirm': return renderHealthImportConfirmModal(modal);
    case 'foodPhoto': return renderFoodPhotoModal(modal);
    case 'exerciseEdit': return renderExerciseModal(modal);
    case 'eventEdit': return renderEventModal(modal);
    case 'assignPlanDay': return renderAssignPlanModal(modal);
    case 'mealEdit': return renderMealModal(modal);
    case 'foodEdit': return renderFoodModal(modal);
    default: return '';
  }
}

function renderConfirmModal(modal) {
  const body = `<div class="modal-body"><p class="muted notes-text">${nl2br(modal.message || '')}</p></div>`;
  const footer = `<div class="modal-foot">
    <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
    <button type="button" class="btn ${modal.danger ? 'danger solid' : 'primary'}" data-act="confirmModal">${esc(modal.confirmLabel || 'Conferma')}</button>
  </div>`;
  return modalShell(modal, { title: modal.title || 'Conferma', body, footer, size: 'sm' });
}

function renderHealthImportBusyModal(modal) {
  const body = `<div class="modal-body">
    <div class="row" style="gap:12px;align-items:center"><span class="spinner"></span><div><strong>Lettura del file Apple Salute…</strong><div class="small muted" style="margin-top:3px">${esc(modal.fileName || 'file selezionato')}</div></div></div>
    <p class="hint" style="margin-top:2px">Estrazione di allenamenti e frequenza cardiaca. I file grandi possono richiedere qualche secondo; tutto avviene nel browser.</p>
  </div>`;
  return modalShell(modal, { title: 'Importa file Apple Salute', body, size: 'sm' });
}

function renderHealthImportConfirmModal(modal) {
  const r = modal.result || {};
  const preview = [...(r.workouts || [])].sort((a, b) => new Date(b.startDate) - new Date(a.startDate)).slice(0, 5);
  const others = Math.max(0, (r.workoutCount || 0) - preview.length);
  const rows = preview.map(w => `<div class="row between" style="gap:10px;padding:7px 0;border-bottom:1px solid var(--border)">
    <div class="grow" style="min-width:0"><strong style="font-size:13px">${esc(w.activityName)}</strong><div class="small muted">${esc(dateTimeISO(w.startDate))} · ${esc(fmtDuration(w.durationSeconds))}${w.activeEnergyKcal !== null && w.activeEnergyKcal !== undefined ? ` · ${esc(fmtKcal(w.activeEnergyKcal))}` : ''}</div></div>
    ${w.averageHeartRate !== null && w.averageHeartRate !== undefined ? `<span class="small" style="white-space:nowrap;color:var(--red);font-weight:700">FC ${esc(fmtHR(w.averageHeartRate))}</span>` : ''}
  </div>`).join('');
  const body = `<div class="modal-body">
    <div class="info-box red">${icon('heart', 17)}<span>File Apple Salute riconosciuto: <strong>${esc(r.fileName || 'esportazione Apple Salute')}</strong>.</span></div>
    <div class="macro-strip" style="grid-template-columns:repeat(3,1fr)">
      <div class="macro-cell"><strong>${esc(String(r.workoutCount || 0))}</strong><small>Allenamenti</small></div>
      <div class="macro-cell"><strong>${esc(String(r.sampleCount || 0))}</strong><small>Campioni FC</small></div>
      <div class="macro-cell"><strong>${esc(String(r.heartRateWorkouts || 0))}</strong><small>Con frequenza cardiaca</small></div>
    </div>
    <div class="small muted">Periodo: <strong>${esc(dateLongISO(r.periodStart))}</strong> – <strong>${esc(dateLongISO(r.periodEnd))}</strong> · ${esc(String(r.withEnergyCount || 0))} con calorie · ${esc(String(r.withDistanceCount || 0))} con distanza.</div>
    <div>${rows}${others ? `<div class="small muted" style="padding-top:7px">e altri ${others} ${others === 1 ? 'allenamento' : 'allenamenti'}.</div>` : ''}</div>
    <p class="hint">Gli allenamenti vengono aggiunti alla sezione Apple Watch senza sostituire schede, diario, obiettivi o altri dati. Reimportando lo stesso file, gli allenamenti già presenti vengono aggiornati.</p>
  </div>`;
  const footer = `<div class="modal-foot">
    <button type="button" class="btn ghost" data-act="closeModal"${modal.busy ? ' disabled' : ''}>Annulla</button>
    <button type="button" class="btn health" data-act="confirmHealthImport"${modal.busy ? ' disabled' : ''}>${modal.busy ? '<span class="spinner"></span> Importazione…' : `${icon('check', 16)} Importa ${esc(String(r.workoutCount || 0))} ${(r.workoutCount || 0) === 1 ? 'allenamento' : 'allenamenti'}`}</button>
  </div>`;
  return modalShell(modal, { title: 'Importare i dati Apple Salute?', body, footer, size: 'lg' });
}

const FOOD_PHOTO_MEALS = ['Colazione', 'Spuntino', 'Pranzo', 'Merenda', 'Cena', 'Altro'];

function foodPhotoConfidenceLabel(confidence) {
  const pct = Math.max(0, Math.min(1, Number(confidence) || 0)) * 100;
  if (pct >= 10) return `${Math.round(pct)}%`;
  if (pct >= 0.1) return `${fmtNum(pct, 1)}%`;
  return '<0,1%';
}

function renderFoodPhotoModal(modal) {
  const step = modal.step || 'camera';
  const addToDraft = !!modal.addToDraft;
  const targetMealName = modal.draftMealName || 'Pasto';
  const subtitle = step === 'result' ? (addToDraft ? 'Verifica e aggiungi al pasto' : 'Verifica e conferma') : 'Fotocamera o galleria';
  let body = '';
  let footer = '';
  const photoPreview = (max) => modal.photo ? `<div style="border-radius:16px;overflow:hidden;background:#0b0f0e;max-height:${max}px;display:grid;place-items:center"><img src="${modal.photo}" alt="Foto del piatto" style="max-width:100%;max-height:${max}px;display:block"></div>` : '';

  if (step === 'camera') {
    const camReady = !!modal.cameraReady && !modal.cameraError;
    body = `<div class="modal-body">
      <div style="position:relative;background:#0b0f0e;border-radius:16px;overflow:hidden;aspect-ratio:4/3;display:grid;place-items:center">
        <video id="food-camera-video" playsinline autoplay muted style="width:100%;height:100%;object-fit:cover;display:${camReady ? 'block' : 'none'}"></video>
        ${camReady ? '' : `<div style="padding:22px;text-align:center;color:#cbd5d1;max-width:420px">${modal.cameraError ? '' : '<span class="spinner" style="margin:0 auto 10px"></span>'}<div style="font-size:13.5px;line-height:1.45">${esc(modal.cameraError || 'Attivazione fotocamera…')}</div>${modal.cameraError ? '<div class="small" style="margin-top:8px;color:#9fb0aa">Puoi comunque scegliere una foto dalla galleria.</div>' : ''}</div>`}
      </div>
      <div class="info-box">${icon('camera', 17)}<span>Inquadra un solo piatto, da vicino e con buona luce. Il riconoscimento è automatico e approssimato: potrai verificare cibo, quantità e valori nutrizionali prima di aggiungerlo.</span></div>
      <div class="row wrap" style="justify-content:center">
        <label class="btn soft-blue" style="cursor:pointer">${icon('upload', 16)} Scegli dalla galleria<input type="file" id="food-photo-file" accept="image/*" data-change="foodPhotoFile" hidden></label>
        ${modal.cameraError ? `<button type="button" class="btn ghost" data-act="retryFoodCamera">${icon('rotate', 15)} Riprova fotocamera</button>` : ''}
      </div>
      <p class="hint">La foto viene elaborata solo nel browser: nessuna immagine viene inviata a Internet. La prima analisi può richiedere qualche secondo per caricare il modello locale.</p>
    </div>`;
    footer = `<div class="modal-foot"><button type="button" class="btn ghost" data-act="closeModal">Annulla</button><button type="button" class="btn primary" data-act="captureFoodPhoto"${camReady ? '' : ' disabled'}>${icon('camera', 16)} Scatta foto</button></div>`;
  } else if (step === 'analyzing') {
    body = `<div class="modal-body">
      ${photoPreview(340)}
      <div class="row" style="gap:12px;align-items:center"><span class="spinner"></span><div><strong>Analisi della foto…</strong><div class="small muted" id="food-photo-phase" style="margin-top:3px">${esc(modal.loadingPhase === 'analyzing' ? 'Riconoscimento del piatto in corso.' : 'Caricamento del modello di riconoscimento (solo la prima volta).')}</div></div></div>
      <p class="hint">Elaborazione locale nel browser: la foto non viene caricata su Internet.</p>
    </div>`;
  } else if (step === 'error') {
    body = `<div class="modal-body">
      ${photoPreview(280)}
      <div class="info-box amber">${icon('alert', 17)}<span>${esc(modal.error || 'Riconoscimento non riuscito.')}</span></div>
      <p class="hint">Puoi riprovare con un'altra foto oppure aggiungere l'alimento manualmente.</p>
    </div>`;
    footer = `<div class="modal-foot"><button type="button" class="btn ghost" data-act="closeModal">Chiudi</button><button type="button" class="btn primary" data-act="retryFoodCamera">${icon('camera', 16)} Riprova</button></div>`;
  } else if (step === 'result') {
    const results = modal.results || [];
    const idx = Math.min(Math.max(0, Number(modal.selectedIndex) || 0), results.length - 1);
    const manualFood = modal.manualId ? ((window.FoodRecognitionDB || []).find(f => f.id === modal.manualId) || null) : null;
    const sel = manualFood || results[idx] || results[0];
    const sortedFoods = [...(window.FoodRecognitionDB || [])].sort((a, b) => a.name.localeCompare(b.name, 'it'));
    const qty = Math.max(1, Math.min(3000, Number(modal.quantity) || 100));
    const override = modal.override || null;
    const shown = override || {
      kcal: Math.round(sel.kcal * qty / 100 * 10) / 10,
      protein: Math.round(sel.protein * qty / 100 * 10) / 10,
      carbs: Math.round(sel.carbs * qty / 100 * 10) / 10,
      fat: Math.round(sel.fat * qty / 100 * 10) / 10,
    };
    const mealName = addToDraft ? targetMealName : (FOOD_PHOTO_MEALS.includes(modal.mealName) ? modal.mealName : FOOD_PHOTO_MEALS[0]);
    const quickQty = [...new Set([50, 100, 150, 200, 250, sel.portion].filter(g => g >= 10 && g <= 1000))];
    body = `<div class="modal-body">
      <div class="row top" style="gap:12px;align-items:flex-start">
        <img src="${modal.photo}" alt="Foto del piatto" style="width:104px;height:104px;object-fit:cover;border-radius:14px;flex:0 0 104px;background:#0b0f0e">
        <div class="grow" style="min-width:0">
          <div class="tiny muted" style="font-weight:700;text-transform:uppercase;letter-spacing:.05em">Riconoscimento automatico</div>
          <strong style="font-size:16px;display:block;margin-top:2px">${esc(sel.name)}</strong>
          <div class="small muted" style="margin-top:2px">${manualFood ? 'Scelto manualmente dall\'elenco' : `${esc(sel.category)} · confidenza ${esc(foodPhotoConfidenceLabel(sel.confidence))}`}</div>
          ${!manualFood && sel.confidence < 0.5 ? `<div class="small" style="margin-top:5px;color:var(--amber)">Somiglianza non elevata: controlla le alternative o riprova con una foto più nitida.</div>` : ''}
        </div>
      </div>
      <div><span class="field-label">Cosa hai fotografato?</span>
        <div class="stack sm" style="margin-top:6px">${results.map((r, i) => { const active = !manualFood && i === idx; return `<button type="button" class="food-photo-choice ${active ? 'active' : ''}" data-act="selectFoodPhotoResult" data-index="${i}" style="display:flex;align-items:center;gap:10px;width:100%;text-align:left;padding:9px 11px;border-radius:12px;border:1.5px solid ${active ? 'var(--brand)' : 'var(--border)'};background:${active ? 'var(--brand-soft)' : 'var(--surface)'};cursor:pointer;color:inherit">
          <span class="tiny mono" style="font-weight:800;color:var(--muted)">${i + 1}</span>
          <span class="grow" style="min-width:0"><strong style="font-size:13px;display:block">${esc(r.name)}</strong><span class="tiny muted">${esc(r.category)}</span></span>
          <span class="tiny mono" style="font-weight:800;color:${active ? 'var(--brand-strong)' : 'var(--muted)'};white-space:nowrap">${esc(foodPhotoConfidenceLabel(r.confidence))}</span>
        </button>`; }).join('')}</div>
        <div class="field" style="margin-top:9px"><label for="food-photo-other">Non è tra le prime tre? Scegli dall'elenco</label><select class="input" id="food-photo-other" data-change="foodPhotoOther"><option value="">— Seleziona un alimento —</option>${sortedFoods.map(f => `<option value="${esc(f.id)}"${modal.manualId === f.id ? ' selected' : ''}>${esc(f.name)} · ${esc(f.category)}</option>`).join('')}</select></div>
      </div>
      ${addToDraft ? `<div class="info-box">${icon('utensils', 17)}<span>Verrà aggiunto al pasto <strong>${esc(targetMealName)}</strong>. Dopo l'aggiunta potrai modificare nome, quantità e valori con la matita.</span></div>` : ''}
      <div class="form-grid">
        <div class="field"><label for="food-photo-qty">Quantità (g)</label><input class="input" id="food-photo-qty" type="number" inputmode="decimal" min="1" max="3000" step="10" value="${esc(String(qty))}" data-change="foodPhotoQty"></div>
        ${addToDraft ? '' : `<div class="field"><label for="food-photo-meal">Pasto</label><select class="input" id="food-photo-meal" data-change="foodPhotoMeal">${FOOD_PHOTO_MEALS.map(m => `<option value="${esc(m)}"${m === mealName ? ' selected' : ''}>${esc(m)}</option>`).join('')}</select></div>`}
      </div>
      <div class="row wrap" style="gap:6px">${quickQty.map(g => `<button type="button" class="filter-chip ${qty === g ? 'active' : ''}" data-act="setFoodPhotoQty" data-qty="${g}">${g === sel.portion ? `Porzione ${g} g` : `${g} g`}</button>`).join('')}</div>
      <div>
        <span class="field-label">Valori nutrizionali per ${esc(String(qty))} g <span class="muted" style="font-weight:500">· modificabili manualmente</span></span>
        <div class="form-grid" style="margin-top:6px">
          <div class="field"><label for="food-photo-kcal">Calorie (kcal)</label><input class="input" id="food-photo-kcal" inputmode="decimal" value="${esc(inputNumValue(shown.kcal))}" data-change="foodPhotoKcal"></div>
          <div class="field"><label for="food-photo-protein">Proteine (g)</label><input class="input" id="food-photo-protein" inputmode="decimal" value="${esc(inputNumValue(shown.protein))}" data-change="foodPhotoProtein"></div>
          <div class="field"><label for="food-photo-carbs">Carboidrati (g)</label><input class="input" id="food-photo-carbs" inputmode="decimal" value="${esc(inputNumValue(shown.carbs))}" data-change="foodPhotoCarbs"></div>
          <div class="field"><label for="food-photo-fat">Grassi (g)</label><input class="input" id="food-photo-fat" inputmode="decimal" value="${esc(inputNumValue(shown.fat))}" data-change="foodPhotoFat"></div>
        </div>
        <div class="row between wrap" style="margin-top:6px;gap:6px">
          <span class="tiny muted">${override ? 'Valori modificati manualmente.' : 'Valori stimati da riferimenti per 100 g × quantità.'}</span>
          ${override ? `<button type="button" class="link-btn" data-act="resetFoodPhotoValues">Ripristina valori stimati</button>` : ''}
        </div>
      </div>
      <p class="hint">La porzione non viene misurata dalla foto: controlla il peso e correggi i valori se necessario. Il riconoscimento è approssimato e non sostituisce etichette o pareri professionali. Dopo l'aggiunta potrai comunque modificare o eliminare il pasto.</p>
    </div>`;
    footer = `<div class="modal-foot"><button type="button" class="btn ghost left" data-act="retryFoodCamera"${modal.busy ? ' disabled' : ''}>${icon('camera', 15)} Nuova foto</button><button type="button" class="btn ghost" data-act="closeModal"${modal.busy ? ' disabled' : ''}>Annulla</button><button type="button" class="btn ${addToDraft ? 'primary' : 'coral'}" data-act="confirmFoodPhoto"${modal.busy ? ' disabled' : ''}>${modal.busy ? '<span class="spinner"></span> Aggiunta…' : `${icon('check', 16)} Aggiungi a ${esc(mealName)}`}</button></div>`;
  }
  return modalShell(modal, { title: 'Riconosci alimento da foto', subtitle, body, footer, size: step === 'camera' || step === 'result' ? 'lg' : '' });
}

function renderExerciseModal(modal) {
  const d = modal.draft;
  const options = muscleGroups().map(g => `<option value="${esc(g)}"${d.muscleGroupRaw === g ? ' selected' : ''}>${esc(g)}</option>`).join('');
  const body = `<form data-form="exerciseEdit" novalidate>
    <div class="modal-body">
      <div class="field"><label for="ex-name">Nome esercizio</label><input class="input" id="ex-name" name="name" value="${esc(d.name)}" placeholder="Es. Panca piana" autocomplete="off"></div>
      <div class="form-grid">
        <div class="field"><label for="ex-group">Gruppo muscolare</label><select class="input" id="ex-group" name="muscleGroupRaw">${options}</select></div>
        <div class="field"><label for="ex-weight">Peso (kg)</label><input class="input" id="ex-weight" name="targetWeight" inputmode="decimal" value="${esc(d.targetWeight)}"></div>
        <div class="field"><label for="ex-sets">Serie</label><input class="input" id="ex-sets" name="targetSets" type="number" min="1" max="20" value="${esc(d.targetSets)}"></div>
        <div class="field"><label for="ex-reps">Ripetizioni</label><input class="input" id="ex-reps" name="targetReps" type="number" min="1" max="200" value="${esc(d.targetReps)}"></div>
        <div class="field"><label for="ex-rest">Recupero (secondi)</label><input class="input" id="ex-rest" name="restSeconds" type="number" min="0" max="3600" step="15" value="${esc(d.restSeconds)}"></div>
      </div>
      <div class="field"><label for="ex-desc">Descrizione (facoltativa)</label><textarea class="input" id="ex-desc" name="exerciseDescription" rows="2">${esc(d.exerciseDescription || '')}</textarea></div>
      <div class="field"><label for="ex-notes">Note personali (facoltative)</label><textarea class="input" id="ex-notes" name="notes" rows="2">${esc(d.notes || '')}</textarea></div>
      <p class="hint">Imposta 0 kg per gli esercizi a corpo libero. Il recupero è la pausa tra una serie e la successiva.</p>
    </div>
    <div class="modal-foot">
      <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
      <button type="submit" class="btn primary">${icon('check', 16)} Salva esercizio</button>
    </div>
  </form>`;
  return modalShell(modal, { title: modal.index !== null && modal.index !== undefined ? 'Modifica esercizio' : 'Nuovo esercizio', body, size: 'lg' });
}

function renderEventModal(modal) {
  const plans = [...(D()?.workoutPlans || [])].sort((a, b) => a.name.localeCompare(b.name, 'it'));
  if (!plans.length) {
    return modalShell(modal, {
      title: modal.eventId ? 'Modifica allenamento' : 'Nuovo allenamento',
      body: `<div class="modal-body"><div class="info-box amber">${icon('alert', 17)}<span>Nessuna scheda disponibile. Crea prima una scheda nella sezione Allenamento &gt; Schede, poi torna qui per programmare l'allenamento.</span></div></div>`,
      footer: `<div class="modal-foot"><button type="button" class="btn primary" data-act="closeModal">Ho capito</button></div>`,
      size: 'sm',
    });
  }
  const selectedId = modal.planId && plans.some(p => p.id === modal.planId) ? modal.planId : plans[0].id;
  const originalMissing = modal.eventId && modal.planId && !plans.some(p => p.id === modal.planId);
  const planField = modal.lockPlan
    ? `<div class="field"><span class="field-label">Scheda</span><div class="input" style="display:flex;align-items:center;gap:8px">${icon('dumbbell', 16)} ${esc(plans.find(p => p.id === selectedId)?.name || 'Scheda')}</div></div>`
    : `<div class="field"><label for="event-plan">Scheda</label><select class="input" id="event-plan" name="planID">${plans.map(p => `<option value="${esc(p.id)}"${p.id === selectedId ? ' selected' : ''}>${esc(p.name)} (${p.exercises.length} esercizi)</option>`).join('')}</select></div>`;
  const timeEnabled = !!modal.time;
  const body = `<form data-form="eventEdit" novalidate>
    <div class="modal-body">
      ${originalMissing ? `<div class="warn-strip">${icon('alert', 16)}<span>La scheda originale non è più disponibile. Seleziona una nuova scheda per questo evento.</span></div>` : ''}
      ${planField}
      <div class="form-grid">
        <div class="field"><label for="event-date">Giorno</label><input class="input" id="event-date" name="date" type="date" value="${esc(modal.date || todayStr())}"></div>
        <div class="field"><label for="event-time">Orario (facoltativo)</label><input class="input" id="event-time" name="time" type="time" value="${esc(modal.time || '18:00')}"></div>
      </div>
      <label class="row small" style="gap:7px;cursor:pointer"><input type="checkbox" id="event-time-enabled" name="timeEnabled"${timeEnabled ? ' checked' : ''}> Aggiungi orario</label>
      <div class="field"><label for="event-notes">Note (facoltative)</label><textarea class="input" id="event-notes" name="notes" rows="2" placeholder="Note per questo allenamento">${esc(modal.notes || '')}</textarea></div>
      <p class="hint">Se il giorno era segnato come riposo, l'evento di riposo verrà rimosso. La scheda originale non viene modificata.</p>
    </div>
    <div class="modal-foot">
      <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
      <button type="submit" class="btn primary">${icon('calendar', 16)} ${modal.eventId ? 'Salva modifiche' : 'Programma allenamento'}</button>
    </div>
  </form>`;
  return modalShell(modal, { title: modal.eventId ? 'Modifica allenamento' : 'Programma allenamento', body });
}

function renderAssignPlanModal(modal) {
  const plans = [...(D()?.nutritionPlans || [])];
  if (!plans.length) {
    return modalShell(modal, {
      title: 'Assegna piano',
      body: `<div class="modal-body"><div class="info-box amber">${icon('alert', 17)}<span>Nessun piano alimentare disponibile. Crea prima un piano nella sezione Alimentazione &gt; Piani.</span></div></div>`,
      footer: `<div class="modal-foot"><button type="button" class="btn primary" data-act="closeModal">Ho capito</button></div>`,
      size: 'sm',
    });
  }
  const selectedId = modal.planId && plans.some(p => p.id === modal.planId) ? modal.planId : (plans.find(p => p.meals.length) || plans[0]).id;
  const planField = modal.lockPlan
    ? `<div class="field"><span class="field-label">Piano alimentare</span><div class="input" style="display:flex;align-items:center;gap:8px">${icon('utensils', 16)} ${esc(plans.find(p => p.id === selectedId)?.name || 'Piano')}</div></div>`
    : `<div class="field"><label for="assign-plan">Piano alimentare</label><select class="input" id="assign-plan" name="planID">${plans.map(p => `<option value="${esc(p.id)}"${p.id === selectedId ? ' selected' : ''}>${esc(p.name)} (${p.meals.length} pasti${p.meals.length ? '' : ' - vuoto'})</option>`).join('')}</select></div>`;
  const dateField = modal.fixedDate
    ? `<div class="field"><span class="field-label">Giorno</span><div class="input" style="display:flex;align-items:center;gap:8px">${icon('calendar', 16)} ${esc(dateLongYMD(modal.date))}</div></div>`
    : `<div class="field"><label for="assign-date">Assegna a</label><input class="input" id="assign-date" name="date" type="date" value="${esc(modal.date || todayStr())}"></div>`;
  const body = `<form data-form="assignPlanDay" novalidate>
    <div class="modal-body">
      ${planField}
      ${dateField}
      <div class="info-box amber">${icon('info', 17)}<span>Se il giorno selezionato ha già un piano o pasti previsti, verranno sostituiti. I pasti già consumati restano invariati.</span></div>
      <p class="hint">Il piano viene copiato nella giornata: potrai modificarne i pasti previsti senza cambiare il piano originale. I valori nutrizionali restano quelli inseriti manualmente.</p>
    </div>
    <div class="modal-foot">
      <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
      <button type="submit" class="btn coral">${icon('calendar', 16)} Assegna piano</button>
    </div>
  </form>`;
  return modalShell(modal, { title: modal.title || 'Assegna piano a un giorno', body });
}

function renderMealModal(modal) {
  const d = modal.draft;
  const totals = draftTotals(d.items);
  const contextTitle = modal.context === 'planned' ? (modal.mealId ? 'Modifica pasto previsto' : 'Nuovo pasto previsto')
    : modal.context === 'consumed' ? (modal.mealId ? 'Modifica pasto consumato' : 'Nuovo pasto consumato')
      : (modal.index !== null && modal.index !== undefined ? 'Modifica pasto' : 'Nuovo pasto');
  const itemsHtml = d.items.length ? d.items.map((item, i) => `
    <div class="food-row">
      <div class="grow">
        <div class="food-name">${esc(item.name || 'Alimento senza nome')}</div>
        <div class="food-macros">${esc(fmtQty(item.quantity, item.unit))} · P ${fmtG(item.protein)} · C ${fmtG(item.carbs)} · G ${fmtG(item.fat)}</div>
        ${item.notes ? `<div class="food-note">${esc(item.notes)}</div>` : ''}
      </div>
      <div class="row" style="gap:4px;flex:0 0 auto">
        <span class="food-kcal">${fmtKcal(item.calories)}</span>
        <button type="button" class="icon-btn-plain" data-act="foodEditOpen" data-index="${i}" aria-label="Modifica alimento">${icon('edit', 15)}</button>
        <button type="button" class="icon-btn-plain" data-act="foodDelete" data-index="${i}" aria-label="Elimina alimento">${icon('trash', 15)}</button>
      </div>
    </div>`).join('') : '<p class="hint">Nessun alimento inserito. Aggiungi gli alimenti con quantità e valori nutrizionali.</p>';
  const body = `<form data-form="mealEdit" novalidate>
    <div class="modal-body">
      <div class="field"><label for="meal-name">Nome del pasto</label><input class="input" id="meal-name" list="meal-presets" data-modal-field="name" value="${esc(d.name)}" placeholder="Es. Colazione, Pranzo…" autocomplete="off">
        <datalist id="meal-presets"><option value="Colazione"></option><option value="Spuntino"></option><option value="Pranzo"></option><option value="Merenda"></option><option value="Cena"></option><option value="Altro pasto"></option></datalist>
      </div>
      <div class="field"><label for="meal-notes">Note del pasto (facoltative)</label><textarea class="input" id="meal-notes" data-modal-field="notes" rows="2">${esc(d.notes || '')}</textarea></div>
      <div class="row between wrap" style="gap:8px">
        <strong style="font-size:13px">Alimenti <span class="muted" style="font-weight:600">· ${d.items.length} · ${fmtKcal(totals.calories)}</span></strong>
        <div class="row wrap" style="gap:6px">
          <button type="button" class="btn sm soft-blue" data-act="openFoodCamera" data-day-key="${esc(modal.dayKey || '')}" data-date="${esc(modal.date || '')}">${icon('camera', 14)} Riconosci da foto</button>
          <button type="button" class="btn sm soft-coral" data-act="foodAddOpen">${icon('plus', 14)} Aggiungi alimento</button>
        </div>
      </div>
      <div class="stack sm">${itemsHtml}</div>
      <div class="macro-strip">
        <div class="macro-cell" style="color:var(--amber)"><strong>${fmtNum(totals.calories, 0)}</strong><small>kcal</small></div>
        <div class="macro-cell" style="color:var(--brand-strong)"><strong>${fmtNum(totals.protein, 1)}</strong><small>Proteine g</small></div>
        <div class="macro-cell" style="color:var(--blue)"><strong>${fmtNum(totals.carbs, 1)}</strong><small>Carboidrati g</small></div>
        <div class="macro-cell" style="color:var(--coral)"><strong>${fmtNum(totals.fat, 1)}</strong><small>Grassi g</small></div>
      </div>
      <p class="hint">I valori nutrizionali sono quelli inseriti manualmente oppure, per gli alimenti riconosciuti da foto, stime automatiche modificabili con la matita. Riconosci da foto: scatta o scegli un'immagine e controlla cibo, quantità e valori prima di salvare il pasto.</p>
    </div>
    <div class="modal-foot">
      <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
      <button type="submit" class="btn ${modal.context === 'consumed' ? 'primary' : modal.context === 'planned' ? 'primary' : 'coral'}">${icon('check', 16)} Salva pasto</button>
    </div>
  </form>`;
  return modalShell(modal, { title: contextTitle, body, size: 'lg' });
}

function renderFoodModal(modal) {
  const d = modal.draft;
  const body = `<form data-form="foodEdit" novalidate>
    <div class="modal-body">
      <div class="field"><label for="food-name">Nome alimento</label><input class="input" id="food-name" name="name" value="${esc(d.name)}" placeholder="Es. Pasta, Yogurt greco…" autocomplete="off"></div>
      <div class="form-grid">
        <div class="field"><label for="food-qty">Quantità</label><input class="input" id="food-qty" name="quantity" inputmode="decimal" value="${esc(d.quantity ? inputNumValue(d.quantity) : '')}" placeholder="100"></div>
        <div class="field"><label for="food-unit">Unità di misura</label><input class="input" id="food-unit" name="unit" value="${esc(d.unit || 'g')}" placeholder="g, ml, pz…" autocomplete="off"></div>
      </div>
      <div class="field"><span class="field-label">Valori nutrizionali per la quantità indicata</span>
        <div class="form-grid">
          <div class="field"><label for="food-kcal">Calorie (kcal)</label><input class="input" id="food-kcal" name="calories" inputmode="decimal" value="${esc(inputNumValue(d.calories || 0))}" placeholder="0"></div>
          <div class="field"><label for="food-prot">Proteine (g)</label><input class="input" id="food-prot" name="protein" inputmode="decimal" value="${esc(inputNumValue(d.protein || 0))}" placeholder="0"></div>
          <div class="field"><label for="food-carbs">Carboidrati (g)</label><input class="input" id="food-carbs" name="carbs" inputmode="decimal" value="${esc(inputNumValue(d.carbs || 0))}" placeholder="0"></div>
          <div class="field"><label for="food-fat">Grassi (g)</label><input class="input" id="food-fat" name="fat" inputmode="decimal" value="${esc(inputNumValue(d.fat || 0))}" placeholder="0"></div>
        </div>
      </div>
      <div class="field"><label for="food-notes">Note (facoltative)</label><textarea class="input" id="food-notes" name="notes" rows="2">${esc(d.notes || '')}</textarea></div>
      <p class="hint">Inserisci i valori riferiti alla quantità indicata, come riportati sull'etichetta o dalla tua fonte. Se l'alimento arriva dal riconoscimento da foto, questi sono valori stimati: controllali e modificali se necessario.</p>
    </div>
    <div class="modal-foot">
      <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
      <button type="submit" class="btn coral">${icon('check', 16)} Salva alimento</button>
    </div>
  </form>`;
  return modalShell(modal, { title: 'Alimento', body });
}
