/* FormaWeb — lettura diretta dei file esportati da Apple Salute (export.zip / export.xml).
   I dati vengono interpretati nel browser e restituiti nel formato healthWorkouts di Forma. */
(function () {
  'use strict';

  // [codice HKWorkoutActivityType, nome italiano, simbolo SF] — coerente con l'app iOS Forma.
  const ACTIVITY = {
    HKWorkoutActivityTypeOther: [0, 'Altro allenamento', 'figure.mixed.cardio'],
    HKWorkoutActivityTypeAmericanFootball: [1, 'Football americano', 'figure.american.football'],
    HKWorkoutActivityTypeArchery: [2, "Tiro con l'arco", 'figure.archery'],
    HKWorkoutActivityTypeAustralianFootball: [3, 'Football australiano', 'figure.australian.football'],
    HKWorkoutActivityTypeBadminton: [4, 'Badminton', 'figure.badminton'],
    HKWorkoutActivityTypeBaseball: [5, 'Baseball', 'figure.baseball'],
    HKWorkoutActivityTypeBasketball: [6, 'Basket', 'figure.basketball'],
    HKWorkoutActivityTypeBowling: [7, 'Bowling', 'figure.bowling'],
    HKWorkoutActivityTypeBoxing: [8, 'Boxe', 'figure.boxing'],
    HKWorkoutActivityTypeClimbing: [9, 'Arrampicata', 'figure.climbing'],
    HKWorkoutActivityTypeCricket: [10, 'Cricket', 'figure.cricket'],
    HKWorkoutActivityTypeCrossTraining: [11, 'Cross training', 'figure.cross.training'],
    HKWorkoutActivityTypeCurling: [12, 'Curling', 'figure.curling'],
    HKWorkoutActivityTypeCycling: [13, 'Ciclismo', 'figure.outdoor.cycle'],
    HKWorkoutActivityTypeDance: [14, 'Danza', 'figure.dance'],
    HKWorkoutActivityTypeElliptical: [15, 'Ellittica', 'figure.elliptical'],
    HKWorkoutActivityTypeEquestrianSports: [16, 'Equitazione', 'figure.equestrian.sports'],
    HKWorkoutActivityTypeFencing: [17, 'Scherma', 'figure.fencing'],
    HKWorkoutActivityTypeFishing: [18, 'Pesca', 'figure.fishing'],
    HKWorkoutActivityTypeFunctionalStrengthTraining: [19, 'Allenamento funzionale', 'figure.strengthtraining.functional'],
    HKWorkoutActivityTypeGolf: [20, 'Golf', 'figure.golf'],
    HKWorkoutActivityTypeGymnastics: [21, 'Ginnastica', 'figure.gymnastics'],
    HKWorkoutActivityTypeHandball: [22, 'Pallamano', 'figure.handball'],
    HKWorkoutActivityTypeHiking: [23, 'Escursionismo', 'figure.hiking'],
    HKWorkoutActivityTypeHockey: [24, 'Hockey', 'figure.hockey'],
    HKWorkoutActivityTypeHunting: [25, 'Caccia', 'figure.hunting'],
    HKWorkoutActivityTypeLacrosse: [26, 'Lacrosse', 'figure.lacrosse'],
    HKWorkoutActivityTypeMartialArts: [27, 'Arti marziali', 'figure.martial.arts'],
    HKWorkoutActivityTypeMindAndBody: [28, 'Mente e corpo', 'figure.mind.and.body'],
    HKWorkoutActivityTypeMixedCardio: [29, 'Cardio misto', 'figure.mixed.cardio'],
    HKWorkoutActivityTypePaddleSports: [30, 'Sport con pagaia', 'figure.rower'],
    HKWorkoutActivityTypePlay: [31, 'Gioco', 'figure.play'],
    HKWorkoutActivityTypePreparationAndRecovery: [32, 'Recupero e defaticamento', 'figure.cooldown'],
    HKWorkoutActivityTypeRacquetball: [33, 'Racquetball', 'figure.racquetball'],
    HKWorkoutActivityTypeRowing: [34, 'Canottaggio', 'figure.rower'],
    HKWorkoutActivityTypeRugby: [35, 'Rugby', 'figure.rugby'],
    HKWorkoutActivityTypeRunning: [36, 'Corsa', 'figure.run'],
    HKWorkoutActivityTypeSailing: [37, 'Vela', 'sailboat.fill'],
    HKWorkoutActivityTypeSkatingSports: [38, 'Pattinaggio', 'figure.skating'],
    HKWorkoutActivityTypeSnowSports: [39, 'Sport sulla neve', 'figure.snowboarding'],
    HKWorkoutActivityTypeSoccer: [40, 'Calcio', 'figure.soccer'],
    HKWorkoutActivityTypeSoftball: [41, 'Softball', 'figure.softball'],
    HKWorkoutActivityTypeSquash: [42, 'Squash', 'figure.squash'],
    HKWorkoutActivityTypeStairClimbing: [43, 'Salita di scale', 'figure.stairs'],
    HKWorkoutActivityTypeStairs: [43, 'Salita di scale', 'figure.stairs'],
    HKWorkoutActivityTypeSurfingSports: [44, 'Surf', 'figure.surfing'],
    HKWorkoutActivityTypeSwimming: [45, 'Nuoto', 'figure.pool.swim'],
    HKWorkoutActivityTypeTableTennis: [46, 'Tennistavolo', 'figure.table.tennis'],
    HKWorkoutActivityTypeTennis: [47, 'Tennis', 'figure.tennis'],
    HKWorkoutActivityTypeTrackAndField: [48, 'Atletica', 'figure.track.and.field'],
    HKWorkoutActivityTypeTraditionalStrengthTraining: [49, 'Allenamento con i pesi', 'dumbbell.fill'],
    HKWorkoutActivityTypeVolleyball: [50, 'Pallavolo', 'figure.volleyball'],
    HKWorkoutActivityTypeWalking: [51, 'Camminata', 'figure.walk'],
    HKWorkoutActivityTypeWaterFitness: [52, 'Ginnastica in acqua', 'figure.water.fitness'],
    HKWorkoutActivityTypeWaterPolo: [53, 'Pallanuoto', 'figure.waterpolo'],
    HKWorkoutActivityTypeWaterSports: [54, 'Sport acquatici', 'drop.fill'],
    HKWorkoutActivityTypeWrestling: [55, 'Lotta', 'figure.wrestling'],
    HKWorkoutActivityTypeYoga: [56, 'Yoga', 'figure.yoga'],
    HKWorkoutActivityTypeBarre: [57, 'Barre', 'figure.flexibility'],
    HKWorkoutActivityTypeCoreTraining: [58, 'Core training', 'figure.core.training'],
    HKWorkoutActivityTypeCrossCountrySkiing: [59, 'Sci di fondo', 'figure.cross.country.skiing'],
    HKWorkoutActivityTypeDownhillSkiing: [60, 'Sci alpino', 'figure.skiing.downhill'],
    HKWorkoutActivityTypeFlexibility: [61, 'Mobilità', 'figure.flexibility'],
    HKWorkoutActivityTypeHighIntensityIntervalTraining: [62, 'HIIT', 'figure.highintensity.intervaltraining'],
    HKWorkoutActivityTypeJumpRope: [63, 'Corda', 'figure.jumprope'],
    HKWorkoutActivityTypeKickboxing: [64, 'Kickboxing', 'figure.kickboxing'],
    HKWorkoutActivityTypePilates: [65, 'Pilates', 'figure.pilates'],
    HKWorkoutActivityTypeSnowboarding: [66, 'Snowboard', 'figure.snowboarding'],
    HKWorkoutActivityTypeStepTraining: [67, 'Step', 'figure.step.training'],
    HKWorkoutActivityTypeWheelchairWalkPace: [68, 'Camminata in carrozzina', 'figure.roll'],
    HKWorkoutActivityTypeWheelchairRunPace: [69, 'Corsa in carrozzina', 'figure.roll'],
    HKWorkoutActivityTypeTaiChi: [70, 'Tai Chi', 'figure.mind.and.body'],
    HKWorkoutActivityTypeMixedMetabolicCardioTraining: [71, 'Cardio metabolico misto', 'figure.mixed.cardio'],
    HKWorkoutActivityTypeHandCycling: [72, 'Handbike', 'figure.hand.cycling'],
    HKWorkoutActivityTypeDiscSports: [73, 'Sport con disco', 'figure.disc.sports'],
    HKWorkoutActivityTypeFitnessGaming: [74, 'Fitness gaming', 'gamecontroller.fill'],
    HKWorkoutActivityTypeCardioDance: [75, 'Danza aerobica', 'figure.dance'],
    HKWorkoutActivityTypeSocialDance: [76, 'Ballo', 'figure.dance'],
    HKWorkoutActivityTypePickleball: [77, 'Pickleball', 'figure.tennis'],
    HKWorkoutActivityTypeCooldown: [78, 'Defaticamento', 'figure.cooldown'],
    HKWorkoutActivityTypeSwimBikeRun: [79, 'Triathlon', 'figure.pool.swim'],
    HKWorkoutActivityTypeTransition: [80, 'Transizione', 'figure.mixed.cardio'],
    HKWorkoutActivityTypeUnderwaterDiving: [81, 'Immersioni', 'figure.pool.swim']
  };

  const DISTANCE_LABELS = {
    HKQuantityTypeIdentifierDistanceWalkingRunning: 'Cammino e corsa',
    HKQuantityTypeIdentifierDistanceCycling: 'Ciclismo',
    HKQuantityTypeIdentifierDistanceSwimming: 'Nuoto',
    HKQuantityTypeIdentifierDistanceWheelchair: 'Sedia a rotelle',
    HKQuantityTypeIdentifierDistanceDownhillSnowSports: 'Sport sulla neve',
    HKQuantityTypeIdentifierDistanceRowing: 'Canottaggio',
    HKQuantityTypeIdentifierDistancePaddleSports: 'Pagaia',
    HKQuantityTypeIdentifierDistanceCrossCountrySkiing: 'Sci di fondo',
    HKQuantityTypeIdentifierDistanceSkatingSports: 'Pattinaggio'
  };

  const PREFERRED_DISTANCE = {
    HKWorkoutActivityTypeWalking: 'HKQuantityTypeIdentifierDistanceWalkingRunning',
    HKWorkoutActivityTypeRunning: 'HKQuantityTypeIdentifierDistanceWalkingRunning',
    HKWorkoutActivityTypeHiking: 'HKQuantityTypeIdentifierDistanceWalkingRunning',
    HKWorkoutActivityTypeCycling: 'HKQuantityTypeIdentifierDistanceCycling',
    HKWorkoutActivityTypeHandCycling: 'HKQuantityTypeIdentifierDistanceCycling',
    HKWorkoutActivityTypeSwimming: 'HKQuantityTypeIdentifierDistanceSwimming',
    HKWorkoutActivityTypeWheelchairWalkPace: 'HKQuantityTypeIdentifierDistanceWheelchair',
    HKWorkoutActivityTypeWheelchairRunPace: 'HKQuantityTypeIdentifierDistanceWheelchair',
    HKWorkoutActivityTypeDownhillSkiing: 'HKQuantityTypeIdentifierDistanceDownhillSnowSports',
    HKWorkoutActivityTypeSnowboarding: 'HKQuantityTypeIdentifierDistanceDownhillSnowSports',
    HKWorkoutActivityTypeSnowSports: 'HKQuantityTypeIdentifierDistanceDownhillSnowSports',
    HKWorkoutActivityTypeRowing: 'HKQuantityTypeIdentifierDistanceRowing',
    HKWorkoutActivityTypePaddleSports: 'HKQuantityTypeIdentifierDistancePaddleSports',
    HKWorkoutActivityTypeCrossCountrySkiing: 'HKQuantityTypeIdentifierDistanceCrossCountrySkiing',
    HKWorkoutActivityTypeSkatingSports: 'HKQuantityTypeIdentifierDistanceSkatingSports'
  };

  function nowIso() { return new Date().toISOString().replace(/\.\d{3}Z$/, 'Z'); }
  function isoZ(ms) { return new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z'); }
  function roundTo(value, digits) { const f = Math.pow(10, digits); return Math.round(value * f) / f; }

  function decodeXml(text) {
    return String(text).replace(/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);/g, (all, entity) => {
      if (entity === 'amp') return '&';
      if (entity === 'lt') return '<';
      if (entity === 'gt') return '>';
      if (entity === 'quot') return '"';
      if (entity === 'apos') return "'";
      if (entity[0] === '#') {
        const code = entity[1] === 'x' || entity[1] === 'X' ? parseInt(entity.slice(2), 16) : parseInt(entity.slice(1), 10);
        if (Number.isFinite(code) && code > 0 && code <= 0x10FFFF) {
          try { return String.fromCodePoint(code); } catch (err) { return all; }
        }
      }
      return all;
    });
  }

  function parseAttributes(tag) {
    const attrs = {};
    if (!tag) return attrs;
    const re = /([A-Za-z_:][\w:.-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/g;
    let m;
    while ((m = re.exec(tag))) {
      const raw = m[2] !== undefined ? m[2] : m[3];
      attrs[m[1]] = decodeXml(raw);
    }
    return attrs;
  }

  function parseNumber(value) {
    if (value === null || value === undefined) return null;
    const s = String(value).trim().replace(',', '.');
    if (!s) return null;
    const n = Number(s);
    return Number.isFinite(n) ? n : null;
  }

  function parseAppleDate(value) {
    if (!value) return null;
    const s = String(value).trim();
    const m = /^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?\s*([+-])(\d{2}):?(\d{2})$/.exec(s);
    if (m) {
      const millis = m[7] ? Math.round(Number('0.' + m[7]) * 1000) : 0;
      const localAsUtc = Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]), millis);
      const offsetMinutes = (m[8] === '-' ? -1 : 1) * (Number(m[9]) * 60 + Number(m[10]));
      return localAsUtc - offsetMinutes * 60000;
    }
    const t = Date.parse(s);
    return Number.isNaN(t) ? null : t;
  }

  function convertEnergy(value, unit) {
    if (value === null) return null;
    const u = String(unit || 'kcal').trim().toLowerCase();
    if (u === 'kcal' || u === 'cal') return value;
    if (u === 'kj') return value / 4.184;
    if (u === 'j') return value / 4184;
    return null;
  }

  function convertDistance(value, unit) {
    if (value === null) return null;
    const u = String(unit || '').trim().toLowerCase();
    if (u === 'm' || u === 'meter' || u === 'meters') return value;
    if (u === 'km') return value * 1000;
    if (u === 'mi' || u === 'mile' || u === 'miles') return value * 1609.344;
    if (u === 'yd' || u === 'yard' || u === 'yards') return value * 0.9144;
    if (u === 'ft' || u === 'foot' || u === 'feet') return value * 0.3048;
    if (u === 'cm') return value / 100;
    return null;
  }

  function convertDuration(value, unit) {
    if (value === null) return null;
    const u = String(unit || 'min').trim().toLowerCase();
    if (u === 'min' || u === 'minute' || u === 'minutes') return value * 60;
    if (u === 's' || u === 'sec' || u === 'second' || u === 'seconds') return value;
    if (u === 'hr' || u === 'h' || u === 'hour' || u === 'hours') return value * 3600;
    if (u === 'ms') return value / 1000;
    return null;
  }

  function convertHeartRate(value, unit) {
    if (value === null) return null;
    const u = String(unit || 'count/min').trim().toLowerCase();
    if (u === 'count/min' || u === 'bpm' || u === 'count/minute') return value;
    return null;
  }

  function parseDeviceName(raw) {
    if (!raw) return null;
    const text = String(raw).trim();
    if (!text) return null;
    const m = /(?:^|[<,\s])name\s*:\s*([^,>]+)/i.exec(text);
    if (m && m[1].trim()) return m[1].trim();
    const cleaned = text.replace(/^<<?|>>?$/g, '').trim();
    return cleaned || null;
  }

  function activityInfo(type) {
    const found = ACTIVITY[type];
    if (found) return { raw: found[0], name: found[1], symbol: found[2] };
    return { raw: 0, name: 'Allenamento', symbol: 'figure.mixed.cardio' };
  }

  function uuidFromString(input) {
    let h1 = 0x811c9dc5, h2 = 0x9e3779b9, h3 = 0x85ebca6b, h4 = 0xc2b2ae35;
    for (let i = 0; i < input.length; i++) {
      const c = input.charCodeAt(i);
      h1 = Math.imul(h1 ^ c, 0x01000193) >>> 0;
      h2 = Math.imul(h2 ^ c, 0x85ebca6b) >>> 0;
      h3 = Math.imul(h3 ^ c, 0xc2b2ae35) >>> 0;
      h4 = Math.imul(h4 ^ c, 0x27d4eb2f) >>> 0;
    }
    const hex = n => (n >>> 0).toString(16).padStart(8, '0');
    const a = hex(h1), b = hex(h2), c = hex(h3), d = hex(h4);
    return `${a}-${b.slice(0, 4)}-4${b.slice(4, 7)}-8${c.slice(0, 3)}-${c.slice(3)}${d.slice(0, 7)}`;
  }

  function externalUuid(raw) {
    const text = String(raw || '').trim();
    if (!text) return '';
    if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(text)) return text.toLowerCase();
    return text.length <= 128 ? text : uuidFromString(text);
  }

  function parseHealthXml(xml) {
    const text = String(xml || '').replace(/^\uFEFF/, '');
    if (!text.trim()) throw new Error('Il file è vuoto.');
    if (!text.includes('<HealthData') && !text.includes('<Workout')) {
      if (/^\s*[\{\[]/.test(text)) throw new Error('Il file selezionato è un JSON, non un\'esportazione di Apple Salute. Per i backup di Forma usa «Importa backup JSON».');
      throw new Error('Il file non sembra un\'esportazione di Apple Salute. Seleziona export.zip oppure export.xml esportato dall\'app Salute.');
    }

    const workouts = [];
    const seenUuids = new Set();
    const workoutRe = /<Workout\b([^>]*?)(?:\/>|>([\s\S]*?)<\/Workout>)/g;
    let match;
    while ((match = workoutRe.exec(text))) {
      const attrs = parseAttributes(match[1]);
      const block = match[2] || '';
      const activityType = attrs.workoutActivityType || 'HKWorkoutActivityTypeOther';
      const startMs = parseAppleDate(attrs.startDate);
      if (startMs === null) continue;
      const parsedEnd = parseAppleDate(attrs.endDate);
      const endMs = parsedEnd !== null && parsedEnd >= startMs ? parsedEnd : startMs;
      let durationSeconds = convertDuration(parseNumber(attrs.duration), attrs.durationUnit);
      if (durationSeconds === null || durationSeconds <= 0) durationSeconds = Math.max(0, (endMs - startMs) / 1000);

      let activeEnergyKcal = null;
      let distanceMeters = null;
      let distanceTypeName = null;
      let statAvgHr = null;
      let statMaxHr = null;
      let metadata = {};
      const preferredDistanceType = PREFERRED_DISTANCE[activityType] || null;
      let preferredDistanceStat = null;
      let fallbackDistanceStat = null;
      let energyStat = null;

      const statRe = /<WorkoutStatistics\b([^>]*?)\/?>/g;
      let sm;
      while ((sm = statRe.exec(block))) {
        const st = parseAttributes(sm[1]);
        const type = st.type || '';
        if (type === 'HKQuantityTypeIdentifierActiveEnergyBurned') {
          energyStat = st;
        } else if (type === 'HKQuantityTypeIdentifierHeartRate') {
          const avg = parseNumber(st.average);
          if (avg !== null && avg > 0) statAvgHr = avg;
          const max = parseNumber(st.maximum !== undefined ? st.maximum : st.max);
          if (max !== null && max > 0) statMaxHr = max;
        } else if (DISTANCE_LABELS[type]) {
          if (preferredDistanceType && type === preferredDistanceType) preferredDistanceStat = st;
          else if (!fallbackDistanceStat) fallbackDistanceStat = st;
        }
      }
      const metaRe = /<MetadataEntry\b([^>]*?)\/?>/g;
      let mm;
      while ((mm = metaRe.exec(block))) {
        const meta = parseAttributes(mm[1]);
        if (meta.key) metadata[meta.key] = meta.value || '';
      }

      if (energyStat) {
        activeEnergyKcal = convertEnergy(parseNumber(energyStat.sum), energyStat.unit);
      }
      if (activeEnergyKcal === null) {
        activeEnergyKcal = convertEnergy(parseNumber(attrs.totalEnergyBurned), attrs.totalEnergyBurnedUnit);
      }

      const distanceStat = preferredDistanceStat || fallbackDistanceStat;
      if (distanceStat) {
        distanceMeters = convertDistance(parseNumber(distanceStat.sum), distanceStat.unit);
        if (distanceMeters !== null) distanceTypeName = DISTANCE_LABELS[distanceStat.type] || null;
      }
      if (distanceMeters === null) {
        distanceMeters = convertDistance(parseNumber(attrs.totalDistance), attrs.totalDistanceUnit);
        if (distanceMeters !== null && preferredDistanceType) distanceTypeName = DISTANCE_LABELS[preferredDistanceType] || null;
      }

      const info = activityInfo(activityType);
      const rawSource = attrs.sourceName || '';
      const fallbackKey = [activityType, String(startMs), String(endMs), rawSource, durationSeconds.toFixed(3)].join('|');
      const providedUuid = externalUuid(attrs.uuid || metadata.HKExternalUUID || metadata.HKMetadataKeyExternalUUID || '');
      if (providedUuid && seenUuids.has(providedUuid)) continue;
      let uuid = providedUuid || uuidFromString(fallbackKey);
      let attempt = 1;
      while (seenUuids.has(uuid)) uuid = uuidFromString(fallbackKey + '#' + (attempt++));
      seenUuids.add(uuid);

      workouts.push({
        healthKitUUID: uuid, activityTypeRaw: info.raw, activityName: info.name, symbolName: info.symbol,
        startDate: isoZ(startMs), endDate: isoZ(endMs), durationSeconds: roundTo(Math.max(0, durationSeconds), 3),
        activeEnergyKcal: activeEnergyKcal !== null && activeEnergyKcal >= 0 ? roundTo(activeEnergyKcal, 3) : null,
        distanceMeters: distanceMeters !== null && distanceMeters >= 0 ? roundTo(distanceMeters, 3) : null,
        distanceTypeName,
        averageHeartRate: null, maxHeartRate: null,
        sourceName: rawSource, sourceBundleID: '', deviceName: parseDeviceName(attrs.device || ''),
        importedAt: nowIso(), heartRateSamples: [],
        _startMs: startMs, _endMs: endMs, _statAvgHr: statAvgHr, _statMaxHr: statMaxHr
      });
    }

    if (!workouts.length) {
      throw new Error('Il file Apple Salute non contiene allenamenti. Forma importa gli allenamenti e la frequenza cardiaca associata: prova a riesportare tutti i dati di salute dall\'app Salute.');
    }

    // Associa i campioni di frequenza cardiaca ai workout in base all'intervallo temporale.
    const byStart = workouts.slice().sort((a, b) => a._startMs - b._startMs);
    const hrRe = /<Record\b(?=[^>]*\btype="HKQuantityTypeIdentifierHeartRate")([^>]*?)\/?>/g;
    let hrm;
    let heartRateRecordsUsed = 0;
    while ((hrm = hrRe.exec(text))) {
      const a = parseAttributes(hrm[1]);
      const t = parseAppleDate(a.startDate || a.creationDate);
      if (t === null) continue;
      const bpm = convertHeartRate(parseNumber(a.value), a.unit);
      if (bpm === null || bpm <= 0 || bpm > 300) continue;
      let lo = 0, hi = byStart.length - 1, idx = -1;
      while (lo <= hi) {
        const mid = (lo + hi) >> 1;
        if (byStart[mid]._startMs <= t) { idx = mid; lo = mid + 1; } else hi = mid - 1;
      }
      if (idx < 0) continue;
      // Attach each sample to one workout only: the most recently started
      // workout containing it (the most specific in overlaps). Scan all
      // earlier starts so a long workout is not hidden by many short ones.
      let target = null;
      for (let j = idx; j >= 0; j--) {
        const w = byStart[j];
        if (t >= w._startMs && t <= w._endMs) { target = w; break; }
      }
      if (target) {
        target.heartRateSamples.push({ _ms: t, bpm });
        heartRateRecordsUsed++;
      }
    }

    let sampleCount = 0;
    let heartRateWorkouts = 0;
    for (const w of workouts) {
      w.heartRateSamples.sort((a, b) => a._ms - b._ms);
      let sum = 0;
      let max = null;
      w.heartRateSamples = w.heartRateSamples.map(sample => {
        const bpm = roundTo(sample.bpm, 2);
        sum += bpm;
        if (max === null || bpm > max) max = bpm;
        return { id: uid(), timestamp: isoZ(sample._ms), bpm };
      });
      const sampleAvg = w.heartRateSamples.length ? sum / w.heartRateSamples.length : null;
      w.averageHeartRate = w._statAvgHr !== null ? roundTo(w._statAvgHr, 2) : (sampleAvg !== null ? roundTo(sampleAvg, 2) : null);
      const maxCandidates = [w._statMaxHr, max].filter(v => v !== null && v !== undefined);
      w.maxHeartRate = maxCandidates.length ? roundTo(Math.max(...maxCandidates), 2) : null;
      if (w.averageHeartRate !== null || w.maxHeartRate !== null) heartRateWorkouts++;
      sampleCount += w.heartRateSamples.length;
      delete w._startMs; delete w._endMs; delete w._statAvgHr; delete w._statMaxHr;
    }

    workouts.sort((a, b) => new Date(b.startDate) - new Date(a.startDate));
    let periodStartMs = Infinity, periodEndMs = -Infinity;
    for (const w of workouts) {
      periodStartMs = Math.min(periodStartMs, new Date(w.startDate).getTime());
      periodEndMs = Math.max(periodEndMs, new Date(w.endDate).getTime());
    }
    return {
      workouts, workoutCount: workouts.length, sampleCount, heartRateWorkouts, heartRateRecordsUsed,
      periodStart: isoZ(periodStartMs), periodEnd: isoZ(periodEndMs),
      withEnergyCount: workouts.filter(w => w.activeEnergyKcal !== null).length,
      withDistanceCount: workouts.filter(w => w.distanceMeters !== null).length
    };
  }

  function readBuffer(file) {
    if (file && typeof file.arrayBuffer === 'function') return file.arrayBuffer();
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result);
      reader.onerror = () => reject(new Error('Impossibile leggere il file selezionato.'));
      reader.readAsArrayBuffer(file);
    });
  }

  function isZipBytes(bytes) {
    return bytes.length >= 4 && bytes[0] === 0x50 && bytes[1] === 0x4B && (bytes[2] === 0x03 || bytes[2] === 0x05 || bytes[2] === 0x07);
  }

  async function parseFile(file) {
    if (!file) throw new Error('Nessun file selezionato.');
    if (file.size && file.size > 150 * 1024 * 1024) throw new Error('Il file Apple Salute è troppo grande (massimo 150 MB).');
    const name = file.name || '';
    const buffer = await readBuffer(file);
    const bytes = new Uint8Array(buffer);
    let xml = '';
    if (isZipBytes(bytes)) {
      const lib = window.fflate;
      if (!lib || typeof lib.unzipSync !== 'function') throw new Error('Libreria ZIP non caricata: impossibile leggere export.zip.');
      let files;
      let exportEntries = 0;
      let decompressedBytes = 0;
      try {
        files = lib.unzipSync(bytes, { filter: f => {
          if (!/(^|\/)export\.xml$/i.test(f.name || '')) return false;
          exportEntries++;
          decompressedBytes += Number(f.originalSize || 0);
          if (exportEntries > 4 || decompressedBytes > 512 * 1024 * 1024) throw new Error('archivio troppo grande o con troppi export.xml');
          return true;
        } });
      } catch (err) {
        throw new Error('Impossibile decomprimere il file ZIP di Apple Salute: ' + (err && err.message ? err.message : 'archivio non valido') + '.');
      }
      const names = Object.keys(files || {}).sort((a, b) => a.length - b.length);
      if (!names.length) {
        throw new Error('Nel file ZIP non è stato trovato export.xml di Apple Salute. Seleziona il file export.zip creato da Salute oppure export.xml estratto.');
      }
      if (files[names[0]].length > 512 * 1024 * 1024) throw new Error('Il file export.xml è troppo grande.');
      xml = new TextDecoder('utf-8').decode(files[names[0]]);
    } else if (/\.zip$/i.test(name)) {
      throw new Error('Il file ha estensione .zip ma non è un archivio ZIP valido.');
    } else {
      xml = new TextDecoder('utf-8').decode(bytes);
    }
    const parsed = parseHealthXml(xml);
    return { ...parsed, fileName: name, fileSize: file.size || bytes.length };
  }

  window.HealthImport = { parseFile, parseHealthXml, parseAppleDate };
})();
