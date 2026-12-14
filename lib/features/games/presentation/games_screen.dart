import '../../../core/widgets/library_tabs.dart';
import '../../sync/presentation/sync_status_action.dart';
import 'dart:convert';

import '../../../core/widgets/media_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/rawg_auth_state.dart';
import '../../../core/services/app_toast.dart';

import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/library_header_link.dart';
import '../../../core/widgets/library_media_card.dart';
import '../../../core/widgets/release_timeline.dart';
import '../providers/games_providers.dart';

// ── Helpers ───────────────────────────────────────────────────────────────────

List<String> _decodePlatforms(String? json) {
  if (json == null) return [];
  try {
    return (jsonDecode(json) as List<dynamic>).cast<String>();
  } catch (_) {
    return [];
  }
}

// ── Screen ────────────────────────────────────────────────────────────────────

class GamesScreen extends ConsumerWidget {
  const GamesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawgStateAsync = ref.watch(rawgAuthControllerProvider);
    final isUnauthenticated = rawgStateAsync.value is RawgUnauthenticated;

    if (rawgStateAsync.isLoading) {
      return Scaffold(
          appBar: AppBar(actions: const [SyncStatusAction()]),
          body: const Center(child: CircularProgressIndicator()));
    }

    if (isUnauthenticated) {
      return const _RawgEmptyShell();
    }

    final gamesAsync = ref.watch(trackedGamesProvider);
    final totalCount = gamesAsync.value?.length ?? 0;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _GamesHeader(totalCount: totalCount),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: LibraryTabs(labels: ['Backlog', 'In Uscita', 'Giocati']),
              ),
              const Expanded(
                child: TabBarView(
                  children: [
                    _BacklogTab(),
                    _InUscitaTab(),
                    _GiocatiTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── RAWG Empty Shell ──────────────────────────────────────────────────────────

class _RawgEmptyShell extends ConsumerStatefulWidget {
  const _RawgEmptyShell();

  @override
  ConsumerState<_RawgEmptyShell> createState() => _RawgEmptyShellState();
}

class _RawgEmptyShellState extends ConsumerState<_RawgEmptyShell> {
  final _controller = TextEditingController();
  bool _saving = false;

  Future<void> _save() async {
    final key = _controller.text.trim();
    if (_saving || key.isEmpty) return;
    final notifier = ref.read(rawgAuthControllerProvider.notifier);
    setState(() => _saving = true);
    try {
      await notifier.loginWithKey(key);
    } catch (_) {
      AppToast.show('Salvataggio della chiave non riuscito. Riprova.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [SyncStatusAction()]),
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.videogame_asset_outlined,
                size: 80,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 24),
              const Text(
                'Modulo Videogiochi',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Inserisci una RAWG API Key per sbloccare la ricerca e il tracciamento dei videogiochi.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 15,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _controller,
                enabled: !_saving,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 512,
                decoration: const InputDecoration(
                  hintText: 'La tua RAWG API Key',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => launchUrl(
                      Uri.parse('https://rawg.io/apidocs'),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Documentazione RAWG'),
                ),
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.shadow,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Salva e Attiva',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _GamesHeader extends StatelessWidget {
  final int totalCount;
  const _GamesHeader({required this.totalCount});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: LibraryHeaderLink(
            icon: Icons.videogame_asset_outlined,
            title: 'Giochi',
            tooltip: 'Vai ai miei giochi',
            onTap: () => context.push('/games/list'),
            subtitle: Text('$totalCount',
                semanticsLabel: '$totalCount titoli in libreria',
                style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 18)),
          ),
        ),
        const SyncStatusAction(),
        LibrarySearchButton(
          onPressed: () => context.go('/search?filter=game'),
          tooltip: 'Cerca giochi',
        ),
      ],
    );
  }
}

// ── Tab Backlog ───────────────────────────────────────────────────────────────

class _BacklogTab extends ConsumerStatefulWidget {
  const _BacklogTab();

  @override
  ConsumerState<_BacklogTab> createState() => _BacklogTabState();
}

class _BacklogTabState extends ConsumerState<_BacklogTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final gamesAsync = ref.watch(trackedGamesProvider);

    return gamesAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (e, _) => _ErrorView(message: e.toString()),
      data: (games) {
        final now = DateTime.now();
        final backlog = games
            .where((g) =>
                g.status == MediaStatus.planToWatch &&
                g.releaseDate != null &&
                !g.releaseDate!.isAfter(now))
            .toList();

        if (backlog.isEmpty) return const _EmptyBacklog();
        final indices = {
          for (final (index, item) in backlog.indexed) ValueKey(item.id): index,
        };

        return CustomScrollView(
          slivers: [
            const SliverPadding(padding: EdgeInsets.only(top: 12)),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _GameCard(
                  key: ValueKey(backlog[index].id),
                  game: backlog[index],
                  featured: index == 0,
                  sectionStart: index == 1,
                ),
                childCount: backlog.length,
                findChildIndexCallback: (key) => indices[key],
              ),
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        );
      },
    );
  }
}

// ── Tab In Uscita ─────────────────────────────────────────────────────────────

class _InUscitaTab extends ConsumerStatefulWidget {
  const _InUscitaTab();

  @override
  ConsumerState<_InUscitaTab> createState() => _InUscitaTabState();
}

class _InUscitaTabState extends ConsumerState<_InUscitaTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final gamesAsync = ref.watch(trackedGamesProvider);

    return gamesAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (e, _) => _ErrorView(message: e.toString()),
      data: (games) {
        // In Uscita: planToWatch con data futura o TBA
        final now = DateTime.now();
        final upcoming = games
            .where((game) =>
                game.status == MediaStatus.planToWatch &&
                (game.releaseDate == null || game.releaseDate!.isAfter(now)))
            .toList()
          ..sort((a, b) {
            if (a.releaseDate == null && b.releaseDate == null) return 0;
            if (a.releaseDate == null) return 1; // TBA in fondo
            if (b.releaseDate == null) return -1;
            return a.releaseDate!.compareTo(b.releaseDate!);
          });

        if (upcoming.isEmpty) return const _EmptyInUscita();

        return ReleaseTimeline(
          items: upcoming,
          now: now,
          dateFor: (game) => game.releaseDate,
          keyFor: (game) => ValueKey(game.id),
          cardBuilder: (context, game) {
            final platforms = _decodePlatforms(game.platforms);
            return LibraryMediaCard(
              title: game.title,
              thumbnail: _Cover(url: game.coverUrl),
              upcoming: true,
              margin: EdgeInsets.zero,
              onTap: () => context.push('/games/detail/${game.rawgId}'),
              details:
                  platforms.isEmpty ? null : _GameBadges(platforms: platforms),
            );
          },
        );
      },
    );
  }
}

// ── Tab Giocati ───────────────────────────────────────────────────────────────

class _GiocatiTab extends ConsumerStatefulWidget {
  const _GiocatiTab();

  @override
  ConsumerState<_GiocatiTab> createState() => _GiocatiTabState();
}

class _GiocatiTabState extends ConsumerState<_GiocatiTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final gamesAsync = ref.watch(trackedGamesProvider);

    return gamesAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (e, _) => _ErrorView(message: e.toString()),
      data: (games) {
        final played =
            games.where((g) => g.status == MediaStatus.completed).toList();
        final dropped =
            games.where((g) => g.status == MediaStatus.dropped).toList();

        if (played.isEmpty && dropped.isEmpty) {
          return const _EmptyGiocati();
        }

        // Costruiamo una lista mista con section headers
        final items = <_ListItem>[];
        if (played.isNotEmpty) {
          items.add(_SectionItem('Completati (${played.length})'));
          items.addAll(played.map(_GameItem.new));
        }
        if (dropped.isNotEmpty) {
          items.add(_SectionItem(
            'Abbandonati (${dropped.length})',
            topMargin: played.isNotEmpty,
          ));
          items.addAll(dropped.map(_GameItem.new));
        }

        final indices = {
          for (final (index, item) in items.indexed)
            if (item is _GameItem) ValueKey(item.game.id): index,
        };

        return Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(top: 12, bottom: 24),
                itemCount: items.length,
                findChildIndexCallback: (key) => indices[key],
                itemBuilder: (_, i) {
                  final item = items[i];
                  if (item is _SectionItem) {
                    final isCompletati = item.title.startsWith('Completati');
                    final color =
                        isCompletati ? AppColors.success : AppColors.failure;
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                          20, item.topMargin ? 16 : 12, 20, 8),
                      child: Container(
                        decoration: BoxDecoration(
                          border:
                              Border(left: BorderSide(color: color, width: 4)),
                        ),
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          item.title,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    );
                  }
                  return _GameCard(
                    key: ValueKey((item as _GameItem).game.id),
                    game: item.game,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ── Lista items (sealed union) ────────────────────────────────────────────────

abstract class _ListItem {}

class _SectionItem extends _ListItem {
  final String title;
  final bool topMargin;
  _SectionItem(this.title, {this.topMargin = false});
}

class _GameItem extends _ListItem {
  final TrackedGame game;
  _GameItem(this.game);
}

// ── GameCard (Backlog e Giocati) ──────────────────────────────────────────────

class _GameCard extends ConsumerStatefulWidget {
  final TrackedGame game;
  const _GameCard(
      {super.key,
      required this.game,
      this.featured = false,
      this.sectionStart = false});
  final bool featured, sectionStart;

  @override
  ConsumerState<_GameCard> createState() => _GameCardState();
}

class _GameCardState extends ConsumerState<_GameCard> {
  bool _loading = false;

  Future<void> _onActionTap() async {
    final game = widget.game;
    if (game.status == MediaStatus.completed ||
        game.status == MediaStatus.dropped) {
      // Reset al backlog
      setState(() => _loading = true);
      try {
        await ref.read(trackedGamesProvider.notifier).resetToBacklog(game.id);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    } else {
      // Apri modal voto
      if (!mounted) return;
      await _showRatingSheet(context, game);
    }
  }

  Future<void> _showRatingSheet(BuildContext context, TrackedGame game) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RatingSheet(
        gameName: game.title,
        onConfirm: (rating) async {
          Navigator.of(context).pop();
          setState(() => _loading = true);
          try {
            await ref
                .read(trackedGamesProvider.notifier)
                .markPlayed(game.id, rating);
          } finally {
            if (mounted) setState(() => _loading = false);
          }
        },
        onFold: () async {
          Navigator.of(context).pop();
          setState(() => _loading = true);
          try {
            await ref.read(trackedGamesProvider.notifier).markFolded(game.id);
          } finally {
            if (mounted) setState(() => _loading = false);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final platforms = _decodePlatforms(game.platforms);
    final releaseYear = game.releaseDate?.year;
    return LibraryMediaCard(
        kicker: widget.featured ? 'BACKLOG' : null,
        section: widget.sectionStart ? 'Da giocare' : null,
        title: game.title,
        thumbnail: _Cover(url: game.coverUrl),
        onTap: () => context.push('/games/detail/${game.rawgId}'),
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (platforms.isNotEmpty || releaseYear != null) ...[
              _GameBadges(platforms: platforms, year: releaseYear),
              const SizedBox(height: 6),
            ],
            _RatingRow(game: game),
          ],
        ),
        action: MediaCheck(
            featured: widget.featured,
            label: game.status == MediaStatus.completed ||
                    game.status == MediaStatus.dropped
                ? 'Ripristina nel backlog e cancella il voto'
                : 'Valuta o abbandona',
            busy: _loading,
            done: game.status == MediaStatus.completed,
            dropped: game.status == MediaStatus.dropped,
            onTap: _onActionTap));
  }
}

class _GameBadges extends StatelessWidget {
  final List<String> platforms;
  final int? year;

  const _GameBadges({required this.platforms, this.year});

  static String _shortName(String platform) => switch (platform) {
        'PlayStation 5' => 'PS5',
        'PlayStation 4' => 'PS4',
        'PlayStation 3' => 'PS3',
        'Xbox Series S/X' || 'Xbox Series X/S' => 'Xbox X|S',
        'Nintendo Switch' => 'Switch',
        'Nintendo Switch 2' => 'Switch 2',
        _ => platform,
      };

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 5,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (year != null) MediaBadge('$year'),
          for (final platform in platforms.take(2))
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  _shortName(platform),
                  semanticsLabel: platform,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 11),
                ),
              ),
            ),
        ],
      );
}

class _RatingRow extends StatelessWidget {
  final TrackedGame game;
  const _RatingRow({required this.game});

  @override
  Widget build(BuildContext context) {
    final isPlayed = game.status == MediaStatus.completed;
    final isDropped = game.status == MediaStatus.dropped;
    final personalRating = game.userRating;
    final average = game.voteAverage;
    final playtime = game.playtime;
    final showPersonalRating = isPlayed && personalRating != null;
    final showAverage =
        average != null && (showPersonalRating || isDropped || average > 0);

    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        if (showPersonalRating)
          _metric(Icons.star, '${personalRating.toStringAsFixed(1)}/10',
              AppColors.accent),
        if (isDropped) _metric(Icons.flag, 'Abbandonato', AppColors.failure),
        if (showAverage)
          _metric(Icons.star_border, '${average.toStringAsFixed(1)}/10',
              AppColors.textSecondary),
        if (!showPersonalRating &&
            !isDropped &&
            playtime != null &&
            playtime > 0)
          _metric(
              Icons.timer_outlined, '~$playtime h', AppColors.textSecondary),
      ],
    );
  }

  Widget _metric(IconData icon, String label, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight:
                    color == AppColors.textSecondary ? null : FontWeight.w600,
              ),
            ),
          ),
        ],
      );
}

// ── Cover ─────────────────────────────────────────────────────────────────────

class _Cover extends StatelessWidget {
  final String? url;
  const _Cover({this.url});

  @override
  Widget build(BuildContext context) {
    final imageUrl = url;
    return imageUrl == null
        ? const _CoverFallback()
        : MediaImage(
            imageUrl: imageUrl,
            fit: BoxFit.cover,
            placeholder: (_, __) => const ColoredBox(color: AppColors.divider),
            errorWidget: (_, __, ___) => const _CoverFallback(),
          );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback();

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: AppColors.divider,
        child: Center(
          child: Icon(Icons.videogame_asset,
              color: AppColors.textSecondary, size: 24),
        ),
      );
}

// ── Rating Bottom Sheet ───────────────────────────────────────────────────────

class _RatingSheet extends StatefulWidget {
  final String gameName;
  final void Function(double rating) onConfirm;
  final VoidCallback onFold;

  const _RatingSheet({
    required this.gameName,
    required this.onConfirm,
    required this.onFold,
  });

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  int? _base;
  bool _half = false;

  double? get _effectiveRating {
    if (_base == null) return null;
    if (_half && _base! < 10) return _base! + 0.5;
    return _base!.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).padding.bottom;

    return SingleChildScrollView(
        child: Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomPad + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),

          // Titolo
          const Text(
            'Quanto ti è piaciuto?',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.gameName,
            style:
                const TextStyle(color: AppColors.textSecondary, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // Griglia 1–10
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: List.generate(10, (i) {
              final n = i + 1;
              final selected = _base == n;
              return GestureDetector(
                onTap: () => setState(() {
                  _base = n;
                  _half = false;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  constraints:
                      const BoxConstraints(minWidth: 52, minHeight: 52),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.accent : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? AppColors.accent : AppColors.divider,
                    ),
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      '$n',
                      style: TextStyle(
                        color: selected
                            ? AppColors.shadow
                            : AppColors.textSecondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),

          // Toggle mezzo punto
          if (_base != null) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _HalfToggle(
                  label: '$_base',
                  active: !_half,
                  onTap: () => setState(() => _half = false),
                ),
                if (_base! < 10) ...[
                  const SizedBox(width: 12),
                  _HalfToggle(
                    label: '${_base! + 0.5}',
                    active: _half,
                    onTap: () => setState(() => _half = true),
                  ),
                ],
              ],
            ),
          ] else
            const SizedBox(height: 14),

          const SizedBox(height: 16),

          OutlinedButton.icon(
            onPressed: widget.onFold,
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Ho abbandonato il gioco'),
            style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.failure,
                minimumSize: const Size(double.infinity, 48),
                side: BorderSide(color: AppColors.failure.withAlpha(100))),
          ),

          const SizedBox(height: 12),

          // Annulla / Conferma
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.divider),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Annulla'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _effectiveRating != null
                      ? () => widget.onConfirm(_effectiveRating!)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    disabledBackgroundColor: AppColors.accent.withAlpha(80),
                    foregroundColor: AppColors.shadow,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Conferma',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ));
  }
}

class _HalfToggle extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _HalfToggle(
      {required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.accent : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border:
              Border.all(color: active ? AppColors.accent : AppColors.divider),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? AppColors.shadow : AppColors.textSecondary,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}

// ── Empty states ──────────────────────────────────────────────────────────────

class _EmptyBacklog extends StatelessWidget {
  const _EmptyBacklog();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videogame_asset_outlined,
                size: 64, color: AppColors.textSecondary),
            const SizedBox(height: 16),
            const Text(
              'Backlog vuoto',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cerca un gioco e aggiungilo\nal tuo backlog.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.go('/search?filter=game'),
              icon: const Icon(Icons.search),
              label: const Text('Cerca Giochi'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.shadow,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyInUscita extends StatelessWidget {
  const _EmptyInUscita();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_outlined,
                size: 64, color: AppColors.textSecondary),
            SizedBox(height: 16),
            Text(
              'Nessun gioco in uscita',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'I giochi non ancora usciti che\naggiungi al backlog appariranno qui.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyGiocati extends StatelessWidget {
  const _EmptyGiocati();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline,
                size: 64, color: AppColors.textSecondary),
            SizedBox(height: 16),
            Text(
              'Nessun gioco completato',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Segna un gioco come completato\no abbandonato per vederlo qui.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  const _ErrorView({required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Errore:\n$message',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.failure),
          ),
        ),
      );
}
