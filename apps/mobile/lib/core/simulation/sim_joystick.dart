import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'simulation.dart';

/// Joystick virtual 2D untuk menggerakkan posisi di Mode simulasi.
/// Atas = utara (`y = +1`), kanan = timur (`x = +1`).
class SimJoystick extends StatefulWidget {
  final void Function(double x, double y) onChanged;

  const SimJoystick({super.key, required this.onChanged});

  @override
  State<SimJoystick> createState() => _SimJoystickState();
}

class _SimJoystickState extends State<SimJoystick>
    with SingleTickerProviderStateMixin {
  static const double _baseSize = 128.0;
  static const double _knobSize = 56.0;
  static const double _maxRadius = (_baseSize - _knobSize) / 2.0;
  static const double _deadzone = 0.10;

  // Pegas tanpa memantul (damping ratio 1.0, response ~0.3 s).
  static final SpringDescription _spring = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 438.65,
    ratio: 1.0,
  );

  late final AnimationController _springController;
  Offset _offset = Offset.zero;
  Offset _releaseStart = Offset.zero;
  Offset _grabDelta = Offset.zero;
  bool _pressed = false;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();
    _springController = AnimationController.unbounded(vsync: this)
      ..addListener(_onSpringTick);
  }

  @override
  void dispose() {
    _springController.dispose();
    super.dispose();
  }

  void _onSpringTick() {
    if (!mounted) return;
    setState(() {
      _offset =
          Offset.lerp(_releaseStart, Offset.zero, _springController.value) ??
          Offset.zero;
    });
  }

  Offset get _center => const Offset(_baseSize / 2.0, _baseSize / 2.0);

  Offset _applyRubberBand(Offset raw) {
    final dist = raw.distance;
    if (dist <= _maxRadius || dist == 0) return raw;
    final excess = dist - _maxRadius;
    final damped =
        _maxRadius + (excess * _maxRadius) / (excess + _maxRadius * 1.5);
    return raw * (damped / dist);
  }

  void _emitDirection(Offset raw) {
    var nx = raw.dx / _maxRadius;
    var ny = -raw.dy / _maxRadius;
    final len = math.sqrt(nx * nx + ny * ny);
    if (len < _deadzone) {
      widget.onChanged(0.0, 0.0);
      return;
    }
    if (len > 1.0) {
      nx /= len;
      ny /= len;
    }
    widget.onChanged(nx.clamp(-1.0, 1.0), ny.clamp(-1.0, 1.0));
  }

  void _handlePanDown(DragDownDetails details) {
    _springController.stop();
    if (!_hapticFired) {
      HapticFeedback.selectionClick();
      _hapticFired = true;
    }
    setState(() {
      _pressed = true;
      _grabDelta = details.localPosition - (_center + _offset);
    });
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    final raw = details.localPosition - _center - _grabDelta;
    setState(() {
      _offset = _applyRubberBand(raw);
    });
    _emitDirection(raw);
  }

  void _handleRelease([Velocity? velocity]) {
    _hapticFired = false;
    widget.onChanged(0.0, 0.0);

    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disableAnimations || _offset.distance < 0.5) {
      _springController.stop();
      setState(() {
        _pressed = false;
        _offset = Offset.zero;
      });
      return;
    }

    _releaseStart = _offset;
    final dist = _releaseStart.distance;
    var initialVelocity = 0.0;
    if (velocity != null && dist > 0.001) {
      final dir = -_releaseStart / dist;
      final v = velocity.pixelsPerSecond;
      initialVelocity = (v.dx * dir.dx + v.dy * dir.dy) / dist;
    }

    setState(() => _pressed = false);
    _springController.value = 0.0;
    _springController.animateWith(
      SpringSimulation(_spring, 0.0, 1.0, initialVelocity),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Joystick simulasi, geser untuk berjalan',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: _handlePanDown,
        onPanUpdate: _handlePanUpdate,
        onPanEnd: (details) => _handleRelease(details.velocity),
        onPanCancel: () => _handleRelease(),
        child: Container(
          width: _baseSize,
          height: _baseSize,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: AppShadows.float,
          ),
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.60),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.85),
                    width: 1.2,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Penanda arah utara (U) + empat chevron
                    const Positioned(
                      top: 5,
                      child: Text(
                        'U',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          color: AppColors.ink2,
                        ),
                      ),
                    ),
                    const Positioned(
                      top: 15,
                      child: Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 16,
                        color: AppColors.ink2,
                      ),
                    ),
                    const Positioned(
                      bottom: 8,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: AppColors.ink2,
                      ),
                    ),
                    const Positioned(
                      left: 8,
                      child: Icon(
                        Icons.keyboard_arrow_left_rounded,
                        size: 16,
                        color: AppColors.ink2,
                      ),
                    ),
                    const Positioned(
                      right: 8,
                      child: Icon(
                        Icons.keyboard_arrow_right_rounded,
                        size: 16,
                        color: AppColors.ink2,
                      ),
                    ),
                    // Kenop joystick
                    Transform.translate(
                      offset: _offset,
                      child: AnimatedScale(
                        scale: _pressed ? 1.08 : 1.0,
                        duration: const Duration(milliseconds: 90),
                        curve: Curves.easeOut,
                        child: Container(
                          width: _knobSize,
                          height: _knobSize,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primary,
                            boxShadow: AppShadows.card,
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
      ),
    );
  }
}

/// Pil cepat pengubah kecepatan simulasi di layar Navigasi saat demo/presentasi.
/// Bisa diperluas (expand) menjadi slider 1..30 m/s dan diciutkan (shrink) lagi.
class SimSpeedPill extends StatefulWidget {
  const SimSpeedPill({super.key});

  @override
  State<SimSpeedPill> createState() => _SimSpeedPillState();
}

class _SimSpeedPillState extends State<SimSpeedPill> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: simulationSpeedMps,
      builder: (context, current, _) {
        final clamped = current.clamp(1.0, 30.0);
        return AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomLeft,
          child: _expanded
              ? Container(
                  width: 236,
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppShadows.float,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.speed_rounded,
                            size: 16,
                            color: AppColors.primaryText,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Kecepatan ${clamped.round()} m/s',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: 'Ciutkan pengatur kecepatan',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () => setState(() => _expanded = false),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: AppColors.ink2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 16,
                          ),
                        ),
                        child: Slider(
                          value: clamped,
                          min: 1,
                          max: 30,
                          divisions: 29,
                          activeColor: AppColors.primary,
                          onChanged: (v) =>
                              simulationSpeedMps.value = v.roundToDouble(),
                        ),
                      ),
                    ],
                  ),
                )
              : Semantics(
                  button: true,
                  label: 'Atur kecepatan simulasi',
                  child: Material(
                    color: AppColors.surface.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(999),
                    elevation: 0,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setState(() => _expanded = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: AppShadows.card,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.speed_rounded,
                              size: 16,
                              color: AppColors.primaryText,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${clamped.round()} m/s',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.tune_rounded,
                              size: 14,
                              color: AppColors.ink2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
