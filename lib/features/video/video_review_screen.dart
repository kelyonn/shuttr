import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/platform/video_channel.dart';
import 'package:shuttr/core/storage/photo_meta.dart';
import 'package:shuttr/core/storage/video_store.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/features/camera/body/camera_dash.dart';
import 'package:shuttr/features/settings/settings_repository.dart';
import 'package:shuttr/features/video/video_look.dart';
import 'package:video_player/video_player.dart';

/// Develops a recorded or imported clip through a [VideoLook] (native,
/// Media3), shows progress like a tape being dubbed, then plays the result
/// on a loop. By then it is already saved.
class VideoReviewScreen extends ConsumerStatefulWidget {
  const new({
    required this.sourcePath,
    required this.look,
    required this.startedAt,
    this.source = PhotoSource.capture,
    this.deleteSourceAfter = true,
    this.turnDegrees = 0,
    super.key,
  });

  final String sourcePath;
  final VideoLook look;
  final DateTime startedAt;
  final PhotoSource source;

  /// Clockwise degrees the recording still needs to be upright.
  final int turnDegrees;

  /// Recordings live in temp and go once reviewed; imports are the user's
  /// own file and are never touched.
  final bool deleteSourceAfter;

  @override
  ConsumerState<VideoReviewScreen> createState() => _VideoReviewScreenState();
}

class _VideoReviewScreenState extends ConsumerState<VideoReviewScreen> {
  final _channel = VideoChannel();
  final _store = VideoStore();
  Timer? _poll;
  int _progress = 0;
  String? _outPath;
  Object? _error;
  VideoPlayerController? _player;
  StoredVideo? _saved;
  bool _notSaved = false;

  @override
  void initState() {
    super.initState();
    unawaited(_develop());
  }

  Future<void> _develop() async {
    final dir = await getTemporaryDirectory();
    final out =
        '${dir.path}/shuttr_video_${DateTime.now().microsecondsSinceEpoch}.mp4';
    _poll = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      final p = await _channel.progress();
      if (mounted && p >= 0) setState(() => _progress = p);
    });
    try {
      await _channel.process(
        input: widget.sourcePath,
        output: out,
        look: widget.look,
        startedAt: widget.startedAt,
        turnDegrees: widget.turnDegrees,
        seed: math.Random().nextDouble() * 1000,
        yearOverride: ref
            .read(settingsProvider)
            .dateStampOverride
            ?.yearOverride,
      );
      _outPath = out;
      unawaited(_save(out));
      final player = VideoPlayerController.file(File(out));
      await player.initialize();
      await player.setLooping(true);
      await player.play();
      if (!mounted) {
        await player.dispose();
        return;
      }
      setState(() => _player = player);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      _poll?.cancel();
    }
  }

  /// The clip is saved the moment it is done, like every photo.
  Future<void> _save(String developed) async {
    try {
      final hasAccess = await Gal.hasAccess() || await Gal.requestAccess();
      if (!hasAccess) {
        _snack(
          'Saved in Shuttr. Allow photo access to have it in your '
          "phone's gallery too.",
        );
      }
      final saved = await _store.save(
        developedPath: developed,
        look: widget.look,
        capturedAt: widget.startedAt,
        source: widget.source,
      );
      if (mounted) setState(() => _saved = saved);
      // Only now is the recording no longer needed.
      if (widget.deleteSourceAfter) await _remove(widget.sourcePath);
    } on Object {
      if (mounted) setState(() => _notSaved = true);
      _snack("Couldn't save that clip. The phone may be full.");
    }
  }

  static Future<void> _remove(String? path) async {
    if (path == null) return;
    final file = File(path);
    if (file.existsSync()) await file.delete();
  }

  Future<void> _delete() async {
    final saved = _saved;
    if (saved == null) return;
    if (!await _sure(
      title: 'Delete this clip?',
      text: "A copy already in your phone's gallery stays there.",
      no: 'Keep it',
      yes: 'Delete',
    )) {
      return;
    }
    await _player?.pause();
    await _store.delete(saved.id);
    if (mounted) Navigator.of(context).pop();
  }

  /// Leaving while it develops would lose it, so that is never an accident.
  Future<void> _cancel() async {
    final stop = await _sure(
      title: 'Stop developing?',
      text: widget.source == PhotoSource.import
          ? 'The clip you picked is not touched.'
          : 'The clip will not be kept.',
      no: 'Keep developing',
      yes: 'Stop',
    );
    if (stop && mounted && _player == null) Navigator.of(context).pop();
  }

  Future<bool> _sure({
    required String title,
    required String text,
    required String no,
    required String yes,
  }) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(no),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(yes),
          ),
        ],
      ),
    );
    return answer ?? false;
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_player?.dispose());
    if (_outPath == null) {
      // Left before it was done.
      if (_error == null) unawaited(_channel.cancel());
      if (widget.deleteSourceAfter) unawaited(_remove(widget.sourcePath));
    } else if (_saved != null) {
      // Shuttr has its own copy by now.
      unawaited(_remove(_outPath));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paper = ref.watch(settingsProvider).bodyTheme.paperColor;
    final look = widget.look;
    final mark = cameraMark(look.previewLook);
    final player = _player;
    final developing = player == null && _error == null;

    return PopScope(
      canPop: !developing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_cancel());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overStage,
        child: Scaffold(
          backgroundColor: paper,
          body: PlateLayout(
            paper: paper,
            plate: FilmPlate(
              frameLabel: look.displayName.toUpperCase(),
              rightLabel: developing
                  ? 'DUBBING $_progress%'
                  : _saved != null
                  ? 'SAVED'
                  : _notSaved
                  ? 'NOT SAVED'
                  : 'SAVING…',
              photo: ColoredBox(
                color: Palette.stage,
                child: _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            "Couldn't develop this clip.\n"
                            'Film it again.',
                            textAlign: TextAlign.center,
                            style: Typo.body.copyWith(color: Palette.cream),
                          ),
                        ),
                      )
                    : player == null
                    ? _Dubbing(progress: _progress)
                    : Center(
                        child: AspectRatio(
                          aspectRatio: player.value.aspectRatio,
                          child: VideoPlayer(player),
                        ),
                      ),
              ),
            ),
            panel: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(mark.name, style: Typo.name),
                  const SizedBox(width: 8),
                  Text(mark.sub, style: Typo.subSmall),
                ],
              ),
            ),
            footer: Container(
              decoration: topRule,
              child: Row(
                children: [
                  if (developing || _saved != null || _notSaved)
                    Expanded(
                      child: TapCell(
                        onTap: () => unawaited(
                          developing
                              ? _cancel()
                              : _saved != null
                              ? _delete()
                              : _save(_outPath!),
                        ),
                        height: 56,
                        alignment: Alignment.center,
                        child: Text(
                          developing
                              ? 'CANCEL'
                              : _saved != null
                              ? 'DELETE'
                              : 'SAVE AGAIN',
                          style: Typo.labelBold,
                        ),
                      ),
                    ),
                  if (!developing)
                    Expanded(
                      child: TapCell(
                        onTap: () => Navigator.of(context).pop(true),
                        height: 56,
                        alignment: Alignment.center,
                        background: Palette.ink,
                        child: Text(
                          widget.source == PhotoSource.import
                              ? 'DONE'
                              : 'BACK TO CAMERA',
                          style: Typo.labelBold.copyWith(
                            fontSize: 12,
                            color: Palette.paper,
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
    );
  }
}

/// A tape being dubbed: the counter runs while the clip develops.
class _Dubbing extends StatelessWidget {
  const new({required this.progress});

  final int progress;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            decoration: BoxDecoration(
              border: Border.all(color: Palette.cream, width: 2),
            ),
            child: const Text(
              'DUBBING',
              style: TextStyle(
                fontFamily: 'Anton',
                fontSize: 48,
                height: 1,
                letterSpacing: 1,
                color: Palette.cream,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 12; i++)
                Container(
                  width: 12,
                  height: 14,
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 3),
                  decoration: BoxDecoration(
                    color: i < progress * 12 ~/ 100 ? Palette.cream : null,
                    border: Border.all(color: Palette.cream),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$progress%  ·  CANCEL ANYTIME',
            style: Typo.micro.copyWith(color: Palette.cream),
          ),
        ],
      ),
    );
  }
}
