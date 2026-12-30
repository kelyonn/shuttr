import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shuttr/app/router.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/features/camera/body/camera_glyph.dart';
import 'package:shuttr/features/import/import_service.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/paywall/entitlement_repository.dart';
import 'package:shuttr/features/settings/settings_repository.dart';

/// Pick a camera for the photos just chosen, then develop them one by one.
/// Every camera can be chosen; keeping (which is what importing does)
/// needs the unlock for paid ones — gating at save, not at preview.
class ImportScreen extends ConsumerStatefulWidget {
  const new({required this.paths, super.key});

  final List<String> paths;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final _service = ImportService();
  LookSpec _look = looks.first;
  int _done = 0;
  int _failed = 0;
  bool _running = false;
  bool _finished = false;

  Future<void> _develop() async {
    setState(() {
      _running = true;
      _done = 0;
      _failed = 0;
    });
    final override = ref.read(settingsProvider).dateStampOverride;
    for (final path in widget.paths) {
      if (!mounted) return;
      try {
        await _service.importOne(
          sourcePath: path,
          spec: _look,
          dateStampOverride: override,
        );
        if (mounted) setState(() => _done++);
      } on Exception {
        if (mounted) setState(() => _failed++);
      }
    }
    if (mounted) {
      setState(() {
        _running = false;
        _finished = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final paper = ref.watch(settingsProvider).bodyTheme.paperColor;
    final owned = ref.watch(hasUnlockProvider);
    final total = widget.paths.length;
    final locked = _look.isLocked && !owned;

    return PopScope(
      canPop: !_running,
      child: PaperPage(
        paper: paper,
        title: 'IMPORT',
        meta:
            '${total.toString().padLeft(2, '0')} '
            '${total == 1 ? 'PHOTO' : 'PHOTOS'}',
        onBack: () {
          if (!_running) context.pop(_finished);
        },
        bar: _finished
            ? SolidKey('VIEW GALLERY', onTap: () => context.pop(true))
            : _running
            ? null
            : SolidKey(
                locked ? 'UNLOCK' : 'DEVELOP $total',
                onTap: locked
                    ? () => unawaited(_unlock())
                    : () => unawaited(_develop()),
              ),
        body: _running || _finished
            ? _Progress(
                done: _done,
                failed: _failed,
                total: total,
                finished: _finished,
              )
            : ListView(
                padding: EdgeInsets.zero,
                children: [
                  _Contact(paths: widget.paths),
                  const QuietBand('DEVELOP WITH'),
                  for (final look in looks)
                    TapCell(
                      onTap: () => setState(() => _look = look),
                      on: look.id == _look.id,
                      height: 56,
                      border: bottomRule,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      semanticLabel: look.displayName,
                      child: Row(
                        children: [
                          CameraGlyph(look.id),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(look.displayName, style: Typo.body),
                          ),
                          if (look.isLocked) const Icon(Icons.lock, size: 14),
                        ],
                      ),
                    ),
                  if (locked)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        '${_look.displayName} can be previewed. Keeping it '
                        'needs the unlock.',
                        style: Typo.small,
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _unlock() async {
    await context.push<bool>(AppRoutes.paywall);
  }
}

class _Progress extends StatelessWidget {
  const new({
    required this.done,
    required this.failed,
    required this.total,
    required this.finished,
  });

  final int done;
  final int failed;
  final int total;
  final bool finished;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          Text(finished ? 'DONE' : 'DEVELOPING', style: Typo.name),
          const SizedBox(height: 12),
          Text(
            '${done + failed} / $total'
            '${failed > 0 ? ' · $failed FAILED' : ''}',
            style: Typo.label,
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: total == 0 ? 0 : (done + failed) / total,
            minHeight: 8,
            color: Palette.ink,
            backgroundColor: Palette.ink.withValues(alpha: 0.15),
            borderRadius: BorderRadius.zero,
          ),
        ],
      ),
    );
  }
}

/// The photos you picked, in a row, so you know what you are developing.
class _Contact extends StatelessWidget {
  const new({required this.paths});

  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Palette.stage,
      child: SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(12),
          itemCount: paths.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, i) => Image.file(
            File(paths[i]),
            height: 80,
            cacheHeight: 240,
            errorBuilder: (_, _, _) => const SizedBox(width: 80),
          ),
        ),
      ),
    );
  }
}
