import 'package:flutter/material.dart';
import 'package:shuttr/app/screen_turn.dart';

/// How long anything takes to face you again after the phone is turned.
const turnTime = Duration(milliseconds: 280);

/// How many quarter turns the phone is held that the page has not followed,
/// provided by the camera so what is on it can face the user.
class PhoneTurn extends InheritedWidget {
  const new({required this.quarterTurns, required super.child, super.key});

  /// Clockwise quarter turns to apply so something stands upright.
  final int quarterTurns;

  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhoneTurn>()?.quarterTurns ??
      0;

  @override
  bool updateShouldNotify(PhoneTurn old) => old.quarterTurns != quarterTurns;
}

/// Turns [child] in place to face the user when the phone is held sideways.
class Turned extends StatelessWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedRotation(
      turns: PhoneTurn.of(context) / 4,
      duration: turnTime,
      curve: Curves.easeInOutCubic,
      child: child,
    );
  }
}

EdgeInsets _turnInsets(EdgeInsets e, int turns) => switch (turns % 4) {
  1 => EdgeInsets.fromLTRB(e.top, e.right, e.bottom, e.left),
  2 => EdgeInsets.fromLTRB(e.right, e.bottom, e.left, e.top),
  3 => EdgeInsets.fromLTRB(e.bottom, e.left, e.top, e.right),
  _ => e,
};

/// Lays [child] out turned by [turns] quarter turns clockwise, as if the
/// screen itself were turned: it sees a sideways screen, with the phone's own
/// bars on the sides where they then are.
class QuarterTurn extends StatelessWidget {
  const new({required this.turns, required this.child, super.key});

  final int turns;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return RotatedBox(
      quarterTurns: turns,
      child: MediaQuery(
        data: media.copyWith(
          size: turns.isOdd ? media.size.flipped : media.size,
          padding: _turnInsets(media.padding, turns),
          viewPadding: _turnInsets(media.viewPadding, turns),
          viewInsets: _turnInsets(media.viewInsets, turns),
        ),
        child: PhoneTurn(quarterTurns: 0, child: child),
      ),
    );
  }
}

/// Shows [builder]'s child facing the user, laid out for however the phone is
/// held. When it is turned, the old one fades and the new one comes in over
/// it; a [spin] child also swings round, for things that stay in their place.
class TurnFade extends StatefulWidget {
  const new({required this.builder, this.spin = false, super.key});

  /// Given the clockwise quarter turns it is shown at.
  final Widget Function(BuildContext context, int turns) builder;
  final bool spin;

  @override
  State<TurnFade> createState() => _TurnFadeState();
}

class _TurnFadeState extends State<TurnFade> {
  int? _now;
  int _before = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final turns = PhoneTurn.of(context);
    if (turns != _now) {
      _before = _now ?? turns;
      _now = turns;
    }
  }

  @override
  Widget build(BuildContext context) {
    final turns = _now!;
    return AnimatedSwitcher(
      duration: turnTime,
      switchInCurve: const Interval(0.35, 1, curve: Curves.easeOut),
      switchOutCurve: const Interval(0.6, 1, curve: Curves.easeIn),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        fit: StackFit.passthrough,
        children: [
          // On its way out: seen, but no longer there to press or read out.
          for (final p in previous)
            IgnorePointer(child: ExcludeSemantics(child: p)),
          ?current,
        ],
      ),
      child: KeyedSubtree(
        key: ValueKey(turns),
        child: _SwingIn(
          from: widget.spin ? (_before - turns) / 4 : 0,
          child: QuarterTurn(
            turns: turns,
            child: Builder(
              builder: (context) => widget.builder(context, turns),
            ),
          ),
        ),
      ),
    );
  }
}

/// Swings [child] in from [from] turns away, once.
class _SwingIn extends StatelessWidget {
  const new({required this.from, required this.child});

  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (from == 0) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: from, end: 0),
      duration: turnTime,
      curve: Curves.easeInOutCubic,
      builder: (context, t, child) =>
          Transform.rotate(angle: t * 2 * 3.14159265, child: child),
      child: child,
    );
  }
}

/// Wraps the whole app. A page opened from a camera held sideways is drawn
/// sideways at once ([pagesTurn]); when the phone's screen has turned too,
/// this lets go in the same frame, so nothing is seen to move.
class PagesTurn extends StatelessWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final followed = MediaQuery.orientationOf(context) == Orientation.landscape;
    return ValueListenableBuilder<int>(
      valueListenable: pagesTurn,
      builder: (context, turns, child) {
        if (followed && turns != 0) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => pagesTurn.value = 0,
          );
        }
        return QuarterTurn(turns: followed ? 0 : turns, child: child!);
      },
      child: child,
    );
  }
}
