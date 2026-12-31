import '../../../core/database/app_database.dart';
import 'models/normalized_anime_season.dart';
import 'models/tmdb_episode.dart';
import 'models/tmdb_show_detail.dart';

/// Regole condivise per decidere **quale** episodio l'utente deve guardare e
/// **se quell'episodio è già andato in onda**.
///
/// Sono usate da due punti che devono per forza dare la stessa risposta:
///
/// * `visibleWatchingShowsProvider` — costruisce la lista "Da Vedere" e quindi
///   il numero mostrato nell'intestazione ("Da Vedere (n)");
/// * `NextEpisodeCard` — decide se disegnarsi o nascondersi.
///
/// Prima esistevano due copie divergenti della stessa logica: la lista contava
/// una serie che la card poi nascondeva, producendo intestazioni tipo
/// "Da Vedere (1)" senza nessuna card sotto. Qualsiasi modifica va fatta qui,
/// mai duplicata nei due chiamanti.

/// Prossimo episodio da guardare, dato l'insieme degli episodi visti.
///
/// [seasonCounts] è la mappa stagione→numero di episodi (dal DB locale o dal
/// detail TMDB): consente di rilevare l'overflow di stagione senza chiamate API.
/// [animeSeasonsData] serve agli anime per trovare cours successivi con
/// `episodeCount == 0` ma ancora in produzione.
(int season, int episode) computeNextToWatch(
  Map<int, Set<int>> watchedBySeason,
  Map<int, int> seasonCounts, {
  List<NormalizedAnimeSeason>? animeSeasonsData,
}) {
  if (watchedBySeason.isEmpty) return (1, 1);

  final lastSeason = watchedBySeason.keys.reduce((a, b) => a > b ? a : b);
  final lastEp = watchedBySeason[lastSeason]!.reduce((a, b) => a > b ? a : b);
  final nextEp = lastEp + 1;
  final countInSeason = seasonCounts[lastSeason];

  // Avanza alla stagione successiva solo se conosciamo il totale episodi della
  // stagione corrente (>0) e l'abbiamo superato. Per anime in onda AniList può
  // restituire episodes=null → episodeCount=0: in quel caso 0 significa
  // "totale ignoto", non "stagione vuota", quindi non saltiamo.
  if (countInSeason != null && countInSeason > 0 && nextEp > countInSeason) {
    final sortedSeasons = seasonCounts.keys.toList()..sort();
    int? nextAvailableSeason = sortedSeasons
        .where((s) => s > lastSeason && (seasonCounts[s] ?? 0) > 0)
        .firstOrNull;

    // Per gli anime: fallback su cours con episodeCount=0 ma ancora in
    // produzione (AniList non conosce ancora il totale episodi).
    if (nextAvailableSeason == null && animeSeasonsData != null) {
      nextAvailableSeason = sortedSeasons.where((s) {
        if (s <= lastSeason) return false;
        final animeSeason =
            animeSeasonsData.where((as_) => as_.seasonNumber == s).firstOrNull;
        if (animeSeason == null) return false;
        return animeSeason.status == 'RELEASING' ||
            animeSeason.status == 'NOT_YET_RELEASED';
      }).firstOrNull;
    }

    if (nextAvailableSeason != null) return (nextAvailableSeason, 1);
  }

  return (lastSeason, nextEp);
}

/// Verdetto di AniList sulla messa in onda di [episode] nella stagione
/// (cour) [season]: true = già uscito, false = non ancora, null = non lo sappiamo.
///
/// AniList è la fonte autorevole sul calendario degli anime e conosce i nuovi
/// episodi prima di TMDB, che può ritardare di un giorno nel pubblicarli.
bool? anilistHasAired(
  List<NormalizedAnimeSeason>? animeSeasonsData,
  int season,
  int episode,
) {
  final s =
      animeSeasonsData?.where((x) => x.seasonNumber == season).firstOrNull;
  // Un segnaposto non è un verdetto AniList, qualunque stato abbia in cache.
  if (s == null || s.isPlaceholder) return null;

  final next = s.nextAiringEpisode;
  if (next != null) {
    // `nextAiringEpisode.episode` è relativo al cour, come i nostri numeri.
    if (episode == next.episode) {
      return !next.airingDateTime.isAfter(DateTime.now());
    }
    if (episode < next.episode) return true;
    // Oltre il prossimo episodio in programma: se i dati in cache sono stantii
    // potrebbe essere uscito comunque, quindi ci asteniamo.
    return null;
  }

  // Nessuna prossima messa in onda: se il cour è finito, tutti i suoi episodi
  // sono usciti.
  if (s.status == 'FINISHED' || s.status == 'CANCELLED') {
    return s.episodeCount > 0 ? episode <= s.episodeCount : null;
  }
  return null;
}

/// Verdetto basato solo sui dati salvati in locale, usato quando né AniList né
/// TMDB sanno dirci nulla (offline, richiesta fallita, cour che TMDB non ha).
bool existsPerDatabase(
  TrackedShow show,
  Map<int, int> dbSeasonCounts,
  int season,
  int episode,
) {
  final count = dbSeasonCounts[season] ?? 0;
  if (count <= 0 || episode > count) return false;
  if (show.nextEpisodeSeason == season && show.nextEpisodeNumber == episode) {
    final airDate = show.nextEpisodeAirDate;
    return airDate != null && !airDate.isAfter(DateTime.now());
  }
  return true;
}

/// L'episodio [season]x[episode] è già uscito?
///
/// Consultiamo tutte le fonti disponibili nell'ordine di affidabilità e
/// accettiamo il primo verdetto certo: AniList (calendario anime), TMDB
/// ([airedPerTmdb], `null` quando non abbiamo l'episodio) e, come ultima
/// spiaggia, i soli dati locali.
bool resolveHasAired({
  required TrackedShow show,
  required Map<int, int> dbSeasonCounts,
  required int season,
  required int episode,
  List<NormalizedAnimeSeason>? animeSeasonsData,
  bool? airedPerTmdb,
  DateTime? now,
}) {
  // Solo il giorno corrente: una data cache più vecchia può correggere un
  // puntatore remoto futuro obsoleto e deve continuare a prevalere.
  final current = now ?? DateTime.now();
  final pointerAt = show.nextEpisodeAirDate;
  if ((!show.isAnime || isPlaceholderCour(animeSeasonsData, season)) &&
      show.nextEpisodeSeason == season &&
      show.nextEpisodeNumber == episode &&
      pointerAt != null &&
      pointerAt.year == current.year &&
      pointerAt.month == current.month &&
      pointerAt.day == current.day &&
      pointerAt.isAfter(current)) {
    return false;
  }
  final airedPerAniList = anilistHasAired(animeSeasonsData, season, episode);
  if (airedPerAniList == true || airedPerTmdb == true) return true;
  if (airedPerAniList == false || airedPerTmdb == false) return false;
  return existsPerDatabase(show, dbSeasonCounts, season, episode);
}

/// Il cour [season] è un segnaposto TMDB, senza orari AniList?
bool isPlaceholderCour(
        List<NormalizedAnimeSeason>? animeSeasonsData, int season) =>
    animeSeasonsData?.any((s) => s.seasonNumber == season && s.isPlaceholder) ??
    false;

/// Primo episodio non uscito nei cour segnaposto, in coordinate cour.
///
/// AniList non conosce questi cour, quindi il confine viene dal puntatore TMDB:
/// il segnaposto copre la coda della stagione TMDB, dopo i cour già mappati.
(int, int)? firstUnairedPlaceholderEpisode(
    TmdbShowDetail? detail, DateTime now) {
  final next = detail?.nextEpisodeToAir;
  // Nello snapshot locale il puntatore è già in coordinate cour.
  if (detail == null || detail.isLocalSnapshot || next == null) return null;

  // TMDB può restare per ore sull'episodio appena uscito.
  final date = DateTime.tryParse(next.airDate ?? '');
  final firstUnaired = date != null && date.isBefore(now)
      ? next.episodeNumber + 1
      : next.episodeNumber;

  var offset = 0;
  for (final cour
      in detail.animeSeasonsData ?? const <NormalizedAnimeSeason>[]) {
    if (cour.tmdbSeasonNumber < next.seasonNumber) continue;
    if (cour.tmdbSeasonNumber > next.seasonNumber) {
      if (cour.isPlaceholder) return (cour.seasonNumber, 1);
      continue;
    }
    if (cour.isPlaceholder && firstUnaired <= offset + cour.episodeCount) {
      final episode = firstUnaired - offset;
      return (cour.seasonNumber, episode < 1 ? 1 : episode);
    }
    offset += cour.episodeCount;
  }
  return null;
}

/// Episodi usciti secondo i conteggi disponibili, fermandosi al primo
/// episodio futuro noto. Per gli anime si usano coordinate cour.
int? countAiredEpisodesForBacklog({
  required TrackedShow show,
  required Map<int, int> seasonCounts,
  required TmdbShowDetail? detail,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  (int, int)? upcoming;

  void limit(int season, int episode) {
    final boundary = upcoming;
    if (boundary == null ||
        season < boundary.$1 ||
        (season == boundary.$1 && episode < boundary.$2)) {
      upcoming = (season, episode);
    }
  }

  void consider(int? season, int? episode, DateTime? at) {
    if (season == null ||
        episode == null ||
        episode <= 0 ||
        at == null ||
        !at.isAfter(current)) {
      return;
    }
    limit(season, episode);
  }

  consider(
      show.nextEpisodeSeason, show.nextEpisodeNumber, show.nextEpisodeAirDate);
  if (detail?.isAnime ?? show.isAnime) {
    for (final season
        in detail?.animeSeasonsData ?? const <NormalizedAnimeSeason>[]) {
      final next = season.nextAiringEpisode;
      consider(season.seasonNumber, next?.episode, next?.airingDateTime);
    }
    final unmapped = firstUnairedPlaceholderEpisode(detail, current);
    if (unmapped != null) limit(unmapped.$1, unmapped.$2);
  } else {
    final next = detail?.nextEpisodeToAir;
    final date = DateTime.tryParse(next?.airDate ?? '');
    if (date != null) {
      consider(next?.seasonNumber, next?.episodeNumber,
          DateTime(date.year, date.month, date.day, 9));
    }
  }

  final boundary = upcoming;
  if (boundary == null && (detail == null || seasonCounts.isEmpty)) {
    return show.totalEpisodes;
  }
  var aired = 0;
  for (final entry in seasonCounts.entries) {
    if (boundary == null || entry.key < boundary.$1) {
      aired += entry.value;
    }
  }
  return aired + (boundary == null ? 0 : boundary.$2 - 1);
}

/// Mantiene le 09:00 della serie normale anche nelle viste locali/stale.
TmdbEpisode withStoredAiringTime(
    TmdbEpisode episode, TrackedShow? show, int seasonNumber) {
  if (show == null ||
      show.isAnime ||
      episode.airingAt != null ||
      show.nextEpisodeSeason != seasonNumber ||
      show.nextEpisodeNumber != episode.episodeNumber ||
      show.nextEpisodeAirDate == null) {
    return episode;
  }
  return episode.withAiringTime(show.nextEpisodeAirDate!);
}

/// Raggruppa gli episodi successivi al puntatore nella stessa stagione/cour.
/// TMDB può fornire solo il giorno. Quando l'uscita ha un orario preciso,
/// anche gli altri episodi del gruppo devono avere lo stesso orario noto.
List<TmdbEpisode> simultaneousUpcomingEpisodes({
  required TmdbNextEpisode next,
  required Iterable<TmdbEpisode> episodes,
  required DateTime? preciseAirTime,
}) {
  final scheduledAt = preciseAirTime ?? DateTime.tryParse(next.airDate ?? '');
  if (scheduledAt == null) return const [];
  final day = scheduledAt.toLocal();
  final matches = <int, TmdbEpisode>{};
  for (final episode in episodes) {
    if (episode.episodeNumber <= next.episodeNumber) continue;
    final at = episode.airingAt;
    if (at != null && !at.isAtSameMomentAs(scheduledAt)) continue;
    if (preciseAirTime != null) {
      if (at != null) matches[episode.episodeNumber] = episode;
      continue;
    }
    final date = (at ?? DateTime.tryParse(episode.airDate ?? ''))?.toLocal();
    if (date == null ||
        date.year != day.year ||
        date.month != day.month ||
        date.day != day.day) {
      continue;
    }
    // Data-only: usa lo stesso orario applicativo del puntatore nel dettaglio.
    matches[episode.episodeNumber] =
        at == null ? episode.withAiringTime(scheduledAt) : episode;
  }
  return matches.values.toList()
    ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
}

/// Verdetto di TMDB ricavato dagli episodi in cache: true = già uscito,
/// false = non ancora o senza data, null = episodio assente dalla cache.
///
/// Replica la semantica di `TmdbEpisode.hasAired`, che è ciò che usa la card
/// quando gli episodi arrivano dal provider `seasonDetail` (di norma servito
/// dalla stessa cache).
bool? airedPerCachedEpisodes(List<CachedEpisode> cached, int episodeNumber) {
  final ep = cached.where((e) => e.episodeNumber == episodeNumber).firstOrNull;
  if (ep == null) return null;
  final at = ep.airingAt ?? DateTime.tryParse(ep.airDate ?? '');
  // Una riga TMDB senza data è un episodio annunciato, non prova di uscita.
  // Deve coincidere con TmdbEpisode.hasAired usato dalla card; null farebbe
  // ripiegare il conteggio sui totali DB e conterebbe una card che si nasconde.
  if (at == null) return false;
  return at.isBefore(DateTime.now());
}

/// Serie viste negli ultimi 30 giorni e quelle "non viste da tempo".
///
/// La prima delle attive va nella card grande e nel widget «Da Vedere»: è quella il cui episodio da
/// vedere è uscito più di recente. Le altre restano nell'ordine della lista.
({List<ShowWithWatchedEpisodes> active, List<ShowWithWatchedEpisodes> inactive})
    splitByActivity(List<ShowWithWatchedEpisodes> shows) {
  final threshold = DateTime.now().subtract(const Duration(days: 30));
  final active = <ShowWithWatchedEpisodes>[];
  final inactive = <ShowWithWatchedEpisodes>[];
  for (final item in shows) {
    final last = item.show.lastWatchedAt;
    if (last != null && last.isBefore(threshold)) {
      inactive.add(item);
    } else {
      active.add(item);
    }
  }
  var latest = 0;
  for (var i = 1; i < active.length; i++) {
    final at = active[i].nextAiredAt;
    final best = active[latest].nextAiredAt;
    if (at != null && (best == null || at.isAfter(best))) latest = i;
  }
  if (latest > 0) active.insert(0, active.removeAt(latest));
  return (active: active, inactive: inactive);
}

/// Quando è uscito l'episodio [season]x[episode], per confrontare le uscite
/// fra serie diverse. Null se nessuna fonte locale ha una data.
///
/// Chiamare solo per episodi che [resolveHasAired] considera già usciti.
DateTime? episodeAiredAt({
  required TrackedShow show,
  required int season,
  required int episode,
  required List<CachedEpisode> cached,
  List<NormalizedAnimeSeason>? animeSeasonsData,
}) {
  final row = cached.where((e) => e.episodeNumber == episode).firstOrNull;
  final cachedAt = row?.airingAt ?? DateTime.tryParse(row?.airDate ?? '');
  if (cachedAt != null) return cachedAt;
  if (show.nextEpisodeSeason == season && show.nextEpisodeNumber == episode) {
    final pointerAt = show.nextEpisodeAirDate;
    if (pointerAt != null) return pointerAt;
  }
  // TMDB può pubblicare un anime con un giorno di ritardo: proprio l'episodio
  // appena uscito resterebbe senza data. La ricaviamo dal prossimo in
  // programma su AniList, contando una settimana per episodio.
  final next = animeSeasonsData
      ?.where((s) => s.seasonNumber == season)
      .firstOrNull
      ?.nextAiringEpisode;
  if (next == null || episode > next.episode) return null;
  return next.airingDateTime
      .subtract(Duration(days: 7 * (next.episode - episode)));
}

/// Esiste un cour successivo a [lastWatchedSeason] ancora in produzione?
/// Usato per non dichiarare "completato" un anime in attesa del cour seguente.
bool hasLaterUpcomingAnimeSeason(
  List<NormalizedAnimeSeason> animeSeasonsData,
  int lastWatchedSeason,
) =>
    animeSeasonsData.any((as_) =>
        as_.seasonNumber > lastWatchedSeason &&
        (as_.status == 'RELEASING' || as_.status == 'NOT_YET_RELEASED'));
