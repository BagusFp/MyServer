import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/pin_service.dart';
import '../../core/confirm.dart';

class PinSettingsScreen extends StatefulWidget {
  const PinSettingsScreen({super.key});

  @override
  State<PinSettingsScreen> createState() => _PinSettingsScreenState();
}

class _PinSettingsScreenState extends State<PinSettingsScreen> {
  bool _enabled = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final enabled = await PinService.instance.hasPin();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _loaded = true;
    });
  }

  Future<String?> _askPin(String title) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.surface,
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 8,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'PIN', counterText: ''),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(L10n.t('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(L10n.t('common.save'))),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  void _toast(String text) {
    if (!mounted) return;
    snack(context, text);
  }

  Future<void> _create() async {
    final first = await _askPin(L10n.t('pin.setTitle'));
    if (first == null || !mounted) return;
    if (first.length < 4) {
      _toast(L10n.t('pin.hint'));
      return;
    }
    final second = await _askPin(L10n.t('pin.confirm'));
    if (second == null || !mounted) return;
    if (second != first) {
      _toast(L10n.t('pin.mismatch'));
      return;
    }
    await PinService.instance.setPin(first);
    await _refresh();
    _toast(L10n.t('pinSettings.saved'));
  }

  Future<void> _change() async {
    final current = await _askPin(L10n.t('pin.current'));
    if (current == null || !mounted) return;
    if (!await PinService.instance.verify(current)) {
      _toast(L10n.t('pinSettings.wrongCurrent'));
      return;
    }
    final first = await _askPin(L10n.t('pin.setTitle'));
    if (first == null || !mounted) return;
    if (first.length < 4) {
      _toast(L10n.t('pin.hint'));
      return;
    }
    final second = await _askPin(L10n.t('pin.confirm'));
    if (second == null || !mounted) return;
    if (second != first) {
      _toast(L10n.t('pin.mismatch'));
      return;
    }
    await PinService.instance.setPin(first);
    await _refresh();
    _toast(L10n.t('pinSettings.saved'));
  }

  Future<void> _disable() async {
    final current = await _askPin(L10n.t('pin.current'));
    if (current == null || !mounted) return;
    if (!await PinService.instance.verify(current)) {
      _toast(L10n.t('pinSettings.wrongCurrent'));
      return;
    }
    await PinService.instance.clear();
    await _refresh();
    _toast(L10n.t('pin.disabled'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('pinSettings.title'))),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                SoftCard(
                  color: _enabled ? Palette.neoGreen : Palette.creamSoft,
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: _enabled ? Palette.pine : Palette.inkSoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Palette.neoBorder, width: 2.5),
                        ),
                        child: Icon(
                          _enabled ? Icons.lock_rounded : Icons.lock_open_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _enabled
                                  ? L10n.t('pinSettings.on')
                                  : L10n.t('pinSettings.off'),
                              style: const TextStyle(
                                color: Palette.ink,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              L10n.t('settings.pinLockSub'),
                              style: const TextStyle(
                                color: Palette.inkSoft,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _enabled ? _change : _create,
                  icon: Icon(_enabled ? Icons.password_rounded : Icons.add_rounded),
                  label: Text(_enabled
                      ? L10n.t('pinSettings.change')
                      : L10n.t('pinSettings.set')),
                ),
                if (_enabled) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _disable,
                    icon: const Icon(Icons.lock_open_rounded, color: Palette.rose),
                    label: Text(
                      L10n.t('pinSettings.disable'),
                      style: const TextStyle(color: Palette.rose),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                SoftCard(
                  color: Palette.neoYellow.withValues(alpha: 0.5),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_rounded,
                          color: Palette.tangerineDeep),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          L10n.t('pinSettings.recovery'),
                          style: const TextStyle(
                            color: Palette.ink,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
