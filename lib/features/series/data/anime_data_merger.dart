import 'models/anilist_media.dart';
import 'models/normalized_anime_season.dart';
import 'models/tmdb_season.dart';

class AnimeDataMerger {
  // Formati primari: trasmissioni TV "classiche".
  static const _primaryFormats = {'TV', 'TV_SHORT'};
  // Fallback: ONA (Original Net Animation), tipico delle produzioni
  // streaming-first (Netflix, Crunchyroll Originals, ecc.). Lo usiamo solo se
  // non esiste nessun entry TV/TV_SHORT, così per gli anime TV "normali"
  // continuiamo a escludere gli ONA correlati (recap, extra, side-stories).
  static const _fallbackFormats = {'ONA'};

  static const _seasonOrder = {
    'WINTER': 0,
    'SPRING': 1,
    'SUMMER': 2,
    'FALL': 3,
  };

  /// Merges TMDB seasons with AniList media into normalized anime seasons.
  ///
  /// [tmdbSeasons] are the non-special seasons from TmdbShowDetail.
  /// [anilistMedia] are the raw AniList media entries for this show.
  /// [maxSeasons] is TmdbShowDetail.numberOfSeasons (clamps the result).
  static List<NormalizedAnimeSeason> merge({
    required List<TmdbSeason> tmdbSeasons,
    required List<AniListMedia> anilistMedia,
  }) {
    // 1. Prefer TV/TV_SHORT; fallback su ONA se non c'è nessun entry TV
    //    (anime streaming-only come Witch Hat Atelier hanno format=ONA).
    var filtered = anilistMedia
        .where((m) => _primaryFormats.contains(m.format))
        .toList();
    if (filtered.isEmpty) {
      filtered = anilistMedia
          .where((m) => _fallbackFormats.contains(m.format))
          .toList();
    }

    if (filtered.isEmpty) return [];

    // 2. Sort deterministically: year ASC, season order ASC, id ASC
    filtered.sort((a, b) {
      final yearCmp = (a.seasonYear ?? 0).compareTo(b.seasonYear ?? 0);
      if (yearCmp != 0) return yearCmp;
      final orderA = _seasonOrder[a.season] ?? 99;
      final orderB = _seasonOrder[b.season] ?? 99;
      final orderCmp = orderA.compareTo(orderB);
      if (orderCmp != 0) return orderCmp;
      return a.id.compareTo(b.id);
    });

    // AniList is authoritative for season count — no clamping to TMDB.
    // TMDB often groups multiple cours into fewer seasons; AniList always
    // splits correctly. tmdbSeasons is used only for positional mapping below.

    // 3. Build normalized seasons with smart TMDB season mapping based on episode counts
    final result = <NormalizedAnimeSeason>[];
    int tmdbIdx = 0;
    int aniIdx = 0;
    int maxMappedTmdbSeasonNumber = -1;

    int tmdbEpsLeft = tmdbIdx < tmdbSeasons.length ? tmdbSeasons[tmdbIdx].episodeCount : 0;
    int aniEpsLeft = aniIdx < filtered.length ? (filtered[aniIdx].episodes ?? 0) : 0;

    while (aniIdx < filtered.length) {
      final media = filtered[aniIdx];

      if (tmdbIdx >= tmdbSeasons.length) {
        // We ran out of TMDB seasons. TMDB is the source of truth for episodes,
        // so we discard any remaining AniList episodes (which would otherwise 
        // create empty synthetic seasons).
        break;
      }

      final tmdbSeason = tmdbSeasons[tmdbIdx];
      if (tmdbSeason.seasonNumber > maxMappedTmdbSeasonNumber) {
        maxMappedTmdbSeasonNumber = tmdbSeason.seasonNumber;
      }

      // If AniList count is 0 (airing/unknown) or TMDB count is 0, we map them and advance both.
      if (aniEpsLeft == 0 || tmdbEpsLeft == 0) {
        result.add(NormalizedAnimeSeason(
          seasonNumber: result.length + 1,
          tmdbSeasonNumber: tmdbSeason.seasonNumber,
          anilistId: media.id,
          episodeCount: aniEpsLeft,
          status: media.status,
          season: media.season,
          seasonYear: media.seasonYear,
          titleRomaji: media.titleRomaji,
          titleEnglish: media.titleEnglish,
          averageScore: media.averageScore,
          nextAiringEpisode: media.nextAiringEpisode,
          streamingEpisodes: media.streamingEpisodes,
        ));
        aniIdx++;
        tmdbIdx++;
        if (aniIdx < filtered.length) aniEpsLeft = filtered[aniIdx].episodes ?? 0;
        if (tmdbIdx < tmdbSeasons.length) tmdbEpsLeft = tmdbSeasons[tmdbIdx].episodeCount;
        continue;
      }

      // If they match within tolerance
      if ((aniEpsLeft - tmdbEpsLeft).abs() <= 2) {
        result.add(NormalizedAnimeSeason(
          seasonNumber: result.length + 1,
          tmdbSeasonNumber: tmdbSeason.seasonNumber,
          anilistId: media.id,
          episodeCount: aniEpsLeft, // Keeping AniList as authoritative for chunk total
          status: media.status,
          season: media.season,
          seasonYear: media.seasonYear,
          titleRomaji: media.titleRomaji,
          titleEnglish: media.titleEnglish,
          averageScore: media.averageScore,
          nextAiringEpisode: media.nextAiringEpisode,
          streamingEpisodes: media.streamingEpisodes,
        ));
        aniIdx++;
        tmdbIdx++;
        if (aniIdx < filtered.length) aniEpsLeft = filtered[aniIdx].episodes ?? 0;
        if (tmdbIdx < tmdbSeasons.length) tmdbEpsLeft = tmdbSeasons[tmdbIdx].episodeCount;
      }
      // If AniList has fewer episodes left than TMDB season needs
      else if (aniEpsLeft < tmdbEpsLeft) {
        result.add(NormalizedAnimeSeason(
          seasonNumber: result.length + 1,
          tmdbSeasonNumber: tmdbSeason.seasonNumber,
          anilistId: media.id,
          episodeCount: aniEpsLeft,
          status: media.status,
          season: media.season,
          seasonYear: media.seasonYear,
          titleRomaji: media.titleRomaji,
          titleEnglish: media.titleEnglish,
          averageScore: media.averageScore,
          nextAiringEpisode: media.nextAiringEpisode,
          streamingEpisodes: media.streamingEpisodes,
        ));
        tmdbEpsLeft -= aniEpsLeft;
        aniIdx++;
        if (aniIdx < filtered.length) aniEpsLeft = filtered[aniIdx].episodes ?? 0;
      }
      // If AniList has more episodes left than TMDB season needs
      else {
        result.add(NormalizedAnimeSeason(
          seasonNumber: result.length + 1,
          tmdbSeasonNumber: tmdbSeason.seasonNumber,
          anilistId: media.id,
          episodeCount: tmdbEpsLeft,
          status: media.status,
          season: media.season,
          seasonYear: media.seasonYear,
          titleRomaji: media.titleRomaji,
          titleEnglish: media.titleEnglish,
          averageScore: media.averageScore,
          nextAiringEpisode: media.nextAiringEpisode,
          streamingEpisodes: media.streamingEpisodes,
        ));
        aniEpsLeft -= tmdbEpsLeft;
        tmdbIdx++;
        if (tmdbIdx < tmdbSeasons.length) tmdbEpsLeft = tmdbSeasons[tmdbIdx].episodeCount;
      }
    }

    // 4. Fallback: append any remaining TMDB seasons that weren't consumed.
    // This perfectly catches upcoming seasons (like Season 3) that are on TMDB
    // but not yet mapped by Yuna / AniList.
    for (var i = tmdbIdx; i < tmdbSeasons.length; i++) {
      final tmdbSeason = tmdbSeasons[i];
      
      if (i == tmdbIdx && tmdbEpsLeft > 0 && tmdbEpsLeft < tmdbSeason.episodeCount) {
        result.add(NormalizedAnimeSeason(
          seasonNumber: result.length + 1,
          tmdbSeasonNumber: tmdbSeason.seasonNumber,
          anilistId: -1,
          episodeCount: tmdbEpsLeft,
          // AniList non ha ancora il cour: potrebbe non essere uscito (es. la
          // seconda metà di Black Clover S2). Decidono le date TMDB.
          status: 'NOT_YET_RELEASED',
          streamingEpisodes: const [],
        ));
        continue;
      }
      
      if (tmdbSeason.seasonNumber <= maxMappedTmdbSeasonNumber) continue;
      
      result.add(NormalizedAnimeSeason(
        seasonNumber: result.length + 1,
        tmdbSeasonNumber: tmdbSeason.seasonNumber,
        anilistId: -1, // Fallback ID indicates missing AniList mapping
        episodeCount: tmdbSeason.episodeCount,
        status: 'NOT_YET_RELEASED',
        season: null,
        seasonYear: null,
        titleRomaji: tmdbSeason.name,
        titleEnglish: tmdbSeason.name,
        averageScore: null,
        nextAiringEpisode: null,
        streamingEpisodes: [],
      ));
    }

    return result;
  }
}
