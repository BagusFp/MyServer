import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/wp_service.dart';
import '../state/app_state.dart';

class WpSiteScreen extends StatefulWidget {
  const WpSiteScreen({super.key, required this.site});

  final WpSite site;

  @override
  State<WpSiteScreen> createState() => _WpSiteScreenState();
}

class _WpSiteScreenState extends State<WpSiteScreen> {
  List<WpItem> _plugins = const [];
  List<WpItem> _themes = const [];
  bool _maintenance = false;
  bool _loading = true;
  String? _error;
  String? _busy;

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
      final results = await Future.wait<Object>([
        _service.plugins(widget.site),
        _service.themes(widget.site),
        _service.maintenanceActive(widget.site),
      ]);
      if (!mounted) return;
      setState(() {
        _plugins = results[0] as List<WpItem>;
        _themes = results[1] as List<WpItem>;
        _maintenance = results[2] as bool;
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

  Future<void> _toggleMaintenance(bool value) async {
    final state = context.read<AppState>();
    setState(() => _busy = '__maintenance__');
    try {
      await _service.setMaintenance(widget.site, value);
      await state.audit.log(
        'WP: maintenance ${value ? 'on' : 'off'} ${widget.site.path}',
        '',
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      setState(() => _maintenance = value);
      snack(
        context,
        L10n.t(value ? 'wp.maintenanceOn' : 'wp.maintenanceOff'),
      );
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _update(WpItem item) async {
    final state = context.read<AppState>();
    setState(() => _busy = '${item.type}:${item.name}');
    try {
      final output = await _service.updateItem(widget.site, item);
      await state.audit.log(
        'WP: update ${item.type} ${item.name}',
        output,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('wp.itemUpdated', {'name': item.name}));
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.site.path.split('/').where((p) => p.isNotEmpty).last,
        ),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading || _busy != null ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            PageHeader(
              eyebrow: widget.site.version.isEmpty
                  ? 'wordpress'
                  : 'WordPress ${widget.site.version}',
              title: widget.site.path,
              subtitle: L10n.t('wp.details'),
              icon: Icons.wordpress_rounded,
              accent: Palette.sky,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 6)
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
              SoftCard(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    const IconBadge(
                      icon: Icons.construction_rounded,
                      color: Palette.tangerineDeep,
                      size: 40,
                      radius: 13,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            L10n.t('wp.maintenance'),
                            style: context.theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            L10n.t('wp.maintenanceSub'),
                            style: context.theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (_busy == '__maintenance__')
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      Switch.adaptive(
                        value: _maintenance,
                        onChanged: _busy == null ? _toggleMaintenance : null,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _section(
                title: L10n.t('wp.plugins'),
                items: _plugins,
                empty: L10n.t('wp.noPlugins'),
              ),
              const SizedBox(height: 20),
              _section(
                title: L10n.t('wp.themes'),
                items: _themes,
                empty: L10n.t('wp.noThemes'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required List<WpItem> items,
    required String empty,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          subtitle: '${items.length}',
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Text(empty, style: context.theme.textTheme.bodySmall),
          )
        else
          for (final item in items) ...[
            _ItemRow(
              item: item,
              busy: _busy == '${item.type}:${item.name}',
              enabled: _busy == null,
              onUpdate: () => _update(item),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.busy,
    required this.enabled,
    required this.onUpdate,
  });

  final WpItem item;
  final bool busy;
  final bool enabled;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          IconBadge(
            icon: item.type == 'theme'
                ? Icons.palette_rounded
                : Icons.extension_rounded,
            color: item.hasUpdate ? Palette.tangerineDeep : Palette.pine,
            size: 38,
            radius: 12,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!item.active) ...[
                      const SizedBox(width: 6),
                      Text(
                        L10n.t('wp.inactive'),
                        style: context.theme.textTheme.bodySmall?.copyWith(
                          fontSize: 9.5,
                          color: context.textSoft,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.hasUpdate
                      ? '${item.version} → ${item.updateVersion}'
                      : item.version,
                  style: context.theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: item.hasUpdate
                        ? Palette.tangerineDeep
                        : context.textSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(10),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (item.hasUpdate)
            FilledButton.tonal(
              onPressed: enabled ? onUpdate : null,
              child: Text(
                L10n.t('wp.updateOne'),
                style: const TextStyle(fontSize: 11.5),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                L10n.t('wp.upToDate'),
                style: context.theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  color: Palette.pine,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
