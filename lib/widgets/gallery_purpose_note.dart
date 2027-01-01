import 'dart:async';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/services/ai_retry_pass.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// What the AI does with the picked video, when the library was opened for
/// that. Other ways into the library have none: nothing runs by itself there.
enum GalleryPurpose {
  captions,
  allInOne;

  String label(AppLocalizations l10n) => switch (this) {
    captions => l10n.galleryPurposeCaptions,
    allInOne => l10n.galleryPurposeAllInOne,
  };

  Future<bool> get isFirstFree async {
    final run = await switch (this) {
      captions => FreeAiRun.next(FirstFreeRun.captions, AiRetryPass.captions),
      allInOne => FreeAiRun.next(FirstFreeRun.allInOne, AiRetryPass.allInOne),
    };
    return run == FreeAiRun.first;
  }
}

/// One line above the library grid: [GalleryPurpose.label], and that the
/// first run is free while it is.
class GalleryPurposeNote extends StatefulWidget {
  const GalleryPurposeNote({super.key, required this.purpose});

  final GalleryPurpose purpose;

  @override
  State<GalleryPurposeNote> createState() => _GalleryPurposeNoteState();
}

class _GalleryPurposeNoteState extends State<GalleryPurposeNote> {
  bool _free = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFree());
  }

  Future<void> _loadFree() async {
    final free = await widget.purpose.isFirstFree;
    if (!mounted || !free) return;
    setState(() => _free = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      key: const Key('gallery-purpose-note'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Text.rich(
        TextSpan(
          text: widget.purpose.label(l10n),
          children: [
            if (_free)
              TextSpan(
                text: ' · ${l10n.galleryPurposeFirstFree}',
                style: const TextStyle(
                  color: AppTheme.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.ink, fontSize: 14, height: 1.3),
      ),
    );
  }
}
