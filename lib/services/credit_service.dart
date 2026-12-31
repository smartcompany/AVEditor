import 'dart:async';
import 'dart:convert';

import 'package:aveditor/models/remote_plan.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:aveditor/services/device_store.dart';
import 'package:aveditor/services/first_free_run.dart';
import 'package:aveditor/services/premium_usage.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Runs of a feature an ad pays for: a day, and what is left of them today.
typedef AdRuns = ({int perDay, int left});

/// Device-scoped credits (anonymous install id) + plan-aware spend.
class CreditService extends ChangeNotifier {
  CreditService._();

  static final CreditService instance = CreditService._();

  /// Our server. `--dart-define=API_BASE_URL=http://127.0.0.1:3000` points
  /// credits / plans / captions at a local server for testing.
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://aveditorserver.vercel.app',
  );
  static const _installIdKey = 'analytics_install_id';

  int _balance = 0;
  String _planTier = 'free';
  int _adReward = 0;
  int _startingCredits = 0;
  Map<String, int> _transitionCosts = const {};
  Map<String, int> _textCosts = const {};
  Map<String, int> _monthlyCredits = const {'plus': 0, 'pro': 0, 'studio': 0};
  Map<String, int> _featureCosts = const {};
  Map<String, Duration> _adLengths = const {};
  Map<String, AdRuns> _adRuns = const {};
  List<RemotePlan> _plans = const [];
  int _defaultTransition = 40;
  int _defaultText = 25;
  bool _ready = false;
  int _refreshes = 0;

  int get balance => _debugCredits ?? _balance;

  static const _debugCreditsKey = 'debug_credits';

  /// Debug builds with a simulated plan: credits of this phone alone, the
  /// server knows nothing of them. Null = the real balance.
  int? _debugCredits;
  bool get hasDebugCredits => _debugCredits != null;

  /// Debug builds only: the month's credits of [tier], as buying it gives;
  /// null goes back to the real balance.
  Future<void> setDebugPlan(String? tier) async {
    if (!kDebugMode) return;
    if (tier != null) await ensurePlansLoaded();
    await _keepDebugCredits(tier == null ? null : monthlyCreditsFor(tier));
  }

  /// A run paid with [cost] credits starts: the server takes real ones by
  /// itself, simulated ones go here.
  void onPaying(int cost) {
    final credits = _debugCredits;
    if (credits != null) unawaited(_keepDebugCredits(credits - cost));
  }

  Future<void> _keepDebugCredits(int? credits) async {
    _debugCredits = credits;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (credits == null) {
      await prefs.remove(_debugCreditsKey);
    } else {
      await prefs.setInt(_debugCreditsKey, credits);
    }
  }

  /// Credits [featureId] costs per use (dashboard-set, e.g. `auto_captions`);
  /// 0 = not sold for credits (ad only).
  int featureCost(String featureId) => _featureCosts[featureId] ?? 0;

  /// What one ad (or one [featureCost]) of [featureId] covers, set on the
  /// dashboard: video for captions, speech for the AI voice. Null when the
  /// server gave none; it checks every run itself.
  Duration? adLength(String featureId) => _adLengths[featureId];

  /// How often an ad still pays for [featureId] today. Null when there is no
  /// daily limit, or it is not known (yet).
  AdRuns? adRuns(String featureId) => _adRuns[featureId];

  /// Times [featureCost] a run of [length] takes (≥ 1); an ad covers one.
  int unitsFor(String featureId, Duration length) {
    final one = adLength(featureId);
    if (one == null || length <= one) return 1;
    return (length.inMilliseconds / one.inMilliseconds).ceil();
  }

  /// Balance the server returned after charging a feature or a purchase.
  void applyBalance(int balance) {
    if (balance == _balance) return;
    _balance = balance;
    notifyListeners();
  }

  String get planTier => _planTier;
  int get adReward => _adReward;
  bool get isReady => _ready;

  /// The balance is being fetched: what [balance] says may be out of date.
  bool get isRefreshing => _refreshes > 0;
  List<RemotePlan> get plans => _plans;

  RemotePlan? planById(String id) {
    for (final plan in _plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }

  /// Monthly allotment for [tier] (0 for free / unknown).
  int monthlyCreditsFor(String tier) {
    final remote = planById(tier);
    if (remote != null) return remote.monthlyCredits;
    return _monthlyCredits[tier] ?? 0;
  }

  int get plusMonthlyCredits => monthlyCreditsFor('plus');
  int get proMonthlyCredits => monthlyCreditsFor('pro');
  int get studioMonthlyCredits => monthlyCreditsFor('studio');

  /// Paid plan (Plus / Pro / Studio). Effects are unlocked by plan tier;
  /// monthly credits are spent on premium exports / unlocks.
  bool get editingUnlocked {
    if (ProService.instance.isPro) return true;
    return _planTier == 'plus' || _planTier == 'pro' || _planTier == 'studio';
  }

  Future<void>? _starting;

  /// The server has answered: later requests only ask for the balance.
  var _bootstrapped = false;

  /// Asked for by what needs credits, not at app start. Everyone who asks
  /// while it is on its way waits for the same request.
  Future<void> ensureInitialized() async {
    if (_ready) return;
    await _startOnce();
  }

  Future<void> _startOnce() =>
      _starting ??= _start().whenComplete(() => _starting = null);

  Future<void> _start() async {
    if (kDebugMode) {
      final prefs = await SharedPreferences.getInstance();
      _debugCredits = prefs.getInt(_debugCreditsKey);
    }
    await bootstrap();
  }

  Future<String> deviceKey() async {
    await AnalyticsService.instance.init();
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_installIdKey);
    if (id == null || id.isEmpty) {
      throw StateError('analytics_install_id missing');
    }
    return id;
  }

  /// Minutes this phone's clock is ahead of UTC: when its day begins.
  static int get utcOffset => DateTime.now().timeZoneOffset.inMinutes;

  Future<void> bootstrap() async {
    try {
      final key = await deviceKey();
      // Installs from before Android's own id keep their random key; the
      // server links the two so the credits are found after a reinstall.
      final phoneId = await DeviceStore.shared.phoneId();
      final res = await http
          .post(
            Uri.parse('$baseUrl/api/credits/bootstrap'),
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode({
              'deviceKey': key,
              if (phoneId != null && phoneId != key) 'phoneId': phoneId,
              'utcOffset': utcOffset,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data case {'freeCaptionsUsed': true}) {
          await FirstFreeRun.captions.use();
        }
        if (data case {'freeAutoCutUsed': true}) {
          await FirstFreeRun.autoCut.use();
        }
        if (data case {'freeAllInOneUsed': true}) {
          await FirstFreeRun.allInOne.use();
        }
        _applyPayload(data);
        _bootstrapped = true;
        _ready = true;
        notifyListeners();
        return;
      }
      debugPrint('[credits] bootstrap ${res.statusCode}');
    } catch (e) {
      debugPrint('[credits] bootstrap failed: $e');
    }
    _ready = true;
    notifyListeners();
  }

  Future<void> refresh() async {
    _refreshes++;
    // Screens ask for this while they are being built, when their listeners
    // must not be rebuilt yet.
    scheduleMicrotask(notifyListeners);
    try {
      if (!_bootstrapped) {
        await _startOnce();
        return;
      }
      final key = await deviceKey();
      final res = await http
          .get(
            Uri.parse('$baseUrl/api/credits').replace(
              queryParameters: {'deviceKey': key, 'utcOffset': '$utcOffset'},
            ),
          )
          .timeout(const Duration(seconds: 4));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _applyPayload(jsonDecode(utf8.decode(res.bodyBytes)));
      }
    } catch (e) {
      debugPrint('[credits] refresh failed: $e');
    } finally {
      _refreshes--;
      notifyListeners();
    }
  }

  /// Account-based plan: signed-out users show Free even if device was linked.
  void clearAccountEntitlement() {
    if (_planTier == 'free') return;
    _planTier = 'free';
    notifyListeners();
  }

  bool get _isLoggedIn => FirebaseAuth.instance.currentUser != null;

  /// Tests: sets the balance, the feature costs and what one ad covers.
  @visibleForTesting
  void debugSet({
    required int balance,
    required Map<String, int> costs,
    Map<String, Duration> adLengths = const {},
    Map<String, int> monthlyCredits = const {},
    Map<String, AdRuns> adRuns = const {},
  }) {
    _balance = balance;
    _featureCosts = costs;
    _adLengths = adLengths;
    _monthlyCredits = monthlyCredits;
    _adRuns = adRuns;
    notifyListeners();
  }

  void _applyPayload(dynamic raw) {
    if (raw is! Map) return;
    final map = Map<String, dynamic>.from(raw);
    _balance = (map['balance'] as num?)?.toInt() ?? _balance;
    _planTier = (map['planTier'] as String?) ?? _planTier;
    // Device rows may still carry a linked account plan; ignore when signed out.
    if (!_isLoggedIn) {
      _planTier = 'free';
    }

    if (map['adRuns'] case final Map<dynamic, dynamic> runs) {
      _adRuns = {
        for (final MapEntry(:key, :value) in runs.entries)
          if (value case {'perDay': final num perDay, 'left': final num left})
            '$key': (perDay: perDay.toInt(), left: left.toInt()),
      };
    }

    final plansRaw = map['plans'];
    if (plansRaw is List) {
      final parsed = <RemotePlan>[];
      for (final item in plansRaw) {
        if (item is Map) {
          parsed.add(RemotePlan.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      if (parsed.isNotEmpty) {
        _plans = parsed;
        _monthlyCredits = {
          for (final plan in parsed) plan.id: plan.monthlyCredits,
        };
      }
    }

    final economy = map['economy'];
    if (economy is! Map) return;
    final e = Map<String, dynamic>.from(economy);
    _adReward = (e['adReward'] as num?)?.toInt() ?? _adReward;
    _startingCredits =
        (e['startingCredits'] as num?)?.toInt() ?? _startingCredits;
    final defaults = e['defaults'];
    if (defaults is Map) {
      _defaultTransition =
          (defaults['transition'] as num?)?.toInt() ?? _defaultTransition;
      _defaultText = (defaults['text'] as num?)?.toInt() ?? _defaultText;
    }
    final monthly = e['monthlyCredits'];
    if (monthly is Map) {
      _monthlyCredits = {
        ..._monthlyCredits,
        for (final entry in monthly.entries)
          entry.key.toString(): (entry.value as num).toInt(),
      };
    }
    final features = e['features'];
    if (features is Map) {
      _featureCosts = {
        for (final entry in features.entries)
          if (entry.value is num)
            entry.key.toString(): (entry.value as num).toInt(),
      };
    }
    final adSeconds = e['adSeconds'];
    if (adSeconds is Map) {
      _adLengths = {
        for (final entry in adSeconds.entries)
          if (entry.value case final num seconds when seconds > 0)
            entry.key.toString(): Duration(seconds: seconds.toInt()),
      };
    }
    final transitions = e['transitions'];
    if (transitions is Map) {
      _transitionCosts = {
        for (final entry in transitions.entries)
          entry.key.toString(): (entry.value as num).toInt(),
      };
    }
    final texts = e['texts'];
    if (texts is Map) {
      _textCosts = {
        for (final entry in texts.entries)
          entry.key.toString(): (entry.value as num).toInt(),
      };
    }
  }

  /// Prefer `/api/plans` when bootstrap did not include plan copy yet.
  Future<void> ensurePlansLoaded() async {
    if (_plans.isNotEmpty) return;
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/plans'));
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      final raw = jsonDecode(utf8.decode(res.bodyBytes));
      if (raw is Map) {
        _applyPayload({
          'plans': raw['plans'],
          'economy': {
            'adReward': (raw['economy'] as Map?)?['adRewardCredits'],
            'startingCredits': (raw['economy'] as Map?)?['startingCredits'],
            'monthlyCredits': {
              for (final p in (raw['plans'] as List? ?? const []))
                if (p is Map) '${p['id']}': p['monthlyCredits'],
            },
          },
        });
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[credits] plans fetch failed: $e');
    }
  }

  int costForUse(PremiumUse use) {
    return switch (use.kind) {
      PremiumUseKind.transition =>
        _transitionCosts[use.itemId] ?? _defaultTransition,
      PremiumUseKind.text => _textCosts[use.itemId] ?? _defaultText,
      PremiumUseKind.effect || PremiumUseKind.look => 0,
    };
  }

  int costForUses(List<PremiumUse> uses) {
    var total = 0;
    for (final use in uses) {
      total += costForUse(use);
    }
    return total;
  }

  int adsNeededFor(int cost) {
    final need = cost - _balance;
    if (need <= 0) return 0;
    // Dashboard adRewardCredits is authoritative — including 0 (ads disabled).
    if (_adReward <= 0) return need;
    return ((need + _adReward - 1) / _adReward).floor();
  }

  Future<bool> claimAdReward() async {
    final key = await deviceKey();
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/credits/ad-reward'),
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode({'deviceKey': key}),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final map = jsonDecode(utf8.decode(res.bodyBytes));
        if (map is Map) {
          _balance = (map['balance'] as num?)?.toInt() ?? _balance;
          notifyListeners();
        }
        return true;
      }
      if (res.statusCode == 429) {
        await refresh();
        return true;
      }
    } catch (e) {
      debugPrint('[credits] ad-reward failed: $e');
    }
    return false;
  }

  Future<bool> spendForExport(List<PremiumUse> uses) async {
    if (uses.isEmpty) return true;
    final key = await deviceKey();
    final items = [
      for (final use in uses) {'kind': use.kind.name, 'id': use.itemId},
    ];
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/credits/spend'),
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode({'deviceKey': key, 'items': items}),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final map = jsonDecode(utf8.decode(res.bodyBytes));
        if (map is Map) {
          _balance = (map['balance'] as num?)?.toInt() ?? _balance;
          notifyListeners();
        }
        return true;
      }
      if (res.statusCode == 402) {
        await refresh();
        return false;
      }
    } catch (e) {
      debugPrint('[credits] spend failed: $e');
    }
    return false;
  }

  Future<void> linkFirebaseAccount(String idToken) async {
    final key = await deviceKey();
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/credits/link'),
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({'deviceKey': key}),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final map = jsonDecode(utf8.decode(res.bodyBytes));
        if (map is Map) {
          _balance = (map['balance'] as num?)?.toInt() ?? _balance;
          _planTier = (map['planTier'] as String?) ?? _planTier;
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('[credits] link failed: $e');
    }
  }
}
