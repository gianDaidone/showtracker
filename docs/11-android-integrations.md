# Integrazioni Android

## Notifiche e avvio

Fonti: `lib/core/services/notification_service.dart`,
`lib/core/services/startup_coordinator.dart`, `lib/main.dart`,
`lib/features/series/providers/series_providers.dart`.

- `NotificationService.init` inizializza database timezone, timezone dispositivo
  con fallback UTC se il nome non è leggibile o riconosciuto, e plugin prima di
  `runApp`. Non solleva errori: senza notifiche l'app deve comunque aprirsi.
- Il prompt notifiche viene dopo il primo frame; non deve bloccare setup widget
  o installazione dei listener recovery metadati.
- `StartupCoordinator` possiede l'unico avvio della scansione completa dopo
  prompt e auth. Scansioni concorrenti condividono una Future in-flight.
  Al ritorno nell'app la ripete solo dopo 6 ore; dalla seconda scansione i dettagli
  vengono richiesti di nuovo, perché le card tengono vivi quelli precedenti.
- La prima scansione di un processo non richiede le serie aggiornate da meno di 6 ore
  (`ShowRefreshLog`): ripianifica la notifica dai dati salvati, perché l'arresto forzato
  elimina gli allarmi. Le richiede comunque se il prossimo episodio è già uscito o è
  cambiato, se la cache dei cour è scaduta o se l'ultimo aggiornamento era incompleto
  (snapshot locale, AniList o stagione non disponibili). Le scansioni successive nello
  stesso processo non saltano nulla.
- Notifiche solo per serie che le ammettono (`wantsEpisodeNotifications`: non
  completate né abbandonate). `_scheduleNotification` rilegge lo stato dal DB prima e
  dopo la pianificazione e cancella se la serie non è attiva o non esiste più.
  Cancella anche quando il prossimo episodio non è più annunciato, ma mai per dati
  mancanti: AniList assente o scaduto, stagione non scaricata, snapshot locale.
- Uno stato inattivo ricevuto via sync cancella la notifica subito dopo l'import.
  Gli errori delle cancellazioni automatiche vanno solo nel log.
- Scansione startup e notifiche provocate da aggiunta/stato/progresso sono flussi distinti.
- Serie regolari e cour anime segnaposto: orario di riferimento 09:00; altri
  anime: timestamp AniList quando disponibile. `useExactTime` conserva il timestamp, ma il plugin usa comunque
  `AndroidScheduleMode.inexact`: non garantisce consegna al secondo.
- ID notifica basato su TMDB ID; registro diagnostico in memoria valido solo
  nella sessione corrente, non inventario persistente delle notifiche OS.
- Ricevitori Manifest gestiscono notifiche pianificate e reboot/package replace.
- `_resolveNextEpisode` deve scavalcare il puntatore TMDB già trasmesso; snapshot
  locali parziali non devono rischedulare o cancellare puntatori validi.
- Resa: icona monocromatica `ic_notification` tinta con l'accento `#E68A00`,
  categoria promemoria, sottotitolo «Nuovo episodio» e orario di uscita.
  Titolo: nome della serie. Testo (`episodeBody`): `S01E01 · «Titolo»`, o
  `Nome stagione · E05` per stagioni con nome proprio; il segnaposto TMDB
  «Episodio N» viene omesso. Testo espanso (`expandedBody`): la stessa riga
  in grassetto e «Disponibile oggi» o «In onda ora» per gli anime.
- Layout: `EpisodeNotificationDecorator.kt` (solo canale `episode_releases`)
  sostituisce il contenuto con `notification_episode_collapsed/expanded.xml`:
  intestazione di sistema, testi a sinistra con stili di sistema (seguono
  chiaro/scuro) e locandina verticale centrata a destra, ridotta a 216 px
  RGB_565. Aggancio nel plugin copiato in `third_party/flutter_local_notifications`
  (vedi [third_party/README.md](../third_party/README.md)), registrato in
  `ShowTrackerApplication` così vale anche quando l'allarme avvia il processo.
- Locandina come `largeIcon`: scaricata (TMDB w342) alla pianificazione in
  `notification_posters/<tmdbId>.jpg` del supporto app. `<tmdbId>.jpg.url` conserva
  l'indirizzo di origine: il file si riscarica solo se cambia o se manca.
  Se il download fallisce la notifica esce senza immagine.
- Debug → «Manda subito» / «Tra N secondi» mostrano «Serie di prova» con la
  locandina inclusa `debug_notification_poster` (protetta in `raw/keep.xml`).
- Test del testo e MethodChannel non provano consegna OS con app chiusa.

## Widget home: Dart → plugin → Kotlin

Fonti:

- `lib/widgets_manager.dart`.
- `android/app/src/main/java/com/example/showtracker/MaratonaWidgetProvider.kt`.
- `android/app/src/main/java/com/example/showtracker/ProssimamenteWidgetProvider.kt`.
- `android/app/src/main/res/layout/` e `res/xml/`.

| Componente stabile | Etichetta nel selettore | Dati |
| --- | --- | --- |
| `MaratonaWidgetProvider` | Da Vedere | Prossimo episodio da guardare |
| `ProssimamenteWidgetProvider` | In Uscita | Prossimi episodi annunciati |

- Non rinominare receiver per cambiare il testo visibile: le istanze launcher
  dipendono dall'identità del componente.
- Listener globali osservano `visibleWatchingShowsProvider` e
  `upcomingEpisodesProvider` dopo setup e ripristino auth.
- «Da Vedere» propone la stessa serie della card grande (`splitByActivity`): solo
  serie attive, uscita più recente per prima. Se restano episodi soltanto in
  «Non visti da tempo» mostra «Nessuna novità», senza azione né immagine.
- La preparazione usa provider/regole condivisi e `seasonDetailProvider` cour-aware.
  Non chiamare direttamente stagione TMDB grezza per un anime.
- Refresh coalescenti per container: una preparazione attiva, passaggio trailing
  se arrivano nuove richieste; Future completata dopo l'intero drain.
- Preparare snapshot prima di pubblicarlo. Commit nativi per chiave restano
  separati; serializzazione Dart non è un lock atomico tra isolate.
- Download immagine condiviso per URL, timeout 10 s, cache file nella directory
  documenti; nessun pruning globale. Gestire anche immagini assenti.
- Non disporre il container di produzione; il provider DB ne chiuderebbe il singleton.

### Layout adattivi

`WidgetLayout.kt` legge le dimensioni per istanza, gestisce il ridimensionamento
e azzera le bitmap mancanti. I due receiver conservano nomi e chiavi.
Da Vedere (2×2) con foto usa `widget_maratona.xml`: immagine sfumata, testo
chiaro e freccia arancione, uguali nei due temi come la card in evidenza
dell'app. Senza foto, negli stati vuoti e nel formato minimo usa
`widget_maratona_plain.xml`, che segue il tema. Con ID valido il contenitore
apre il dettaglio. La freccia, la variante minima e lo stato vuoto aprono
Serie. In Uscita (4×2) riprende il primo design: due card affiancate
(`widget_upcoming_card_*`) con immagine, capsula arancione con l'indicazione
relativa, titolo e codice · data. Con una sola uscita la card occupa tutta
la larghezza; se l'altezza non basta per l'immagine restano i testi, con
l'indicazione relativa in riga. I layout dei widget non usano `View`
semplici, che RemoteViews rifiuta. Il tap apre `/series?tab=1`. I layout del selettore e i PNG
(`tool/generate_widget_previews.ps1`) sono separati dai dati reali.

### Colori e tema

I widget usano solo risorse `@color/widget_*`, mai colori scritti nei layout.
Da Android 12 `values-v31/colors.xml` e `values-night-v31/colors.xml` le
mappano sulla palette dinamica di sistema (Material You), come i widget Google:
fondo `system_accent2_50`/`_800` (lo stesso di Meteo e Gemini sul Pixel),
riquadri `system_accent2_100`/`_700`, testi `system_neutral1`/`neutral2`, accento
`system_accent1_600`/`_200`. Capsula, pulsante tondo e accento sopra le foto
usano `system_accent1_200` con testo `system_accent1_900` in entrambi i temi.
Sotto Android 12 restano `values/colors.xml` (palette chiara derivata da
`AppColors`) e `values-night/colors.xml` (`#1E1E2E`, `#9A9AB0`, `#FFA623`).
Il fondo e la sfumatura del widget con foto restano scuri in ogni caso.
La superficie non ha bordo. Il launcher risolve i colori a ogni cambio di tema
o di sfondo senza nuovo aggiornamento dei dati; lo verifica
`test/native_widget_metadata_test.dart`. Su Android 12+ i raggi seguono il
launcher tramite `values-v31/dimens.xml`. L'app Flutter resta solo scura con
`AppColors`. I PNG del selettore (`tool/generate_widget_previews.ps1`) restano
nella palette scura statica.

### Icona dell'app

Sfondo `#161622` e simbolo con gradiente `#FFC45C → #FFA623 → #E07600`.
`tool/recolor_app_icon.py` ricolora il foreground originale e rigenera
`assets/images/logo.webp`, foreground adattivi e icone legacy di tutte le
densità. `ic_notification` deriva dalla sola forma (alpha), quindi non cambia.

### Interazione effettiva

- Kotlin attuale collega i controlli all'apertura dell'app.
- Dart salva un URI `homeWidget://mark_watched?id=...&s=...&e=...` e registra
  `backgroundCallback`; il controllo nativo attuale non usa quell'URI.
- Il callback, se invocato dal plugin, valida ID numerici, usa container breve
  con `noProviderRetry`, ripristina auth, marca episodio e attende drain prima
  del dispose. Questo non prova che il launcher esponga già l'azione.
- Non dichiarare verificato il callback reale con DB singleton sulla base dei mock.

### Anteprime nel selettore

- Metadata: `res/xml/widget_maratona_info.xml`, `widget_prossimamente_info.xml`.
- Android 12+: `previewLayout`; fallback launcher: PNG `previewImage`.
- Layout/artwork con dati demo statici, senza preferenze o poster remoti.
- Generazione: `tool/generate_widget_previews.ps1`.
- Modifiche native richiedono ricompilazione/aggiornamento APK; hot reload non basta.
  Alcuni launcher mantengono anteprime in cache.
- Test metadata: `test/native_widget_metadata_test.dart`; non misura rendering launcher.

## Deep link TMDB

- Manifest registra `showtracker://auth` su MainActivity.
- `app_links` è ascoltato dall'onboarding; flusso e credenziali in
  [08](08-security-permissions.md).
- Non dedurre dal solo intent-filter un supporto generale a ogni link esterno.
- Provare browser→app realmente: i test router non coprono il ritorno del browser.

## Aggiornamento APK

Fonti: `lib/features/update/`, `lib/core/constants.dart`,
`android/app/src/main/kotlin/com/example/showtracker/MainActivity.kt`.

Unica distribuzione APK GitHub: [checklist release](github-release-checklist.md).

1. Tap `AppUpdateTile` in Profilo avvia il controllo; nessun controllo automatico.
2. `GithubReleaseService` legge `releases/latest` per `kGithubRepo`, senza token
   TMDB/RAWG; timeout e mapping errori in [04](04-services-api.md).
3. `AppVersion` confronta major/minor/patch, ignorando prefisso `v` e build suffix.
4. Scegliere primo asset dal nome `.apk`, mostrare conferma/dettagli release.
5. Controllare permesso installazione prima del download; se necessario aprire
   impostazioni e ricontrollare al resume.
6. `ota_update` scarica e passa all'installer. La chiusura del dialog download
   non certifica installazione conclusa con successo.

| MethodChannel `showtracker/install_permission` | Risultato |
| --- | --- |
| `canRequestPackageInstalls` | Su Android 8+ legge packageManager; versioni precedenti true |
| `openInstallSettings` | Apre `ACTION_MANAGE_UNKNOWN_APP_SOURCES` del package; false se non applicabile/non disponibile |

- `InstallPermission.isGranted` restituisce false quando manca il canale nativo; non presume un permesso concesso.
- `requestViaSettings` possiede un `AppLifecycleListener`, lo elimina in finally
  e attende il ritorno prima di ricontrollare.
- Gestire eventi e cancellazione download in `update_dialogs.dart`; non affidarsi
  al solo `PERMISSION_NOT_GRANTED_ERROR` del plugin per il controllo preventivo.
- Pubblicazione: stessa firma, versione e build number crescenti; nessun fallback
  firma debug. Procedura in [06](06-development-rules.md).

### Permessi, FileProvider e installer

L’app usa ota_update ufficiale 7.1.0. Il Manifest comune mantiene
REQUEST_INSTALL_PACKAGES; prima del download MainActivity/InstallPermission
verificano il consenso Android e lo ricontrollano al ritorno dalle impostazioni.
Non è prevista installazione silenziosa.

Il FileProvider sk.fourq.otaupdate.OtaUpdateFileProvider è non esportato, concede
accesso tramite URI e conserva l’autorità com.example.showtracker.ota_update_provider.
La risorsa android/app/src/main/res/xml/filepaths.xml espone soltanto la cartella
interna files/ota_update usata dal plugin, non l’intero storage applicativo.

INSTALL_PACKAGES, WRITE_EXTERNAL_STORAGE e READ_EXTERNAL_STORAGE sono esclusi
con tools:node=remove nel Manifest dell’app: l’installer normale non richiede
privilegi di sistema né storage esterno. Il merger può inferire READ dalla
dichiarazione WRITE del plugin; anche questo permesso viene quindi rimosso
esplicitamente, come verificato nel Manifest impacchettato.
Il controllo APK e la CI verificano permessi, provider, canali OTA e componenti;
la presenza di un evento INSTALLING non dimostra che Android abbia concluso
l’aggiornamento. Servono le [prove native](native-release-validation.md).

## Verifiche e limiti

- Automatizzate: `test/core/startup_coordinator_test.dart`,
  `test/core/notification_body_test.dart`, `test/widgets_manager_test.dart`,
  `test/native_widget_metadata_test.dart`, `test/features/update/`.
- Prove native manuali: ricezione con app chiusa, reboot/permessi, tap widget,
  anteprime launcher, browser/deep link, QR/IP LAN, impostazioni installer e APK firmato.
- Usare dispositivo di test o identità separata; non installare/disinstallare
  runner con applicationId dell'app personale.
- Checklist estesa e limiti copertura: [test/README.md](../test/README.md).

## Sincronizzazione QR in background

`SyncForegroundService.kt` espone il solo lavoro dataSync, avviato dalla scansione
mentre l'app è visibile. `SyncRuntime` collega il bridge allo stesso FlutterEngine
conservato da MainActivity: non avvia un secondo isolate/container/DB o coda AniList.
Non è WorkManager e non viene riavviato al boot (START_NOT_STICKY).
La notifica usa il canale sync_progress a importanza bassa e ID negativo -17841,
separato dagli ID positivi TMDB. Lo snapshot è quello del pannello Dart; scritture
serializzate e limitate a una al secondo, esito finale immediato. Il tap riapre il
pannello se il lavoro o un avviso sono ancora attivi. POST_NOTIFICATIONS/canale negati non bloccano il lavoro; Android può
mostrare solo il gestore attività, senza notifica nel drawer.
Il servizio possiede wake lock limitato e watchdog di dieci minuti, gestisce anche
onTimeout Android 15+, poi si ferma. I dati già commessi restano disponibili.
Home/cambio app/schermo spento sono supportati dal lifetime del servizio e motore;
non equivalgono a force-stop, morte processo o riavvio. In questi ultimi casi i
checkpoint vengono recuperati alla successiva apertura; non è promessa esecuzione
continua o ripartenza automatica. I retry da ripristino auth non avviano FGS dal
background: la continuazione protetta richiede scansione o retry manuale in app.
Build APK e test MethodChannel non provano il runtime su Android/OEM: verificare
schermo spento, recenti, force-stop, timeout, credenziali e permessi su device
isolato. Il server mittente continua ad avere TTL cinque minuti/dispose pagina.

L'avvio nativo risponde al bridge soltanto dopo la promozione effettiva a FGS.
Se il sistema rifiuta il servizio, l'import può proseguire in foreground con una
notifica ordinaria quando consentita. La sola lettura del checkpoint all'avvio
non ripubblica notifiche. Dopo un timeout la notifica finale può aggiornarsi senza
riavviare il servizio. `tool/verify_apk.py` controlla anche tipo, visibilità,
stopWithTask e permessi del servizio nel Manifest dell'APK effettivo.

La notifica sync ora usa soltanto il contatore generale, senza titoli o fasi
interne. Un avviso RAWG non letto invita ad aprire l'app; se le operazioni sono
finite il FGS si ferma comunque, mentre l'icona in app resta fino a «Ho capito».
Confermare l'avviso non richiede una nuova connessione al peer LAN.

Il contatore della notifica usa lo stesso insieme fisso del passaggio visualizzato:
la ripresa dei soli giochi non riusa il totale del trasferimento misto. Non vengono
pubblicati esiti finali intermedi tra sessione corrente e giochi arretrati.
