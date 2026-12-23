import 'dart:io';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/photo/photo_hub_screen.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Mac: photo tool cards open files or take dropped photos',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PhotoHubScreen(),
        ),
      );
      // Each card offers "Open" and dropping, not a chevron to another page.
      expect(find.text('Open'), findsNWidgets(3));
      expect(find.text('Or drag photos here'), findsNWidgets(3));
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    },
    skip: !Platform.isMacOS,
  );
}
