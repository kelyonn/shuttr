import 'package:flutter/material.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/core/ui/turn.dart';

/// The camera itself, as an object: the picture at the top of the phone, the
/// controls at the bottom, wherever "top" happens to be. Turning the phone
/// moves none of it, like turning a real camera on its side. Only what is
/// written on it turns to face you.
class CameraBody extends StatelessWidget {
  const new({
    required this.turn,
    required this.plate,
    required this.panel,
    required this.paper,
    this.over = const [],
    super.key,
  });

  /// Clockwise quarter turns that make things face the user: 0 upright, 1 or
  /// -1 with the phone on its side ([cameraTurn]).
  final int turn;
  final Widget plate;
  final Widget panel;
  final Color paper;

  /// Things that cover the whole camera.
  final List<Widget> over;

  @override
  Widget build(BuildContext context) {
    return QuarterTurn(
      // Where the screen has turned (coming back from another page, or a
      // tablet that always turns it), turn the camera back.
      turns: isSideways(context) ? -turn : 0,
      child: PhoneTurn(
        quarterTurns: turn,
        child: Builder(
          builder: (context) {
            final inset = MediaQuery.paddingOf(context);
            final sides = EdgeInsets.only(left: inset.left, right: inset.right);
            return Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Container(
                        color: Palette.stage,
                        padding: sides.copyWith(top: inset.top),
                        child: plate,
                      ),
                    ),
                    const HeavyRule(),
                    Container(
                      color: paper,
                      padding: sides.copyWith(bottom: inset.bottom),
                      child: panel,
                    ),
                  ],
                ),
                ...over,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Which way things on the camera should face, given how the phone is [held]
/// and whether the screen is [sideways]. Held upside down, or not known, it
/// stays as it was [before].
int cameraTurn({
  required int held,
  required bool sideways,
  required int before,
}) {
  if (held == 2) return before == 0 && sideways ? 1 : before;
  if (sideways && held == 0) return before == 0 ? 1 : before;
  return held;
}
