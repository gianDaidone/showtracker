# Audit del codice

Versione esaminata: 1.4.0+19 (`15f8a77`). Nessun file del codice è stato modificato
durante l'audit. Le correzioni successive sono segnate nei singoli punti.

## Stato al 31 dicembre 2026

Tutti i gruppi del [piano](#piano-di-correzione), da A a I, sono risolti. **Resta aperto:**

- **Caso B del punto 8:** negli anime lunghissimi, tipo One Piece, dopo l'ultimo episodio
  della stagione 1 l'app propone S1E62 invece della stagione 2. Va deciso a parte: cambia
  la numerazione di progressi già salvati.
- **Prove su un telefono vero:** TalkBack acceso, notifiche ad app chiusa, widget nei
  launcher, sync tra due telefoni. Elenco in
  [Cosa non ho potuto verificare](#cosa-non-ho-potuto-verificare).
- **Limiti noti** delle correzioni, scritti nelle note dei punti 1-5, 9 e 10.
- **Pulizia facoltativa** dei residui locali, nella tabella [Basso](#basso).

I paragrafi «Dove», «Scenario» e simili descrivono il codice com'era al momento
dell'audit; le note «Risolto» dicono cosa è cambiato e come è stato provato.

## Giudizio generale

L'app è in buono stato. Rete, credenziali, cifratura della sync, permessi Android
e regole di «Da Vedere» sono solidi e ben testati. Non ho trovato falle di
sicurezza aperte né crash riproducibili nell'uso normale.

I problemi veri stanno quasi tutti in due punti: la **numerazione degli anime**,
che può cambiare quando un servizio esterno risponde a metà, e i **dati che
invecchiano**, perché date di film e giochi non vengono mai aggiornate e le liste
non si ricalcolano quando si riapre l'app. Non serve nessuna riscrittura.

### Punto di partenza

| Controllo | Esito |
| --- | --- |
| `flutter analyze --no-pub` | Nessun problema |
| `flutter test --no-pub` | 529 test superati |

### Come leggere il report

- **Confermato (test)**: riprodotto con un test temporaneo, eseguito su una copia
  del progetto fuori dal repository con database in memoria e rete simulata.
- **Confermato (codice)**: dimostrato leggendo il flusso completo, non eseguito.
- **Da verificare**: plausibile, ma serve un telefono o una misura.

## Critico

### 1. Un errore momentaneo di AniList sposta gli episodi visti

> **Risolto il 2026-12-31 (gruppo A).** AniList segnala ora le richieste fallite
> separatamente dai titoli inesistenti (404). Se ne fallisce una, non viene salvato
> nulla e resta la copia esistente. Corretto anche un terzo percorso con lo stesso
> effetto: la ricerca per titolo delle stagioni che Yuna non conosce. Test in
> `incomplete_anime_refresh_test.dart`; provato su emulatore con un errore 500 forzato.
> Chi ha già una numerazione spostata la recupera al primo aggiornamento riuscito; gli
> episodi segnati nel frattempo sulla stagione sbagliata non vengono spostati.

- **Dove:** `lib/features/series/data/anilist_service.dart:82`,
  `lib/features/series/providers/series_providers.dart:106-110` e `176`.
- **Stato:** confermato (test).
- **Scenario:** un anime ha tre cour. Durante l'aggiornamento AniList risponde con
  un errore per uno solo. `fetchBatch` lo scarta e il risultato incompleto viene
  salvato come buono, sopra la copia corretta. Nel test, con errore sul primo cour:

  | | Cour 1 | Cour 2 | Cour 3 |
  | --- | --- | --- | --- |
  | Prima | AL1, 25 episodi | AL2, 12 | AL3, 12 |
  | Dopo | AL2, 12 | AL3, 12 | segnaposto, 25 |

- **Conseguenza:** gli episodi visti risultano associati alla stagione sbagliata,
  con conteggi errati, fino a 30 giorni o al prossimo aggiornamento manuale. Gli
  episodi segnati nel frattempo restano sulla stagione sbagliata anche dopo.
- **Correzione minima:** distinguere «richiesta fallita» da «titolo inesistente».
  Se una richiesta fallisce, non salvare e usare la copia esistente. Va conservato
  il caso di un media realmente inesistente, già coperto da un test.
- **Rischio:** basso. **Impegno:** piccolo.

### 2. Lo stesso accade se Yuna non risponde

> **Risolto il 2026-12-31 (gruppo A).** Se Yuna non dà risultati si usano gli ID
> salvati, anche scaduti; la ricerca per titolo parte solo se non ne esistono. Test
> nello stesso file; provato su emulatore con Yuna resa irraggiungibile.
> Resta un limite: se l'anime viene aggiunto proprio mentre Yuna è giù, non ci sono ID
> salvati e la numerazione iniziale può venire da un solo cour trovato per titolo.

- **Dove:** `lib/features/series/providers/series_providers.dart:154-169`,
  `lib/features/series/data/yuna_service.dart:18-25`.
- **Stato:** confermato (test).
- **Scenario:** la mappatura Yuna salvata ha più di 7 giorni e il servizio è giù.
  Il codice ripiega sulla ricerca per titolo, che trova un solo cour, e sostituisce
  la copia buona. Nel test tre cour da 12 episodi sono diventati due, da 12 e 24.
- **Conseguenza:** come il problema 1.
- **Correzione minima:** se Yuna fallisce, usare gli ID già salvati anche se
  scaduti; cercare per titolo solo quando non ne esistono.
- **Rischio:** basso. **Impegno:** piccolo.

## Alto

### 3. La sync può non ripristinare i progressi anime e bloccare i nuovi QR

> **Risolto il 2026-12-31 (gruppo E).** I cour abbinabili con certezza vengono ripristinati
> subito; nel job resta solo il resto. Due cour con lo stesso ID AniList si distinguono dal
> numero, se i due telefoni li dividono negli stessi numeri; altrimenti restano in sospeso,
> mentre prima potevano finire sugli episodi sbagliati. Il nuovo QR si genera sempre e
> avvisa se mancano progressi. Test in `sync_controller_test.dart` e
> `sync_screen_privacy_test.dart`; lo scenario B è stato provato su emulatore inquadrando un
> QR sintetico, lo scenario A solo nei test. Limite: un cour senza ID AniList sul mittente
> resta in sospeso, e «Riprova» non può risolverlo.

- **Dove:** `lib/features/sync/providers/sync_controller.dart:530-593`,
  `lib/features/sync/services/sync_service.dart:46-64`.
- **Stato:** confermato (test).
- **Scenario A:** un anime in cui lo stesso titolo AniList copre due stagioni TMDB.
  Anche con dati identici sui due telefoni, gli episodi ripristinati sono 0.
- **Scenario B:** un solo cour ancora segnaposto. Nel test non è stato ripristinato
  nessuno dei 13 episodi, benché 12 fossero abbinabili con certezza.
- **Conseguenza:** «Riprova» fallisce sempre e il telefono rifiuta di generare un
  nuovo QR («Completa il recupero dei progressi anime…»). I dati ricevuti restano
  salvati, quindi non sono persi, ma l'utente non può usarli.
- **Correzione minima:** ripristinare i cour abbinabili, distinguere quelli con lo
  stesso ID tramite il numero del cour e tenere in sospeso solo il resto. Non
  bloccare l'intera esportazione per una sola serie.
- **Rischio:** medio, perché tocca i progressi. **Impegno:** medio.
- **Nota:** `docs/10-p2p-sync.md` descrive in parte il limite; va aggiornato insieme.

### 4. Le date di film e giochi non vengono mai aggiornate

> **Risolto il 2026-12-31 (gruppo B).** Quando arriva il dettaglio online di un titolo in
> libreria, data, titolo e copertina salvati vengono allineati; stato, voto, note e
> `updatedAt` non cambiano. Una data ritirata viene tolta, un titolo o una copertina
> mancanti no. Test in `movies_providers_test.dart` e `games_providers_test.dart`;
> provato su emulatore con un film e un gioco salvati apposta con la data sbagliata.
> Resta un limite: la data si corregge solo aprendo il dettaglio o premendo «aggiorna»;
> nessun controllo periodico aggiorna i titoli mai riaperti.

- **Dove:** `lib/features/movies/providers/movies_providers.dart:57`,
  `lib/features/games/providers/games_providers.dart:119`; i pulsanti in
  `movie_detail_screen.dart:132` e `game_detail_screen.dart:916` ricaricano solo la
  pagina.
- **Stato:** confermato (test per i film, codice per i giochi).
- **Scenario:** un film aggiunto con uscita 1/12/2026 viene rinviato al 1/6/2027.
  Anche dopo aver aperto il dettaglio e premuto «aggiorna», in libreria resta la
  vecchia data.
- **Conseguenza:** il titolo rinviato compare tra quelli da vedere o giocare prima
  dell'uscita. Un gioco senza data resta per sempre «Data da annunciare». L'unico
  rimedio è rimuoverlo e riaggiungerlo, perdendo stato e voto.
- **Correzione minima:** quando arriva il dettaglio online di un titolo in libreria,
  aggiornare data, titolo e copertina, senza toccare stato, voto, note e `updatedAt`.
- **Rischio:** basso. **Impegno:** piccolo.

### 5. Riaprendo l'app dopo ore, liste e notifiche restano vecchie

> **Risolto il 2026-12-31 (gruppo C).** Al ritorno in primo piano le liste per data di
> serie, film e giochi e i widget si ricalcolano dai dati locali; la manutenzione di rete
> riparte solo dopo 6 ore, richiedendo di nuovo i dettagli che le card tenevano in
> memoria. Test in `startup_coordinator_test.dart`, `upcoming_episode_sync_test.dart` e
> `library_timelines_test.dart`; provato su emulatore spostando l'orologio di 4 giorni
> senza rete e di 7 ore con la rete. Restano due limiti: se si riapre l'app senza rete, la
> manutenzione conta come fatta e riprova dopo altre 6 ore o al riavvio; finché l'app
> resta aperta a schermo le liste non si aggiornano da sole.

- **Dove:** `lib/core/services/startup_coordinator.dart:71-88`,
  `lib/features/series/providers/series_providers.dart:1220`.
- **Stato:** confermato (codice). La frequenza reale dipende da quanto Android tiene
  viva l'app.
- **Scenario:** l'app resta in memoria per un giorno e viene riaperta. La
  manutenzione parte una sola volta per processo e nessun codice reagisce al ritorno
  in primo piano, salvo la schermata sync e il permesso di installazione.
- **Conseguenza:** un episodio uscito nel frattempo può non comparire in «Da Vedere»
  e nel widget. Gli episodi successivi possono restare senza notifica. «In Uscita»
  delle serie si aggiorna solo cambiando scheda.
- **Correzione minima:** al ritorno in primo piano ricalcolare le liste; ripetere la
  manutenzione di rete solo se sono passate alcune ore.
- **Rischio:** basso, se limitato nel tempo. **Impegno:** piccolo.

### 6. Arrivano notifiche per serie abbandonate o completate

> **Risolto il 2026-12-31 (gruppo C).** Lo stato viene riletto dal database prima e dopo
> ogni pianificazione; se la serie non è attiva o non esiste più la notifica viene
> cancellata. Lo stesso se il prossimo episodio non è più annunciato, ma non quando i dati
> mancano o sono scaduti. Uno stato ricevuto via sync la cancella subito dopo
> l'importazione, anche senza rete. Test in `upcoming_episode_sync_test.dart` e
> `sync_controller_test.dart`; provato su emulatore con un anime aggiunto, abbandonato,
> riaperto, messo in pausa e rimosso. La parte sync è coperta solo dai test.

- **Dove:** `lib/features/series/providers/series_providers.dart:991-1017` e
  `1118-1121`, `show_detail_screen.dart:75` e `105`.
- **Stato:** confermato (test) per serie abbandonata durante la manutenzione e per
  dettaglio aperto. Confermato (codice) per gli altri casi.
- **Scenario:** si abbandona una serie mentre l'avvio sta ancora aggiornando, oppure
  si riapre il suo dettaglio. La notifica viene programmata di nuovo.
- **Altri casi:** se il prossimo episodio non è più noto, la vecchia notifica non
  viene cancellata; uno stato «abbandonata» ricevuto via sync non la cancella.
- **Correzione minima:** prima di programmare, rileggere lo stato dal database e
  cancellare la notifica se la serie non è attiva o non esiste più.
- **Rischio:** basso. **Impegno:** piccolo.

> **Aggiunta del 2026-12-31, fuori dai punti originali.** Se AniList non rispondeva,
> la manutenzione e l'apertura del dettaglio azzeravano anche il prossimo episodio
> salvato di un anime: quello in uscita oggi spariva da «In Uscita» fino al successivo
> aggiornamento riuscito. Ora il dato si azzera solo quando l'assenza è confermata, con
> lo stesso criterio della notifica. Test in `upcoming_episode_sync_test.dart`; provato
> su emulatore con AniList irraggiungibile, dalla lista e dal dettaglio.

### 7. Le stagioni sparite da TMDB restano nei conteggi

> **Risolto il 2026-12-31 (gruppo D).** L'allineamento dei metadati toglie, nella stessa
> transazione, i conteggi delle stagioni non più presenti. Non lo fa con elenco vuoto,
> copia locale o copia AniList scaduta; gli episodi visti non vengono mai cancellati. Test
> in `upcoming_episode_sync_test.dart`. Su emulatore è stato verificato solo che la
> libreria esistente resti invariata: una stagione sparita non è stata riprodotta.

- **Dove:** `lib/core/database/daos/shows_dao.dart:182-203`,
  `series_providers.dart:918-935`.
- **Stato:** confermato (test).
- **Scenario:** TMDB unisce o elimina una stagione, oppure cambia il numero di cour.
  La riga vecchia non viene mai tolta.
- **Conseguenza:** una serie vista tutta viene ancora contata: il titolo dice «Da
  Vedere (1)» ma non appare nessuna card.
- **Correzione minima:** nella stessa transazione, eliminare i conteggi delle
  stagioni non più presenti, solo con dati completi e mai da copie parziali offline.
- **Rischio:** medio-basso; va fatta **dopo** i problemi 1 e 2, altrimenti un dato
  incompleto cancellerebbe righe valide. **Impegno:** piccolo.

### 8. Episodi futuri indicati come usciti negli anime divisi in più stagioni

> **Caso A risolto il 2026-12-31 (gruppo D); caso B ancora aperto.** Il prossimo episodio
> va solo alla parte che lo contiene, con il numero relativo; le parti precedenti
> risultano concluse, le successive non uscite. Se TMDB elenca meno episodi di AniList il
> dato resta sull'ultima parte. Test in `anime_data_merger_test.dart` e
> `upcoming_episode_sync_test.dart`. Su emulatore sono stati provati con rete reale un
> anime non diviso e uno in più cour, non il caso A: nessuno dei titoli in onda provati è
> diviso così. Le copie già salvate si correggono al primo aggiornamento riuscito.

- **Dove:** `lib/features/series/data/anime_data_merger.dart:83-165`,
  `watch_next_rules.dart:84`.
- **Stato:** confermato (test).
- **Caso A, anime diviso:** 24 episodi AniList su due stagioni TMDB da 12, prossimo
  episodio 18. Entrambe le parti ricevono «prossimo = 18», quindi S2E7, cioè
  l'episodio 19 ancora futuro, risulta già uscito.
- **Caso B, anime lunghissimo** (tipo One Piece, totale sconosciuto): dopo S1E61 l'app
  propone S1E62 invece della stagione 2, e l'uscita appare come S01E1150.
- **Correzione minima:** per A, sottrarre gli episodi già assegnati e impostare il
  prossimo episodio solo sulla parte giusta: rischio medio-basso, impegno piccolo.
  Per B serve una decisione a parte: cambia la numerazione di progressi già salvati,
  quindi rischio alto e impegno medio.

## Medio

### 9. Riscansionare lo stesso QR non ripristina ciò che è stato rimosso

> **Risolto il 2026-12-31 (gruppo E).** Un contenuto già noto viene reimportato nella stessa
> sessione: i titoli rimossi tornano, gli altri non vengono richiesti di nuovo e le
> modifiche locali più recenti restano. Test in `sync_controller_test.dart`; provato su
> emulatore rimuovendo un film e riscansionando il QR. Limite: se un anime è ancora in
> libreria, gli episodi tolti a mano dopo il ripristino non vengono riapplicati.

- **Dove:** `sync_controller.dart:182-197`. **Stato:** confermato (test).
- **Scenario:** si rimuove per errore un film ricevuto e si riscansiona lo stesso
  contenuto. Il film non torna, ma la sync dichiara tutto completato.
- **Correzione minima:** se il contenuto è già noto, reimportarlo senza duplicare
  sessioni o richieste (comportamento già protetto da un test).
- **Rischio:** medio. **Impegno:** medio.

### 10. Pulsante «aggiorna» di film e giochi

> **Risolto il 2026-12-31 (gruppo B).** Il pulsante, ora condiviso tra film e giochi,
> attende la risposta; se fallisce mostra l'errore e la pagina resta com'era, compresi
> galleria e trailer dei giochi. Test in `media_refresh_test.dart`; provato su emulatore
> con rete normale, in modalità aereo e, per i giochi, con rete lenta. Senza rete
> l'errore può richiedere fino a 20 secondi, il limite di tempo delle richieste.

- **Dove:** `movie_detail_screen.dart:126-155`, `game_detail_screen.dart:909-935`.
- **Stato:** confermato (test offline sui film; codice per il resto).
- **Scenario:** il pulsante non aspetta la risposta. Con rete lenta mostra
  «Completato» prima di averla. Senza rete, la pagina già caricata viene sostituita
  dalla schermata d'errore.
- **Correzione minima:** attendere il risultato e, se fallisce, tenere i dati già
  visibili mostrando l'errore sul pulsante.
- **Rischio:** basso. **Impegno:** piccolo.

### 11. Episodi anime riscaricati quasi sempre vicino all'uscita

> **Risolto il 2026-12-31 (gruppo F).** Gli episodi di un cour in onda valgono fino alla
> prossima uscita se salvati dopo il calendario del cour. Quelli precedenti sono scaduti:
> prima, a uscita avvenuta, restavano validi per giorni. Test in
> `upcoming_episode_sync_test.dart`.

- **Dove:** `normalized_anime_season.dart:114-126`, `series_providers.dart:593-600`.
- **Stato:** confermato (test).
- **Scenario:** la durata della cache è «tempo mancante all'episodio», ma viene
  confrontata con l'età del dato. Dati salvati 3 ore fa, con uscita tra 2 ore,
  risultano già scaduti.
- **Conseguenza:** richieste ripetute e card più lente proprio quando si apre l'app
  per il nuovo episodio.
- **Correzione minima:** salvare o ricostruire una scadenza assoluta.
- **Rischio:** basso. **Impegno:** piccolo.

### 12. Un errore nelle notifiche può impedire l'avvio

> **Risolto il 2026-12-31 (gruppo C).** Un errore del fuso orario porta a UTC e uno del
> plugin viene registrato nel log: in entrambi i casi l'app si avvia. Test in
> `notification_init_test.dart`. Su emulatore è stato provato solo l'avvio normale: il
> guasto non è stato riprodotto su un dispositivo.

- **Dove:** `lib/main.dart:36`, `lib/core/services/notification_service.dart:84-97`.
- **Stato:** confermato (codice) che l'errore non è gestito; **da verificare** se
  capiti davvero su un telefono.
- **Scenario:** la lettura del fuso orario o l'inizializzazione del plugin fallisce.
  `runApp` non viene mai chiamato e lo schermo resta vuoto.
- **Correzione minima:** gestire l'errore, usare UTC e avviare comunque l'app.
- **Rischio:** basso. **Impegno:** minimo.

### 13. Una migrazione del database interrotta non si riprende

> **Risolto il 2026-12-31 (gruppo H).** `onUpgrade` è in un'unica transazione, che
> comprende anche `PRAGMA user_version`: Drift lo scrive solo dopo il commit e
> un'interruzione in mezzo avrebbe ripetuto la migrazione. Il passaggio 11 non ignora più
> qualsiasi errore: controlla se la colonna esiste. I test interrompono ogni istruzione
> dagli schemi 8-14, con errore e con processo chiuso, foreign key accese e spente.
>
> **Chi era esposto:** ogni release con tag (da v1.0.1, schema 13) parte da schema 13 o
> successivo, e quei passaggi si potevano già ripetere. La correzione protegge quindi le
> installazioni precedenti alle release e le migrazioni future.
>
> **Schemi 1-3 lasciati come sono:** nessun tag o release li contiene e la storia Git
> inizia dallo schema 8, quindi non esiste un DDL con cui provarli.

- **Dove:** `lib/core/database/app_database.dart:65-165`.
- **Stato:** confermato (test) l'effetto; probabilità bassa.
- **Scenario:** Drift salva la versione solo a migrazione finita. Se il processo muore
  dopo aver aggiunto una colonna, all'apertura seguente si ha `duplicate column name`
  e il database non si apre più. Riguarda chi aggiorna da schema 12 o precedente; il
  passaggio 14→15 crea solo tabelle e non ha questo difetto.
- **Altro difetto (codice):** dagli schemi 1-3 la tabella `cachedEpisodes` nasce già
  completa e poi si tenta di aggiungerle due colonne. I test coprono solo 12, 13 e 14.
- **Correzione minima:** eseguire le migrazioni in una transazione. Correggere gli
  schemi 1-3 solo se esistono ancora installazioni così vecchie.
- **Rischio:** medio-basso. **Impegno:** piccolo.

### 14. Alcuni errori non vengono comunicati

> **Risolto il 2026-12-31 (gruppo G).** Voto, abbandono, ritorno al backlog ed episodi
> non salvati mostrano lo stesso tipo di avviso di film e serie. Il foglio del voto non
> usa più la card dopo la chiusura. Libreria e ricerca giochi non mostrano più testi
> tecnici. Test in `games_errors_test.dart` e `season_virtualization_test.dart`.

- **Dove e scenario** (confermato, codice):
  - `games_screen.dart:480-528`: se il salvataggio di voto, abbandono o ritorno al
    backlog fallisce, non appare nulla. Dopo la chiusura del foglio, `setState` è
    chiamato senza controllare che la card esista ancora.
  - `season_section.dart:240-253`: segnare o togliere un episodio non gestisce errori.
  - `games_screen.dart:259, 320, 384` e `search_games_screen.dart:148`: viene
    mostrato il testo tecnico dell'errore, contro `docs/07`.
- **Correzione minima:** usare gli stessi avvisi già presenti per serie e film.
- **Rischio:** basso. **Impegno:** piccolo.

### 15. Pulsanti difficili da usare con TalkBack

> **Risolto il 2026-12-31 (gruppo G).** Etichette e ruolo su aggiorna, chiudi, schermate,
> trailer e controlli del video; area di tocco di almeno 48 dp con lo stesso aspetto. Test
> in `touch_targets_test.dart`. La lettura con TalkBack acceso resta da provare.

- **Dove:** `animated_refresh_button.dart:91`, `game_detail_screen.dart:331, 453, 573,
  771, 857`, `episode_detail_sheet.dart:416`.
- **Stato:** confermato (codice); resa di TalkBack da verificare.
- **Scenario:** aggiorna, chiudi, schermate, trailer e riproduci non hanno etichetta.
  Diversi pulsanti misurano circa 36 dp, sotto il minimo di 48 dp di `docs/12`.
- **Correzione minima:** aggiungere etichette e allargare solo l'area di tocco, senza
  cambiare l'aspetto.
- **Rischio:** basso. **Impegno:** piccolo.

## Basso

| Problema | Dove | Correzione minima |
| --- | --- | --- |
| **Risolto (gruppo F).** A ogni avvio a freddo due richieste per ogni serie attiva, anche se appena aggiornata; la locandina della notifica viene sempre riscaricata | `series_providers.dart:991`, `notification_service.dart:212` | Saltare le serie aggiornate da poco e riusare la locandina se l'indirizzo non cambia |
| **Risolto (gruppo I).** Gli episodi delle stagioni successive a quella fallita si vedono, senza numero assoluto né titolo di riserva, ma non si salvano; un 404 non conta come errore. Test in `incomplete_anime_refresh_test.dart`. Problema: se una stagione TMDB fallisce, numerazione assoluta e titoli di riserva delle successive possono essere errati | `tmdb_service.dart:183-303` | Non salvare l'elenco se una stagione è fallita |
| **Risolto (gruppo I).** Serie e conteggi in una transazione, stato e voto in una sola scrittura. Test in `upcoming_episode_sync_test.dart` e `games_providers_test.dart`. Problema: aggiunta di una serie e dei suoi conteggi non atomica; stato e voto dei giochi salvati in due passaggi | `series_providers.dart:820`, fine di `games_providers.dart` | Una transazione |
| **Misurato, lasciato com'è (gruppo I).** Sul PC, 12 card con serie da 1200, 500 e 60 episodi: 5,8 ms contro 2,1 ms con un conteggio SQL; per una sola serie da 60 il conteggio è più lento (0,36 contro 0,15 ms). Problema: conteggio dei visti ottenuto caricando tutte le righe | `series_providers.dart:1165-1173` | Solo se una misura lo giustifica |
| **Risolto (gruppo I).** Compare il caricamento e un secondo tocco non avvia un'altra esportazione. Test in `sync_screen_privacy_test.dart`. Problema: «Genera QR» senza indicatore durante un nuovo tentativo | `sync_screen.dart:102, 211` | Mostrare il caricamento |
| **Risolto (gruppo I).** Rimosso tutto; i test che usavano i due metodi conservano le altre verifiche. Era codice mai usato: `SearchShowsScreen` e `SearchMoviesScreen` (727 righe), `AppHttpClient`, `isNearExpiry`, `clearCacheForShow` (gli ultimi due solo nei test) | `lib/features/*/presentation/search_*_screen.dart`, `lib/core/` | Rimuovere in un intervento separato; `docs/12` rimanda già le due schermate |
| **Non toccato: decide l'utente.** Le tre cartelle in `lib/` sono vuote; in `third_party/ota_update` restano solo file temporanei di Gradle, ignorati da Git. Si possono cancellare a mano senza effetti sull'app. Problema: cartelle vuote e residui locali non tracciati | `lib/models`, `lib/services`, `lib/shared`, `third_party/ota_update` | Pulizia locale, facoltativa |
| **Risolto (gruppo I).** Versione allineata a `1.4.0+19`, libri tolti dalla descrizione. Problema: `docs/01` indicava `1.2.0+8`; `pubspec.yaml` parlava ancora di libri | `docs/01-architecture.md:12`, `pubspec.yaml:2` | Correggere il testo |

### File grandi e duplicazioni

`series_providers.dart` (1359 righe), `games_screen.dart` (1164) e
`game_detail_screen.dart` (1121) sono lunghi ma ordinati in blocchi. La lunghezza da
sola non causa difetti e **non conviene un intervento dedicato**. Quando si lavora sul
dettaglio gioco, conviene spostare in file propri lettore trailer e visore immagini.
I pulsanti aggiorna, aggiungi e rimuovi sono quasi uguali tra film e giochi: il punto
10 è l'occasione giusta per condividere solo il primo.

## Test mancanti sui percorsi critici

Ogni correzione dovrebbe portare con sé il proprio test: errore AniList o Yuna con
copia valida (1, 2), ripristino parziale dei cour (3), data rinviata (4), ritorno in
primo piano (5), stato cambiato prima della notifica (6), stagione sparita (7), anime
diviso (8), QR ripetuto dopo una rimozione (9), errore delle notifiche all'avvio (12)
e migrazione interrotta (13).

## Scelte insolite ma corrette, da non toccare

- AniList passa solo dalla sua coda e i provider non riprovano da soli.
- Le cache scadute vengono conservate: sono l'unica copia disponibile offline.
- Le uscite TMDB usano le 09:00 e gli allarmi non sono esatti.
- Nella sync vince lo stato più recente, gli episodi si sommano e le rimozioni non si
  propagano. Un voto remoto più recente vince anche se vuoto.
- Il piccolo QR diretto non è cifrato; la sync via rete locale sì.
- Il traffico HTTP è permesso a livello Android solo per la rete locale; il codice
  accetta soltanto indirizzi privati e i servizi noti restano obbligati a HTTPS.
- La pausa tra una serie e l'altra all'avvio evita di sovraccaricare i servizi.
- Il controllo degli aggiornamenti parte solo toccando il pulsante.
- Il comando «segna visto» del widget esiste in Dart ma non è collegato: è documentato.
- `cupertino_icons` non è importato, ma `pubspec.yaml` ne spiega il motivo. Non ho
  trovato altre dipendenze inutili.

## Aree fatte bene

- **Rete e credenziali:** solo HTTPS, limiti di tempo e dimensione, chiavi inviate solo
  agli host previsti e tolte dagli errori, accesso TMDB protetto da risposte tardive.
- **Sync:** cifratura autenticata, validazione prima dell'importazione, salvataggio
  atomico e ripresa dopo un'interruzione.
- **Database:** letture raggruppate per le liste e vincoli già usati come indici. Non
  propongo nuovi indici.
- **Interfaccia:** liste caricate a richiesta e immagini ridotte alla dimensione utile.
- **Android:** permessi minimi, componenti protetti, nostra patch delle notifiche con
  ritorno al formato standard in caso di errore.

Un sospetto smentito: la rilettura dello stato durante la sync non rallenta in modo
anomalo. Sul PC, 100, 200 e 400 film hanno richiesto 0,57, 0,98 e 2,43 secondi, circa
5-6 ms per film.

## Stato dei due audit precedenti

I punti corretti che ho ricontrollato risultano ancora a posto. Restano aperti, per
scelta documentata: righe ripetute nella query delle serie seguite, assenza di pulizia
automatica di cache e immagini, pulsante del widget non collegato e impronta dell'APK
non controllata dall'app. Per quest'ultima Android verifica comunque la firma. Restano
da fare anche le prove su telefono elencate in quei documenti.

## Cosa non ho potuto verificare

- Consegna delle notifiche ad app chiusa, dopo riavvio o con risparmio energetico.
- Widget nei diversi launcher e ridimensionamento reale.
- Sync tra due telefoni, con schermo spento o rete interrotta, e limiti di tempo di
  Android per il servizio in primo piano.
- Accesso TMDB dal browser e aggiornamento completo dell'app.
- TalkBack, fluidità e tempo di avvio. Per misurarli: build *profile* su un telefono
  di prova, dieci avvii a freddo e registrazione dei frame in DevTools scorrendo una
  libreria grande.
- Quanti titoli reali ricadono nei punti 3 e 8: non ho letto i dati personali né
  interrogato i servizi esterni.

Non ho riletto riga per riga le schermate Debug e Privacy, i layout XML dei widget e i
comandi in `tool/`.

## Piano di correzione

Ogni gruppo può essere approvato da solo. L'unico ordine obbligato è A prima di D.

| Gruppo | Contenuto | Punti | Rischio | Impegno |
| --- | --- | --- | --- | --- |
| A — **risolto** | Non salvare numerazioni anime incomplete | 1, 2 | Basso | Piccolo |
| B — **risolto** | Aggiornare date di film e giochi, pulsante «aggiorna» affidabile | 4, 10 | Basso | Piccolo |
| C — **risolto** | Aggiornare al ritorno nell'app, notifiche solo per serie attive, avvio protetto | 5, 6, 12 | Basso | Piccolo-medio |
| D — **risolto** | Stagioni sparite e anime divisi in due (solo caso A del punto 8) | 7, 8 | Medio-basso | Piccolo-medio |
| E — **risolto** | Ripristino dei progressi anime e QR ripetuto | 3, 9 | Medio | Medio |
| F — **risolto** | Cache degli episodi e richieste all'avvio | 11, primo punto basso | Basso | Piccolo |
| G — **risolto** | Messaggi d'errore e accessibilità | 14, 15 | Basso | Piccolo |
| H — **risolto** | Migrazioni in transazione | 13 | Medio-basso | Piccolo |
| I — **risolto** | Scritture atomiche, codice morto e documentazione | Resto della tabella bassa | Basso | Piccolo |

La numerazione degli anime lunghissimi (caso B del punto 8) resta fuori dal piano: va
decisa a parte, perché modifica progressi già salvati.
