import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/wp_service.dart';
import '../state/app_state.dart';
import 'wp_create_screen.dart';
import 'wp_site_screen.dart';

class WpToolkitScreen extends StatefulWidget {
  const WpToolkitScreen({super.key});

  @override
  State<WpToolkitScreen> createState() => _WpToolkitScreenState();
}

class _WpToolkitScreenState extends State<WpToolkitScreen> {
  WpToolkit? _toolkit;
  bool _loading = true;
  String? _error;
  String? _busyPath;

  WpService get _service => WpService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final toolkit = await _service.scan();
      if (!mounted) return;
      setState(() {
        _toolkit = toolkit;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _installCli() async {
    final state = context.read<AppState>();
    setState(() => _busyPath = '__cli__');
    final closed = await _progress(L10n.t('wp.installingCli'));
    try {
      final output = await _service.installCli();
      closed();
      await state.audit.log(
        'WP Toolkit: pasang WP-CLI',
        output,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('wp.cliInstalled'));
      await _load();
    } catch (e) {
      closed();
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busyPath = null);
    }
  }

  Future<void> _update(WpSite site) async {
    final state = context.read<AppState>();
    final ok = await confirmRisk(
      context,
      title: L10n.t('wp.updateTitle'),
      body: L10n.t('wp.updateBody', {'path': site.path}),
      confirmLabel: L10n.t('wp.updateAll'),
      destructive: false,
    );
    if (!ok || !mounted) return;
    setState(() => _busyPath = site.path);
    final closed = await _progress(L10n.t('wp.updating'));
    try {
      final output = await _service.updateAll(site);
      closed();
      await state.audit.log(
        'WP Toolkit: update ${site.path}',
        output,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('wp.updated'));
      await _load();
    } catch (e) {
      closed();
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busyPath = null);
    }
  }

  Future<void> _createSite() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const WpCreateScreen()),
    );
    if (created == true && mounted) await _load();
  }

  Future<void> _openSite(WpSite site) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WpSiteScreen(site: site)),
    );
    if (mounted) await _load();
  }

  Future<VoidCallback> _progress(String message) async {
    var closed = false;
    void close() {
      if (closed) return;
      closed = true;
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }

    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LinearProgressIndicator(minHeight: 4),
              const SizedBox(height: 14),
              Text(message),
              const SizedBox(height: 6),
              Text(
                L10n.t('store.sudoWait'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
    return close;
  }

  @override
  Widget build(BuildContext context) {
    final toolkit = _toolkit;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('wp.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: toolkit?.wpCli == true
          ? FloatingActionButton.extended(
              onPressed: _busyPath == null ? _createSite : null,
              icon: const Icon(Icons.add_business_rounded),
              label: Text(L10n.t('wp.newSite')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            PageHeader(
              eyebrow: 'wp-cli',
              title: L10n.t('wp.title'),
              subtitle: L10n.t('wp.subtitle'),
              icon: Icons.wordpress_rounded,
              accent: Palette.sky,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 5)
            else if (_error != null)
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(L10n.t('common.retry')),
                    ),
                  ],
                ),
              )
            else ...[
              if (toolkit != null && !toolkit.wpCli)
                SoftCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: Palette.tangerineDeep, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              L10n.t('wp.cliMissing'),
                              style: context.theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        L10n.t('wp.cliMissingBody'),
                        style: context.theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: _busyPath == null ? _installCli : null,
                        icon: _busyPath == '__cli__'
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.download_rounded),
                        label: Text(L10n.t('wp.installCli')),
                      ),
                    ],
                  ),
                ),
              if (toolkit == null || toolkit.sites.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.wordpress_rounded,
                          size: 38, color: Palette.sky),
                      const SizedBox(height: 10),
                      Text(
                        L10n.t('wp.empty'),
                        textAlign: TextAlign.center,
                        style: context.theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                )
              else
                for (final site in toolkit.sites) ...[
                  _WpCard(
                    site: site,
                    wpCli: toolkit.wpCli,
                    busy: _busyPath == site.path,
                    enabled: _busyPath == null,
                    onOpen: () => _openSite(site),
                    onUpdate: () => _update(site),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

class _WpCard extends StatelessWidget {
  const _WpCard({
    required this.site,
    required this.wpCli,
    required this.busy,
    required this.enabled,
    required this.onOpen,
    required this.onUpdate,
  });

  final WpSite site;
  final bool wpCli;
  final bool busy;
  final bool enabled;
  final VoidCallback onOpen;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(
                icon: Icons.wordpress_rounded,
                color: Palette.sky,
                size: 44,
                radius: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      site.path,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.theme.textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _Pill(
                          label: site.version.isEmpty
                              ? L10n.t('wp.unknownVersion')
                              : 'v${site.version}',
                          color: Palette.sky,
                        ),
                        _Pill(
                          label: L10n.t('wp.owner', {'owner': site.owner}),
                          color: Palette.pine,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  site.hasUpdates
                      ? L10n.t('wp.updates', {
                          'plugins': '${site.pluginUpdates}',
                          'themes': '${site.themeUpdates}',
                        })
                      : L10n.t('wp.noUpdates'),
                  style: context.theme.textTheme.bodySmall?.copyWith(
                    color: site.hasUpdates
                        ? Palette.tangerineDeep
                        : Palette.pine,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: enabled && wpCli ? onUpdate : null,
                child: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(L10n.t('wp.updateAll')),
              ),
            ],
          ),
          if (!wpCli) ...[
            const SizedBox(height: 4),
            Text(
              L10n.t('wp.needCli'),
              style: context.theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: context.textSoft,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
