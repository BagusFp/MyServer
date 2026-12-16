import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/confirm.dart';
import '../core/pin_prompt.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'disk_rescue_screen.dart';
import 'logs_screen.dart';

class AlertActionSpec {
  final String id;
  final String label;
  final IconData icon;

  /// Aksi yang mengubah server atau menghapus data ditandai rose.
  final bool destructive;

  const AlertActionSpec({
    required this.id,
    required this.label,
    required this.icon,
    this.destructive = false,
  });
}

/// Aksi yang masuk akal untuk satu alert. Notifikasi Android hanya bisa
/// menampilkan tiga tombol; daftar lengkap ini dipakai di riwayat notifikasi.
List<AlertActionSpec> alertActionsFor(AlertItem item) {
  switch (item.kind) {
    case 'service':
      return [
        const AlertActionSpec(
          id: 'restart',
          label: 'Restart layanan',
          icon: Icons.restart_alt_rounded,
          destructive: true,
        ),
        const AlertActionSpec(
          id: 'logs',
          label: 'Lihat log',
          icon: Icons.receipt_long_rounded,
        ),
        const AlertActionSpec(
          id: 'snooze',
          label: 'Snooze 1 jam',
          icon: Icons.snooze_rounded,
        ),
        const AlertActionSpec(
          id: 'mute',
          label: 'Bisukan layanan ini',
          icon: Icons.notifications_off_rounded,
        ),
      ];
    case 'disk':
      return [
        const AlertActionSpec(
          id: 'diskRescue',
          label: 'Buka Disk Rescue',
          icon: Icons.cleaning_services_rounded,
        ),
        const AlertActionSpec(
          id: 'snooze',
          label: 'Snooze 1 jam',
          icon: Icons.snooze_rounded,
        ),
      ];
    case 'ssl':
      return [
        const AlertActionSpec(
          id: 'ssl',
          label: 'Cek SSL & domain',
          icon: Icons.verified_user_rounded,
        ),
        const AlertActionSpec(
          id: 'snooze',
          label: 'Snooze 1 jam',
          icon: Icons.snooze_rounded,
        ),
      ];
    case 'cpu':
    case 'memory':
      return [
        const AlertActionSpec(
          id: 'open',
          label: 'Buka dashboard',
          icon: Icons.dashboard_rounded,
        ),
        const AlertActionSpec(
          id: 'snooze',
          label: 'Snooze 1 jam',
          icon: Icons.snooze_rounded,
        ),
      ];
    default:
      return const [
        AlertActionSpec(
          id: 'open',
          label: 'Buka aplikasi',
          icon: Icons.open_in_new_rounded,
        ),
      ];
  }
}

String _snoozeKeyFor(AlertItem item) {
  if (item.kind == 'service' && item.unit != null) {
    return 'service:${item.unit}';
  }
  return item.kind;
}

Future<void> showAlertActions(BuildContext context, AlertItem item) async {
  final actions = alertActionsFor(item);
  if (actions.isEmpty) return;
  final selected = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: ctx.theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
          for (final action in actions)
            ListTile(
              leading: Icon(
                action.icon,
                color: action.destructive ? Palette.rose : Palette.pine,
              ),
              title: Text(action.label),
              onTap: () => Navigator.pop(ctx, action.id),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (selected == null || !context.mounted) return;
  await handleAlertAction(context, selected, item: item);
}

Future<void> handleAlertAction(
  BuildContext context,
  String action, {
  AlertItem? item,
  String? unit,
  String? snoozeKey,
}) async {
  final state = context.read<AppState>();
  final targetUnit = unit ?? item?.unit;
  final key = snoozeKey ?? (item == null ? null : _snoozeKeyFor(item));

  switch (action) {
    case 'restart':
      if (targetUnit == null || targetUnit.isEmpty) {
        snack(context, 'Unit layanan tidak diketahui.');
        return;
      }
      if (!state.isConnected) {
        snack(context, 'Belum terhubung ke server.');
        return;
      }
      final confirmed = await confirmRisk(
        context,
        title: 'Restart $targetUnit?',
        body:
            'Layanan akan berhenti sebentar. Pengguna web bisa melihat '
            'error 502 selama proses restart.',
        confirmLabel: 'Restart sekarang',
      );
      if (!confirmed || !context.mounted) return;
      if (!await confirmWithPin(
        context,
        title: 'PIN untuk restart',
        body: 'Masukkan PIN sebelum me-restart $targetUnit.',
      )) {
        return;
      }
      if (!context.mounted) return;
      _showBusy(context, 'Me-restart $targetUnit…');
      try {
        final output = await state.restartService(targetUnit);
        if (!context.mounted) return;
        Navigator.of(context, rootNavigator: true).pop();
        snack(context, output);
      } catch (e) {
        if (!context.mounted) return;
        Navigator.of(context, rootNavigator: true).pop();
        snack(context, 'Gagal restart: $e');
      }
      return;
    case 'logs':
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => LogsScreen(initialUnit: targetUnit)),
      );
      return;
    case 'snooze':
      if (key == null || key.isEmpty) return;
      await state.snoozeAlert(key);
      if (!context.mounted) return;
      snack(context, 'Alert dibisukan selama 1 jam.');
      return;
    case 'mute':
      if (targetUnit == null || targetUnit.isEmpty) return;
      await state.muteService(targetUnit);
      if (!context.mounted) return;
      snack(context, 'Alert untuk $targetUnit dibisukan.');
      return;
    case 'diskRescue':
      if (!context.mounted) return;
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const DiskRescueScreen()));
      return;
    case 'ssl':
      if (!context.mounted) return;
      await Navigator.of(context).pushNamed('/ops/ssl');
      return;
    case 'open':
    default:
      if (!context.mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
  }
}

Future<void> handleNotificationIntent(
  BuildContext context,
  NotificationActionIntent intent,
) async {
  final item = AlertItem(
    title: intent.title ?? 'Alert server',
    body: intent.body ?? '',
    time: DateTime.now(),
    server: intent.server,
    kind: intent.kind ?? 'general',
    unit: intent.unit,
  );
  await handleAlertAction(
    context,
    intent.action,
    item: item,
    unit: intent.unit,
    snoozeKey: intent.snoozeKey,
  );
}

void _showBusy(BuildContext context, String label) {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );
}
