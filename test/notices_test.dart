import 'dart:convert';

import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/notice.dart';
import 'package:aveditor/models/push_notification_category.dart';
import 'package:aveditor/screens/notices_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/services/fcm_push_service.dart';
import 'package:aveditor/services/notice_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _notice(String id, DateTime at, {String? ko}) => {
  'id': id,
  'publishedAt': at.toUtc().toIso8601String(),
  'titles': {'en': 'Title $id', 'ko': ?ko},
  'bodies': {'en': 'Body $id'},
};

void main() {
  final now = DateTime.now();
  final before = now.subtract(const Duration(days: 9));
  final after = now.add(const Duration(minutes: 5));

  /// What the server answers; null = it is down.
  List<Object?>? items;
  NoticeService service() => NoticeService(
    httpClient: MockClient(
      (_) async => items == null
          ? http.Response('down', 503)
          : http.Response.bytes(utf8.encode(jsonEncode({'items': items})), 200),
    ),
  );

  setUp(() async {
    items = [];
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test-install-0001',
      'analytics_installed_at': now.millisecondsSinceEpoch,
    });
    await AnalyticsService.instance.init();
  });

  test('language, with English in place of a missing one', () {
    final notice = Notice.tryParse(_notice('a', now, ko: '제목'))!;
    expect(notice.title('ko'), '제목');
    expect(notice.title('ja'), 'Title a');
    expect(notice.body('ko'), 'Body a');
    expect(Notice.tryParse({'id': 'x'}), isNull);
    expect(Notice.tryParse('x'), isNull);
  });

  test('only what came after the install is new, until it is seen', () async {
    items = [_notice('old', before), _notice('new', after), 'broken'];
    final notices = service();
    await notices.refresh();
    expect(notices.notices.map((n) => n.id), ['new', 'old']);
    expect(notices.notices.where(notices.isNew).map((n) => n.id), ['new']);

    await notices.markSeen();
    expect(notices.hasNew, isFalse);

    // The next app start.
    final next = service();
    await next.refresh();
    expect(next.hasNew, isFalse);
    items!.add(_notice('newer', after.add(const Duration(days: 1))));
    await next.refresh();
    expect(next.hasNew, isTrue);
  });

  test('keeps the last list while the server is down', () async {
    items = [_notice('a', after)];
    await service().refresh();
    items = null;
    final offline = service();
    addTearDown(offline.dispose);
    TestWidgetsFlutterBinding.ensureInitialized();
    await offline.start();
    expect(offline.hasNew, isTrue, reason: 'the dot, without a request');
    await offline.refresh();
    expect(offline.failed, isTrue);
    expect(offline.notices.single.id, 'a');
    expect(offline.hasNew, isTrue);
  });

  test('the switch follows new content until it is chosen', () async {
    const settings = AppSettingsService();
    expect(await settings.getNotificationNoticeEnabled(), isTrue);
    await settings.setNotificationCatalogEnabled(false);
    expect(await settings.getNotificationNoticeEnabled(), isFalse);
    await settings.setNotificationNoticeEnabled(true);
    expect(
      await settings.isNotificationCategoryEnabled(
        PushNotificationCategory.notice,
      ),
      isTrue,
    );
  });

  Widget app(Widget home, {Locale locale = const Locale('ko')}) => MaterialApp(
    locale: locale,
    theme: AppTheme.dark(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  testWidgets('the dot goes once the page was opened', (tester) async {
    items = [_notice('old', before), _notice('new', after, ko: '새 소식')];
    final notices = service();
    await notices.refresh();
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(
              actions: [
                NoticesButton(
                  service: notices,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NoticesScreen(service: notices),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('home-notices-dot')), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-notices')));
    await tester.pumpAndSettle();
    expect(find.text('새 소식'), findsOneWidget);
    expect(find.text('Title old'), findsOneWidget);
    // Still marked on the page itself.
    expect(find.byKey(const Key('notice-new')), findsOneWidget);

    // Titles only; the text is a tap away.
    expect(find.text('Body new'), findsNothing);
    await tester.tap(find.text('새 소식'));
    await tester.pumpAndSettle();
    expect(find.text('Body new'), findsOneWidget);
    expect(find.text('Title old'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Title old'), findsOneWidget);
    expect(find.byKey(const Key('notice-new')), findsNothing, reason: 'read');
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-notices-dot')), findsNothing);
  });

  test('payload of a push', () {
    expect(FcmPushService.noticeFromPayload('notice'), (id: null));
    expect(FcmPushService.noticeFromPayload('notice:ab'), (id: 'ab'));
    expect(FcmPushService.noticeFromPayload('draft:ab'), isNull);
  });

  testWidgets('a tapped push opens its notice, with the list behind it', (
    tester,
  ) async {
    items = [_notice('a', before), _notice('b', after)];
    // The shared service has the list already.
    await http.runWithClient(
      NoticeService.shared.refresh,
      () => MockClient((_) async => http.Response('', 503)),
    );
    SharedPreferences.setMockInitialValues({
      'notices': jsonEncode({'items': items}),
      'analytics_installed_at': now.millisecondsSinceEpoch,
    });
    await NoticeService.shared.start();
    await tester.pumpWidget(app(const Scaffold(body: Text('home'))));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    Future<void> tapped(String? id) async {
      await tester.runAsync(
        () => NoticesScreen.open(navigator, from: 'push', noticeId: id),
      );
      await tester.pumpAndSettle();
    }

    await tapped('a');
    expect(find.text('Body a'), findsOneWidget);
    // Another one while that is open takes its place.
    await tapped('b');
    expect(find.text('Body b'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('Title a'), findsOneWidget);
    expect(find.text('Title b'), findsOneWidget);
    // One that is gone, or no id from an older push: the list.
    await tapped('gone');
    await tapped(null);
    expect(find.text('Title a'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('nothing to show, and no connection ($locale)', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      await tester.pumpWidget(
        app(NoticesScreen(service: service()), locale: locale),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.noticesEmpty), findsOneWidget);

      items = null;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        app(NoticesScreen(service: service()), locale: locale),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.noticesFailed), findsOneWidget);

      items = [_notice('a', now)];
      await tester.tap(find.text(l10n.retry));
      await tester.pumpAndSettle();
      expect(find.text('Title a'), findsOneWidget);
    });
  }
}
