/* FormaWeb — riconoscimento alimento da foto, locale nel browser.
   Sistema ibrido:
   1) ConvNeXt-Tiny fine-tuned su Food-101 (ONNX quantizzato): riconosce con alta accuratezza
      i piatti del dataset Food-101 (pizza, pasta, lasagne, risotti, dolci, piatti internazionali...).
   2) MobileCLIP S0 (ONNX fp16) + embedding precalcolati: copre i cibi italiani e comuni non
      presenti in Food-101 (torrone, focaccia, cereali, panettone, polenta, arancini, frutta, ecc.).
   Se il classificatore Food-101 è sicuro (probabilità >= 0.75) vince; altrimenti si usa
   MobileCLIP. La fusione aggiunge alternative utili per la conferma manuale.
   Nessuna immagine o richiesta viene inviata a server esterni. */
(function () {
  'use strict';

  const ORT_BASE = '/vendor/ort/';
  const CLIP_MODEL_URL = '/vendor/food-model/vision_model_fp16.onnx';
  const FOOD_MODEL_URL = '/vendor/food-model/food101_convnext_tiny_q8.onnx';
  const EMBEDDINGS_URL = '/vendor/food-model/food_embeddings.json';
  const CLIP_SIZE = 256;
  const CLIP_DIM = 512;
  const FOOD_SIZE = 224;
  const CLIP_SCALE = 100;
  const FOOD101_THRESHOLD = 0.75;

  const FOOD101_LABELS = ["apple_pie", "baby_back_ribs", "baklava", "beef_carpaccio", "beef_tartare", "beet_salad", "beignets", "bibimbap", "bread_pudding", "breakfast_burrito", "bruschetta", "caesar_salad", "cannoli", "caprese_salad", "carrot_cake", "ceviche", "cheesecake", "cheese_plate", "chicken_curry", "chicken_quesadilla", "chicken_wings", "chocolate_cake", "chocolate_mousse", "churros", "clam_chowder", "club_sandwich", "crab_cakes", "creme_brulee", "croque_madame", "cup_cakes", "deviled_eggs", "donuts", "dumplings", "edamame", "eggs_benedict", "escargots", "falafel", "filet_mignon", "fish_and_chips", "foie_gras", "french_fries", "french_onion_soup", "french_toast", "fried_calamari", "fried_rice", "frozen_yogurt", "garlic_bread", "gnocchi", "greek_salad", "grilled_cheese_sandwich", "grilled_salmon", "guacamole", "gyoza", "hamburger", "hot_and_sour_soup", "hot_dog", "huevos_rancheros", "hummus", "ice_cream", "lasagna", "lobster_bisque", "lobster_roll_sandwich", "macaroni_and_cheese", "macarons", "miso_soup", "mussels", "nachos", "omelette", "onion_rings", "oysters", "pad_thai", "paella", "pancakes", "panna_cotta", "peking_duck", "pho", "pizza", "pork_chop", "poutine", "prime_rib", "pulled_pork_sandwich", "ramen", "ravioli", "red_velvet_cake", "risotto", "samosa", "sashimi", "scallops", "seaweed_salad", "shrimp_and_grits", "spaghetti_bolognese", "spaghetti_carbonara", "spring_rolls", "steak", "strawberry_shortcake", "sushi", "tacos", "takoyaki", "tiramisu", "tuna_tartare", "waffles"];
  const FOOD101_TO_DB = {"pizza": "pizza_margherita", "spaghetti_bolognese": "spaghetti_ragu", "spaghetti_carbonara": "spaghetti_carbonara", "lasagna": "lasagna", "risotto": "risotto", "ravioli": "ravioli", "gnocchi": "gnocchi", "bruschetta": "bruschetta", "caesar_salad": "insalata_caesar", "greek_salad": "insalata_greca", "caprese_salad": "caprese", "hamburger": "hamburger", "french_fries": "patatine", "hot_dog": "hotdog", "club_sandwich": "club_sandwich", "grilled_cheese_sandwich": "toast", "fish_and_chips": "fish_chips", "grilled_salmon": "salmone", "steak": "bistecca", "filet_mignon": "bistecca", "omelette": "omelette", "sushi": "sushi", "sashimi": "sashimi", "ramen": "ramen", "fried_rice": "riso_saltato", "gyoza": "gyoza", "dumplings": "gyoza", "spring_rolls": "involtini", "falafel": "falafel", "hummus": "hummus", "tiramisu": "tiramisu", "panna_cotta": "pannacotta", "cheesecake": "cheesecake", "ice_cream": "gelato", "frozen_yogurt": "gelato", "apple_pie": "torta_mele", "chocolate_cake": "torta_cioccolato", "paella": "paella"};

  const state = {
    loading: null,
    ort: null,
    clipSession: null,
    foodSession: null,
    embeddings: null,
    foodsById: null,
  };

  function loadScript(src) {
    return new Promise((resolve, reject) => {
      const existing = document.querySelector(`script[data-food-ai="${src}"]`);
      if (existing) {
        if (existing.dataset.loaded === '1') { resolve(); return; }
        existing.addEventListener('load', () => resolve(), { once: true });
        existing.addEventListener('error', () => reject(new Error('Impossibile caricare il motore di riconoscimento.')), { once: true });
        return;
      }
      const script = document.createElement('script');
      script.src = src;
      script.async = true;
      script.dataset.foodAi = src;
      script.addEventListener('load', () => { script.dataset.loaded = '1'; resolve(); }, { once: true });
      script.addEventListener('error', () => reject(new Error('Impossibile caricare il motore di riconoscimento.')), { once: true });
      document.head.appendChild(script);
    });
  }

  async function ensureLoaded() {
    if (state.clipSession && state.foodSession && state.embeddings && state.ort && state.foodsById) return state;
    if (state.loading) return state.loading;
    state.loading = (async () => {
      if (!window.ort) await loadScript(`${ORT_BASE}ort.min.js`);
      const ort = window.ort;
      if (!ort || !ort.InferenceSession) throw new Error('Motore di riconoscimento non disponibile in questo browser.');
      ort.env.wasm.wasmPaths = ORT_BASE;
      ort.env.wasm.numThreads = 1;
      ort.env.logLevel = 'error';

      const foods = Array.isArray(window.FoodRecognitionDB) ? window.FoodRecognitionDB : [];
      if (!foods.length) throw new Error('Archivio alimenti per il riconoscimento non caricato.');
      const foodsById = {};
      for (const food of foods) foodsById[food.id] = food;

      const options = { executionProviders: ['wasm'], graphOptimizationLevel: 'all' };
      const [embeddings, clipSession, foodSession] = await Promise.all([
        fetch(EMBEDDINGS_URL, { cache: 'force-cache' }).then(response => {
          if (!response.ok) throw new Error('Dati di riconoscimento non disponibili.');
          return response.json();
        }),
        ort.InferenceSession.create(CLIP_MODEL_URL, options).catch(err => {
          throw new Error(`Modello di riconoscimento non caricabile: ${err && err.message ? err.message : 'errore sconosciuto'}.`);
        }),
        ort.InferenceSession.create(FOOD_MODEL_URL, options).catch(err => {
          throw new Error(`Modello di riconoscimento non caricabile: ${err && err.message ? err.message : 'errore sconosciuto'}.`);
        }),
      ]);
      if (!embeddings || !embeddings.labels) throw new Error('Dati di riconoscimento non validi.');

      state.ort = ort;
      state.clipSession = clipSession;
      state.foodSession = foodSession;
      state.embeddings = embeddings;
      state.foodsById = foodsById;
      return state;
    })();
    try {
      return await state.loading;
    } catch (err) {
      state.loading = null;
      throw err;
    }
  }

  // Ritaglio quadrato centrale + ridimensionamento. Restituisce i pixel RGBA dal canvas.
  function centerSquarePixels(img, size) {
    const width = img.naturalWidth || img.width;
    const height = img.naturalHeight || img.height;
    if (!width || !height) throw new Error('Immagine non valida.');
    const side = Math.min(width, height);
    const sx = (width - side) / 2;
    const sy = (height - side) / 2;
    const canvas = document.createElement('canvas');
    canvas.width = size;
    canvas.height = size;
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    if (!ctx) throw new Error('Impossibile elaborare l\'immagine in questo browser.');
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(img, sx, sy, side, side, 0, 0, size, size);
    return ctx.getImageData(0, 0, size, size).data;
  }

  // MobileCLIP: 256x256, RGB in [0,1], CHW.
  function preprocessClip(img) {
    const rgba = centerSquarePixels(img, CLIP_SIZE);
    const plane = CLIP_SIZE * CLIP_SIZE;
    const out = new Float32Array(3 * plane);
    for (let i = 0, p = 0; i < rgba.length; i += 4, p++) {
      out[p] = rgba[i] / 255;
      out[plane + p] = rgba[i + 1] / 255;
      out[2 * plane + p] = rgba[i + 2] / 255;
    }
    return out;
  }

  // ConvNeXt Food-101: 224x224, normalizzazione ImageNet, CHW.
  function preprocessFood(img) {
    const rgba = centerSquarePixels(img, FOOD_SIZE);
    const plane = FOOD_SIZE * FOOD_SIZE;
    const out = new Float32Array(3 * plane);
    for (let i = 0, p = 0; i < rgba.length; i += 4, p++) {
      out[p] = (rgba[i] / 255 - 0.485) / 0.229;
      out[plane + p] = (rgba[i + 1] / 255 - 0.456) / 0.224;
      out[2 * plane + p] = (rgba[i + 2] / 255 - 0.406) / 0.225;
    }
    return out;
  }

  function rankClip(embed, labels, foodsById) {
    const data = embed.data;
    const dim = embed.dims && embed.dims.length > 1 ? embed.dims[1] : CLIP_DIM;
    let norm = 0;
    for (let j = 0; j < dim; j++) norm += data[j] * data[j];
    norm = Math.sqrt(norm) || 1;
    const scored = [];
    for (const id of Object.keys(labels)) {
      if (!foodsById[id]) continue;
      const vector = labels[id];
      const n = Math.min(dim, vector.length);
      let dot = 0;
      for (let j = 0; j < n; j++) dot += vector[j] * data[j];
      scored.push({ id, similarity: dot / norm });
    }
    scored.sort((a, b) => b.similarity - a.similarity);
    if (!scored.length) return [];
    const maxSim = scored[0].similarity;
    let sum = 0;
    const exps = scored.map(item => {
      const value = Math.exp((item.similarity - maxSim) * CLIP_SCALE);
      sum += value;
      return value;
    });
    return scored.map((item, index) => ({
      id: item.id, confidence: exps[index] / (sum || 1), similarity: item.similarity, source: 'clip',
    }));
  }

  function rankFood(logits) {
    let max = -Infinity;
    for (let i = 0; i < logits.length; i++) if (logits[i] > max) max = logits[i];
    let sum = 0;
    const probs = new Array(logits.length);
    for (let i = 0; i < logits.length; i++) {
      const value = Math.exp(logits[i] - max);
      probs[i] = value;
      sum += value;
    }
    sum = sum || 1;
    const order = Array.from(logits, (_, index) => index).sort((a, b) => logits[b] - logits[a]);
    const mapped = [];
    const used = new Set();
    for (const index of order) {
      const id = FOOD101_TO_DB[FOOD101_LABELS[index]];
      if (!id || used.has(id)) continue;
      used.add(id);
      mapped.push({ id, confidence: probs[index] / sum, source: 'food101' });
      if (mapped.length >= 5) break;
    }
    const topIndex = order[0];
    const topUnmapped = !FOOD101_TO_DB[FOOD101_LABELS[topIndex]];
    return { mapped, topUnmapped };
  }

  function fuseResults(foodResult, clipAll, foodsById) {
    const convMapped = foodResult.mapped;
    const result = [];
    const used = new Set();
    const top = convMapped[0];
    if (top && top.confidence >= FOOD101_THRESHOLD) {
      result.push({ ...top });
      used.add(top.id);
      const second = convMapped.find(x => !used.has(x.id));
      if (second) { result.push({ ...second }); used.add(second.id); }
      const remaining = Math.max(0.02, 1 - top.confidence);
      for (const c of clipAll) {
        if (result.length >= 3) break;
        if (used.has(c.id)) continue;
        result.push({ id: c.id, confidence: remaining * c.confidence, similarity: c.similarity, source: 'clip' });
        used.add(c.id);
      }
      for (const c of convMapped) {
        if (result.length >= 3) break;
        if (used.has(c.id)) continue;
        result.push({ ...c });
        used.add(c.id);
      }
    } else {
      for (const c of clipAll.slice(0, 3)) {
        result.push({ id: c.id, confidence: c.confidence, similarity: c.similarity, source: 'clip' });
        used.add(c.id);
      }
      // Se il classificatore Food-101 non è sicuro sul primo elemento ma un piatto noto è
      // comunque probabile (es. risotto in una foto di risotto ai gamberi), tienilo tra le alternative.
      const clipTopConfidence = clipAll[0] ? clipAll[0].confidence : 0;
      const alt = convMapped.find(x => !used.has(x.id));
      if (foodResult.topUnmapped && alt && alt.confidence >= 0.08 && clipTopConfidence < 0.8) {
        if (result.length >= 3) result.pop();
        result.push({ id: alt.id, confidence: alt.confidence * 0.5, source: 'food101' });
        used.add(alt.id);
      }
    }
    const fused = result
      .filter(item => foodsById[item.id])
      .sort((a, b) => b.confidence - a.confidence);
    // Mostra solo alternative con una confidenza minima (almeno 0,5%), per evitare suggerimenti senza senso.
    const meaningful = fused.filter((item, index) => index === 0 || item.confidence >= 0.005);
    return meaningful.slice(0, 3).map(item => ({
      ...foodsById[item.id],
      confidence: item.confidence,
      similarity: item.similarity,
      source: item.source,
    }));
  }

  async function classifyImage(img, options = {}) {
    const onProgress = typeof options.onProgress === 'function' ? options.onProgress : () => {};
    onProgress('loading');
    const loaded = await ensureLoaded();
    onProgress('analyzing');
    await new Promise(resolve => setTimeout(resolve, 30));

    const ort = loaded.ort;
    const width = img.naturalWidth || img.width;
    const height = img.naturalHeight || img.height;
    const side = Math.min(width, height);
    const views = [{ image: img, weight: 1.0 }, ...[0.84, 0.66].map((fraction, index) => {
      const crop = document.createElement('canvas');
      const cropSide = side * fraction;
      crop.width = Math.round(cropSide); crop.height = Math.round(cropSide);
      const ctx = crop.getContext('2d');
      ctx.imageSmoothingEnabled = true; ctx.imageSmoothingQuality = 'high';
      ctx.drawImage(img, (width - cropSide) / 2, (height - cropSide) / 2, cropSide, cropSide, 0, 0, crop.width, crop.height);
      return { image: crop, weight: index === 0 ? 0.88 : 0.72 };
    })];
    const merged = new Map();
    for (const view of views) {
      let clipOutput; let foodOutput;
      try {
        [clipOutput, foodOutput] = await Promise.all([
          loaded.clipSession.run({ pixel_values: new ort.Tensor('float32', preprocessClip(view.image), [1, 3, CLIP_SIZE, CLIP_SIZE]) }),
          loaded.foodSession.run({ pixel_values: new ort.Tensor('float32', preprocessFood(view.image), [1, 3, FOOD_SIZE, FOOD_SIZE]) }),
        ]);
      } catch (err) {
        throw new Error(`Riconoscimento non riuscito: ${err && err.message ? err.message : 'errore del modello'}.`);
      }
      const clipEmbed = clipOutput.image_embeds || clipOutput[Object.keys(clipOutput)[0]];
      const foodLogits = foodOutput.logits || foodOutput[Object.keys(foodOutput)[0]];
      if (!clipEmbed?.data || !foodLogits?.data) throw new Error('Risposta del modello non valida.');
      const results = fuseResults(rankFood(foodLogits.data), rankClip(clipEmbed, loaded.embeddings.labels, loaded.foodsById), loaded.foodsById);
      for (const result of results) {
        const current = merged.get(result.id) || { ...result, confidence: 0, views: 0 };
        current.confidence += result.confidence * view.weight;
        current.views += 1;
        merged.set(result.id, current);
      }
    }
    const totalWeight = views.reduce((sum, view) => sum + view.weight, 0);
    const results = [...merged.values()].sort((a, b) => b.confidence - a.confidence).slice(0, 3)
      .map(result => ({ ...result, confidence: Math.min(0.99, result.confidence / totalWeight) }));
    if (!results.length) throw new Error('Nessun alimento riconoscibile configurato.');
    return results;
  }

  window.FoodAI = { classifyImage, ensureLoaded, imageToTensor: preprocessClip };
})();
