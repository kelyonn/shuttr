import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/ui/turn.dart';
import 'package:shuttr/features/looks/date_stamp.dart';

/// Small building blocks of the visual system: hard black rules, square
/// tags, tap cells with an inverted "on" state, the film-plate frame around
/// a photo, and the paper page header. No pills, no shadows — everything is
/// a rectangle with a 1px ink edge.

const _rule = BorderSide(color: Palette.ink);

/// A tappable rectangle that fills with ink when [on] (or while
/// pressed).
class TapCell extends StatefulWidget {
  const new({
    required this.child,
    required this.onTap,
    this.on = false,
    this.height,
    this.padding = EdgeInsets.zero,
    this.alignment = Alignment.centerLeft,
    this.border,
    this.semanticLabel,
    this.background,
    this.onLongPress,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool on;
  final double? height;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry alignment;
  final Border? border;
  final String? semanticLabel;
  final Color? background;

  @override
  State<TapCell> createState() => _TapCellState();
}

class _TapCellState extends State<TapCell> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final inverted = widget.on || _down;
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap == null
            ? null
            : () {
                unawaited(HapticFeedback.selectionClick());
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        // Ink and paper swap over a beat instead of snapping, so presses
        // and selections feel physical.
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: inverted ? 1 : 0),
          duration: Duration(milliseconds: inverted ? 60 : 160),
          curve: Curves.easeOut,
          builder: (context, t, child) {
            final fg = Color.lerp(Palette.ink, Palette.paper, t)!;
            return DefaultTextStyle.merge(
              style: TextStyle(color: fg),
              child: IconTheme(
                data: IconThemeData(color: fg),
                child: Container(
                  // A minimum, not a fixed height, so large text sizes grow
                  // the cell instead of clipping it.
                  constraints: widget.height == null
                      ? null
                      : BoxConstraints(minHeight: widget.height!),
                  padding: widget.padding,
                  alignment: widget.alignment,
                  decoration: BoxDecoration(
                    color: Color.lerp(widget.background, Palette.ink, t),
                    border: widget.border,
                  ),
                  child: child,
                ),
              ),
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Bottom-edge hairline used between rows.
const Border bottomRule = Border(bottom: _rule);
const BoxDecoration topRule = BoxDecoration(border: Border(top: _rule));

/// The 4px black rule between the photo plate and the dashboard.
class HeavyRule extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 4, child: ColoredBox(color: Palette.ink));
}

/// Square status tag: outlined (FREE) or solid (PREVIEW ONLY).
class StatusTag extends StatelessWidget {
  const new(this.text, {this.solid = false, super.key});

  final String text;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 3),
      decoration: BoxDecoration(
        color: solid ? Palette.ink : null,
        border: Border.all(color: Palette.ink),
      ),
      child: Text(
        text,
        style: Typo.micro.copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 1.2,
          color: solid ? Palette.paper : Palette.ink,
        ),
      ),
    );
  }
}

/// The photograph's frame: a thin black running head (`SHUTTR · NO.018 ·
/// REAR`), the photo itself, and cream sprocket holes down the right edge.
/// No type is ever laid over the photograph itself.
class FilmPlate extends StatelessWidget {
  const new({
    required this.frameLabel,
    required this.rightLabel,
    required this.photo,
    super.key,
  });

  /// e.g. `NO.018`.
  final String frameLabel;

  /// e.g. `REAR`, `REAR · FLASH`, `REVIEW`.
  final String rightLabel;
  final Widget photo;

  @override
  Widget build(BuildContext context) {
    final sideways = isSideways(context);
    final headStyle = Typo.label.copyWith(color: Palette.cream);
    return ColoredBox(
      color: Palette.stage,
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Container(
                  height: sideways ? 26 : 32,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0x24F3EBDD)),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'SHUTTR',
                        style: headStyle.copyWith(fontWeight: FontWeight.w600),
                      ),
                      _EdgeText(frameLabel, style: headStyle),
                      // Gives way first, on a small phone or with big text.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _EdgeText(rightLabel, style: headStyle),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: ClipRect(child: photo)),
              ],
            ),
          ),
          // Sideways every pixel of height is picture; the perforations only
          // run beside an upright frame.
          if (!sideways) const _Sprockets(),
        ],
      ),
    );
  }
}

/// A word on the film's edge. With the camera held sideways the edge runs down
/// the side, so it turns to face you, stacked to fit the narrow strip.
class _EdgeText extends StatelessWidget {
  const new(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TurnFade(
      spin: true,
      builder: (context, turns) {
        if (turns == 0) return Text(text, style: style);
        final lines = text
            .replaceFirst('NO.', 'NO. ')
            .replaceFirst('● ', '●\u00a0')
            .split(RegExp(r'\s+(?:·\s+)?'));
        return SizedBox(
          width: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final line in lines)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    line,
                    style: style.copyWith(
                      fontSize: 10,
                      letterSpacing: 0.4,
                      height: 1.25,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Sprockets extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      padding: const EdgeInsets.only(top: 32),
      color: Palette.stage,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < 8; i++)
            Container(
              width: 8,
              height: 12,
              decoration: BoxDecoration(
                color: Palette.cream,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

/// The date stamp over the live picture, drawn by the same code that burns it
/// into the photo, so what you see is what you get.
class LiveStamp extends StatelessWidget {
  const new({required this.settings, required this.style, super.key});

  final DateStampSettings settings;
  final DateStampStyle style;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _StampPainter(settings, style)),
  );
}

class _StampPainter extends CustomPainter {
  const new(this.settings, this.style);

  final DateStampSettings settings;
  final DateStampStyle style;

  @override
  void paint(Canvas canvas, Size size) => paintDateStamp(
    canvas,
    Offset.zero & size,
    DateTime.now(),
    settings,
    style: style,
  );

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.settings != settings || old.style != style;
}

/// Top of the paper pages (Roll, Settings): BACK, a huge Anton title, and a
/// one-line meta.
class PageHeader extends StatelessWidget {
  const new({
    required this.title,
    required this.meta,
    required this.onBack,
    super.key,
  });

  final String title;
  final String meta;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TapCell(
            onTap: onBack,
            height: 40,
            semanticLabel: 'Back',
            child: const Text('← BACK', style: Typo.label),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(title, style: Typo.display),
          ),
          const SizedBox(height: 10),
          Text(meta, style: Typo.label.copyWith(letterSpacing: 1.3)),
        ],
      ),
    );
  }
}

/// Black group band: `01 / CAPTURE`.
class GroupBand extends StatelessWidget {
  const new(this.text, {this.gap = 18, super.key});

  final String text;

  /// Space above the band.
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      margin: EdgeInsets.only(top: gap),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      color: Palette.ink,
      child: Text(
        text,
        style: Typo.micro.copyWith(color: Palette.paper, letterSpacing: 2),
      ),
    );
  }
}

/// Whether the screen is on its side. Every page has a layout for both.
bool isSideways(BuildContext context) =>
    MediaQuery.orientationOf(context) == Orientation.landscape;

/// A plain heading over a set of choices, where a black band would run into
/// the black of the chosen one.
class QuietBand extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: const BoxDecoration(border: bottomRule),
      child: Text(text, style: Typo.micro),
    );
  }
}

/// The camera/review page skeleton. Upright: the photo plate on top, the paper
/// panel under it. Sideways: the plate on the left, the panel on the right
/// under your thumb. [footer] (the action row) is pinned at the bottom of the
/// panel either way.
class PlateLayout extends StatelessWidget {
  const new({
    required this.plate,
    required this.panel,
    required this.paper,
    this.footer,
    this.fillPanel = false,
    super.key,
  });

  final Widget plate;
  final Widget panel;
  final Widget? footer;
  final Color paper;

  /// Sideways, the panel is given a fixed height to lay itself out in.
  /// Otherwise it scrolls if it is too tall. Upright it is always its natural
  /// height.
  final bool fillPanel;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final inset = media.padding;
    final top = ColoredBox(
      color: Palette.stage,
      child: SizedBox(height: inset.top, width: double.infinity),
    );
    if (isSideways(context)) {
      final width = (media.size.width * 0.36).clamp(272.0, 380.0);
      return Column(
        children: [
          top,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Clear of the camera hole, and of the phone's own bar, which
                // would sit on the date stamp.
                Expanded(
                  child: Container(
                    color: Palette.stage,
                    padding: EdgeInsets.only(
                      left: inset.left,
                      bottom: inset.bottom,
                    ),
                    child: plate,
                  ),
                ),
                const SizedBox(width: 4, child: ColoredBox(color: Palette.ink)),
                Container(
                  width: width + inset.right,
                  color: paper,
                  padding: EdgeInsets.only(
                    right: inset.right,
                    bottom: inset.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: fillPanel
                            ? panel
                            : SingleChildScrollView(child: panel),
                      ),
                      ?footer,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        top,
        Expanded(child: plate),
        const HeavyRule(),
        ColoredBox(
          color: paper,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              panel,
              ?footer,
              SizedBox(height: inset.bottom),
            ],
          ),
        ),
      ],
    );
  }
}

/// A paper page: gallery, settings, import, videos. Upright: header, body, and
/// the action [bar] at the bottom. Sideways: the header and bar move into a
/// column on the left and the body gets the full height.
class PaperPage extends StatelessWidget {
  const new({
    required this.title,
    required this.meta,
    required this.onBack,
    required Widget this.body,
    this.bar,
    this.paper = Palette.paper,
    super.key,
  }) : children = null;

  /// A page that is one long list. Upright, the header scrolls away with it.
  const new list({
    required this.title,
    required this.meta,
    required this.onBack,
    required List<Widget> this.children,
    this.bar,
    this.paper = Palette.paper,
    super.key,
  }) : body = null;

  final String title;
  final String meta;
  final VoidCallback onBack;
  final Widget? body;
  final List<Widget>? children;
  final Widget? bar;
  final Color paper;

  @override
  Widget build(BuildContext context) {
    final header = PageHeader(title: title, meta: meta, onBack: onBack);
    final rows = children;
    final Widget page;
    if (isSideways(context)) {
      final width = (MediaQuery.sizeOf(context).width * 0.3).clamp(
        216.0,
        300.0,
      );
      page = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: SingleChildScrollView(child: header)),
                ?bar,
              ],
            ),
          ),
          const SizedBox(width: 1, child: ColoredBox(color: Palette.ink)),
          Expanded(
            child: rows == null
                ? body!
                : ListView(padding: EdgeInsets.zero, children: rows),
          ),
        ],
      );
    } else {
      page = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows == null) ...[header, const SizedBox(height: 12)],
          Expanded(
            child: rows == null
                ? body!
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [header, ...rows],
                  ),
          ),
          ?bar,
        ],
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overPaper,
      child: Scaffold(
        backgroundColor: paper,
        body: SafeArea(child: page),
      ),
    );
  }
}

/// One full-width solid action at the bottom of a page.
class SolidKey extends StatelessWidget {
  const new(this.label, {required this.onTap, super.key});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TapCell(
      onTap: onTap,
      height: 56,
      alignment: Alignment.center,
      background: Palette.ink,
      semanticLabel: label,
      child: Text(
        label,
        style: Typo.labelBold.copyWith(fontSize: 12, color: Palette.paper),
      ),
    );
  }
}
