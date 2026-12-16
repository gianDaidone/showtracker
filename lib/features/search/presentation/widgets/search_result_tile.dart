import '../../../../core/widgets/media_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/widgets/library_media_card.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../providers/search_providers.dart';

/// Apre il dettaglio di [result] (serie, film o gioco).
void openSearchResult(BuildContext context, SearchResult result) {
  switch (result.type) {
    case SearchResultType.series:
      context.push('/series/detail/${result.mediaId}');
    case SearchResultType.movie:
      context.push('/movies/detail/${result.mediaId}');
    case SearchResultType.game:
      context.push('/games/detail/${result.mediaId}');
  }
}

/// Nome del tipo usato in sezioni e badge.
String searchTypeLabel(SearchResultType type) => switch (type) {
      SearchResultType.series => 'Serie TV',
      SearchResultType.movie => 'Film',
      SearchResultType.game => 'Giochi',
    };

// ── Tile singolo risultato ────────────────────────────────────────────────────

/// Riga di un risultato con la stessa forma delle righe di libreria.
class SearchResultTile extends StatelessWidget {
  final SearchResult result;

  /// Titolo di sezione sopra la riga (prima riga di un tipo con "Tutti").
  final String? section;

  const SearchResultTile({super.key, required this.result, this.section});

  @override
  Widget build(BuildContext context) {
    final size = LibraryMediaCard.thumbnailSize(context);
    final year = result.subtitle;
    return LibraryMediaCard(
      title: result.title,
      section: section,
      onTap: () => openSearchResult(context, result),
      thumbnail: SearchResultThumbnail(
        url: result.imageUrl,
        type: result.type,
        width: size.width,
        height: size.height,
        borderRadius: 0,
      ),
      details: year?.isNotEmpty == true
          ? Align(alignment: Alignment.topLeft, child: MediaBadge(year!))
          : null,
    );
  }
}

// ── Thumbnail ─────────────────────────────────────────────────────────────────

/// Copertina di un risultato. [url] è già completo: `posterUrl` di
/// TmdbShow/TmdbMovie include il base URL, RAWG restituisce URL diretti.
class SearchResultThumbnail extends StatelessWidget {
  final String? url;
  final SearchResultType type;
  final double width;
  final double height;
  final double borderRadius;

  const SearchResultThumbnail({
    super.key,
    required this.url,
    required this.type,
    required this.width,
    required this.height,
    this.borderRadius = AppRadii.image,
  });

  IconData get _fallbackIcon => switch (type) {
        SearchResultType.series => Icons.live_tv_outlined,
        SearchResultType.movie => Icons.movie_outlined,
        SearchResultType.game => Icons.videogame_asset_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: AppColors.divider,
      child: Center(
        child: Icon(_fallbackIcon,
            color: AppColors.textSecondary,
            size: (width / 4).clamp(20, 32).toDouble()),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: url != null
            ? MediaImage(
                source: type == SearchResultType.game
                    ? MediaImageSource.generic
                    : MediaImageSource.tmdbPoster,
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    const ColoredBox(color: AppColors.divider),
                errorWidget: (_, __, ___) => fallback,
              )
            : fallback,
      ),
    );
  }
}
