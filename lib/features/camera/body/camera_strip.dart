import 'package:flutter/material.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/features/camera/body/camera_dash.dart';
import 'package:shuttr/features/camera/body/camera_glyph.dart';
import 'package:shuttr/features/looks/look_spec.dart';

/// Every camera, always in reach: one tap to change, hold for its card. The
/// same row on the camera, the review page and the importer.
class CameraStrip extends StatefulWidget {
  const new({
    required this.cameras,
    required this.selectedId,
    required this.onPick,
    this.onInfo,
    this.enabled = true,
    this.height = 62,
    this.grid = false,
    super.key,
  });

  final List<LookSpec> cameras;
  final String selectedId;
  final ValueChanged<LookSpec> onPick;
  final ValueChanged<LookSpec>? onInfo;
  final bool enabled;
  final double height;

  /// Lay the cameras out in rows of three (the sideways panel) instead of a
  /// single row.
  final bool grid;

  @override
  State<CameraStrip> createState() => _CameraStripState();
}

class _CameraStripState extends State<CameraStrip> {
  static const _minCell = 70.0;
  final _scroll = ScrollController();
  double _cell = _minCell;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(jump: true));
  }

  @override
  void didUpdateWidget(CameraStrip old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  /// Keeps the chosen camera on screen when it was changed by a swipe.
  void _reveal({bool jump = false}) {
    if (!mounted || !_scroll.hasClients) return;
    final i = widget.cameras.indexWhere((l) => l.id == widget.selectedId);
    if (i < 0) return;
    final p = _scroll.position;
    final to = (i * _cell - (p.viewportDimension - _cell) / 2).clamp(
      0.0,
      p.maxScrollExtent,
    );
    if (jump) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _cellFor(LookSpec look, {required Border border}) {
    return _CameraCell(
      look: look,
      on: look.id == widget.selectedId,
      height: widget.height,
      border: border,
      onTap: widget.enabled ? () => widget.onPick(look) : null,
      onInfo: widget.onInfo == null ? null : () => widget.onInfo!(look),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cameras = widget.cameras;
    const ink = BorderSide(color: Palette.ink);
    return AnimatedOpacity(
      opacity: widget.enabled ? 1 : 0.45,
      duration: const Duration(milliseconds: 160),
      child: LayoutBuilder(
        builder: (context, box) {
          if (widget.grid) {
            final width = box.maxWidth / 3;
            return Wrap(
              children: [
                for (var i = 0; i < cameras.length; i++)
                  SizedBox(
                    width: width,
                    child: _cellFor(
                      cameras[i],
                      border: Border(
                        bottom: ink,
                        right: i % 3 != 2 ? ink : BorderSide.none,
                      ),
                    ),
                  ),
              ],
            );
          }
          // Shares the width when they all fit, scrolls when they don't.
          // Then half a camera shows at the edge, so it is clear there's more.
          final fits = box.maxWidth / cameras.length >= _minCell;
          _cell = fits
              ? box.maxWidth / cameras.length
              : box.maxWidth / ((box.maxWidth / _minCell).floor() - 0.5);
          return DecoratedBox(
            decoration: const BoxDecoration(border: Border(bottom: ink)),
            child: SizedBox(
              height: widget.height + 1,
              child: ListView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                physics: fits ? const NeverScrollableScrollPhysics() : null,
                padding: EdgeInsets.zero,
                itemExtent: _cell,
                itemCount: cameras.length,
                itemBuilder: (context, i) => _cellFor(
                  cameras[i],
                  border: Border(
                    right: i < cameras.length - 1 ? ink : BorderSide.none,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CameraCell extends StatelessWidget {
  const new({
    required this.look,
    required this.on,
    required this.height,
    required this.border,
    required this.onTap,
    required this.onInfo,
  });

  final LookSpec look;
  final bool on;
  final double height;
  final Border border;
  final VoidCallback? onTap;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    return TapCell(
      onTap: onTap,
      onLongPress: onInfo,
      on: on,
      height: height,
      border: border,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      semanticLabel: '${look.displayName}${on ? ', selected' : ''}',
      child: ExcludeSemantics(
        child: Turned(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CameraGlyph(look.id),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (look.isLocked) ...[
                      const Icon(Icons.lock, size: 10),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      shortCameraName(look),
                      style: Typo.micro.copyWith(
                        fontSize: 10,
                        letterSpacing: 0.4,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
