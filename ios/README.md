# Forma — Allenamento, alimentazione e progressi per iPhone

App iOS nativa in italiano per gestire schede di allenamento, calendario, piani alimentari, diario del cibo, integrazione con Apple Salute/Apple Watch, statistiche ed esportazione. I dati restano sul dispositivo: nessun account, server, cloud o API a pagamento.

## Requisiti

- Xcode 26 consigliato per Liquid Glass (Swift 6, iOS 17.0 come deployment target; su iOS 26 vengono usate le API Liquid Glass, prima fallback materiali/solidi).
- iPhone con iOS 17 o successivo. L'app è progettata solo per iPhone (`TARGETED_DEVICE_FAMILY = 1`).
- Per eseguire su iPhone fisico: un Apple Developer Team configurato in Xcode (Signing & Capabilities). Il progetto usa la firma automatica e include l'entitlement HealthKit in `Forma.entitlements`.
- Per Apple Salute/Apple Watch: iPhone fisico. Sul simulatore HealthKit può non essere disponibile e l'app lo segnala.

## Avvio

1. Aprire `Forma.xcodeproj` con Xcode 26 (consigliato) o successivo compatibile.
2. Selezionare il target `Forma` > Signing & Capabilities, scegliere il proprio Team e, se necessario, cambiare il bundle identifier (`it.forma.app`).
3. Verificare che la capability HealthKit sia presente (è già configurata tramite `Forma.entitlements` e `NSHealthShareUsageDescription`).
4. Eseguire su iPhone. Al primo avvio l'app crea l'archivio SwiftData locale.

Il target `FormaTests` contiene 13 test unitari XCTest (filtri data, bucket, bozze alimentari, analisi allenamento/esercizi/alimentazione, round-trip JSON, riconoscimento alimenti, CSV sicuro, aderenza e riassegnazione piano). Eseguire con Product > Test (⌘U) su macOS.

## Funzionalità

### Home / Oggi
- Allenamento di oggi o allenamento in corso, con avvio/ripresa.
- Riepilogo alimentazione di oggi: pasti previsti, consumati, calorie e macro, confronto con obiettivi.
- Ultimo allenamento Apple Watch importato con accesso al dettaglio e sincronizzazione.
- Prossimi allenamenti programmati e riepilogo della settimana.
- Schede personalizzabili (Alimentazione, Apple Salute, Prossimi allenamenti, Progressi) da `Personalizza Home`; l'allenamento di oggi resta sempre visibile.

### Allenamento
- **Schede**: creazione, modifica, duplicazione, eliminazione; nome, descrizione, note; esercizi con nome, descrizione, gruppo muscolare, serie, ripetizioni, peso, recupero e note; riordino con modalità Modifica; raggruppamento per gruppo muscolare o ordine di esecuzione.
- **Programmazione**: assegnazione di una scheda a un giorno, con orario facoltativo e note.
- **Calendario**: vista mensile, settimanale (agenda dei 7 giorni) e giornaliera; spostamento e modifica degli eventi programmati; stati distinti per programmato, completato, saltato e riposo; segna come completato con o senza dettagli; ripristino; giorni di riposo.
- **Allenamento in corso**: copia della scheda in una sessione separata; valori realmente eseguiti per serie (ripetizioni, peso, completamento); serie aggiungibili/eliminabili; note; timer di recupero con +15 s e salto; calcolo del volume; ripresa dopo la chiusura dell'app; annullamento.
- **Storico**: sessioni completate con dettaglio di esercizi, serie, carichi, volume, durata e note.

### Alimentazione
- **Piani**: più piani alimentari con pasti liberi (preset: Colazione, Spuntino, Pranzo, Merenda, Cena, Altro pasto) e alimenti con quantità, unità, calorie, proteine, carboidrati, grassi e note.
- **Riconoscimento da foto**: fotocamera o libreria foto; Vision analizza sul dispositivo foto intera, ritagli centrali e oggetto saliente, aggrega le etichette e propone fino a 3 alternative tra 125 alimenti (97 dell'archivio FormaWeb più 28 comuni iOS). L'utente conferma alimento e porzione (piccola/tipica/grande, slider o stepper); calorie e macro sono scalati dai valori indicativi per 100 g e mostrati con un intervallo di incertezza. Nessuna foto viene inviata online.
- **Liquid Glass**: su iOS 26 tab bar, card, chip, banner e azioni principali usano Liquid Glass nativo/interattivo; su iOS 17–25 e con "Riduci trasparenza" attivo restano superfici materiali/solide leggibili.
- **Calendario alimentazione**: assegnazione di un piano a un giorno (copia nella giornata), pasti previsti modificabili, aggiunta di pasti previsti manuali, pasti realmente consumati separati, segna come consumato/non consumato, modifica di quantità e alimenti effettivi, pasti extra, note.
- **Confronto**: totali previsti e consumati, obiettivi giornalieri facoltativi (0 = non impostato), avvertenza che i piani non sono prescrizioni mediche o nutrizionali.

### Apple Watch / Apple Salute (HealthKit)
- Sola lettura tramite API HealthKit; nessuna scrittura in Apple Salute.
- Richiesta permessi solo su azione dell'utente, con elenco dei dati e delle motivazioni.
- Importazione di: tipo attività, data/ora inizio e fine, durata, calorie attive, distanza (per le attività supportate dalla versione di iOS), frequenza cardiaca media e massima calcolata dai campioni, campioni di frequenza cardiaca durante l'attività, fonte, bundle identifier e dispositivo.
- Sincronizzazione incrementale con query ancorata: gli UUID HealthKit evitano duplicati; gli aggiornamenti aggiornano i record esistenti; le eliminazioni comunicate da HealthKit rimuovono la copia locale.
- `Ricarica storico da Apple Salute` forza una rilettura completa senza duplicati (utile dopo modifiche ai permessi di lettura). Apple non comunica all'app se la lettura è stata negata: l'interfaccia lo spiega e indica dove verificare i permessi.
- I dati mancanti sono mostrati come non registrati/non disponibili e non vengono stimati.
- Gli allenamenti Apple Watch sono separati dagli eventi programmati nell'app e dalle sessioni registrate nell'app.
- Distanze: cammino/corsa, ciclismo, nuoto, sedia a rotelle e sport sulla neve sono disponibili da iOS 17; canottaggio, pagaia, sci di fondo e pattinaggio usano i tipi HealthKit disponibili da iOS 18. Su iOS 17 questi ultimi risultano non registrati.

### Progressi
- Filtri: Giorno, Settimana, Mese, Anno, Personalizzato (intervallo date).
- Allenamento: numero allenamenti in app e Apple Watch, medie settimanali/mensili, durata, volume (solo serie completate con carico), aderenza eventi, serie e ripetizioni; grafico di frequenza con selezione e dettaglio; record personali su tutto lo storico; andamento per esercizio con grafici di carico massimo, volume e ripetizioni, dettaglio delle singole serie.
- Alimentazione: giorni registrati, media giornaliera, confronto con obiettivi, grafico giornaliero con selezione e apertura della giornata, medie settimanali e mensili, regolarità dei pasti previsti/consumati e pasti fuori piano, elenco delle giornate.
- Apple Watch: riepiloghi, frequenza per periodo, andamento della frequenza cardiaca media/massima, attività e dettaglio degli allenamenti importati.
- Nessuna correlazione alimentazione-prestazioni viene presentata come rapporto di causa-effetto.

### Esportazione e backup
- **PDF**: copertina, indice (report completo), riepiloghi, tabelle e grafici disegnati nel PDF; contenuti selezionabili (report completo, schede, storico allenamenti, Apple Watch, piani alimentari, storico alimentazione, statistiche).
- **CSV**: file separati con BOM UTF-8, separatore `;`, date ISO e decimali con virgola, adatti a Excel/Numbers; il report completo genera più file condivisi insieme.
- **JSON**: backup completo con versione schema, obiettivi, schede, sessioni, eventi, piani e giornate alimentari, allenamenti Apple Salute e campioni di frequenza cardiaca. Reimportabile dall'app con sostituzione di tutti i dati (previa conferma); dopo l'importazione l'ancora HealthKit viene azzerata per permettere la riconciliazione senza duplicati.
- Condivisione tramite `UIActivityViewController` (menu nativo iOS).

### Impostazioni e privacy
- Obiettivi giornalieri facoltativi, personalizzazione Home, Apple Salute, esportazione/backup, gestione dati, informazioni.
- Eliminazione dei soli dati Apple Salute importati oppure di tutti i dati dell'app (i dati originali in Apple Salute non vengono mai modificati).
- Nessun log di dati sanitari; nessuna telemetria; file esportati solo nella cartella temporanea dell'app.

## Architettura

```
Forma/
  App/            Entry point, container SwiftData, router, tab root
  Models/         Modelli SwiftData, bozze value-type, DTO HealthKit
  Services/       Scheduler workout/alimentazione, Analytics, HealthKitClient,
                  HealthKitManager, ExportService, CSV/PDF/JSON, gestione dati
  Support/        Calendario, formattatori, design system, componenti, default
  Features/
    Dashboard/    Home personalizzabile
    Workouts/     Schede, editor, calendario, evento, allenamento attivo, storico
    Nutrition/    Piani, pasti, alimenti, calendario, giornata
    Progress/     Filtri periodo, analisi allenamento/alimentazione/Apple Watch
    Settings/     Obiettivi, Home, Apple Salute, export/backup, gestione dati
    Shared/       Griglia calendario, filtro periodo
  Assets.xcassets App icon e AccentColor
FormaTests/       Test unitari XCTest
Forma.entitlements
```

- **Persistenza**: SwiftData locale. Relazioni a cascata per aggregati (scheda→esercizi, sessione→esercizi→serie, piano→pasti→alimenti, giornata→pasti previsti/consumati→alimenti, allenamento HealthKit→campioni FC). I collegamenti tra aggregati (evento→scheda/sessione, giornata→piano) usano UUID e snapshot del nome per non perdere lo storico se una scheda/piano viene eliminato.
- **Separazione previsto/consumato**: i pasti previsti sono una copia del piano nella giornata; il consumo crea un pasto consumato separato collegato tramite `plannedMealID`. Le modifiche al consumato non cambiano il previsto e viceversa.
- **HealthKit**: `HealthKitClient` (non isolato, converte tutto in DTO `Sendable`) e `HealthKitManager` (`@MainActor`, stato UI e upsert su SwiftData). Nessuna API dell'app Fitness.
- **Export**: snapshot coerente dei dati, generatori separati PDF/CSV/JSON, import JSON completo.
- **Concorrenza**: Swift 6, UI e servizi applicativi su `@MainActor`; il livello HealthKit usa continuation e DTO `Sendable`.

## Stato di verifica (importante)

La CI GitHub Actions compila l'app ed esegue gli XCTest su un runner macOS a ogni push. Restano da verificare su iPhone fisico: resa Liquid Glass, fotocamera/libreria foto, HealthKit e firma/provisioning. L'accuratezza reale del riconoscimento richiede un dataset di foto etichettate; i test automatici coprono ranking, alias, aggregazione dei ritagli e calcolo porzione/calorie.

## Note e limiti intenzionali

- L'app non scrive su Apple Salute e non registra allenamenti dall'app nell'app Salute.
- Non esiste un'app watchOS separata: la prima versione legge gli allenamenti già registrati da Apple Watch in Apple Salute.
- I valori nutrizionali manuali non vengono cercati online. Solo il riconoscimento da foto propone una stima locale, sempre da confermare e correggere.
- Gli obiettivi giornalieri non hanno valori predefiniti: 0 significa non impostato.
- Il calendario è interno all'app; non è stata aggiunta la sincronizzazione con Calendario/EventKit né notifiche locali, non richieste tra le funzionalità obbligatorie.
- Su iOS 17 alcune distanze (canottaggio, pagaia, sci di fondo, pattinaggio) non sono disponibili tramite HealthKit e vengono mostrate come non registrate; diventano disponibili da iOS 18.
- L'interfaccia è in italiano; i controlli di sistema (menu di condivisione, selettore file) seguono la lingua di sistema di iOS.
