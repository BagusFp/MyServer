import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/nginx_service.dart';
import '../state/app_state.dart';

class NginxSitesScreen extends StatefulWidget {
  const NginxSitesScreen({super.key});

  @override
  State<NginxSitesScreen> createState() => _NginxSitesScreenState();
}

class _NginxSitesScreenState extends State<NginxSitesScreen> {
  List<NginxSite> _sites = const [];
  bool _loading = true;
  bool _available = true;
  String? _error;
  String? _busy;

  NginxService get _service => NginxService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final available = await _service.available();
      if (!available) {
        if (!mounted) return;
        setState(() {
          _available = false;
          _sites = const [];
          _loading = false;
        });
        return;
      }
      final sites = await _service.sites();
      if (!mounted) return;
      setState(() {
        _available = true;
        _sites = sites;
        _loading = false;
      });
      state.audit.log(
        'Nginx: muat daftar vhost',
        '${sites.length} situs',
        server: state.serverKey,
        risk: 'safe',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _reload() async {
    final state = context.read<AppState>();
    setState(() => _busy = '__reload__');
    try {
      final output = await _service.reload();
      await state.audit.log(
        'Nginx: reload',
        output,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('nginx.reloaded'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(
        context,
        '${L10n.t('nginx.reloadTest')}\n$e',
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _toggle(NginxSite site, bool value) async {
    if (!site.managed) {
      snack(context, L10n.t('nginx.managedNote'));
      return;
    }
    final ok = await confirmRisk(
      context,
      title: L10n.t(
        value ? 'nginx.enableTitle' : 'nginx.disableTitle',
      ),
      body: L10n.t('nginx.toggleBody', {
        'name': site.displayName,
        'action': L10n.t(
          value ? 'nginx.enableWord' : 'nginx.disableWord',
        ),
      }),
      confirmLabel: value
          ? L10n.t('nginx.enabled')
          : L10n.t('nginx.disabled'),
      destructive: !value,
    );
    if (!ok || !mounted) return;
    final state = context.read<AppState>();
    setState(() => _busy = site.path);
    try {
      await _service.setEnabled(site, value);
      await _service.reload();
      await state.audit.log(
        'Nginx: ${value ? 'aktifkan' : 'nonaktifkan'} ${site.displayName}',
        site.path,
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
      await _load();
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _delete(NginxSite site) async {
    if (!site.managed) {
      snack(context, L10n.t('nginx.managedNote'));
      return;
    }
    final ok = await confirmRisk(
      context,
      title: L10n.t('nginx.deleteTitle'),
      body: L10n.t('nginx.deleteBody', {'name': site.displayName}),
      confirmLabel: L10n.t('common.delete'),
    );
    if (!ok || !mounted) return;
    final state = context.read<AppState>();
    setState(() => _busy = site.path);
    try {
      await _service.delete(site);
      await _service.reload();
      await state.audit.log(
        'Nginx: hapus ${site.displayName}',
        site.path,
        server: state.serverKey,
        risk: 'danger',
      );
      if (!mounted) return;
      snack(context, L10n.t('nginx.deleted', {'name': site.displayName}));
      await _load();
    } catch (e) {
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
      await _load();
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _add() async {
    final result = await showModalBottomSheet<(String, String, bool)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddSiteSheet(),
    );
    if (result == null || !mounted) return;
    final state = context.read<AppState>();
    setState(() => _busy = '__add__');
    try {
      await _service.addProxySite(
        domain: result.$1,
        upstream: result.$2,
        websocket: result.$3,
      );
      await state.audit.log(
        'Nginx: tambah ${result.$1} → ${result.$2}',
        'vhost baru',
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(context, L10n.t('nginx.created', {'domain': result.$1}));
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
        title: Text(L10n.t('nginx.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('nginx.reload'),
            onPressed: _busy == null ? _reload : null,
            icon: _busy == '__reload__'
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: _available
          ? FloatingActionButton.extended(
              onPressed: _busy == null ? _add : null,
              icon: const Icon(Icons.add_link_rounded),
              label: Text(L10n.t('nginx.add')),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            PageHeader(
              eyebrow: 'nginx -T',
              title: L10n.t('nginx.title'),
              subtitle: L10n.t('nginx.subtitle'),
              icon: Icons.dns_rounded,
              accent: Palette.pine,
            ),
            const SizedBox(height: 12),
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 18, color: Palette.sky),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      L10n.t('nginx.managedNote'),
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _loading
                  ? const SkeletonCard(key: ValueKey('loading'), lines: 5)
                  : _error != null
                      ? SoftCard(
                          key: const ValueKey('error'),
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
                      : !_available
                          ? SoftCard(
                              key: const ValueKey('missing'),
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  const Icon(Icons.dns_rounded,
                                      size: 38, color: Palette.pine),
                                  const SizedBox(height: 10),
                                  Text(
                                    L10n.t('ops.unavailable'),
                                    style:
                                        context.theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    L10n.t('store.sudoNote'),
                                    textAlign: TextAlign.center,
                                    style: context.theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            )
                          : _sites.isEmpty
                              ? SoftCard(
                                  key: const ValueKey('empty'),
                                  padding: const EdgeInsets.all(24),
                                  child: Center(
                                    child: Text(
                                      L10n.t('nginx.empty'),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                )
                              : Column(
                                  key: const ValueKey('list'),
                                  children: [
                                    for (final site in _sites) ...[
                                      _SiteCard(
                                        site: site,
                                        busy: _busy == site.path,
                                        enabled: _busy == null,
                                        onToggle: (value) =>
                                            _toggle(site, value),
                                        onDelete: () => _delete(site),
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                  ],
                                ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    required this.site,
    required this.busy,
    required this.enabled,
    required this.onToggle,
    required this.onDelete,
  });

  final NginxSite site;
  final bool busy;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
            icon: site.isProxy
                ? Icons.alt_route_rounded
                : Icons.folder_rounded,
            color: site.enabled ? Palette.pine : Palette.inkSoft,
            size: 44,
            radius: 14,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        site.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _Pill(
                      label: L10n.t(
                        site.enabled ? 'nginx.enabled' : 'nginx.disabled',
                      ),
                      color: site.enabled ? Palette.pine : Palette.rose,
                    ),
                  ],
                ),
                if (site.domains.length > 1) ...[
                  const SizedBox(height: 2),
                  Text(
                    site.domains.skip(1).join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (site.proxyTarget != null)
                      _Pill(
                        label: site.proxyTarget!,
                        color: Palette.sky,
                      ),
                    if (site.root != null)
                      _Pill(
                        label: site.root!,
                        color: Palette.tangerineDeep,
                      ),
                    if (site.ports.isNotEmpty)
                      _Pill(
                        label: site.ports.join(', '),
                        color: Palette.lavender,
                      ),
                    _Pill(
                      label: L10n.t(
                        site.isProxy ? 'nginx.proxy' : 'nginx.static',
                      ),
                      color: site.isProxy ? Palette.pine : Palette.inkSoft,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  site.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: context.textSoft,
                  ),
                ),
              ],
            ),
          ),
          Column(
            children: [
              if (busy)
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
                  value: site.enabled,
                  onChanged: enabled && site.managed ? onToggle : null,
                ),
              PopupMenuButton<String>(
                enabled: enabled && site.managed,
                tooltip: L10n.t('common.more'),
                onSelected: (value) {
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(L10n.t('common.delete')),
                  ),
                ],
              ),
            ],
          ),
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

class _AddSiteSheet extends StatefulWidget {
  const _AddSiteSheet();

  @override
  State<_AddSiteSheet> createState() => _AddSiteSheetState();
}

class _AddSiteSheetState extends State<_AddSiteSheet> {
  final _domain = TextEditingController();
  final _upstream = TextEditingController();
  bool _websocket = true;
  String? _error;

  @override
  void dispose() {
    _domain.dispose();
    _upstream.dispose();
    super.dispose();
  }

  void _submit() {
    final domain = _domain.text.trim().toLowerCase();
    final upstream = _upstream.text.trim();
    if (!NginxService.isValidDomain(domain)) {
      setState(() => _error = L10n.t('nginx.invalidDomain'));
      return;
    }
    if (!NginxService.isValidUpstream(upstream)) {
      setState(() => _error = L10n.t('nginx.invalidUpstream'));
      return;
    }
    Navigator.of(context).pop((domain, upstream, _websocket));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              L10n.t('nginx.addTitle'),
              style: context.theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              L10n.t('nginx.addHint'),
              style: context.theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _domain,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: L10n.t('nginx.domain'),
                hintText: 'app.example.com',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _upstream,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: L10n.t('nginx.upstream'),
                hintText: L10n.t('nginx.upstreamHint'),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _websocket,
              onChanged: (value) => setState(() => _websocket = value),
              title: Text(L10n.t('nginx.websocket')),
              subtitle: Text(
                L10n.t('nginx.websocketSub'),
                style: context.theme.textTheme.bodySmall,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(color: Palette.rose, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(L10n.t('common.cancel')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(L10n.t('common.save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
