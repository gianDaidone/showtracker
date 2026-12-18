# ShowTracker · Piano di migrazione UI e widget Android

**Stato al 14 dicembre 2026** · Migrazione applicata al sorgente. Le caselle
indicano gli interventi applicati. La verifica manuale è distinta dalla
copertura automatica nel resoconto in fondo alla pagina.

La base è il [tema attuale](../lib/core/theme/app_theme.dart) e l'inventario delle
16 rotte del [router](../lib/core/router/app_router.dart), inclusa Debug.
Per i comportamenti valgono [specifiche](02-functional-specs.md), [UI e stato](05-ui-state-management.md)
e [regole di sviluppo](07-clean-code-best-practices.md).

## Riferimenti visivi

| [Serie, dettaglio e uscite](ui-mockup/serie.png) | [Film e Giochi](ui-mockup/film-giochi.png) | [Ricerca e Profilo](ui-mockup/ricerca-profilo.png) |
|---|---|---|
| ![Serie](ui-mockup/serie.png) | ![Film e Giochi](ui-mockup/film-giochi.png) | ![Ricerca e Profilo](ui-mockup/ricerca-profilo.png) |

Usare la seconda versione dell'header, con icona arancione, titolo breve, totale,
freccia e ricerca circolare. Le tavole illustrano lo stile. Titoli, artwork,
orari, stati e conteggi sono esempi. In produzione usare i dati dell'app.
Barre di sistema e gesto Home appartengono ad Android.

## Sequenza di consegna

Ogni riga corrisponde a un cambiamento verificabile e reversibile. Chiuderla
solo dopo le prove indicate sotto. La prima verifica visiva completa è Serie.

| Stato | Fase | Dipende da | Risultato da verificare |
|---|---|---|---|
| Parziale | 0 · Riferimenti | — | Stesse schermate riproducibili prima e dopo con dati simulati |
| Applicato | 1 · Tema e componenti | 0 | Campionario con stati normali, focus, pressione, attesa, errore e disabilitato |
| Applicato | 2 · Navigazione | 1 | Barra, header e pannello di sync convivono senza coprire contenuti |
| Applicato | 3 · Serie | 2 | Dal prossimo episodio alla conferma e al ritorno nella lista |
| Applicato | 4 · Film e Giochi | 3 | Schede, liste, dettagli e azioni specifiche dei due domini |
| Applicato | 5 · Ricerca | 2, 4 | Dal filtro iniziale alla scoperta, aggiunta e ritorno |
| Applicato | 6 · Accesso e Profilo | 2 | Primo avvio, credenziali, privacy e aggiornamenti manuali |
| Applicato | 7 · Sync e Debug | 2, 6 | Trasferimento, riduzione, ripresa e conferma finale |
| Applicato | 8 · Android | 1, 3 | Widget ridimensionabili, anteprime e passaggio all'app |
| Parziale | 9 · Verifica finale | 3–8 | Confronto visivo, regressioni, misure e documentazione |

## 0–1 · Costruire la base

1. Preparare nel sistema di test fixture locali per libreria vuota, singolo titolo,
   lista lunga, anime con cour, immagini mancanti, offline, RAWG assente e sync
   attiva. Fissare orologio, immagini e font per i confronti. Acquisire prima
   i flussi attuali con lo stesso formato di schermo delle prove finali.
2. Estendere solo `AppTheme.dark()` Material 3. Mappare colori esistenti,
   tema di testo e componenti prima di toccare le schermate. Introdurre gli
   stili per componente gradualmente per evitare cambi impliciti alle pagine
   ancora da migrare. Eliminare i colori locali sostituiti a ogni fase.
3. Costruire esempi nei test dei componenti condivisi. Estrarre una variante
   comune quando due domini hanno lo stesso comportamento visivo. Lasciare
   regole, richieste e mutazioni nei rispettivi domini.

| Elemento | Specifica iniziale da provare su dispositivo |
|---|---|
| Colore | Fondo `#161622`, pannelli `#1E1E2E`, separatori `#2C2C3E`, testo `#FFFFFF` e `#9A9AB0`, accento `#E68A00`. Derivare selezione e scrim da AppColors. Testo scuro sull'arancione pieno. Definire anche errori, avvisi e conferme in AppColors, sempre con testo o simbolo. |
| Tipografia | Geist locale con pesi 400/500/600/700 e fallback di sistema per alfabeti mancanti. Licenza OFL disponibile negli asset. Titolo in evidenza 30–34 sp, pagina 24, sezione 20, corpo 16, metadati 13–14. Riprodurre il carattere del titolo Shōgun solo quando appropriato, senza dipendere da un logo. |
| Geometria | Margini 16 dp, spazi 4/8/12/16/24, raggi 12 per immagini, 20 per pannelli, 24 per elemento in evidenza. Capsule per selettore e barra. Superfici opache, separatori solo tra gruppi. |
| Movimento | Transizioni di selezione e conferma brevi, circa 180 ms. Rispettare animazioni ridotte. Nessun carosello automatico. |
| Accessibilità | Bersagli di almeno 48 dp, focus e ordine TalkBack, etichette con azione e stato, contrasto obiettivo 4,5:1 per testo normale e 3:1 per testo grande e controlli. Provare anche lo sfondo fotografico più chiaro. |

### Componenti trasversali da coprire

- **Navigazione e comandi** · Adattare `SectionHeaderTitle`, `LibraryHeaderLink`,
  `LibrarySearchButton`, `AnimatedRefreshButton`. Unificare pulsanti primari,
  secondari, distruttivi, indietro, aggiunta e spunta circolare. Distinguere
  azione disponibile da stato già completato tramite icona, etichetta e semantica.
- **Contenuto** · Riutilizzare `LibraryMediaCard`, `ReleaseTimeline`, `MediaImage`
  e `PagedListFooter`. Prevedere varianti panoramica, riga e poster, badge,
  barre di avanzamento, titoli su più righe e miniature uniformi fra i domini.
  Scegliere il ritaglio in base all'immagine disponibile. Nel dettaglio usare il poster laterale
  quando manca il fondale. Nel feed ritagliare il poster disponibile. Senza immagine mostrare icona e testo.
  Conservare budget di decodifica, placeholder e identità delle immagini.
- **Input** · Uniformare ricerca, cancellazione, campi segreti, selettori,
  chip, filtri, validazione e focus. Al crescere del testo far scorrere i
  segmenti o mandare a capo i gruppi, senza ridurre il carattere.
- **Feedback** · Stesso linguaggio per `AppToast`, SnackBar, banner, skeleton,
  refresh, indicatori, stati vuoti e riprova. Conservare eventuali azioni
  delle SnackBar. Errori persistenti vicino al contenuto. Nessuna eccezione grezza.
- **Finestre** · Dialoghi Material e fogli inferiori con titolo, descrizione,
  azione primaria e annullamento, scorrimento e inset tastiera. Mantenere
  le regole esistenti di chiusura, conferma e blocco dei doppi tap.

## 2 · Struttura comune

- [x] In `ShowTrackerApp` e `MainShell` mantenere IndexedStack, indici, back,
  posizione di scorrimento e tab. Barra flottante con icona e testo per Serie,
  Film, Giochi e Profilo. Giochi condizionale e Debug solo in debug. Su schermi
  stretti ridurre prima i margini, poi adattare la disposizione delle etichette.
- [x] L'intero gruppo icona, nome, totale e freccia apre la libreria. La lente
  apre la ricerca filtrata. Lasciare posto a `SyncStatusAction` anche con
  conteggi a quattro cifre. Separare totale libreria e conteggio della scheda.
- [x] Riservare spazio all'ultima riga sotto la barra, rispettare SafeArea e
  tastiera. Le pagine fuori shell hanno una freccia indietro e nessuna barra
  in basso. Conservare il livello globale di `SyncProgressHost` e dei toast.

## 3 · Serie e anime

- [x] **`/series` · Da vedere**. In `NextEpisodesScreen` rendere il primo
  elemento del gruppo attivo una variante ampia di `NextEpisodeCard`. Dal
  secondo elemento mostrare «In visione». Con uno solo omettere il sottotitolo
  vuoto. Mantenere «Non visti da tempo» separato anche se è l'unico gruppo.
  Il numero del selettore include il primo attivo una sola volta e conserva
  la partizione attuale. Usare esclusivamente `visibleWatchingShowsProvider`
  e `watch_next_rules.dart`. Nessun nuovo ordinamento o fetch per la copertina.
- [x] Variare il layout **dentro la stessa card con la stessa chiave** e lo stesso
  delegate lazy, preservando `findChildIndexCallback`. Verificare promozione
  della seconda riga dopo una spunta, riordino, arretrati, completamento,
  skeleton e animazione. Conservare titolo episodio, codice, badge +N ep e
  barra solo con totale affidabile della stagione o del cour.
- [x] **`/series?tab=1` · In uscita**. Linea sottile, punti arancioni, giorno
  e data, miniatura e codice in `UpcomingEpisodeCard`. Orario solo se preciso.
  Preservare episodi simultanei espandibili e apertura di ciascun dettaglio.
  Non introdurre l'interruttore notifiche suggerito dalle campanelle del mockup.
- [x] **`/series/list`**. In `SeriesListScreen` applicare ricerca locale,
  filtri per stato, `ShowCard` con poster, stato e progresso. Distinguere
  libreria vuota da filtri senza risultati. Riutilizzare la struttura nella fase 4.
- [x] **`/series/detail/:id`**. Fondale sfumato, indietro e refresh leggibili,
  titolo, metadati, voto, sinossi, informazioni, aggiunta, stato e rimozione
  con conferma. Mantenere distinti avviso anime e snapshot locale. Per la
  revisione richiesta il riepilogo con stagioni, episodi e stato precede
  «Episodi». Nessun pulsante per il visto sotto il titolo.
- [x] **Episodi**. `SeasonSection` resta uno sliver lazy con conteggi e apertura
  stagione/cour. Ridisegnare `EpisodeTile`, `EpisodeCodeBadge`, immagine o numero,
  dettaglio nel foglio, sinossi e dialogo per episodio singolo, precedenti o
  annullamento. Verificare futuri, totali ignoti, mapping assente e dati stale.
  Leggere [provider serie](../lib/features/series/providers/series_providers.dart)
  prima dell'implementazione e rispettare la [pipeline anime](09-anime-pipeline.md).

## 4 · Film e Giochi

| Rotta | Lavoro e prova di accettazione |
|---|---|
| `/movies` | Primo «Da vedere» in evidenza, poi «In lista», senza duplicare il primo. Anno e durata se disponibili. Spunta per visto. Timeline «In uscita» per giorno locale. Film senza data ancora in «Da vedere». |
| `/movies/list` | Ricerca locale, chip di stato, poster e titolo completo. Conservare filtri e posizione al ritorno. |
| `/movies/detail/:id` | Fondale, refresh, metadati, sinossi, pannello informazioni, aggiunta, selettore e conferma rimozione. Nessuno stato «In visione». Verificare anche la vista di errore. |
| `/games` | Primo Backlog in evidenza, poi «Da giocare». Mantenere fino a due piattaforme, voto RAWG e ore stimate se presenti. Timeline con «Data da annunciare» in fondo. In Giocati distinguere voto personale e abbandono. Senza chiave mostrare configurazione RAWG e aiuto. |
| `/games/list` | Copertine, filtri, stati, ricerca e viste vuote. Verificare titolo lungo, copertina mancante e piattaforme multiple. |
| `/games/detail/:id` | Layout comune dei dettagli con tag, descrizione espandibile, dati, aggiunta e refresh. Conservare galleria, visualizzatore a schermo intero, zoom, trailer, player e ritorno. Verificare contenuti multimediali assenti o falliti. |

- [x] Riutilizzare le righe e i comandi dei rispettivi feed. Il foglio voto giochi
  conserva mezzi punti, abbandono, annullamento e ripristino nel backlog.
  Mostrare chiaramente quando un'azione cancella il voto. Verificare che un cambio
  di credenziali o una rimozione durante il caricamento non ripristini il record.

## 5 · Ricerca e scoperta

- [x] **`/search`**. Campo con lente, cancella e ritorno alla sezione d'origine.
  Preservare `filter`, sezione evidenziata e tastiera. Segmenti Tutti, Serie TV,
  Film e Giochi se abilitato. Query vuota apre `DiscoverView`. Un solo carattere
  non avvia richieste. Provare cambio rapido del filtro con richiesta in corso.
- [x] **Scoperta**. Righe orizzontali per Tutti, miniature e «Vedi tutti».
  Per dominio mostrare lista verticale paginata e chip Per te, Di tendenza,
  Più votati. Escludere titoli già tracciati, mantenere il fallback senza
  suggerimenti, lo stato della singola riga e la cache condivisa.
- [x] **Risultati**. Uniformare `SearchResultTile`, miniatura, badge dominio,
  aggiunta e conferma. Usare `searchErrorMessage` offline. Se fallisce la pagina
  successiva conservare i risultati e proporre un tentativo esplicito nel footer.
- [x] **`/games/search`**. Portare ricerca dedicata, suggerimento vuoto,
  risultato, miniatura e aggiunta agli stessi stili. `SearchShowsScreen` e
  `SearchMoviesScreen` sono fuori dal router. Verificare anche i riferimenti
  nei test, applicare gli stessi componenti se mantenute e trattare l'eventuale
  rimozione in una modifica separata. Nessuna nuova rotta.

## 6 · Accesso, Profilo e aggiornamenti

- [x] **`/onboarding`**. Logo esistente, titolo breve, accesso TMDB in primo
  piano, opzioni avanzate e RAWG opzionale. Pulsanti leggibili con tastiera
  aperta. Provare attesa browser, ritorno da link, annullamento ed errore.
  Condividere `SecretKeyDialog` per i flussi compatibili. Mai mostrare chiavi
  nei riepiloghi o nelle catture. RAWG da solo non apre la home.
- [x] **`/settings`**. Testata Profilo e sync separata. Riepilogo con sfondo
  locale sfumato e totali da stream, adattabile a due o tre domini e libreria
  vuota. Gruppi Account e App, titoli, icone, badge servizio, stato testuale,
  frecce e footer. In `settings_widgets.dart` coprire anche il foglio account,
  sostituzione credenziali, conferma disconnessione e ritorno all'accesso.
- [x] **`/privacy`**. Schede per argomento, gerarchia di lettura, fonti,
  eventuali link e testo ingrandito. Preservare tutto il contenuto informativo.
- [x] **Aggiornamenti**. Adattare `AppUpdateTile`, dialoghi di disponibilità,
  autorizzazione installazione e download. Verificare tap manuale, già aggiornato,
  versione disponibile, progresso, annullamento, errore e ritorno da impostazioni.
  Nessun controllo automatico. Le finestre di sistema restano native.

## 7 · Trasferimento e strumenti interni

- [x] **`/sync`**. Separare invio e ricezione. QR su fondo chiaro con margine
  libero, istruzioni e rigenerazione alla scadenza. Cornice scanner, oscuramento
  esterno e messaggio per fotocamera indisponibile. Verificare pausa/ripresa,
  codice errato e riprova. Evitare dati sensibili nelle anteprime.
- [x] **Pannello globale**. Banner sopra il contenuto senza spostare la pagina.
  Mostrare fase e avanzamento aggregati, riduzione, icona compatta e riapertura
  da header, liste, dettagli, ricerca, Profilo e QR. Provare cambio pagina,
  recupero parziale, errore e fine con toast. L'avviso giochi senza chiave
  rimane accessibile fino a «Ho capito». Chiudere non equivale a confermare.
  Conservare il [contratto di sync](10-p2p-sync.md).
- [x] **`/debug`**. Uniformare azioni, controlli del ritardo, elenco notifiche,
  aggiornamento e cancellazione singola o globale. Verificare che in release
  spariscano sia voce sia rotta.

## 8 · Nuovo design dei widget Android

[![Proposta per i widget Da vedere e In uscita](ui-mockup/widget-android.png)](ui-mockup/widget-android.png)

La proposta riusa i due receiver e i dati disponibili. Le dimensioni in celle
indicano il formato iniziale. Scegliere la variante in base allo spazio effettivo
di ogni istanza, anche dopo un ridimensionamento.

| Widget | Composizione | Spazio ridotto e casi limite | Tocco |
|---|---|---|---|
| **Da vedere** · 2×2 | Immagine a tutta superficie, sfumatura scura, piccola etichetta TV, titolo e codice arancione. In larghezza separare testo e foto se migliora la lettura. | Togliere prima l'etichetta. Al minimo di 40 dp usare un unico accesso riconoscibile a Serie. Se manca la foto usare fondo pieno. «Tutto in pari!» senza vecchi dati o link al titolo precedente. | Con ID valido la scheda apre il dettaglio. La freccia apre Serie e ha descrizione «Apri le serie». Nessuna spunta che suggerisca una modifica dei progressi. |
| **In uscita** · 4×2 | Sostituire le due colonne con due righe. Miniatura, titolo, codice, indicazione relativa arancione e data. | Se manca spazio togliere prima testata e immagini, mantenere la data. Con un titolo usare una sola riga. Con zero mostrare «Nessuna uscita». Se una data relativa è incerta privilegiare quella assoluta. | Intera superficie verso `/series?tab=1`. Nessun comando distinto per riga. |

- [x] Renderizzare con XML e `RemoteViews`. Definire risorse colore equivalenti
  ad AppColors. Aggiornare `widget_maratona.xml`, `widget_prossimamente.xml`,
  relativi drawable e scelta del layout in `MaratonaWidgetProvider` e
  `ProssimamenteWidgetProvider`. Gestire cambi di dimensione e più istanze
  senza cambiare identità dei receiver, chiavi di `widgets_manager.dart`,
  frequenza di aggiornamento o patch [home_widget](../third_party/README.md).
- [x] Ripulire immagini, testi e destinazioni al cambio dei dati. Provare file
  assente o illeggibile, due uscite che diventano una e poi zero, cambio giorno,
  dati offline e caratteri grandi. Nessun download aggiuntivo dal launcher.
- [x] Aggiornare entrambi i layout `*_preview.xml`, il generatore
  [PowerShell](../tool/generate_widget_previews.ps1) e i PNG di fallback con
  contenuti dimostrativi. Allineare sfondo di avvio, passaggio al primo frame
  e icone di notifica nel rispetto dei vincoli Android. Mantenere il logo.
- [ ] Verificare in un ambiente Android isolato installazione sopra una build
  di prova con widget già posizionati, selettore, ridimensionamento, rotazione,
  tap con app chiusa e aperta e persistenza dopo riavvio. Distinguere le prove
  reali dai test su canali simulati. Vedi [integrazioni Android](11-android-integrations.md).

## 9 · Verifica e rilascio

### Controlli per ogni modifica

- [ ] Allegare confronto prima/dopo con gli stessi dati e indicare le differenze
  intenzionali rispetto ai mockup. Aggiungere test visivi deterministici per
  componenti e pagine principali. Usare immagini locali controllate nei test,
  senza confrontare pixel per pixel il rendering Flutter con le tavole generate.
- [ ] Provare larghezze di 320, 390 e 600 dp, orientamento orizzontale, testo
  100%, 130% e 200%, tastiera, navigazione a gesti e a pulsanti. Verificare
  titoli lunghi, lettura TalkBack e ultimo elemento raggiungibile.
- [ ] Provare caricamento, zero, uno, molti, errore iniziale, errore parziale,
  rete assente, refresh e ritorno. Conservare stato delle schede, filtri,
  posizione, conferme e cronologia. Nessun salvataggio doppio con tap ripetuto.
- [x] Mantenere container e provider esistenti, `retry: noProviderRetry`,
  letture async sicure e controlli dopo dispose. Nessuna modifica a schema,
  credenziali, code AniList, scheduling o timestamp per motivi grafici.
  Aggiornare [02](02-functional-specs.md), [05](05-ui-state-management.md)
  e [11](11-android-integrations.md) quando cambia il contratto relativo.

### Prove mirate e chiusura

| Area | Base esistente in `test/` da estendere |
|---|---|
| Tema, accesso, shell | `widget_test.dart`, `core/router/app_router_test.dart`, `core/media_image_test.dart`, `features/settings/entry_accessibility_test.dart` |
| Serie | In `features/series/presentation/` usare `next_episodes_screen_test.dart`, `feed_identity_test.dart`, `season_virtualization_test.dart`, `episode_tile_test.dart`, `previous_episodes_test.dart`, `cold_offline_screen_test.dart` |
| Film, Giochi, Ricerca | `movies_screen_test.dart`, `movie_detail_screen_test.dart`, `games_list_screen_test.dart`, `search_screen_test.dart` nelle rispettive cartelle di presentazione. Aggiungere casi per voto e galleria. |
| Profilo, sync e widget | `privacy_accessibility_test.dart`, `sync_screen_privacy_test.dart`, `sync_progress_panel_test.dart`, `widgets_manager_test.dart`, `native_widget_metadata_test.dart`. Aggiungere prove su launcher. |

Eseguire prima i test interessati, poi in sequenza su Windows, con dipendenze
già risolte, secondo la [guida ai test](../test/README.md).

```powershell
flutter analyze --no-pub
flutter test --no-pub
```

Usare DB in memoria e servizi simulati. Non installare o disinstallare runner
con l'identità Android dell'app personale. Per le modifiche native verificare
anche la compilazione Android e annotare dispositivo, launcher ed esito.

Confrontare prima e dopo sullo stesso dispositivo in modalità profile lo
scorrimento dei feed, una stagione lunga, la galleria e il ritorno dalla ricerca.
Registrare tempi dei frame, memoria immagini e richieste duplicate. Indagare
regressioni riproducibili prima del rilascio. Se una fase fallisce, ripristinare
la sola modifica visiva interessata, mantenendo i test di regressione e i dati
locali. Chiudere il piano solo dopo aver registrato esiti e limiti residui.

## Riscontro della migrazione

### Librerie, Profilo e Privacy del 18 dicembre 2026

- Mockup approvati nella tavola «ShowTracker · Mockup librerie» (artifact privato).
- Le mie serie, I miei film e I miei giochi usano `LibraryCollectionScreen`:
  testata come Cerca, campo filtro sempre visibile, filtri con icona colorata
  e conteggio in pill. «Tutti» mostra una riga di copertine per stato, con le
  misure di Cerca Tutti; uno stato apre la lista verticale. `ShowCard` rimosso.
- Profilo senza pulsante sync nella testata, riepilogo e righe compatti,
  etichette invariate: entra in 390×844 dp senza scorrere.
- Privacy riscritta: riepilogo «In breve», voci espandibili, logo TMDB rimosso
  (resta in Cerca). Testi ridotti: non riportano più AES-GCM, l'aggiornamento
  richiesto su entrambi i dispositivi, la revoca TMDB offline e la gestione degli
  account sui siti dei fornitori. Rivedere `privacy-and-services.md` se servono.

### Completamento del 16 dicembre 2026

- Cerca ridisegnata: intestazione con icona e fonti dati (logo TMDB e marchi
  testuali RAWG e AniList), selettore `LibraryTabs`, liste Per te / Di tendenza /
  Più votati come schede con icona e sottolineatura, risultati sulla riga di
  `LibraryMediaCard` raggruppati per tipo con «Tutti», stati vuoto ed errore
  comuni in `search_status.dart`. Verificata su emulatore; test con testo al 130%.

- Dettagli Film e Giochi portati sulla struttura del dettaglio Serie con i
  componenti di `media_detail.dart`. Giochi: fondale dalla copertina, galleria
  dagli screenshot, stato in libreria e rimozione con conferma (prima era
  immediata dal pulsante «Nel backlog»).
- Dialoghi, fogli, toast, SnackBar, campi di ricerca e pulsanti uniformati
  tramite tema e `app_dialogs.dart`. Debug e Privacy allineati alle altre pagine.
- Widget ridisegnati. «In Uscita» aveva perso il tema perché il layout usava
  il fondo scuro fisso: ora entrambi seguono chiaro/scuro (vedi
  [integrazioni Android](11-android-integrations.md#colori-e-tema)).
- Notifiche con accento e testo espanso; icona dell'app ricolorata.
- Verifica su emulatore: dettagli Film e Giochi, foglio voto, ricerca giochi,
  selettore widget, Da Vedere con foto e In Uscita in tema chiaro e scuro.
  Non provati sul launcher: Da Vedere senza foto e nel formato minimo,
  la consegna reale delle notifiche.

- Il 14 dicembre 2026 `flutter analyze --no-pub` non ha segnalato problemi.
  Tutti i 500 test di `flutter test --no-pub` sono passati. La compilazione
  con `flutter build apk --debug --no-pub` ha prodotto l'APK Android.
- Componenti Flutter in `lib/core/theme`, `lib/core/widgets` e nelle cartelle
  di presentazione. Le 16 rotte conservano gli stessi indirizzi e indici.
  La shell di debug mostra anche Debug. Le anteprime del piano mostrano la
  navigazione di produzione.
- L'emulatore Android è stato usato con identità separata, database in memoria,
  immagini locali dimostrative e provider simulati. Controlli visivi su Serie,
  Film, Giochi, Profilo, Ricerca, libreria e dettaglio serie. Il carattere
  e l'icona Serie sono stati verificati con un confronto delle intestazioni.
  Il nuovo simbolo TV allinea il centro del display al titolo. Il riepilogo
  precede la sezione Episodi anche con una sola stagione. Il comando per
  segnare un episodio visto resta nell'elenco degli episodi e in Da Vedere.
  È stato rimosso dal blocco sotto il titolo della serie.
- Rendering nativo delle RemoteViews su emulatore a 160×160, 340×160,
  250×110 e 40×40 dp. Restano da verificare sul launcher la sostituzione di
  un'installazione di prova con widget esistenti, rotazione e riavvio.
- `test/core/library_ui_test.dart` verifica l'allineamento, le azioni distinte
  e le combinazioni di larghezza e scala. I test di integrazione nativa
  con credenziali reali, il trasferimento fra due dispositivi, TalkBack e
  le misure comparative in profile restano nella checklist di rilascio.
