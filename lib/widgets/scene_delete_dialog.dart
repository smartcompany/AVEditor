import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/utils/picture_follow.dart';
import 'package:flutter/material.dart';

/// Before a clip with texts or voices of its own is deleted. True: these too,
/// false: only the clip, null: nothing (tapped beside it).
Future<bool?> showSceneDeleteDialog(BuildContext context, GoneKind gone) =>
    showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        return AlertDialog(
          title: Text(l10n.sceneDeleteTitle(gone.name)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                key: const Key('scene-delete-all'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.sceneDeleteAll(gone.name)),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('scene-delete-video'),
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.sceneDeleteVideo),
              ),
            ],
          ),
        );
      },
    );
