import 'dart:async';

import 'package:aveditor/app_auth_provider.dart';
import 'package:aveditor/l10n/app_localizations.dart';
import 'package:aveditor/l10n/l10n_extensions.dart';
import 'package:aveditor/models/export_quality_profile.dart';
import 'package:aveditor/models/push_notification_category.dart';
import 'package:aveditor/screens/debug_experiments_screen.dart';
import 'package:aveditor/services/experiment_service.dart';
import 'package:aveditor/screens/paywall_screen.dart';
import 'package:aveditor/services/app_settings_service.dart';
import 'package:aveditor/services/credit_service.dart';
import 'package:aveditor/services/pro_service.dart';
import 'package:aveditor/theme/app_theme.dart';
import 'package:aveditor/widgets/app_ui.dart';
import 'package:aveditor/utils/auth_helper.dart';
import 'package:aveditor/utils/subscription_manage.dart';
import 'package:aveditor/widgets/notification_prompt.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:aveditor/services/analytics_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with AnalyticsScreen {
  @override
  String get analyticsScreen => 'settings';

  final _settings = const AppSettingsService();
  ExportQualityProfile? _selected;
  var _notifMaster = true;
  var _notifDraft = true;
  var _notifShare = true;
  var _notifCatalog = true;
  var _notifNotice = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    AppAuthProvider.shared.addListener(_onAuthChanged);
    CreditService.instance.addListener(_onAuthChanged);
    unawaited(CreditService.instance.refresh());
  }

  @override
  void dispose() {
    AppAuthProvider.shared.removeListener(_onAuthChanged);
    CreditService.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final profile = await _settings.getExportQualityProfile();
    final master = await _settings.getNotificationMasterEnabled();
    final draft = await _settings.getNotificationDraftEnabled();
    final share = await _settings.getNotificationShareEnabled();
    final catalog = await _settings.getNotificationCatalogEnabled();
    final notice = await _settings.getNotificationNoticeEnabled();
    if (!mounted) return;
    setState(() {
      _selected = profile;
      _notifMaster = master;
      _notifDraft = draft;
      _notifShare = share;
      _notifCatalog = catalog;
      _notifNotice = notice;
      _loading = false;
    });
  }

  Future<void> _select(ExportQualityProfile profile) async {
    await _settings.setExportQualityProfile(profile);
    if (!mounted) return;
    setState(() => _selected = profile);
  }

  Future<void> _setNotifMaster(bool enabled) async {
    await _settings.setNotificationMasterEnabled(enabled);
    await syncNotificationPreferenceFromSettings(
      enabling: enabled,
      requestOsIfEnabling: enabled,
      cancelledCategory: null,
    );
    if (!mounted) return;
    setState(() => _notifMaster = enabled);
  }

  Future<void> _setNotifCategory(
    PushNotificationCategory category,
    bool enabled,
  ) async {
    switch (category) {
      case PushNotificationCategory.draft:
        await _settings.setNotificationDraftEnabled(enabled);
      case PushNotificationCategory.share:
        await _settings.setNotificationShareEnabled(enabled);
      case PushNotificationCategory.catalog:
        await _settings.setNotificationCatalogEnabled(enabled);
      case PushNotificationCategory.notice:
        await _settings.setNotificationNoticeEnabled(enabled);
    }
    await syncNotificationPreferenceFromSettings(
      enabling: enabled,
      requestOsIfEnabling: enabled && _notifMaster,
      cancelledCategory: enabled ? null : category,
    );
    if (!mounted) return;
    setState(() {
      switch (category) {
        case PushNotificationCategory.draft:
          _notifDraft = enabled;
        case PushNotificationCategory.share:
          _notifShare = enabled;
        case PushNotificationCategory.catalog:
          _notifCatalog = enabled;
        case PushNotificationCategory.notice:
          _notifNotice = enabled;
      }
    });
  }

  Future<void> _signIn() async {
    await AuthHelper.requireAuth(context);
  }

  Future<void> _signOut() async {
    await AppAuthProvider.shared.logout();
  }

  Future<void> _deleteAccount() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.accountDeleteTitle),
        content: Text(l10n.accountDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: Text(l10n.accountDeleteConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await AppAuthProvider.shared.deleteAccountAndClearLocal();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'requires-recent-login') {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.accountDeleteNeedsRelogin)));
        final ok = await AuthHelper.requireAuth(context);
        if (!ok || !mounted) return;
        try {
          await AppAuthProvider.shared.deleteAccountAndClearLocal();
        } catch (_) {
          if (!mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.accountDeleteFailed)));
        }
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.accountDeleteFailed)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.accountDeleteFailed)));
    }
  }

  String _tierLabel(BuildContext context) {
    final l10n = context.l10n;
    final app = l10n.appTitle;
    return switch (ProService.instance.tier) {
      PlanTier.studio => l10n.planStudioTitle(app),
      PlanTier.pro => l10n.planProTitle(app),
      PlanTier.plus => l10n.planPlusTitle(app),
      PlanTier.free => l10n.proInactive,
    };
  }

  String _tierSubtitle(BuildContext context) {
    final l10n = context.l10n;
    final pro = ProService.instance;
    if (pro.tier == PlanTier.free) {
      return l10n.planSubscribeCta(l10n.planPlusLabel);
    }
    final plan = switch (pro.tier) {
      PlanTier.studio => l10n.planStudioLabel,
      PlanTier.pro => l10n.planProLabel,
      PlanTier.plus => l10n.planPlusLabel,
      PlanTier.free => l10n.planPlusLabel,
    };
    final annual = pro.activeIsAnnual;
    if (annual == null) return l10n.planActive(plan);
    final period = annual ? l10n.planBillingAnnual : l10n.planBillingMonthly;
    return l10n.planActiveWithPeriod(plan, period);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              // Edge-to-edge: scroll the last row above the system nav bar.
              padding: EdgeInsets.fromLTRB(
                AppSpace.page,
                AppSpace.s,
                AppSpace.page,
                AppSpace.xxl + MediaQuery.viewPaddingOf(context).bottom,
              ),
              children: [
                _section(l10n.accountSection, _buildAccount(l10n)),
                _section(
                  l10n.proSection,
                  ListenableBuilder(
                    listenable: ProService.instance,
                    builder: (context, _) => _buildPlan(l10n),
                  ),
                ),
                _section(
                  l10n.settingsNotificationsSection,
                  _buildNotifications(l10n),
                ),
                _section(l10n.exportQualitySection, _buildQuality(l10n)),
                _section(
                  l10n.musicCatalogSection,
                  AppGroup(
                    children: [
                      AppRow(
                        icon: Icons.library_music_outlined,
                        title: l10n.musicCatalogReady,
                        subtitle: Text(l10n.musicCatalogBody),
                      ),
                    ],
                  ),
                ),
                // Never in a store build, so not translated.
                if (kDebugMode && ExperimentService.variants.isNotEmpty)
                  _section(
                    '디버그',
                    AppGroup(
                      children: [
                        AppRow(
                          key: const Key('settings-debug-experiments'),
                          icon: Icons.science_outlined,
                          title: 'A/B 화면 확인',
                          subtitle: const Text('이 폰에서 볼 화면을 직접 골라요'),
                          trailing: AppRow.chevron,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DebugExperimentsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _section(String label, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpace.l,
              bottom: AppSpace.s,
            ),
            child: AppSectionLabel(label),
          ),
          child,
        ],
      ),
    );
  }

  Widget _buildAccount(AppLocalizations l10n) {
    final auth = AppAuthProvider.shared;
    final loggedIn = auth.isLoggedIn();
    final user = auth.userProfile;
    final display = user?.displayName ?? user?.email ?? '—';
    return AppGroup(
      children: [
        AppRow(
          icon: loggedIn ? Icons.account_circle_outlined : Icons.login_rounded,
          title: loggedIn
              ? l10n.accountSignedInAs(display)
              : l10n.accountSignIn,
          subtitle: ListenableBuilder(
            listenable: CreditService.instance,
            builder: (context, _) {
              final credits = CreditService.instance;
              return Text(
                credits.isReady
                    ? l10n.creditsBalanceLabel(credits.balance)
                    : '…',
              );
            },
          ),
          trailing: loggedIn
              ? AppPillButton(label: l10n.accountSignOut, onPressed: _signOut)
              : AppRow.chevron,
          onTap: loggedIn ? null : _signIn,
        ),
        if (loggedIn)
          AppRow(
            icon: Icons.delete_outline_rounded,
            destructive: true,
            title: l10n.accountDelete,
            subtitle: Text(l10n.accountDeleteTitle),
            onTap: _deleteAccount,
          ),
      ],
    );
  }

  Widget _buildPlan(AppLocalizations l10n) {
    final pro = ProService.instance;
    final names = storeNamesFor(
      pro.activePlatform ?? ProService.devicePlatform,
    );
    return AppGroup(
      children: [
        AppRow(
          icon: Icons.workspace_premium_outlined,
          title: _tierLabel(context),
          subtitle: Text(_tierSubtitle(context)),
          trailing: AppRow.chevron,
          onTap: () => PaywallScreen.open(context),
        ),
        if (pro.isPro)
          AppRow(
            key: const Key('settings-manage-subscription'),
            icon: Icons.manage_accounts_outlined,
            title: l10n.subscriptionManage,
            subtitle: Text(
              pro.subscribedOnOtherStore
                  ? l10n.subscriptionOtherStoreTitle(names.device)
                  : l10n.subscriptionManageHint(names.store),
            ),
            trailing: Icon(
              pro.subscribedOnOtherStore
                  ? Icons.info_outline
                  : Icons.open_in_new_rounded,
              size: 18,
              color: AppTheme.muted,
            ),
            onTap: () => openManageSubscription(context),
          ),
      ],
    );
  }

  Widget _buildNotifications(AppLocalizations l10n) {
    AppRow category(
      PushNotificationCategory kind,
      IconData icon,
      String title,
      String body,
      bool value,
    ) {
      return AppRow(
        icon: icon,
        title: title,
        subtitle: Text(body),
        enabled: _notifMaster,
        trailing: Switch.adaptive(
          value: value,
          activeTrackColor: AppTheme.accent,
          onChanged: _notifMaster ? (v) => _setNotifCategory(kind, v) : null,
        ),
      );
    }

    return AppGroup(
      children: [
        AppRow(
          icon: Icons.notifications_outlined,
          title: l10n.settingsNotificationsMasterTitle,
          subtitle: Text(l10n.settingsNotificationsMasterBody),
          trailing: Switch.adaptive(
            value: _notifMaster,
            activeTrackColor: AppTheme.accent,
            onChanged: _setNotifMaster,
          ),
        ),
        category(
          PushNotificationCategory.draft,
          Icons.edit_note_rounded,
          l10n.settingsNotificationsDraftTitle,
          l10n.settingsNotificationsDraftBody,
          _notifDraft,
        ),
        category(
          PushNotificationCategory.share,
          Icons.ios_share_rounded,
          l10n.settingsNotificationsShareTitle,
          l10n.settingsNotificationsShareBody,
          _notifShare,
        ),
        category(
          PushNotificationCategory.catalog,
          Icons.auto_awesome_outlined,
          l10n.settingsNotificationsCatalogTitle,
          l10n.settingsNotificationsCatalogBody,
          _notifCatalog,
        ),
        category(
          PushNotificationCategory.notice,
          Icons.campaign_outlined,
          l10n.settingsNotificationsNoticeTitle,
          l10n.settingsNotificationsNoticeBody,
          _notifNotice,
        ),
      ],
    );
  }

  Widget _buildQuality(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final profile in ExportQualityProfile.values) ...[
          if (profile.index > 0) const SizedBox(height: AppSpace.m),
          _qualityCard(profile, l10n),
        ],
      ],
    );
  }

  Widget _qualityCard(ExportQualityProfile profile, AppLocalizations l10n) {
    final selected = _selected == profile;
    final detail = AppType.caption.copyWith(color: AppTheme.muted);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
          side: BorderSide(
            color: selected ? AppTheme.accent : AppTheme.hairline,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _select(profile),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _titleFor(profile, l10n),
                        style: AppType.headline,
                      ),
                    ),
                    if (profile == ExportQualityProfile.recommended)
                      _recommendedBadge(l10n),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Text(profile.spec, style: detail),
                const SizedBox(height: 2),
                Text(_subtitleFor(profile, l10n), style: detail),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recommendedBadge(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.accent.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        l10n.exportQualityRecommendedBadge,
        style: AppType.caption.copyWith(color: AppTheme.accent),
      ),
    );
  }

  String _titleFor(ExportQualityProfile profile, AppLocalizations l10n) {
    return switch (profile) {
      ExportQualityProfile.recommended => l10n.exportQualityRecommendedTitle,
      ExportQualityProfile.high => l10n.exportQualityHighTitle,
      ExportQualityProfile.smaller => l10n.exportQualitySmallerTitle,
    };
  }

  String _subtitleFor(ExportQualityProfile profile, AppLocalizations l10n) {
    return switch (profile) {
      ExportQualityProfile.recommended => l10n.exportQualityRecommendedBody,
      ExportQualityProfile.high => l10n.exportQualityHighBody,
      ExportQualityProfile.smaller => l10n.exportQualitySmallerBody,
    };
  }
}
