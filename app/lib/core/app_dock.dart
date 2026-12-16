import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/l10n.dart';
import '../core/theme.dart';

class _Destination {
  const _Destination(this.icon, this.activeIcon, this.label);

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

double _rubberBandClamp(
  double val,
  double minVal,
  double maxVal, {
  double overscroll = 14,
}) {
  if (val < minVal) {
    final excess = minVal - val;
    return minVal - overscroll * (1 - math.exp(-excess / 42));
  }
  if (val > maxVal) {
    final excess = val - maxVal;
    return maxVal + overscroll * (1 - math.exp(-excess / 42));
  }
  return val;
}

/// Dock bawah mengambang bergaya Liquid Glass: 4 tab utama (Dashboard, Web,
/// File, AI) dengan lensa kaca interaktif (tap & drag dengan fisika pegas).
class AppDock extends StatefulWidget {
  const AppDock({
    super.key,
    required this.index,
    required this.onDestination,
  });

  final int index;
  final ValueChanged<int> onDestination;

  @override
  State<AppDock> createState() => _AppDockState();
}

class _AppDockState extends State<AppDock> with SingleTickerProviderStateMixin {
  static const double _barHeight = 64;
  static const double _pad = 5;

  late final Ticker _ticker;
  Duration? _lastTick;
  Timer? _settleTimer;

  // State fisika lensa (hanya berjalan saat animasi/drag, berhenti saat diam).
  double _x = 0;
  double _vx = 0;
  double _targetX = 0;
  double _lift = 0;
  double _vLift = 0;
  double _targetLift = 0;
  bool _dragging = false;
  bool _initialized = false;

  double _barWidth = 0;
  double _slotWidth = 0;

  // State gestur pointer.
  double _downLocalX = 0;
  double _startCenterX = 0;
  DateTime _downAt = DateTime.now();
  bool _didDrag = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant AppDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && _slotWidth > 0 && !_dragging) {
      _targetX = _tabCenter(widget.index);
      _ensureRunning();
    }
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  double _tabCenter(int idx) => _pad + (idx + 0.5) * _slotWidth;

  int _nearestIndex(double x, int count) {
    if (_slotWidth <= 0) return 0;
    final raw = ((x - _pad) / _slotWidth - 0.5).round();
    return raw.clamp(0, count - 1);
  }

  void _ensureRunning() {
    if (!_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastTick ?? elapsed;
    _lastTick = elapsed;
    final dt = ((elapsed - prev).inMicroseconds / 1e6).clamp(0.001, 0.032);

    final posStiffness = _dragging ? 540.0 : 280.0;
    final posDamping = _dragging ? 31.0 : 20.5;
    final ax = (_targetX - _x) * posStiffness - _vx * posDamping;
    _vx += ax * dt;
    _x += _vx * dt;

    final liftStiffness = _targetLift > _lift ? 420.0 : 280.0;
    final liftDamping = _targetLift > _lift ? 23.0 : 22.0;
    final aLift = (_targetLift - _lift) * liftStiffness - _vLift * liftDamping;
    _vLift += aLift * dt;
    _lift = (_lift + _vLift * dt).clamp(0.0, 1.25);

    final settled = !_dragging &&
        (_targetX - _x).abs() < 0.06 &&
        _vx.abs() < 0.35 &&
        (_targetLift - _lift).abs() < 0.002 &&
        _vLift.abs() < 0.015;

    if (settled) {
      _x = _targetX;
      _vx = 0;
      _lift = _targetLift;
      _vLift = 0;
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  void _commitTab(int idx, int count, {bool withFlight = false}) {
    final clamped = idx.clamp(0, count - 1);
    _targetX = _tabCenter(clamped);

    if (withFlight) {
      _targetLift = 1;
      _settleTimer?.cancel();
      _settleTimer = Timer(const Duration(milliseconds: 210), () {
        if (!mounted || _dragging) return;
        _targetLift = 0;
        _ensureRunning();
      });
    }

    if (clamped != widget.index) {
      HapticFeedback.selectionClick();
      widget.onDestination(clamped);
    }
    _ensureRunning();
  }

  void _onPointerDown(PointerDownEvent e, int count) {
    if (_slotWidth <= 0) return;
    _settleTimer?.cancel();
    _settleTimer = null;

    final localX = e.localPosition.dx;
    final touchedIdx = _nearestIndex(localX, count);
    final exactCenter = _tabCenter(touchedIdx);

    _dragging = true;
    _targetLift = 1;
    _targetX = exactCenter;
    _downLocalX = localX;
    _startCenterX = exactCenter;
    _downAt = DateTime.now();
    _didDrag = false;
    _ensureRunning();
  }

  void _onPointerMove(PointerMoveEvent e, int count) {
    if (!_dragging || _slotWidth <= 0) return;
    final deltaX = e.localPosition.dx - _downLocalX;
    if (!_didDrag) {
      if (deltaX.abs() <= 3) return;
      _didDrag = true;
    }
    final minX = _tabCenter(0);
    final maxX = _tabCenter(count - 1);
    _targetX = _rubberBandClamp(_startCenterX + deltaX, minX, maxX);
    _ensureRunning();
  }

  void _onPointerEnd(int count) {
    if (!_dragging) return;
    _dragging = false;

    final elapsedMs = DateTime.now().difference(_downAt).inMilliseconds;
    final isQuickTap = !_didDrag && elapsedMs < 240;
    final projectedX = _didDrag ? _targetX + _vx * 0.03 : _targetX;
    final targetIdx = _nearestIndex(projectedX, count);

    if (isQuickTap) {
      _commitTab(targetIdx, count, withFlight: true);
    } else {
      _targetLift = 0;
      _commitTab(targetIdx, count, withFlight: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final destinations = <_Destination>[
      _Destination(Icons.space_dashboard_outlined, Icons.space_dashboard_rounded,
          L10n.t('nav.dashboard')),
      _Destination(
          Icons.language_rounded, Icons.language_rounded, L10n.t('nav.web')),
      _Destination(
          Icons.folder_outlined, Icons.folder_rounded, L10n.t('nav.files')),
      _Destination(Icons.auto_awesome_outlined, Icons.auto_awesome_rounded,
          L10n.t('nav.ai')),
    ];

    final isDark = context.isDark;
    final activeColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF007AFF);
    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.78)
        : const Color(0xFF09090B);

    return SafeArea(
      top: false,
      left: false,
      right: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final inner = math.max(0.0, width - _pad * 2);
                  final slotW = inner / destinations.length;

                  if ((_barWidth - width).abs() > 0.5 || !_initialized) {
                    _barWidth = width;
                    _slotWidth = slotW;
                    final centerX = _tabCenter(widget.index);
                    if (!_initialized) {
                      _x = centerX;
                      _targetX = centerX;
                      _initialized = true;
                    } else if (!_dragging) {
                      _x = centerX;
                      _targetX = centerX;
                    }
                  }

                  final clampedLift = _lift.clamp(0.0, 1.18);
                  final visualLift = _lift.clamp(0.0, 1.0);
                  final restW = _slotWidth;
                  final restH = _barHeight - 8;
                  final liftedW = _slotWidth + 18;
                  final liftedH = _barHeight + 12;

                  final velNorm = (_vx.abs() / 1150).clamp(0.0, 1.0);
                  final velStretchX = 1 + velNorm * 0.24 * visualLift;
                  final velSquashY = 1 - velNorm * 0.12 * visualLift;

                  final w =
                      (restW + (liftedW - restW) * clampedLift) * velStretchX;
                  final h = math.max(
                    restH,
                    (restH + (liftedH - restH) * clampedLift) * velSquashY,
                  );
                  final bx = _x - w / 2;
                  final by = _barHeight / 2 - h / 2;
                  final lensRect = Rect.fromLTWH(bx, by, w, h);

                  final restOpacity = (1 - visualLift * 1.9).clamp(0.0, 1.0);
                  final shellOpacity = (visualLift * 1.25).clamp(0.0, 1.0);
                  final mag = 1 + 0.14 * visualLift;
                  final tx = w / 2 - _x * mag;
                  final ty = h / 2 - (_barHeight / 2) * mag;

                  return Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => _onPointerDown(e, destinations.length),
                    onPointerMove: (e) => _onPointerMove(e, destinations.length),
                    onPointerUp: (_) => _onPointerEnd(destinations.length),
                    onPointerCancel: (_) => _onPointerEnd(destinations.length),
                    child: SizedBox(
                      height: _barHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Base kaca buram (Liquid Glass Pill)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                        alpha: isDark ? 0.42 : 0.18),
                                    blurRadius: 24,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                      sigmaX: 14, sigmaY: 14),
                                  child: CustomPaint(
                                    foregroundPainter: _SpecularRimPainter(
                                      isDark: isDark,
                                      chromatic: false,
                                      strokeWidth: 1.3,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: isDark
                                              ? [
                                                  const Color(0xFF1A2330)
                                                      .withValues(alpha: 0.44),
                                                  const Color(0xFF111822)
                                                      .withValues(alpha: 0.30),
                                                  const Color(0xFF16202C)
                                                      .withValues(alpha: 0.38),
                                                ]
                                              : [
                                                  Colors.white
                                                      .withValues(alpha: 0.52),
                                                  Colors.white
                                                      .withValues(alpha: 0.34),
                                                  Colors.white
                                                      .withValues(alpha: 0.44),
                                                ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Layer 1: ikon dasar (terpotong rapi tepat di bawah lensa)
                          Positioned.fill(
                            child: ClipPath(
                              clipper: _InvertedPillClipper(lensRect),
                              child: _TabsRow(
                                destinations: destinations,
                                activeIndex: widget.index,
                                color: baseColor,
                                forceActiveIcons: false,
                              ),
                            ),
                          ),

                          // Layer 2: tetesan lensa Liquid Glass
                          if (_slotWidth > 0)
                            Positioned(
                              left: bx,
                              top: by,
                              width: w,
                              height: h,
                              child: IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(h / 2),
                                    boxShadow: shellOpacity > 0.02
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withValues(
                                                alpha: (isDark ? 0.32 : 0.16) *
                                                    shellOpacity,
                                              ),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(h / 2),
                                    child: Stack(
                                      children: [
                                        // Preenchimento halus saat diam
                                        if (restOpacity > 0.01)
                                          Positioned.fill(
                                            child: Opacity(
                                              opacity: restOpacity,
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          h / 2),
                                                  color: isDark
                                                      ? Colors.white.withValues(
                                                          alpha: 0.12)
                                                      : Colors.black.withValues(
                                                          alpha: 0.075),
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: isDark
                                                                ? 0.16
                                                                : 0.55),
                                                    width: 0.8,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),

                                        // Ikon aksen yang diperbesar di dalam lensa
                                        Positioned(
                                          left: 0,
                                          top: 0,
                                          width: width,
                                          height: _barHeight,
                                          child: Transform(
                                            alignment: Alignment.topLeft,
                                            transform:
                                                Matrix4.translationValues(
                                                    tx, ty, 0)
                                                  ..scaleByDouble(
                                                      mag, mag, 1.0, 1.0),
                                            child: _TabsRow(
                                              destinations: destinations,
                                              activeIndex: widget.index,
                                              color: activeColor,
                                              forceActiveIcons: true,
                                            ),
                                          ),
                                        ),

                                        // Cangkang optik Liquid Glass + dispersi kromatik
                                        if (shellOpacity > 0.01)
                                          Positioned.fill(
                                            child: Opacity(
                                              opacity: shellOpacity,
                                              child: CustomPaint(
                                                foregroundPainter:
                                                    _SpecularRimPainter(
                                                  isDark: isDark,
                                                  chromatic: true,
                                                  strokeWidth: 1.6,
                                                ),
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            h / 2),
                                                    gradient: RadialGradient(
                                                      center: Alignment.center,
                                                      radius: 0.85,
                                                      colors: [
                                                        Colors.white.withValues(
                                                            alpha: 0.02),
                                                        Colors.white.withValues(
                                                            alpha: isDark
                                                                ? 0.09
                                                                : 0.12),
                                                        Colors.white.withValues(
                                                            alpha: isDark
                                                                ? 0.22
                                                                : 0.28),
                                                      ],
                                                      stops: const [
                                                        0.45,
                                                        0.85,
                                                        1.0
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ),
        ),
      ),
    );
  }
}

class _TabsRow extends StatelessWidget {
  const _TabsRow({
    required this.destinations,
    required this.activeIndex,
    required this.color,
    required this.forceActiveIcons,
  });

  final List<_Destination> destinations;
  final int activeIndex;
  final Color color;
  final bool forceActiveIcons;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _AppDockState._pad),
      child: Row(
        children: [
          for (var i = 0; i < destinations.length; i++)
            Expanded(
              child: Semantics(
                selected: i == activeIndex,
                button: true,
                label: destinations[i].label,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      forceActiveIcons || i == activeIndex
                          ? destinations[i].activeIcon
                          : destinations[i].icon,
                      size: 21,
                      color: color,
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        destinations[i].label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.15,
                          fontWeight: forceActiveIcons
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Memotong area lensa dari layer ikon dasar agar tidak tumpang tindih.
class _InvertedPillClipper extends CustomClipper<Path> {
  const _InvertedPillClipper(this.hole);

  final Rect hole;

  @override
  Path getClip(Size size) {
    final outer = Rect.fromLTWH(-40, -40, size.width + 80, size.height + 80);
    final r = math.max(0.0, math.min(hole.width, hole.height) / 2);
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outer)
      ..addRRect(RRect.fromRectAndRadius(hole, Radius.circular(r)));
  }

  @override
  bool shouldReclip(covariant _InvertedPillClipper oldClipper) =>
      oldClipper.hole != hole;
}

/// Melukis tepi spekular atas-bawah + dispersi kromatik cyan/oranye ala Liquid Glass.
class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.isDark,
    required this.chromatic,
    required this.strokeWidth,
  });

  final bool isDark;
  final bool chromatic;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth / 2);
    final r = math.min(inset.width, inset.height) / 2;
    final rrect = RRect.fromRectAndRadius(inset, Radius.circular(r));

    final specPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.34),
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.22),
              ]
            : [
                Colors.white.withValues(alpha: 0.96),
                Colors.white.withValues(alpha: 0.28),
                Colors.white.withValues(alpha: 0.86),
              ],
      ).createShader(rect);
    canvas.drawRRect(rrect, specPaint);

    if (chromatic) {
      final chromaPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 0.4
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          stops: [0.0, 0.20, 0.80, 1.0],
          colors: [
            Color(0x8838BDF8),
            Colors.transparent,
            Colors.transparent,
            Color(0x73FB923C),
          ],
        ).createShader(rect);
      canvas.drawRRect(rrect, chromaPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpecularRimPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.chromatic != chromatic ||
      oldDelegate.strokeWidth != strokeWidth;
}
