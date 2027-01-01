import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/screens/gallery_picker_screen.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/widgets/gallery_purpose_note.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _photoManager = MethodChannel('com.fluttercandies/photo_manager');
const _imagePicker = MethodChannel('plugins.flutter.io/image_picker');

/// PermissionState indexes as photo_manager sends them.
const _denied = 2;
const _authorized = 3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_photoManager, null);
    messenger.setMockMethodCallHandler(_imagePicker, null);
  });

  /// Photo access answers [state]; records image_picker calls and answers
  /// them with one file, or nothing when [cancel].
  List<String> mockChannels(int state, {bool cancel = false}) {
    final pickerCalls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_photoManager, (call) async {
      if (call.method == 'requestPermissionExtend') return state;
      return <String, Object>{'data': <Object>[]}; // empty library
    });
    messenger.setMockMethodCallHandler(_imagePicker, (call) async {
      final multiple = call.arguments is Map &&
          (call.arguments as Map)['allowMultiple'] == true;
      pickerCalls.add(multiple ? '${call.method}:multiple' : call.method);
      if (cancel) return null;
      return call.method == 'pickVideo'
          ? '/tmp/picked.mov'
          : <String>['/tmp/picked.mov'];
    });
    return pickerCalls;
  }

  /// A home with an "open" button that calls [GalleryPickerScreen.open];
  /// the returned getter reads what it gave back.
  Future<GalleryPickerResult? Function()> pumpHome(
    WidgetTester tester,
    GalleryPickerMode mode,
  ) async {
    GalleryPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await GalleryPickerScreen.open(context, mode: mode);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    return () => result;
  }

  Future<void> openOnIOS(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.tap(find.text('open'));
    // The gallery page may keep a spinner going: pump, don't settle.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('iOS, no access: system picker opens, no gallery page', (
    tester,
  ) async {
    final calls = mockChannels(_denied);
    final result = await pumpHome(tester, GalleryPickerMode.editorImport);
    await openOnIOS(tester);

    expect(calls, ['pickMedia:multiple']);
    expect(find.byType(GalleryPickerScreen), findsNothing);
    expect(result()!.files.single.path, '/tmp/picked.mov');
  });

  testWidgets('iOS, no access, picker closed: back where it was', (
    tester,
  ) async {
    final calls = mockChannels(_denied, cancel: true);
    final result = await pumpHome(tester, GalleryPickerMode.editorImport);
    await openOnIOS(tester);

    expect(calls, hasLength(1));
    expect(find.byType(GalleryPickerScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(result(), isNull);
  });

  testWidgets('iOS, no access, single video: picks one video', (
    tester,
  ) async {
    final calls = mockChannels(_denied);
    final result = await pumpHome(tester, GalleryPickerMode.singleVideo);
    await openOnIOS(tester);

    expect(calls, ['pickVideo']);
    expect(result()!.files, hasLength(1));
  });

  testWidgets('iOS, access granted: the gallery page opens', (tester) async {
    final calls = mockChannels(_authorized);
    await pumpHome(tester, GalleryPickerMode.editorImport);
    await openOnIOS(tester);

    expect(calls, isEmpty);
    expect(find.byType(GalleryPickerScreen), findsOneWidget);
  });

  for (final purpose in GalleryPurpose.values) {
    for (final free in [true, false]) {
      testWidgets('note above the grid: ${purpose.name}, free $free', (
        tester,
      ) async {
        PlatformHelper.debugSupportsAds = true;
        CreditService.instance.debugSet(balance: 0, costs: const {});
        addTearDown(() => PlatformHelper.debugSupportsAds = null);
        SharedPreferences.setMockInitialValues({
          if (!free) 'auto_captions_first_free_tries': 0,
          if (!free) 'all_in_one_first_free_tries': 0,
        });
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: GalleryPurposeNote(purpose: purpose)),
          ),
        );
        // The count of free runs is read outside the test's own clock.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        final ko = await AppLocalizations.delegate.load(const Locale('ko'));
        expect(
          find.textContaining(purpose.label(ko), findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('첫 번째는 무료', findRichText: true),
          free ? findsOneWidget : findsNothing,
        );
      });
    }
  }
}
