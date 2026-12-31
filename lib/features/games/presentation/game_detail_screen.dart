import '../../sync/presentation/sync_status_action.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/media_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../core/database/app_database.dart';
import '../../../core/riverpod_utils.dart';
import '../../../core/services/app_toast.dart';
import '../../../core/widgets/animated_refresh_button.dart';
import '../../../core/widgets/circle_close_button.dart';
import '../../../core/widgets/media_detail.dart';
import '../../../core/theme/app_theme.dart';
import '../data/models/game_trailer.dart';
import '../data/models/rawg_game_detail.dart';
import '../providers/games_providers.dart';

const _fallbackRoute = '/games';

// ── Screen ────────────────────────────────────────────────────────────────────

class GameDetailScreen extends ConsumerWidget {
  final int rawgId;
  const GameDetailScreen({super.key, required this.rawgId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(gameDetailProvider(rawgId));
    final screenshotsAsync = ref.watch(gameScreenshotsProvider(rawgId));
    final trailersAsync = ref.watch(gameTrailersProvider(rawgId));
    final trackedGame = ref
        .watch(trackedGamesProvider)
        .value
        ?.where((g) => g.rawgId == rawgId)
        .firstOrNull;

    return Scaffold(
      appBar: detailAsync.value == null && !detailAsync.hasError
          ? AppBar(actions: const [SyncStatusAction()])
          : null,
      backgroundColor: AppColors.background,
      body: detailAsync.when(
        // Un aggiornamento fallito non toglie il dettaglio già visibile.
        skipError: true,
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
        error: (e, _) => _ErrorBody(rawgId: rawgId, trackedGame: trackedGame),
        data: (detail) {
          // La copertina è il fondale: la galleria mostra gli altri frame,
          // deduplicati.
          final shots = screenshotsAsync.value ?? [];
          final seen = <String>{if (detail.coverUrl != null) detail.coverUrl!};
          final frames = shots.where((url) => seen.add(url)).toList();

          return _DetailBody(
            detail: detail,
            frames: frames,
            trailers: trailersAsync.value ?? [],
            trackedGame: trackedGame,
          );
        },
      ),
    );
  }
}

// ── Body ──────────────────────────────────────────────────────────────────────

class _DetailBody extends StatelessWidget {
  final RawgGameDetail detail;
  final List<String> frames;
  final List<GameTrailer> trailers;
  final TrackedGame? trackedGame;

  const _DetailBody({
    required this.detail,
    required this.frames,
    required this.trailers,
    required this.trackedGame,
  });

  @override
  Widget build(BuildContext context) {
    final trackedGame = this.trackedGame;
    final playtime = detail.playtime;
    final release = detail.releaseDateParsed;
    return CustomScrollView(
      slivers: [
        DetailBackdropAppBar(
          imageUrl: detail.coverUrl,
          source: MediaImageSource.generic,
          fallbackRoute: _fallbackRoute,
          actions: [
            const SyncStatusAction(),
            _RefreshButton(rawgId: detail.id),
          ],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailHeader(
                  title: detail.name,
                  rating: detail.voteAverage,
                  ratingSemantics:
                      'Voto RAWG ${detail.voteAverage.toStringAsFixed(1)}',
                  metadata: [
                    if (detail.year != null) '${detail.year}',
                    if (playtime != null && playtime > 0) '~$playtime h',
                  ],
                  genres: detail.genres,
                ),
                const SizedBox(height: 16),
                if (trackedGame == null)
                  _TrackButton(detail: detail)
                else
                  _TrackedStatus(game: trackedGame),
                const SizedBox(height: 16),
                if (detail.overview?.isNotEmpty == true) ...[
                  const DetailSectionTitle('Trama'),
                  const SizedBox(height: 8),
                  DetailOverview(detail.overview!, collapsedLines: 5),
                  const SizedBox(height: 16),
                ],
                DetailInfoPanel(
                  stats: [
                    DetailInfo(
                        'Uscita',
                        release == null
                            ? 'Da annunciare'
                            : DateFormat('dd/MM/yyyy').format(release)),
                    DetailInfo('Durata media',
                        playtime != null && playtime > 0 ? '$playtime h' : '-'),
                  ],
                  rows: [
                    DetailInfo(
                        'Sviluppatore',
                        detail.developers.isNotEmpty
                            ? detail.developers.join(', ')
                            : '-'),
                    DetailInfo(
                        'Publisher',
                        detail.publishers.isNotEmpty
                            ? detail.publishers.join(', ')
                            : '-'),
                    DetailInfo(
                        'Piattaforme',
                        detail.platforms.isNotEmpty
                            ? detail.platforms.join(', ')
                            : '-'),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (frames.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: DetailSectionTitle('Galleria'),
            ),
          ),
          SliverToBoxAdapter(child: _ScreenshotCarousel(frames: frames)),
        ],
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (trailers.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _Section(
                    title: 'Trailer',
                    child: _TrailerList(trailers: trailers),
                  ),
                ],
                if (detail.tags.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _Section(
                    title: 'Tag',
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in detail.tags.take(10)) DetailTag(t)
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _RawgAttribution(detail: detail),
              ],
            ),
          ),
        ),
        if (trackedGame != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: _RemoveGameButton(
                  title: detail.name, trackedGame: trackedGame),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

// ── Attribuzione RAWG ─────────────────────────────────────────────────────────

class _RawgAttribution extends StatelessWidget {
  final RawgGameDetail detail;
  const _RawgAttribution({required this.detail});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
      ),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(Icons.videogame_asset_outlined,
                  color: AppColors.textSecondary, size: 22),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Video game data and information are sourced from RAWG.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                final slug =
                    detail.slug.isNotEmpty ? detail.slug : detail.id.toString();
                launchUrl(Uri.parse('https://rawg.io/games/$slug'),
                    mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Vedi su RAWG'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Screenshot carousel ───────────────────────────────────────────────────────

class _ScreenshotCarousel extends StatefulWidget {
  final List<String> frames;
  const _ScreenshotCarousel({required this.frames});

  @override
  State<_ScreenshotCarousel> createState() => _ScreenshotCarouselState();
}

class _ScreenshotCarouselState extends State<_ScreenshotCarousel> {
  final _controller = PageController();
  int _currentIndex = 0;

  static const double _hPadding = 16;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openViewer(int index) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _ScreenshotViewer(
          frames: widget.frames,
          initialIndex: index,
          // Al ritorno il carosello mostra l'ultima immagine vista
          onPageChanged: (i) {
            if (_controller.hasClients) _controller.jumpToPage(i);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final frames = widget.frames;
    // Gli screenshot RAWG sono 16:9: l'area immagine ha lo stesso rapporto,
    // quindi si vedono interi invece di essere ritagliati.
    final imageHeight =
        (MediaQuery.sizeOf(context).width - 2 * _hPadding) * 9 / 16;

    return Column(
      children: [
        // ── Immagini ─────────────────────────────────────────────────────
        SizedBox(
          height: imageHeight,
          child: frames.isEmpty
              ? const _FrameCard(
                  child: Center(
                    child: Icon(Icons.videogame_asset,
                        size: 64, color: AppColors.textSecondary),
                  ),
                )
              : PageView.builder(
                  controller: _controller,
                  itemCount: frames.length,
                  onPageChanged: (i) => setState(() => _currentIndex = i),
                  itemBuilder: (_, i) => Semantics(
                    button: true,
                    label: 'Schermata ${i + 1} di ${frames.length}, '
                        'apri a schermo intero',
                    child: GestureDetector(
                      onTap: () => _openViewer(i),
                      child: _FrameCard(
                        child: MediaImage(
                          imageUrl: frames[i],
                          fit: BoxFit.contain,
                          placeholder: (_, __) => const SizedBox.shrink(),
                          errorWidget: (_, __, ___) => const Center(
                            child: Icon(Icons.videogame_asset,
                                size: 48, color: AppColors.textSecondary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),

        // ── Dot indicators ────────────────────────────────────────────────
        if (frames.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(frames.length, (i) {
                final isActive = i == _currentIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: isActive ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: isActive
                        ? AppColors.accent
                        : AppColors.textPrimary.withAlpha(90),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

/// Riquadro arrotondato di una pagina del carosello, allineato ai margini del
/// testo. Gli screenshot non 16:9 restano interi su sfondo `surface`.
class _FrameCard extends StatelessWidget {
  final Widget child;
  const _FrameCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: _ScreenshotCarouselState._hPadding),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.image),
        child: ColoredBox(
          color: AppColors.surface,
          child: SizedBox.expand(child: child),
        ),
      ),
    );
  }
}

// ── Screenshot viewer (schermo intero) ────────────────────────────────────────

class _ScreenshotViewer extends StatefulWidget {
  final List<String> frames;
  final int initialIndex;
  final ValueChanged<int> onPageChanged;
  const _ScreenshotViewer({
    required this.frames,
    required this.initialIndex,
    required this.onPageChanged,
  });

  @override
  State<_ScreenshotViewer> createState() => _ScreenshotViewerState();
}

class _ScreenshotViewerState extends State<_ScreenshotViewer> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  // Con l'immagine ingrandita lo swipe orizzontale serve a spostarsi
  // nell'immagine, non a cambiare pagina
  bool _zoomed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frames = widget.frames;

    return Scaffold(
      backgroundColor: AppColors.shadow,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
            itemCount: frames.length,
            onPageChanged: (i) {
              setState(() => _index = i);
              widget.onPageChanged(i);
            },
            itemBuilder: (_, i) => _ZoomableImage(
              url: frames[i],
              onZoomChanged: (z) => setState(() => _zoomed = z),
            ),
          ),
          SafeArea(
            child: Padding(
              // Il cerchio da 36 dp resta a 12 e 8 dp dai bordi.
              padding: const EdgeInsets.fromLTRB(6, 2, 12, 2),
              child: Row(
                children: [
                  CircleCloseButton(
                    onPressed: () => Navigator.of(context).pop(),
                    backgroundColor: AppColors.shadow.withAlpha(140),
                  ),
                  const Spacer(),
                  if (frames.length > 1)
                    Text(
                      '${_index + 1} / ${frames.length}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  final String url;
  final ValueChanged<bool> onZoomChanged;
  const _ZoomableImage({required this.url, required this.onZoomChanged});

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final _transform = TransformationController();
  bool _zoomed = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _onInteractionEnd(ScaleEndDetails _) {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoomChanged(zoomed);
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _transform,
      maxScale: 4,
      // A scala 1 il pan resta disattivato, così lo swipe arriva al PageView
      panEnabled: _zoomed,
      onInteractionEnd: _onInteractionEnd,
      child: Center(
        child: CachedNetworkImage(
          imageUrl: widget.url,
          fit: BoxFit.contain,
          placeholder: (_, __) => const Center(
            child: CircularProgressIndicator(color: AppColors.accent),
          ),
          errorWidget: (_, __, ___) => const Icon(Icons.videogame_asset,
              size: 64, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

// ── Trailer ───────────────────────────────────────────────────────────────────

class _TrailerList extends StatelessWidget {
  final List<GameTrailer> trailers;
  const _TrailerList({required this.trailers});

  void _open(BuildContext context, GameTrailer trailer) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _TrailerPlayer(trailer: trailer),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Un solo trailer occupa tutta la larghezza; con più trailer si scorre e
    // la card successiva resta intravista a destra.
    final available = MediaQuery.sizeOf(context).width - 32;
    final cardWidth = trailers.length == 1 ? available : available * 0.8;
    final imageHeight = cardWidth * 9 / 16;

    return SizedBox(
      height: imageHeight + 26,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics:
            trailers.length == 1 ? const NeverScrollableScrollPhysics() : null,
        itemCount: trailers.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final trailer = trailers[i];
          return SizedBox(
            width: cardWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  button: true,
                  label: 'Riproduci il trailer: ${trailer.name}',
                  child: GestureDetector(
                    onTap: () => _open(context, trailer),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: cardWidth,
                        height: imageHeight,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: AppColors.surface),
                            if (trailer.previewUrl != null)
                              MediaImage(
                                imageUrl: trailer.previewUrl!,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => const SizedBox.shrink(),
                                errorWidget: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              ),
                            ColoredBox(color: AppColors.shadow.withAlpha(70)),
                            Center(
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: AppColors.shadow.withAlpha(140),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color:
                                          AppColors.textPrimary.withAlpha(200),
                                      width: 1.5),
                                ),
                                child: const Icon(Icons.play_arrow_rounded,
                                    color: AppColors.textPrimary, size: 34),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // Già letto dall'etichetta dell'anteprima.
                ExcludeSemantics(
                  child: Text(
                    trailer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TrailerPlayer extends StatefulWidget {
  final GameTrailer trailer;
  const _TrailerPlayer({required this.trailer});

  @override
  State<_TrailerPlayer> createState() => _TrailerPlayerState();
}

class _TrailerPlayerState extends State<_TrailerPlayer> {
  late final VideoPlayerController _controller =
      VideoPlayerController.networkUrl(
    Uri.parse(widget.trailer.videoUrl),
    formatHint: widget.trailer.isHls ? VideoFormat.hls : null,
  );
  bool _failed = false;
  bool _controlsVisible = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTick);
    _controller.initialize().then((_) {
      if (!mounted) return;
      _controller.play();
      _scheduleHide();
    }).catchError((Object e) {
      debugPrint('Trailer non riproducibile: ${e.runtimeType}');
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  void _onTick() {
    if (!mounted) return;
    if (_controller.value.hasError && !_failed) {
      setState(() => _failed = true);
      return;
    }
    // A fine video i controlli restano visibili per il "riguarda"
    if (_isFinished && !_controlsVisible) _controlsVisible = true;
    setState(() {});
  }

  // Non `position >= duration`: con gli stream HLS la posizione finale può
  // fermarsi poco prima della durata dichiarata
  bool get _isFinished => _controller.value.isCompleted;

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controller.value.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  void _togglePlay() {
    if (_isFinished) {
      _controller.seekTo(Duration.zero);
      _controller.play();
    } else if (_controller.value.isPlaying) {
      _controller.pause();
    } else {
      _controller.play();
    }
    _scheduleHide();
  }

  static String _format(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.value;
    // Finché il video non parte (o se fallisce) serve comunque poter chiudere
    final showTopBar = _controlsVisible || _failed || !value.isInitialized;

    return Scaffold(
      backgroundColor: AppColors.shadow,
      body: Stack(
        children: [
          // ── Video ─────────────────────────────────────────────────────
          Positioned.fill(
            child: Semantics(
              button: !_failed,
              label: _failed ? null : 'Mostra o nascondi i controlli',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _failed ? null : _toggleControls,
                child: Center(
                  child: _failed
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Impossibile riprodurre il trailer',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      : value.isInitialized
                          ? AspectRatio(
                              aspectRatio: value.aspectRatio,
                              child: VideoPlayer(_controller),
                            )
                          : const CircularProgressIndicator(
                              color: AppColors.accent),
                ),
              ),
            ),
          ),

          // ── Controlli ─────────────────────────────────────────────────
          if (value.isInitialized && !_failed)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_controlsVisible,
                child: AnimatedOpacity(
                  opacity: _controlsVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Stessa azione del video sottostante, già etichettata.
                    excludeFromSemantics: true,
                    onTap: _toggleControls,
                    child: ColoredBox(
                      color: AppColors.shadow.withAlpha(90),
                      child: Stack(
                        children: [
                          Center(
                            child: IconButton(
                              iconSize: 64,
                              tooltip: _isFinished
                                  ? 'Riguarda'
                                  : value.isPlaying
                                      ? 'Pausa'
                                      : 'Riproduci',
                              onPressed: _togglePlay,
                              icon: Icon(
                                _isFinished
                                    ? Icons.replay_rounded
                                    : value.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: SafeArea(
                              top: false,
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                child: Row(
                                  children: [
                                    Text(
                                      _format(value.position),
                                      style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 12),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: VideoProgressIndicator(
                                        _controller,
                                        allowScrubbing: true,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 12),
                                        colors: VideoProgressColors(
                                          playedColor: AppColors.accent,
                                          bufferedColor: AppColors.textPrimary
                                              .withAlpha(90),
                                          backgroundColor: AppColors.textPrimary
                                              .withAlpha(40),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      _format(value.duration),
                                      style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── Chiudi + titolo ───────────────────────────────────────────
          // Posizionato: lo Stack riceve vincoli laschi dallo Scaffold e,
          // con un figlio non posizionato, si restringerebbe alla sua
          // altezza schiacciando video e controlli in cima allo schermo.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !showTopBar,
              child: AnimatedOpacity(
                opacity: showTopBar ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 2, 12, 2),
                    child: Row(
                      children: [
                        CircleCloseButton(
                          onPressed: () => Navigator.of(context).pop(),
                          backgroundColor: AppColors.shadow.withAlpha(140),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.trailer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Refresh button ────────────────────────────────────────────────────────────

class _RefreshButton extends StatelessWidget {
  final int rawgId;
  const _RefreshButton({required this.rawgId});

  @override
  Widget build(BuildContext context) => DetailRefreshButton(
        onRefresh: () async {
          // Il container, non il ref: la richiesta può finire dopo l'uscita.
          final container = ProviderScope.containerOf(context, listen: false);
          container.invalidate(gameDetailProvider(rawgId));
          await container.readFuture(gameDetailProvider(rawgId).future);
          // Solo a rete funzionante: se falliscono diventano liste vuote e
          // toglierebbero galleria e trailer già visibili.
          container.invalidate(gameScreenshotsProvider(rawgId));
          container.invalidate(gameTrailersProvider(rawgId));
        },
      );
}

// ── Track button ──────────────────────────────────────────────────────────────

class _TrackButton extends ConsumerStatefulWidget {
  final RawgGameDetail detail;
  const _TrackButton({required this.detail});

  @override
  ConsumerState<_TrackButton> createState() => _TrackButtonState();
}

class _TrackButtonState extends ConsumerState<_TrackButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) => DetailPrimaryButton(
        label: 'Aggiungi al backlog',
        loading: _loading,
        onPressed: _add,
      );

  Future<void> _add() async {
    setState(() => _loading = true);
    try {
      await ref.read(trackedGamesProvider.notifier).addGame(widget.detail);
    } catch (_) {
      AppToast.show('Impossibile aggiungere "${widget.detail.name}"');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

/// Stato in libreria: il voto si assegna dalla lista Giochi, qui si legge.
class _TrackedStatus extends StatelessWidget {
  final TrackedGame game;
  const _TrackedStatus({required this.game});

  @override
  Widget build(BuildContext context) {
    final rating = game.userRating;
    final (icon, label, color) = switch (game.status) {
      MediaStatus.completed => (
          Icons.check_circle_rounded,
          rating == null
              ? 'Giocato'
              : 'Giocato · voto ${rating.toStringAsFixed(rating % 1 == 0 ? 0 : 1)}',
          AppColors.success
        ),
      MediaStatus.dropped => (
          Icons.flag_rounded,
          'Abbandonato',
          AppColors.failure
        ),
      _ => (Icons.bookmark_rounded, 'Nel backlog', AppColors.highlight),
    };
    return Semantics(
      label: 'Stato: $label',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.row),
          border: Border.all(color: color.withAlpha(110)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoveGameButton extends ConsumerStatefulWidget {
  final String title;
  final TrackedGame trackedGame;
  final VoidCallback? onRemoved;
  const _RemoveGameButton(
      {required this.title, required this.trackedGame, this.onRemoved});

  @override
  ConsumerState<_RemoveGameButton> createState() => _RemoveGameButtonState();
}

class _RemoveGameButtonState extends ConsumerState<_RemoveGameButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) =>
      DetailRemoveButton(loading: _loading, onPressed: _remove);

  Future<void> _remove() async {
    final confirmed = await confirmDetailRemoval(
      context,
      title: 'Rimuovi gioco?',
      message: 'Rimuoverai "${widget.title}" dalla tua libreria, '
          'insieme a stato e voto.',
    );
    if (!confirmed || !mounted) return;
    setState(() => _loading = true);
    try {
      await ref
          .read(trackedGamesProvider.notifier)
          .removeGame(widget.trackedGame.id);
      widget.onRemoved?.call();
    } catch (_) {
      AppToast.show('Impossibile rimuovere "${widget.title}"');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ── UI helpers ────────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DetailSectionTitle(title),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _ErrorBody extends ConsumerWidget {
  final int rawgId;
  final TrackedGame? trackedGame;
  const _ErrorBody({required this.rawgId, required this.trackedGame});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackedGame = this.trackedGame;
    return DetailErrorView(
      fallbackRoute: _fallbackRoute,
      title: trackedGame?.title,
      message: 'Impossibile caricare i dettagli del gioco. Controlla la '
          'connessione e la chiave RAWG, poi riprova.',
      onRetry: () {
        ref.invalidate(gameDetailProvider(rawgId));
        ref.invalidate(gameScreenshotsProvider(rawgId));
        ref.invalidate(gameTrailersProvider(rawgId));
      },
      extra: [
        if (trackedGame != null) ...[
          const SizedBox(height: 8),
          _RemoveGameButton(
            title: trackedGame.title,
            trackedGame: trackedGame,
            onRemoved: () {
              if (context.mounted) leaveDetail(context, _fallbackRoute);
            },
          ),
        ],
      ],
    );
  }
}
