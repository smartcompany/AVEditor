import 'dart:async';

import 'package:aveditor/utils/platform_helper.dart';
import 'package:aveditor/app_auth_provider.dart';
import 'package:aveditor/config/auth_config.dart';
import 'package:aveditor/firebase_options.dart';
import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/models/app_user.dart';
import 'package:aveditor/navigation/app_navigator.dart';
import 'package:aveditor/screens/home_screen.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/install_attribution_service.dart';
import 'package:aveditor/services/background_work_bridge.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/services/fcm_push_service.dart';
import 'package:aveditor/services/notice_service.dart';
import 'package:aveditor/services/notification_access.dart';
import 'package:aveditor/services/retention_notification_service.dart';
import 'package:aveditor/services/shorts_thumbnail_service.dart';
import 'package:aveditor/services/startup_service.dart';
import 'package:aveditor/services/text_template_pack_service.dart';
import 'package:aveditor/services/transition_catalog_service.dart';
import 'package:aveditor/theme/app_scroll_behavior.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:aveditor/widgets/background_task_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:kakao_flutter_sdk_common/kakao_flutter_sdk_common.dart';
import 'package:provider/provider.dart';
import 'package:share_lib/share_lib.dart';

class AveditorApp extends StatelessWidget {
  const AveditorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableProvider<AuthProvider<AppUser>>.value(
      value: AppAuthProvider.shared,
      child: MaterialApp(
        navigatorKey: AppNavigator.key,
        navigatorObservers: [AppNavigator.routeObserver],
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        scrollBehavior: const AppScrollBehavior(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          AuthLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        // Exports / uploads that went on after their screen closed.
        builder: (context, child) => Stack(
          children: [
            Positioned.fill(child: child ?? const SizedBox.shrink()),
            const BackgroundTaskRing(),
          ],
        ),
        home: const HomeScreen(),
      ),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Runs next to what follows, so the splash is not longer for it.
  final startup = StartupService.shared.ready;
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // Same look below API 35, where edge-to-edge is not enforced yet.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.systemOverlay);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await _initCrashReporting();
  } catch (e) {
    debugPrint('[main] Firebase init failed: $e');
  }

  if (kakaoNativeAppKey.isNotEmpty) {
    KakaoSdk.init(nativeAppKey: kakaoNativeAppKey);
  }

  // Touch singleton so initialize() schedules after first frame.
  AppAuthProvider.shared;

  // Exports / uploads go on after leaving the app; notify when they end.
  BackgroundWorkBridge.instance.install();
  // Done already, unless an A/B test is new to this phone.
  await startup;
  runApp(const AveditorApp());
  // Also listens for background / foreground (sessions, flush on hide).
  unawaited(
    AnalyticsService.instance.init().then(
      // Search Ads keyword for this install (once; iOS only).
      (_) => InstallAttributionService.instance.run(),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    StartupService.shared.report();
    unawaited(NoticeService.shared.start());
    ShortsThumbnailService.shared.start();
    unawaited(_initRetentionPush());
    unawaited(_initMonetization());
  });
}

/// Uncaught Flutter / async errors go to Crashlytics as fatal crashes.
/// Debug builds (flutter run, integration tests) do not report.
Future<void> _initCrashReporting() async {
  final crashlytics = FirebaseCrashlytics.instance;
  await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
  if (!kDebugMode && await crashlytics.didCrashOnPreviousExecution()) {
    unawaited(AnalyticsService.instance.logLastRunCrashed());
  }
  FlutterError.onError = (details) {
    crashlytics.recordFlutterFatalError(details);
    if (!details.silent) {
      AnalyticsService.instance.logUncaught(details.exception);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    // google_fonts leaves a failed download (offline) as an uncaught error;
    // the overlay text falls back to a bundled face. Not a crash.
    if (error.toString().contains('Failed to load font')) {
      debugPrint('font download failed: $error');
      return true;
    }
    crashlytics.recordError(error, stack, fatal: true);
    AnalyticsService.instance.logUncaught(error);
    return true;
  };
}

Future<void> _initRetentionPush() async {
  final push = RetentionNotificationService.instance;
  await push.ensureInitialized();
  unawaited(NotificationAccessService.shared.report('app_open'));
  push.onNotificationTap = (payload) {
    if (payload == BackgroundWorkBridge.notificationPayload) {
      BackgroundWorkBridge.instance.openFromNotification();
      return;
    }
    unawaited(AppNavigator.handleRetentionPayload(payload));
  };
  final launch = push.launchPayload;
  if (launch != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(AppNavigator.handleRetentionPayload(launch));
    });
  }
  _watchCatalogDrops();
  unawaited(FcmPushService.instance.ensureInitialized());
}

/// Looks at the lists whenever a screen has fetched them; fetches none itself.
void _watchCatalogDrops() {
  final transitions = TransitionCatalogService.instance;
  final texts = TextTemplatePackService.instance;

  Future<void> publish() async {
    // One that is not here yet has no version to compare.
    if (!transitions.hasItems || !texts.hasItems) return;
    final ctx = AppNavigator.key.currentContext;
    final l10n = ctx == null ? null : AppLocalizations.of(ctx);
    await RetentionNotificationService.instance.onCatalogVersions(
      transitionVersion: transitions.catalog.version,
      textPackVersion: texts.catalog.version,
      title: l10n?.pushCatalogTitle ?? 'New editing tools',
      body:
          l10n?.pushCatalogBody ??
          'Fresh transitions and text styles just landed.',
    );
  }

  transitions.addListener(() => unawaited(publish()));
  texts.addListener(() => unawaited(publish()));
}

/// Subscription first; ads only prepared for free users. Credits are fetched
/// by the screens that show or spend them.
Future<void> _initMonetization() async {
  await ProService.instance.ensureInitialized();
  // No AdMob on Mac: subscription only.
  if (!PlatformHelper.supportsAds) return;
  try {
    await MobileAds.instance.initialize();
    final hasAds = await StartupService.shared.hasAds;
    if (hasAds && !ProService.instance.isPro) {
      unawaited(AdService.shared.preloadAd());
    }
  } catch (e) {
    debugPrint('[monetization] ad setup failed: $e');
  }
}
