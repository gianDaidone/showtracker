# Pipeline serie e anime

## File da leggere prima di modificare

- `lib/features/series/providers/series_providers.dart`: coordinamento completo.
- `lib/features/series/data/anime_data_merger.dart`: normalizzazione.
- `lib/features/series/data/models/normalized_anime_season.dart`: cour e TTL.
- `lib/features/series/data/watch_next_rules.dart`: prossimo episodio/uscita.
- `lib/features/series/data/local_show_snapshot.dart`: fallback parziale.
- `lib/core/database/daos/anime_cache_dao.dart`: mapping persistito e upsert.

## Identità e coordinate

- `TmdbShowDetail.isAnime`: genere Animation/Animazione e almeno un paese
  di origine in `{JP, KR, CN, TW, HK}`; snapshot locale usa il flag persistito.
- `seasonNumber` normalizzato è sintetico, da 1 a N; `tmdbSeasonNumber` indica
  la stagione sorgente, che può contenere più cour.
- Progressi utente sono salvati sulle coordinate sintetiche: non sostituirle
  con stagioni TMDB anche quando i numeri coincidono.
- `absoluteEpisodeNumber` e offset servono alla redistribuzione episodi.
  Non ricostruirli in una card o in codice Kotlin.

## Pipeline online

1. Leggere la cache cour fresca con `getFreshAnimeSeasons`.
2. Se manca, ottenere mapping TMDB→AniList da cache Yuna o `YunaService`.
   Non salvare mapping vuoti: `[]` può significare outage, non assenza definitiva.
   In quel caso usare gli ID salvati anche se scaduti (`getStaleYunaIds`).
3. Senza alcun mapping, nemmeno scaduto, cercare per titolo TMDB localizzato e poi originale.
4. Se c'è una data TMDB, scegliere il candidato AniList con inizio più vicino
   entro ±60 giorni; senza data il codice usa il primo risultato. Non scegliere
   sempre il primo per un sequel omonimo.
5. Caricare i media attraverso `AniListService`/`AniListQueue`. Se gli ID mappati
   non esistono, tentare ricerca titolo e aggiornare il mapping utile. Se invece
   fallisce anche una sola richiesta, interrompere senza salvare: un elenco
   incompleto sposterebbe i numeri dei cour e quindi i progressi.
6. `AnimeDataMerger.merge` combina stagioni TMDB e media AniList, preferisce
   `TV`/`TV_SHORT`, usa `ONA` quando non ci sono TV idonei.
7. Cercare stagioni rimaste placeholder (`anilistId == -1`) usando titolo e
   data di quella stagione; escludere ID già noti e stagioni già parzialmente mappate.
   Lo stato di un placeholder (`isPlaceholder`) non è un verdetto AniList, anche
   per il resto di una stagione mappata in parte: uscita e arretrati seguono le
   date TMDB.
   Se questa ricerca fallisce e la copia salvata contiene un cour che nel nuovo
   risultato manca, conservare la copia; altrimenti tenere il segnaposto.
   Se una voce AniList copre più stagioni TMDB, `nextAiringEpisode` va solo alla
   parte che lo contiene, con numero relativo al cour: le parti precedenti
   diventano `FINISHED`, le successive `NOT_YET_RELEASED`. Quando TMDB non ha
   altre stagioni resta sull'ultima parte, anche oltre il suo conteggio.
8. Salvare cour normalizzati con upsert naturale. `_withAnimeSeasons` costruisce
   stagioni sintetiche e label “Parte N · …” per la UI esistente.

`rawShowDetailProvider` condivide il dettaglio bilingue; la Future locale alla
pipeline evita richieste duplicate. `redistributedAnimeEpisodesProvider` condivide
fetch e ridistribuzione tra cour concorrenti. Non duplicare queste chiamate.
Se una stagione TMDB fallisce (un 404 non conta), gli episodi delle successive hanno
`absoluteEpisodeNumber` nullo e nessun titolo AniList: si mostrano ma non si salvano.

## Episodi e conteggi

- TMDB resta la sorgente dei metadati episodio; AniList aggiunge totali,
  confini cour e orari. Il merger non implica che TMDB usi le stesse coordinate.
- Stagione TMDB vuota: il servizio può provare endpoint episodio singoli;
  batch/limiti/errori sono descritti in [04](04-services-api.md).
- `seasonDetail` anime legge solo il cour normalizzato corrispondente; senza
  mapping usa dati stale/locali o una stagione parziale vuota. Non entra nel
  ramo stagione TMDB regolare.
- `syncMetadata` ignora snapshot locali e anime senza `animeSeasonsData`.
  Azzera `nextEpisode*` solo se l'assenza è confermata: con copia AniList scaduta
  o stagione segnaposto non scaricata il puntatore salvato resta.
- `syncMetadata` toglie i conteggi delle stagioni assenti solo con elenco non vuoto e,
  per gli anime, cache cour fresca. I progressi di quelle stagioni restano.
- `_effectiveTotalEpisodes` somma i cour quando disponibili; somma zero ripiega
  sul totale TMDB. Non interpretare zero come conferma di assenza episodi.
- `NextEpisodeCard` conserva i conteggi cour DB durante indisponibilità AniList.
- Non dichiarare completamento basandosi su una risposta parziale o saltare
  cour `RELEASING`/`NOT_YET_RELEASED` solo perché il totale è zero.

## Aggiunta senza mapping

TrackedShowsNotifier.addShow attende i cour usando readFuture. Se non ottiene un
mapping utile, conserva il titolo ma registra totali ignoti (zero), senza righe
stagione TMDB grezze. Nessun fallback di coordinate per anime; il successivo
syncMetadata resta subordinato al mapping. Test in upcoming_episode_sync_test.

## Outage, cold offline e refresh

- `animeData` tenta il refetch e poi legge `getStaleAnimeSeasons`; non perde
  la numerazione persistita soltanto perché è scaduta.
- Un refresh riuscito a metà vale come fallito: la copia resta intera e scaduta,
  e l'accesso successivo ritenta.
- Senza alcuna cache può restituire null: il dettaglio grezzo non autorizza
  azioni episodio con coordinate incompatibili.
- Su errore recuperabile TMDB, `rawShowDetailProvider` costruisce snapshot del
  titolo tracciato e conteggi; `showDetail` compone direttamente i cour persistiti,
  senza lanciare Yuna/AniList nel ramo locale.
- Snapshot non inventano paesi/generi per derivare identità anime.
- `seasonDetail` legge episodi anche scaduti; preserva numeri assoluti e orari.
- HTTP 401/403/404 restano errori; vedere `isRecoverableSeriesError`.
- Non sincronizzare metadati, totali o notifiche da uno snapshot parziale.
- UI segnala dati salvati/indisponibilità mapping; refresh fallito dà feedback
  di errore anche quando riesce a mostrare il locale.
- Refresh usa `expireAnimeCacheForShow` e `expireCacheForShow`, non delete.
  Controllare freschezza dopo il refresh per distinguere fallback stale da successo.
- `saveAnimeSeasons` aggiorna su `(tmdbShowId, seasonNumber)` e rimuove cour
  eccedenti dopo salvataggio riuscito; non sostituire con upsert sul solo `id`.

TTL canonici in [03](03-data-local-storage.md). Coda/retry AniList in [04](04-services-api.md).
Autorità di lista/conteggio e regole 09:00 in [02](02-functional-specs.md).

## Test pertinenti

- `test/features/series/anime_data_merger_test.dart`: mapping/formati/cour.
- `test/features/series/incomplete_anime_refresh_test.dart`: errori parziali AniList/Yuna.
- `test/features/series/upcoming_episode_sync_test.dart`: puntatore e notifiche.
- `test/features/series/pipeline_coordination_test.dart`: fetch condivisi.
- `test/features/series/{offline_transport,cold_offline}_test.dart`: provider reali,
  trasporto simulato, stale e assenza di scritture passive.
- `test/features/series/presentation/cold_offline_screen_test.dart`: dettaglio e refresh.
- `test/core/database/anime_cache_dao_test.dart`: upsert e scadenza conservativa.
- `test/watch_next_rules_test.dart`: regole condivise, assenza dati e uscite.

## Serie importate da QR

Il coordinatore sync pubblica prima i metadati descrittivi e poi usa i provider
condivisi per cour, conteggi e prossimo episodio. Il commit metadata/conteggi è
transazionale, ricontrolla l'identità locale e preserva updatedAt personale.
Per payload v2 cour i progressi restano nel journal finché gli ID AniList non sono
riconciliabili univocamente; un cambio di numero sintetico non cambia l'identità.
Se uno stesso ID copre più cour vale il numero, purché i due dispositivi lo dividano
negli stessi numeri. I cour non abbinabili restano sospesi senza bloccare gli altri:
nessuna conversione grezza TMDB. Il formato legacy mantiene il merge numerico
precedente, con il limite di identità descritto in [10](10-p2p-sync.md).
