import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_state.dart';

class NotificationsSettingsScreen extends StatelessWidget {
  const NotificationsSettingsScreen({super.key});

  String _clock(int hour) =>
      '${hour.toString().padLeft(2, '0')}:00';

  Future<void> _pickQuiet(
    BuildContext context,
    AppState state, {
    required bool from,
  }) async {
    final initial = from ? state.quietStart : state.quietEnd;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial, minute: 0),
      helpText: L10n.t(from ? 'notifSettings.from' : 'notifSettings.to'),
    );
    if (picked == null) return;
    await state.setAlertPrefs(
      quietFrom: from ? picked.hour : null,
      quietTo: from ? null : picked.hour,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final quiet = state.quietStart != state.quietEnd;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('notifSettings.title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.power_settings_new_rounded,
                      color: Palette.rose),
                  title: Text(L10n.t('notifSettings.service')),
                  subtitle: Text(L10n.t('notifSettings.serviceSub')),
                  value: state.alertService,
                  onChanged: (value) => state.setAlertPrefs(service: value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.speed_rounded,
                      color: Palette.tangerineDeep),
                  title: Text(L10n.t('notifSettings.cpu')),
                  value: state.alertCpu,
                  onChanged: (value) => state.setAlertPrefs(cpu: value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary:
                      const Icon(Icons.storage_rounded, color: Palette.pine),
                  title: Text(L10n.t('notifSettings.disk')),
                  value: state.alertDisk,
                  onChanged: (value) => state.setAlertPrefs(disk: value),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.memory_rounded,
                      color: Palette.neoBlue),
                  title: Text(L10n.t('notifSettings.memory')),
                  value: state.alertMemory,
                  onChanged: (value) => state.setAlertPrefs(memory: value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(
            title: L10n.t('notifSettings.quiet'),
            subtitle: L10n.t('notifSettings.quietSub'),
            action: Switch(
              value: quiet,
              onChanged: (value) => state.setAlertPrefs(
                quietFrom: value ? 22 : 0,
                quietTo: value ? 7 : 0,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  enabled: quiet,
                  leading: const Icon(Icons.bedtime_rounded,
                      color: Palette.pine),
                  title: Text(L10n.t('notifSettings.from')),
                  trailing: Text(
                    _clock(state.quietStart),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onTap: quiet ? () => _pickQuiet(context, state, from: true) : null,
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  enabled: quiet,
                  leading: const Icon(Icons.wb_sunny_rounded,
                      color: Palette.tangerineDeep),
                  title: Text(L10n.t('notifSettings.to')),
                  trailing: Text(
                    _clock(state.quietEnd),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onTap:
                      quiet ? () => _pickQuiet(context, state, from: false) : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history_rounded, color: Palette.pine),
              title: Text(L10n.t('notifSettings.history')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).pushNamed('/notifications'),
            ),
          ),
        ],
      ),
    );
  }
}
