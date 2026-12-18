import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/section_header_title.dart';
import '../../sync/presentation/sync_status_action.dart';
import 'widgets/settings_widgets.dart';

/// Pagina "Privacy e fonti dati", aperta dal tab Profilo: un riepilogo in tre
/// frasi e voci che mostrano il dettaglio solo quando vengono aperte.
class PrivacyInfoScreen extends StatelessWidget {
  const PrivacyInfoScreen({super.key});

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 4),
              child: Row(children: [
                IconButton(
                  tooltip: 'Indietro',
                  icon: const Icon(Icons.arrow_back_rounded,
                      color: AppColors.textPrimary),
                  onPressed: () => _back(context),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: const SectionHeaderTitle(
                        icon: Icons.verified_user_outlined, title: 'Privacy'),
                  ),
                ),
                const SyncStatusAction(),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 24 + bottom),
                children: [
                  const _Summary(),
                  const SizedBox(height: 20),
                  const SettingsSectionTitle('Fonti dati'),
                  const SettingsGroup(children: [
                    _InfoTile(
                      leading: ServiceBadge(
                          label: 'TMDB',
                          brandColor: AppColors.tmdb,
                          active: true),
                      title: 'TMDB',
                      subtitle: 'Film e serie',
                      body: 'Riceve ricerche, ID dei titoli e accesso TMDB, '
                          'in sola lettura. Progressi, voti e note non '
                          'vengono inviati.',
                    ),
                    _InfoTile(
                      leading: ServiceBadge(
                          label: 'AL', brandColor: _anilist, active: true),
                      title: 'AniList',
                      subtitle: 'Anime e orari di uscita',
                      body: 'Riceve ID e ricerche anime. Il collegamento con '
                          'TMDB passa da Yuna: stagioni ed episodi possono '
                          'differire dalle uscite ufficiali.',
                    ),
                    if (kEnableGames)
                      _InfoTile(
                        leading: ServiceBadge(
                            label: 'RAWG',
                            brandColor: AppColors.rawg,
                            active: true),
                        title: 'RAWG',
                        subtitle: 'Giochi, con la tua chiave',
                        body: 'Copertine e dettagli dei giochi, in sola '
                            'lettura. Immagini e trailer arrivano anche da '
                            'Steam.',
                      ),
                  ]),
                  const SizedBox(height: 20),
                  const SettingsSectionTitle('Sul telefono'),
                  const SettingsGroup(children: [
                    _InfoTile(
                      leading: SettingsIconBox(Icons.qr_code_2_rounded),
                      title: 'Trasferimento QR',
                      subtitle: 'Solo tra i tuoi dispositivi',
                      body: 'Il QR contiene i dati oppure la chiave di una '
                          'sessione Wi-Fi cifrata che scade in 5 minuti. '
                          'Mostralo solo a chi ti fidi. Passano stati, '
                          'progressi e voti; note e credenziali restano qui.',
                    ),
                    _InfoTile(
                      leading: SettingsIconBox(Icons.photo_camera_outlined),
                      title: 'Fotocamera e notifiche',
                      subtitle: 'Permessi usati',
                      body: 'La fotocamera legge i QR sul telefono: ML Kit '
                          'invia a Google solo dati diagnostici, mai le '
                          'immagini. Notifiche e widget possono mostrare '
                          'titoli a schermo bloccato.',
                    ),
                    _InfoTile(
                      leading: SettingsIconBox(Icons.delete_outline_rounded),
                      title: 'Cancellare i dati',
                      subtitle: 'Account e libreria',
                      body: 'Disconnettere un account toglie le credenziali e '
                          'tiene la libreria. Per cancellare tutto: '
                          'Impostazioni Android › App › ShowTracker › Spazio '
                          '› Cancella dati.',
                    ),
                  ]),
                  const SizedBox(height: 20),
                  const _Attribution(),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                        onPressed: () => showLicensePage(
                            context: context, applicationName: 'ShowTracker'),
                        child: const Text('Licenze open source')),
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

const _anilist = Color(0xFF02A9FF);

// ── In breve ──────────────────────────────────────────────────────────────────

class _Summary extends StatelessWidget {
  const _Summary();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'In breve',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.featured),
        ),
        child: const Column(children: [
          _Point(
              ok: true,
              text: 'Libreria, voti e note restano su questo telefono'),
          Divider(height: 1),
          _Point(
              ok: true, text: 'Nessuna pubblicità, nessun account ShowTracker'),
          Divider(height: 1),
          _Point(
              ok: false,
              text: 'I cataloghi online vedono il tuo IP e cosa cerchi'),
        ]),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.ok, required this.text});
  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.success : AppColors.highlight;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
              color: color.withValues(alpha: .16), shape: BoxShape.circle),
          child: Icon(ok ? Icons.check_rounded : Icons.priority_high_rounded,
              color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text,
              style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.3)),
        ),
      ]),
    );
  }
}

// ── Voce espandibile ──────────────────────────────────────────────────────────

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.body,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final String body;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      leading: leading,
      title: Text(title,
          style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      minTileHeight: 60,
      visualDensity: const VisualDensity(vertical: -2),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: AppColors.textSecondary,
      collapsedIconColor: AppColors.textSecondary,
      expandedAlignment: Alignment.centerLeft,
      childrenPadding: const EdgeInsets.fromLTRB(72, 0, 16, 14),
      children: [
        Text(body,
            style: const TextStyle(
                color: AppColors.muted, fontSize: 14, height: 1.45)),
      ],
    );
  }
}

// ── Attribuzioni richieste ────────────────────────────────────────────────────

class _Attribution extends StatelessWidget {
  const _Attribution();

  static const _style =
      TextStyle(color: AppColors.textSecondary, fontSize: 12, height: 1.4);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              'This product uses the TMDB API but is not endorsed or '
              'certified by TMDB.',
              style: _style),
          if (kEnableGames) ...[
            const SizedBox(height: 6),
            Semantics(
              link: true,
              child: InkWell(
                onTap: () => launchUrl(Uri.parse('https://rawg.io/'),
                    mode: LaunchMode.externalApplication),
                child: const Text.rich(
                  TextSpan(
                      text: 'Video game data and information are sourced '
                          'from ',
                      children: [
                        TextSpan(
                            text: 'RAWG',
                            style: TextStyle(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w700)),
                        TextSpan(text: '.'),
                      ]),
                  style: _style,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
