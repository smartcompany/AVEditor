import 'dart:async';
import 'dart:convert';

import 'package:aveditor/services/pro_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart'
    show InAppPurchasePlatform;
import 'package:shared_preferences/shared_preferences.dart';

const _monthly = 'com.smartcompany.aveditor.plus.monthly';

class _FakeStore extends InAppPurchasePlatform {
  final updates = StreamController<List<PurchaseDetails>>.broadcast();
  int finished = 0;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => updates.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {}

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async => finished++;
}

/// The server: `/me` answers [tier]; a receipt sent to `/verify` sets it to
/// [tierAfterVerify].
class _FakeServer {
  String tier = 'plus';
  String? tierAfterVerify;
  int status = 200;
  int verified = 0;

  late final client = MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/api/subscriptions/verify')) {
      verified++;
      tier = tierAfterVerify ?? tier;
    } else if (!path.endsWith('/api/subscriptions/me')) {
      return http.Response('{}', 200);
    }
    return http.Response(
      jsonEncode({
        'planTier': tier,
        'productId': tier == 'free' ? null : _monthly,
      }),
      status,
    );
  });
}

/// A paying user must stay on the plan until the server says otherwise or
/// they sign out; the plan is also what the next launch starts from.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final store = _FakeStore();
  // No store plugin of its own on Linux, so the fake one is used.
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  InAppPurchasePlatform.instance = store;
  final pro = ProService.instance;

  // Read on every request: the store listener keeps the zone of app start.
  late _FakeServer server;
  Future<T> online<T>(Future<T> Function() run) =>
      http.runWithClient(run, () => server.client);

  Future<String?> savedTier() async =>
      (await SharedPreferences.getInstance()).getString('store_plan_tier');

  // Test builds do not send events, but they print them.
  final logs = <String>[];
  final print = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    if (message != null && message.startsWith('[analytics] plan_')) {
      logs.add(message);
    }
    print(message, wrapWidth: wrapWidth);
  };
  Matcher logged(String event, String props) =>
      contains(allOf(contains(event), contains(props)));

  setUp(() {
    logs.clear();
    server = _FakeServer();
    pro.isSignedIn = () => true;
    pro.readAuthToken = () async => 'token';
  });

  test('app start, signed in but no token: the saved plan stays', () async {
    SharedPreferences.setMockInitialValues({
      'analytics_install_id': 'test',
      'store_plan_tier': 'plus',
      'store_plan_product_id': _monthly,
    });
    pro.readAuthToken = () async => null;
    await online(() async {
      await pro.ensureInitialized();
      // The start-up check waits 2 s for the store.
      await Future<void>.delayed(const Duration(seconds: 3));
    });
    expect(pro.storeAvailable, isTrue);
    expect(pro.tier, PlanTier.plus);
    expect(pro.activeProductId, _monthly);
    expect(await savedTier(), 'plus');
  });

  group('after start', () {
    setUp(() async {
      expect(await online(pro.refreshEntitlementFromServer), isTrue);
      expect(pro.tier, PlanTier.plus);
    });

    test('no token: the plan stays', () async {
      pro.readAuthToken = () async => null;
      expect(await online(pro.refreshEntitlementFromServer), isFalse);
      expect(pro.lastCheckAnswered, isFalse);
      expect(logs, logged('plan_check_failed', 'reason: no_token, plan: plus'));
      expect(pro.tier, PlanTier.plus);
      expect(await savedTier(), 'plus');
    });

    test('server error: the plan stays', () async {
      server
        ..tier = 'free'
        ..status = 500;
      expect(await online(pro.refreshEntitlementFromServer), isFalse);
      expect(logs, logged('plan_check_failed', 'reason: http_500, plan: plus'));
      expect(pro.tier, PlanTier.plus);
    });

    test('server says the plan ended: Free', () async {
      server.tier = 'free';
      expect(await online(pro.refreshEntitlementFromServer), isTrue);
      expect(pro.lastCheckAnswered, isTrue);
      expect(
        logs,
        logged('plan_changed', 'from: plus, to: free, reason: server'),
      );
      expect(pro.tier, PlanTier.free);
      expect(await savedTier(), 'free');
    });

    test('signed out: Free', () async {
      pro.isSignedIn = () => false;
      expect(await online(pro.refreshEntitlementFromServer), isTrue);
      expect(
        logs,
        logged('plan_changed', 'from: plus, to: free, reason: signed_out'),
      );
      expect(pro.tier, PlanTier.free);
      expect(await savedTier(), 'free');
    });
  });

  group('a receipt the store sends late', () {
    Future<void> sendReceipt() async {
      final finished = store.finished;
      store.updates.add([
        PurchaseDetails(
          productID: _monthly,
          purchaseID: '1',
          status: PurchaseStatus.restored,
          transactionDate: null,
          verificationData: PurchaseVerificationData(
            localVerificationData: 'x',
            serverVerificationData: 'x',
            source: 'app_store',
          ),
        )..pendingCompletePurchase = true,
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(store.finished, finished + 1);
    }

    test('renewed: back on the plan', () async {
      server.tier = 'free';
      await online(pro.refreshEntitlementFromServer);
      expect(pro.tier, PlanTier.free);
      server.tierAfterVerify = 'plus';
      await sendReceipt();
      expect(server.verified, 1);
      expect(pro.tier, PlanTier.plus);
      expect(logs, logged('plan_late_receipt', 'from: free, to: plus'));
    });

    test('of an ended plan: stays Free', () async {
      server.tier = 'free';
      await online(pro.refreshEntitlementFromServer);
      await sendReceipt();
      expect(server.verified, 1);
      expect(pro.tier, PlanTier.free);
    });
  });
}
