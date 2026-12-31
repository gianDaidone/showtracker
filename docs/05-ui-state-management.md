# Stato, navigazione e UI

## Riverpod 3: regole operative

Fonti: `lib/core/riverpod_utils.dart`, `lib/features/*/providers/`, `lib/main.dart`.

- Stato condiviso in Riverpod; `setState` resta ammesso per stato locale del widget.
- Ogni nuovo `ProviderContainer`/`ProviderScope` deve ricevere `retry: noProviderRetry`.
- Servizi annotati con `@riverpod`; provider generici di paginazione scritti a mano.
- `TrackedShowsNotifier`, `TrackedMoviesNotifier`, `TrackedGamesNotifier`,
  `AuthController`, `RawgAuthController` sono `keepAlive`: non rimuoverlo senza
  riprogettare le operazioni async in corso.
- I notifier delle librerie scrivono nei DAO e restituiscono stream in `build()`.
  Non aggiornare una copia parallela della lista come fonte autorevole.
- Un provider autoDispose letto con `read(p.future)` senza listener può essere
  eliminato durante un await. Per letture imperative usare `readFuture` su Ref
  o container; per servizi sincroni mantenerne una subscription quando necessario.
- Nei provider, verificare `ref.mounted` prima di usare ref/state dopo lavoro
  asincrono suscettibile di disposal. Non confonderlo con `context.mounted`.
- In Riverpod 3 i listener dei widget invisibili nell'IndexedStack possono
  essere sospesi: il lavoro globale non deve dipendere da una tab nascosta.
- Non usare `.valueOrNull`: il codice usa `.value`.
- Provider generati: il suffisso `Notifier` sparisce dal nome, ad esempio
  `TrackedShowsNotifier` → `trackedShowsProvider`.
- `StateProvider` è nel pacchetto `flutter_riverpod/legacy.dart`;
  `ProviderListenable` in `flutter_riverpod/misc.dart`.

## Provider che definiscono contratti condivisi

| Provider / coordinatore | Responsabilità |
| --- | --- |
| `trackedShowsProvider`, `trackedMoviesProvider`, `trackedGamesProvider` | Librerie reattive DB |
| `rawShowDetailProvider`, `showDetailProvider`, `seasonDetailProvider` | Dettaglio grezzo, arricchito e stagione/cour |
| `animeDataProvider`, `redistributedAnimeEpisodesProvider` | Mapping normalizzato e fetch condiviso episodi anime |
| `allSeasonEpisodeCountsProvider` | Stream condiviso conteggi; family come proiezioni |
| `visibleWatchingShowsProvider` | Lista e conteggio Da Vedere, osservando anche cache |
| `upcomingEpisodesProvider` | Episodi in uscita, anche per widget |
| `foregroundRevisionProvider` | Ritorni in primo piano: va osservato da ogni lista che confronta date con «adesso» |
| `showDiscoverProvider`, `movieDiscoverProvider`, `gameDiscoverProvider` | Liste discovery per `DiscoverList` |
| `metadataRecoveryProvider` | Lavoro app-level per placeholder sync, separato dalla pagina QR |

Il file centrale per serie è `lib/features/series/providers/series_providers.dart`:
leggerlo prima di modificare serie, notifiche o numerazione.

## Navigazione

Fonti: `lib/core/router/app_router.dart`, `lib/core/shell/main_shell.dart`.

| Branch | Route | Tab |
| --- | --- | --- |
| 0 | `/series` | Serie, `NextEpisodesScreen`; query `tab` |
| 1 | `/movies` | Film |
| 2 | `/games` | Giochi, voce condizionata da `kEnableGames` |
| 3 | `/settings` | Profilo |
| 4 | `/search` | Ricerca nella shell, senza voce nella barra; query `filter` |
| 5 | `/debug` | Solo debug |

- `StatefulShellRoute.indexedStack` conserva lo stato delle sezioni.
- Indici hardcoded in `MainShell`: cambiare router e tab insieme.
- Il branch giochi esiste nel router anche quando si nasconde la voce navbar.
  Il flag non costituisce da solo una protezione della route.
- La ricerca mantiene evidenziata l'ultima sezione visitata.
- Route fuori shell: `/onboarding`, `/series/list`, `/series/detail/:id`,
  `/movies/list`, `/movies/detail/:id`, `/games/list`, `/games/search`,
  `/games/detail/:id`, `/sync`, `/privacy`.
- Il redirect aspetta il caricamento auth; non autenticato → onboarding;
  autenticato su onboarding → serie. `/` è ricondotto a `/series`.
- `appRouterProvider` mantiene una sola istanza di `GoRouter`: un listener auth
  aggiorna i redirect tramite `refreshListenable` quando cambia l'accesso
  (autenticato/non autenticato), senza ricreare lo stack o
  completare le future delle route aperte. Router e notifier di refresh vengono
  disposti dal provider alla chiusura del container proprietario.
- Il redirect del router valida gli ID dei dettagli come interi positivi int32
  prima dei builder, che usano `int.parse`; ID non validi tornano a `/series`.
  Gli indici del tab episodi sono limitati all’intervallo 0–1.

## Gerarchia UI e stile

```text
ShowTrackerApp → MaterialApp.router → GoRouter
  ├── MainShell → StatefulNavigationShell → schermata della sezione
  └── schermate full-screen / dettaglio
```

- Tema unico: `AppTheme.dark()` in `lib/core/theme/app_theme.dart`.
- Material 3; `AppColors.background` #161622, surface #1E1E2E, accent #E68A00.
  Raggi in `AppRadii`: immagini 12, righe e pulsanti 14, pannelli 18,
  evidenza e dialoghi 22, fogli 28. Il tema definisce pulsanti pieni
  (arancione, testo scuro), di testo, con bordo, dialoghi e fogli: le
  schermate non ridefiniscono questi stili.
- Dialoghi e fogli: `lib/core/widgets/app_dialogs.dart` (`showAppConfirmDialog`,
  azioni secondaria/primaria/distruttiva, `SheetHandle`, `sheetDecoration`).
  I fogli usano `useRootNavigator: true` per stare sopra la barra della shell.
- Dettagli serie, film e giochi condividono `lib/core/widgets/media_detail.dart`:
  fondale sfumato, intestazione, trama, pannello informazioni, avvisi,
  azione primaria, rimozione con conferma e vista d'errore con «Riprova».
- Campi di ricerca: `AppSearchField`. Toast: successo verde, errore rosso.
- Nuovi testi utente italiani; mantenere etichette per dominio e mesi italiani.
  Label metadati anime come `Winter 2026` sono un comportamento esistente del modello.
- Geist è incluso localmente in `assets/fonts/` insieme alla licenza OFL,
  registrata in `main.dart`. I colori semantici risiedono in `AppColors`.
- `LibraryHeaderLink` raggruppa simbolo, titolo breve, totale e freccia.
  `SeriesSymbol` disegna l'antenna sopra il display centrato sul titolo.
  Il pulsante di ricerca circolare apre il filtro del dominio.
- `LibraryTabs` sceglie fra segmenti della stessa larghezza e scorrimento
  orizzontale secondo il testo misurato. `LibraryFilter` gestisce i selettori
  di stato dei dettagli. La barra della shell lascia spazio alla tastiera.
- `LibraryCollectionScreen` (in `library_collection.dart`) è la pagina comune
  di `/series/list`, `/movies/list` e `/games/list`. Il dominio fornisce stati
  ed etichette, la copertina e la riga. Il campo filtro è sempre visibile.
  `LibraryStatusChip` mostra icona e colore di `libraryStatusLook` e il
  conteggio in una pill. Con «Tutti» ogni stato non vuoto è una
  `LibraryPosterRow`: copertine 108×92 dp come le righe e Cerca Tutti, al
  massimo 20, con la striscia del colore di stato accanto al titolo, poi
  «Vedi tutti». Con uno stato scelto la lista è verticale con `LibraryListRow`
  su `LibraryMediaCard`, senza freccia. `StatusMessage` è condiviso con Cerca.
- `LibraryMediaCard` usa immagini di altezza indipendente dai metadati.
  La panoramica occupa il 58% della larghezza dello schermo in altezza
  (216–290 dp). Le righe usano 108×92 dp, le uscite 88×60 dp. Sotto 360 dp
  le larghezze diventano 76 e 64 dp.
  La riga ha la stessa struttura in Serie, Film, Giochi, librerie, Cerca ed
  episodi: immagine, poi titolo, `subtitle` grigio e `footer` allineato al
  fondo dell'immagine; a destra `badge` a righe impilate con l'azione sotto.
  Un dato assente lascia vuoto il suo posto e non sposta gli altri. `details`
  serve solo alla panoramica e alle uscite. Il titolo può andare a capo, il
  `subtitle` resta su una riga.
  `LibrarySectionTitle` e `LibrarySectionLabel` mostrano il titolo di sezione
  con la striscia del colore di stato (`libraryStatusLook`). In Uscita e Cerca
  non la usano: giorni e categorie non sono stati.
  In Uscita riusa la riga comune anche per gli episodi con orario preciso.
  Le sigle delle console mantengono il nome completo per la lettura vocale.
  `MediaCheck`
  riceve stato e callback dal dominio. L'azione di riga resta distinta dal tap
  sulla scheda. Conservare il delegate e la chiave passando fra le varianti.
- Profilo presenta il riepilogo dei domini su uno sfondo locale disegnato
  da `_Ridges`, oppure il messaggio di libreria vuota. Righe da 60 dp: su
  390×844 dp sta in uno schermo senza scorrere, con la versione in fondo.
  Nessun comando sync nella testata: il trasferimento è la voce del gruppo App.
- Privacy ha un riepilogo in tre frasi e voci `ExpansionTile` per fonti dati
  e permessi. Le attribuzioni testuali TMDB e RAWG restano in fondo; il logo
  TMDB compare in Cerca.
- `ReleaseTimeline` costruisce le righe lazy per giorno. Ogni dominio
  seleziona i propri elementi e fornisce le chiavi stabili e la card.
- Componenti riutilizzabili: `lib/core/widgets/` e
  `lib/features/settings/presentation/widgets/settings_widgets.dart`.
- Le scritture avviate da un tocco (voto, stato, episodio visto) devono intercettare
  l'errore e mostrarlo con `AppToast`; mai il testo dell'eccezione in lista o ricerca.
- I pulsanti disegnati a mano dichiarano etichetta e ruolo (`Semantics` o `tooltip`) e
  rispondono al tocco su almeno 48 dp anche se il cerchio visibile è più piccolo:
  `AnimatedRefreshButton`, `DetailBackButton`, `CircleCloseButton`. Allargando l'area,
  togliere la differenza dai margini per non spostare il disegno.
- Riutilizzare `AppToast`, `AnimatedRefreshButton` e `PagedListFooter` dove pertinenti.
  `DetailRefreshButton` gestisce attesa ed esito per i dettagli film e giochi: la
  callback deve attendere la richiesta e propagare l'errore. Le due schermate usano
  `skipError: true`, così un aggiornamento fallito non sostituisce il dettaglio visibile.
- Layout usa vincoli locali, `LayoutBuilder`, `MediaQuery` e SafeArea; non esiste
  un sistema globale di breakpoint tablet/desktop. Non promettere supporto non verificato.
- Verificare tastiera, inset inferiori, testo ingrandito e onboarding scorrevole.

## Liste e immagini

- Stagioni: `SeasonSection` è un gruppo sliver con lista lazy. Non sostituire
  con Column di tutti gli episodi o ListView shrink-wrapped annidata.
- Conservare key show/cour e `findChildIndexCallback` dei feed: rimozioni e
  riordini non devono ricreare lo State delle card superstiti.
- `MediaImage` in `lib/core/widgets/media_image.dart` limita decode secondo
  layout, DPR e aspect ratio, anche con `imageBuilder`.
- Conservare uguaglianza/hash di `MediaImageProvider` e risoluzione sincrona
  delle chiavi sorgenti: evitarne la regressione che riavvia placeholder/fade.
- Solo host/path TMDB noti scelgono varianti CDN; per RAWG non riscrivere URL arbitrari.
- Zoom fullscreen resta intenzionalmente non limitato dal budget dei thumbnail.
- Non aggiungere retention illimitata o tagli globali a ImageCache senza profiling.

Test: `test/core/router/app_router_test.dart`, `test/core/media_image_test.dart`,
`test/features/series/presentation/{feed_identity,season_virtualization}_test.dart`.

## Avanzamento QR globale

`syncControllerProvider` possiede il lavoro, `syncPanelOpenProvider` soltanto la
visibilità. `SyncProgressHost` nel builder di MaterialApp sovrappone un banner
fluttuante in alto, senza ridimensionare navigator, liste o navbar e senza barriera
modale. La chiusura riduce il banner a `SyncStatusAction`: l'azione è accanto alla
ricerca nelle intestazioni di serie/film/giochi, nelle liste e ricerche e nelle
intestazioni dei dettagli, del Profilo e della pagina QR. L'indicatore compatto
distingue lavoro attivo e conferma richiesta. Il tap riapre il banner.
I testi mostrano solo avanzamento generale; niente titoli, ID, fasi interne o
errori tecnici. Alla conclusione si chiudono banner e icona, con un breve toast.
Un avviso giochi non letto apre automaticamente il banner anche se era ridotto;
chiuderlo non equivale a «Ho capito». Finché non viene confermato, resta accessibile
anche dopo la fine del lavoro, una nuova scansione o il recupero dei dettagli.
Le librerie restano autorevoli negli stream DB: nessuna invalidazione globale.
`visibleWatchingShowsProvider` continua a decidere lista e conteggio Da Vedere.

Il banner distingue il totale misto «Serie, film e giochi» dalla ripresa dei soli
giochi («Aggiornamento giochi», N/T giochi aggiornati). Il denominatore di un retry
riguarda solo il suo insieme di lavoro; non viene riutilizzato il totale del QR
precedente. L'attesa dell'ultimo contenuto ha una breve indicazione esplicita.
