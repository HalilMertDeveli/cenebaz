import 'package:flutter/material.dart';

import '../data/combo_xp.dart';
import '../theme.dart';
import 'motion.dart';

/// The flame in a lesson's header while a run earns bonus XP: "🔥 x2" from
/// [comboX2From] right answers in a row, "🔥 x3" from [comboX3From]. Hidden
/// below that. It pops when the multiplier changes.
class ComboBadge extends StatelessWidget {
  const ComboBadge({super.key, required this.combo});

  final int combo;

  @override
  Widget build(BuildContext context) {
    final m = comboMultiplier(combo);
    if (m < 2) return const SizedBox.shrink();
    final p = context.palette;
    final color = m >= 3 ? p.error : p.streak;
    return Semantics(
      label: 'Seri bonusu x$m',
      child: PopIn(
        key: ValueKey('combo-badge-$m'),
        from: 0.4,
        child: Container(
          key: const Key('combo-badge'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: p.isDark ? 0.25 : 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.6), width: 1.5),
          ),
          child: ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_fire_department_rounded, color: color, size: 18),
                const SizedBox(width: 2),
                Text(
                  'x$m',
                  style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A lesson header's trailing badge with the combo flame in front of it,
/// and a short celebration over the whole screen when a run reaches a new
/// multiplier ([comboLevelUp]: 5 and 10 in a row): sugar and petals fall and
/// a "x2 XP!" stamp pops in the middle, then fades. No celebration when
/// animations are reduced (the badge still says it). [combo] 0 turns it off.
class ComboTrailing extends StatefulWidget {
  const ComboTrailing({super.key, required this.combo, required this.child});

  final int combo;
  final Widget child;

  /// How long the stamp stays.
  static const duration = Duration(milliseconds: 1400);

  @override
  State<ComboTrailing> createState() => _ComboTrailingState();
}

class _ComboTrailingState extends State<ComboTrailing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: ComboTrailing.duration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && _portal.isShowing) _portal.hide();
    });
  final _portal = OverlayPortalController();

  /// The run being celebrated.
  int _shown = 0;

  @override
  void didUpdateWidget(ComboTrailing old) {
    super.didUpdateWidget(old);
    final up = widget.combo > old.combo && comboLevelUp(widget.combo);
    if (!up || MediaQuery.disableAnimationsOf(context)) return;
    _shown = widget.combo;
    Haptics.success();
    // Not during build: the overlay opens right after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _portal.show();
      _c.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _celebration(BuildContext context) {
    final m = comboMultiplier(_shown);
    final p = context.palette;
    final color = m >= 3 ? p.error : p.streak;
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            TeaCelebration(
              key: ValueKey('combo-confetti-$_shown'),
              pieces: 24,
              child: const SizedBox.expand(),
            ),
            AnimatedBuilder(
              animation: _c,
              builder: (context, child) {
                final t = _c.value;
                // In fast, hold, out.
                final opacity = t < 0.15 ? t / 0.15 : (t > 0.75 ? (1 - t) / 0.25 : 1.0);
                final scale = 0.6 + 0.4 * Curves.elasticOut.transform((t / 0.5).clamp(0.0, 1.0));
                return Align(
                  alignment: const Alignment(0, -0.35),
                  child: Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Transform.scale(scale: scale, child: child),
                  ),
                );
              },
              child: Container(
                key: const Key('combo-celebration'),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 18, spreadRadius: 2),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.local_fire_department_rounded, color: onColor(color), size: 30),
                    const SizedBox(width: 4),
                    Text(
                      'x$m XP!',
                      style: TextStyle(color: onColor(color), fontSize: 28, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: _celebration,
    child: comboMultiplier(widget.combo) < 2
        ? widget.child
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ComboBadge(combo: widget.combo),
              const SizedBox(width: 8),
              widget.child,
            ],
          ),
  );
}
