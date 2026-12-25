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
      <div class="row between">
        <strong style="font-size:13px">Alimenti <span class="muted" style="font-weight:600">· ${d.items.length} · ${fmtKcal(totals.calories)}</span></strong>
        <button type="button" class="btn sm soft-coral" data-act="foodAddOpen">${icon('plus', 14)} Aggiungi alimento</button>
      </div>
      <div class="stack sm">${itemsHtml}</div>
      <div class="macro-strip">
        <div class="macro-cell" style="color:var(--amber)"><strong>${fmtNum(totals.calories, 0)}</strong><small>kcal</small></div>
        <div class="macro-cell" style="color:var(--brand-strong)"><strong>${fmtNum(totals.protein, 1)}</strong><small>Proteine g</small></div>
        <div class="macro-cell" style="color:var(--blue)"><strong>${fmtNum(totals.carbs, 1)}</strong><small>Carboidrati g</small></div>
        <div class="macro-cell" style="color:var(--coral)"><strong>${fmtNum(totals.fat, 1)}</strong><small>Grassi g</small></div>
      </div>
      <p class="hint">I valori nutrizionali sono quelli inseriti manualmente per la quantità indicata. Forma non stima né completa automaticamente i dati mancanti.</p>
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
        <div class="field"><label for="food-qty">Quantità</label><input class="input" id="food-qty" name="quantity" inputmode="decimal" value="${esc(d.quantity || '')}" placeholder="100"></div>
        <div class="field"><label for="food-unit">Unità di misura</label><input class="input" id="food-unit" name="unit" value="${esc(d.unit || 'g')}" placeholder="g, ml, pz…" autocomplete="off"></div>
      </div>
      <div class="field"><span class="field-label">Valori nutrizionali per la quantità indicata</span>
        <div class="form-grid">
          <div class="field"><label for="food-kcal">Calorie (kcal)</label><input class="input" id="food-kcal" name="calories" inputmode="decimal" value="${esc(d.calories || '')}" placeholder="0"></div>
          <div class="field"><label for="food-prot">Proteine (g)</label><input class="input" id="food-prot" name="protein" inputmode="decimal" value="${esc(d.protein || '')}" placeholder="0"></div>
          <div class="field"><label for="food-carbs">Carboidrati (g)</label><input class="input" id="food-carbs" name="carbs" inputmode="decimal" value="${esc(d.carbs || '')}" placeholder="0"></div>
          <div class="field"><label for="food-fat">Grassi (g)</label><input class="input" id="food-fat" name="fat" inputmode="decimal" value="${esc(d.fat || '')}" placeholder="0"></div>
        </div>
      </div>
      <div class="field"><label for="food-notes">Note (facoltative)</label><textarea class="input" id="food-notes" name="notes" rows="2">${esc(d.notes || '')}</textarea></div>
      <p class="hint">Inserisci i valori riferiti alla quantità indicata, come riportati sull'etichetta o dalla tua fonte. Forma non cerca valori online e non li stima.</p>
    </div>
    <div class="modal-foot">
      <button type="button" class="btn ghost" data-act="closeModal">Annulla</button>
      <button type="submit" class="btn coral">${icon('check', 16)} Salva alimento</button>
    </div>
  </form>`;
  return modalShell(modal, { title: 'Alimento', body });
}
