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
- `/api/ping` è mappato su `static-ping.json` per distinguere la modalità statica da quella locale senza errori di rete.
- In Impostazioni l'app indica «Archivio locale del browser» e non mostra «Chiudi FormaWeb».
- Limiti: nessuna sincronizzazione tra dispositivi, dati cancellabili svuotando i dati del sito; esportare backup JSON con regolarità. HealthKit resta non disponibile direttamente: gli allenamenti Apple Watch arrivano da backup JSON dell'app iOS.

## Dove sono salvati i dati

- Database SQLite: `%APPDATA%\FormaWeb\forma_web.db`.
- Impostazioni leggere dell'interfaccia (tema chiaro/scuro): `localStorage` del browser.
- File esportati: cartella Download del browser (PDF, CSV/ZIP, JSON).
- Nessun dato viene inviato su Internet. Il server ascolta solo su `127.0.0.1` (localhost).

## Funzionalità

### Oggi / Dashboard
- Allenamento di oggi o allenamento in corso con avvio/ripresa; stato completato, saltato, riposo o nessun allenamento.
- Riepilogo alimentazione di oggi: pasti previsti/consumati, calorie e macro, confronto con obiettivi.
- Ultimo allenamento Apple Watch importato da backup JSON (se presente).
- Prossimi allenamenti programmati e riepilogo della settimana.
- Schede della Home personalizzabili (Alimentazione, Apple Salute, Prossimi allenamenti, Progressi settimanali); l'allenamento di oggi resta sempre visibile.

### Allenamento
- **Schede**: creazione, modifica, duplicazione, eliminazione; esercizi con nome, descrizione, gruppo muscolare, serie, ripetizioni, peso, recupero e note; riordino con frecce; vista per gruppo muscolare o ordine di esecuzione.
- **Calendario**: vista mensile, settimanale (agenda dei 7 giorni) e giornaliera; programmazione di una scheda su un giorno con orario facoltativo; modifica/spostamento; stati programmato/completato/saltato/riposo; segna come completato con o senza dettagli; ripristino; giorni di riposo.
- **Allenamento in corso**: copia separata della scheda, valori realmente eseguiti (ripetizioni, peso, completamento), serie aggiungibili/eliminabili, note, timer di recupero con +15 s e salto, volume, ripresa dopo la chiusura dell'app, annullamento.
- **Storico**: sessioni completate con dettaglio di esercizi, serie, carichi, volume, durata e note.

### Alimentazione
- **Piani**: più piani con pasti liberi (Colazione, Spuntino, Pranzo, Merenda, Cena o personalizzati) e alimenti con quantità, unità, calorie, proteine, carboidrati, grassi e note. I valori sono esclusivamente quelli inseriti dall'utente: nessuna banca dati esterna, nessuna stima automatica.
- **Calendario alimentazione**: assegnazione di un piano a un giorno (copia nella giornata), pasti previsti modificabili, aggiunta di pasti previsti manuali, pasti realmente consumati separati, segna consumato/non consumato, modifica di quantità e alimenti effettivi, pasti extra, note.
- **Confronto**: totali previsti e consumati, obiettivi giornalieri facoltativi (0 = non impostato), avvertenza che i piani non sono prescrizioni mediche o nutrizionali.

### Progressi
- Filtri: Giorno, Settimana, Mese, Anno, Personalizzato.
- Allenamento: numero allenamenti in app e Apple Watch, medie settimanali/mensili, durata, volume (solo serie completate con carico), aderenza eventi, serie e ripetizioni; grafico frequenza con selezione e dettaglio; record personali su tutto lo storico; andamento per esercizio con grafici di carico massimo, volume e ripetizioni e dettaglio delle serie.
- Alimentazione: giorni registrati, media giornaliera, confronto con obiettivi, grafico giornaliero con selezione e apertura della giornata, medie settimanali e mensili, regolarità dei pasti previsti/consumati e pasti fuori piano, elenco giornate.
- Apple Watch (dati importati da backup): riepiloghi, frequenza, andamento frequenza cardiaca media/massima, attività e dettaglio con campioni e origine.
- I grafici sono SVG nativi, nessuna libreria esterna o CDN.

### Esportazione e backup
- **PDF**: report professionale con copertina, indice, riepiloghi, tabelle e grafici (generato con ReportLab). Contenuti: report completo, schede, storico allenamenti, Apple Watch, piani alimentari, storico alimentazione, statistiche.
- **CSV**: file separati con BOM UTF-8, separatore `;`, date ISO e decimali con virgola, adatti a Excel/Numbers. Il report completo e le sezioni con più tabelle vengono confezionati in un archivio ZIP.
- **JSON**: backup completo con schema versione 1 **compatibile con l'app iOS Forma** (schede, sessioni, eventi, piani e giornate alimentari, allenamenti Apple Salute e campioni di frequenza cardiaca, obiettivi). Può essere reimportato in FormaWeb o nell'app iOS; l'importazione sostituisce tutti i dati dopo conferma.
- Download tramite browser; nessun upload su Internet.

### Impostazioni e privacy
- Obiettivi giornalieri, personalizzazione Home, gestione dati.
- Eliminazione dei soli dati Apple Salute importati oppure di tutti i dati dell'app.
- Chiusura controllata del server locale.

## Apple Salute / Apple Watch su Windows

HealthKit è un framework disponibile solo su piattaforme Apple: **FormaWeb su Windows non può leggere direttamente Apple Salute o l'app Fitness** e non simula tale funzione. La sezione Apple Watch mostra chiaramente questa limitazione.

Per consultare su Windows gli allenamenti Apple Watch:

1. Sull'iPhone con l'app iOS Forma, dopo aver collegato Apple Salute, esporta il backup JSON.
2. Trasferisci il file sul PC.
3. In FormaWeb: **Esporta e backup → Importa backup JSON**.

I dati Apple Watch importati vengono mostrati in sola lettura (durata, calorie attive, distanza, frequenza cardiaca media/massima, campioni, fonte e dispositivo). I valori mancanti restano "Non registrato"/"Non disponibile" e non vengono stimati. La sincronizzazione incrementale HealthKit resta esclusiva dell'app iOS su iPhone.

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
    api-local.js          backend nel browser per la versione statica (Vercel): API, IndexedDB, export CSV/JSON
    api-local-pdf.js      generazione PDF nel browser con jsPDF (versione statica)
    static-ping.json      risposta statica per /api/ping su Vercel
    vendor/               jsPDF UMD minificato e licenza MIT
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

## Limiti intenzionali

- Nessuna lettura HealthKit diretta su Windows (vedi sopra); i dati Apple Watch arrivano solo da backup JSON dell'app iOS.
- Nessuna notifica push, sincronizzazione cloud o multiutente.
- L'eseguibile non è firmato: possibili avvisi SmartScreen.
- I valori nutrizionali non vengono cercati online né stimati.
- L'interfaccia è in italiano; il selettore file del browser segue la lingua del browser/sistema.
- I grafici sono progettati per un massimo di 8 etichette visibili per asse (le etichette eccedenti vengono raggruppate/saltate); i dettagli completi sono sempre disponibili negli elenchi e nelle tabelle.
