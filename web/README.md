# FormaWeb — web app locale per Windows (avviabile con `.exe`)

FormaWeb è la versione web locale di **Forma**, l'app iOS per allenamento, alimentazione e progressi. Si apre nel browser tramite un singolo eseguibile Windows: nessun account, nessun server remoto, nessun cloud, nessuna API a pagamento. I dati vengono salvati in un database SQLite sul PC.

## Avvio rapido

1. Fai doppio clic su **`FormaWeb.exe`** (scaricato dalla sezione Releases del repository oppure già presente nella cartella del progetto).
2. Si apre il browser predefinito sull'indirizzo locale `http://127.0.0.1:8765/` (se la porta è occupata viene usata la prima porta libera).
3. Usa l'app dal browser. Se avvii di nuovo `FormaWeb.exe` mentre è già in esecuzione, viene riaperta la stessa app.
4. Per chiudere il server locale: **Impostazioni → Informazioni e note → Chiudi FormaWeb**, oppure chiudi il processo `FormaWeb.exe` dall'Utilità di sistema. La sola chiusura della scheda del browser non arresta il server.

Requisiti: Windows 10/11 a 64 bit e un browser moderno (Chrome, Edge, Firefox). L'eseguibile è autonomo: non richiede Python, Node o librerie esterne.

> L'eseguibile non è firmato digitalmente: al primo avvio Windows SmartScreen può mostrare un avviso. È possibile scegliere "Ulteriori informazioni" → "Esegui comunque" oppure firmare l'eseguibile con un certificato di code signing.

## Deploy su Vercel (versione statica nel browser)

Il repository GitHub include `vercel.json` sia nella radice sia in `web/`: su Vercel (Root Directory = radice del repository oppure `web`, Framework = Other) viene pubblicato il contenuto di `web/web/` come sito statico. Il backend Python/SQLite non viene eseguito.

- Le chiamate `/api/*` vengono intercettate da `api-local.js` e servite nel browser; i dati sono salvati in **IndexedDB** (fallback `localStorage`) e restano sul dispositivo.
- Export PDF, CSV/ZIP e backup JSON sono generati nel browser; il PDF usa jsPDF (`vendor/jspdf.umd.min.js`, licenza MIT inclusa).
- Il riconoscimento alimento da foto funziona anche nella versione statica: modelli ConvNeXt-Tiny Food-101 (ONNX q8) e MobileCLIP S0 (ONNX fp16) con runtime ONNX Runtime Web (WASM) sono inclusi in `vendor/food-model/` e `vendor/ort/` e caricati solo alla prima foto; nessuna immagine viene inviata a servizi esterni.
- `/api/ping` è mappato su `static-ping.json` per distinguere la modalità statica da quella locale senza errori di rete.
- In Impostazioni l'app indica «Archivio locale del browser» e non mostra «Chiudi FormaWeb».
- Limiti: nessuna sincronizzazione tra dispositivi, dati cancellabili svuotando i dati del sito; esportare backup JSON con regolarità. La sincronizzazione automatica HealthKit resta non disponibile: gli allenamenti Apple Watch si importano dal file esportato da Apple Salute (`export.zip`/`export.xml`) oppure da un backup JSON dell'app iOS.

## Dove sono salvati i dati

- Database SQLite: `%APPDATA%\FormaWeb\forma_web.db`.
- Impostazioni leggere dell'interfaccia (tema chiaro/scuro): `localStorage` del browser.
- File esportati: cartella Download del browser (PDF, CSV/ZIP, JSON).
- Nessun dato viene inviato su Internet. Il server ascolta solo su `127.0.0.1` (localhost).

## Funzionalità

### Oggi / Dashboard
- Allenamento di oggi o allenamento in corso con avvio/ripresa; stato completato, saltato, riposo o nessun allenamento.
- Riepilogo alimentazione di oggi: pasti previsti/consumati, calorie e macro, confronto con obiettivi.
- Ultimo allenamento Apple Watch importato da file Apple Salute o backup JSON (se presente).
- Prossimi allenamenti programmati e riepilogo della settimana.
- Schede della Home personalizzabili (Alimentazione, Apple Salute, Prossimi allenamenti, Progressi settimanali); l'allenamento di oggi resta sempre visibile.

### Allenamento
- **Schede**: creazione, modifica, duplicazione, eliminazione; esercizi con nome, descrizione, gruppo muscolare, serie, ripetizioni, peso, recupero e note; riordino con frecce; vista per gruppo muscolare o ordine di esecuzione.
- **Calendario**: vista mensile, settimanale (agenda dei 7 giorni) e giornaliera; programmazione di una scheda su un giorno con orario facoltativo; modifica/spostamento; stati programmato/completato/saltato/riposo; segna come completato con o senza dettagli; ripristino; giorni di riposo.
- **Allenamento in corso**: copia separata della scheda, valori realmente eseguiti (ripetizioni, peso, completamento), serie aggiungibili/eliminabili, note, timer di recupero con +15 s e salto, volume, ripresa dopo la chiusura dell'app, annullamento.
- **Storico**: sessioni completate con dettaglio di esercizi, serie, carichi, volume, durata e note.

### Alimentazione
- **Piani**: più piani con pasti liberi (Colazione, Spuntino, Pranzo, Merenda, Cena o personalizzati) e alimenti con quantità, unità, calorie, proteine, carboidrati, grassi e note. I valori manuali sono esclusivamente quelli inseriti dall'utente: nessuna banca dati esterna.
- **Riconosci da foto**: disponibile sia dalla giornata alimentare sia **dentro la sezione di aggiunta/modifica pasto** (pulsante «Riconosci da foto» accanto ad «Aggiungi alimento», per pasti consumati e previsti). Si può scattare una foto con la fotocamera (anteprima live, fotocamera posteriore su smartphone) oppure scegliere un'immagine dalla galleria. Il modello locale riconosce il piatto tra 97 categorie alimentari e propone le prime 3 corrispondenze con una confidenza; l'utente può scegliere un'alternativa o cercare un altro alimento nell'elenco, indicare la quantità in grammi e il pasto (Colazione, Spuntino, Pranzo, Merenda, Cena, Altro). Calorie, proteine, carboidrati e grassi sono calcolati dai valori di riferimento per 100 g × quantità e sono **modificabili manualmente** nel riquadro del risultato (con pulsante «Ripristina valori stimati»); cambiando cibo o quantità si ricalcolano i valori stimati. Se la fotocamera è aperta da un pasto in modifica, l'alimento riconosciuto entra nella bozza di quel pasto (nome, quantità, unità, kcal e macro restano modificabili anche con la matita prima di «Salva pasto»). Se invece è aperta dalla giornata, il pasto viene salvato subito dopo la conferma con nota «Stima da foto» e, se esiste già un pasto consumato con lo stesso nome, l'alimento viene aggiunto a quel pasto. La conferma è sempre richiesta.
- **Calendario alimentazione**: assegnazione di un piano a un giorno (copia nella giornata), pasti previsti modificabili, aggiunta di pasti previsti manuali, pasti realmente consumati separati, segna consumato/non consumato, modifica di quantità e alimenti effettivi, pasti extra, note.
- **Confronto**: totali previsti e consumati, obiettivi giornalieri facoltativi (0 = non impostato), avvertenza che i piani non sono prescrizioni mediche o nutrizionali.

### Progressi
- Filtri: Giorno, Settimana, Mese, Anno, Personalizzato.
- Allenamento: numero allenamenti in app e Apple Watch, medie settimanali/mensili, durata, volume (solo serie completate con carico), aderenza eventi, serie e ripetizioni; grafico frequenza con selezione e dettaglio; record personali su tutto lo storico; andamento per esercizio con grafici di carico massimo, volume e ripetizioni e dettaglio delle serie.
- Alimentazione: giorni registrati, media giornaliera, confronto con obiettivi, grafico giornaliero con selezione e apertura della giornata, medie settimanali e mensili, regolarità dei pasti previsti/consumati e pasti fuori piano, elenco giornate.
- Apple Watch (dati importati da file Apple Salute o backup): riepiloghi, frequenza, andamento frequenza cardiaca media/massima, attività e dettaglio con campioni e origine.
- I grafici sono SVG nativi, nessuna libreria esterna o CDN.

### Esportazione e backup
- **PDF**: report professionale con copertina, indice, riepiloghi, tabelle e grafici (generato con ReportLab). Contenuti: report completo, schede, storico allenamenti, Apple Watch, piani alimentari, storico alimentazione, statistiche.
- **CSV**: file separati con BOM UTF-8, separatore `;`, date ISO e decimali con virgola, adatti a Excel/Numbers. Il report completo e le sezioni con più tabelle vengono confezionati in un archivio ZIP.
- **JSON**: backup completo con schema versione 1 **compatibile con l'app iOS Forma** (schede, sessioni, eventi, piani e giornate alimentari, allenamenti Apple Salute e campioni di frequenza cardiaca, obiettivi). Può essere reimportato in FormaWeb o nell'app iOS; l'importazione sostituisce tutti i dati dopo conferma.
- **Import file Apple Salute**: lettura diretta di `export.zip` o `export.xml` esportati dall'app Salute (dettagli nella sezione seguente).
- Download tramite browser; nessun upload su Internet.

### Impostazioni e privacy
- Obiettivi giornalieri, personalizzazione Home, gestione dati.
- Eliminazione dei soli dati Apple Salute importati oppure di tutti i dati dell'app.
- Chiusura controllata del server locale.

## Apple Salute / Apple Watch su Windows e nel browser

HealthKit è un framework disponibile solo su piattaforme Apple: **FormaWeb non si collega direttamente ad Apple Salute, all'app Fitness o ad HealthKit** e non esegue sincronizzazioni automatiche. Può però leggere i file esportati manualmente da Apple Salute.

### Import diretto del file Apple Salute

1. Su iPhone apri **Salute → foto profilo → Esporta tutti i dati di salute** e attendi la creazione di `export.zip` (può richiedere tempo).
2. Trasferisci `export.zip` sul dispositivo dove usi FormaWeb (in alternativa puoi estrarre `export.xml` e selezionare quello).
3. In FormaWeb: **Impostazioni → Apple Salute e Apple Watch → Importa file Apple Salute**, oppure **Esporta e backup → Importa file Apple Salute**, e seleziona il file.
4. Controlla il riepilogo (allenamenti trovati, campioni di frequenza cardiaca, periodo) e conferma **Importa**.

Cosa viene letto da `export.xml`:

- element `<Workout>`: tipo di attività, data/ora con fuso, durata, sorgente, dispositivo, `WorkoutStatistics` e attributi classici (`totalEnergyBurned`, `totalDistance`);
- calorie attive (`ActiveEnergyBurned`), convertite in kcal se necessario;
- distanza (`DistanceWalkingRunning`, `DistanceCycling`, `DistanceSwimming`, ecc.), convertita in metri;
- frequenza cardiaca media e massima da `WorkoutStatistics` o calcolata dai campioni; i `<Record type="HKQuantityTypeIdentifierHeartRate">` vengono associati agli allenamenti il cui intervallo temporale contiene il campione;
- i valori assenti restano vuoti ("Non disponibile"/"Non registrato") e non vengono stimati.

L'import è **aggiuntivo**: non sostituisce schede, eventi, storico, piani alimentari, obiettivi o backup. Reimportando lo stesso file gli allenamenti già presenti vengono aggiornati (stessi identificativi deterministici); un allenamento con stessi inizio, fine e attività ma identificativo diverso viene ignorato come duplicato. Non tutti gli export contengono l'UUID HealthKit o il bundle identifier della fonte: in quel caso Forma genera un identificativo stabile e mostra "Non disponibile" per il bundle. L'export di Apple Salute non è un backup di Forma: per schede e diario alimentare resta disponibile **Importa backup JSON di Forma**.

### Backup JSON dall'app iOS Forma

1. Sull'iPhone con l'app iOS Forma, dopo aver collegato Apple Salute, esporta il backup JSON.
2. Trasferisci il file sul PC.
3. In FormaWeb: **Esporta e backup → Importa backup JSON di Forma**.

I dati Apple Watch importati vengono mostrati in sola lettura (durata, calorie attive, distanza, frequenza cardiaca media/massima, campioni, fonte e dispositivo). I file vengono elaborati nel browser (IndexedDB nella versione Vercel; l'elenco degli allenamenti estratti viene salvato nel database SQLite locale nella versione `.exe`). Nessun dato viene caricato su Internet. La sincronizzazione incrementale HealthKit resta esclusiva dell'app iOS su iPhone.

## Struttura del progetto

```
FormaWeb/
  FormaWeb.exe            eseguibile autonomo (scaricabile dalle Releases; escluso dal git)
  server.py               server HTTP locale (127.0.0.1), API, file statici, avvio browser
  db.py                   schema SQLite, connessione, utility date/ora
  core.py                 azioni di dominio (schede, calendario, sessioni, alimentazione, impostazioni)
  analytics.py            analisi dati per export PDF/CSV (allenamento, esercizi, alimentazione, Apple Watch)
  exports.py              export/import JSON, export CSV/ZIP
  pdf_export.py           generazione report PDF con ReportLab
  web/
    index.html            shell dell'app
    styles.css            design system responsive, tema chiaro/scuro
    icons.js              set di icone SVG
    ui-core.js            date, formattazione, analisi JS, grafici SVG
    state.js              stato, API client, tema, toast, navigazione, bozze
    modals.js             modali (conferme, esercizi, eventi, pasti, alimenti, assegnazione piani)
    views.js              viste Oggi e Allenamento
    views-more.js         viste Alimentazione, Progressi, Impostazioni, Export
    events.js             delega eventi, azioni, avvio
    health-import.js      lettore Apple Salute (export.zip/export.xml): allenamenti, statistiche e campioni FC
    food-data.js          archivio locale di 97 alimenti con valori di riferimento per 100 g, porzione tipica e categoria
    food-ai.js            riconoscimento ibrido da foto nel browser: ConvNeXt-Tiny Food-101 + MobileCLIP S0 per i cibi italiani, con ONNX Runtime Web
    api-local.js          backend nel browser per la versione statica (Vercel): API, IndexedDB, export CSV/JSON
    api-local-pdf.js      generazione PDF nel browser con jsPDF (versione statica)
    static-ping.json      risposta statica per /api/ping su Vercel
    vendor/               jsPDF e fflate (ZIP) UMD; ort/ (ONNX Runtime Web 1.19.2 + WASM); food-model/ (ConvNeXt-Tiny Food-101 q8, MobileCLIP S0 fp16, embedding etichette, licenze)
  vercel.json             configurazione Vercel con Root Directory = web/
  requirements.txt        dipendenze solo per esecuzione da sorgente/build
  formaweb.ico            icona eseguibile
```

### Architettura

- **Backend locale**: `ThreadingHTTPServer` Python con API JSON su `127.0.0.1`; file statici serviti dalla cartella `web` (inclusa nell'eseguibile). Nessuna dipendenza runtime oltre alla libreria standard e ReportLab (inclusa da PyInstaller).
- **Dati**: SQLite normalizzato con relazioni a cascata; previsto e consumato separati in tabelle distinte; UUID e snapshot dei nomi per mantenere lo storico se una scheda/piano viene eliminato. `day_key` e `healthkit_uuid` univoci.
- **Frontend**: SPA vanilla JS/CSS senza framework e senza CDN; stato applicativo in memoria sincronizzato con `/api/bootstrap`; analisi e grafici calcolati sui dati realmente salvati; delegazione eventi.
- **Export**: generatori separati JSON/CSV/PDF; backup JSON con lo stesso schema dell'app iOS; import transazionale (rollback in caso di errore).
- **Sicurezza**: binding solo su loopback, header di sicurezza e CSP, escaping HTML di tutti i dati utente, limite dimensione richieste/import.
- **Riconoscimento da foto**: interamente lato client, sistema ibrido su due modelli caricati in modo lazy con ONNX Runtime Web (WASM, un thread). (1) **ConvNeXt-Tiny fine-tuned su Food-101** (ONNX quantizzato q8, 34 MB): l'immagine viene ritagliata al centro, ridimensionata a 224×224 con normalizzazione ImageNet e classificata tra 101 piatti; le probabilità vengono mappate sui 97 alimenti di Forma. (2) **MobileCLIP S0 fp16** (23 MB) con embedding precalcolati di 97 etichette (due prompt per alimento, salvati in `food_embeddings.json`): immagine 256×256 normalizzata in [0,1], embedding 512 valori, similarità del coseno e softmax (scala 100). Fusione: se il primo risultato Food-101 è mappato e ha probabilità ≥ 0,75 vince, con seconde scelte Food-101 e un'alternativa MobileCLIP; altrimenti si usano le prime 3 di MobileCLIP (più un'alternativa Food-101 se il primo elemento Food-101 non è mappato ma un piatto noto resta probabile). In questo modo i piatti del dataset Food-101 (pizza, pasta, lasagne, risotti, carbonara, dolci, piatti internazionali) sono riconosciuti dal modello supervisionato, mentre i cibi italiani e comuni non presenti in Food-101 (torrone, focaccia, cereali con latte, muesli, panettone, pandoro, polenta, arancini, bretzel, pollo fritto, piadina, salumi, frutta, yogurt, cappuccino, ecc.) sono coperti da MobileCLIP. I modelli non stimano la porzione: la quantità è proposta come porzione tipica e confermata/modificata dall'utente.

## Sviluppo ed esecuzione dal sorgente

Requisiti: Python 3.11+ (testato con Python 3.15 su Windows).

Dalla cartella `web/` del repository (quella che contiene `server.py`) oppure dalla cartella del progetto locale:

```powershell
python -m pip install -r requirements.txt
python server.py
```

Variabili d'ambiente utili:

- `FORMAWEB_PORT` (default `8765`)
- `FORMAWEB_DATA_DIR` (default `%APPDATA%\FormaWeb`)
- `FORMAWEB_NO_BROWSER=1` per non aprire il browser (utile per test)

### Ricostruire l'eseguibile

```powershell
python -m PyInstaller --noconfirm --clean --onefile --windowed --name FormaWeb --icon formaweb.ico --add-data "web;web" server.py
```

L'eseguibile viene creato in `dist\FormaWeb.exe` ed è pronto per la distribuzione (artifact non versionato). Per aggiornare la copia locale, copialo nella cartella principale del progetto.

## Verifiche eseguite

Ambiente di sviluppo: Windows, Python 3.15, ReportLab 5.2, PyInstaller 6.22, Chrome headless con Puppeteer.

- Test backend: creazione scheda, programmazione, avvio/completamento sessione, piano alimentare, assegnazione giornata, consumo pasto con quantità effettive, obiettivi, preferenze Home; export JSON/CSV/PDF per tutte le sezioni; round-trip import JSON; errori di validazione.
- Test end-to-end browser (server locale): creazione scheda con esercizio, programmazione evento, avvio allenamento, inserimento serie e carico, timer recupero, salvataggio sessione, creazione piano alimentare con alimento, assegnazione e consumo, download PDF/CSV/JSON, importazione backup, salvataggio obiettivi, toggle Home; nessun errore console.
- Test UI responsive: screenshot desktop e mobile (390×844), tema chiaro/scuro, calendario mensile/settimanale/giornaliero, giornata alimentare, dettaglio esercizio, dati Apple Watch importati da backup.
- Test eseguibile: avvio di `FormaWeb.exe` pacchettizzato, endpoint `/api/ping`, `/api/bootstrap`, file statici, export PDF/JSON inline; verifica apertura automatica del browser tramite `webbrowser.open`.
- PDF verificato visivamente tramite rasterizzazione (copertina, tabelle, grafici).
- Test versione statica (Vercel simulata): server statico senza backend Python con `/api/ping` su file; rilevamento modalità browser, CRUD completo, sessione, alimentazione, export PDF/CSV/JSON nel browser, import backup iOS con 4 allenamenti Apple Watch, persistenza IndexedDB dopo reload, rimozione dati Apple Salute e di tutti i dati; PDF Apple Watch, statistiche e completo verificati visivamente; nessun errore console.
- Test riconoscimento alimento da foto (ibrido ConvNeXt Food-101 + MobileCLIP S0 in browser): benchmark su 53 immagini Wikipedia di piatti mappati nel database → 46/53 al primo posto (87%) e 53/53 entro le prime tre (100%) con la fusione a soglia 0,75; casi segnalati dall'utente: torrone, focaccia, cereali con latte e muesli riconosciuti al primo posto (il tofu non compare più tra le alternative); gli spaghetti al pomodoro vengono classificati come pasta con ragù/pomodoro/amatriciana ai primi tre posti; test browser su 17 casi mirati: 14 al primo posto e 17 entro le prime tre (pizza, carbonara, lasagna, tiramisù, panna cotta, gelato, hamburger, insalata Caesar, bruschetta, panettone, pandoro, bretzel, pollo fritto). Percorso completo da galleria e da fotocamera live (Chrome con dispositivo video finto): apertura modale, acquisizione scatto, analisi, selezione alternativa, ricerca manuale nell'elenco, quantità/pasto, aggiunta al pasto consumato, unione in un pasto esistente con lo stesso nome, persistenza dopo reload, rilascio dello stream fotocamera alla chiusura/Escape, messaggio per file non immagine, layout mobile 390×844 senza overflow; nessun errore console. File non validi e fotocamera non disponibile mostrano fallback alla galleria.
- Test fotocamera dentro l'aggiunta pasto: «Nuovo pasto consumato» → «Riconosci da foto» → riconoscimento, valori nutrizionali iniziali, modifica manuale di kcal/proteine/grassi, ripristino dei valori stimati, nuova modifica, aggiunta alla bozza del pasto senza salvataggio prematuro, ulteriore modifica con la matita (nome e carboidrati), salvataggio del pasto, persistenza dopo reload; layout mobile senza overflow; nessun errore console.
- Test import Apple Salute (statico e server Python): `export.zip` con `export.xml` annidato, `export.xml` estratto, workout self-closing, statistiche HR/energia/distanza, conversioni km/metri e kJ/kcal, entità XML, fuso orario, campioni FC dentro e fuori dall'intervallo; verifica aggiornamento senza duplicati su reimport, stesso allenamento con UUID diverso aggiornato senza duplicati, integrità di schede/obiettivi esistenti, persistenza dopo reload, messaggi per ZIP/XML/JSON non validi; file sintetico da 15 MB / 200 allenamenti / 12.000 campioni FC letto in meno di un secondo; PDF Apple Watch e backup JSON esportati e controllati; nessun errore console.

## Limiti intenzionali

- Nessuna lettura HealthKit diretta o sincronizzazione automatica (vedi sopra); i dati Apple Watch arrivano dal file esportato da Apple Salute (`export.zip`/`export.xml`) oppure da un backup JSON dell'app iOS. L'export Apple Salute viene letto per intero nel browser: file molto grandi richiedono memoria e tempo proporzionati; vengono importati solo allenamenti e frequenza cardiaca, non gli altri tipi di dato di Salute.
- Nessuna notifica push, sincronizzazione cloud o multiutente.
- L'eseguibile non è firmato: possibili avvisi SmartScreen.
- I valori nutrizionali inseriti manualmente non vengono cercati online né stimati. Il riconoscimento da foto è una stima automatica: copre 97 categorie alimentari con un sistema ibrido (ConvNeXt Food-101 + MobileCLIP S0), non misura la porzione dalla foto e usa valori di riferimento per 100 g; l'utente deve verificare cibo e quantità prima della conferma e può correggere o eliminare il pasto. Il riconoscimento può comunque sbagliare, in particolare per piatti non presenti nell'elenco, presentazioni insolite o foto poco nitide; le alternative e la ricerca manuale sono sempre disponibili. Non sostituisce etichette nutrizionali, bilance o pareri professionali.
- I modelli di riconoscimento (ConvNeXt-Tiny Food-101 q8, 34 MB; MobileCLIP S0 fp16, 23 MB) e il runtime ONNX Runtime Web (WASM, 11 MB) sono inclusi tra i file statici: il primo utilizzo scarica circa 68 MB dal server dell'app (nessuna richiesta a terzi) e richiede qualche secondo; le analisi successive sono più rapide. MobileCLIP S0 è di Apple (github.com/apple/ml-mobileclip, pesi ONNX di Xenova/mobileclip_s0): codice MIT, pesi con Apple Machine Learning Research Model License. ConvNeXt-Tiny Food-101 è di juan1211/pratos-convnext-tiny-food101 (Apache-2.0), fine-tuned su Food-101. Testi delle licenze inclusi in `vendor/food-model/`; il progetto non è commerciale.
- L'interfaccia è in italiano; il selettore file del browser segue la lingua del browser/sistema.
- I grafici sono progettati per un massimo di 8 etichette visibili per asse (le etichette eccedenti vengono raggruppate/saltate); i dettagli completi sono sempre disponibili negli elenchi e nelle tabelle.
