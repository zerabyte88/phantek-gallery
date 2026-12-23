import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/settings_model.dart';
import '../providers/settings_provider.dart';

/// AppBar title with optional animated theme border.
class AnimatedFlameTitle extends ConsumerStatefulWidget {
  final String title;

  const AnimatedFlameTitle({
    super.key,
    this.title = 'Phantek',
  });

  @override
  ConsumerState<AnimatedFlameTitle> createState() => _AnimatedFlameTitleState();
}

class _AnimatedFlameTitleState extends ConsumerState<AnimatedFlameTitle>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _isAppActive = true;
  bool _isRouteCurrent = true;

  // Snowfall (Snow Blue)
  static const _darkColors = [
    Color(0xFF38BDF8),
    Color(0xFF7DD3FC),
    Color(0xFFBAE6FD),
    Color(0xFF0284C7),
    Color(0xFF38BDF8),
  ];

  // Midnight (Midnight Purple)
  static const _amoledColors = [
    Color(0xFFA78BFA),
    Color(0xFFC4B5FD),
    Color(0xFF818CF8),
    Color(0xFFDDD6FE),
    Color(0xFF7C3AED),
    Color(0xFFA78BFA),
  ];

  // Sakura (Sakura Pink)
  static const _sakuraColors = [
    Color(0xFFF472B6),
    Color(0xFFFDA4AF),
    Color(0xFFFBCFE8),
    Color(0xFFFB7185),
    Color(0xFFF472B6),
  ];

  // Sunlight (Warm Golden Yellow)
  static const _lightColors = [
    Color(0xFFF59E0B),
    Color(0xFFFBBF24),
    Color(0xFFFDE68A),
    Color(0xFFD97706),
    Color(0xFFF59E0B),
  ];

  // Clean Light (Royal Sapphire Blue)
  static const _cleanLightColors = [
    Color(0xFF2563EB),
    Color(0xFF3B82F6),
    Color(0xFF60A5FA),
    Color(0xFF1D4ED8),
    Color(0xFF2563EB),
  ];

  // AMOLED Pure / Dark Mode (Cobalt Blue)
  static const _amoledPureColors = [
    Color(0xFF3B82F6),
    Color(0xFF60A5FA),
    Color(0xFF93C5FD),
    Color(0xFF1D4ED8),
    Color(0xFF3B82F6),
  ];

  @override
  void initState() {
    super.initState();
    final ls = WidgetsBinding.instance.lifecycleState;
    _isAppActive = ls == null || ls == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _syncAnimationPlayback();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isRouteCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _syncAnimationPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;
    _syncAnimationPlayback();
  }

  void _syncAnimationPlayback() {
    final shouldAnimate = _isAppActive && _isRouteCurrent;
    if (shouldAnimate) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(
      settingsNotifierProvider.select((s) => s.themeMode),
    );
    final customAccentColor = ref.watch(
      settingsNotifierProvider.select((s) => s.customAccentColor),
    );

    final effectiveMode = switch (themeMode) {
      AppThemeMode.system => theme.brightness == Brightness.dark
          ? AppThemeMode.amoledPure
          : AppThemeMode.cleanLight,
      _ => themeMode,
    };

    final (baseColors, icon, baseIconStart, baseIconEnd) =
        switch (effectiveMode) {
      AppThemeMode.amoledMidnight => (
          _amoledColors,
          Icons.nights_stay_rounded,
          const Color(0xFFA78BFA),
          const Color(0xFFDDD6FE),
        ),
      AppThemeMode.amoledPure => (
          _amoledPureColors,
          Icons.dark_mode_rounded,
          const Color(0xFF3B82F6),
          const Color(0xFF93C5FD),
        ),
      AppThemeMode.amoledSakura => (
          _sakuraColors,
          Icons.local_florist_rounded,
          const Color(0xFFF472B6),
          const Color(0xFFFDA4AF),
        ),
      AppThemeMode.cleanLight => (
          _cleanLightColors,
          Icons.light_mode_rounded,
          const Color(0xFF2563EB),
          const Color(0xFF60A5FA),
        ),
      AppThemeMode.amoledSnowfall => (
          _darkColors,
          Icons.ac_unit_rounded,
          const Color(0xFF38BDF8),
          const Color(0xFFBAE6FD),
        ),
      AppThemeMode.light => (
          _lightColors,
          Icons.wb_sunny_rounded,
          const Color(0xFFF59E0B),
          const Color(0xFFFDE68A),
        ),
      AppThemeMode.system => (
          _amoledPureColors,
          Icons.dark_mode_rounded,
          const Color(0xFF3B82F6),
          const Color(0xFF93C5FD),
        ),
    };

    final List<Color> colors;
    final Color iconStartColor;
    final Color iconEndColor;
    if (customAccentColor != null) {
      final accent = Color(customAccentColor);
      final hsl = HSLColor.fromColor(accent);
      final light =
          hsl.withLightness((hsl.lightness + 0.14).clamp(0.0, 0.92)).toColor();
      final bright =
          hsl.withLightness((hsl.lightness + 0.24).clamp(0.0, 0.96)).toColor();
      final deep =
          hsl.withLightness((hsl.lightness - 0.12).clamp(0.15, 1.0)).toColor();
      colors = [accent, light, bright, deep, accent];
      iconStartColor = accent;
      iconEndColor = bright;
    } else {
      colors = baseColors;
      iconStartColor = baseIconStart;
      iconEndColor = baseIconEnd;
    }

    final staticText = Text(
      widget.title,
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: theme.colorScheme.onSurface,
      ),
    );

    return RepaintBoundary(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: CustomPaint(
          painter: _FlameBorderPainter(
            progress: _controller,
            colors: colors,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: theme.colorScheme.surface.withValues(alpha: 0.85),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final iconColor = Color.lerp(
                      iconStartColor,
                      iconEndColor,
                      (math.sin(_controller.value * 2 * math.pi) + 1) / 2,
                    );
                    return Icon(
                      icon,
                      size: 17,
                      color: iconColor,
                    );
                  },
                ),
                const SizedBox(width: 6),
                staticText,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FlameBorderPainter extends CustomPainter {
  final Animation<double> progress;
  final List<Color> colors;
  final List<Color> _glowColors;

  static const MaskFilter _glowMaskFilter =
      MaskFilter.blur(BlurStyle.normal, 3.0);
  static const Radius _rrectRadius = Radius.circular(18);

  _FlameBorderPainter({
    required this.progress,
    required this.colors,
  })  : _glowColors = colors
            .map((c) => c.withValues(alpha: 0.48))
            .toList(growable: false),
        super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, _rrectRadius);
    final rotation = GradientRotation(progress.value * 2 * math.pi);

    final glowPaint = Paint()
      ..shader = SweepGradient(
        colors: _glowColors,
        transform: rotation,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..maskFilter = _glowMaskFilter;

    canvas.drawRRect(rrect, glowPaint);

    final borderPaint = Paint()
      ..shader = SweepGradient(
        colors: colors,
        transform: rotation,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    canvas.drawRRect(rrect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _FlameBorderPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.colors != colors;
  }
}
