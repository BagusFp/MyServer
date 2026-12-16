import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/ssl_auto_service.dart';
import '../state/app_state.dart';

/// Otomasi SSL Let's Encrypt untuk domain Nginx.
class SslAutoScreen extends StatefulWidget {
  const SslAutoScreen({super.key});

  @override
  State<SslAutoScreen> createState() => _SslAutoScreenState();
}

class _SslAutoScreenState extends State<SslAutoScreen> {
  late final SslAutoService _service;
  final _email = TextEditingController();
  SslOverview? _overview;
  bool _loading = true;
  bool _busy = false;
  String? _log;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = SslAutoService(context.read<AppState>().ssh);
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final overview = await _service.inspect();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _loading = false;
        _error = overview.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _run(String title, Future<String> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final output = await task();
      if (!mounted) return;
      setState(() => _log = output);
      snack(context, title);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _log = L10n.t('common.failed', {'error': '$e'}));
      snack(context, L10n.t('common.failed', {'error': '$e'}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issue(SslDomain domain) async {
    final ok = await confirmRisk(
      context,
      title: L10n.t('sslauto.issueTitle', {'domain': domain.domain}),
      body: L10n.t('sslauto.issueBody'),
      confirmLabel: L10n.t('sslauto.issue'),
    );
    if (!ok) return;
    await _run(
      L10n.t('sslauto.issued', {'domain': domain.domain}),
      () => _service.issue(
        domain: domain.domain,
        email: _email.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('sslauto.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('common.refresh'),
            onPressed: _loading || _busy ? null : _load,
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
              eyebrow: L10n.t('nav.services'),
              title: L10n.t('sslauto.title'),
              subtitle: L10n.t('sslauto.subtitle'),
              icon: Icons.lock_rounded,
              accent: Palette.pine,
            ),
            const SizedBox(height: 16),
            if (_loading)
              const SkeletonCard(lines: 6)
            else if (overview != null) ...[
              if (!overview.certbotInstalled)
                SoftCard(
                  padding: const EdgeInsets.all(16),
                  color: Palette.tangerine.withValues(alpha: 0.12),
                  child: Text(
                    L10n.t('sslauto.certbotMissing'),
                    style: context.theme.textTheme.bodySmall,
                  ),
                )
              else ...[
                SoftCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconBadge(
                            icon: overview.timerActive
                                ? Icons.timer_rounded
                                : Icons.timer_off_rounded,
                            color: overview.timerActive
                                ? Palette.mint
                                : Palette.rose,
                            size: 40,
                            radius: 13,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              overview.timerActive
                                  ? L10n.t('sslauto.timerOn')
                                  : L10n.t('sslauto.timerOff'),
                              style: context.theme.textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: L10n.t('sslauto.email'),
                          helperText: L10n.t('sslauto.emailHelp'),
                          helperMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _run(
                                      L10n.t('sslauto.renewDone'),
                                      () => _service.renew(dryRun: true),
                                    ),
                            icon: const Icon(Icons.science_rounded, size: 18),
                            label: Text(L10n.t('sslauto.renewDry')),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: _busy
                                ? null
                                : () => _run(
                                      L10n.t('sslauto.renewDone'),
                                      _service.renew,
                                    ),
                            icon: const Icon(Icons.autorenew_rounded, size: 18),
                            label: Text(L10n.t('sslauto.renew')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SectionHeader(
                  title: L10n.t('sslauto.domains'),
                  subtitle: '${overview.domains.length}',
                ),
                const SizedBox(height: 8),
                if (overview.domains.isEmpty)
                  SoftCard(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      L10n.t('sslauto.noDomains'),
                      style: context.theme.textTheme.bodySmall,
                    ),
                  )
                else
                  SoftCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0;
                            i < overview.domains.length;
                            i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _DomainTile(
                            domain: overview.domains[i],
                            busy: _busy,
                            onIssue: () => _issue(overview.domains[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
              if (_log != null) ...[
                const SizedBox(height: 16),
                SectionHeader(title: L10n.t('sslauto.log')),
                const SizedBox(height: 8),
                _CodeCard(text: _log!),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Palette.rose, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DomainTile extends StatelessWidget {
  const _DomainTile({
    required this.domain,
    required this.busy,
    required this.onIssue,
  });

  final SslDomain domain;
  final bool busy;
  final VoidCallback onIssue;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      leading: IconBadge(
        icon: domain.secured ? Icons.lock_rounded : Icons.lock_open_rounded,
        color: domain.secured ? Palette.mint : Palette.tangerine,
        size: 38,
        radius: 12,
      ),
      title: Text(
        domain.domain,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        domain.secured
            ? L10n.t('sslauto.expires', {
                'date': (domain.certExpiry ?? '').split(' ').first,
              })
            : L10n.t('sslauto.plain'),
        style: context.theme.textTheme.bodySmall,
      ),
      trailing: domain.secured
          ? const Icon(Icons.verified_rounded, color: Palette.mint, size: 20)
          : TextButton(
              onPressed: busy ? null : onIssue,
              child: Text(L10n.t('sslauto.issue')),
            ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.isDark ? Palette.inkDeep : Palette.creamDeep,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.border),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 10.5,
          height: 1.35,
        ),
      ),
    );
  }
}
