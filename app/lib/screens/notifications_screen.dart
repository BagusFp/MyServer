import 'package:flutter/material.dart';

import '../core/confirm.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/notification_service.dart';
import 'alert_actions.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AlertItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await NotificationService.history();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    await NotificationService.clearHistory();
    await _load();
    if (!mounted) return;
    snack(context, L10n.t('notif.cleared'));
  }

  String _time(DateTime time) {
    final now = DateTime.now();
    final sameDay = now.year == time.year &&
        now.month == time.month &&
        now.day == time.day;
    final clock = '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
    if (sameDay) return clock;
    return '${time.day}/${time.month} $clock';
  }

  ({IconData icon, Color color}) _look(AlertItem item) {
    return switch (item.kind) {
      'service' => (icon: Icons.power_settings_new_rounded, color: Palette.rose),
      'disk' => (icon: Icons.storage_rounded, color: Palette.lavender),
      'ssl' => (icon: Icons.verified_user_rounded, color: Palette.sky),
      'cpu' => (icon: Icons.speed_rounded, color: Palette.tangerine),
      'memory' => (icon: Icons.memory_rounded, color: Palette.pine),
      'test' => (icon: Icons.science_rounded, color: Palette.mint),
      _ => (icon: Icons.notifications_active_rounded, color: Palette.sky),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t('notif.title')),
        actions: [
          IconButton(
            tooltip: L10n.t('notif.clear'),
            onPressed: _items.isEmpty ? null : _clear,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.notifications_none_rounded,
                          size: 52, color: Palette.inkSoft),
                      const SizedBox(height: 10),
                      Text(L10n.t('notif.empty')),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    final look = _look(item);
                    final actions = alertActionsFor(item);
                    return SoftCard(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      onTap: () => showAlertActions(context, item),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                backgroundColor:
                                    look.color.withValues(alpha: 0.14),
                                child: Icon(look.icon, color: look.color),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.title,
                                      style: context
                                          .theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.body,
                                      style:
                                          context.theme.textTheme.bodyMedium,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      [
                                        _time(item.time),
                                        if (item.server != null) item.server!,
                                      ].join('  •  '),
                                      style: context.theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Aksi cepat',
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    showAlertActions(context, item),
                                icon: const Icon(Icons.more_horiz_rounded),
                              ),
                            ],
                          ),
                          if (actions.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 4,
                              runSpacing: 2,
                              children: [
                                for (final action in actions)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      foregroundColor: action.destructive
                                          ? Palette.rose
                                          : Palette.pine,
                                    ),
                                    onPressed: () async {
                                      await handleAlertAction(
                                        context,
                                        action.id,
                                        item: item,
                                      );
                                      if (mounted) await _load();
                                    },
                                    icon: Icon(action.icon, size: 15),
                                    label: Text(
                                      action.label,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
