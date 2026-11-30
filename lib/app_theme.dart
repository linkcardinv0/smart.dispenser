import 'dart:async';
import 'package:flutter/material.dart';

// ============================================================
// COLOURS  (soft clinical light palette)
// ============================================================
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFFEDF1F7); // page background
  static const Color surface = Colors.white; // cards, sheets, bars
  static const Color fieldFill = Color(0xFFF3F6FA); // inputs, inset rows

  static const Color ink = Color(0xFF13203C); // primary text
  static const Color inkSoft = Color(0xFF3D4C68); // secondary text
  static const Color inkMuted = Color(0xFF6B7A94); // captions, hints
  static const Color inkFaint = Color(0xFF9AA7BC); // disabled, placeholders

  static const Color primary = Color(0xFF3A8FCB); // brand blue
  static const Color primaryDeep = Color(0xFF2B73A8);
  static const Color primarySoft = Color(0xFFE1F0FB); // tinted panels
  static const Color onPrimary = Colors.white;

  static const Color border = Color(0xFFE2E8F1);
  static const Color divider = Color(0xFFE6ECF4);

  static const Color amber = Color(0xFFC8861A);
  static const Color success = Color(0xFF2E9E62);
  static const Color danger = Color(0xFFD14343);

  static const List<BoxShadow> softShadow = [
    BoxShadow(
      color: Color(0x1A1B2B4B),
      blurRadius: 18,
      offset: Offset(0, 6),
    ),
  ];

  static const List<BoxShadow> hoverShadow = [
    BoxShadow(
      color: Color(0x261B2B4B),
      blurRadius: 26,
      offset: Offset(0, 12),
    ),
  ];
}

// ============================================================
// THEME
// ============================================================
class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      error: AppColors.danger,
    );

    final base = ThemeData.light();

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      dividerColor: AppColors.divider,
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.primary),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}

// ============================================================
// SMALL HELPERS
// ============================================================

/// Passes the child through unchanged (used where blur/clip wrappers
/// used to be, so call sites stay simple).
class AppFlat extends StatelessWidget {
  final Widget child;
  const AppFlat({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

const Curve kEaseOutExpo = Cubic(0.16, 1, 0.3, 1);

// ============================================================
// MOTION: card with soft hover lift
// ============================================================
class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final double radius;
  final bool lift;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.radius = 20,
    this.lift = true,
    this.onTap,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final raised = _hover && widget.lift;
    return MouseRegion(
      cursor:
          widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: kEaseOutExpo,
          width: double.infinity,
          padding: widget.padding,
          transform: Matrix4.translationValues(0, raised ? -3 : 0, 0),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: widget.borderColor ?? AppColors.border),
            boxShadow: raised ? AppColors.hoverShadow : AppColors.softShadow,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

// ============================================================
// MOTION: smooth hover / press scale for icons, tabs, buttons
// ============================================================
class HoverScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double hoverScale;

  const HoverScale({
    super.key,
    required this.child,
    this.onTap,
    this.hoverScale = 1.06,
  });

  @override
  State<HoverScale> createState() => _HoverScaleState();
}

class _HoverScaleState extends State<HoverScale> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.95 : (_hover ? widget.hoverScale : 1.0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

// ============================================================
// MOTION: staggered fade + slide entrance
// ============================================================
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index; // stagger position
  final int baseDelayMs;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.baseDelayMs = 70,
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(
      Duration(milliseconds: 40 + widget.index * widget.baseDelayMs),
      () {
        if (mounted) setState(() => _visible = true);
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final show = _visible || reduce;
    return AnimatedOpacity(
      opacity: show ? 1 : 0,
      duration: const Duration(milliseconds: 600),
      curve: kEaseOutExpo,
      child: AnimatedSlide(
        offset: show ? Offset.zero : const Offset(0, 0.05),
        duration: const Duration(milliseconds: 600),
        curve: kEaseOutExpo,
        child: widget.child,
      ),
    );
  }
}

// ============================================================
// SMOOTH SCROLL  (Lenis-style eased mouse-wheel scrolling)
// Touch / drag / trackpad keep their native feel.
// ============================================================
class _SmoothScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  double? _target;
  int _token = 0;

  @override
  void pointerScroll(double delta) {
    // Small deltas = trackpad, already smooth: use default behaviour.
    if (delta.abs() < 40) {
      _target = null;
      super.pointerScroll(delta);
      return;
    }

    final base = (_target != null && isScrollingNotifier.value)
        ? _target!
        : pixels;
    final target = (base + delta).clamp(minScrollExtent, maxScrollExtent);
    _target = target;
    final token = ++_token;

    animateTo(
      target,
      duration: const Duration(milliseconds: 650),
      curve: kEaseOutExpo,
    ).whenComplete(() {
      if (token == _token) _target = null;
    });
  }
}

class SmoothScrollController extends ScrollController {
  SmoothScrollController({super.initialScrollOffset});

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _SmoothScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

/// Drop-in replacement for [SingleChildScrollView] with smooth wheel scrolling.
class SmoothScrollView extends StatefulWidget {
  final Widget? child;
  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;
  final ScrollPhysics? physics;

  const SmoothScrollView({
    super.key,
    this.child,
    this.padding,
    this.controller,
    this.physics,
  });

  @override
  State<SmoothScrollView> createState() => _SmoothScrollViewState();
}

class _SmoothScrollViewState extends State<SmoothScrollView> {
  late final SmoothScrollController _own = SmoothScrollController();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: widget.controller ?? _own,
      padding: widget.padding,
      physics: widget.physics,
      child: widget.child,
    );
  }
}