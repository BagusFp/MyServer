import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/app_store_service.dart';
import '../state/app_state.dart';
import 'app_control_screen.dart';

enum _ViewFilter { all, installed, updates }

class AppStoreScreen extends StatefulWidget {
  const AppStoreScreen({super.key});

  @override
  State<AppStoreScreen> createState() => _AppStoreScreenState();
}

class _AppStoreScreenState extends State<AppStoreScreen> {
  final _search = TextEditingController();
  Map<String, bool> _statuses = {};
  Map<String, String> _versions = {};
  Map<String, bool> _services = {};
  Set<String> _updatable = {};
  StoreCategory? _category;
  _ViewFilter _view = _ViewFilter.all;
  String _manager = 'none';
  bool _loading = true;
  String? _error;
  String? _running;

  AppStoreService get _service => AppStoreService(context.read<AppState>().ssh);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        _service.inspect(),
        _service.packageManager(),
        _service.updatable().catchError((Object _) => <String>{}),
      ]);
      if (!mounted) return;
      final snapshot = results[0] as StoreSnapshot;
      setState(() {
        _statuses = snapshot.installed;
        _versions = snapshot.versions;
        _services = snapshot.services;
        _manager = results[1] as String;
        _updatable = results[2] as Set<String>;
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

  VoidCallback _openLog(String title, ValueNotifier<String> log) {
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
          title: Text(title),
          content: SizedBox(
            width: double.maxFinite,
            height: 280,
            child: ValueListenableBuilder<String>(
              valueListenable: log,
              builder: (_, text, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const LinearProgressIndicator(minHeight: 4),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: text.trim().isEmpty
                          ? Text(
                              L10n.t('store.logWaiting'),
                              style: Theme.of(context).textTheme.bodySmall,
                            )
                          : _LogView(text: text),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    L10n.t('store.sudoWait'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return close;
  }

  Future<void> _perform(StoreApp app, String mode) async {
    final isInstall = mode == 'install';
    final isUpdate = mode == 'update';
    final isPurge = mode == 'purge';
    if (!app.isAvailable(_manager)) {
      snack(
        context,
        L10n.t('store.notAvailableBody', {
          'name': app.name,
          'manager': _manager,
        }),
      );
      return;
    }

    if (isInstall) {
      final conflicts = _service.conflictsFor(app, _statuses);
      if (conflicts.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(L10n.t('store.conflictTitle')),
            content: Text(
              L10n.t('store.conflictBody', {
                'name': app.name,
                'conflicts': conflicts.map((item) => item.name).join(', '),
              }),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(L10n.t('common.close')),
              ),
            ],
          ),
        );
        return;
      }
    }

    final pkg = app.packageLabel(_manager);
    final confirmTitle = isInstall
        ? L10n.t('store.installTitle', {'name': app.name})
        : isUpdate
        ? L10n.t('store.updateTitle', {'name': app.name})
        : isPurge
        ? L10n.t('store.purgeTitle', {'name': app.name})
        : L10n.t('store.uninstallTitle', {'name': app.name});
    final confirmBody = isInstall
        ? L10n.t('store.installBody', {'name': app.name})
        : isUpdate
        ? L10n.t('store.updateBody', {'pkg': pkg})
        : isPurge
        ? L10n.t('store.purgeBody', {'pkg': pkg})
        : L10n.t('store.uninstallBody', {'pkg': pkg});
    final ok = await confirmRisk(
      context,
      title: confirmTitle,
      body: confirmBody,
      confirmLabel: isInstall
          ? L10n.t('store.install')
          : isUpdate
          ? L10n.t('store.update')
          : isPurge
          ? L10n.t('store.purge')
          : L10n.t('store.uninstall'),
      destructive: !isInstall && !isUpdate,
    );
    if (!ok || !mounted) return;

    final state = context.read<AppState>();
    final log = ValueNotifier<String>('');
    setState(() => _running = app.id);
    final close = _openLog(
      isInstall
          ? L10n.t('store.installingTitle')
          : isUpdate
          ? L10n.t('store.updatingTitle')
          : isPurge
          ? L10n.t('store.purgingTitle')
          : L10n.t('store.uninstallingTitle'),
      log,
    );
    try {
      final String output;
      if (isInstall) {
        output = await _service.install(app, onLog: (text) => log.value = text);
      } else if (isUpdate) {
        output = await _service.update(app, onLog: (text) => log.value = text);
      } else {
        output = await _service.uninstall(
          app,
          purge: isPurge,
          onLog: (text) => log.value = text,
        );
      }
      close();
      await state.audit.log(
        'App Store: $mode ${app.name}',
        output,
        server: state.serverKey,
        risk: isInstall || isUpdate ? 'warn' : 'danger',
      );
      if (!mounted) return;
      snack(
        context,
        isInstall
            ? L10n.t('store.installedOk', {'name': app.name})
            : isUpdate
            ? L10n.t('store.updatedOk', {'name': app.name})
            : isPurge
            ? L10n.t('store.purgedOk', {'name': app.name})
            : L10n.t('store.uninstalledOk', {'name': app.name}),
      );
      await _load();
    } catch (e) {
      close();
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      log.dispose();
      if (mounted) setState(() => _running = null);
    }
  }

  Future<void> _updateAll() async {
    final apps = AppStoreService.catalog
        .where(
          (app) => _updatable.contains(app.id) && app.isAvailable(_manager),
        )
        .toList();
    if (apps.isEmpty) return;
    final ok = await confirmRisk(
      context,
      title: L10n.t('store.updateAllTitle'),
      body: L10n.t('store.updateAllBody', {'count': '${apps.length}'}),
      confirmLabel: L10n.t('store.updateAll'),
      destructive: false,
    );
    if (!ok || !mounted) return;

    final state = context.read<AppState>();
    final log = ValueNotifier<String>('');
    setState(() => _running = '__all__');
    final close = _openLog(L10n.t('store.updateAll'), log);
    var success = 0;
    final failures = <String>[];
    try {
      for (final app in apps) {
        log.value = '${log.value}\n==> ${app.name}\n'.trim();
        try {
          await _service.update(
            app,
            onLog: (text) => log.value = '==> ${app.name}\n$text',
          );
          success++;
        } catch (e) {
          failures.add('${app.name}: $e');
        }
      }
      close();
      await state.audit.log(
        'App Store: update semua',
        'Berhasil $success/${apps.length}'
            '${failures.isEmpty ? '' : '\n${failures.join('\n')}'}',
        server: state.serverKey,
        risk: 'warn',
      );
      if (!mounted) return;
      snack(
        context,
        failures.isEmpty
            ? L10n.t('store.updatedCount', {'count': '$success'})
            : L10n.t('common.failed', {'error': failures.first}),
      );
      await _load();
    } finally {
      log.dispose();
      if (mounted) setState(() => _running = null);
    }
  }

  Future<void> _refreshRepos() async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('store.refreshRepoTitle'),
      body: L10n.t('store.refreshRepoBody'),
      confirmLabel: L10n.t('store.refreshRepo'),
      destructive: false,
    );
    if (!ok || !mounted) return;

    final log = ValueNotifier<String>('');
    setState(() => _running = '__repo__');
    final close = _openLog(L10n.t('store.refreshingRepo'), log);
    try {
      await _service.refreshRepos(onLog: (text) => log.value = text);
      close();
      if (!mounted) return;
      snack(context, L10n.t('store.repoRefreshed'));
      await _load();
    } catch (e) {
      close();
      if (!mounted) return;
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      log.dispose();
      if (mounted) setState(() => _running = null);
    }
  }

  Future<void> _openDocs(StoreApp app) async {
    final url = app.docsUrl;
    if (url == null) return;
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      snack(context, L10n.t('common.failed', {'error': url}));
    }
  }

  Future<void> _copyPackage(StoreApp app) async {
    await Clipboard.setData(ClipboardData(text: app.packageLabel(_manager)));
    if (mounted) snack(context, L10n.t('common.copied'));
  }

  String _description(StoreApp app) =>
      L10n.current == AppLanguage.en ? app.descriptionEn : app.description;

  String? _note(StoreApp app) =>
      L10n.current == AppLanguage.en ? app.noteEn : app.note;

  void _openManage(StoreApp app) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AppControlScreen(app: app)),
    );
  }

  Future<void> _showDetails(StoreApp app) async {
    final installed = _statuses[app.id] == true;
    final updatable = _updatable.contains(app.id);
    final version = _versions[app.id];
    final service = _services[app.id];
    final available = app.isAvailable(_manager);
    final note = _note(app);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        void act(String mode) {
          Navigator.of(sheetContext).pop();
          _perform(app, mode);
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconBadge(
                      icon: iconFor(app.iconKey),
                      color: colorFor(app.iconKey),
                      size: 52,
                      radius: 17,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            app.name,
                            style: context.theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            L10n.t(app.category.labelKey),
                            style: context.theme.textTheme.bodySmall?.copyWith(
                              color: context.textSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: L10n.t('common.close'),
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  _description(app),
                  style: context.theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _InfoPill(
                      icon: installed
                          ? Icons.verified_rounded
                          : Icons.cloud_download_rounded,
                      label: installed
                          ? L10n.t('store.installed')
                          : L10n.t('store.available'),
                      color: installed ? Palette.mint : Palette.sky,
                    ),
                    if (installed && version != null)
                      _InfoPill(
                        icon: Icons.tag_rounded,
                        label: version,
                        color: Palette.lavender,
                      ),
                    if (installed && service != null)
                      _InfoPill(
                        icon: Icons.monitor_heart_rounded,
                        label: service
                            ? L10n.t('store.serviceActive')
                            : L10n.t('store.serviceInactive'),
                        color: service ? Palette.pine : Palette.rose,
                      ),
                    if (updatable)
                      _InfoPill(
                        icon: Icons.system_update_alt_rounded,
                        label: L10n.t('store.updatable'),
                        color: Palette.tangerineDeep,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _DetailRow(
                  label: L10n.t('store.packageApt'),
                  value: app.aptPackage ?? '-',
                ),
                const SizedBox(height: 8),
                _DetailRow(
                  label: L10n.t('store.packageDnf'),
                  value: app.dnfPackage ?? '-',
                ),
                const SizedBox(height: 8),
                _DetailRow(
                  label: L10n.t('store.packageManager'),
                  value: _manager,
                ),
                if (note != null && note.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SoftCard(
                    padding: const EdgeInsets.all(13),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 18,
                          color: Palette.tangerineDeep,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            note,
                            style: context.theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (!installed)
                      FilledButton.icon(
                        onPressed: available ? () => act('install') : null,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(L10n.t('store.install')),
                      ),
                    if (installed)
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _openManage(app);
                        },
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: Text(L10n.t('store.manage')),
                      ),
                    if (installed && (updatable || app.customUpdate != null))
                      FilledButton.icon(
                        onPressed: available ? () => act('update') : null,
                        icon: const Icon(
                          Icons.system_update_alt_rounded,
                          size: 18,
                        ),
                        label: Text(
                          app.customUpdate != null && !updatable
                              ? L10n.t('store.updateCustom')
                              : L10n.t('store.update'),
                        ),
                      ),
                    if (installed)
                      OutlinedButton.icon(
                        onPressed: () => act('uninstall'),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                        label: Text(L10n.t('store.uninstall')),
                      ),
                    if (installed && !app.isCustom)
                      OutlinedButton.icon(
                        onPressed: () => act('purge'),
                        icon: const Icon(
                          Icons.delete_forever_rounded,
                          size: 18,
                        ),
                        label: Text(L10n.t('store.purge')),
                      ),
                    if (app.docsUrl != null)
                      TextButton.icon(
                        onPressed: () => _openDocs(app),
                        icon: const Icon(Icons.menu_book_rounded, size: 18),
                        label: Text(L10n.t('store.docs')),
                      ),
                    TextButton.icon(
                      onPressed: () => _copyPackage(app),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: Text(L10n.t('common.copy')),
                    ),
                  ],
                ),
                if (!available) ...[
                  const SizedBox(height: 10),
                  Text(
                    L10n.t('store.notAvailableBody', {
                      'name': app.name,
                      'manager': _manager,
                    }),
                    style: context.theme.textTheme.bodySmall?.copyWith(
                      color: Palette.rose,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  List<StoreApp> get _visible {
    final query = _search.text.trim().toLowerCase();
    return AppStoreService.catalog.where((app) {
      if (_category != null && app.category != _category) return false;
      if (_view == _ViewFilter.installed && _statuses[app.id] != true) {
        return false;
      }
      if (_view == _ViewFilter.updates && !_updatable.contains(app.id)) {
        return false;
      }
      if (query.isEmpty) return true;
      return app.name.toLowerCase().contains(query) ||
          _description(app).toLowerCase().contains(query) ||
          app.id.contains(query) ||
          app.packageLabel(_manager).toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final apps = _visible;
    final installedCount = _statuses.values
        .where((installed) => installed)
        .length;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('store.title')),
        actions: [
          if (_updatable.isNotEmpty)
            IconButton(
              tooltip: L10n.t('store.updateAll'),
              onPressed: _running == null ? _updateAll : null,
              icon: Badge.count(
                count: _updatable.length,
                child: const Icon(Icons.system_update_alt_rounded),
              ),
            ),
          PopupMenuButton<String>(
            enabled: _running == null,
            tooltip: L10n.t('common.more'),
            onSelected: (value) {
              if (value == 'refresh') _load();
              if (value == 'repo') _refreshRepos();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'refresh',
                child: Text(L10n.t('common.refresh')),
              ),
              PopupMenuItem(
                value: 'repo',
                child: Text(L10n.t('store.refreshRepo')),
              ),
            ],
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
              eyebrow: 'apt · dnf',
              title: L10n.t('store.title'),
              subtitle: L10n.t('store.subtitle'),
              icon: Icons.storefront_rounded,
              accent: Palette.mint,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: L10n.t('store.search'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: L10n.t('store.all'),
                    icon: Icons.apps_rounded,
                    selected: _category == null,
                    onSelected: () => setState(() => _category = null),
                  ),
                  for (final category in StoreCategory.values) ...[
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: L10n.t(category.labelKey),
                      icon: _categoryIcon(category),
                      selected: _category == category,
                      onSelected: () => setState(() => _category = category),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  label: L10n.t('store.viewAll'),
                  icon: Icons.view_agenda_rounded,
                  selected: _view == _ViewFilter.all,
                  onSelected: () => setState(() => _view = _ViewFilter.all),
                ),
                _FilterChip(
                  label: '${L10n.t('store.viewInstalled')} ($installedCount)',
                  icon: Icons.check_circle_rounded,
                  selected: _view == _ViewFilter.installed,
                  onSelected: () =>
                      setState(() => _view = _ViewFilter.installed),
                ),
                _FilterChip(
                  label:
                      '${L10n.t('store.viewUpdates')} (${_updatable.length})',
                  icon: Icons.system_update_alt_rounded,
                  selected: _view == _ViewFilter.updates,
                  onSelected: () => setState(() => _view = _ViewFilter.updates),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SoftCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Palette.sky,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      L10n.t('store.sudoNote'),
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (!_loading && _error == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  L10n.t('store.count', {'count': '${apps.length}'}),
                  style: context.theme.textTheme.bodySmall?.copyWith(
                    color: context.textSoft,
                  ),
                ),
              ),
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
            else if (apps.isEmpty)
              SoftCard(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    L10n.t('store.emptySearch'),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              for (final app in apps) ...[
                _StoreCard(
                  app: app,
                  installed: _statuses[app.id] == true,
                  updatable: _updatable.contains(app.id),
                  busy: _running == app.id,
                  enabled: _running == null,
                  available: app.isAvailable(_manager),
                  manager: _manager,
                  version: _versions[app.id],
                  serviceActive: _services[app.id],
                  description: _description(app),
                  onDetails: () => _showDetails(app),
                  onManage: () => _openManage(app),
                  onInstall: () => _perform(app, 'install'),
                  onUpdate: () => _perform(app, 'update'),
                  onUninstall: () => _perform(app, 'uninstall'),
                  onPurge: () => _perform(app, 'purge'),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

IconData _categoryIcon(StoreCategory category) {
  switch (category) {
    case StoreCategory.web:
      return Icons.public_rounded;
    case StoreCategory.database:
      return Icons.storage_rounded;
    case StoreCategory.runtime:
      return Icons.memory_rounded;
    case StoreCategory.devops:
      return Icons.cloud_rounded;
    case StoreCategory.security:
      return Icons.shield_rounded;
    case StoreCategory.monitoring:
      return Icons.monitor_heart_rounded;
    case StoreCategory.backup:
      return Icons.backup_rounded;
    case StoreCategory.network:
      return Icons.lan_rounded;
    case StoreCategory.utilities:
      return Icons.handyman_rounded;
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({
    required this.app,
    required this.installed,
    required this.updatable,
    required this.busy,
    required this.enabled,
    required this.available,
    required this.manager,
    required this.version,
    required this.serviceActive,
    required this.description,
    required this.onDetails,
    required this.onManage,
    required this.onInstall,
    required this.onUpdate,
    required this.onUninstall,
    required this.onPurge,
  });

  final StoreApp app;
  final bool installed;
  final bool updatable;
  final bool busy;
  final bool enabled;
  final bool available;
  final String manager;
  final String? version;
  final bool? serviceActive;
  final String description;
  final VoidCallback onDetails;
  final VoidCallback onManage;
  final VoidCallback onInstall;
  final VoidCallback onUpdate;
  final VoidCallback onUninstall;
  final VoidCallback onPurge;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(16),
      onTap: onDetails,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
            icon: iconFor(app.iconKey),
            color: colorFor(app.iconKey),
            size: 48,
            radius: 16,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        app.name,
                        style: context.theme.textTheme.titleMedium,
                      ),
                    ),
                    if (installed) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: Palette.mint,
                      ),
                    ],
                    if (updatable) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Palette.tangerine.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          L10n.t('store.updatable'),
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Palette.tangerineDeep,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      L10n.t(app.category.labelKey),
                      style: context.theme.textTheme.bodySmall?.copyWith(
                        color: context.textSoft,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (installed && version != null)
                      Text(
                        version!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.theme.textTheme.bodySmall?.copyWith(
                          color: context.textSoft,
                          fontSize: 10.5,
                        ),
                      )
                    else
                      Text(
                        L10n.t('store.package', {
                          'pkg': app.packageLabel(manager),
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.theme.textTheme.bodySmall?.copyWith(
                          color: context.textSoft,
                          fontSize: 10.5,
                        ),
                      ),
                    if (serviceActive != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: serviceActive!
                                  ? Palette.mint
                                  : Palette.rose,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            serviceActive!
                                ? L10n.t('store.serviceActive')
                                : L10n.t('store.serviceInactive'),
                            style: context.theme.textTheme.bodySmall?.copyWith(
                              color: context.textSoft,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (!available)
            Tooltip(
              message: L10n.t('store.notAvailable'),
              child: const Icon(
                Icons.block_rounded,
                size: 20,
                color: Palette.rose,
              ),
            )
          else if (!installed)
            FilledButton.tonal(
              onPressed: enabled ? onInstall : null,
              child: Text(L10n.t('store.install')),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: L10n.t('store.manage'),
                  onPressed: enabled ? onManage : null,
                  icon: const Icon(Icons.tune_rounded, size: 20),
                ),
                if (updatable)
                  FilledButton.tonal(
                    onPressed: enabled ? onUpdate : null,
                    child: Text(L10n.t('store.update')),
                  ),
                PopupMenuButton<String>(
                  enabled: enabled,
                  tooltip: L10n.t('common.more'),
                  onSelected: (value) {
                    if (value == 'details') onDetails();
                    if (value == 'manage') onManage();
                    if (value == 'update') onUpdate();
                    if (value == 'uninstall') onUninstall();
                    if (value == 'purge') onPurge();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'details',
                      child: Text(L10n.t('store.details')),
                    ),
                    PopupMenuItem(
                      value: 'manage',
                      child: Text(L10n.t('store.manage')),
                    ),
                    if (updatable || app.isCustom)
                      PopupMenuItem(
                        value: 'update',
                        child: Text(
                          app.isCustom && !updatable
                              ? L10n.t('store.updateCustom')
                              : L10n.t('store.update'),
                        ),
                      ),
                    PopupMenuItem(
                      value: 'uninstall',
                      child: Text(L10n.t('store.uninstall')),
                    ),
                    if (!app.isCustom)
                      PopupMenuItem(
                        value: 'purge',
                        child: Text(L10n.t('store.purge')),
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

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: context.isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: context.theme.textTheme.bodySmall?.copyWith(
              color: context.textSoft,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value.trim().isEmpty ? '-' : value,
            style: context.theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Log monospace dengan baris terbaru di bawah.
class _LogView extends StatelessWidget {
  const _LogView({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    return ListView.builder(
      reverse: true,
      padding: EdgeInsets.zero,
      itemCount: lines.length,
      itemBuilder: (_, index) => Text(
        lines[lines.length - 1 - index],
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10.5,
          height: 1.3,
        ),
      ),
    );
  }
}

/// Chip filter yang tetap terlihat sebagai tombol di semua tema.
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = context.theme.colorScheme;
    final foreground = selected ? Colors.white : scheme.primary;
    return ChoiceChip(
      label: Text(label),
      avatar: Icon(icon, size: 16, color: foreground),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onSelected(),
      selectedColor: scheme.primary,
      backgroundColor: scheme.primary.withValues(
        alpha: context.isDark ? 0.18 : 0.08,
      ),
      side: BorderSide(
        color: scheme.primary.withValues(alpha: selected ? 0 : 0.45),
        width: 1.2,
      ),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        color: foreground,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
  }
}
