import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/app_dock.dart';
import 'core/l10n.dart';
import 'core/theme.dart';
import 'data/models.dart';
import 'screens/about_screen.dart';
import 'screens/alert_actions.dart';
import 'screens/audit_log_screen.dart';
import 'screens/backup_center_screen.dart';
import 'screens/connect_screen.dart';
import 'screens/disk_rescue_screen.dart';
import 'screens/doctor_screen.dart';
import 'screens/hermes_chat_screen.dart';
import 'screens/monitoring_screen.dart';
import 'screens/security_screen.dart';
import 'screens/ssl_monitor_screen.dart';
import 'screens/transfers_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/file_browser_screen.dart';
import 'screens/docker_screen.dart';
import 'screens/logs_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/ops_screen.dart';
import 'screens/pin_lock_screen.dart';
import 'screens/playbooks_screen.dart';
import 'screens/processes_screen.dart';
import 'screens/push_alerts_screen.dart';
import 'screens/servers_screen.dart';
import 'screens/services_screen.dart';
import 'screens/settings/diagnostics_screen.dart';
import 'screens/settings/notifications_settings_screen.dart';
import 'screens/settings/pin_settings_screen.dart';
import 'screens/settings/widget_settings_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/terminal_screen.dart';
import 'screens/web_apps_screen.dart';
import 'services/notification_service.dart';
import 'services/pin_service.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await NotificationService.init();

  /// Kalau ada error build, tampilkan di layar supaya tidak cuma putih.
  /// Berguna untuk diagnosa di perangkat tanpa adb/logcat.
  ErrorWidget.builder = (details) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Palette.cream,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SelectableText(
            'Aplikasi error:\n\n${details.exception}\n\n${details.stack ?? ''}',
            style: const TextStyle(
              color: Palette.rose,
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
      ),
    );
  };

  runApp(const ServerSakuApp());
}

class ServerSakuApp extends StatelessWidget {
  const ServerSakuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState()..bootstrap(),
      child: const AppView(),
    );
  }
}

/// MaterialApp dibuat sekali dengan konfigurasi tetap. Mengganti `home` ke
/// `routes` setelah loading bisa membuat Navigator memegang route lama dan
/// menyebabkan layar putih (null check pada `widget.home`).
class AppView extends StatefulWidget {
  const AppView({super.key});

  @override
  State<AppView> createState() => _AppViewState();
}

class _AppViewState extends State<AppView> {
  NotificationActionIntent? _deferredIntent;
  String? _themeKey;
  ThemeData? _lightTheme;
  ThemeData? _darkTheme;

  @override
  void initState() {
    super.initState();
    NotificationService.actionTick.addListener(_onNotificationAction);
    // Notifikasi yang membuka aplikasi sudah mengisi pendingAction sebelum
    // runApp; ambil setelah frame pertama.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onNotificationAction();
    });
  }

  @override
  void dispose() {
    NotificationService.actionTick.removeListener(_onNotificationAction);
    super.dispose();
  }

  void _onNotificationAction() {
    final intent = NotificationService.takePendingAction();
    if (intent == null) return;
    _handleIntent(intent);
  }

  void _handleIntent(NotificationActionIntent intent) {
    final state = context.read<AppState>();
    final needsConnection =
        intent.action == 'restart' ||
            intent.action == 'logs' ||
            intent.action == 'diskRescue' ||
            intent.action == 'ssl';
    if (needsConnection && !state.isConnected) {
      // Aksi dari notifikasi saat aplikasi mati: tunggu koneksi siap.
      _deferredIntent = intent;
      return;
    }
    _deferredIntent = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navContext = NotificationService.navigatorKey.currentContext;
      if (navContext == null || !navContext.mounted) return;
      await handleNotificationIntent(navContext, intent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.select<
        AppState,
        ({
          bool dark,
          String themeId,
          int? customAccent,
          String fontPair,
          bool dynamicColor,
          int? accentColor,
          String language,
          bool isConnected,
        })>(
      (s) => (
        dark: s.dark,
        themeId: s.themeId,
        customAccent: s.customAccent,
        fontPair: s.fontPair,
        dynamicColor: s.dynamicColor,
        accentColor: s.accentColor,
        language: s.language,
        isConnected: s.isConnected,
      ),
    );
    if (_deferredIntent != null && cfg.isConnected) {
      final intent = _deferredIntent!;
      _deferredIntent = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final navContext = NotificationService.navigatorKey.currentContext;
        if (navContext == null || !navContext.mounted) return;
        handleNotificationIntent(navContext, intent);
      });
    }
    final customAccent = cfg.customAccent != null
        ? Color(cfg.customAccent!)
        : cfg.dynamicColor && cfg.accentColor != null
            ? Color(cfg.accentColor!)
            : null;
    final nextThemeKey =
        '${cfg.themeId}|${cfg.fontPair}|${customAccent?.toARGB32()}';
    if (_themeKey != nextThemeKey || _lightTheme == null || _darkTheme == null) {
      _themeKey = nextThemeKey;
      final preset = AppThemes.byId(cfg.themeId);
      _lightTheme = buildTheme(
        Brightness.light,
        preset: preset,
        fontId: cfg.fontPair,
        seedColor: customAccent,
      );
      _darkTheme = buildTheme(
        Brightness.dark,
        preset: preset,
        fontId: cfg.fontPair,
        seedColor: customAccent,
      );
    }
    Widget app() => MaterialApp(
          navigatorKey: NotificationService.navigatorKey,
          title: 'MyServer',
          debugShowCheckedModeBanner: false,
          theme: _lightTheme,
          darkTheme: _darkTheme,
          themeMode: cfg.dark ? ThemeMode.dark : ThemeMode.light,
          locale: L10n.locale,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          initialRoute: '/',
          routes: {
            '/': (_) => const SplashScreen(),
            '/connect': (_) => const ConnectScreen(),
            '/home': (_) => const MainShell(),
            '/ai': (_) => const MainShell(initialIndex: 3),
            '/files': (_) => const MainShell(initialIndex: 2),
            '/services': (_) => const ServicesScreen(),
            '/terminal': (_) => const TerminalScreen(),
            '/ops': (_) => const OpsScreen(),
            '/ops/logs': (_) => const LogsScreen(),
            '/ops/docker': (_) => const DockerScreen(),
            '/ops/processes': (_) => const ProcessesScreen(),
            '/ops/playbooks': (_) => const PlaybooksScreen(),
            '/ops/disk': (_) => const DiskRescueScreen(),
            '/ops/doctor': (_) => const DoctorScreen(),
            '/ops/ssl': (_) => const SslMonitorScreen(),
            '/ops/backup': (_) => const BackupCenterScreen(),
            '/ops/security': (_) => const SecurityScreen(),
            '/audit': (_) => const AuditLogScreen(),
            '/transfers': (_) => const TransfersScreen(),
            '/settings/monitoring': (_) => const MonitoringScreen(),
            '/servers': (_) => const ServersScreen(),
            '/notifications': (_) => const NotificationsScreen(),
            '/about': (_) => const AboutScreen(),
            '/settings': (_) => const SettingsScreen(),
            '/settings/notifications': (_) =>
                const NotificationsSettingsScreen(),
            '/settings/push': (_) => const PushAlertsScreen(),
            '/settings/widget': (_) => const WidgetSettingsScreen(),
            '/settings/pin': (_) => const PinSettingsScreen(),
            '/settings/diagnostics': (_) => const DiagnosticsScreen(),
            '/pin': (_) => const PinLockScreen(),
          },
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness:
            cfg.dark ? Brightness.light : Brightness.dark,
        systemNavigationBarIconBrightness:
            cfg.dark ? Brightness.light : Brightness.dark,
      ),
      child: app(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _navigated = false;

  Future<void> _navigate(AppState state) async {
    if (_navigated || !mounted) return;
    _navigated = true;
    var locked = false;
    try {
      locked = await PinService.instance.hasPin();
    } catch (_) {
      locked = false;
    }
    if (!mounted) return;
    final target = locked
        ? '/pin'
        : (state.isConnected ? (state.pendingRoute ?? '/home') : '/connect');
    state.pendingRoute = null;
    // Jangan pakai addPostFrameCallback setelah await: saat layar diam tanpa
    // animasi, tidak ada frame baru yang dijadwalkan sehingga navigasi bisa macet.
    Navigator.of(context).pushReplacementNamed(target);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.ready && !_navigated) {
      Future<void>.microtask(() => _navigate(state));
    }

    return const Scaffold(
      body: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  late final List<Widget?> _mountedPages = List<Widget?>.filled(4, null);

  static Widget _buildPage(int i) => switch (i) {
        0 => const DashboardScreen(),
        1 => const WebAppsScreen(),
        2 => const FileBrowserScreen(),
        _ => const HermesChatScreen(),
      };

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, 3);
    _mountedPages[_index] = _buildPage(_index);
  }

  @override
  Widget build(BuildContext context) {
    // Dengar perubahan bahasa supaya label dock ikut berubah.
    context.select<AppState, String>((s) => s.language);
    _mountedPages[_index] ??= _buildPage(_index);
    // Saat keyboard muncul, dock disembunyikan supaya tidak tertutup IME.
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      // Klik back dua kali untuk keluar aplikasi, sekali lagi tampil notif.
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: Scaffold(
        extendBody: true,
        // Edge-to-edge: konten tidak boleh tertutup status bar / notch.
        body: SafeArea(
          top: true,
          bottom: false,
          child: IndexedStack(
            index: _index,
            children: [
              for (var i = 0; i < _mountedPages.length; i++)
                _mountedPages[i] ?? const SizedBox.shrink(),
            ],
          ),
        ),
        bottomNavigationBar: keyboardVisible
            ? null
            : AppDock(
                index: _index,
                onDestination: (index) {
                  setState(() {
                    _index = index;
                    _mountedPages[index] ??= _buildPage(index);
                  });
                  // Saat tab Web dibuka, langsung pindai supaya domain baru
                  // muncul tanpa menunggu siklus watcher.
                  if (index == 1) {
                    context
                        .read<AppState>()
                        .refreshWebApps(showSpinner: true);
                  }
                },
              ),
      ),
    );
  }

  DateTime? _lastBackAt;

  void _handleSystemBack() {
    final now = DateTime.now();
    final last = _lastBackAt;
    _lastBackAt = now;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      // Kedua kali dalam 2 detik: keluar aplikasi.
      SystemNavigator.pop();
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(L10n.t('app.exitHint')),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
