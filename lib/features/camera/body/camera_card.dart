import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/storage/photo_store.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/core/ui/turn.dart';
import 'package:shuttr/features/camera/body/camera_catalog.dart';
import 'package:shuttr/features/camera/body/camera_dash.dart';
import 'package:shuttr/features/camera/body/camera_glyph.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/looks/render/look_renderer.dart';

/// Opens a camera's card: its era, story, what it's best for, its traits,
/// and your own most recent shot developed through it. Returns true if the
/// user chose to shoot with it. [facing] keeps it facing the user when the
/// phone is held sideways and the screen has not turned.
Future<bool> showCameraCard(
  BuildContext context,
  LookSpec look, {
  ValueListenable<int>? facing,
}) async {
  final use = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Palette.paper,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 900),
    shape: const RoundedRectangleBorder(),
    builder: (context) => ValueListenableBuilder<int>(
      valueListenable: facing ?? const AlwaysStoppedAnimation(0),
      builder: (context, turns, child) => SizedBox(
        width: double.infinity,
        height: turns.isOdd ? MediaQuery.sizeOf(context).height * 0.8 : null,
        child: QuarterTurn(turns: turns, child: child!),
      ),
      child: CameraCard(look: look),
    ),
  );
  return use ?? false;
}

class CameraCard extends StatefulWidget {
  const new({required this.look, super.key});

  final LookSpec look;

  @override
  State<CameraCard> createState() => _CameraCardState();
}

class _CameraCardState extends State<CameraCard> {
  late final Future<String?> _sample = _renderSample();

  /// Develops your latest original through this camera at a small size.
  /// Null when there's nothing on the roll to show.
  Future<String?> _renderSample() async {
    // Video formats move; a still from the photo pipeline would misrepresent
    // them, so their card is words only.
    if (widget.look.id.startsWith('video_')) return null;
    final photos = await PhotoStore().listAll();
    final withOriginal = photos.where((p) => p.hasOriginal);
    if (withOriginal.isEmpty) return null;
    final latest = withOriginal.first;
    final dir = await getTemporaryDirectory();
    final out = '${dir.path}/shuttr_card_${widget.look.id}.jpg';
    await LookRenderer.device().render(
      sourcePath: latest.originalPath,
      spec: widget.look.copyWith(outputLongEdge: 900),
      outPath: out,
      seed: latest.meta.seed,
      flashFired: latest.meta.flashFired,
    );
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final info = cameraInfo(look.id);
    final mark = cameraMark(look);
    final media = MediaQuery.of(context);

    final video = look.id.startsWith('video_');
    final heading = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        children: [
          CameraGlyph(look.id, width: 44),
          const SizedBox(width: 14),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(mark.name, style: Typo.name),
                  if (mark.sub.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(mark.sub, style: Typo.subSmall),
                  ],
                ],
              ),
            ),
          ),
          if (info.era.isNotEmpty) ...[
            const SizedBox(width: 12),
            StatusTag(info.era),
          ],
        ],
      ),
    );
    final story = Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Text(info.story, style: Typo.body),
    );
    final sample = ColoredBox(
      color: Palette.stage,
      child: FutureBuilder<String?>(
        future: _sample,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const _OnStage('Developing your last shot…');
          }
          final path = snap.data;
          if (path != null) return Image.file(File(path));
          return const _OnStage(
            'Shoot a frame and it shows up here, developed in every camera.',
          );
        },
      ),
    );
    final tags = [
      _TagRow(label: 'BEST FOR', tags: info.bestFor),
      _TagRow(label: 'CHARACTER', tags: info.traits),
    ];
    final use = SolidKey(
      '${video ? 'FILM' : 'SHOOT'} WITH ${look.displayName.toUpperCase()}',
      onTap: () => Navigator.of(context).pop(true),
    );

    if (isSideways(context)) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
        child: SafeArea(
          top: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!video) Expanded(child: sample),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [heading, story, ...tags],
                        ),
                      ),
                    ),
                    use,
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: media.padding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const HeavyRule(),
            heading,
            story,
            if (!video) AspectRatio(aspectRatio: 4 / 3, child: sample),
            ...tags,
            const SizedBox(height: 8),
            use,
          ],
        ),
      ),
    );
  }
}

/// A line of text where the sample photo will be.
class _OnStage extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Typo.body.copyWith(color: Palette.cream),
        ),
      ),
    );
  }
}

class _TagRow extends StatelessWidget {
  const new({required this.label, required this.tags});

  final String label;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: const BoxDecoration(border: bottomRule),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(opacity: 0.7, child: Text(label, style: Typo.micro)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final t in tags) StatusTag(t.toUpperCase())],
          ),
        ],
      ),
    );
  }
}
