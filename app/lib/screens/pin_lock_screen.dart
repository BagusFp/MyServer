import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/pin_service.dart';
import '../state/app_state.dart';

class PinLockScreen extends StatefulWidget {
  const PinLockScreen({super.key});

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final pin = _controller.text.trim();
    if (pin.length < 4) {
      setState(() => _error = L10n.t('pin.hint'));
      return;
    }

    // Sedang lockout karena terlalu banyak percobaan salah?
    final locked = await PinService.instance.pinLockoutRemaining();
    if (!mounted) return;
    if (locked != null) {
      setState(() {
        _error = L10n.t(
          'pin.lockedOut',
          {'seconds': '${locked.inSeconds + 1}'},
        );
        _controller.clear();
      });
      HapticFeedback.heavyImpact();
      return;
    }

    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await PinService.instance.verify(pin);
    if (!mounted) return;
    if (!ok) {
      // Mungkin baru saja kena lockout setelah percobaan ini.
      final nowLocked = await PinService.instance.pinLockoutRemaining();
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = nowLocked != null
            ? L10n.t('pin.lockedOut', {'seconds': '${nowLocked.inSeconds + 1}'})
            : L10n.t('pin.wrong');
        _controller.clear();
      });
      HapticFeedback.heavyImpact();
      return;
    }
    final state = context.read<AppState>();
    Navigator.of(context).pushReplacementNamed(
      state.isConnected ? '/home' : '/connect',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SoftCard(
              padding: const EdgeInsets.all(26),
              radius: 28,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/icon/cat.png', width: 92, height: 92),
                  const SizedBox(height: 16),
                  Text(
                    L10n.t('pin.title'),
                    style: context.theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    L10n.t('pin.subtitle'),
                    style: context.theme.textTheme.bodySmall
                        ?.copyWith(color: context.textSoft),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _controller,
                    focusNode: _focus,
                    autofocus: true,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _unlock(),
                    decoration: InputDecoration(
                      labelText: L10n.t('pin.enter'),
                      counterText: '',
                      prefixIcon: const Icon(Icons.lock_rounded),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!,
                        style: const TextStyle(color: Palette.rose)),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _checking ? null : _unlock,
                      child: Text(_checking
                          ? L10n.t('pin.checking')
                          : L10n.t('pin.unlock')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
