import '../../sync/presentation/sync_status_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/section_header_title.dart';
import '../../games/providers/games_providers.dart';
import '../../movies/providers/movies_providers.dart';
import '../../series/providers/series_providers.dart';
import '../../update/presentation/app_update_section.dart';
import '../../update/providers/update_providers.dart';
import 'rawg_account_section.dart';
import 'tmdb_account_section.dart';
import 'widgets/settings_widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showsCount = ref.watch(trackedShowsProvider).value?.length ?? 0;
    final moviesCount = ref.watch(trackedMoviesProvider).value?.length ?? 0;
    final gamesCount =
        kEnableGames ? ref.watch(trackedGamesProvider).value?.length ?? 0 : 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header ────────────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _ProfileHeader(),
            ),

            // ── Content ───────────────────────────────────────────────
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        if (showsCount + moviesCount + gamesCount == 0)
                          const Text('Nessun titolo nella libreria',
                              style: TextStyle(color: AppColors.muted))
                        else
                          _CollectionBanner(counts: [
                            (Icons.live_tv_outlined, showsCount, 'Serie'),
                            (Icons.movie_outlined, moviesCount, 'Film'),
                            if (kEnableGames)
                              (
                                Icons.videogame_asset_outlined,
                                gamesCount,
                                'Giochi'
                              )
                          ]),
                        const SizedBox(height: 16),
                        const SettingsSectionTitle('Account'),
                        const SettingsGroup(
                          children: [
                            TmdbAccountTile(),
                            if (kEnableGames) RawgAccountTile(),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const SettingsSectionTitle('App'),
                        SettingsGroup(
                          children: [
                            SettingsTile(
                              leading:
                                  const SettingsIconBox(Icons.qr_code_scanner),
                              title: 'Trasferimento / Sync',
                              subtitle: 'Sincronizza lo storico via QR Code',
                              onTap: () => context.push('/sync'),
                            ),
                            const AppUpdateTile(),
                            SettingsTile(
                              leading:
                                  const SettingsIconBox(Icons.shield_outlined),
                              title: 'Privacy e fonti dati',
                              subtitle: kEnableGames
                                  ? 'Come usiamo TMDB, AniList e RAWG'
                                  : 'Come usiamo TMDB e AniList',
                              onTap: () => context.push('/privacy'),
                            ),
                          ],
                        ),
                      ]),
                    ),
                  ),
                  // Occupa lo spazio rimasto: il footer sta in fondo allo
                  // schermo se il contenuto è corto, e scorre se è lungo.
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: _Footer(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
            child: Semantics(
                header: true,
                child: const SectionHeaderTitle(
                    icon: Icons.person_outline, title: 'Profilo'))),
        const SyncStatusAction(),
      ],
    );
  }
}

// ── Footer ────────────────────────────────────────────────────────────────────

class _Footer extends ConsumerWidget {
  const _Footer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(packageInfoProvider).whenOrNull(
          data: (info) => info.version,
        );

    return Text(
      version != null ? 'ShowTracker · v$version' : 'ShowTracker',
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _CollectionBanner extends StatelessWidget {
  const _CollectionBanner({required this.counts});
  final List<(IconData, int, String)> counts;
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: CustomPaint(
          painter: const _Ridges(),
          child: Container(
              decoration: BoxDecoration(
                  border: Border.all(color: AppColors.divider),
                  borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.fromLTRB(10, 30, 10, 14),
              child: LayoutBuilder(builder: (context, box) {
                final width = box.maxWidth / counts.length;
                final stacked =
                    width < MediaQuery.textScalerOf(context).scale(64);
                return Wrap(runSpacing: 16, children: [
                  for (final (icon, count, label) in counts)
                    SizedBox(
                        width: stacked ? box.maxWidth : width,
                        child: Semantics(
                            container: true,
                            label: '$count $label',
                            excludeSemantics: true,
                            child: Flex(
                                direction:
                                    stacked ? Axis.horizontal : Axis.vertical,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  icon == Icons.live_tv_outlined
                                      ? const SeriesSymbol(
                                          size: 24, color: AppColors.highlight)
                                      : Icon(icon,
                                          color: AppColors.highlight, size: 26),
                                  const SizedBox(width: 10, height: 2),
                                  // Riga ridotta, mai tagliata, se il terzo
                                  // di larghezza non basta.
                                  FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.baseline,
                                          textBaseline: TextBaseline.alphabetic,
                                          children: [
                                            Text('$count',
                                                style: const TextStyle(
                                                    color:
                                                        AppColors.textPrimary,
                                                    fontSize: 24,
                                                    fontWeight:
                                                        FontWeight.w800)),
                                            const SizedBox(width: 6),
                                            Text(label,
                                                style: const TextStyle(
                                                    color: AppColors.muted,
                                                    fontSize: 14)),
                                          ])),
                                ])))
                ]);
              }))));
}

class _Ridges extends CustomPainter {
  const _Ridges();
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.accent, AppColors.selected, AppColors.surface],
              stops: [0, .4, .7]).createShader(bounds));
    for (final (layer, points) in const [
      [0.2, 0.12, 0.18, 0.10, 0.16, 0.08, 0.14, 0.05, 0.13, 0.09, 0.17],
      [0.11, 0.19, 0.13, 0.21, 0.22, 0.14, 0.18, 0.23, 0.14, 0.20, 0.15],
      [0.22, 0.17, 0.26, 0.20, 0.27, 0.24, 0.19, 0.25, 0.21, 0.27, 0.24],
    ].indexed) {
      final path = Path()..moveTo(0, size.height);
      for (final (index, h) in points.indexed) {
        path.lineTo(size.width * index / (points.length - 1), h * 170);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
          path, Paint()..color = AppColors.ink.withAlpha(90 + layer * 30));
    }
  }

  @override
  bool shouldRepaint(_Ridges oldDelegate) => false;
}
