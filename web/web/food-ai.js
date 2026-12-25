/* FormaWeb — riconoscimento alimento da foto, locale nel browser.
   Modello: MobileCLIP S0 (ONNX, quantizzazione fp16) + ONNX Runtime Web (WASM).
   Nessuna immagine o richiesta viene inviata a server esterni: modello ed embedding
   delle categorie alimentari sono inclusi tra i file statici dell'app. */
(function () {
  'use strict';

  const ORT_BASE = '/vendor/ort/';
  const MODEL_URL = '/vendor/food-model/vision_model_fp16.onnx';
  const EMBEDDINGS_URL = '/vendor/food-model/food_embeddings.json';
  const SIZE = 256;
  const DIM = 512;
  const LOGIT_SCALE = 100;

  const state = {
    loading: null,
    ort: null,
    session: null,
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
    if (state.session && state.embeddings && state.ort && state.foodsById) return state;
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

      const [embeddings, session] = await Promise.all([
        fetch(EMBEDDINGS_URL, { cache: 'force-cache' }).then(response => {
          if (!response.ok) throw new Error('Dati di riconoscimento non disponibili.');
          return response.json();
        }),
        ort.InferenceSession.create(MODEL_URL, { executionProviders: ['wasm'], graphOptimizationLevel: 'all' }).catch(err => {
          throw new Error(`Modello di riconoscimento non caricabile: ${err && err.message ? err.message : 'errore sconosciuto'}.`);
        }),
      ]);
      if (!embeddings || !embeddings.labels) throw new Error('Dati di riconoscimento non validi.');

      state.ort = ort;
      state.session = session;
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

  // Ritaglia il quadrato centrale (equivalente a ridimensionare il lato corto a 256 e ritagliare al centro)
  // e converte in tensore CHW float32 in [0,1], come CLIPFeatureExtractor di MobileCLIP.
  function imageToTensor(img) {
    const width = img.naturalWidth || img.width;
    const height = img.naturalHeight || img.height;
    if (!width || !height) throw new Error('Immagine non valida.');
    const side = Math.min(width, height);
    const sx = (width - side) / 2;
    const sy = (height - side) / 2;
    const canvas = document.createElement('canvas');
    canvas.width = SIZE;
    canvas.height = SIZE;
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    if (!ctx) throw new Error('Impossibile elaborare l\'immagine in questo browser.');
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(img, sx, sy, side, side, 0, 0, SIZE, SIZE);
    const rgba = ctx.getImageData(0, 0, SIZE, SIZE).data;
    const plane = SIZE * SIZE;
    const out = new Float32Array(3 * plane);
    for (let i = 0, p = 0; i < rgba.length; i += 4, p++) {
      out[p] = rgba[i] / 255;
      out[plane + p] = rgba[i + 1] / 255;
      out[2 * plane + p] = rgba[i + 2] / 255;
    }
    return out;
  }

  function normalize(vector) {
    let norm = 0;
    for (let i = 0; i < vector.length; i++) norm += vector[i] * vector[i];
    norm = Math.sqrt(norm) || 1;
    return { data: vector, norm };
  }

  async function classifyImage(img, options = {}) {
    const onProgress = typeof options.onProgress === 'function' ? options.onProgress : () => {};
    onProgress('loading');
    const loaded = await ensureLoaded();
    onProgress('analyzing');
    // Lascia al browser il tempo di aggiornare l'interfaccia prima dell'inferenza.
    await new Promise(resolve => setTimeout(resolve, 30));

    const pixels = imageToTensor(img);
    const ort = loaded.ort;
    const input = new ort.Tensor('float32', pixels, [1, 3, SIZE, SIZE]);
    let output;
    try {
      output = await loaded.session.run({ pixel_values: input });
    } catch (err) {
      throw new Error(`Riconoscimento non riuscito: ${err && err.message ? err.message : 'errore del modello'}.`);
    }
    const imageEmbed = output.image_embeds || output[Object.keys(output)[0]];
    if (!imageEmbed || !imageEmbed.data) throw new Error('Risposta del modello non valida.');
    const data = imageEmbed.data;
    const dim = imageEmbed.dims && imageEmbed.dims.length > 1 ? imageEmbed.dims[1] : DIM;
    const imageNorm = normalize(data).norm;

    const labels = loaded.embeddings.labels;
    const scored = [];
    for (const id of Object.keys(labels)) {
      const food = loaded.foodsById[id];
      if (!food) continue;
      const vector = labels[id];
      const n = Math.min(dim, vector.length);
      let dot = 0;
      for (let j = 0; j < n; j++) dot += vector[j] * data[j];
      scored.push({ id, food, similarity: dot / imageNorm });
    }
    if (!scored.length) throw new Error('Nessun alimento riconoscibile configurato.');
    scored.sort((a, b) => b.similarity - a.similarity);
    const top = scored.slice(0, 3);
    const maxSim = top[0].similarity;
    const exps = top.map(item => Math.exp((item.similarity - maxSim) * LOGIT_SCALE));
    const sum = exps.reduce((a, b) => a + b, 0) || 1;
    return top.map((item, index) => ({
      ...item.food,
      confidence: exps[index] / sum,
      similarity: item.similarity,
    }));
  }

  window.FoodAI = { classifyImage, ensureLoaded, imageToTensor };
})();
