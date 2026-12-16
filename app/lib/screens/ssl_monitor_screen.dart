import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ops_models.dart';
import '../services/monitor_services.dart';
import '../state/app_state.dart';
import '../core/confirm.dart';

class SslMonitorScreen extends StatefulWidget {
  const SslMonitorScreen({super.key});

  @override
  State<SslMonitorScreen> createState() => _SslMonitorScreenState();
}

class _SslMonitorScreenState extends State<SslMonitorScreen> {
  List<MonitoredDomain> _domains = const [];
  final Map<String, DomainCheck> _checks = {};
  bool _loading = true;
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool check = true}) async {
    final state = context.read<AppState>();
    final key = state.serverKey;
    if (key == null) {
      setState(() {
        _loading = false;
        _error = 'Belum terhubung ke server.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final domains = await state.store.loadDomains(key);
      if (!mounted) return;
      setState(() {
        _domains = domains;
        _loading = false;
      });
      if (check && domains.isNotEmpty) await _checkAll();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _checkAll() async {
    final state = context.read<AppState>();
    if (_domains.isEmpty) return;
    setState(() => _checking = true);
    final checks = await SslService(state.ssh).checkMany(_domains);
    if (!mounted) return;
    setState(() {
      for (final check in checks) {
        _checks['${check.host}:${check.port}'] = check;
      }
      _checking = false;
    });
  }

  Future<void> _add() async {
    final hostController = TextEditingController();
    final portController = TextEditingController(text: '443');
    final result = await showDialog<MonitoredDomain>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Pantau domain'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: hostController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Domain',
                hintText: 'contoh.com',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: portController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Port'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final host = SslService.normalizeHost(hostController.text);
              final port = int.tryParse(portController.text.trim()) ?? 443;
              if (!SslService.isValidHost(host) || port < 1 || port > 65535) {
                return;
              }
              Navigator.pop(ctx, MonitoredDomain(host: host, port: port));
            },
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    final state = context.read<AppState>();
    final key = state.serverKey;
    if (key == null) return;
    if (_domains.any((d) => d.key == result.key)) {
      _toast('Domain sudah dipantau.');
      return;
    }
    final updated = [..._domains, result];
    await state.store.saveDomains(key, updated);
    if (!mounted) return;
    setState(() => _domains = updated);
    await _checkOne(result);
    state.audit.log(
      'Tambah domain monitor',
      result.key,
      server: key,
      risk: 'safe',
    );
  }

  Future<void> _checkOne(MonitoredDomain domain) async {
    final state = context.read<AppState>();
    setState(() => _checking = true);
    try {
      final check = await SslService(state.ssh)
          .check(domain.host, port: domain.port);
      if (!mounted) return;
      setState(() {
        _checks['${check.host}:${check.port}'] = check;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _checking = false);
      _toast('Gagal memeriksa: $e');
    }
  }

  Future<void> _remove(MonitoredDomain domain) async {
    final state = context.read<AppState>();
    final key = state.serverKey;
    if (key == null) return;
    final updated = _domains.where((d) => d.key != domain.key).toList();
    await state.store.saveDomains(key, updated);
    if (!mounted) return;
    setState(() {
      _domains = updated;
      _checks.remove(domain.key);
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    snack(context, message);
  }

  Color _color(DomainCheck? check) {
    if (check == null) return Palette.inkSoft;
    return switch (check.severity) {
      DoctorSeverity.ok => Palette.pine,
      DoctorSeverity.info => Palette.sky,
      DoctorSeverity.warning => Palette.tangerineDeep,
      DoctorSeverity.critical => Palette.rose,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SSL & domain'),
        actions: [
          IconButton(
            tooltip: 'Tambah domain',
            onPressed: _add,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
          IconButton(
            tooltip: 'Periksa semua',
            onPressed: _checking || _domains.isEmpty ? null : _checkAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            const PageHeader(
              eyebrow: 'Sertifikat & HTTP',
              title: 'SSL & domain monitor',
              subtitle: 'Masa berlaku sertifikat, status HTTP, redirect, HSTS.',
              icon: Icons.verified_user_rounded,
              accent: Palette.sky,
            ),
            const SizedBox(height: 20),
            if (_loading)
              const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ))
            else if (_error != null)
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, style: const TextStyle(color: Palette.rose)),
              )
            else if (_domains.isEmpty)
              const EmptyState(
                icon: Icons.public_rounded,
                title: 'Belum ada domain dipantau',
                body: 'Tambahkan domain untuk memantau sertifikat SSL dan '
                    'status HTTP-nya.',
                color: Palette.sky,
              )
            else
              for (final domain in _domains)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _DomainCard(
                    domain: domain,
                    check: _checks[domain.key],
                    color: _color(_checks[domain.key]),
                    onCheck: _checking ? null : () => _checkOne(domain),
                    onRemove: () => _remove(domain),
                  ),
                ),
            if (_checking) ...[
              const SizedBox(height: 8),
              const Center(
                child: Text(
                  'Memeriksa sertifikat…',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DomainCard extends StatelessWidget {
  final MonitoredDomain domain;
  final DomainCheck? check;
  final Color color;
  final VoidCallback? onCheck;
  final VoidCallback onRemove;

  const _DomainCard({
    required this.domain,
    required this.check,
    required this.color,
    required this.onCheck,
    required this.onRemove,
  });

  String _date(DateTime? value) {
    if (value == null) return '—';
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final days = check?.daysLeft;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: Icons.lock_rounded,
                color: color,
                size: 44,
                radius: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      domain.label,
                      style: context.theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      check == null
                          ? 'Belum diperiksa'
                          : days == null
                              ? 'Sertifikat tidak terbaca'
                              : '$days hari lagi • kedaluwarsa ${_date(check!.validTo)}',
                      style: context.theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Periksa',
                onPressed: onCheck,
                icon: const Icon(Icons.refresh_rounded, size: 19),
              ),
              IconButton(
                tooltip: 'Hapus',
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
            ],
          ),
          if (check != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Chip(
                  label: check!.statusCode == null
                      ? 'HTTP —'
                      : 'HTTP ${check!.statusCode}',
                  color: check!.reachable ? Palette.pine : Palette.rose,
                ),
                if (check!.hsts)
                  const _Chip(label: 'HSTS', color: Palette.pine),
                if (check!.redirectTo != null)
                  _Chip(
                    label: 'Redirect',
                    color: Palette.tangerineDeep,
                  ),
                if (check!.issuer != null)
                  _Chip(
                    label: check!.issuer!,
                    color: Palette.lavender,
                  ),
              ],
            ),
            if (check!.error != null) ...[
              const SizedBox(height: 8),
              Text(
                check!.error!,
                style: const TextStyle(color: Palette.rose, fontSize: 11.5),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;

  const _Chip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
