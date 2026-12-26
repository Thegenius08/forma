# Forma

**Forma 1.6.0** è una suite locale per allenamento, alimentazione e analisi dei progressi, composta da due client che condividono lo stesso formato di backup JSON (schema versione 1):

- **`ios/`** — app nativa iPhone in Swift 6 / SwiftUI / SwiftData / HealthKit / Swift Charts (iOS 17+).
- **`web/`** — web app locale per Windows, avviabile con un singolo eseguibile `.exe`: server HTTP su `127.0.0.1`, database SQLite e interfaccia nel browser.

Nessun account, nessun cloud, nessuna API a pagamento: i dati restano sul dispositivo.

## Struttura

```
.
├── ios/                      App iOS (Xcode 16+, Swift 6, iOS 17+)
│   ├── Forma.xcodeproj
│   ├── Forma/                App, Models, Services, Support, Features
│   ├── FormaTests/           Test unitari XCTest
│   ├── Forma.entitlements    HealthKit (sola lettura)
│   └── README.md             Setup, funzionalità, architettura, note
├── web/                      Web app locale Windows
│   ├── server.py             Server locale 127.0.0.1 + API + avvio browser
│   ├── core.py / db.py       Dominio e persistenza SQLite
│   ├── analytics.py          Analisi per export
│   ├── exports.py            JSON/CSV + import backup
│   ├── pdf_export.py         Report PDF (ReportLab)
│   ├── web/                  SPA vanilla JS/CSS + jsPDF/fflate/ONNX Runtime/ConvNeXt Food-101/MobileCLIP locali (nessun CDN); health-import.js e food-ai.js
│   ├── formaweb.ico
│   ├── vercel.json           Deploy statico su Vercel con Root Directory = web/
│   ├── requirements.txt      Solo per esecuzione da sorgente / build
│   └── README.md             Avvio, build exe, funzionalità, limiti
├── vercel.json               Deploy statico su Vercel dalla radice del repository
├── .github/workflows/ci.yml  CI: test Python/JS e build+test iOS su macOS
├── .gitignore
└── README.md
```

## Funzionalità principali

- **Allenamento**: schede personalizzate con esercizi, serie, ripetizioni, carichi, recuperi e note; calendario mensile/settimanale/giornaliero; programmazione, spostamento, completamento, salto e giorni di riposo; allenamento attivo con valori realmente eseguiti, timer di recupero, volume e storico dettagliato.
- **Alimentazione**: più piani con pasti liberi e alimenti con valori inseriti manualmente; calendario alimentare; pasti previsti e realmente consumati separati; quantità effettive, sostituzioni, note; confronto con obiettivi giornalieri facoltativi.
- **Riconoscimento alimento da foto**: disponibile dalla giornata alimentare e dentro la sezione di aggiunta/modifica pasto (consumato o previsto). Si scatta una foto (fotocamera live con fallback alla galleria) o si sceglie un'immagine; un sistema ibrido eseguito interamente nel browser (ConvNeXt-Tiny fine-tuned su Food-101 per i piatti del dataset + MobileCLIP S0 con 97 categorie per i cibi italiani e comuni: torrone, focaccia, cereali, muesli, panettone, pandoro, polenta, arancini, salumi, frutta, ecc.) propone le prime 3 categorie con confidenza. L'utente può scegliere un'alternativa o un alimento dall'elenco, indicare la quantità in grammi e il pasto e **modificare manualmente calorie, proteine, carboidrati e grassi** (con ripristino dei valori stimati). Se aperto da un pasto in modifica, l'alimento entra nella bozza del pasto ed è ulteriormente modificabile con la matita prima del salvataggio; dalla giornata viene aggiunto ai pasti consumati con nota «Stima da foto» (unione a un pasto esistente con lo stesso nome). Nessuna immagine viene caricata su Internet.
- **Progressi**: filtri giorno/settimana/mese/anno/personalizzato; frequenza, durata, volume, aderenza, record personali, andamento per esercizio; calorie, macro, medie settimanali/mensili, regolarità dei pasti; grafici con dettaglio.
- **Apple Watch / Apple Salute**: nell'app iOS lettura tramite HealthKit (sola lettura) con sincronizzazione incrementale, deduplica tramite UUID HealthKit, gestione eliminazioni, dati mancanti mostrati come non registrati. FormaWeb non si collega a HealthKit, ma legge direttamente i file esportati da Apple Salute (`export.zip` oppure `export.xml`): allenamenti, durata, calorie attive, distanza, frequenza cardiaca media/massima e campioni associati per intervallo temporale; l'import è aggiuntivo e non sostituisce gli altri dati. Resta supportato anche il backup JSON esportato dall'app iOS.
- **Esportazione e import**: PDF professionale con copertina, riepiloghi, tabelle e grafici; CSV con BOM UTF-8, separatore `;`, decimali con virgola (ZIP per report multi-tabella); backup JSON completo e reimportabile, compatibile tra iOS e web; import di file Apple Salute (`export.zip`/`export.xml`) con riepilogo e conferma.
- **Privacy**: dati solo locali, nessuna telemetria, opzione di eliminazione dei dati importati o di tutti i dati.

## Avvio

### App iOS

Aprire `ios/Forma.xcodeproj` con Xcode 16 o successivo, impostare il proprio Team nella scheda Signing & Capabilities, verificare la capability HealthKit e avviare su iPhone (iOS 17+). Dettagli in [`ios/README.md`](ios/README.md).

### Web app Windows

Scaricare `FormaWeb.exe` dalla sezione **Releases** di questo repository (oppure eseguire dal sorgente con `python web/server.py`). Doppio clic sull'eseguibile: si apre il browser su `http://127.0.0.1:8765/`. I dati sono salvati in `%APPDATA%\FormaWeb\forma_web.db`. Per chiudere il server: **Impostazioni → Informazioni e note → Chiudi FormaWeb**. Dettagli e istruzioni di build in [`web/README.md`](web/README.md).

### Deploy su Vercel (web app online)

Il repository include `vercel.json` (nella radice e in `web/`): importando il repository su Vercel con Root Directory uguale alla radice oppure a `web/` (Framework Preset = Other) viene pubblicata una versione **statica** dell'app, senza backend Python e senza database SQLite. In questa modalità:

- le API (`/api/bootstrap`, `/api/action`, `/api/import`, `/api/export`) sono gestite direttamente nel browser da `web/web/api-local.js`;
- i dati sono salvati in **IndexedDB nel browser** del dispositivo e non vengono inviati a Vercel né a terzi;
- PDF, CSV/ZIP e backup JSON vengono generati nel browser (jsPDF incluso in `web/web/vendor/`);
- i file Apple Salute (`export.zip`/`export.xml`) vengono letti nel browser con `health-import.js` e `fflate`, con gli allenamenti aggiunti alla sezione Apple Watch senza toccare gli altri dati;
- il riconoscimento alimento da foto usa `food-ai.js` + `food-data.js` e i modelli locali in `web/web/vendor/food-model/` (ConvNeXt-Tiny Food-101 + MobileCLIP S0) con ONNX Runtime Web in `vendor/ort/`, caricati solo alla prima foto;
- l'app mostra «Archivio locale del browser» e non presenta il pulsante di chiusura del server.

Limiti della versione online: i dati non sono sincronizzati tra dispositivi o browser e vengono eliminati svuotando i dati del sito; esporta periodicamente un backup JSON. L'eseguibile `FormaWeb.exe` per Windows resta la versione con backend Python/SQLite locale. Dettagli in [`web/README.md`](web/README.md).

## Compatibilità dei backup JSON

Il backup JSON (schema versione 1) usa gli stessi nomi di campo in entrambi i client: può essere esportato dall'app iOS e importato in FormaWeb, e viceversa. L'importazione sostituisce tutti i dati del client dopo conferma. Il backup include schede, sessioni, eventi, piani e giornate alimentari, dati Apple Salute importati con campioni di frequenza cardiaca e obiettivi; non include le preferenze della Home.

## Privacy, salute e limiti

- Forma non fornisce diagnosi, terapie, prescrizioni mediche o nutrizionali e non sostituisce un professionista qualificato.
- I valori nutrizionali inseriti manualmente sono esclusivamente quelli digitati dall'utente: nessuna banca dati esterna. Il riconoscimento da foto è una stima automatica (97 categorie, sistema ibrido ConvNeXt Food-101 + MobileCLIP S0, valori di riferimento per 100 g, porzione non misurata dalla foto): richiede sempre la conferma dell'utente, che può scegliere un'alternativa o un altro alimento dall'elenco e correggere quantità e pasto. Può comunque sbagliare su piatti non in elenco o foto poco nitide; non sostituisce etichette, bilance o pareri professionali.
- Le foto usate per il riconoscimento vengono elaborate solo nel browser (canvas locale) e non vengono salvate né inviate a server: nell'app resta solo l'alimento aggiunto con i valori stimati.
- L'app iOS non scrive in Apple Salute; richiede solo permessi di lettura e spiega le motivazioni.
- Le statistiche descrivono i dati registrati e non implicano rapporti di causa-effetto tra alimentazione e prestazioni.
- FormaWeb non accede direttamente ad Apple Salute né a HealthKit: i dati Apple Watch arrivano dal file esportato manualmente da Apple Salute (`export.zip`/`export.xml`) oppure da un backup JSON dell'app iOS. I file vengono elaborati nel browser e nessun dato viene caricato su Internet; vengono importati solo allenamenti e frequenza cardiaca, non gli altri tipi di dato di Salute.

## Stato di verifica

- **Web app (locale)**: testata end-to-end in ambiente Windows con Chrome headless (creazione scheda, programmazione, sessione attiva, timer recupero, piano alimentare, consumo, export PDF/CSV/JSON, import backup, obiettivi, preferenze Home, tema, layout mobile); backend, round-trip JSON e PDF verificati; eseguibile PyInstaller testato.
- **Web app (Vercel / statica)**: testata con Chrome headless contro un server statico che simula Vercel (`/api/ping` statico, nessun backend): CRUD, sessione, alimentazione, export PDF/CSV/JSON nel browser, import di backup iOS con Apple Watch, persistenza IndexedDB dopo reload, rimozione dati, PDF verificati visivamente; nessun errore console.
- **Import file Apple Salute**: testato sia nella versione statica sia con il server Python locale usando `export.zip` (con `export.xml` annidato) ed `export.xml`: statistiche energia/distanza/FC, conversioni di unità, fusi orari, campioni FC dentro/fuori allenamento, workout self-closing, aggiornamento senza duplicati su reimport, stesso allenamento con UUID diverso aggiornato senza duplicati, integrità di schede e obiettivi esistenti, persistenza dopo reload, errori chiari per file non validi; file sintetico da 15 MB (200 allenamenti, 12.000 campioni FC) letto in meno di un secondo; PDF e backup JSON verificati.
- **Riconoscimento alimento da foto**: inferenza reale in Chrome headless con sistema ibrido ConvNeXt-Tiny Food-101 q8 + MobileCLIP S0 fp16 + ONNX Runtime Web WASM; benchmark su 53 immagini Wikipedia di piatti: 46/53 al primo posto (87%) e 53/53 entro le prime tre (100%) con la fusione a soglia 0,75; 17 casi mirati in browser: 14 al primo posto e 17 entro le prime tre; torrone, focaccia, cereali con latte e muesli riconosciuti al primo posto (niente più tofu/gelato), spaghetti classificati come pasta con pomodoro/ragù/amatriciana tra i primi tre. Test end-to-end da galleria e da fotocamera live (dispositivo video finto) con selezione alternativa, ricerca manuale tra i 97 alimenti, modifica quantità/pasto, aggiunta e unione nello stesso pasto, persistenza dopo reload, fallback per fotocamera negata e file non immagine, layout mobile 390×844; nessun errore console. Testato anche il flusso dentro «Nuovo pasto consumato»: riconoscimento, modifica manuale di kcal/proteine/carboidrati/grassi, ripristino valori stimati, aggiunta alla bozza, ulteriore modifica con la matita, salvataggio e persistenza.
- **App iOS**: CI GitHub Actions (`.github/workflows/ci.yml`) compila l'app ed esegue gli XCTest su runner macOS a ogni push. Da Forma iOS 1.6.0: Liquid Glass su iOS 26 con fallback iOS 17–25/Riduci trasparenza; riconoscimento foto Vision multi-ritaglio con 125 alimenti, alternative, porzione regolabile e intervallo calorie. Resa su iPhone fisico, fotocamera e HealthKit restano da verificare sul dispositivo.
- **Test automatici**: 27 test Python/JS in `web/tests/` (dominio, backup, export, server, database alimenti, import Apple Salute, hardening) e 13 XCTest iOS (inclusi ranking/alias/porzione del riconoscimento, CSV sicuro, aderenza e riassegnazione piano), eseguiti in CI.
- **Hardening 1.6.0**: backup incompleti o con identificativi duplicati rifiutati prima di toccare i dati; import iOS in un’unica transazione; CSV protetti da formula injection; header CSP/anti-framing su Vercel; server locale con Host obbligatorio; riassegnazione piano alimentare che conserva il collegamento dei pasti consumati con lo stesso nome; aderenza che non penalizza eventi/pasti futuri; import Apple Salute con UUID sintetici stabili, statistiche FC ufficiali preferite e limiti anti-ZIP-bomb.
- L'eseguibile Windows non è firmato digitalmente: possibili avvisi SmartScreen al primo avvio.

## Licenze di terze parti

- **jsPDF** e **fflate**: licenza MIT (file in `web/web/vendor/`).
- **ONNX Runtime Web 1.19.2**: licenza MIT (Microsoft Corporation; file in `web/web/vendor/ort/`).
- **ConvNeXt-Tiny Food-101**: modello `juan1211/pratos-convnext-tiny-food101` (Apache-2.0), fine-tuned su Food-101 (ethz/food101), pesi ONNX quantizzati inclusi in `web/web/vendor/food-model/`.
- **MobileCLIP S0**: codice e modello di Apple (github.com/apple/ml-mobileclip); pesi ONNX convertiti da `Xenova/mobileclip_s0`; licenze incluse in `web/web/vendor/food-model/` (Apple Machine Learning Research Model License per i pesi, MIT per il codice). Progetto personale non commerciale.
- **Valori nutrizionali di riferimento** in `food-data.js`: tabella sintetica di valori indicativi di uso comune per 100 g, arrotondati e non di laboratorio.
