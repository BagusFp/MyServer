import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'webview_screen.dart';

class WebAppsScreen extends StatefulWidget {
  const WebAppsScreen({super.key});

  @override
  State<WebAppsScreen> createState() => _WebAppsScreenState();
}

class _WebAppsScreenState extends State<WebAppsScreen> {
  Future<void> _refresh() =>
      context.read<AppState>().refreshWebApps(showSpinner: true);

  Future<void> _openApp(WebAppDef app) async {
    if (!app.isTunneled && app.url.isNotEmpty) {
      final uri = Uri.tryParse(app.url);
      if (uri != null) {
        try {
          final opened = await launchUrl(
            uri,
            mode: LaunchMode.inAppBrowserView,
          );
          if (opened) return;
        } catch (_) {}
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => WebViewScreen(app: app)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final apps = state.webApps;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    L10n.t('webapps.title'),
                    style: context.theme.textTheme.displaySmall,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: state.webAppsRefreshing ? null : _refresh,
                  tooltip: L10n.t('webapps.refresh'),
                  icon: state.webAppsRefreshing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              L10n.t('webapps.subtitle'),
              style:
                  context.theme.textTheme.bodyMedium?.copyWith(color: context.textSoft),
            ),
            const SizedBox(height: 14),
            _LivePill(
              count: apps.length,
              refreshing: state.webAppsRefreshing,
            ),
            const SizedBox(height: 18),
            for (final app in apps)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: SoftCard(
                  onTap: () => _openApp(app),
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor:
                            colorFor(app.iconKey).withValues(alpha: 0.16),
                        child: Icon(iconFor(app.iconKey),
                            color: colorFor(app.iconKey), size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(app.name,
                                style: context.theme.textTheme.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              _subtitle(app),
                              style: context.theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              app.isTunneled
                                  ? L10n.t('webapps.tunnel', {
                                      'host': app.remoteHost,
                                      'port': '${app.remotePort}',
                                    })
                                  : app.url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.theme.textTheme.bodySmall?.copyWith(
                                color: Palette.tangerineDeep,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            if (apps.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.travel_explore_rounded,
                        size: 36, color: Palette.tangerineDeep),
                    const SizedBox(height: 10),
                    Text(
                      L10n.t('webapps.empty'),
                      textAlign: TextAlign.center,
                      style: context.theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: state.webAppsRefreshing ? null : _refresh,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(L10n.t('webapps.refresh')),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _subtitle(WebAppDef app) {
    if (app.sourceKey.isEmpty) return app.description;
    if (app.sourceKey == 'port') return L10n.t('webapps.source.port');
    final key = 'webapps.source.${app.sourceKey}';
    final label = L10n.t(key);
    if (label == key) return app.description;
    return L10n.t('webapps.detected', {'source': label});
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill({required this.count, required this.refreshing});

  final int count;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final seconds = AppState.webAppsRefreshInterval.inSeconds;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Palette.mint.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Palette.pine,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                L10n.t('webapps.live'),
                style: context.theme.textTheme.labelSmall?.copyWith(
                  color: Palette.pine,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        Text(
          refreshing
              ? L10n.t('webapps.scanning')
              : '${L10n.t('webapps.count', {'count': '$count'})} • '
                  '${L10n.t('webapps.auto', {'seconds': '$seconds'})}',
          style: context.theme.textTheme.bodySmall?.copyWith(
            color: context.textSoft,
          ),
        ),
      ],
    );
  }
}
