# Dati e persistenza locale

## Proprietà del database

- Schema **v15**: `lib/core/database/app_database.dart`.
- Produzione: singleton `AppDatabase.instance`, aperto con
  `driftDatabase(name: 'showtracker')`.
- Provider DAO: `lib/core/database/database_provider.dart`.
- Test: `AppDatabase.forTesting(NativeDatabase.memory())`; mai DB personale.
- Non esiste cifratura SQLite configurata nel codice applicativo. Le credenziali
  usano storage separato: [08](08-security-permissions.md).

## Schema e identificativi

Definizioni autorevoli: `lib/core/database/tables/`.

| Tabella / classe Dart generata | Chiavi | Dati e responsabilità |
| --- | --- | --- |
| `TrackedShows` / `TrackedShow` | PK `id`, UNIQUE `tmdbId` | Identità, stato, rating/note, totali, anime flag, date, puntatore prossimo episodio |
| `TrackedEpisodes` / `TrackedEpisode` | PK `id`, UNIQUE `(showId, seasonNumber, episodeNumber)` | Visto e timestamp; `showId` riferisce l'ID locale serie |
| `TrackedSeasons` / `TrackedSeason` | PK `id`, UNIQUE `(showId, seasonNumber)` | Conteggio persistito per stagione/cour; FK verso serie |
| `TrackedMovies` / `TrackedMovy` | PK `id`, UNIQUE `tmdbId` | Titolo, descrizione, poster, stato, rating/note, uscita e timestamp |
| `TrackedGames` / `TrackedGame` | PK `id`, UNIQUE `rawgId` | Titolo, cover, stato, rating/note, uscita, playtime, piattaforme e voto API |
| `CachedEpisodes` / `CachedEpisode` | PK `id`, UNIQUE `(tmdbShowId, seasonNumber, episodeNumber)` | Metadati episodio, numero assoluto, date/orario e `cachedAt` |
| `YunaCache` / `YunaCacheData` | PK `tmdbId` | Lista ID AniList JSON e `cachedAt` |
| `AnimeSeasonCache` / `AnimeSeasonCacheData` | PK `id`, UNIQUE `(tmdbShowId, seasonNumber)` | Cour normalizzato JSON, conteggi, stato, AniList ID, `cachedAt`, `validUntil` |

- Non confondere `showId` locale con `tmdbShowId` esterno.
- Per anime, `seasonNumber` nei progressi/cache normalizzati è il numero sintetico
  del cour. `tmdbSeasonNumber` nel modello normalizzato è una coordinata diversa.
- Non assumere cancellazione SQL a cascata: le FK dichiarate non la configurano.
  Usare il DAO serie che elimina i figli; vedere i test con/senza foreign key.
- `TrackedMovy` è il nome effettivo generato da Drift, non un refuso da correggere a mano.

## Modelli e serializzazione

| Tipo | Implementazione |
| --- | --- |
| DTO TMDB / AniList / RAWG | Classi Dart e factory manuali in `features/*/data/models/` |
| Cour normalizzato | `NormalizedAnimeSeason.toJson/fromJson` |
| Stato media | `textEnum<MediaStatus>()`, valori enum persistiti come testo |
| Piattaforme gioco | JSON `List<String>` in colonna testo |
| Mapping Yuna | Lista interi JSON |
| Payload sync | `lib/features/sync/domain/models/sync_payload.dart`, chiavi compatte |
| Record DB / companion | Generati da Drift in `*.drift.dart` |

Non introdurre assunzioni su Freezed o json_serializable: non sono usati.
I payload API non coincidono con i record DB né con il formato sync.

## DAO, query e scritture

- `ShowsDao`, `MoviesDao`, `GamesDao`: librerie e mutazioni personali.
- `CacheDao`: metadati episodio, letture fresh/stale e summary compatti.
- `AnimeCacheDao`: mapping Yuna e cour fresh/stale.
- Notifier restituiscono `watch*`; le scritture devono pubblicarsi tramite DB.
- Per progressi episodio e timestamp parent, mantenere la transazione condivisa.
- Mantenere chiavi naturali come target di `DoUpdate`. Un upsert sul solo `id`
  autoincrementale non risolve conflitti su `(tmdbShowId, seasonNumber)`.
- Usare batch dentro transazioni per scritture multiple; un dispatch batch non
  equivale a una sola scrittura SQL.
- `replaceSeasonEpisodes`: download completo riuscito, sostituzione atomica delle
  coordinate obsolete. `saveSeasonEpisodes`: scritture parziali senza pruning.
- `insertSeasons(prune: true)`: toglie i conteggi delle stagioni assenti; solo con dati
  completi e aggiornati, mai da snapshot o copie scadute. Non tocca `TrackedEpisodes`.
- Non eliminare dati stale dopo fetch fallito.
- `allSeasonEpisodeCountsProvider` condivide i conteggi; le family per serie sono
  proiezioni. Evitare una query per card.
- La visibilità legge cour e summary in bulk; distinguere target assente, stagione
  senza righe e target presente senza data.

## Cache e refresh

| Contenuto | Policy effettiva |
| --- | --- |
| Mapping Yuna | 7 giorni, `AnimeCacheDao.getYunaIds`; `getStaleYunaIds` lo legge anche scaduto |
| Episodi serie conclusa/cancellata | 30 giorni |
| Episodi stagione corrente regolare | 1 giorno |
| Episodi stagioni precedenti regolari | 7 giorni |
| Cour `RELEASING` | Fino al prossimo airing; 6 ore se assente o già trascorso |
| Cour `HIATUS` | 14 giorni |
| Cour `NOT_YET_RELEASED` | 7 giorni |
| Altri stati cour | 30 giorni |
| Episodi di un cour `RELEASING` | Se salvati dopo il cour, fino al prossimo airing; se precedenti, scaduti. 6 ore se l'airing è assente o trascorso |
| Episodi degli altri cour | Come il cour |
| Discovery | Retention in memoria 30 minuti, non tabella Drift dedicata |

Fonti TTL: `_seasonCacheTtl` e `_courEpisodesTtl` in `series_providers.dart`,
`NormalizedAnimeSeason.cacheTtl`. Quest'ultima è il tempo che manca all'uscita: non
confrontarla con l'età di un dato già salvato. Il commento a `CacheDao.ttlDays` nella tabella
episodi è obsoleto: quel campo non definisce la policy attuale.

- `getFreshAnimeSeasons` richiede che l'insieme letto sia fresco; il fallback
  `getStaleAnimeSeasons` resta disponibile anche dopo la scadenza.
- Refresh manuale: `expireAnimeCacheForShow` scade cour e mapping Yuna;
  `expireCacheForShow` scade episodi. Non sostituire con cancellazione.
- Aggiunta di una serie e suoi conteggi (`insertShowWithSeasons`), stato e voto di un
  gioco (`updateStatusAndRating`) sono scritture uniche: non separarle.
- `show_refresh.json` nel supporto app (`ShowRefreshLog`) registra l'ultimo aggiornamento
  completo di ogni serie attiva per la scansione d'avvio ([11](11-android-integrations.md)).
  Non è un dato personale né autorevole: se manca le serie vengono solo richieste di nuovo.
- Cache delle immagini e file dei widget hanno un ciclo diverso da Drift;
  non è implementato un pruning globale applicativo.

## Timestamp e denormalizzazioni

- `nextEpisode{Number,Season,Name,AirDate}` alimenta calendario/widget offline.
  Non azzerarlo usando uno snapshot parziale.
- `updatedAt` di serie/episodi/film/giochi serve alla sync; può essere null per
  compatibilità. La sync usa il fallback ad `addedAt` sui media.
- Hydration film/giochi aggiorna soltanto metadati e preserva timestamp/personale.
- `movieDetailProvider` e `gameDetailProvider` allineano il record in libreria con
  `MoviesDao.updateMetadata` / `GamesDao.updateMetadata`: solo titolo, copertina e data,
  mai `updatedAt` né dati personali, nessuna scrittura se nulla cambia. Una data assente
  online azzera quella salvata; titolo e copertina assenti no. I segnaposto
  `Sconosciuto` restano all'hydration, che ne compila tutti i campi.
- Il formato wire sync usa secondi Unix: non trasferire millisecondi senza una
  modifica esplicita del contratto. Conflitti e unione: [10](10-p2p-sync.md).

## Migrazioni e generazione

1. Modificare `tables/` e incrementare `schemaVersion`.
2. Aggiungere step `if (from < N)` a `MigrationStrategy.onUpgrade`.
3. Gestire backfill e dati legacy, non solo schema vuoto.
4. Eseguire `dart run build_runner build`; non editare i generati.
5. Aggiungere fixture/migrazioni verificabili e test delle query coinvolte.

`onUpgrade` è una sola transazione e termina con `PRAGMA user_version`: gli step nuovi
vanno prima di quella riga, così un'interruzione lascia dati e versione precedenti.
Non ignorare gli errori con `catch`. `PRAGMA foreign_keys` non ha effetto dentro la
transazione: l'app non lo attiva; se uno step dovesse cambiarlo, farlo fuori.

Esempi storici: v7 rimuove libri; v8 ricostruisce giochi IGDB→RAWG; v9 aggiunge
anime/cache; v12 aggiunge puntatore; v13 aggiunge timestamp; v14 normalizza film.
`test/core/database/migrations_test.dart` copre upgrade reali da v12, v13 e v14 e le
interruzioni a ogni istruzione da v8-v14; gli schemi fino a v7 non sono ricostruibili.

## Checkpoint sync (schema 15)

`SyncSessions` conserva ID, fingerprint SHA-256 e data; `SyncItems` conserva
identità dominio/ID esterno, ID locale, stato, titolo/errore e progressi cour
in attesa. UNIQUE(sessionId, domain, externalId) evita conteggi duplicati.
La migrazione 14→15 aggiunge solo le due tabelle, senza riscrivere librerie/cache.
Import e checkpoint sono atomici. Il journal non contiene token o chiavi QR.
Le letture import sono bulk in gruppi di 900 ID, i nuovi visti sono scritti in
batch su chiave naturale; stato e timestamp LWW sono aggiornati insieme.
`updateShowMetadata` preserva updatedAt: soltanto mutazioni personali devono
far avanzare il timestamp usato per i conflitti. Il journal conserva anche
sessioni incomplete precedenti; non viene eseguito pruning distruttivo automatico.
